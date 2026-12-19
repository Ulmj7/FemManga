"""Baseline PostgreSQL schema, matching the SQLite library of release 3f22ec1.

Revision ID: 0001_baseline
Revises:
Create Date: 2026-12-19

IDs, timestamps and JSON keep the SQLite representation (text IDs and ISO timestamps,
JSON documents) so every value can be copied across unchanged. Unix expiry times are
64-bit. Constraint names follow PostgreSQL's own defaults.

The users_overview view gives the read-only pgAdmin role account details without
password hashes; that role is never granted the users or logins tables.
"""

from alembic import op
import sqlalchemy as sa

revision = "0001_baseline"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "users",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("email", sa.String(), nullable=False),
        sa.Column("name", sa.String(), nullable=False),
        sa.Column("name_key", sa.String(), server_default="", nullable=False),
        sa.Column("password_hash", sa.String(), nullable=False),
        sa.Column("role", sa.String(), nullable=False),
        sa.Column("created_at", sa.String(), nullable=False),
        sa.Column("adult", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="users_pkey"),
        sa.UniqueConstraint("email", name="users_email_key"),
    )
    op.create_table(
        "series",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("name_key", sa.String(), nullable=False),
        sa.Column("title", sa.String(), nullable=False),
        sa.Column("description", sa.String(), nullable=False),
        sa.Column("cover_version", sa.String(), nullable=True),
        sa.Column("status_key", sa.String(), server_default="ongoing", nullable=False),
        sa.Column("adult", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="series_pkey"),
        sa.UniqueConstraint("name_key", name="series_name_key_key"),
    )
    op.create_table(
        "effect_prices",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("price", sa.Integer(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="effect_prices_pkey"),
    )
    op.create_table(
        "home_layout",
        sa.Column("id", sa.Integer(), autoincrement=False, nullable=False),
        sa.Column("settings", sa.JSON(), nullable=False),
        sa.PrimaryKeyConstraint("id", name="home_layout_pkey"),
    )
    op.create_table(
        "logins",
        sa.Column("refresh_hash", sa.String(), nullable=False),
        sa.Column("access_hash", sa.String(), nullable=False),
        sa.Column("access_until", sa.BigInteger(), nullable=False),
        sa.Column("refresh_until", sa.BigInteger(), nullable=False),
        sa.Column("user_id", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="logins_user_id_fkey"),
        sa.PrimaryKeyConstraint("refresh_hash", name="logins_pkey"),
        sa.UniqueConstraint("access_hash", name="logins_access_hash_key"),
    )
    op.create_table(
        "chapters",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("series_id", sa.String(), nullable=False),
        sa.Column("number", sa.Float(), nullable=False),
        sa.Column("title", sa.String(), nullable=False),
        sa.Column("published_at", sa.String(), nullable=False),
        sa.Column("pages", sa.JSON(), nullable=False),
        sa.ForeignKeyConstraint(["series_id"], ["series.id"], name="chapters_series_id_fkey"),
        sa.PrimaryKeyConstraint("id", name="chapters_pkey"),
        sa.UniqueConstraint("series_id", "number", name="chapters_series_id_number_key"),
    )
    op.create_index("ix_chapters_series_id", "chapters", ["series_id"])
    op.create_table(
        "scheduled_releases",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("series_id", sa.String(), nullable=False),
        sa.Column("release_date", sa.Date(), nullable=False),
        sa.Column("description", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["series_id"], ["series.id"], ondelete="CASCADE",
                                name="scheduled_releases_series_id_fkey"),
        sa.PrimaryKeyConstraint("id", name="scheduled_releases_pkey"),
    )
    op.create_index("ix_scheduled_releases_release_date", "scheduled_releases", ["release_date"])
    op.create_index("ix_scheduled_releases_series_id", "scheduled_releases", ["series_id"])
    op.create_table(
        "reels",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("series_id", sa.String(), nullable=False),
        sa.Column("description", sa.String(), nullable=False),
        sa.Column("published_at", sa.String(), nullable=False),
        sa.Column("visible", sa.Boolean(), nullable=False),
        sa.Column("duration", sa.Double(), nullable=False),
        sa.Column("width", sa.Integer(), nullable=False),
        sa.Column("height", sa.Integer(), nullable=False),
        sa.ForeignKeyConstraint(["series_id"], ["series.id"], name="reels_series_id_fkey"),
        sa.PrimaryKeyConstraint("id", name="reels_pkey"),
    )
    op.create_table(
        "reel_likes",
        sa.Column("reel_id", sa.String(), nullable=False),
        sa.Column("user_id", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["reel_id"], ["reels.id"], name="reel_likes_reel_id_fkey"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="reel_likes_user_id_fkey"),
        sa.PrimaryKeyConstraint("reel_id", "user_id", name="reel_likes_pkey"),
    )
    op.create_table(
        "reel_views",
        sa.Column("reel_id", sa.String(), nullable=False),
        sa.Column("user_id", sa.String(), nullable=False),
        sa.Column("day", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["reel_id"], ["reels.id"], name="reel_views_reel_id_fkey"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="reel_views_user_id_fkey"),
        sa.PrimaryKeyConstraint("reel_id", "user_id", "day", name="reel_views_pkey"),
    )
    op.create_table(
        "reading_passes",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("user_id", sa.String(), nullable=False),
        sa.Column("starts_on", sa.Date(), nullable=False),
        sa.Column("ends_on", sa.Date(), nullable=False),
        sa.Column("months", sa.Integer(), nullable=False),
        sa.Column("granted_by", sa.String(), nullable=True),
        sa.Column("created_at", sa.String(), nullable=False),
        sa.ForeignKeyConstraint(["granted_by"], ["users.id"], ondelete="SET NULL",
                                name="reading_passes_granted_by_fkey"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE",
                                name="reading_passes_user_id_fkey"),
        sa.PrimaryKeyConstraint("id", name="reading_passes_pkey"),
    )
    op.create_index("ix_reading_passes_user_id", "reading_passes", ["user_id"])
    op.create_table(
        "premium_orders",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("user_id", sa.String(), nullable=False),
        sa.Column("plan_id", sa.String(), nullable=False),
        sa.Column("plan_name", sa.String(), nullable=False),
        sa.Column("months", sa.Integer(), nullable=False),
        sa.Column("price", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(), nullable=False),
        sa.Column("created_at", sa.String(), nullable=False),
        sa.Column("decided_at", sa.String(), nullable=True),
        sa.Column("decided_by", sa.String(), nullable=True),
        sa.Column("pass_id", sa.String(), nullable=True),
        sa.ForeignKeyConstraint(["decided_by"], ["users.id"], ondelete="SET NULL",
                                name="premium_orders_decided_by_fkey"),
        sa.ForeignKeyConstraint(["pass_id"], ["reading_passes.id"], ondelete="SET NULL",
                                name="premium_orders_pass_id_fkey"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE",
                                name="premium_orders_user_id_fkey"),
        sa.PrimaryKeyConstraint("id", name="premium_orders_pkey"),
    )
    op.create_index("ix_premium_orders_status", "premium_orders", ["status"])
    op.create_index("ix_premium_orders_user_id", "premium_orders", ["user_id"])
    op.execute(
        "CREATE VIEW users_overview AS "
        "SELECT id, email, name, role, created_at, adult FROM users"
    )


def downgrade():
    # Only for disposable test databases. Production never downgrades: restore a backup instead.
    op.execute("DROP VIEW users_overview")
    for table in ("premium_orders", "reading_passes", "reel_views", "reel_likes", "reels",
                  "scheduled_releases", "chapters", "logins", "home_layout", "effect_prices",
                  "series", "users"):
        op.drop_table(table)
