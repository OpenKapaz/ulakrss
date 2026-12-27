"""Cursor-paginated entry listing, full-text search, and read/star state endpoints."""

from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from ulakrss.auth.dependencies import AuthContext, require_any_scope, require_scope
from ulakrss.config import Settings, get_settings
from ulakrss.db.models import Entry, Feed, Subscription, UserEntryState, utcnow
from ulakrss.db.session import get_db_session
from ulakrss.repositories.search import get_search_repository
from ulakrss.schemas.common import CursorPage, decode_entry_cursor, encode_entry_cursor
from ulakrss.schemas.feeds import (
    BulkMarkReadRequest,
    BulkMarkReadResponse,
    EntryRead,
    EntryRetagRead,
    EntryStateRead,
    EntryStateUpdate,
    EntryStatsRead,
    TagCountRead,
)
from ulakrss.services.ai.llm import LiteLLMClient, LLMClient
from ulakrss.services.niches import (
    get_accessible_niche,
    get_user_accessible_feed_ids,
    resolve_niche_feed_ids,
)
from ulakrss.services.tagging import retag_single_entry_for_user

router = APIRouter(prefix="/entries", tags=["entries"])


def get_entry_retag_llm_client(settings: Settings = Depends(get_settings)) -> LLMClient:
    """FastAPI dependency returning the LLMClient for single-article retagging."""
    return LiteLLMClient(settings=settings)


def _effective_entry_tags(entry: Entry, state: UserEntryState | None) -> list[str]:
    if state is not None and state.ai_tags:
        return list(state.ai_tags)
    return list(entry.tags or [])


def _row_to_entry_read(
    entry: Entry,
    feed: Feed,
    subscription: Subscription | None,
    state: UserEntryState | None,
) -> EntryRead:
    return EntryRead(
        id=entry.id,
        feed_id=entry.feed_id,
        feed_title=(subscription.custom_title if subscription is not None else None) or feed.title,
        guid=entry.guid,
        title=entry.title,
        url=entry.url,
        author=entry.author,
        content_html=entry.content_html,
        content_text=entry.content_text,
        tags=_effective_entry_tags(entry, state),
        published_at=entry.published_at,
        created_at=entry.created_at,
        is_read=state.is_read if state is not None else False,
        is_starred=state.is_starred if state is not None else False,
    )


