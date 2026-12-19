"""Operator commands for Novelle's PostgreSQL database.

    python dbadmin.py provision   # bootstrap admin: roles, database and schema privileges
    python dbadmin.py migrate     # schema owner: Alembic upgrade to this release, then grants
    python dbadmin.py check       # any role: which database, schema revision and row counts
    python dbadmin.py import ...  # schema owner: one-shot copy of a verified SQLite snapshot

Connection settings come from NOVELLE_DB_HOST, NOVELLE_DB_PORT and NOVELLE_DB_NAME. Each role
reads its password from a file, never from the command line:

    bootstrap  NOVELLE_DB_BOOTSTRAP_USER (novelle_bootstrap)  NOVELLE_DB_BOOTSTRAP_PASSWORD_FILE
    migrator   NOVELLE_DB_MIGRATOR_USER  (novelle_migrator)   NOVELLE_DB_MIGRATOR_PASSWORD_FILE
    API        NOVELLE_DB_USER           (novelle_app)        NOVELLE_DB_PASSWORD_FILE
    viewer     NOVELLE_DB_VIEWER_USER    (novelle_viewer)     NOVELLE_DB_VIEWER_PASSWORD_FILE

Nothing here prints a password, connection string or table row.
"""

import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import sys

from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.pool import NullPool

from dbconfig import (
    DatabaseConfigError, alembic_config, current_revision, expected_revision, postgres_engine,
    postgres_url, read_secret,
)

ROLES = {
    "bootstrap": ("NOVELLE_DB_BOOTSTRAP_USER", "novelle_bootstrap", "NOVELLE_DB_BOOTSTRAP_PASSWORD_FILE"),
    "migrator": ("NOVELLE_DB_MIGRATOR_USER", "novelle_migrator", "NOVELLE_DB_MIGRATOR_PASSWORD_FILE"),
    "app": ("NOVELLE_DB_USER", "novelle_app", "NOVELLE_DB_PASSWORD_FILE"),
    "viewer": ("NOVELLE_DB_VIEWER_USER", "novelle_viewer", "NOVELLE_DB_VIEWER_PASSWORD_FILE"),
}
HIDDEN_FROM_VIEWER = ("users", "logins", "adult_verification_requests")


def role_name(role, env=os.environ):
    setting, default, _ = ROLES[role]
    name = env.get(setting) or default
    if not re.fullmatch(r"[a-z_][a-z0-9_]{0,62}", name):
        raise DatabaseConfigError(f"{setting} must be a plain lower-case PostgreSQL role name.")
    return name


def engine_for(role, env=os.environ):
    user_setting, default, password_setting = ROLES[role]
    url = postgres_url(env, user_setting=user_setting, password_setting=password_setting, default_user=default)
    return postgres_engine(url, application_name=f"novelle-dbadmin-{role}", poolclass=NullPool)


def scram_verifier(password, iterations=4096):
    """PostgreSQL's SCRAM-SHA-256 verifier, so the plain password never reaches the server or its logs."""
    if not re.fullmatch(r"[!-~]{20,}", password):
        raise DatabaseConfigError("Role passwords must be at least 20 printable ASCII characters without spaces.")
    salt = secrets.token_bytes(16)
    salted = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, iterations)
    client_key = hmac.new(salted, b"Client Key", "sha256").digest()
    server_key = hmac.new(salted, b"Server Key", "sha256").digest()
    encode = lambda value: base64.b64encode(value).decode()  # noqa: E731
    return (f"SCRAM-SHA-256${iterations}:{encode(salt)}"
            f"${encode(hashlib.sha256(client_key).digest())}:{encode(server_key)}")


