# Changelog

All notable changes to **UlakRSS** will be documented in this file.

This project adheres to [Semantic Versioning (SemVer 2.0.0)](https://semver.org/) and follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.1.0-beta.5] - 2026-12-27

### Added
- **Combined YAKE + AI Tagging Mode (`"both"`):** Added `"both"` (**Both (YAKE + AI)**) across backend global system policy, AI groups, user settings, ingestion, single-article retag, recent retag, and batched full retag, combining up to `max_tags` from each source (AI first, deduplicated case-insensitively) with automatic YAKE fallback on AI errors, plus Web UI (`SettingsView`, `AdminView`) and Flutter mobile (`AiSettingsScreen`) controls (#70).
- **Edit AI Agent Labels & Rotate/Clear API Keys:** Added full editing support for existing user BYOK AI agents and admin Global AI Providers — renaming labels, updating endpoints/models/default flag, rotating encrypted API keys (trimmed, blank keeps existing), or removing stored keys — via shadcn `Dialog` modals in Web UI and `_AiConfigEditorSheet` in Flutter mobile, with backend trimming and `422` rejection for blank global provider labels (#71).

## [1.1.0-beta.4] - 2026-12-27

### Added
- **Single-Article Retag:** Added `POST /api/v1/entries/{entry_id}/retag` (resolving the user's active YAKE or AI policy with automatic YAKE fallback) and a **Retag** button in the Reader article header bar that updates article tags and refreshes the Tag Cloud immediately (#68).
- **Queued Batched Full Retag (`0003_retag_jobs`):** Added dual-DB `RetagJob` table and Alembic migration, `POST /api/v1/ai-configs/tagging/retag-all` (`202 Accepted`, deduped while active, default `batch_size=15`, available for both independent and admin-managed users), batched worker cycle (`run_retag_cycle`) with cursor checkpointing, stale-lease re-queueing, and 1s yield between batches, Action Queue visibility (`retag_batch`) + mid-run cancellation, **Queue Full Retag (All Articles)** in Settings, **Retag** badge in Web UI `QueueView`, and tag icon in Mobile `QueueScreen` (#68).

## [1.1.0-beta.3] - 2026-12-27

### Added
- **Reader & Feeds Full Pagination:** Added optional `page` and `total_count` support on `GET /api/v1/entries` (preserving cursor pagination for mobile/MCP clients) and built reusable `PaginationControls` with **First**, **Previous**, **Next**, and **Last** controls, always-visible first/last page numbers, and direct jump-to-page input across Reader and Feeds (#65).

### Fixed
- **AI Tagging Non-Thinking Mode & YAKE Fallback:** Scoped `extra_body={"chat_template_kwargs": {"enable_thinking": False}}` and `temperature=0.0` strictly to `LiteLLMClient.generate_tags()` for OpenAI-compatible/local endpoints (with automatic single retry without `extra_body` on `BadRequestError`, `<think>` block stripping, strict `list[str]` validation, default user AI config ordering, and YAKE fallback on errors or empty results for both global and per-user tagging) (#66).

## [1.1.0-beta.2] - 2026-12-24

### Fixed
- **LLM Digest Malformed Citation UUID Repair:** Added pre-validation normalization in `LiteLLMClient.generate_digest()` to repair uniquely matchable LLM UUID typos (e.g., dropped leading hex character like `b84504c-...`), drop unrecoverable or ambiguous IDs, normalize `null` list fields, and truncate overlong `headline`/`heading` strings instead of failing snapshot validation; added verbatim 36-char UUID guidance to `DASHBOARD_SYSTEM_PROMPT` (#62).
- **Web UI Combobox / Dropdown Text Clipping:** Fixed Radix `ScrollArea` viewport (`max-h-[inherit]`, `[&>div]:block!`, `[&>div]:min-w-0`) and updated `Combobox`, `FeedCombobox`, and `ModelSelector` with wider responsive popovers, single-scroller `CommandList`, scrollbar spacing, and wrapped labels/descriptions (#63).

### Changed
- **Mini Icon-Only Collapsible Sidebar:** Upgraded Web UI `Sidebar` from off-canvas hide to `collapsible="icon"` (`3.5rem` rail) with centered logo mark, hidden group labels/badges when collapsed, right-side tooltips with counts on desktop collapse, and centered Logout button (#63).

## [1.1.0-beta.1] - 2026-12-23

### Added
- **Reader `shadcn/typeset` Typography:** Installed `shadcn/typeset` (`web/src/typeset.css`) with self-hosted `@fontsource-variable/manrope`, `@fontsource-variable/oxanium`, and `@fontsource-variable/jetbrains-mono` fonts (CSP-safe, bundled in Vite assets) and wrapped Reader article content in `.typeset.typeset-docs` (#59).
- **Agent Chat Markdown (`react-markdown` + `.typeset-chat`):** Rendered live and archived assistant messages in `ChatView` with `react-markdown` and `remark-gfm` inside a compact `.typeset-chat` preset (`14px`, leading `1.65`, flow `0.75em`), keeping raw HTML escaped and restricting links to `http:`, `https:`, and `mailto:` opening in a new tab (#60).

### Changed
- **Removed Legacy `.rss-prose` Rules:** Replaced custom Reader `.rss-prose` typography styles with `shadcn/typeset` (#59).

## [1.1.0-beta] - 2026-12-23

### Added
- **Multi-Agent BYOK Defaults (`0002_user_ai_config_default`):** Added optional `name` and `is_default` columns on `user_ai_configs` (dual-DB Alembic batch migration), auto-defaulting the first saved agent, enforcing a single default per user, promoting the next remaining agent on delete, and adding a **Default** badge + **Set Default** action in `SettingsView` (#54, #55).
- **Hideable shadcn `Sidebar` & Sonner `Toast`:** Replaced the static sidebar and inline notice banner in `App.tsx` with a collapsible shadcn `Sidebar` (`Ctrl/Cmd+B`, mobile `Sheet`, persisted open state) and Sonner `Toaster` notifications across all actions including dashboard refresh and PDF archiving (#55, #56).
- **Tools → OPML Import / Export:** Moved OPML 2.0 upload, XML import, and export into a dedicated `OpmlView` under a new **Tools** sidebar section below **System** (#55).
- **Agentic Chat Overhaul:** Rebuilt `ChatView` with shadcn AI `Conversation`, `Message`, `PromptInput`, provider-grouped `ModelSelector`, **Scope** `Popover`, and right-side **Archives** `Drawer` rendering read-only transcripts with `InlineCitation` and `ScrollArea` (#57).
- **Smart Dashboard `InlineCitation` Cards:** Guaranteed every digest section card references at least one valid source (prompt rule + inline UUID harvesting + token-overlap fallback) and rendered interactive `InlineCitation` hover-card carousels on every section card (#54, #56).

### Changed
- **Reader `ScrollArea`, `Combobox` & Cursor `Pagination`:** Switched Reader's article list, reading pane, and Tag Cloud list to shadcn `ScrollArea`, replaced Feed/Niche/Category `<select>` dropdowns with `Combobox`, and replaced **Load more** with cursor-stack shadcn `Pagination` (#56).
- **Feeds `Sheet` & `Pagination`:** Moved **Add RSS / Atom Feed** into a right-side shadcn `Sheet` triggered by **Add Feed** and added search + shadcn `Pagination` for subscriptions and shared niche feeds (#56).
- **Full `Combobox` Migration:** Replaced every remaining raw `<select>` element in `SettingsView`, `AdminView`, `DashboardsView`, and `ReaderView` (plus upgraded `FeedCombobox` to shadcn `Popover` + `Command` + `ScrollArea`) (#55, #56).

## [1.0.0-beta.4] - 2026-12-22

### Fixed
- **WeasyPrint 70.0 PDF Archiving Crash:** Added `SSRFSafeWeasyPrintURLFetcher` (returning `URLFetcherResponse` with `_fail_on_errors = False`) and `build_weasyprint_url_fetcher()`, and updated `WeasyPrintRenderer.render_entry_pdf()` to share a scoped SSRF-safe `httpx.Client` across live-page fetching and PDF subresource fetching (#52).

## [1.0.0-beta.3] - 2026-12-22

### Added
- **Mobile Version Mismatch Warning:** Added background `GET /api/v1/health` probing in `AuthController` (`refreshServerHealth`), a **Settings** bottom-nav dot badge, a warning banner with a **Download update** link to GitHub Releases when app and server versions differ, a **Server version** row, and pull-to-refresh in Settings.
- **Mobile Agent Chat AI Provider Selector:** Added an **AI Provider** selector in **Chat → Scope** (`ai_config_id`) plus an active provider pill in the chat scope strip.

### Fixed
- **Mobile Agent Chat SSE & Error Handling:** Extracted streamed FastAPI JSON error details via `ApiException.fromDioExceptionAsync`, ensured unexpected stream/decode errors render inline error bubbles and always clear `isStreaming`, hardened `SseClient` with `Utf8Decoder(allowMalformed: true)`, retry-safe `<dynamic>` responses (fixing `AuthInterceptor` 401 refresh retries), `'Accept-Encoding': 'identity'`, and explicit `'Content-Type': 'application/json'`.
- **Chat History & Sign-Out Isolation:** Sanitized outgoing chat `history` (dropping empty/error turns, avoiding consecutive `user` turns, capping length) and invalidated user-scoped Riverpod providers on sign-out/server change so stale sessions never leak across accounts.

## [1.0.0-beta.2] - 2026-12-22

### Added
- **Backend Mobile OIDC Discovery:** Added `GET /api/v1/auth/mobile/oidc/config` returning authorization endpoint, client ID, scopes, and allowed mobile redirect URIs.
- **Mobile Reader Typography & Offline Mode:** Added persisted `Aa` reader typography controls (`Sans`/`Serif`/`Mono`, font size, line spacing), atomic local offline caching for Reader articles and Smart Dashboards digests, queued offline read/star mutation sync, and compact offline status banners.
- **Android Share-Sheet Feed Receiver & Signed Release APKs:** Added Android `ACTION_SEND` (`text/plain`) receiver to auto-discover shared URLs in `AddFeedSheet`, automated signed Android APK + SHA-256 checksum uploads to `v*` GitHub Releases, and added an unsigned iOS CI verification workflow.

## [1.0.0-beta.1] - 2026-12-22

### Added
- **Flutter Mobile Companion App (`org.openkapaz.ulakrss`):** Added the Android-first, iOS-ready Flutter app under `mobile/` with server setup + `/api/v1/health` check, OIDC PKCE (`ulakrss://auth/callback`) & PAT auth (`flutter_secure_storage`), single-flight rotating refresh token interceptor, Smart Dashboards with SSE live refresh/Meta-Digest/reorder/citations, cursor-paginated Reader with HTML view & PDF archiving, Niches CRUD + invite-based sharing, Agent Chat SSE + read-only archives, Feeds/OPML, Action Queue + cancel, AI/PAT Settings, Android release signing config, and GitHub Actions Android CI workflow.

### Changed
- **Organization Migration (`OpenKapaz`):** Migrated repository URLs, GHCR container images (`ghcr.io/openkapaz/ulakrss`), Helm chart publishing (`https://openkapaz.github.io/ulakrss` & `oci://ghcr.io/openkapaz/charts/ulakrss`), `Chart.yaml` maintainer metadata, and mobile app IDs to the `OpenKapaz` GitHub organization.

## [1.0.0-beta] - 2026-12-16

### Milestone
- **First Beta Release (`1.0.0-beta`):** Validated end-to-end on Kubernetes (`k3s`) with PostgreSQL 16 (`tsvector` FTS, `JSONB`, `FOR UPDATE SKIP LOCKED`), standalone `ulakrss-mcp`, and opt-in per-component ingress `NetworkPolicy` isolation. Beginning with `1.0.0-beta`, incremental Alembic migrations and breaking-change tracking apply for future schema changes.

### Security & Hardening
- **Content-Security-Policy:** Added a default `Content-Security-Policy` header in `SecurityHeadersMiddleware` across both `ulakrss-api` and `ulakrss-web`.
- **Tighter Default Auth Rate Limit:** Lowered `auth_rate_limit_max_attempts` default from `10` to `5` per 300s window.

### Fixed
- **Helm `--reuse-values` Nil Pointer (`networkpolicy-ingress.yaml`):** Guarded nested `networkPolicy.ingress.{web,api,mcp}` dictionaries with `default dict` so upgrades from older releases or partial overrides render cleanly.
- **Shared Niche PDF Archive & Queue Parity:** Updated `archives.py`, `queue.py`, and `cancel_entry_archive` to use `get_user_accessible_feed_ids` so accepted shared Niche recipients can trigger, download, and manage PDF archives for shared niche entries.
- **SPA Deep-Link Routing (`ulakrss-web`):** Added safe SPA fallback in `web_app.py` (with path-traversal protection and 404s for missing static assets and `/api/*` or `/mcp/*` routes) so refreshing on deep routes like `/niches` serves `index.html` cleanly.

## [0.9.1-alpha] - 2026-12-14

### Changed
- **Default Landing Tab:** Made **Smart Dashboards** the default initial page on load/refresh in `App.tsx`.
- **Searchable Multi-Select `FeedCombobox`:** Added `FeedCombobox` (`web/src/components/FeedCombobox.tsx`) replacing regular feed checkboxes in `NichesView` and raw feed button walls in `DashboardsView` and `ChatView`.

### Fixed
- **Dialog & Page Horizontal Overflow:** Added `overflow-x-hidden` and CSS Grid `min-w-0` constraints to `DialogContent`, `NichesView`, `DashboardsView`, and `<main>` so modals and long feed titles/URLs never trigger horizontal bottom scrollbars.

## [0.9.0-alpha] - 2026-12-14

### Added
- **Niches & Invite-Based Multi-User Sharing:** Added **Niches** (`niches` & `niche_shares` tables, `/api/v1/niches` endpoints, and `NichesView`) allowing users to group feeds dynamically by individual feeds, categories, and/or tags—automatically including new feeds added to matching categories or tagged articles.
- **Multi-User Invite Flow & Owner-Only Governance:** Niche owners can invite multiple users by email/ID and revoke shares at any time, while recipients receive pending invites they can accept or decline without gaining edit/delete/share permissions.
- **Reader & Feeds Integration:** Added Niche filtering and shared-niche feed access in `ReaderView`, `GET /api/v1/entries` (`niche_id`), `SearchRepository`, and a read-only **Feeds from Shared Niches** section in `FeedsView`.

## [0.8.0-alpha] - 2026-12-14

### Added
- **Smart Dashboard Reordering & Default Landing Meta-Digest:** Added drag-and-drop dashboard reordering (`PUT /api/v1/dashboards/reorder`), a configurable **Default Landing Dashboard** (`is_default_landing`) that opens automatically on launch, and **Meta-Digest** roll-up (`source_dashboard_ids`) that synthesizes selected dashboards' latest completed digests.
- **Reader Category Filter & Multi-Select Tag Cloud Modal:** Added category dropdown filtering in `ReaderView`, replaced the single-tag dropdown with a searchable multi-tag **Tag Cloud** pop-up modal, and added multi-tag `tags` query support on `GET /api/v1/entries`.
- **Persistent Chat Archives Sidebar:** Added a persistent split-view sidebar in `ChatView` listing read-only archived chats alongside the live ephemeral chat for instant viewing.
- **OPML File Upload:** Added an `.opml` / `.xml` file picker upload button alongside the raw OPML paste box in `FeedsView`.

### Fixed
- **Per-Dashboard Queued Refresh Digest:** Replaced the global refresh busy lock in `DashboardsView` with per-dashboard queue tracking and `"In Queue"` / `"Generating"` badges so multiple dashboards can be refreshed independently.

## [0.7.0-alpha] - 2026-12-13

### Added
- **Opt-In Per-Component Helm Ingress NetworkPolicies (`networkpolicy-ingress.yaml`):** Added separate chart-managed ingress policies (`<fullname>-web-ingress`, `<fullname>-api-ingress`, `<fullname>-mcp-ingress`) kept off by default (`networkPolicy.ingress.enabled: false`) for safe upgrades, targeting each component's container port (`8080`/`8000`/`8001`).
- **Explicit Ingress Peers & MCP Internal Path:** Added `networkPolicy.ingress.controllerPeers` (never inferred from `ingressClassName`) with a k3s/Traefik example placing `namespaceSelector` and `podSelector` in the same peer entry, explicit same-release MCP → API ingress rule when `mcp.enabled=true`, proxy trust boundary documentation (`trustedProxyIps` vs `NetworkPolicy` vs load balancer SNAT), and Helm template rendering tests (`tests/test_helm_networkpolicy.py`).

## [0.6.0-alpha] - 2026-12-12

### Added
- **Opt-In Read-Only Chat Archiving:** Agent chats remain ephemeral by default; clicking **Archive Chat** (`POST /api/v1/chat/archives`) saves a read-only transcript accessible from **Archives** in `ChatView` (viewable and deletable, never resumable as another chat).
- **Smart Dashboard Category & Tag Scoping:** Added `categories` and `tags` scoping to Smart Dashboards (`DashboardCreate` / `DashboardUpdate` / `fetch_dashboard_entries` + `DashboardsView` modal chips and custom tag input) alongside individual feed selection.

## [0.5.0-alpha] - 2026-12-12

### Added
- **Selectable AI Provider Dropdown:** Replaced the free-text provider input in both personal **Settings** (`SettingsView`) and **Admin → Global AI Providers** (`AdminView`) with a curated provider `<select>` dropdown (`OpenAI / OpenAI-Compatible`, `Anthropic`, `Google Gemini`, `Ollama`, `OpenRouter`, `Groq`, `Mistral AI`, `DeepSeek`, `xAI`, `Azure OpenAI`, `AWS Bedrock`, `Custom OpenAI-Compatible`) and dynamic Base URL placeholders.
- **Automatic `/v1` Base URL Suffix:** Automatically appends `/v1` when missing on root-path URLs for OpenAI-compatible providers (`openai`, `openai_compatible`, `vllm`, `litellm`, `groq`, `deepseek`, `xai`) both on save (`POST`/`PATCH`) and at runtime in `LiteLLMClient`.

## [0.4.0-alpha] - 2026-12-10

### Added
- **Action Queue Web UI & Mid-Run Cancellation:** Added a dedicated **Queue** sidebar tab (`QueueView`) with a live active-job badge, status filters, auto-polling, and one-click mid-run cancellation (`GET /api/v1/queue`, `POST /api/v1/queue/{kind}/{id}/cancel`, `POST /api/v1/snapshots/{id}/cancel`) for AI dashboard digests and PDF archives. Cancelled jobs clear their worker `claim_token` lease so late results are discarded and SSE streams close cleanly.
- **Refresh Digest 3s Cooldown & Deduplication:** Added a synchronous click lock and 3-second animated cooldown countdown on the **Refresh Digest** button (`DashboardsView`), backed by server-side deduplication of active (`pending`/`generating`) on-demand snapshots.
- **Classic Helm Repository & Artifact Hub Integration:** Added GitHub Pages Helm chart repository publishing (`https://mmtechslv.github.io/ulakrss`), Artifact Hub Verified Publisher metadata (`charts/artifacthub-repo.yml` + `Chart.yaml` annotations), and automated dual app (`v*`) / Helm chart (`ulakrss-*`) GitHub Releases.

### Fixed
- **YAKE Auto-Tagging:** Stripped URLs and RSS link-aggregator boilerplate (`Article URL:`, `Comments URL:`, `Points:`, `# Comments:`) before keyword extraction in `extract_tags_yake` (`src/ulakrss/services/tagging.py`).
- **Helm Config/Secret Rollouts:** Added `checksum/config` and `checksum/secret` pod template annotations to `deployment-api.yaml` and `deployment-worker.yaml` so `helm upgrade` rolls pods automatically when config or secrets change.

## [0.3.0-alpha] - 2026-12-10

### Added
- **Standalone Zero-Secret MCP Container/Pod (`ulakrss.mcp.app:app`):** Separated MCP from the main `api` process into an isolated container/Deployment that holds zero DB credentials, zero `ENCRYPTION_KEY`, and zero OIDC/admin secrets, forwarding caller Bearer PATs exclusively to `api` over internal HTTP (`ULAKRSS_API_URL`, `GET /api/v1/auth/mcp-check`, `POST /api/v1/dashboards/adhoc-digest`).
- **Dedicated Zero-Secret Web UI Pod & Split Ingresses (`ulakrss.web_app:app`):** Added a static Web UI Deployment (`web.enabled=true`) serving only `web/dist` and runtime `/config.js`, keeping `/api/v1/*`, `/docs`, and `/mcp` physically unreachable from the main `ingress`. Added separate opt-in `apiIngress` and `mcp.ingress` Helm resources, `API_PUBLIC_URL`, `SESSION_COOKIE_DOMAIN`, `ENABLE_API_DOCS`, and strict zero-trust `NetworkPolicy` isolation for `mcp` and `web` pods.
- **CI/CD & OCI Publishing:** Re-enabled automated GitHub Actions CI (SQLite + PostgreSQL 16 + `bun` + Helm + Docker), added multi-arch (`linux/amd64`, `linux/arm64`) GHCR container image publishing (`ghcr.io/mmtechslv/ulakrss`), and added OCI Helm chart publishing (`oci://ghcr.io/mmtechslv/charts/ulakrss`).
- **Documentation:** Reorganized `README.md` for self-hosters, added `CONTRIBUTING.md`, `ROADMAP.md`, `docs/ARCHITECTURE.md` (with Mermaid diagrams), and `charts/ulakrss/README.md`.

### Fixed
- **PostgreSQL Migrations:** Switched `alembic/env.py` to transaction-scoped `pg_advisory_xact_lock` inside `context.begin_transaction()` to serialize concurrent Kubernetes initContainers without interfering with externally managed SQLAlchemy transactions.

## [0.2.0-alpha] - 2026-12-10

### Added
- **Automatic News Tagging (`yake` + Optional Mini AI Model):** Automatically tags fetched articles during ingestion using local YAKE keyword extraction by default or an optional small/mini LLM (with YAKE fallback), plus per-user tag overrides (`user_entry_states.ai_tags`), Reader `#tag` filter/pills, and re-tagging endpoints.
- **Global Admin AI Providers, Dedicated AI Groups & BYOK Lockout:** Admin-managed `global_ai_configs`, system tagging policy (`system_settings`), dedicated `ai_groups`, and `ai_managed_by_admin` lockout that routes managed users to admin-configured models while hiding/locking personal BYOK setup (`403 Forbidden`).
- **Smart Multi-Week Agent Chat Retrieval:** Dual-DB OR-BM25 search (`match_any=True`), stopword stripping, natural-language timeframe inference (up to 90d), tag-aware matching + explicit `#tag` scoping in Chat UI, chronological weekly bucket spreading (`limit=30`), and sanitized `tags` attributes on `<untrusted_article>` XML blocks.
- **shadcn/ui Web UI & Brand Logo:** Rebuilt Web UI with Tailwind CSS v4 + shadcn/ui components, dark/light theme support, and custom UlakRSS branding.
- **Admin Auth, Diagnostics & Hardening:** IP-restricted local `main_admin` password login (`/admin/login`) with max-1 OIDC admin delegation, feed-health & worker diagnostics tab, auth endpoint rate limiting, SSE-safe security headers, worker stale-job recovery, and `fetch_locked_until` feed claim leases.

### Fixed
- **Security & Reliability:** Enforced outbound SSRF checks on LLM base URLs/redirects, atomic rotating refresh token consumption, strict `TRUSTED_PROXY_IPS` client IP extraction, and WeasyPrint archive SSRF/streaming hardening.
- **Packaging & Linux Docker:** Anchored `/lib/` in `.gitignore` so `web/src/lib/utils.ts` is tracked, switched `docker-compose.yml` to a named `ulakrss_data` volume for non-root Linux (`uid 10001`) permissions, and set `LITELLM_LOCAL_MODEL_COST_MAP=True` in `Dockerfile`.

## [0.1.0-alpha] - 2026-12-09

### Added
- **Core RSS & Dual-DB Engine:** Async FastAPI + SQLAlchemy 2.0 backend with full SQLite (WAL + FTS5) and PostgreSQL (`asyncpg` + `tsvector` GIN + `FOR UPDATE SKIP LOCKED`) parity and Alembic batch migrations (`0001_initial_schema`, `0002_refresh_tokens`).
- **Security Controls:** SSRF-safe HTTP fetching with per-hop redirect validation, `nh3` server-side HTML sanitization with 1×1 tracking-pixel removal, Fernet-encrypted secrets at rest, SHA-256 PAT hashing, and `<untrusted_article>` XML prompt-injection guardrails.
- **Multi-Client Authentication:** OIDC Discovery + Authorization Code + PKCE + JIT user provisioning, `HttpOnly` encrypted web sessions, scoped Personal Access Tokens (PATs), and Flutter/mobile JWT + rotating refresh tokens with replay-attack family revocation.
- **Feed Ingestion & Reader API:** Polite feed poller (`ETag`, `If-Modified-Since`, `304`, exponential backoff + `Retry-After`), shared-feed deduplication, cursor-paginated `/api/v1/entries`, full-text search, OPML 2.0 import/export, feed auto-discovery, and bulk mark-as-read.
- **AI Smart Dashboards & Agent Chat:** BYOK encrypted AI provider configs (`/api/v1/ai-configs`), provider-agnostic LiteLLM integration, structured digest outputs with grounded citations, on-demand `202 Accepted` + SSE streaming (`/api/v1/snapshots/{id}/stream`), opt-in cron scheduling + retention pruning, and SSE agent chat (`/api/v1/chat/stream`).
- **Native `/mcp` Server:** PAT-authenticated Streamable HTTP MCP server exposing `list_subscriptions`, `search_entries`, `get_dashboard_digest`, and `trigger_digest`.
- **Opt-In WeasyPrint PDF Archiving:** Multi-user deduplicated PDF archiving with SSRF-safe `url_fetcher` (`file://` disabled) and pluggable `filesystem` & `s3` storage backends.
- **Web UI, Packaging & CI:** TypeScript Web UI managed with `bun` (`web/`), multi-stage `Dockerfile`, `docker-compose.yml` (SQLite default + `--profile postgres`), Kubernetes Helm chart (`charts/ulakrss`), and GitHub Actions CI.