@router.get("", response_model=CursorPage[EntryRead])
async def list_entries(
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
    page: int | None = Query(default=None, ge=1, le=10000),
    feed_id: UUID | None = Query(default=None),
    niche_id: UUID | None = Query(default=None),
    category: str | None = Query(default=None, max_length=128),
    tag: str | None = Query(default=None, max_length=64),
    tags: list[str] | None = Query(default=None),
    unread_only: bool = Query(default=False),
    starred_only: bool = Query(default=False),
    q: str | None = Query(default=None, min_length=1, max_length=256),
    auth: AuthContext = Depends(require_any_scope("feeds:read", "mcp")),
    session: AsyncSession = Depends(get_db_session),
) -> CursorPage[EntryRead]:
    """List or full-text search entries across the user's subscriptions and accepted niches."""
    normalized_tags: set[str] = set()
    if tag:
        cleaned = tag.strip().lstrip("#").lower()
        if cleaned:
            normalized_tags.add(cleaned)
    if tags:
        for raw_t in tags:
            cleaned = raw_t.strip().lstrip("#").lower()
            if cleaned:
                normalized_tags.add(cleaned)

    if niche_id is not None:
        accessible_niche = await get_accessible_niche(session, niche_id, auth.user.id)
        if accessible_niche is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Niche not found.")
        niche, _is_owner = accessible_niche
        scoped_feed_ids = set(await resolve_niche_feed_ids(session, niche))
    else:
        scoped_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)

    if not scoped_feed_ids:
        return CursorPage(items=[], next_cursor=None, has_more=False, total_count=0)
    if feed_id is not None and feed_id not in scoped_feed_ids:
        return CursorPage(items=[], next_cursor=None, has_more=False, total_count=0)

    if q:
        offset = ((page or 1) - 1) * limit
        search_limit = min(max(offset + limit + 1, 500), 1000)
        search_repo = get_search_repository(session)
        matched_ids = await search_repo.search_entry_ids(
            session,
            user_id=auth.user.id,
            query=q,
            feed_id=feed_id,
            feed_ids=scoped_feed_ids,
            limit=search_limit,
        )
        if not matched_ids:
            return CursorPage(items=[], next_cursor=None, has_more=False, total_count=0)

        stmt = (
            select(Entry, Feed, Subscription, UserEntryState)
            .join(Feed, Feed.id == Entry.feed_id)
            .outerjoin(
                Subscription,
                and_(
                    Subscription.feed_id == Entry.feed_id,
                    Subscription.user_id == auth.user.id,
                ),
            )
            .outerjoin(
                UserEntryState,
                and_(
                    UserEntryState.entry_id == Entry.id,
                    UserEntryState.user_id == auth.user.id,
                ),
            )
            .where(Entry.id.in_(matched_ids), Entry.feed_id.in_(scoped_feed_ids))
        )
        if category is not None:
            stmt = stmt.where(Subscription.category == category)
        if unread_only:
            stmt = stmt.where(
                or_(UserEntryState.is_read.is_(None), UserEntryState.is_read.is_(False))
            )
        if starred_only:
            stmt = stmt.where(UserEntryState.is_starred.is_(True))

        rows = (await session.execute(stmt)).all()
        by_id = {entry.id: (entry, feed, sub, state) for entry, feed, sub, state in rows}
        ordered_items = []
        for eid in matched_ids:
            if eid not in by_id:
                continue
            row = by_id[eid]
            if normalized_tags and not (
                set(_effective_entry_tags(row[0], row[3])) & normalized_tags
            ):
                continue
            ordered_items.append(_row_to_entry_read(*row))

        total_count = len(ordered_items)
        page_items = ordered_items[offset : offset + limit]
        has_more = offset + limit < total_count
        return CursorPage(
            items=page_items,
            next_cursor=None,
            has_more=has_more,
            total_count=total_count,
        )

    stmt = (
        select(Entry, Feed, Subscription, UserEntryState)
        .join(Feed, Feed.id == Entry.feed_id)
        .outerjoin(
            Subscription,
            and_(
                Subscription.feed_id == Entry.feed_id,
                Subscription.user_id == auth.user.id,
            ),
        )
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(Entry.feed_id.in_(scoped_feed_ids))
    )
    count_stmt = (
        select(func.count(Entry.id))
        .select_from(Entry)
        .join(Feed, Feed.id == Entry.feed_id)
        .outerjoin(
            Subscription,
            and_(
                Subscription.feed_id == Entry.feed_id,
                Subscription.user_id == auth.user.id,
            ),
        )
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(Entry.feed_id.in_(scoped_feed_ids))
    )

    if feed_id is not None:
        stmt = stmt.where(Entry.feed_id == feed_id)
        count_stmt = count_stmt.where(Entry.feed_id == feed_id)
    if category is not None:
        stmt = stmt.where(Subscription.category == category)
        count_stmt = count_stmt.where(Subscription.category == category)
    if unread_only:
        unread_clause = or_(UserEntryState.is_read.is_(None), UserEntryState.is_read.is_(False))
        stmt = stmt.where(unread_clause)
        count_stmt = count_stmt.where(unread_clause)
    if starred_only:
        stmt = stmt.where(UserEntryState.is_starred.is_(True))
        count_stmt = count_stmt.where(UserEntryState.is_starred.is_(True))

    ordered_stmt = stmt.order_by(Entry.published_at.desc(), Entry.id.desc())
    if normalized_tags:
        # Dialect-safe filtering preserving cursor/page pagination across SQLite and PostgreSQL.
        all_rows = (await session.execute(ordered_stmt)).all()
        all_matched = [
            row
            for row in all_rows
            if set(_effective_entry_tags(row[0], row[3])) & normalized_tags
        ]
        total_count = len(all_matched)
        if cursor:
            try:
                cursor_published_at, cursor_id = decode_entry_cursor(cursor)
            except ValueError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=str(exc),
                ) from exc
            cursor_stmt = ordered_stmt.where(
                or_(
                    Entry.published_at < cursor_published_at,
                    and_(Entry.published_at == cursor_published_at, Entry.id < cursor_id),
                )
            )
            cursor_rows = (await session.execute(cursor_stmt)).all()
            cursor_matched = [
                row
                for row in cursor_rows
                if set(_effective_entry_tags(row[0], row[3])) & normalized_tags
            ]
            has_more = len(cursor_matched) > limit
            page_rows = cursor_matched[:limit]
        else:
            offset = ((page or 1) - 1) * limit
            page_rows = all_matched[offset : offset + limit]
            has_more = offset + limit < total_count
    else:
        total_count = int((await session.execute(count_stmt)).scalar_one())
        if cursor:
            try:
                cursor_published_at, cursor_id = decode_entry_cursor(cursor)
            except ValueError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=str(exc),
                ) from exc
            cursor_stmt = ordered_stmt.where(
                or_(
                    Entry.published_at < cursor_published_at,
                    and_(Entry.published_at == cursor_published_at, Entry.id < cursor_id),
                )
            )
            rows = (await session.execute(cursor_stmt.limit(limit + 1))).all()
        else:
            offset = ((page or 1) - 1) * limit
            rows = (await session.execute(ordered_stmt.offset(offset).limit(limit + 1))).all()
        has_more = len(rows) > limit
        page_rows = rows[:limit]

    items = [_row_to_entry_read(entry, feed, sub, state) for entry, feed, sub, state in page_rows]

    next_cursor = None
    if has_more and page_rows:
        last_entry = page_rows[-1][0]
        next_cursor = encode_entry_cursor(last_entry.published_at, last_entry.id)

    return CursorPage(
        items=items,
        next_cursor=next_cursor,
        has_more=has_more,
        total_count=total_count,
    )


