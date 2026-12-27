"""Provider-agnostic async LLM client backed by LiteLLM with outbound SSRF policy."""

from __future__ import annotations

import json
import re
import time
from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from typing import Any, Protocol
from urllib.parse import urlsplit
from uuid import UUID

import httpx
import litellm

from ulakrss.config import Settings, get_settings
from ulakrss.core.ssrf import (
    _ACTIVE_ALLOWED_ENDPOINTS_VAR,
    _ACTIVE_RESOLVER_VAR,
    ResolverFn,
    SSRFAsyncHTTPTransport,
    SSRFBlockedError,
    validate_llm_base_url,
)
from ulakrss.schemas.ai import DashboardDigest

_CODE_FENCE_RE = re.compile(r"^\s*```(?:json)?\s*(.*?)\s*```\s*$", re.DOTALL | re.IGNORECASE)
_UUID_PATTERN = r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
_UUID_RE = re.compile(_UUID_PATTERN)
_ENTRY_ID_ATTR_RE = re.compile(rf'entry_id="({_UUID_PATTERN})"')
_CITATIONS_BRACKET_RE = re.compile(r"\[citations:\s*([^\]]+)\]")
_HEX_ONLY_RE = re.compile(r"^[0-9a-fA-F\-\s]+$")
_THINK_BLOCK_RE = re.compile(r"<think>.*?</think>", re.DOTALL | re.IGNORECASE)
_LITELLM_SSRF_GUARD_INSTALLED = False
_OPENAI_V1_PROVIDERS = frozenset(
    {"openai", "openai_compatible", "vllm", "litellm", "groq", "deepseek", "xai"}
)
_TAGGING_DISABLE_THINKING_PROVIDERS = frozenset({"openai_compatible", "vllm", "litellm"})


def _should_disable_thinking_for_tagging(config: ResolvedLLMConfig) -> bool:
    """Return True for OpenAI-compatible/local endpoints supporting chat_template_kwargs."""
    provider = config.provider.strip().lower()
    if provider in _TAGGING_DISABLE_THINKING_PROVIDERS:
        return True
    return provider in _OPENAI_V1_PROVIDERS and bool(config.base_url and config.base_url.strip())


def normalize_llm_base_url(provider: str, base_url: str | None) -> str | None:
    """Append `/v1` automatically for OpenAI-compatible providers when path is empty."""
    if base_url is None:
        return None
    cleaned = base_url.strip().rstrip("/")
    if not cleaned:
        return None
    parsed = urlsplit(cleaned)
    if provider.strip().lower() in _OPENAI_V1_PROVIDERS and parsed.path in ("", "/"):
        return f"{cleaned}/v1"
    return cleaned


def install_litellm_ssrf_transport_guard() -> None:
    """Install an IP-pinned SSRF HTTPX transport guard into LiteLLM (idempotent)."""
    global _LITELLM_SSRF_GUARD_INSTALLED
    if _LITELLM_SSRF_GUARD_INSTALLED:
        return

    litellm.disable_aiohttp_transport = True

    from litellm.llms.custom_httpx import http_handler

    def _guarded_create_httpx_transport(
        http2: bool = False,
        verify: Any = True,
        cert: Any = None,
        limits: httpx.Limits = http_handler.DEFAULT_LIMITS,
    ) -> SSRFAsyncHTTPTransport:
        # Use IP-pinned SSRF transport so every provider request & redirect hop
        # validates against active outbound policy and dials validated IPs only.
        return SSRFAsyncHTTPTransport(
            verify=verify,
            cert=cert,
            http2=http2,
            limits=limits,
        )

    http_handler.AsyncHTTPHandler._create_httpx_transport = staticmethod(
        _guarded_create_httpx_transport
    )
    cache = getattr(litellm, "in_memory_llm_clients_cache", None)
    if cache is not None and hasattr(cache, "flush_cache"):
        cache.flush_cache()
    _LITELLM_SSRF_GUARD_INSTALLED = True


class LLMServiceError(RuntimeError):
    """Raised when an upstream LLM call fails or returns invalid structured output."""


@dataclass(frozen=True, slots=True)
class ResolvedLLMConfig:
    provider: str
    model_name: str
    litellm_model: str
    base_url: str | None = None
    api_key: str | None = field(default=None, repr=False)


