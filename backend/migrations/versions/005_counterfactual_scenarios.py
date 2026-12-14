"""Add counterfactual_scenarios table (Step 13.3).

Revision ID: 005_counterfactual_scenarios
Revises: 004_disease_trajectory
Create Date: 2026-12-02 12:35:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "005_counterfactual_scenarios"
down_revision: Union[str, None] = "004_disease_trajectory"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "counterfactual_scenarios",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column(
            "user_id",
            sa.String(length=36),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "baseline_forecast_id",
            sa.String(length=36),
            sa.ForeignKey("disease_trajectory_forecasts.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "analysis_session_id",
            sa.String(length=36),
            sa.ForeignKey("analysis_sessions.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("disease_domain", sa.String(length=50), nullable=False, server_default="cardiovascular"),
        sa.Column("status", sa.String(length=40), nullable=False),
        sa.Column("model_version", sa.String(length=100), nullable=False),
        sa.Column("epistemic_doubt_score", sa.Float(), nullable=False, server_default="0.0"),
        sa.Column("interventions_input", sa.JSON(), nullable=False),
        sa.Column("scenario_payload", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_counterfactual_scenarios_user_id", "counterfactual_scenarios", ["user_id"])
    op.create_index(
        "ix_counterfactual_scenarios_baseline_forecast_id",
        "counterfactual_scenarios",
        ["baseline_forecast_id"],
    )
    op.create_index(
        "ix_counterfactual_scenarios_analysis_session_id",
        "counterfactual_scenarios",
        ["analysis_session_id"],
    )


def downgrade() -> None:
    op.drop_index("ix_counterfactual_scenarios_analysis_session_id", table_name="counterfactual_scenarios")
    op.drop_index("ix_counterfactual_scenarios_baseline_forecast_id", table_name="counterfactual_scenarios")
    op.drop_index("ix_counterfactual_scenarios_user_id", table_name="counterfactual_scenarios")
    op.drop_table("counterfactual_scenarios")

