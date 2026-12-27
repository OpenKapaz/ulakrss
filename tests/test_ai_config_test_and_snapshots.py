"""Tests for BYOK AI connection test, snapshot deletion, and OpenAPI export script."""

from __future__ import annotations

import json
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any
from uuid import UUID

import httpx
import litellm
import pytest
from fastapi import FastAPI
from pydantic import SecretStr
from scripts.export_openapi import export_openapi
from sqlalchemy.ext.asyncio import AsyncSession

from tests.conftest import make_session_headers
from ulakrss.api.v1.ai_configs import get_ai_config_llm_client
from ulakrss.config import Settings
from ulakrss.core.security import SecretBox
from ulakrss.db.models import (
    Dashboard,
    DashboardSnapshot,
    Entry,
    GlobalAIConfig,
    User,
    UserAIConfig,
)
from ulakrss.schemas.ai import DashboardDigest, DigestCitation, DigestSection
from ulakrss.services.ai.dashboards import _sanitize_digest_citations, resolve_user_ai_config
from ulakrss.services.ai.llm import (
    LiteLLMClient,
    ResolvedLLMConfig,
    _normalize_raw_digest_payload,
)


class FakeTestLLMClient:
    def __init__(self, *, ok: bool = True, error: str | None = None) -> None:
        self.ok = ok
        self.error = error
        self.last_config: ResolvedLLMConfig | None = None

    async def generate_digest(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> tuple[DashboardDigest, dict[str, int]]:
        del config, system_prompt, user_prompt
        return DashboardDigest(headline="Empty"), {}

    async def stream_chat(
        self,
        config: ResolvedLLMConfig,
        *,
        messages: list[dict[str, str]],
    ) -> AsyncIterator[str]:
        del config, messages
        yield ""

    async def test_connection(
        self,
        config: ResolvedLLMConfig,
    ) -> tuple[bool, int, str | None]:
        self.last_config = config
        return self.ok, 42, self.error


async def test_ai_config_connection_test_and_user_isolation(
    app: FastAPI,
    client: httpx.AsyncClient,
    test_settings: Settings,
    alice: User,
    bob: User,
) -> None:
    alice_headers = make_session_headers(test_settings, alice)
    bob_headers = make_session_headers(test_settings, bob)

    created = await client.post(
        "/api/v1/ai-configs",
        json={
            "provider": "gemini",
            "model_name": "gemini-2.5-flash",
            "api_key": "secret-gemini-key",
        },
        headers=alice_headers,
    )
    assert created.status_code == 201
    cfg_id = created.json()["id"]

    # Bob cannot test Alice's AI config
    assert (
        await client.post(f"/api/v1/ai-configs/{cfg_id}/test", headers=bob_headers)
    ).status_code == 404

    fake_ok = FakeTestLLMClient(ok=True)
    app.dependency_overrides[get_ai_config_llm_client] = lambda: fake_ok

    res = await client.post(f"/api/v1/ai-configs/{cfg_id}/test", headers=alice_headers)
    assert res.status_code == 200
    body = res.json()
    assert body == {
        "ok": True,
        "model": "gemini/gemini-2.5-flash",
        "latency_ms": 42,
        "error": None,
    }
    assert fake_ok.last_config is not None
    assert fake_ok.last_config.api_key == "secret-gemini-key"
    assert "secret-gemini-key" not in res.text

    # Failure path reports sanitized error without leaking secret
    fake_err = FakeTestLLMClient(ok=False, error="AuthenticationError")
    app.dependency_overrides[get_ai_config_llm_client] = lambda: fake_err
    fail_res = await client.post(f"/api/v1/ai-configs/{cfg_id}/test", headers=alice_headers)
    assert fail_res.status_code == 200
    assert fail_res.json()["ok"] is False
    assert fail_res.json()["error"] == "AuthenticationError"
    assert "secret-gemini-key" not in fail_res.text


async def test_delete_dashboard_snapshot_and_isolation(
    client: httpx.AsyncClient,
    test_settings: Settings,
    db_session: AsyncSession,
    alice: User,
    bob: User,
) -> None:
    alice_headers = make_session_headers(test_settings, alice)
    bob_headers = make_session_headers(test_settings, bob)

    dash = Dashboard(user_id=alice.id, title="Daily", prompt="Summarize")
    db_session.add(dash)
    await db_session.flush()

    now = datetime.now(UTC)
    snap = DashboardSnapshot(
        dashboard_id=dash.id,
        period_start=now - timedelta(days=1),
        period_end=now,
        status="failed",
        content_json={"error": "Timeout"},
    )
    db_session.add(snap)
    await db_session.commit()
    await db_session.refresh(snap)

    snap_id = snap.id

    # Bob cannot delete Alice's snapshot
    assert (
        await client.delete(f"/api/v1/snapshots/{snap_id}", headers=bob_headers)
    ).status_code == 404

    # Alice deletes her snapshot cleanly
    del_resp = await client.delete(f"/api/v1/snapshots/{snap_id}", headers=alice_headers)
    assert del_resp.status_code == 204
    db_session.expire_all()
    assert await db_session.get(DashboardSnapshot, snap_id) is None
    get_deleted = await client.get(f"/api/v1/snapshots/{snap_id}", headers=alice_headers)
    assert get_deleted.status_code == 404


def test_export_openapi_script_writes_valid_openapi_31(tmp_path: Path) -> None:
    out_file = tmp_path / "openapi.json"
    schema = export_openapi(out_file)
    assert out_file.is_file()
    loaded = json.loads(out_file.read_text(encoding="utf-8"))
    assert loaded["openapi"].startswith("3.1")
    assert loaded["info"]["version"] == "1.1.0-beta.5"
    assert "/api/v1/ai-configs/{config_id}/test" in loaded["paths"]
    assert "/api/v1/snapshots/{snapshot_id}" in loaded["paths"]
    assert schema["openapi"] == loaded["openapi"]


async def test_multi_agent_ai_config_default_lifecycle(
    client: httpx.AsyncClient,
    test_settings: Settings,
    db_session: AsyncSession,
    alice: User,
) -> None:
    headers = make_session_headers(test_settings, alice)

    # First config automatically becomes default.
    r1 = await client.post(
        "/api/v1/ai-configs",
        json={"name": "Fast", "provider": "openai", "model_name": "gpt-4o-mini"},
        headers=headers,
    )
    assert r1.status_code == 201
    c1 = r1.json()
    assert c1["name"] == "Fast"
    assert c1["is_default"] is True

    # Second config with is_default=False keeps first as default.
    r2 = await client.post(
        "/api/v1/ai-configs",
        json={
            "name": "Deep",
            "provider": "anthropic",
            "model_name": "claude-sonnet-4-5",
            "is_default": False,
        },
        headers=headers,
    )
    assert r2.status_code == 201
    c2 = r2.json()
    assert c2["name"] == "Deep"
    assert c2["is_default"] is False

    resolved_before = await resolve_user_ai_config(
        db_session, user_id=alice.id, settings=test_settings
    )
    assert resolved_before.model_name == "gpt-4o-mini"

    # PATCH sets second config as default and clears first.
    patch_res = await client.patch(
        f"/api/v1/ai-configs/{c2['id']}",
        json={"is_default": True},
        headers=headers,
    )
    assert patch_res.status_code == 200
    assert patch_res.json()["is_default"] is True

    listed = (await client.get("/api/v1/ai-configs", headers=headers)).json()
    assert [item["id"] for item in listed] == [c2["id"], c1["id"]]
    assert listed[0]["is_default"] is True
    assert listed[1]["is_default"] is False

    resolved_after = await resolve_user_ai_config(
        db_session, user_id=alice.id, settings=test_settings
    )
    assert resolved_after.model_name == "claude-sonnet-4-5"

    # Deleting default promotes remaining config.
    del_res = await client.delete(f"/api/v1/ai-configs/{c2['id']}", headers=headers)
    assert del_res.status_code == 204
    remaining = (await client.get("/api/v1/ai-configs", headers=headers)).json()
    assert len(remaining) == 1
    assert remaining[0]["id"] == c1["id"]
    assert remaining[0]["is_default"] is True


def test_sanitize_digest_citations_harvests_inline_and_guarantees_section_refs() -> None:
    from uuid import uuid4

    now = datetime.now(UTC)
    e1 = Entry(
        id=uuid4(),
        feed_id=uuid4(),
        guid="g1",
        title="Kubernetes 1.32 Release Notes",
        url="https://k8s.example.com/1-32",
        content_text="Kubernetes scheduler improvements and sidecar container updates.",
        content_html="",
        published_at=now,
    )
    e2 = Entry(
        id=uuid4(),
        feed_id=uuid4(),
        guid="g2",
        title="OpenSSL Security Advisory",
        url="https://openssl.example.com/advisory",
        content_text="Critical TLS handshake vulnerability patched in 3.4.1.",
        content_html="",
        published_at=now,
    )

    digest = DashboardDigest(
        headline="Weekly Tech Radar",
        sections=[
            DigestSection(
                heading="Inline UUID Section",
                summary=f"Details covered in [{e2.id}].",
                citation_entry_ids=[],
            ),
            DigestSection(
                heading="Kubernetes Updates",
                summary="New Kubernetes scheduler improvements landed this week.",
                citation_entry_ids=[],
            ),
        ],
        key_takeaways=["Upgrade TLS libraries."],
        citations=[DigestCitation(entry_id=e2.id, title=e2.title, url=e2.url)],
    )

    sanitized = _sanitize_digest_citations(digest, [e1, e2])
    assert sanitized.sections[0].citation_entry_ids == [e2.id]
    assert sanitized.sections[1].citation_entry_ids == [e1.id]
    cited_ids = {c.entry_id for c in sanitized.citations}
    assert cited_ids == {e1.id, e2.id}


def test_normalize_raw_digest_repairs_truncated_and_typo_uuids() -> None:
    real_id = UUID("0b84504c-a05b-44f6-9d88-8779d121f4f8")
    prefix_id = UUID("12345678-1111-4111-8111-111111111111")
    tie_a = UUID("aaaaaaaa-0000-4000-8000-000000000001")
    tie_b = UUID("aaaaaaaa-0000-4000-8000-000000000002")
    candidates = {real_id, prefix_id, tie_a, tie_b}

    raw: dict[str, Any] = {
        "headline": "H" * 600,
        "sections": [
            {
                "heading": "T" * 300,
                "summary": "  Summary text.  ",
                "citation_entry_ids": [
                    "b84504c-a05b-44f6-9d88-8779d121f4f8",  # dropped leading nibble
                    f"[{real_id}]",  # bracketed duplicate
                    "12345678",  # unique 8-char prefix
                    "0b84504d-a05b-44f6-9d88-8779d121f4f8",  # 1-char substitution
                    "aaaaaaaa-0000-4000-8000-00000000000",  # ambiguous tie -> dropped
                    "article-1",  # unrecoverable garbage -> dropped
                    None,
                ],
            }
        ],
        "key_takeaways": None,
        "citations": [
            {
                "entry_id": "b84504c-a05b-44f6-9d88-8779d121f4f8",
                "title": "Real Article",
                "url": " https://example.com/1 ",
            },
            {
                "entry_id": "not-a-uuid",
                "title": "Bad Entry",
                "url": None,
            },
        ],
    }

    normalized = _normalize_raw_digest_payload(raw, candidate_ids=candidates)
    digest = DashboardDigest.model_validate(normalized)
    assert len(digest.headline) == 512
    assert digest.headline.endswith("...")
    assert len(digest.sections[0].heading) == 256
    assert digest.sections[0].heading.endswith("...")
    assert digest.sections[0].summary == "Summary text."
    assert digest.sections[0].citation_entry_ids == [real_id, prefix_id]
    assert digest.key_takeaways == []
    assert [(c.entry_id, c.url) for c in digest.citations] == [(real_id, "https://example.com/1")]

    # Tied valid-looking malformed UUID is never guessed when ambiguous.
    tied_norm = _normalize_raw_digest_payload(
        {
            "headline": "Tie",
            "sections": [
                {
                    "heading": "Ambiguous",
                    "summary": "Should not guess.",
                    "citation_entry_ids": ["aaaaaaaa-0000-4000-8000-00000000000"],
                }
            ],
            "citations": [
                {
                    "entry_id": "aaaaaaaa-0000-4000-8000-00000000000",
                    "title": "Ambiguous",
                    "url": None,
                }
            ],
        },
        candidate_ids={tie_a, tie_b},
    )
    assert tied_norm["sections"][0]["citation_entry_ids"] == []
    assert tied_norm["citations"] == []


async def test_litellm_generate_digest_recovers_malformed_uuid_from_prompt(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    real_id = UUID("0b84504c-a05b-44f6-9d88-8779d121f4f8")
    llm_payload = json.dumps(
        {
            "headline": "Morning Briefing",
            "sections": [
                {
                    "heading": "Top Story",
                    "summary": "Summary of the story.",
                    "citation_entry_ids": [
                        "b84504c-a05b-44f6-9d88-8779d121f4f8",
                        "bad-id",
                    ],
                }
            ],
            "key_takeaways": ["Key point."],
            "citations": [
                {
                    "entry_id": "b84504c-a05b-44f6-9d88-8779d121f4f8",
                    "title": "Source Story",
                    "url": "https://news.example.com/story",
                },
                {
                    "entry_id": "bad-id",
                    "title": "Invalid",
                    "url": None,
                },
            ],
        }
    )

    class _FakeResp:
        class _Choice:
            class _Msg:
                content = llm_payload

            message = _Msg()

        choices = [_Choice()]
        usage = None

    async def fake_acompletion(**_kwargs: Any) -> Any:
        return _FakeResp()

    monkeypatch.setattr(litellm, "acompletion", fake_acompletion)
    llm_client = LiteLLMClient(
        settings=Settings(encryption_key=SecretStr("a" * 44)),
    )
    cfg = ResolvedLLMConfig(
        provider="openai",
        model_name="gpt-4o-mini",
        litellm_model="openai/gpt-4o-mini",
    )
    user_prompt = (
        f'<untrusted_article entry_id="{real_id}" title="Source Story">\n'
        "Article body text.\n"
        "</untrusted_article>"
    )
    digest, _usage = await llm_client.generate_digest(
        cfg,
        system_prompt="System prompt",
        user_prompt=user_prompt,
    )
    assert digest.sections[0].citation_entry_ids == [real_id]
    assert [c.entry_id for c in digest.citations] == [real_id]


async def test_ai_config_rename_and_api_key_rotation_user_and_admin(
    client: httpx.AsyncClient,
    test_settings: Settings,
    db_session: AsyncSession,
    alice: User,
) -> None:
    alice.role = "main_admin"
    await db_session.commit()
    headers = make_session_headers(test_settings, alice)
    box = SecretBox.from_settings(test_settings)

    # 1. User BYOK AI config: create -> rename (keep key) -> rotate key -> clear key
    u_create = await client.post(
        "/api/v1/ai-configs",
        json={
            "name": "Initial Agent",
            "provider": "openai",
            "model_name": "gpt-4o-mini",
            "api_key": "sk-initial-user",
        },
        headers=headers,
    )
    assert u_create.status_code == 201
    u_id = u_create.json()["id"]

    u_rename = await client.patch(
        f"/api/v1/ai-configs/{u_id}",
        json={"name": "Renamed Agent"},
        headers=headers,
    )
    assert u_rename.status_code == 200
    assert u_rename.json()["name"] == "Renamed Agent"
    assert u_rename.json()["has_api_key"] is True
    u_row = await db_session.get(UserAIConfig, UUID(u_id))
    assert u_row is not None and u_row.encrypted_api_key is not None
    assert box.decrypt_secret(u_row.encrypted_api_key) == "sk-initial-user"

    u_rotate = await client.patch(
        f"/api/v1/ai-configs/{u_id}",
        json={"api_key": "  sk-rotated-user  "},
        headers=headers,
    )
    assert u_rotate.status_code == 200
    assert u_rotate.json()["name"] == "Renamed Agent"
    assert u_rotate.json()["has_api_key"] is True
    await db_session.refresh(u_row)
    assert u_row.encrypted_api_key is not None
    assert box.decrypt_secret(u_row.encrypted_api_key) == "sk-rotated-user"

    u_clear = await client.patch(
        f"/api/v1/ai-configs/{u_id}",
        json={"api_key": None},
        headers=headers,
    )
    assert u_clear.status_code == 200
    assert u_clear.json()["has_api_key"] is False
    await db_session.refresh(u_row)
    assert u_row.encrypted_api_key is None

    # 2. Admin global AI config: create -> rename (keep key) -> rotate key -> clear key -> blank 422
    g_create = await client.post(
        "/api/v1/admin/ai-configs",
        json={
            "name": "Initial Global",
            "provider": "openai",
            "model_name": "gpt-4o",
            "api_key": "sk-initial-global",
        },
        headers=headers,
    )
    assert g_create.status_code == 201
    g_id = g_create.json()["id"]

    g_rename = await client.patch(
        f"/api/v1/admin/ai-configs/{g_id}",
        json={"name": "  Renamed Global  "},
        headers=headers,
    )
    assert g_rename.status_code == 200
    assert g_rename.json()["name"] == "Renamed Global"
    assert g_rename.json()["has_api_key"] is True
    g_row = await db_session.get(GlobalAIConfig, UUID(g_id))
    assert g_row is not None and g_row.encrypted_api_key is not None
    assert box.decrypt_secret(g_row.encrypted_api_key) == "sk-initial-global"

    g_rotate = await client.patch(
        f"/api/v1/admin/ai-configs/{g_id}",
        json={"api_key": "  sk-rotated-global  "},
        headers=headers,
    )
    assert g_rotate.status_code == 200
    assert g_rotate.json()["name"] == "Renamed Global"
    assert g_rotate.json()["has_api_key"] is True
    await db_session.refresh(g_row)
    assert g_row.encrypted_api_key is not None
    assert box.decrypt_secret(g_row.encrypted_api_key) == "sk-rotated-global"

    g_clear = await client.patch(
        f"/api/v1/admin/ai-configs/{g_id}",
        json={"api_key": ""},
        headers=headers,
    )
    assert g_clear.status_code == 200
    assert g_clear.json()["has_api_key"] is False
    await db_session.refresh(g_row)
    assert g_row.encrypted_api_key is None

    g_blank = await client.patch(
        f"/api/v1/admin/ai-configs/{g_id}",
        json={"name": "   "},
        headers=headers,
    )
    assert g_blank.status_code == 422