def build_litellm_model(provider: str, model_name: str) -> str:
    """Normalize provider + model_name into LiteLLM's expected `provider/model` string."""
    cleaned_model = model_name.strip()
    cleaned_provider = provider.strip().lower()
    if "/" in cleaned_model:
        return cleaned_model
    if cleaned_provider in {"openai_compatible", "vllm"}:
        return f"openai/{cleaned_model}"
    if cleaned_provider:
        return f"{cleaned_provider}/{cleaned_model}"
    return cleaned_model


def _extract_json_object(raw_text: str) -> dict[str, Any]:
    text = raw_text.strip()
    fence_match = _CODE_FENCE_RE.match(text)
    if fence_match:
        text = fence_match.group(1).strip()
    try:
        parsed = json.loads(text)
    except ValueError as exc:
        raise LLMServiceError(f"LLM returned non-JSON digest output: {exc}") from exc
    if not isinstance(parsed, dict):
        raise LLMServiceError("LLM digest output must be a JSON object.")
    return parsed


def _extract_prompt_uuids(user_prompt: str) -> set[UUID]:
    """Extract valid candidate entry UUIDs from structured tags in the prompt."""
    found: set[UUID] = set()
    for raw in _ENTRY_ID_ATTR_RE.findall(user_prompt):
        found.add(UUID(raw))
    for block in _CITATIONS_BRACKET_RE.findall(user_prompt):
        for raw in _UUID_RE.findall(block):
            found.add(UUID(raw))
    if found:
        return found
    return {UUID(raw) for raw in _UUID_RE.findall(user_prompt)}


def _bounded_levenshtein(a: str, b: str, *, max_dist: int = 3) -> int | None:
    """Compute Levenshtein distance up to max_dist, returning None if exceeded."""
    if a == b:
        return 0
    if abs(len(a) - len(b)) > max_dist:
        return None
    if len(a) < len(b):
        a, b = b, a
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, start=1):
        curr = [i]
        row_min = i
        for j, cb in enumerate(b, start=1):
            cost = 0 if ca == cb else 1
            val = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            curr.append(val)
            if val < row_min:
                row_min = val
        if row_min > max_dist:
            return None
        prev = curr
    return prev[-1] if prev[-1] <= max_dist else None


def _match_candidate_uuid(
    raw_hex: str,
    candidate_ids: set[UUID],
    *,
    max_dist: int = 3,
) -> UUID | None:
    """Find a unique candidate UUID matching raw_hex via edit distance or prefix."""
    if not candidate_ids:
        return None
    if len(raw_hex) >= 28:
        best_id: UUID | None = None
        best_dist = max_dist + 1
        tied = False
        for cand in candidate_ids:
            dist = _bounded_levenshtein(raw_hex, cand.hex, max_dist=max_dist)
            if dist is None:
                continue
            if dist < best_dist:
                best_dist = dist
                best_id = cand
                tied = False
            elif dist == best_dist:
                tied = True
        return None if tied else best_id
    if 8 <= len(raw_hex) < 28:
        matches = [cand for cand in candidate_ids if cand.hex.startswith(raw_hex)]
        return matches[0] if len(matches) == 1 else None
    return None


def _coerce_or_repair_uuid(raw: Any, candidate_ids: set[UUID]) -> str | None:
    """Normalize a UUID value, repairing small LLM typos when uniquely matchable."""
    if isinstance(raw, UUID):
        return str(raw)
    if not isinstance(raw, str):
        return None
    cleaned = raw.strip().strip("[]<>\"' ")
    if not cleaned:
        return None
    try:
        uid = UUID(cleaned)
    except ValueError:
        if candidate_ids and _HEX_ONLY_RE.match(cleaned):
            raw_hex = re.sub(r"[^0-9a-f]", "", cleaned.lower())
            repaired = _match_candidate_uuid(raw_hex, candidate_ids, max_dist=3)
            if repaired is not None:
                return str(repaired)
        return None

    if not candidate_ids or uid in candidate_ids:
        return str(uid)
    repaired = _match_candidate_uuid(uid.hex, candidate_ids, max_dist=2)
    return str(repaired) if repaired is not None else str(uid)