def provision(env=os.environ):
    """Create or update the three login roles and lock the database down to them."""
    quote = lambda name: '"' + name + '"'  # noqa: E731  Names are validated by role_name().
    names = {role: role_name(role, env) for role in ("migrator", "app", "viewer")}
    verifiers = {role: scram_verifier(read_secret(env.get(ROLES[role][2], ""), ROLES[role][2]))
                 for role in names}
    with engine_for("bootstrap", env).begin() as connection:
        database = connection.execute(text("SELECT current_database()")).scalar_one()
        if not re.fullmatch(r"[a-z_][a-z0-9_]{0,62}", database):
            raise DatabaseConfigError("The database name must be a plain lower-case identifier.")
        for role, name in names.items():
            exists = connection.execute(text("SELECT 1 FROM pg_roles WHERE rolname = :name"), {"name": name}).first()
            limit = " CONNECTION LIMIT 20" if role == "app" else ""
            connection.exec_driver_sql(
                f"{'ALTER' if exists else 'CREATE'} ROLE {quote(name)} WITH LOGIN NOSUPERUSER NOCREATEDB "
                f"NOCREATEROLE NOREPLICATION NOBYPASSRLS{limit} PASSWORD '{verifiers[role]}'")
        migrator, app, viewer = (quote(names[role]) for role in ("migrator", "app", "viewer"))
        for statement in (
            f"REVOKE ALL ON DATABASE {quote(database)} FROM PUBLIC",
            f"GRANT CONNECT ON DATABASE {quote(database)} TO {migrator}, {app}, {viewer}",
            "REVOKE CREATE ON SCHEMA public FROM PUBLIC",
            f"GRANT USAGE, CREATE ON SCHEMA public TO {migrator}",
            f"GRANT USAGE ON SCHEMA public TO {app}, {viewer}",
            f"ALTER DEFAULT PRIVILEGES FOR ROLE {migrator} IN SCHEMA public "
            f"GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO {app}",
            f"ALTER DEFAULT PRIVILEGES FOR ROLE {migrator} IN SCHEMA public "
            f"GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO {app}",
            f"ALTER ROLE {viewer} SET default_transaction_read_only = on",
        ):
            connection.exec_driver_sql(statement)
    return {"database": database, "roles": names}


def apply_grants(connection, env=os.environ):
    """Run as the schema owner after every migration: the API gets data access, the viewer reads safe tables."""
    app, viewer = ('"' + role_name(role, env) + '"' for role in ("app", "viewer"))
    for statement in (
        f"GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO {app}",
        f"REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON alembic_version FROM {app}",
        f"REVOKE ALL ON users_overview FROM {app}",
        f"GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO {app}",
        f"REVOKE ALL ON ALL TABLES IN SCHEMA public FROM {viewer}",
        f"GRANT SELECT ON ALL TABLES IN SCHEMA public TO {viewer}",
        f"REVOKE ALL ON {', '.join(HIDDEN_FROM_VIEWER)} FROM {viewer}",
    ):
        connection.exec_driver_sql(statement)


def migrate(env=os.environ):
    from alembic import command

    config = alembic_config()
    with engine_for("migrator", env).begin() as connection:
        connection.exec_driver_sql("SET LOCAL lock_timeout = '10s'")
        before = current_revision(connection)
        config.attributes["connection"] = connection
        command.upgrade(config, "head")
        after = current_revision(connection)
        if after != expected_revision():
            raise DatabaseConfigError(f"Migration finished at {after}, expected {expected_revision()}.")
        apply_grants(connection, env)
    return {"from": before, "to": after}


def check(role="app", env=os.environ):
    with engine_for(role, env).connect() as connection:
        row = connection.execute(text(
            "SELECT current_database(), current_user, current_setting('server_version'), "
            "d.datlocprovider, coalesce(d.datlocale, d.datcollate) "
            "FROM pg_database d WHERE d.datname = current_database()")).one()
        revision = current_revision(connection)
        tables = connection.execute(text(
            "SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace "
            "WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relname <> 'alembic_version' "
            "AND has_table_privilege(c.oid, 'SELECT') ORDER BY 1")).scalars().all()
        counts = {name: connection.execute(text(f'SELECT count(*) FROM "{name}"')).scalar_one() for name in tables}
    expected = expected_revision()
    return {
        "backend": "postgresql", "database": row[0], "role": row[1], "serverVersion": row[2],
        "collation": {"provider": {"b": "builtin", "c": "libc", "i": "icu"}.get(row[3], row[3]), "locale": row[4]},
        "revision": revision, "expectedRevision": expected, "rowCounts": counts,
        "ok": revision == expected,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("provision", help="create or update roles and privileges (bootstrap admin)")
    commands.add_parser("migrate", help="upgrade the schema to this release (schema owner)")
    checker = commands.add_parser("check", help="show the database identity, revision and row counts")
    checker.add_argument("--as", dest="role", choices=sorted(ROLES), default="app")
    importer = commands.add_parser("import", help="copy a verified SQLite snapshot into the empty schema")
    import sqlite_import
    sqlite_import.add_arguments(importer)
    args = parser.parse_args(argv)
    try:
        if args.command == "provision":
            result = provision()
        elif args.command == "migrate":
            result = migrate()
        elif args.command == "check":
            result = check(args.role)
        else:
            return sqlite_import.run(args, engine_for("migrator"))
    except DatabaseConfigError as error:
        print(f"dbadmin: {error}", file=sys.stderr)
        return 2
    except SQLAlchemyError as error:
        # The driver's first line names the failure (host, role, missing table) without bound values.
        reason = str(getattr(error, "orig", None) or error).strip().splitlines()[0]
        print(f"dbadmin: database error ({type(error).__name__}): {reason}", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result.get("ok", True) else 1


if __name__ == "__main__":
    sys.exit(main())
