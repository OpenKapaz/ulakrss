"""Dynamic feed resolution and access-control helpers for Niches."""

from __future__ import annotations

from uuid import UUID

from sqlalchemy import and_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from ulakrss.db.models import Entry, Feed, Niche, NicheShare, Subscription, UserEntryState


def normalize_niche_feed_ids(raw: list[str] | None) -> list[str] | None:
    """Validate and deduplicate feed UUID strings, preserving order."""
    if not raw:
        return None
    seen: set[str] = set()
    cleaned: list[str] = []
    for item in raw:
        val = str(item).strip()
        if not val:
            continue
        parsed = str(UUID(val))
        if parsed not in seen:
            seen.add(parsed)
            cleaned.append(parsed)
    return cleaned or None


def normalize_niche_categories(raw: list[str] | None) -> list[str] | None:
    """Strip whitespace and deduplicate category names case-insensitively."""
    if not raw:
        return None
    seen_lower: set[str] = set()
    cleaned: list[str] = []
    for item in raw:
        val = str(item).strip()
        if not val:
            continue
        key = val.lower()
        if key not in seen_lower:
            seen_lower.add(key)
            cleaned.append(val)
    return cleaned or None


def normalize_niche_tags(raw: list[str] | None) -> list[str] | None:
    """Normalize tag names (strip whitespace/#, lowercase, deduplicate)."""
    if not raw:
        return None
    seen: set[str] = set()
    cleaned: list[str] = []
    for item in raw:
        val = str(item).strip().lstrip("#").lower()
        if not val:
            continue
        if val not in seen:
            seen.add(val)
            cleaned.append(val)
    return cleaned or None


async def resolve_niche_feed_ids(session: AsyncSession, niche: Niche) -> list[UUID]:
    """Dynamically resolve all Feed UUIDs belonging to a Niche.

    Includes:
    1. Explicit `niche.feed_ids` that exist in `feeds`.
    2. Owner's `Subscription.feed_id` matching any category in `niche.categories`.
    3. Owner's `Subscription.feed_id` where any entry has an effective tag in `niche.tags`.
    """
    resolved: list[UUID] = []
    seen: set[UUID] = set()

    def _add(fid: UUID) -> None:
        if fid not in seen:
            seen.add(fid)
            resolved.append(fid)

    # 1. Explicit feed_ids
    if niche.feed_ids:
        explicit_uuids: list[UUID] = []
        for raw_id in niche.feed_ids:
            try:
                explicit_uuids.append(UUID(str(raw_id)))
            except ValueError:
                continue
        if explicit_uuids:
            existing = (
                await session.execute(select(Feed.id).where(Feed.id.in_(explicit_uuids)))
            ).scalars().all()
            existing_set = set(existing)
            for fid in explicit_uuids:
                if fid in existing_set:
                    _add(fid)

    # 2. Owner's subscriptions matching categories
    if niche.categories:
        cat_keys = {c.strip().lower() for c in niche.categories if c and c.strip()}
        if cat_keys:
            sub_rows = (
                await session.execute(
                    select(Subscription.feed_id, Subscription.category).where(
                        Subscription.user_id == niche.owner_id,
                        Subscription.category.is_not(None),
                    )
                )
            ).all()
            for fid, cat in sub_rows:
                if cat and cat.strip().lower() in cat_keys:
                    _add(fid)

    # 3. Owner's subscribed feeds containing entries with matching tags
    if niche.tags:
        tag_keys = {t.strip().lstrip("#").lower() for t in niche.tags if t and t.strip()}
        if tag_keys:
            entry_stmt = (
                select(Entry.feed_id, Entry.tags, UserEntryState.ai_tags)
                .join(
                    Subscription,
                    and_(
                        Subscription.feed_id == Entry.feed_id,
                        Subscription.user_id == niche.owner_id,
                    ),
                )
                .outerjoin(
                    UserEntryState,
                    and_(
                        UserEntryState.entry_id == Entry.id,
                        UserEntryState.user_id == niche.owner_id,
                    ),
                )
            )
            entry_rows = (await session.execute(entry_stmt)).all()
            for fid, entry_tags, ai_tags in entry_rows:
                if fid in seen:
                    continue
                effective = ai_tags if ai_tags else (entry_tags or [])
                normalized = {str(t).strip().lstrip("#").lower() for t in effective if t}
                if normalized & tag_keys:
                    _add(fid)

    return resolved


async def resolve_niche_feeds(session: AsyncSession, niche: Niche) -> list[Feed]:
    """Return resolved Feed ORM objects for a Niche ordered by title then URL."""
    feed_ids = await resolve_niche_feed_ids(session, niche)
    if not feed_ids:
        return []
    rows = (
        await session.execute(
            select(Feed)
            .where(Feed.id.in_(feed_ids))
            .order_by(Feed.title.asc(), Feed.url.asc())
        )
    ).scalars().all()
    return list(rows)


async def get_user_accepted_shared_niches(
    session: AsyncSession, user_id: UUID
) -> list[tuple[Niche, NicheShare]]:
    """Return `(Niche, NicheShare)` pairs accepted by `user_id`."""
    stmt = (
        select(Niche, NicheShare)
        .join(NicheShare, NicheShare.niche_id == Niche.id)
        .options(selectinload(Niche.owner))
        .where(
            NicheShare.shared_with_user_id == user_id,
            NicheShare.status == "accepted",
        )
        .order_by(Niche.updated_at.desc(), Niche.created_at.desc())
    )
    rows = (await session.execute(stmt)).all()
    return [(niche, share) for niche, share in rows]


async def get_user_shared_niche_feed_ids(session: AsyncSession, user_id: UUID) -> set[UUID]:
    """Return the union of resolved Feed UUIDs across all accepted shared niches for `user_id`."""
    shared = await get_user_accepted_shared_niches(session, user_id)
    feed_ids: set[UUID] = set()
    for niche, _share in shared:
        resolved = await resolve_niche_feed_ids(session, niche)
        feed_ids.update(resolved)
    return feed_ids


async def get_user_accessible_feed_ids(session: AsyncSession, user_id: UUID) -> set[UUID]:
    """Return the union of `user_id`'s own subscribed feeds and accepted shared niche feeds."""
    own_ids = (
        await session.execute(select(Subscription.feed_id).where(Subscription.user_id == user_id))
    ).scalars().all()
    accessible = set(own_ids)
    accessible.update(await get_user_shared_niche_feed_ids(session, user_id))
    return accessible


async def get_accessible_niche(
    session: AsyncSession, niche_id: UUID, user_id: UUID
) -> tuple[Niche, bool] | None:
    """Return `(niche, is_owner)` if `user_id` owns the niche or has an accepted share."""
    niche = (
        await session.execute(
            select(Niche).options(selectinload(Niche.owner)).where(Niche.id == niche_id)
        )
    ).scalar_one_or_none()
    if niche is None:
        return None
    if niche.owner_id == user_id:
        return niche, True
    share = (
        await session.execute(
            select(NicheShare).where(
                NicheShare.niche_id == niche_id,
                NicheShare.shared_with_user_id == user_id,
                NicheShare.status == "accepted",
            )
        )
    ).scalar_one_or_none()
    if share is not None:
        return niche, False
    return None