def _truncate_text(text: str, max_len: int) -> str:
    cleaned = text.strip()
    if len(cleaned) <= max_len:
        return cleaned
    return cleaned[: max_len - 3].rstrip() + "..."


def _normalize_raw_digest_payload(
    data: dict[str, Any],
    *,
    candidate_ids: set[UUID] | None = None,
) -> dict[str, Any]:
    """Repair or drop malformed LLM UUIDs and normalize digest fields before validation."""
    out = dict(data)
    cands = candidate_ids or set()

    if isinstance(out.get("headline"), str):
        out["headline"] = _truncate_text(out["headline"], 512)

    raw_sections = out.get("sections")
    if raw_sections is None:
        out["sections"] = []
    elif isinstance(raw_sections, list):
        cleaned_sections: list[dict[str, Any]] = []
        for sec in raw_sections:
            if not isinstance(sec, dict):
                continue
            sec_copy = dict(sec)
            if isinstance(sec_copy.get("heading"), str):
                sec_copy["heading"] = _truncate_text(sec_copy["heading"], 256)
            if isinstance(sec_copy.get("summary"), str):
                sec_copy["summary"] = sec_copy["summary"].strip()
            raw_ids = sec_copy.get("citation_entry_ids")
            if raw_ids is None:
                id_items: list[Any] = []
            elif isinstance(raw_ids, (str, UUID)):
                id_items = [raw_ids]
            elif isinstance(raw_ids, list):
                id_items = raw_ids
            else:
                id_items = []
            repaired_ids: list[str] = []
            seen_ids: set[str] = set()
            for item in id_items:
                coerced = _coerce_or_repair_uuid(item, cands)
                if coerced is not None and coerced not in seen_ids:
                    seen_ids.add(coerced)
                    repaired_ids.append(coerced)
            sec_copy["citation_entry_ids"] = repaired_ids
            cleaned_sections.append(sec_copy)
        out["sections"] = cleaned_sections

    raw_takeaways = out.get("key_takeaways")
    if raw_takeaways is None:
        out["key_takeaways"] = []
    elif isinstance(raw_takeaways, list):
        out["key_takeaways"] = [
            str(item).strip() for item in raw_takeaways if item is not None and str(item).strip()
        ]

    raw_citations = out.get("citations")
    if raw_citations is None:
        out["citations"] = []
    elif isinstance(raw_citations, list):
        cleaned_citations: list[dict[str, Any]] = []
        for cit in raw_citations:
            if not isinstance(cit, dict):
                continue
            entry_id = _coerce_or_repair_uuid(cit.get("entry_id"), cands)
            if entry_id is None:
                continue
            raw_url = cit.get("url")
            url = raw_url.strip() if isinstance(raw_url, str) and raw_url.strip() else None
            cleaned_citations.append(
                {
                    "entry_id": entry_id,
                    "title": str(cit.get("title") or ""),
                    "url": url,
                }
            )
        out["citations"] = cleaned_citations

    return out


