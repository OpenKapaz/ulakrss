"""Tests for opt-in read-only chat archiving and dashboard category/tag scoping."""

from __future__ import annotations

from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from tests.conftest import make_session_headers
from ulakrss.api.v1.chat import get_llm_client
from ulakrss.config import Settings
from ulakrss.core.security import SecretBox
from ulakrss.db.models import (
    Dashboard,
    Entry,
    Feed,
    Subscription,
    User,
    UserAIConfig,
    UserEntryState,
)
from ulakrss.schemas.ai import DashboardDigest
from ulakrss.services.ai.dashboards import fetch_dashboard_entries
from ulakrss.services.ai.llm import ResolvedLLMConfig


class _FakeChatLLMClient:
    async def generate_digest(
        self,
        config: ResolvedLLMConfig,
        *,
        system_prompt: str,
        user_prompt: str,
    ) -> tuple[DashboardDigest, dict[str, int]]:
        del config, system_prompt, user_prompt
        return DashboardDigest(headline="Digest"), {}

    async def stream_chat(
        self,
        config: ResolvedLLMConfig,
        *,
        messages: list[dict[str, str]],
    ) -> AsyncIterator[str]:
        del config, messages
        yield "Hello from UlakRSS."

    async def test_connection(self, config: ResolvedLLMConfig) -> tuple[bool, int, str | None]:
        del config
        return True, 1, None


@pytest.mark.asyncio
async def test_ephemeral_chat_and_opt_in_readonly_archives(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
    bob: User,
) -> None:
    alice_headers = make_session_headers(test_settings, alice)
    bob_headers = make_session_headers(test_settings, bob)

    box = SecretBox.from_settings(test_settings)
    db_session.add(
        UserAIConfig(
            user_id=alice.id,
            provider="openai",
            model_name="gpt-4.1-mini",
            encrypted_api_key=box.encrypt_secret("sk-test"),
        )
    )
    await db_session.commit()

    app_ref = client._transport.app  # type: ignore[attr-defined]
    app_ref.dependency_overrides[get_llm_client] = lambda: _FakeChatLLMClient()
    try:
        stream_resp = await client.post(
            "/api/v1/chat/stream",
            json={"message": "What happened today?"},
            headers=alice_headers,
        )
        assert stream_resp.status_code == 200
        assert "Hello from UlakRSS." in stream_resp.text
    finally:
        app_ref.dependency_overrides.pop(get_llm_client, None)

    # Default chat stream is ephemeral and must NOT persist an archive automatically.
    empty_list = await client.get("/api/v1/chat/archives", headers=alice_headers)
    assert empty_list.status_code == 200
    assert empty_list.json() == []

    # Opt-in archive saves a read-only copy.
    create_resp = await client.post(
        "/api/v1/chat/archives",
        json={
            "messages": [
                {"role": "user", "content": "Summarize kernel security news this week"},
                {
                    "role": "assistant",
                    "content": "Here is the summary.",
                    "sources": [
                        {
                            "entry_id": "e1",
                            "title": "Linux 6.13 Advisory",
                            "url": "https://example.com/1",
                        }
                    ],
                    "model_used": "openai/gpt-4.1-mini",
                },
            ],
            "timeframe_days": 7,
            "scoped_tags": ["#Security", "linux"],
        },
        headers=alice_headers,
    )
    assert create_resp.status_code == 201
    created = create_resp.json()
    arch_id = created["id"]
    assert created["title"] == "Summarize kernel security news this week"
    assert created["message_count"] == 2
    assert created["scoped_tags"] == ["security", "linux"]

    # Bob cannot read or delete Alice's archive.
    assert (
        await client.get(f"/api/v1/chat/archives/{arch_id}", headers=bob_headers)
    ).status_code == 404
    assert (
        await client.delete(f"/api/v1/chat/archives/{arch_id}", headers=bob_headers)
    ).status_code == 404

    # Alice can list, read, and delete her archive.
    list_resp = await client.get("/api/v1/chat/archives", headers=alice_headers)
    assert list_resp.status_code == 200
    assert len(list_resp.json()) == 1

    get_resp = await client.get(f"/api/v1/chat/archives/{arch_id}", headers=alice_headers)
    assert get_resp.status_code == 200
    assert len(get_resp.json()["messages"]) == 2

    del_resp = await client.delete(f"/api/v1/chat/archives/{arch_id}", headers=alice_headers)
    assert del_resp.status_code == 204
    assert (await client.get("/api/v1/chat/archives", headers=alice_headers)).json() == []


