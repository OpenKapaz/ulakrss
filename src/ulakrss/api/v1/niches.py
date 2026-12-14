"""Niches CRUD and invite-based multi-user sharing endpoints."""

from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from ulakrss.auth.dependencies import AuthContext, require_any_scope, require_scope
from ulakrss.db.models import Niche, NicheShare, User, utcnow
from ulakrss.db.session import get_db_session
from ulakrss.schemas.feeds import FeedRead
from ulakrss.schemas.niches import (
    NicheCreate,
    NicheInviteRead,
    NicheInviteRespondRequest,
    NicheListResponse,
    NicheRead,
    NicheShareCreate,
    NicheShareRead,
    NicheUpdate,
)
from ulakrss.services.niches import (
    get_accessible_niche,
    get_user_accepted_shared_niches,
    normalize_niche_categories,
    normalize_niche_feed_ids,
    normalize_niche_tags,
    resolve_niche_feed_ids,
    resolve_niche_feeds,
)

router = APIRouter(prefix="/niches", tags=["niches"])


def _share_to_read(share: NicheShare) -> NicheShareRead:
    recipient = share.shared_with_user
    return NicheShareRead(
        id=share.id,
        niche_id=share.niche_id,
        shared_with_user_id=share.shared_with_user_id,
        shared_with_email=recipient.email if recipient else None,
        shared_with_display_name=recipient.display_name if recipient else None,
        status=share.status,
        created_at=share.created_at,
        responded_at=share.responded_at,
    )


async def _niche_to_read(
    session: AsyncSession,
    niche: Niche,
    *,
    is_owner: bool,
    share_id: UUID | None = None,
) -> NicheRead:
    feeds = await resolve_niche_feeds(session, niche)
    shares: list[NicheShareRead] = []
    if is_owner:
        share_rows = (
            await session.execute(
                select(NicheShare)
                .options(selectinload(NicheShare.shared_with_user))
                .where(NicheShare.niche_id == niche.id)
                .order_by(NicheShare.created_at.asc())
            )
        ).scalars().all()
        shares = [_share_to_read(s) for s in share_rows]

    owner = niche.owner
    return NicheRead(
        id=niche.id,
        owner_id=niche.owner_id,
        owner_email=owner.email if owner else None,
        owner_display_name=owner.display_name if owner else None,
        is_owner=is_owner,
        share_id=share_id,
        name=niche.name,
        description=niche.description,
        feed_ids=niche.feed_ids,
        categories=niche.categories,
        tags=niche.tags,
        resolved_feeds=[FeedRead.model_validate(f) for f in feeds],
        shares=shares,
        created_at=niche.created_at,
        updated_at=niche.updated_at,
    )


async def _require_owned_niche(
    session: AsyncSession, niche_id: UUID, user_id: UUID
) -> Niche:
    """Return owned Niche or raise 403 for accepted recipients and 404 otherwise."""
    niche = (
        await session.execute(
            select(Niche).options(selectinload(Niche.owner)).where(Niche.id == niche_id)
        )
    ).scalar_one_or_none()
    if niche is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Niche not found.")
    if niche.owner_id == user_id:
        return niche
    accepted = (
        await session.execute(
            select(NicheShare.id).where(
                NicheShare.niche_id == niche_id,
                NicheShare.shared_with_user_id == user_id,
                NicheShare.status == "accepted",
            )
        )
    ).scalar_one_or_none()
    if accepted is not None:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the niche owner can modify or manage shares for this niche.",
        )
    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Niche not found.")