class LLMClient(Protocol):
    """Protocol for structured digest generation and streaming chat."""

    async def generate_digest(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> tuple[DashboardDigest, dict[str, int]]: ...

    def stream_chat(
        self,
        config: ResolvedLLMConfig,
        *,
        messages: list[dict[str, str]],
    ) -> AsyncIterator[str]: ...

    async def test_connection(
        self,
        config: ResolvedLLMConfig,
    ) -> tuple[bool, int, str | None]: ...


class LiteLLMClient:
    """Production LLM client using LiteLLM across OpenAI, Anthropic, Gemini, Ollama, vLLM."""

    def __init__(
        self,
        *,
        settings: Settings | None = None,
        resolver: ResolverFn | None = None,
    ) -> None:
        self._settings = settings
        self._resolver = resolver
        install_litellm_ssrf_transport_guard()

    async def _validate_outbound_config(self, config: ResolvedLLMConfig) -> tuple[str, ...]:
        cfg = self._settings or get_settings()
        allowed = cfg.allowed_llm_private_endpoints
        if config.base_url:
            try:
                await validate_llm_base_url(
                    config.base_url,
                    allowed_private_endpoints=allowed,
                    resolver=self._resolver,
                )
            except SSRFBlockedError as exc:
                raise LLMServiceError(f"LLM endpoint blocked by outbound policy: {exc}") from exc
        return allowed

    async def generate_digest(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> tuple[DashboardDigest, dict[str, int]]:
        allowed = await self._validate_outbound_config(config)
        kwargs: dict[str, Any] = {
            "model": config.litellm_model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            "response_format": {"type": "json_object"},
            "temperature": 0.2,
        }
        if config.api_key:
            kwargs["api_key"] = config.api_key
        if config.base_url:
            kwargs["api_base"] = normalize_llm_base_url(config.provider, config.base_url)

        allowed_token = _ACTIVE_ALLOWED_ENDPOINTS_VAR.set(allowed)
        resolver_token = _ACTIVE_RESOLVER_VAR.set(self._resolver)
        try:
            response = await litellm.acompletion(**kwargs)
        except SSRFBlockedError as exc:
            raise LLMServiceError(f"LLM endpoint blocked by outbound policy: {exc}") from exc
        except Exception as exc:
            if isinstance(exc.__cause__, SSRFBlockedError) or isinstance(
                exc.__context__, SSRFBlockedError
            ):
                raise LLMServiceError("LLM endpoint blocked by outbound policy.") from exc
            raise LLMServiceError(
                f"LLM request failed ({config.litellm_model}): {type(exc).__name__}"
            ) from exc
        finally:
            _ACTIVE_RESOLVER_VAR.reset(resolver_token)
            _ACTIVE_ALLOWED_ENDPOINTS_VAR.reset(allowed_token)

        choices = getattr(response, "choices", None) or []
        if not choices:
            raise LLMServiceError("LLM response did not contain any choices.")

        content = getattr(choices[0].message, "content", None)
        if not content or not isinstance(content, str):
            raise LLMServiceError("LLM response contained empty content.")

        data = _extract_json_object(content)
        candidate_ids = _extract_prompt_uuids(user_prompt)
        normalized = _normalize_raw_digest_payload(data, candidate_ids=candidate_ids)
        try:
            digest = DashboardDigest.model_validate(normalized)
        except Exception as exc:
            raise LLMServiceError(f"LLM digest failed schema validation: {exc}") from exc

        usage_obj = getattr(response, "usage", None)
        token_usage: dict[str, int] = {}
        if usage_obj is not None:
            for field_name in ("prompt_tokens", "completion_tokens", "total_tokens"):
                val = getattr(usage_obj, field_name, None)
                if isinstance(val, int):
                    token_usage[field_name] = val

        return digest, token_usage

    async def stream_chat(
        self,
        config: ResolvedLLMConfig,
        *,
        messages: list[dict[str, str]],
    ) -> AsyncIterator[str]:
        allowed = await self._validate_outbound_config(config)
        kwargs: dict[str, Any] = {
            "model": config.litellm_model,
            "messages": messages,
            "stream": True,
            "temperature": 0.3,
        }
        if config.api_key:
            kwargs["api_key"] = config.api_key
        if config.base_url:
            kwargs["api_base"] = normalize_llm_base_url(config.provider, config.base_url)

        allowed_token = _ACTIVE_ALLOWED_ENDPOINTS_VAR.set(allowed)
        resolver_token = _ACTIVE_RESOLVER_VAR.set(self._resolver)
        try:
            try:
                stream = await litellm.acompletion(**kwargs)
            except SSRFBlockedError as exc:
                raise LLMServiceError(f"LLM endpoint blocked by outbound policy: {exc}") from exc
            except Exception as exc:
                if isinstance(exc.__cause__, SSRFBlockedError) or isinstance(
                    exc.__context__, SSRFBlockedError
                ):
                    raise LLMServiceError("LLM endpoint blocked by outbound policy.") from exc
                raise LLMServiceError(
                    f"LLM streaming failed ({config.litellm_model}): {type(exc).__name__}"
                ) from exc

            async for chunk in stream:
                choices = getattr(chunk, "choices", None) or []
                if not choices:
                    continue
                delta = getattr(choices[0], "delta", None)
                content = getattr(delta, "content", None) if delta is not None else None
                if content:
                    yield str(content)
        finally:
            _ACTIVE_RESOLVER_VAR.reset(resolver_token)
            _ACTIVE_ALLOWED_ENDPOINTS_VAR.reset(allowed_token)

    async def test_connection(
        self,
        config: ResolvedLLMConfig,
    ) -> tuple[bool, int, str | None]:
        """Run a minimal completion to verify provider credentials and reachability."""
        start = time.perf_counter()
        try:
            allowed = await self._validate_outbound_config(config)
        except LLMServiceError as exc:
            elapsed_ms = int((time.perf_counter() - start) * 1000)
            return False, elapsed_ms, str(exc)

        kwargs: dict[str, Any] = {
            "model": config.litellm_model,
            "messages": [{"role": "user", "content": "Reply with OK."}],
            "max_tokens": 8,
            "temperature": 0.0,
        }
        if config.api_key:
            kwargs["api_key"] = config.api_key
        if config.base_url:
            kwargs["api_base"] = normalize_llm_base_url(config.provider, config.base_url)

        allowed_token = _ACTIVE_ALLOWED_ENDPOINTS_VAR.set(allowed)
        resolver_token = _ACTIVE_RESOLVER_VAR.set(self._resolver)
        start = time.perf_counter()
        try:
            await litellm.acompletion(**kwargs)
        except SSRFBlockedError as exc:
            elapsed_ms = int((time.perf_counter() - start) * 1000)
            return False, elapsed_ms, f"LLM endpoint blocked by outbound policy: {exc}"
        except Exception as exc:
            elapsed_ms = int((time.perf_counter() - start) * 1000)
            if isinstance(exc.__cause__, SSRFBlockedError) or isinstance(
                exc.__context__, SSRFBlockedError
            ):
                return False, elapsed_ms, "LLM endpoint blocked by outbound policy."
            return False, elapsed_ms, f"{type(exc).__name__}"
        finally:
            _ACTIVE_RESOLVER_VAR.reset(resolver_token)
            _ACTIVE_ALLOWED_ENDPOINTS_VAR.reset(allowed_token)
        elapsed_ms = int((time.perf_counter() - start) * 1000)
        return True, elapsed_ms, None

    async def generate_tags(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> list[str]:
        """Generate short topic tags using a small/mini LLM with outbound policy checks."""
        allowed = await self._validate_outbound_config(config)
        kwargs: dict[str, Any] = {
            "model": config.litellm_model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            "response_format": {"type": "json_object"},
            "max_tokens": 160,
            "temperature": 0.0,
        }
        if _should_disable_thinking_for_tagging(config):
            kwargs["extra_body"] = {"chat_template_kwargs": {"enable_thinking": False}}
        if config.api_key:
            kwargs["api_key"] = config.api_key
        if config.base_url:
            kwargs["api_base"] = normalize_llm_base_url(config.provider, config.base_url)

        allowed_token = _ACTIVE_ALLOWED_ENDPOINTS_VAR.set(allowed)
        resolver_token = _ACTIVE_RESOLVER_VAR.set(self._resolver)
        try:
            try:
                response = await litellm.acompletion(**kwargs)
            except litellm.BadRequestError:
                if "extra_body" not in kwargs:
                    raise
                retry_kwargs = {k: v for k, v in kwargs.items() if k != "extra_body"}
                response = await litellm.acompletion(**retry_kwargs)
        except SSRFBlockedError as exc:
            raise LLMServiceError(f"LLM endpoint blocked by outbound policy: {exc}") from exc
        except Exception as exc:
            if isinstance(exc.__cause__, SSRFBlockedError) or isinstance(
                exc.__context__, SSRFBlockedError
            ):
                raise LLMServiceError("LLM endpoint blocked by outbound policy.") from exc
            raise LLMServiceError(
                f"LLM tagging failed ({config.litellm_model}): {type(exc).__name__}"
            ) from exc
        finally:
            _ACTIVE_RESOLVER_VAR.reset(resolver_token)
            _ACTIVE_ALLOWED_ENDPOINTS_VAR.reset(allowed_token)

        choices = getattr(response, "choices", None) or []
        if not choices:
            return []
        content = getattr(choices[0].message, "content", None)
        if not content or not isinstance(content, str):
            return []

        cleaned_content = _THINK_BLOCK_RE.sub("", content).strip()
        if not cleaned_content:
            return []

        data = _extract_json_object(cleaned_content)
        raw_tags = data.get("tags")
        if not isinstance(raw_tags, list):
            return []
        return [item.strip() for item in raw_tags if isinstance(item, str) and item.strip()]
