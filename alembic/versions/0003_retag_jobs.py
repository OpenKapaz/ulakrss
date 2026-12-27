"""Add retag_jobs table for queued batched article retagging.

Revision ID: 0003_retag_jobs
Revises: 0002_user_ai_config_default
Create Date: 2026-12-27
"""

from __future__ import annotations

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

from ulakrss.db.types import UTCDateTime

revision: str = "0003_retag_jobs"
down_revision: str | None = "0002_user_ai_config_default"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "retag_jobs",
        sa.Column("id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("user_id", sa.Uuid(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False, server_default="pending"),
        sa.Column("method_label", sa.String(length=128), nullable=False, server_default="yake"),
        sa.Column("batch_size", sa.Integer(), nullable=False, server_default="15"),
        sa.Column("total_entries", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("processed_entries", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("failed_entries", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("cursor_published_at", UTCDateTime(), nullable=True),
        sa.Column("cursor_entry_id", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("error", sa.Text(), nullable=True),
        sa.Column("claim_token", sa.Uuid(as_uuid=True), nullable=True),
        sa.Column("claimed_at", UTCDateTime(), nullable=True),
        sa.Column("lease_expires_at", UTCDateTime(), nullable=True),
        sa.Column("created_at", UTCDateTime(), nullable=False),
        sa.Column("updated_at", UTCDateTime(), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_retag_jobs_user_id_users",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_retag_jobs"),
    )
    op.create_index("ix_retag_jobs_user_id", "retag_jobs", ["user_id"])
    op.create_index("ix_retag_jobs_user_status", "retag_jobs", ["user_id", "status"])
    op.create_index("ix_retag_jobs_status_created", "retag_jobs", ["status", "created_at"])


def downgrade() -> None:
    op.drop_index("ix_retag_jobs_status_created", table_name="retag_jobs")
    op.drop_index("ix_retag_jobs_user_status", table_name="retag_jobs")
    op.drop_index("ix_retag_jobs_user_id", table_name="retag_jobs")
    op.drop_table("retag_jobs")