@pytest.mark.asyncio
async def test_dashboard_category_and_tag_scoping(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
) -> None:
    alice_headers = make_session_headers(test_settings, alice)
    now = datetime.now(UTC)

    feed_sec = Feed(url="https://sec.example.com/rss.xml", title="Sec Feed")
    feed_world = Feed(url="https://world.example.com/rss.xml", title="World Feed")
    db_session.add_all([feed_sec, feed_world])
    await db_session.flush()

    db_session.add_all(
        [
            Subscription(user_id=alice.id, feed_id=feed_sec.id, category="Security"),
            Subscription(user_id=alice.id, feed_id=feed_world.id, category="World"),
        ]
    )

    e_sec = Entry(
        feed_id=feed_sec.id,
        guid="sec-1",
        title="Zero-day patch",
        url="https://sec.example.com/1",
        content_html="<p>sec</p>",
        content_text="sec",
        tags=["cve"],
        published_at=now - timedelta(hours=2),
    )
    e_world_ai = Entry(
        feed_id=feed_world.id,
        guid="world-1",
        title="EU AI Regulation",
        url="https://world.example.com/1",
        content_html="<p>world</p>",
        content_text="world",
        tags=["politics"],
        published_at=now - timedelta(hours=1),
    )
    e_world_other = Entry(
        feed_id=feed_world.id,
        guid="world-2",
        title="Weather report",
        url="https://world.example.com/2",
        content_html="<p>rain</p>",
        content_text="rain",
        tags=["weather"],
        published_at=now - timedelta(hours=3),
    )
    db_session.add_all([e_sec, e_world_ai, e_world_other])
    await db_session.flush()

    # User-specific ai_tags override on e_world_ai adds "ai policy".
    db_session.add(
        UserEntryState(
            user_id=alice.id,
            entry_id=e_world_ai.id,
            ai_tags=["ai policy", "europe"],
        )
    )
    await db_session.commit()

    # Create dashboard scoped by category + tag via REST API.
    resp = await client.post(
        "/api/v1/dashboards",
        json={
            "title": "Security & AI Brief",
            "prompt": "Summarize",
            "categories": ["Security"],
            "tags": ["#CVE"],
            "timeframe_days": 7,
        },
        headers=alice_headers,
    )
    assert resp.status_code == 201
    created = resp.json()
    assert created["categories"] == ["Security"]
    assert created["tags"] == ["cve"]

    dash_cat_only = Dashboard(
        user_id=alice.id,
        title="Cat Only",
        prompt="Summarize",
        categories=["Security"],
        timeframe_days=7,
    )
    cat_entries = await fetch_dashboard_entries(
        db_session,
        dash_cat_only,
        period_start=now - timedelta(days=7),
        period_end=now,
    )
    assert [e.id for e in cat_entries] == [e_sec.id]

    dash_tag_override = Dashboard(
        user_id=alice.id,
        title="Tag Override",
        prompt="Summarize",
        tags=["ai policy"],
        timeframe_days=7,
    )
    tag_entries = await fetch_dashboard_entries(
        db_session,
        dash_tag_override,
        period_start=now - timedelta(days=7),
        period_end=now,
    )
    assert [e.id for e in tag_entries] == [e_world_ai.id]

    dash_feed_or_cat = Dashboard(
        user_id=alice.id,
        title="Feed Or Cat",
        prompt="Summarize",
        feed_ids=[str(feed_world.id)],
        categories=["Security"],
        tags=["cve", "ai policy"],
        timeframe_days=7,
    )
    combined_entries = await fetch_dashboard_entries(
        db_session,
        dash_feed_or_cat,
        period_start=now - timedelta(days=7),
        period_end=now,
    )
    assert {e.id for e in combined_entries} == {e_sec.id, e_world_ai.id}
