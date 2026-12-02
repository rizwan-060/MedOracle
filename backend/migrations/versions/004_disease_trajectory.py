"""Add disease_trajectory_forecasts and trajectory_outcome_observations tables (Step 13.2).

Revision ID: 004_disease_trajectory
Revises: 003_reasoning_graph_metadata
Create Date: 2026-12-02 12:22:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "004_disease_trajectory"
down_revision: Union[str, None] = "003_reasoning_graph_metadata"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "disease_trajectory_forecasts",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column(
            "user_id",
            sa.String(length=36),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "analysis_session_id",
            sa.String(length=36),
            sa.ForeignKey("analysis_sessions.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("model_version", sa.String(length=100), nullable=False),
        sa.Column("model_type", sa.String(length=60), nullable=False),
        sa.Column("disease_domain", sa.String(length=50), nullable=False, server_default="cardiovascular"),
        sa.Column("overall_direction", sa.String(length=30), nullable=False),
        sa.Column("current_risk_percent", sa.Float(), nullable=True),
        sa.Column("epistemic_doubt_score", sa.Float(), nullable=False, server_default="0.0"),
        sa.Column("forecast_payload", sa.JSON(), nullable=False),
        sa.Column("input_evidence_refs", sa.JSON(), nullable=False),
        sa.Column("safety_warnings_preserved", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_disease_trajectory_forecasts_user_id", "disease_trajectory_forecasts", ["user_id"])
    op.create_index(
        "ix_disease_trajectory_forecasts_analysis_session_id",
        "disease_trajectory_forecasts",
        ["analysis_session_id"],
    )

    op.create_table(
        "trajectory_outcome_observations",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column(
            "forecast_id",
            sa.String(length=36),
            sa.ForeignKey("disease_trajectory_forecasts.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "user_id",
            sa.String(length=36),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("observed_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("actual_outcome_label", sa.Integer(), nullable=True),
        sa.Column("observed_risk_percent", sa.Float(), nullable=True),
        sa.Column("observed_biomarkers", sa.JSON(), nullable=False),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_trajectory_outcome_observations_forecast_id", "trajectory_outcome_observations", ["forecast_id"])
    op.create_index("ix_trajectory_outcome_observations_user_id", "trajectory_outcome_observations", ["user_id"])


def downgrade() -> None:
    op.drop_index("ix_trajectory_outcome_observations_user_id", table_name="trajectory_outcome_observations")
    op.drop_index("ix_trajectory_outcome_observations_forecast_id", table_name="trajectory_outcome_observations")
    op.drop_table("trajectory_outcome_observations")
    op.drop_index("ix_disease_trajectory_forecasts_analysis_session_id", table_name="disease_trajectory_forecasts")
    op.drop_index("ix_disease_trajectory_forecasts_user_id", table_name="disease_trajectory_forecasts")
    op.drop_table("disease_trajectory_forecasts")

