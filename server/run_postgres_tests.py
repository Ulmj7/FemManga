"""Run the server tests against a disposable PostgreSQL database.

    python run_postgres_tests.py

Needs NOVELLE_DB_HOST, NOVELLE_DB_PORT and NOVELLE_DB_NAME plus the bootstrap, migrator, API and
viewer password files described in dbadmin.py, all with synthetic values. Every suite drops and
recreates all tables, so the database name must start with "novelle_test"; the production
database is never a valid target.
"""

import os
import re
import subprocess
import sys
import time
from pathlib import Path

from alembic import command
from sqlalchemy import text

import dbadmin
from dbconfig import alembic_config

HERE = Path(__file__).parent
SUITES = ["test_dbconfig", "test_app", "test_postgres"]


def wait_for_database(seconds=90):
    deadline = time.monotonic() + seconds
    while True:
        try:
            with dbadmin.engine_for("bootstrap").connect() as connection:
                connection.execute(text("SELECT 1"))
            return
        except Exception as error:
            if time.monotonic() > deadline:
                raise SystemExit(f"PostgreSQL did not become ready ({type(error).__name__}).")
            time.sleep(1)


def reset_schema():
    config = alembic_config()
    with dbadmin.engine_for("migrator").begin() as connection:
        config.attributes["connection"] = connection
        command.downgrade(config, "base")
    dbadmin.migrate()


def main():
    name = os.environ.get("NOVELLE_DB_NAME", "")
    if not re.fullmatch(r"novelle_test\w*", name):
        raise SystemExit("Refusing to run: NOVELLE_DB_NAME must start with 'novelle_test' (a disposable database).")
    wait_for_database()
    dbadmin.provision()
    env = {**os.environ, "NOVELLE_DB_BACKEND": "postgresql", "NOVELLE_DB_USER": dbadmin.role_name("app")}
    failed = []
    for suite in SUITES:
        reset_schema()
        print(f"== {suite} on PostgreSQL", flush=True)
        if subprocess.run([sys.executable, "-m", "unittest", "-v", suite], cwd=HERE, env=env).returncode:
            failed.append(suite)
    if failed:
        raise SystemExit(f"Failed on PostgreSQL: {', '.join(failed)}")
    print("All server suites passed on PostgreSQL.")


if __name__ == "__main__":
    main()
