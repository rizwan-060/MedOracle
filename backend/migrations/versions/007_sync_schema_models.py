"""Sync missing model columns and diagnostic_feedbacks table with SQLAlchemy models.

Revision ID: 007_sync_schema_models
Revises: 006_doctor_directory_metadata
Create Date: 2026-12-16 00:16:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "007_sync_schema_models"
down_revision: Union[str, None] = "006_doctor_directory_metadata"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _existing_columns(inspector: sa.Inspector, table_name: str) -> set[str]:
    return {col["name"] for col in inspector.get_columns(table_name)}


def _existing_indexes(inspector: sa.Inspector, table_name: str) -> set[str]:
    return {idx["name"] for idx in inspector.get_indexes(table_name) if idx.get("name")}


def _add_columns_if_missing(
    inspector: sa.Inspector, table_name: str, columns: list[sa.Column]
) -> None:
    existing = _existing_columns(inspector, table_name)
    for column in columns:
        if column.name not in existing:
            op.add_column(table_name, column)


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    if "diagnostic_feedbacks" not in existing_tables:
        op.create_table(
            "diagnostic_feedbacks",
            sa.Column("id", sa.String(length=36), primary_key=True),
            sa.Column(
                "user_id",
                sa.String(length=36),
                sa.ForeignKey("users.id"),
                nullable=False,
            ),
            sa.Column(
                "analysis_session_id",
                sa.String(length=36),
                sa.ForeignKey("analysis_sessions.id"),
                nullable=True,
            ),
            sa.Column("target_disease", sa.String(length=50), nullable=False),
            sa.Column("features", sa.JSON(), nullable=False),
            sa.Column("ground_truth_label", sa.String(length=100), nullable=False),
            sa.Column("predicted_label", sa.String(length=100), nullable=True),
            sa.Column("confidence_at_prediction", sa.Float(), nullable=True),
            sa.Column("clinician_notes", sa.Text(), nullable=True),
            sa.Column(
                "is_used_for_retraining",
                sa.Boolean(),
                nullable=False,
                server_default=sa.false(),
            ),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            ),
            sa.Column(
                "updated_at",
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            ),
        )
        op.create_index(
            "ix_diagnostic_feedbacks_user_id",
            "diagnostic_feedbacks",
            ["user_id"],
        )
        op.create_index(
            "ix_diagnostic_feedbacks_analysis_session_id",
            "diagnostic_feedbacks",
            ["analysis_session_id"],
        )
        op.create_index(
            "ix_diagnostic_feedbacks_target_disease",
            "diagnostic_feedbacks",
            ["target_disease"],
        )

    _add_columns_if_missing(
        inspector,
        "agent_outputs",
        [
            sa.Column(
                "round_number",
                sa.Integer(),
                nullable=False,
                server_default="1",
            ),
            sa.Column("target_agent_role", sa.String(length=50), nullable=True),
            sa.Column(
                "confidence_delta",
                sa.Float(),
                nullable=False,
                server_default="0.0",
            ),
        ],
    )
    if "ix_agent_outputs_round_number" not in _existing_indexes(inspector, "agent_outputs"):
        op.create_index("ix_agent_outputs_round_number", "agent_outputs", ["round_number"])

    _add_columns_if_missing(
        inspector,
        "analysis_sessions",
        [
            sa.Column(
                "urgency_level",
                sa.String(length=30),
                nullable=False,
                server_default="routine",
            ),
            sa.Column("consensus_score", sa.Float(), nullable=True),
            sa.Column(
                "debate_rounds_count",
                sa.Integer(),
                nullable=False,
                server_default="1",
            ),
            sa.Column(
                "has_minority_dissent",
                sa.Boolean(),
                nullable=False,
                server_default=sa.false(),
            ),
            sa.Column(
                "doctor_recommendations",
                sa.JSON(),
                nullable=False,
                server_default="[]",
            ),
        ],
    )
    if "ix_analysis_sessions_symptom_report_id" not in _existing_indexes(
        inspector, "analysis_sessions"
    ):
        op.create_index(
            "ix_analysis_sessions_symptom_report_id",
            "analysis_sessions",
            ["symptom_report_id"],
        )

    _add_columns_if_missing(
        inspector,
        "lab_results",
        [
            sa.Column("document_url", sa.String(length=500), nullable=True),
            sa.Column(
                "document_type",
                sa.String(length=50),
                nullable=False,
                server_default="manual_entry",
            ),
            sa.Column("ocr_raw_text", sa.Text(), nullable=True),
            sa.Column("ocr_confidence", sa.Float(), nullable=True),
            sa.Column(
                "is_verified",
                sa.Boolean(),
                nullable=False,
                server_default=sa.false(),
            ),
        ],
    )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    lab_cols = _existing_columns(inspector, "lab_results")
    for col_name in (
        "is_verified",
        "ocr_confidence",
        "ocr_raw_text",
        "document_type",
        "document_url",
    ):
        if col_name in lab_cols:
            op.drop_column("lab_results", col_name)

    if "ix_analysis_sessions_symptom_report_id" in _existing_indexes(
        inspector, "analysis_sessions"
    ):
        op.drop_index("ix_analysis_sessions_symptom_report_id", table_name="analysis_sessions")
    session_cols = _existing_columns(inspector, "analysis_sessions")
    for col_name in (
        "doctor_recommendations",
        "has_minority_dissent",
        "debate_rounds_count",
        "consensus_score",
        "urgency_level",
    ):
        if col_name in session_cols:
            op.drop_column("analysis_sessions", col_name)

    if "ix_agent_outputs_round_number" in _existing_indexes(inspector, "agent_outputs"):
        op.drop_index("ix_agent_outputs_round_number", table_name="agent_outputs")
    agent_cols = _existing_columns(inspector, "agent_outputs")
    for col_name in ("confidence_delta", "target_agent_role", "round_number"):
        if col_name in agent_cols:
            op.drop_column("agent_outputs", col_name)

    if "diagnostic_feedbacks" in existing_tables:
        op.drop_index("ix_diagnostic_feedbacks_target_disease", table_name="diagnostic_feedbacks")
        op.drop_index(
            "ix_diagnostic_feedbacks_analysis_session_id", table_name="diagnostic_feedbacks"
        )
        op.drop_index("ix_diagnostic_feedbacks_user_id", table_name="diagnostic_feedbacks")
        op.drop_table("diagnostic_feedbacks")
