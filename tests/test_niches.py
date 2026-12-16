"""Tests for Niches: dynamic feed resolution and invite-based multi-user sharing."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta

import httpx
import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from tests.conftest import make_session_headers
from ulakrss.config import Settings
from ulakrss.db.models import Entry, Feed, Subscription, User


@pytest.mark.asyncio
async def test_niche_dynamic_category_and_tag_resolution(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
) -> None:
    now = datetime.now(UTC)
    f_explicit = Feed(url="https://example.com/explicit.xml", title="Explicit Feed")
    f_cat = Feed(url="https://example.com/cat.xml", title="Category Feed")
    f_tag = Feed(url="https://example.com/tag.xml", title="Tag Feed")
    db_session.add_all([f_explicit, f_cat, f_tag])
    await db_session.flush()

    db_session.add_all(
        [
            Subscription(user_id=alice.id, feed_id=f_explicit.id, category="General"),
            Subscription(user_id=alice.id, feed_id=f_cat.id, category="Security"),
            Subscription(user_id=alice.id, feed_id=f_tag.id, category="Other"),
            Entry(
                feed_id=f_tag.id,
                guid="tag-1",
                title="Rust Kernel Update",
                content_html="<p>Rust</p>",
                content_text="Rust",
                tags=["rust", "systems"],
                published_at=now,
            ),
        ]
    )
    await db_session.commit()

    headers = make_session_headers(test_settings, alice)
    resp = await client.post(
        "/api/v1/niches",
        json={
            "name": "SysSec",
            "description": "Security & Systems",
            "feed_ids": [str(f_explicit.id)],
            "categories": ["Security"],
            "tags": ["#Rust"],
        },
        headers=headers,
    )
    assert resp.status_code == 201
    niche = resp.json()
    resolved_ids = {f["id"] for f in niche["resolved_feeds"]}
    assert resolved_ids == {str(f_explicit.id), str(f_cat.id), str(f_tag.id)}

    # Adding a new feed to the "Security" category dynamically includes it in the niche.
    f_new_sec = Feed(url="https://example.com/new-sec.xml", title="New Security Feed")
    db_session.add(f_new_sec)
    await db_session.flush()
    db_session.add(Subscription(user_id=alice.id, feed_id=f_new_sec.id, category="security"))
    await db_session.commit()

    # Adding an entry with tag "rust" to another subscribed feed dynamically includes that feed too.
    f_late_tag = Feed(url="https://example.com/late-tag.xml", title="Late Tag Feed")
    db_session.add(f_late_tag)
    await db_session.flush()
    db_session.add_all(
        [
            Subscription(user_id=alice.id, feed_id=f_late_tag.id, category="Misc"),
            Entry(
                feed_id=f_late_tag.id,
                guid="late-1",
                title="Memory Safety in Rust",
                content_html="<p>Rust</p>",
                content_text="Rust",
                tags=["rust"],
                published_at=now + timedelta(minutes=1),
            ),
        ]
    )
    await db_session.commit()

    get_resp = await client.get(f"/api/v1/niches/{niche['id']}", headers=headers)
    assert get_resp.status_code == 200
    updated_ids = {f["id"] for f in get_resp.json()["resolved_feeds"]}
    assert updated_ids == {
        str(f_explicit.id),
        str(f_cat.id),
        str(f_tag.id),
        str(f_new_sec.id),
        str(f_late_tag.id),
    }

    # Update & delete by owner
    patch_resp = await client.patch(
        f"/api/v1/niches/{niche['id']}",
        json={"name": "SysSec Renamed"},
        headers=headers,
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["name"] == "SysSec Renamed"

    del_resp = await client.delete(f"/api/v1/niches/{niche['id']}", headers=headers)
    assert del_resp.status_code == 204


@pytest.mark.asyncio
async def test_niche_invite_sharing_permissions_and_revocation(
    client: httpx.AsyncClient,
    db_session: AsyncSession,
    test_settings: Settings,
    alice: User,
    bob: User,
) -> None:
    charlie = User(
        oidc_issuer="https://idp.example.com",
        oidc_sub="charlie-sub",
        email="charlie@example.com",
        display_name="Charlie",
    )
    db_session.add(charlie)
    await db_session.flush()

    now = datetime.now(UTC)
    feed = Feed(url="https://example.com/shared.xml", title="Shared Security Feed")
    db_session.add(feed)
    await db_session.flush()

    entry = Entry(
        feed_id=feed.id,
        guid="shared-entry-1",
        title="Zero-Day Advisory",
        content_html="<p>Details</p>",
        content_text="Details",
        tags=["security"],
        published_at=now,
    )
    db_session.add_all(
        [
            Subscription(user_id=alice.id, feed_id=feed.id, category="Security"),
            entry,
        ]
    )
    await db_session.commit()

    alice_headers = make_session_headers(test_settings, alice)
    bob_headers = make_session_headers(test_settings, bob)
    charlie_headers = make_session_headers(test_settings, charlie)

    # Alice creates a niche
    niche_resp = await client.post(
        "/api/v1/niches",
        json={"name": "Shared Sec", "categories": ["Security"]},
        headers=alice_headers,
    )
    assert niche_resp.status_code == 201
    niche_id = niche_resp.json()["id"]

    # Alice shares with Bob and Charlie
    s_bob = await client.post(
        f"/api/v1/niches/{niche_id}/shares",
        json={"email": "BOB@example.com"},
        headers=alice_headers,
    )
    assert s_bob.status_code == 201
    bob_share_id = s_bob.json()["id"]
    assert s_bob.json()["status"] == "pending"

    s_charlie = await client.post(
        f"/api/v1/niches/{niche_id}/shares",
        json={"email": "charlie@example.com"},
        headers=alice_headers,
    )
    assert s_charlie.status_code == 201
    charlie_share_id = s_charlie.json()["id"]

    # While pending, Bob does NOT have access to the niche or its entries
    bob_list = (await client.get("/api/v1/niches", headers=bob_headers)).json()
    assert len(bob_list["pending_invites"]) == 1
    assert len(bob_list["shared_with_me"]) == 0
    bob_entries = (await client.get("/api/v1/entries", headers=bob_headers)).json()
    assert bob_entries["items"] == []

    # Charlie declines the invite
    dec_resp = await client.post(
        f"/api/v1/niches/invites/{charlie_share_id}/respond",
        json={"action": "decline"},
        headers=charlie_headers,
    )
    assert dec_resp.status_code == 200
    assert dec_resp.json()["status"] == "declined"

    charlie_list = (await client.get("/api/v1/niches", headers=charlie_headers)).json()
    assert charlie_list["pending_invites"] == []
    assert charlie_list["shared_with_me"] == []
    charlie_get = await client.get(f"/api/v1/niches/{niche_id}", headers=charlie_headers)
    assert charlie_get.status_code == 404

    # Alice can re-invite Charlie after decline (resets to pending)
    reinvite = await client.post(
        f"/api/v1/niches/{niche_id}/shares",
        json={"email": "charlie@example.com"},
        headers=alice_headers,
    )
    assert reinvite.status_code == 201
    assert reinvite.json()["status"] == "pending"

    # Bob accepts the invite
    acc_resp = await client.post(
        f"/api/v1/niches/invites/{bob_share_id}/respond",
        json={"action": "accept"},
        headers=bob_headers,
    )
    assert acc_resp.status_code == 200
    assert acc_resp.json()["status"] == "accepted"

    # Bob sees the niche in shared_with_me without seeing other recipients (shares == [])
    bob_list_after = (await client.get("/api/v1/niches", headers=bob_headers)).json()
    assert len(bob_list_after["shared_with_me"]) == 1
    assert bob_list_after["shared_with_me"][0]["shares"] == []
    assert bob_list_after["shared_with_me"][0]["is_owner"] is False

    # Bob can read entries from the shared niche and mark his own read/star state
    bob_niche_entries = (
        await client.get(f"/api/v1/entries?niche_id={niche_id}", headers=bob_headers)
    ).json()
    assert len(bob_niche_entries["items"]) == 1
    assert bob_niche_entries["items"][0]["id"] == str(entry.id)

    state_resp = await client.patch(
        f"/api/v1/entries/{entry.id}/state",
        json={"is_read": True, "is_starred": True},
        headers=bob_headers,
    )
    assert state_resp.status_code == 200
    assert state_resp.json()["is_read"] is True
    assert state_resp.json()["is_starred"] is True

    # Alice's read/star state remains independent (False/False)
    alice_entry = (await client.get(f"/api/v1/entries/{entry.id}", headers=alice_headers)).json()
    assert alice_entry["is_read"] is False
    assert alice_entry["is_starred"] is False

    # Bob can trigger PDF archiving on an accepted shared niche entry; Charlie (uninvited) gets 404
    bob_arch = await client.post(f"/api/v1/entries/{entry.id}/archive", headers=bob_headers)
    assert bob_arch.status_code == 202
    charlie_arch = await client.post(
        f"/api/v1/entries/{entry.id}/archive", headers=charlie_headers
    )
    assert charlie_arch.status_code == 404

    # Bob CANNOT edit, delete, share, or remove shares (403 Forbidden)
    assert (
        await client.patch(
            f"/api/v1/niches/{niche_id}",
            json={"name": "Hijacked"},
            headers=bob_headers,
        )
    ).status_code == 403
    assert (
        await client.delete(f"/api/v1/niches/{niche_id}", headers=bob_headers)
    ).status_code == 403
    assert (
        await client.post(
            f"/api/v1/niches/{niche_id}/shares",
            json={"email": "charlie@example.com"},
            headers=bob_headers,
        )
    ).status_code == 403
    assert (
        await client.delete(
            f"/api/v1/niches/{niche_id}/shares/{charlie_share_id}",
            headers=bob_headers,
        )
    ).status_code == 403

    # Alice revokes Bob's share -> Bob immediately loses access
    rev_resp = await client.delete(
        f"/api/v1/niches/{niche_id}/shares/{bob_share_id}",
        headers=alice_headers,
    )
    assert rev_resp.status_code == 204
    assert (await client.get(f"/api/v1/niches/{niche_id}", headers=bob_headers)).status_code == 404
    assert (await client.get("/api/v1/entries", headers=bob_headers)).json()["items"] == []
