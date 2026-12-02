"""Add provenance, verification, normalization, and coordinate constraints to doctors (Step 14.1).

Revision ID: 006_doctor_directory_metadata
Revises: 005_counterfactual_scenarios
Create Date: 2026-12-03 00:11:00
"""

import re
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "006_doctor_directory_metadata"
down_revision: Union[str, None] = "005_counterfactual_scenarios"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

_LEGACY_TRACK_TABLE = "alembic_006_doctor_legacy_cols"
_LEGACY_COLUMNS = (
    ("qualification", sa.String(length=255), True, None),
    ("experience_years", sa.Integer(), True, None),
    ("consultation_fee", sa.Float(), True, None),
    ("available_days", sa.JSON(), False, "[]"),
)


def _normalize_specialty(value: str | None) -> str:
    cleaned = (value or "").strip().lower()
    return re.sub(r"[^a-z0-9]+", "_", cleaned).strip("_")


def upgrade() -> None:
    bind = op.get_bind()
    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("doctors")}

    op.create_table(
        _LEGACY_TRACK_TABLE,
        sa.Column("column_name", sa.String(length=64), primary_key=True),
    )

    added_legacy: list[str] = []
    for col_name, col_type, nullable, server_default in _LEGACY_COLUMNS:
        if col_name not in existing_cols:
            kwargs = {"nullable": nullable}
            if server_default is not None:
                kwargs["server_default"] = server_default
            op.add_column("doctors", sa.Column(col_name, col_type, **kwargs))
            added_legacy.append(col_name)

    for col_name in added_legacy:
        bind.execute(
            sa.text(f"INSERT INTO {_LEGACY_TRACK_TABLE} (column_name) VALUES (:col)"),
            {"col": col_name},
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

    rows = bind.execute(sa.text("SELECT id, specialty FROM doctors")).fetchall()
    for row_id, specialty in rows:
        bind.execute(
            sa.text("UPDATE doctors SET specialty_normalized = :norm WHERE id = :id"),
            {"norm": _normalize_specialty(specialty), "id": row_id},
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
    bind = op.get_bind()
    insp = sa.inspect(bind)

    added_legacy: list[str] = []
    if _LEGACY_TRACK_TABLE in insp.get_table_names():
        rows = bind.execute(sa.text(f"SELECT column_name FROM {_LEGACY_TRACK_TABLE}")).fetchall()
        added_legacy = [row[0] for row in rows]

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

    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("doctors")}
    for col_name in reversed([c[0] for c in _LEGACY_COLUMNS]):
        if col_name in added_legacy and col_name in existing_cols:
            op.drop_column("doctors", col_name)

    if _LEGACY_TRACK_TABLE in sa.inspect(bind).get_table_names():
        op.drop_table(_LEGACY_TRACK_TABLE)
