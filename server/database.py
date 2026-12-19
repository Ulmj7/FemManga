"""The API's database engine: legacy SQLite or PostgreSQL, chosen by NOVELLE_DB_BACKEND.

See dbconfig.py for the settings. This module opens the engine when it is imported.
"""

import os
from pathlib import Path

from sqlalchemy import create_engine, event, text

from dbconfig import (
    DatabaseConfigError, WRITE_LOCK_KEY, postgres_engine, postgres_url, selected_backend,
    verify_postgres_schema,
)

DATA = Path(os.environ.get("NOVELLE_DATA_DIR", Path(__file__).parent / "data")).resolve()


def configure_sqlite(connection, record):
    connection.execute("PRAGMA foreign_keys=ON")
    # The legacy library backfills users.name_key with Python's casefold, which folds
    # Cyrillic letters that SQLite's lower() leaves unchanged.
    connection.create_function("casefold", 1, lambda value: value and value.casefold(), deterministic=True)


def make_engine(env=os.environ):
    backend = selected_backend(env)
    read_only = env.get("NOVELLE_DB_READ_ONLY", "0")
    if read_only not in ("0", "1"):
        raise DatabaseConfigError("NOVELLE_DB_READ_ONLY must be 0 or 1.")
    if read_only == "1" and backend != "postgresql":
        raise DatabaseConfigError("NOVELLE_DB_READ_ONLY=1 requires PostgreSQL.")
    if backend == "postgresql":
        return postgres_engine(postgres_url(env), read_only=read_only == "1",
                               pool_size=5, max_overflow=5, pool_timeout=10, pool_recycle=1800)
    engine = create_engine("sqlite:///" + str(DATA / "novelle.sqlite3"), connect_args={"timeout": 30})
    event.listen(engine, "connect", configure_sqlite)
    return engine


engine = make_engine()
BACKEND = engine.dialect.name


def begin_write(db):
    """Serialize a change with every other writer before reading the rows it depends on."""
    connection = db.connection()
    if connection.dialect.name == "postgresql":
        connection.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": WRITE_LOCK_KEY})
    else:
        connection.exec_driver_sql("BEGIN IMMEDIATE")
    return connection


def prepare_sqlite(metadata):
    """Create or extend the legacy SQLite library in place, as earlier releases did."""
    metadata.create_all(engine)
    with engine.begin() as connection:
        connection.exec_driver_sql("BEGIN IMMEDIATE")
        for table, column, definition in [
            ("series", "status_key", "TEXT NOT NULL DEFAULT 'ongoing'"),
            ("series", "adult", "BOOLEAN NOT NULL DEFAULT 0"),
            ("users", "adult", "BOOLEAN NOT NULL DEFAULT 0"),
            ("users", "name_key", "TEXT NOT NULL DEFAULT ''"),
        ]:
            columns = {row[1] for row in connection.exec_driver_sql(f"PRAGMA table_info({table})")}
            if column not in columns:
                connection.exec_driver_sql(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")
        # Accounts written by an older release have no search key yet.
        connection.exec_driver_sql("UPDATE users SET name_key = casefold(name) WHERE name_key = '' AND name != ''")


def prepare_database(metadata):
    """Make sure the configured database can serve this release before accepting requests."""
    if BACKEND == "sqlite":
        prepare_sqlite(metadata)
        return
    try:
        with engine.connect() as connection:
            verify_postgres_schema(connection)
    except DatabaseConfigError:
        raise
    except Exception as error:
        raise DatabaseConfigError(
            f"Cannot connect to PostgreSQL ({type(error).__name__}). The API will not start without it.") from None


def check_database():
    """Raise unless the configured database answers and has the schema this release expects."""
    with engine.connect() as connection:
        connection.execute(text("SELECT 1"))
        if BACKEND == "postgresql":
            verify_postgres_schema(connection)
