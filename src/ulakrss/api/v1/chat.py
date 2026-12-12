"""Interactive Agent Chat SSE streaming endpoint grounded in subscribed RSS entries."""

from __future__ import annotations

import json
from collections.abc import AsyncIterator
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import StreamingResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ulakrss.auth.dependencies import AuthContext, require_scope
from ulakrss.config import Settings, get_settings
from ulakrss.db.models import ArchivedChat, utcnow
from ulakrss.db.session import get_db_session
from ulakrss.schemas.ai import (
    ArchivedChatCreate,
    ArchivedChatMessage,
    ArchivedChatRead,
    ArchivedChatSummary,
    ChatStreamRequest,
)
from ulakrss.services.ai.chat import build_chat_messages, retrieve_chat_context
from ulakrss.services.ai.dashboards import AIConfigMissingError, resolve_user_ai_config
from ulakrss.services.ai.llm import LiteLLMClient, LLMClient, LLMServiceError

router = APIRouter(prefix="/chat", tags=["chat"])

SSE_HEADERS = {
    "Cache-Control": "no-cache",
    "Connection": "keep-alive",
    "X-Accel-Buffering": "no",
}


def get_llm_client(settings: Settings = Depends(get_settings)) -> LLMClient:
    """FastAPI dependency returning the LLMClient (overrideable in tests)."""
    return LiteLLMClient(settings=settings)


def _format_sse(event: str, data: object) -> str:
    return f"event: {event}\ndata: {json.dumps(data, default=str)}\n\n"


@router.post("/stream")
async def stream_chat(
    body: ChatStreamRequest,
    auth: AuthContext = Depends(require_scope("ai:write")),
    session: AsyncSession = Depends(get_db_session),
    settings: Settings = Depends(get_settings),
    llm_client: LLMClient = Depends(get_llm_client),
) -> StreamingResponse:
    """Retrieve relevant subscribed RSS entries via FTS + recency and stream a cited answer."""
    try:
        resolved_ai = await resolve_user_ai_config(
            session,
            user_id=auth.user.id,
            settings=settings,
            ai_config_id=body.ai_config_id,
        )
    except AIConfigMissingError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    retrieval = await retrieve_chat_context(
        session,
        user_id=auth.user.id,
        query=body.message,
        feed_ids=body.feed_ids,
        tags=body.tags,
        timeframe_days=body.timeframe_days,
    )
    context_entries = retrieval.entries
    messages = build_chat_messages(
        user_message=body.message,
        history=body.history,
        context_entries=context_entries,
        effective_tags_by_id=retrieval.effective_tags_by_id,
        effective_timeframe_days=retrieval.effective_timeframe_days,
        retrieval_mode=retrieval.retrieval_mode,
    )
    sources_payload = [
        {
            "entry_id": str(entry.id),
            "feed_id": str(entry.feed_id),
            "title": entry.title,
            "url": entry.url,
            "tags": retrieval.effective_tags_by_id.get(entry.id, []),
            "published_at": entry.published_at.isoformat(),
        }
        for entry in context_entries
    ]

    async def _event_generator() -> AsyncIterator[str]:
        yield _format_sse(
            "sources",
            {
                "sources": sources_payload,
                "effective_timeframe_days": retrieval.effective_timeframe_days,
                "retrieval_mode": retrieval.retrieval_mode,
            },
        )
        try:
            async for delta in llm_client.stream_chat(resolved_ai, messages=messages):
                yield _format_sse("delta", {"content": delta})
            yield _format_sse("done", {"model_used": resolved_ai.litellm_model})
        except LLMServiceError as exc:
            yield _format_sse("error", {"detail": str(exc)})

    return StreamingResponse(
        _event_generator(),
        media_type="text/event-stream",
        headers=SSE_HEADERS,
    )


def _derive_archive_title(body: ArchivedChatCreate) -> str:
    if body.title and body.title.strip():
        return body.title.strip()[:255]
    for msg in body.messages:
        if msg.role == "user" and msg.content.strip():
            first_line = msg.content.strip().splitlines()[0]
            return (first_line[:77] + "...") if len(first_line) > 80 else first_line
    return "Archived Chat"


