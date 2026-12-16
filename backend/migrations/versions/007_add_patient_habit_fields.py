"""Add sleep_hours, daily_fruit_veg_intake, and stress_level to patient_profiles.

Revision ID: 007_add_patient_habit_fields
Revises: 006_doctor_directory_metadata
Create Date: 2026-12-16 23:06:00
"""

from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "007_add_patient_habit_fields"
down_revision: Union[str, None] = "006_doctor_directory_metadata"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    bind = op.get_bind()
    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("patient_profiles")}

    if "sleep_hours" not in existing_cols:
        op.add_column("patient_profiles", sa.Column("sleep_hours", sa.Float(), nullable=True))
    if "daily_fruit_veg_intake" not in existing_cols:
        op.add_column(
            "patient_profiles",
            sa.Column("daily_fruit_veg_intake", sa.Boolean(), nullable=True),
        )
    if "stress_level" not in existing_cols:
        op.add_column(
            "patient_profiles",
            sa.Column("stress_level", sa.String(length=20), nullable=True),
        )


def downgrade() -> None:
    bind = op.get_bind()
    existing_cols = {col["name"] for col in sa.inspect(bind).get_columns("patient_profiles")}

    if "stress_level" in existing_cols:
        op.drop_column("patient_profiles", "stress_level")
    if "daily_fruit_veg_intake" in existing_cols:
        op.drop_column("patient_profiles", "daily_fruit_veg_intake")
    if "sleep_hours" in existing_cols:
        op.drop_column("patient_profiles", "sleep_hours")