@router.get("/tags", response_model=list[TagCountRead])
async def list_entry_tags(
    limit: int = Query(default=50, ge=1, le=200),
    auth: AuthContext = Depends(require_scope("feeds:read")),
    session: AsyncSession = Depends(get_db_session),
) -> list[TagCountRead]:
    """Return top article tags and counts across subscriptions and accepted niches."""
    accessible_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)
    if not accessible_feed_ids:
        return []
    stmt = (
        select(Entry, UserEntryState)
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(Entry.feed_id.in_(accessible_feed_ids))
    )
    rows = (await session.execute(stmt)).all()
    counts: dict[str, int] = {}
    for entry, state in rows:
        for t in _effective_entry_tags(entry, state):
            counts[t] = counts.get(t, 0) + 1

    sorted_tags = sorted(counts.items(), key=lambda item: (-item[1], item[0]))[:limit]
    return [TagCountRead(tag=t, count=c) for t, c in sorted_tags]


@router.post("/mark-read", response_model=BulkMarkReadResponse)
async def bulk_mark_entries_read(
    body: BulkMarkReadRequest,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> BulkMarkReadResponse:
    """Mark all matching unread entries in the user's subscriptions/niches as read."""
    if body.niche_id is not None:
        accessible_niche = await get_accessible_niche(session, body.niche_id, auth.user.id)
        if accessible_niche is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Niche not found.")
        niche, _is_owner = accessible_niche
        scoped_feed_ids = set(await resolve_niche_feed_ids(session, niche))
    else:
        scoped_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)

    if not scoped_feed_ids:
        return BulkMarkReadResponse(updated_count=0)

    stmt = (
        select(Entry.id, UserEntryState)
        .outerjoin(
            Subscription,
            and_(
                Subscription.feed_id == Entry.feed_id,
                Subscription.user_id == auth.user.id,
            ),
        )
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(
            Entry.feed_id.in_(scoped_feed_ids),
            or_(UserEntryState.is_read.is_(None), UserEntryState.is_read.is_(False)),
        )
    )
    if body.feed_id is not None:
        stmt = stmt.where(Entry.feed_id == body.feed_id)
    if body.category is not None:
        stmt = stmt.where(Subscription.category == body.category)
    if body.before is not None:
        stmt = stmt.where(Entry.published_at <= body.before)

    rows = (await session.execute(stmt)).all()
    now = utcnow()
    for entry_id, existing_state in rows:
        if existing_state is None:
            session.add(
                UserEntryState(
                    user_id=auth.user.id,
                    entry_id=entry_id,
                    is_read=True,
                    is_starred=False,
                    updated_at=now,
                )
            )
        else:
            existing_state.is_read = True
            existing_state.updated_at = now

    if rows:
        await session.commit()
    return BulkMarkReadResponse(updated_count=len(rows))


