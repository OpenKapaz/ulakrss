"""Tests for dashboard reordering, default landing, meta-digest, and multi-tag filtering."""

from __future__ import annotations

from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import httpx
import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from tests.conftest import make_session_headers
from ulakrss.config import Settings
from ulakrss.core.security import SecretBox
from ulakrss.db.models import (
    Dashboard,
    DashboardSnapshot,
    Entry,
    Feed,
    Subscription,
    User,
    UserAIConfig,
)
from ulakrss.schemas.ai import DashboardDigest, DigestCitation, DigestSection
from ulakrss.services.ai.dashboards import generate_snapshot
from ulakrss.services.ai.llm import ResolvedLLMConfig


class _MetaDigestLLMClient:
    def __init__(self, expected_entry_id: str) -> None:
        self.expected_entry_id = expected_entry_id
        self.last_user_prompt: str = ""

    async def generate_digest(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> tuple[DashboardDigest, dict[str, int]]:
        del config, system_prompt
        self.last_user_prompt = user_prompt
        return (
            DashboardDigest(
                headline="Executive Meta-Digest",
                sections=[
                    DigestSection(
                        heading="Combined Highlights",
                        summary="Top security and world updates.",
                        citation_entry_ids=[uuid4() if False else self.expected_entry_id],  # type: ignore[list-item]
                    )
                ],
                key_takeaways=["Rolled up from child dashboards."],
                citations=[],
            ),
            {"prompt_tokens": 50, "completion_tokens": 20, "total_tokens": 70},
        )

    async def stream_chat(
        self,
        config: ResolvedLLMConfig,
        *,
        messages: list[dict[str, str]],
    ) -> AsyncIterator[str]:
        del config, messages
        yield ""

    async def test_connection(self, config: ResolvedLLMConfig) -> tuple[bool, int, str | None]:
        del config
        return True, 1, None


@pytest.mark.asyncio
async def test_dashboard_reorder_default_landing_and_independent_queue(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
) -> None:
    headers = make_session_headers(test_settings, alice)

    r_a = await client.post(
        "/api/v1/dashboards",
        json={"title": "Alpha", "prompt": "A", "is_default_landing": True},
        headers=headers,
    )
    assert r_a.status_code == 201
    dash_a = r_a.json()
    assert dash_a["is_default_landing"] is True

    r_b = await client.post(
        "/api/v1/dashboards",
        json={"title": "Beta", "prompt": "B", "is_default_landing": True},
        headers=headers,
    )
    assert r_b.status_code == 201
    dash_b = r_b.json()
    assert dash_b["is_default_landing"] is True

    # Creating Beta as default cleared Alpha's default flag.
    listed = (await client.get("/api/v1/dashboards", headers=headers)).json()
    by_id = {d["id"]: d for d in listed}
    assert by_id[dash_a["id"]]["is_default_landing"] is False
    assert by_id[dash_b["id"]]["is_default_landing"] is True

    # Reorder Beta before Alpha.
    reorder = await client.put(
        "/api/v1/dashboards/reorder",
        json={"dashboard_ids": [dash_b["id"], dash_a["id"]]},
        headers=headers,
    )
    assert reorder.status_code == 200
    assert [d["id"] for d in reorder.json()] == [dash_b["id"], dash_a["id"]]

    # Triggering Refresh Digest on both dashboards queues two independent pending snapshots.
    ref_a = await client.post(f"/api/v1/dashboards/{dash_a['id']}/refresh", headers=headers)
    ref_b = await client.post(f"/api/v1/dashboards/{dash_b['id']}/refresh", headers=headers)
    assert ref_a.status_code == 202
    assert ref_b.status_code == 202
    assert ref_a.json()["snapshot_id"] != ref_b.json()["snapshot_id"]


@pytest.mark.asyncio
async def test_meta_digest_rolls_up_selected_dashboards(
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
) -> None:
    box = SecretBox.from_settings(test_settings)
    db_session.add(
        UserAIConfig(
            user_id=alice.id,
            provider="openai",
            model_name="gpt-4.1-mini",
            encrypted_api_key=box.encrypt_secret("sk-test"),
        )
    )
    child_dash = Dashboard(
        user_id=alice.id,
        title="Security Radar",
        prompt="CVEs",
        timeframe_days=7,
    )
    db_session.add(child_dash)
    await db_session.flush()

    entry_uuid = uuid4()
    now = datetime.now(UTC)
    child_snap = DashboardSnapshot(
        dashboard_id=child_dash.id,
        period_start=now - timedelta(days=7),
        period_end=now,
        trigger_type="on_demand",
        status="completed",
        source_entry_ids=[str(entry_uuid)],
        content_json=DashboardDigest(
            headline="Critical OpenSSL Fix",
            sections=[
                DigestSection(
                    heading="OpenSSL",
                    summary="Patch released.",
                    citation_entry_ids=[entry_uuid],
                )
            ],
            key_takeaways=["Upgrade OpenSSL"],
            citations=[
                DigestCitation(
                    entry_id=entry_uuid,
                    title="OpenSSL Advisory",
                    url="https://example.com/openssl",
                )
            ],
        ).model_dump(mode="json"),
    )
    meta_dash = Dashboard(
        user_id=alice.id,
        title="Morning Briefing",
        prompt="Roll up my dashboards",
        source_dashboard_ids=[str(child_dash.id)],
        is_default_landing=True,
        timeframe_days=7,
    )
    db_session.add_all([child_snap, meta_dash])
    await db_session.flush()

    meta_snap = DashboardSnapshot(
        dashboard_id=meta_dash.id,
        period_start=now - timedelta(days=7),
        period_end=now,
        trigger_type="on_demand",
        status="pending",
    )
    db_session.add(meta_snap)
    await db_session.commit()
    await db_session.refresh(meta_snap)

    llm = _MetaDigestLLMClient(str(entry_uuid))
    result = await generate_snapshot(
        db_session,
        meta_snap,
        settings=test_settings,
        llm_client=llm,
    )
    assert result.status == "completed"
    assert "Security Radar" in llm.last_user_prompt
    assert "Critical OpenSSL Fix" in llm.last_user_prompt
    assert result.content_json is not None
    assert result.content_json["headline"] == "Executive Meta-Digest"
    assert len(result.content_json["citations"]) == 1
    assert result.content_json["citations"][0]["entry_id"] == str(entry_uuid)


@pytest.mark.asyncio
async def test_entries_multi_tag_and_category_filter(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
) -> None:
    headers = make_session_headers(test_settings, alice)
    now = datetime.now(UTC)

    f_tech = Feed(url="https://tech.example.com/rss", title="Tech")
    f_news = Feed(url="https://news.example.com/rss", title="News")
    db_session.add_all([f_tech, f_news])
    await db_session.flush()

    db_session.add_all(
        [
            Subscription(user_id=alice.id, feed_id=f_tech.id, category="Tech"),
            Subscription(user_id=alice.id, feed_id=f_news.id, category="World"),
        ]
    )
    e1 = Entry(
        feed_id=f_tech.id,
        guid="g1",
        title="Rust Kernel",
        content_html="a",
        content_text="a",
        tags=["rust"],
        published_at=now - timedelta(minutes=1),
    )
    e2 = Entry(
        feed_id=f_tech.id,
        guid="g2",
        title="Postgres 19",
        content_html="b",
        content_text="b",
        tags=["postgres"],
        published_at=now - timedelta(minutes=2),
    )
    e3 = Entry(
        feed_id=f_news.id,
        guid="g3",
        title="World Summit",
        content_html="c",
        content_text="c",
        tags=["rust"],
        published_at=now - timedelta(minutes=3),
    )
    db_session.add_all([e1, e2, e3])
    await db_session.commit()

    resp = await client.get(
        "/api/v1/entries",
        params=[("category", "Tech"), ("tags", "rust"), ("tags", "postgres")],
        headers=headers,
    )
    assert resp.status_code == 200
    titles = [item["title"] for item in resp.json()["items"]]
    assert titles == ["Rust Kernel", "Postgres 19"]
