"""Pydantic v2 request and response schemas for Niches and invite-based sharing."""

from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator

from ulakrss.schemas.feeds import FeedRead


class NicheCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=1, max_length=128)
    description: str | None = Field(default=None, max_length=1000)
    feed_ids: list[str] | None = None
    categories: list[str] | None = None
    tags: list[str] | None = None


class NicheUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str | None = Field(default=None, min_length=1, max_length=128)
    description: str | None = Field(default=None, max_length=1000)
    feed_ids: list[str] | None = None
    categories: list[str] | None = None
    tags: list[str] | None = None


class NicheShareCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str | None = Field(default=None, max_length=320)
    user_id: UUID | None = None

    @model_validator(mode="after")
    def _validate_target(self) -> NicheShareCreate:
        has_email = bool(self.email and self.email.strip())
        if not has_email and self.user_id is None:
            raise ValueError("Provide either email or user_id.")
        return self


class NicheInviteRespondRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    action: Literal["accept", "decline"]


class NicheShareRead(BaseModel):
    id: UUID
    niche_id: UUID
    shared_with_user_id: UUID
    shared_with_email: str | None = None
    shared_with_display_name: str | None = None
    status: str
    created_at: datetime
    responded_at: datetime | None = None


class NicheInviteRead(BaseModel):
    share_id: UUID
    niche_id: UUID
    niche_name: str
    niche_description: str | None = None
    owner_id: UUID
    owner_email: str | None = None
    owner_display_name: str | None = None
    feed_count: int = 0
    status: str
    created_at: datetime
    responded_at: datetime | None = None


class NicheRead(BaseModel):
    id: UUID
    owner_id: UUID
    owner_email: str | None = None
    owner_display_name: str | None = None
    is_owner: bool
    share_id: UUID | None = None
    name: str
    description: str | None = None
    feed_ids: list[str] | None = None
    categories: list[str] | None = None
    tags: list[str] | None = None
    resolved_feeds: list[FeedRead] = Field(default_factory=list)
    shares: list[NicheShareRead] = Field(default_factory=list)
    created_at: datetime
    updated_at: datetime


class NicheListResponse(BaseModel):
    owned: list[NicheRead] = Field(default_factory=list)
    shared_with_me: list[NicheRead] = Field(default_factory=list)
    pending_invites: list[NicheInviteRead] = Field(default_factory=list)