@router.get("/stats", response_model=EntryStatsRead)
async def get_entry_stats(
    auth: AuthContext = Depends(require_scope("feeds:read")),
    session: AsyncSession = Depends(get_db_session),
) -> EntryStatsRead:
    """Return unread and starred entry counts scoped to accessible feeds."""
    accessible_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)
    if not accessible_feed_ids:
        return EntryStatsRead(
            total_unread=0,
            total_starred=0,
            unread_by_feed={},
            unread_by_category={},
        )

    unread_stmt = (
        select(Entry.feed_id, Subscription.category, func.count(Entry.id))
        .outerjoin(
            Subscription,
            and_(
                Subscription.feed_id == Entry.feed_id,
                Subscription.user_id == auth.user.id,
            ),
        )
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(
            Entry.feed_id.in_(accessible_feed_ids),
            or_(UserEntryState.is_read.is_(None), UserEntryState.is_read.is_(False)),
        )
        .group_by(Entry.feed_id, Subscription.category)
    )
    unread_rows = (await session.execute(unread_stmt)).all()

    total_unread = 0
    unread_by_feed: dict[str, int] = {}
    unread_by_category: dict[str, int] = {}
    for feed_id, category, count in unread_rows:
        n = int(count)
        total_unread += n
        unread_by_feed[str(feed_id)] = n
        cat_key = category or "Uncategorized"
        unread_by_category[cat_key] = unread_by_category.get(cat_key, 0) + n

    starred_stmt = (
        select(func.count(UserEntryState.entry_id))
        .join(Entry, Entry.id == UserEntryState.entry_id)
        .where(
            Entry.feed_id.in_(accessible_feed_ids),
            UserEntryState.user_id == auth.user.id,
            UserEntryState.is_starred.is_(True),
        )
    )
    total_starred = int((await session.execute(starred_stmt)).scalar_one())

    return EntryStatsRead(
        total_unread=total_unread,
        total_starred=total_starred,
        unread_by_feed=unread_by_feed,
        unread_by_category=unread_by_category,
    )


@router.get("/{entry_id}", response_model=EntryRead)
async def get_entry(
    entry_id: UUID,
    auth: AuthContext = Depends(require_scope("feeds:read")),
    session: AsyncSession = Depends(get_db_session),
) -> EntryRead:
    """Fetch a single entry if the user subscribes to its feed or has an accepted niche."""
    accessible_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)
    if not accessible_feed_ids:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")
    stmt = (
        select(Entry, Feed, Subscription, UserEntryState)
        .join(Feed, Feed.id == Entry.feed_id)
        .outerjoin(
            Subscription,
            and_(
                Subscription.feed_id == Entry.feed_id,
                Subscription.user_id == auth.user.id,
            ),
        )
        .outerjoin(
            UserEntryState,
            and_(
                UserEntryState.entry_id == Entry.id,
                UserEntryState.user_id == auth.user.id,
            ),
        )
        .where(Entry.id == entry_id, Entry.feed_id.in_(accessible_feed_ids))
    )
    row = (await session.execute(stmt)).one_or_none()
    if row is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")
    return _row_to_entry_read(*row)


@router.patch("/{entry_id}/state", response_model=EntryStateRead)
async def update_entry_state(
    entry_id: UUID,
    body: EntryStateUpdate,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> EntryStateRead:
    """Update read/starred state for an entry accessible via subscriptions or accepted niches."""
    accessible_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)
    if not accessible_feed_ids:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")
    entry_check = select(Entry.id).where(
        Entry.id == entry_id, Entry.feed_id.in_(accessible_feed_ids)
    )
    if (await session.execute(entry_check)).scalar_one_or_none() is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")

    state = await session.get(UserEntryState, (auth.user.id, entry_id))
    now = utcnow()
    if state is None:
        state = UserEntryState(
            user_id=auth.user.id,
            entry_id=entry_id,
            is_read=bool(body.is_read) if body.is_read is not None else False,
            is_starred=bool(body.is_starred) if body.is_starred is not None else False,
            updated_at=now,
        )
        session.add(state)
    else:
        if body.is_read is not None:
            state.is_read = body.is_read
        if body.is_starred is not None:
            state.is_starred = body.is_starred
        state.updated_at = now

    await session.commit()
    await session.refresh(state)
    return EntryStateRead(
        entry_id=state.entry_id,
        is_read=state.is_read,
        is_starred=state.is_starred,
        updated_at=state.updated_at,
    )


@router.post("/{entry_id}/retag", response_model=EntryRetagRead)
async def retag_entry(
    entry_id: UUID,
    auth: AuthContext = Depends(require_any_scope("feeds:write", "ai:write")),
    session: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    llm_client: LLMClient = Depends(get_entry_retag_llm_client),
) -> EntryRetagRead:
    """Retag a single accessible article using the user's currently active YAKE/AI policy."""
    accessible_feed_ids = await get_user_accessible_feed_ids(session, auth.user.id)
    if not accessible_feed_ids:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")
    stmt = select(Entry).where(Entry.id == entry_id, Entry.feed_id.in_(accessible_feed_ids))
    entry = (await session.execute(stmt)).scalar_one_or_none()
    if entry is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Entry not found.")

    tags, method_used = await retag_single_entry_for_user(
        session,
        user=auth.user,
        entry=entry,
        settings=settings,
        llm_client=llm_client,
    )
    return EntryRetagRead(entry_id=entry.id, tags=tags, method_used=method_used)
