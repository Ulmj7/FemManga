"""Alembic environment for Novelle's PostgreSQL schema.

Migrations run only through ``dbadmin.py migrate``, which connects as the schema owner and
passes the connection in ``config.attributes``. The API itself never changes the schema.
"""

from alembic import context

config = context.config
# Only schema comparison (development and tests) supplies the ORM metadata.
target_metadata = config.attributes.get("target_metadata")


def run_migrations_offline():
    # Produces reviewable SQL without connecting: alembic upgrade head --sql
    context.configure(dialect_name="postgresql", literal_binds=True, target_metadata=target_metadata)
    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online():
    connection = config.attributes.get("connection")
    if connection is None:
        raise SystemExit("Run migrations with dbadmin.py, which supplies the database connection.")
    context.configure(connection=connection, target_metadata=target_metadata,
                      compare_type=True, compare_server_default=True)
    with context.begin_transaction():
        context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