@router.get("", response_model=NicheListResponse)
async def list_niches(
    auth: AuthContext = Depends(require_any_scope("feeds:read", "mcp")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheListResponse:
    """List owned niches, accepted shared niches, and pending niche invites."""
    owned_rows = (
        await session.execute(
            select(Niche)
            .options(selectinload(Niche.owner))
            .where(Niche.owner_id == auth.user.id)
            .order_by(Niche.updated_at.desc(), Niche.created_at.desc())
        )
    ).scalars().all()
    owned = [await _niche_to_read(session, n, is_owner=True) for n in owned_rows]

    shared_pairs = await get_user_accepted_shared_niches(session, auth.user.id)
    shared_with_me = [
        await _niche_to_read(session, niche, is_owner=False, share_id=share.id)
        for niche, share in shared_pairs
    ]

    invite_rows = (
        await session.execute(
            select(NicheShare, Niche)
            .join(Niche, Niche.id == NicheShare.niche_id)
            .options(selectinload(Niche.owner))
            .where(
                NicheShare.shared_with_user_id == auth.user.id,
                NicheShare.status == "pending",
            )
            .order_by(NicheShare.created_at.desc())
        )
    ).all()
    pending_invites: list[NicheInviteRead] = []
    for share, niche in invite_rows:
        feed_ids = await resolve_niche_feed_ids(session, niche)
        owner = niche.owner
        pending_invites.append(
            NicheInviteRead(
                share_id=share.id,
                niche_id=niche.id,
                niche_name=niche.name,
                niche_description=niche.description,
                owner_id=niche.owner_id,
                owner_email=owner.email if owner else None,
                owner_display_name=owner.display_name if owner else None,
                feed_count=len(feed_ids),
                status=share.status,
                created_at=share.created_at,
                responded_at=share.responded_at,
            )
        )

    return NicheListResponse(
        owned=owned,
        shared_with_me=shared_with_me,
        pending_invites=pending_invites,
    )


@router.post("", response_model=NicheRead, status_code=status.HTTP_201_CREATED)
async def create_niche(
    body: NicheCreate,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheRead:
    """Create a new Niche owned by the authenticated user."""
    name = body.name.strip()
    if not name:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Niche name cannot be empty."
        )
    try:
        feed_ids = normalize_niche_feed_ids(body.feed_ids)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail=f"Invalid feed_id UUID: {exc}"
        ) from exc

    niche = Niche(
        owner_id=auth.user.id,
        name=name,
        description=body.description.strip() if body.description else None,
        feed_ids=feed_ids,
        categories=normalize_niche_categories(body.categories),
        tags=normalize_niche_tags(body.tags),
    )
    session.add(niche)
    await session.commit()
    refreshed = (
        await session.execute(
            select(Niche).options(selectinload(Niche.owner)).where(Niche.id == niche.id)
        )
    ).scalar_one()
    return await _niche_to_read(session, refreshed, is_owner=True)


@router.get("/{niche_id}", response_model=NicheRead)
async def get_niche(
    niche_id: UUID,
    auth: AuthContext = Depends(require_any_scope("feeds:read", "mcp")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheRead:
    """Return a Niche if owned by the user or accepted via share."""
    result = await get_accessible_niche(session, niche_id, auth.user.id)
    if result is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Niche not found.")
    niche, is_owner = result
    share_id: UUID | None = None
    if not is_owner:
        share_id = (
            await session.execute(
                select(NicheShare.id).where(
                    NicheShare.niche_id == niche_id,
                    NicheShare.shared_with_user_id == auth.user.id,
                    NicheShare.status == "accepted",
                )
            )
        ).scalar_one_or_none()
    return await _niche_to_read(session, niche, is_owner=is_owner, share_id=share_id)


@router.patch("/{niche_id}", response_model=NicheRead)
async def update_niche(
    niche_id: UUID,
    body: NicheUpdate,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheRead:
    """Update a Niche (owner only)."""
    niche = await _require_owned_niche(session, niche_id, auth.user.id)

    if body.name is not None:
        cleaned_name = body.name.strip()
        if not cleaned_name:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST, detail="Niche name cannot be empty."
            )
        niche.name = cleaned_name
    if body.description is not None:
        niche.description = body.description.strip() or None
    if body.feed_ids is not None:
        try:
            niche.feed_ids = normalize_niche_feed_ids(body.feed_ids)
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST, detail=f"Invalid feed_id UUID: {exc}"
            ) from exc
    if body.categories is not None:
        niche.categories = normalize_niche_categories(body.categories)
    if body.tags is not None:
        niche.tags = normalize_niche_tags(body.tags)

    niche.updated_at = utcnow()
    await session.commit()
    await session.refresh(niche)
    return await _niche_to_read(session, niche, is_owner=True)


@router.delete("/{niche_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_niche(
    niche_id: UUID,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> Response:
    """Delete a Niche (owner only)."""
    niche = await _require_owned_niche(session, niche_id, auth.user.id)
    await session.delete(niche)
    await session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/{niche_id}/shares",
    response_model=NicheShareRead,
    status_code=status.HTTP_201_CREATED,
)
async def share_niche(
    niche_id: UUID,
    body: NicheShareCreate,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheShareRead:
    """Invite another user to a Niche (owner only)."""
    await _require_owned_niche(session, niche_id, auth.user.id)

    target_user: User | None = None
    if body.user_id is not None:
        target_user = await session.get(User, body.user_id)
    elif body.email is not None:
        email_norm = body.email.strip().lower()
        target_user = (
            await session.execute(
                select(User).where(func.lower(User.email) == email_norm)
            )
        ).scalar_one_or_none()

    if target_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Target user not found.")
    if target_user.id == auth.user.id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot share a niche with yourself."
        )

    existing = (
        await session.execute(
            select(NicheShare).where(
                NicheShare.niche_id == niche_id,
                NicheShare.shared_with_user_id == target_user.id,
            )
        )
    ).scalar_one_or_none()

    now = utcnow()
    if existing is not None:
        if existing.status in {"pending", "accepted"}:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Niche already shared with user (status: {existing.status}).",
            )
        # Re-invite a previously declined user
        existing.status = "pending"
        existing.responded_at = None
        existing.created_at = now
        share = existing
    else:
        share = NicheShare(
            niche_id=niche_id,
            shared_with_user_id=target_user.id,
            status="pending",
            created_at=now,
        )
        session.add(share)

    await session.commit()
    refreshed = (
        await session.execute(
            select(NicheShare)
            .options(selectinload(NicheShare.shared_with_user))
            .where(NicheShare.id == share.id)
        )
    ).scalar_one()
    return _share_to_read(refreshed)


@router.delete("/{niche_id}/shares/{share_id}", status_code=status.HTTP_204_NO_CONTENT)
async def remove_niche_share(
    niche_id: UUID,
    share_id: UUID,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> Response:
    """Revoke a user's access or cancel a pending invite (owner only)."""
    await _require_owned_niche(session, niche_id, auth.user.id)
    share = (
        await session.execute(
            select(NicheShare).where(NicheShare.id == share_id, NicheShare.niche_id == niche_id)
        )
    ).scalar_one_or_none()
    if share is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Share not found.")
    await session.delete(share)
    await session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/invites/{share_id}/respond", response_model=NicheInviteRead)
async def respond_to_niche_invite(
    share_id: UUID,
    body: NicheInviteRespondRequest,
    auth: AuthContext = Depends(require_scope("feeds:write")),
    session: AsyncSession = Depends(get_db_session),
) -> NicheInviteRead:
    """Accept or decline a Niche share invite (recipient only)."""
    row = (
        await session.execute(
            select(NicheShare, Niche)
            .join(Niche, Niche.id == NicheShare.niche_id)
            .options(selectinload(Niche.owner))
            .where(
                NicheShare.id == share_id,
                NicheShare.shared_with_user_id == auth.user.id,
            )
        )
    ).one_or_none()
    if row is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invite not found.")

    share, niche = row
    share.status = "accepted" if body.action == "accept" else "declined"
    share.responded_at = utcnow()
    await session.commit()
    await session.refresh(share)

    feed_ids = await resolve_niche_feed_ids(session, niche)
    owner = niche.owner
    return NicheInviteRead(
        share_id=share.id,
        niche_id=niche.id,
        niche_name=niche.name,
        niche_description=niche.description,
        owner_id=niche.owner_id,
        owner_email=owner.email if owner else None,
        owner_display_name=owner.display_name if owner else None,
        feed_count=len(feed_ids),
        status=share.status,
        created_at=share.created_at,
        responded_at=share.responded_at,
    )
