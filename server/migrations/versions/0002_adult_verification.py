"""Store the latest 18+ verification request for each reader."""

from alembic import op
import sqlalchemy as sa


revision = "0002_adult_verification"
down_revision = "0001_baseline"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "adult_verification_requests",
        sa.Column("user_id", sa.String(), nullable=False),
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("status", sa.String(), nullable=False),
        sa.Column("requested_at", sa.String(), nullable=False),
        sa.CheckConstraint("status IN ('pending', 'approved', 'declined')",
                           name="adult_verification_requests_status_check"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE",
                                name="adult_verification_requests_user_id_fkey"),
        sa.PrimaryKeyConstraint("user_id", name="adult_verification_requests_pkey"),
        sa.UniqueConstraint("id", name="adult_verification_requests_id_key"),
    )


def downgrade():
    op.drop_table("adult_verification_requests")
