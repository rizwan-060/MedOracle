"""Add reasoning_graph provenance and schema version columns to analysis_sessions (Step 13.1).

Revision ID: 003_reasoning_graph_metadata
Revises: 002_debate_events
Create Date: 2026-12-01 22:55:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "003_reasoning_graph_metadata"
down_revision: Union[str, None] = "002_debate_events"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "analysis_sessions",
        sa.Column("reasoning_graph_version", sa.String(length=20), nullable=True),
    )
    op.add_column(
        "analysis_sessions",
        sa.Column("reasoning_graph_source_hash", sa.String(length=64), nullable=True),
    )
    op.add_column(
        "analysis_sessions",
        sa.Column("reasoning_graph_updated_at", sa.DateTime(timezone=True), nullable=True),
    )


def downgrade() -> None:
    op.drop_column("analysis_sessions", "reasoning_graph_updated_at")
    op.drop_column("analysis_sessions", "reasoning_graph_source_hash")
    op.drop_column("analysis_sessions", "reasoning_graph_version")