def _to_archive_summary(row: ArchivedChat) -> ArchivedChatSummary:
    return ArchivedChatSummary(
        id=row.id,
        title=row.title,
        message_count=len(row.messages_json or []),
        timeframe_days=row.timeframe_days,
        scoped_feed_ids=row.scoped_feed_ids,
        scoped_tags=row.scoped_tags,
        created_at=row.created_at,
    )


def _to_archive_read(row: ArchivedChat) -> ArchivedChatRead:
    messages = [ArchivedChatMessage.model_validate(m) for m in (row.messages_json or [])]
    return ArchivedChatRead(
        id=row.id,
        title=row.title,
        message_count=len(messages),
        timeframe_days=row.timeframe_days,
        scoped_feed_ids=row.scoped_feed_ids,
        scoped_tags=row.scoped_tags,
        created_at=row.created_at,
        messages=messages,
    )


@router.post("/archives", response_model=ArchivedChatRead, status_code=status.HTTP_201_CREATED)
async def archive_chat(
    body: ArchivedChatCreate,
    auth: AuthContext = Depends(require_scope("ai:write")),
    session: AsyncSession = Depends(get_db_session),
) -> ArchivedChatRead:
    """Persist an opt-in read-only snapshot of a chat session for later viewing."""
    scoped_tags = (
        [t.strip().lstrip("#").lower() for t in body.scoped_tags if t.strip()]
        if body.scoped_tags
        else None
    )
    row = ArchivedChat(
        user_id=auth.user.id,
        title=_derive_archive_title(body),
        messages_json=[m.model_dump(mode="json") for m in body.messages],
        timeframe_days=body.timeframe_days,
        scoped_feed_ids=(
            [str(fid) for fid in body.scoped_feed_ids] if body.scoped_feed_ids else None
        ),
        scoped_tags=scoped_tags or None,
        created_at=utcnow(),
    )
    session.add(row)
    await session.commit()
    await session.refresh(row)
    return _to_archive_read(row)


@router.get("/archives", response_model=list[ArchivedChatSummary])
async def list_archived_chats(
    limit: int = Query(default=50, ge=1, le=100),
    auth: AuthContext = Depends(require_scope("ai:read")),
    session: AsyncSession = Depends(get_db_session),
) -> list[ArchivedChatSummary]:
    """List read-only archived chats owned by the authenticated user."""
    stmt = (
        select(ArchivedChat)
        .where(ArchivedChat.user_id == auth.user.id)
        .order_by(ArchivedChat.created_at.desc())
        .limit(limit)
    )
    rows = (await session.execute(stmt)).scalars().all()
    return [_to_archive_summary(r) for r in rows]


@router.get("/archives/{archive_id}", response_model=ArchivedChatRead)
async def get_archived_chat(
    archive_id: UUID,
    auth: AuthContext = Depends(require_scope("ai:read")),
    session: AsyncSession = Depends(get_db_session),
) -> ArchivedChatRead:
    """Fetch a single read-only archived chat owned by the authenticated user."""
    stmt = select(ArchivedChat).where(
        ArchivedChat.id == archive_id,
        ArchivedChat.user_id == auth.user.id,
    )
    row = (await session.execute(stmt)).scalar_one_or_none()
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Archived chat not found."
        )
    return _to_archive_read(row)


@router.delete("/archives/{archive_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_archived_chat(
    archive_id: UUID,
    auth: AuthContext = Depends(require_scope("ai:write")),
    session: AsyncSession = Depends(get_db_session),
) -> None:
    """Delete an archived chat owned by the authenticated user."""
    stmt = select(ArchivedChat).where(
        ArchivedChat.id == archive_id,
        ArchivedChat.user_id == auth.user.id,
    )
    row = (await session.execute(stmt)).scalar_one_or_none()
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Archived chat not found."
        )
    await session.delete(row)
    await session.commit()
