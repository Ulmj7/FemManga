"""Database settings shared by the API and the dbadmin tool. Importing this has no side effects.

NOVELLE_DB_BACKEND chooses the database explicitly:

* ``sqlite`` (the default) keeps the legacy LAN library file in NOVELLE_DATA_DIR.
* ``postgresql`` connects with NOVELLE_DB_HOST, NOVELLE_DB_PORT, NOVELLE_DB_NAME,
  NOVELLE_DB_USER and the password in NOVELLE_DB_PASSWORD_FILE.

PostgreSQL never falls back to SQLite. A missing setting, unreadable password file,
unreachable server or unexpected schema revision stops the caller with an error that
names the problem without revealing credentials.
"""

import os
from functools import cache
from pathlib import Path

from sqlalchemy import URL, create_engine

MIGRATIONS = Path(__file__).parent / "migrations"
PG_SETTINGS = ("NOVELLE_DB_HOST", "NOVELLE_DB_PORT", "NOVELLE_DB_NAME", "NOVELLE_DB_USER",
               "NOVELLE_DB_PASSWORD_FILE")
# Every PostgreSQL writer takes this transaction-level advisory lock ("NOVELLE" in ASCII),
# so dependent reads and writes stay serialized as they were under SQLite's BEGIN IMMEDIATE.
WRITE_LOCK_KEY = 0x4E4F56454C4C45


class DatabaseConfigError(RuntimeError):
    """The database settings or schema cannot be used safely."""


def selected_backend(env=os.environ):
    backend = env.get("NOVELLE_DB_BACKEND", "sqlite")
    if backend not in ("sqlite", "postgresql"):
        raise DatabaseConfigError("NOVELLE_DB_BACKEND must be 'sqlite' or 'postgresql'.")
    if backend == "sqlite" and (stray := [name for name in PG_SETTINGS if env.get(name)]):
        # A typo in the backend name must not quietly reopen the old SQLite file.
        raise DatabaseConfigError(
            f"{', '.join(stray)} is set, but NOVELLE_DB_BACKEND is not 'postgresql'.")
    return backend


def read_secret(path_value, setting):
    try:
        secret = Path(path_value).read_text(encoding="utf-8").strip("\r\n")
    except (OSError, UnicodeDecodeError):
        raise DatabaseConfigError(f"Cannot read the file named by {setting}.") from None
    if not secret:
        raise DatabaseConfigError(f"The file named by {setting} is empty.")
    return secret


def postgres_url(env=os.environ, *, user_setting="NOVELLE_DB_USER",
                 password_setting="NOVELLE_DB_PASSWORD_FILE", default_user=None):
    user = env.get(user_setting) or default_user
    required = ("NOVELLE_DB_HOST", "NOVELLE_DB_NAME", password_setting)
    missing = [name for name in required if not env.get(name)] + ([] if user else [user_setting])
    if missing:
        raise DatabaseConfigError(f"PostgreSQL needs {', '.join(missing)}.")
    try:
        port = int(env.get("NOVELLE_DB_PORT") or 5432)
    except ValueError:
        port = 0
    if not 0 < port < 65536:
        raise DatabaseConfigError("NOVELLE_DB_PORT must be a TCP port number.")
    return URL.create(
        "postgresql+psycopg",
        username=user,
        password=read_secret(env[password_setting], password_setting),
        host=env["NOVELLE_DB_HOST"],
        port=port,
        database=env["NOVELLE_DB_NAME"],
    )


def postgres_engine(url, *, application_name="novelle-api", read_only=False, **options):
    session_options = "-c statement_timeout=60000 -c idle_in_transaction_session_timeout=60000"
    if read_only:
        session_options += " -c default_transaction_read_only=on"
    return create_engine(
        url,
        # Error messages and logs never include bound values such as password hashes.
        hide_parameters=True,
        pool_pre_ping=True,
        connect_args={
            "connect_timeout": 10,
            "application_name": application_name,
            "options": session_options,
        },
        **options,
    )


def alembic_config():
    from alembic.config import Config

    config = Config()
    config.set_main_option("script_location", str(MIGRATIONS))
    return config


@cache
def expected_revision():
    from alembic.script import ScriptDirectory

    heads = ScriptDirectory.from_config(alembic_config()).get_heads()
    if len(heads) != 1:
        raise DatabaseConfigError("The migration history must have exactly one head.")
    return heads[0]


def current_revision(connection):
    from alembic.runtime.migration import MigrationContext

    heads = MigrationContext.configure(connection).get_current_heads()
    return heads[0] if len(heads) == 1 else None


def verify_postgres_schema(connection, expected=None):
    expected = expected or expected_revision()
    revision = current_revision(connection)
    if revision != expected:
        raise DatabaseConfigError(
            f"The PostgreSQL schema is at revision {revision or 'none'}, but this release needs {expected}. "
            "Run the reviewed migration first; the API never creates or changes the schema itself.")
