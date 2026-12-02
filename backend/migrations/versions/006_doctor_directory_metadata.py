"""Add provenance, verification, normalization, and coordinate constraints to doctors (Step 14.1).

Revision ID: 006_doctor_directory_metadata
Revises: 005_counterfactual_scenarios
Create Date: 2026-12-03 00:11:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "006_doctor_directory_metadata"
down_revision: Union[str, None] = "005_counterfactual_scenarios"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("doctors")}

    if "qualification" not in existing_cols:
        op.add_column("doctors", sa.Column("qualification", sa.String(length=255), nullable=True))
    if "experience_years" not in existing_cols:
        op.add_column("doctors", sa.Column("experience_years", sa.Integer(), nullable=True))
    if "consultation_fee" not in existing_cols:
        op.add_column("doctors", sa.Column("consultation_fee", sa.Float(), nullable=True))
    if "available_days" not in existing_cols:
        op.add_column(
            "doctors",
            sa.Column("available_days", sa.JSON(), nullable=False, server_default="[]"),
        )

    op.add_column(
        "doctors",
        sa.Column(
            "specialty_normalized",
            sa.String(length=100),
            nullable=False,
            server_default="",
        ),
    )
    op.add_column(
        "doctors",
        sa.Column("rating_count", sa.Integer(), nullable=False, server_default="0"),
    )
    op.add_column(
        "doctors",
        sa.Column(
            "record_source",
            sa.String(length=100),
            nullable=False,
            server_default="manual",
        ),
    )
    op.add_column(
        "doctors",
        sa.Column(
            "is_verified",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    op.add_column(
        "doctors",
        sa.Column(
            "is_synthetic",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    op.add_column(
        "doctors",
        sa.Column("last_verified_at", sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column(
        "doctors",
        sa.Column(
            "is_active",
            sa.Boolean(),
            nullable=False,
            server_default=sa.true(),
        ),
    )

    op.execute(
        "UPDATE doctors "
        "SET specialty_normalized = LOWER(REPLACE(REPLACE(TRIM(specialty), '-', ' '), ' ', '_')) "
        "WHERE specialty IS NOT NULL"
    )

    op.create_index("ix_doctors_specialty_normalized", "doctors", ["specialty_normalized"])
    op.create_index("ix_doctors_area", "doctors", ["area"])
    op.create_index("ix_doctors_is_verified", "doctors", ["is_verified"])
    op.create_index("ix_doctors_is_synthetic", "doctors", ["is_synthetic"])
    op.create_index("ix_doctors_is_active", "doctors", ["is_active"])

    with op.batch_alter_table("doctors") as batch_op:
        batch_op.create_check_constraint(
            "ck_doctors_latitude_range",
            "latitude IS NULL OR (latitude >= -90.0 AND latitude <= 90.0)",
        )
        batch_op.create_check_constraint(
            "ck_doctors_longitude_range",
            "longitude IS NULL OR (longitude >= -180.0 AND longitude <= 180.0)",
        )
        batch_op.create_check_constraint(
            "ck_doctors_rating_range",
            "rating >= 0.0 AND rating <= 5.0",
        )
        batch_op.create_check_constraint(
            "ck_doctors_rating_count_non_negative",
            "rating_count >= 0",
        )


def downgrade() -> None:
    with op.batch_alter_table("doctors") as batch_op:
        batch_op.drop_constraint("ck_doctors_rating_count_non_negative", type_="check")
        batch_op.drop_constraint("ck_doctors_rating_range", type_="check")
        batch_op.drop_constraint("ck_doctors_longitude_range", type_="check")
        batch_op.drop_constraint("ck_doctors_latitude_range", type_="check")

    op.drop_index("ix_doctors_is_active", table_name="doctors")
    op.drop_index("ix_doctors_is_synthetic", table_name="doctors")
    op.drop_index("ix_doctors_is_verified", table_name="doctors")
    op.drop_index("ix_doctors_area", table_name="doctors")
    op.drop_index("ix_doctors_specialty_normalized", table_name="doctors")

    op.drop_column("doctors", "is_active")
    op.drop_column("doctors", "last_verified_at")
    op.drop_column("doctors", "is_synthetic")
    op.drop_column("doctors", "is_verified")
    op.drop_column("doctors", "record_source")
    op.drop_column("doctors", "rating_count")
    op.drop_column("doctors", "specialty_normalized")

    bind = op.get_bind()
    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("doctors")}
    for col_name in ("available_days", "consultation_fee", "experience_years", "qualification"):
        if col_name in existing_cols:
            op.drop_column("doctors", col_name)
