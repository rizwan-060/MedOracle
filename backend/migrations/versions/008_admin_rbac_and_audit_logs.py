"""Add admin RBAC columns to users and immutable admin_audit_logs table (Step 16.1).

Revision ID: 008_admin_rbac_and_audit_logs
Revises: 007_sync_schema_models
Create Date: 2026-12-26 10:50:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "008_admin_rbac_and_audit_logs"
down_revision: Union[str, None] = "007_add_patient_habit_fields"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def _existing_columns(inspector: sa.Inspector, table_name: str) -> set[str]:
    return {col["name"] for col in inspector.get_columns(table_name)}


def _existing_indexes(inspector: sa.Inspector, table_name: str) -> set[str]:
    return {idx["name"] for idx in inspector.get_indexes(table_name) if idx.get("name")}


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    user_cols = _existing_columns(inspector, "users")
    if "role" not in user_cols:
        op.add_column(
            "users",
            sa.Column(
                "role",
                sa.String(length=30),
                nullable=False,
                server_default="patient",
            ),
        )
    if "is_admin" not in user_cols:
        op.add_column(
            "users",
            sa.Column(
                "is_admin",
                sa.Boolean(),
                nullable=False,
                server_default=sa.false(),
            ),
        )

    user_indexes = _existing_indexes(inspector, "users")
    if "ix_users_role" not in user_indexes:
        op.create_index("ix_users_role", "users", ["role"])
    if "ix_users_is_admin" not in user_indexes:
        op.create_index("ix_users_is_admin", "users", ["is_admin"])

    if "admin_audit_logs" not in existing_tables:
        op.create_table(
            "admin_audit_logs",
            sa.Column("id", sa.String(length=36), primary_key=True),
            sa.Column(
                "admin_user_id",
                sa.String(length=36),
                sa.ForeignKey("users.id", ondelete="RESTRICT"),
                nullable=False,
            ),
            sa.Column("action", sa.String(length=100), nullable=False),
            sa.Column("target_type", sa.String(length=100), nullable=False),
            sa.Column("target_id", sa.String(length=100), nullable=True),
            sa.Column("details", sa.JSON(), nullable=False),
            sa.Column(
                "outcome",
                sa.String(length=20),
                nullable=False,
                server_default="success",
            ),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                nullable=False,
                server_default=sa.func.now(),
            ),
        )
        op.create_index(
            "ix_admin_audit_logs_admin_user_id",
            "admin_audit_logs",
            ["admin_user_id"],
        )
        op.create_index(
            "ix_admin_audit_logs_action",
            "admin_audit_logs",
            ["action"],
        )
        op.create_index(
            "ix_admin_audit_logs_target_type",
            "admin_audit_logs",
            ["target_type"],
        )
        op.create_index(
            "ix_admin_audit_logs_target_id",
            "admin_audit_logs",
            ["target_id"],
        )
        op.create_index(
            "ix_admin_audit_logs_created_at",
            "admin_audit_logs",
            ["created_at"],
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_tables = set(inspector.get_table_names())

    if "admin_audit_logs" in existing_tables:
        for idx_name in (
            "ix_admin_audit_logs_created_at",
            "ix_admin_audit_logs_target_id",
            "ix_admin_audit_logs_target_type",
            "ix_admin_audit_logs_action",
            "ix_admin_audit_logs_admin_user_id",
        ):
            if idx_name in _existing_indexes(inspector, "admin_audit_logs"):
                op.drop_index(idx_name, table_name="admin_audit_logs")
        op.drop_table("admin_audit_logs")

    user_indexes = _existing_indexes(inspector, "users")
    if "ix_users_is_admin" in user_indexes:
        op.drop_index("ix_users_is_admin", table_name="users")
    if "ix_users_role" in user_indexes:
        op.drop_index("ix_users_role", table_name="users")

    user_cols = _existing_columns(inspector, "users")
    if "is_admin" in user_cols:
        op.drop_column("users", "is_admin")
    if "role" in user_cols:
        op.drop_column("users", "role")
