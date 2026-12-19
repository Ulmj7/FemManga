"""PostgreSQL integration tests: locking, Unicode search, roles, fail-closed startup and the importer.

Run through run_postgres_tests.py, which points them at a disposable database and supplies the
bootstrap, migrator, API and viewer passwords. Each test starts from an empty schema.
"""

import contextlib
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO, StringIO
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest import mock
from uuid import uuid4

if os.environ.get("NOVELLE_DB_BACKEND") != "postgresql":
    raise unittest.SkipTest("Run with run_postgres_tests.py against a disposable PostgreSQL database.")

sandbox = TemporaryDirectory()
os.environ["NOVELLE_DATA_DIR"] = sandbox.name
HERE = Path(__file__).parent

from alembic import command  # noqa: E402
from alembic.autogenerate import compare_metadata  # noqa: E402
from alembic.runtime.migration import MigrationContext  # noqa: E402
from sqlalchemy import func, select, text  # noqa: E402
from sqlalchemy.exc import DBAPIError  # noqa: E402

import dbadmin  # noqa: E402
from dbconfig import alembic_config  # noqa: E402
import sqlite_import  # noqa: E402


def reset_schema():
    """Drop and recreate every table at this release's revision (disposable databases only)."""
    config = alembic_config()
    with dbadmin.engine_for("migrator").begin() as connection:
        config.attributes["connection"] = connection
        command.downgrade(config, "base")
    dbadmin.migrate()


reset_schema()

from fastapi.testclient import TestClient  # noqa: E402
from PIL import Image  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app import app  # noqa: E402
import auth  # noqa: E402
from auth import new_user  # noqa: E402
from database import engine  # noqa: E402
from extras import Reel, ReelLike  # noqa: E402
from premium import PremiumOrder  # noqa: E402
from reading_access import ReadingPass, today  # noqa: E402
from storage import MEDIA, Base, Chapter, DuplicateChapter, Series, iso_now, publish  # noqa: E402


def png(color="red"):
    output = BytesIO()
    Image.new("RGB", (24, 48), color).save(output, "PNG")
    output.seek(0)
    return output


def together(count, work):
    """Start `count` calls of work(index) at once and return their results in order."""
    with ThreadPoolExecutor(count) as pool:
        return list(pool.map(work, range(count)))


def row_counts():
    return dbadmin.check("migrator")["rowCounts"]


class PostgresTest(unittest.TestCase):
    def setUp(self):
        engine.dispose()
        reset_schema()
        auth.attempts.clear()
        for entry in MEDIA.iterdir():
            shutil.rmtree(entry) if entry.is_dir() else entry.unlink()

    def account(self, email, name, role="USER", password="Example-password-123!"):
        with Session(engine) as db:
            user = new_user(email, name, password, role)
            db.add(user)
            db.commit()
            user_id = user.id
        reply = TestClient(app).post("/api/auth/mobile/signin", json={"email": email, "password": password})
        self.assertEqual(reply.status_code, 200, reply.text)
        return user_id, {"Authorization": f"Bearer {reply.json()['accessToken']}"}, reply.json()


class ConcurrencyTest(PostgresTest):
    def test_simultaneous_uploads_publish_one_chapter(self):
        def upload(index):
            try:
                return publish("Race", 1, f"Attempt {index}", [("1.png", png())])
            except DuplicateChapter:
                return None

        results = together(8, upload)
        winners = [result for result in results if result]
        self.assertEqual(len(winners), 1)
        with Session(engine) as db:
            self.assertEqual(db.scalar(select(func.count()).select_from(Series)), 1)
            self.assertEqual(list(db.scalars(select(Chapter.id))), winners)
        folders = sorted(entry.name for entry in MEDIA.iterdir())
        self.assertEqual(folders, winners, "losing uploads leave no media or staging folders behind")

    def test_simultaneous_titles_and_signups_conflict_cleanly(self):
        _, admin, _ = self.account("admin@example.test", "Admin", "ADMIN")
        codes = together(8, lambda i: TestClient(app).post(
            "/api/admin/series", headers=admin, json={"title": "Same title"}).status_code)
        self.assertEqual(sorted(codes), [201] + [409] * 7)
        codes = together(6, lambda i: TestClient(app).post("/api/auth/mobile/signup", json={
            "email": "twin@example.test", "name": "Twin", "password": "Twin-password-123!"}).status_code)
        self.assertEqual(sorted(codes), [201] + [409] * 5)

    def test_premium_requests_and_approvals_happen_once(self):
        _, admin, _ = self.account("admin@example.test", "Admin", "ADMIN")
        reader_id, reader, _ = self.account("reader@example.test", "Reader")
        codes = together(6, lambda i: TestClient(app).post(
            "/api/premium/orders", headers=reader, json={"planId": "crescent"}).status_code)
        self.assertEqual(sorted(codes), [201] + [409] * 5)
        with Session(engine) as db:
            order_id, = db.scalars(select(PremiumOrder.id).where(PremiumOrder.user_id == reader_id))
        month = today().strftime("%Y-%m")
        codes = together(6, lambda i: TestClient(app).post(
            f"/api/admin/premium-orders/{order_id}/approve", headers=admin, json={"startMonth": month}).status_code)
        self.assertEqual(sorted(codes), [200] + [409] * 5)
        with Session(engine) as db:
            self.assertEqual(db.scalar(select(func.count()).select_from(ReadingPass)), 1)

    def test_likes_views_and_token_refresh_count_once(self):
        _, admin, _ = self.account("admin@example.test", "Admin", "ADMIN")
        _, reader, session = self.account("reader@example.test", "Reader")
        series_id = TestClient(app).post("/api/admin/series", headers=admin, json={"title": "Reels"}).json()["id"]
        reel_id = str(uuid4())
        with Session(engine) as db:
            db.add(Reel(id=reel_id, series_id=series_id, description="", published_at=iso_now(),
                        visible=True, duration=4.0, width=720, height=1280))
            db.commit()
        likes = together(8, lambda i: TestClient(app).put(f"/api/short-videos/{reel_id}/like", headers=reader))
        self.assertEqual({reply.status_code for reply in likes}, {200})
        views = together(8, lambda i: TestClient(app).post(
            f"/api/short-videos/{reel_id}/views", headers=reader, json={"watchedMs": 5000}).json())
        self.assertEqual(sum(1 for reply in views if reply["data"]["counted"]), 1)
        with Session(engine) as db:
            self.assertEqual(db.scalar(select(func.count()).select_from(ReelLike)), 1)
        codes = together(6, lambda i: TestClient(app).post(
            "/api/auth/mobile/refresh", json={"refreshToken": session["refreshToken"]}).status_code)
        self.assertEqual(sorted(codes), [200] + [401] * 5, "a refresh token works exactly once")


class SearchAndOrderTest(PostgresTest):
    def test_cyrillic_names_fold_like_python_and_wildcards_are_literal(self):
        _, admin, _ = self.account("admin@example.test", "Админ", "ADMIN")
        names = ["Батболд Ганзориг", "БАТЖАРГАЛ", "ӨНӨРЖАРГАЛ", "Zoë 100%_real", "back\\slash", "Plain"]
        for index, name in enumerate(names):
            self.account(f"user{index}@example.test", name)

        def search(term, **extra):
            reply = TestClient(app).get("/api/admin/users", headers=admin, params={"q": term, **extra})
            self.assertEqual(reply.status_code, 200, reply.text)
            return reply.json()

        self.assertEqual(sorted(u["name"] for u in search("бат")["users"]), ["БАТЖАРГАЛ", "Батболд Ганзориг"])
        self.assertEqual([u["name"] for u in search("өнөр")["users"]], ["ӨНӨРЖАРГАЛ"])
        self.assertEqual([u["name"] for u in search("ZOË")["users"]], ["Zoë 100%_real"])
        for literal, expected in [("%", "Zoë 100%_real"), ("_", "Zoë 100%_real"), ("\\", "back\\slash")]:
            self.assertEqual([u["name"] for u in search(literal)["users"]], [expected], literal)
        everyone = search("", limit=100)
        pages = search("", limit=3)["users"] + search("", limit=3, offset=3)["users"] + search(
            "", limit=3, offset=6)["users"]
        self.assertEqual([u["id"] for u in pages], [u["id"] for u in everyone["users"]])
        self.assertEqual(everyone["total"], len(names) + 1)

    def test_titles_sort_in_the_same_byte_order_as_sqlite(self):
        _, admin, _ = self.account("admin@example.test", "Admin", "ADMIN")
        titles = ["apple", "Banana", "Ёж", "ёлка", "Zebra", "äpfel", "ангел", "Әлем", "-dash", "10 Days", "2 Days"]
        for title in titles:
            reply = TestClient(app).post("/api/admin/series", headers=admin, json={"title": title})
            self.assertEqual(reply.status_code, 201, reply.text)
        listed = [row["title"] for row in TestClient(app).get("/api/series", headers=admin).json()]
        self.assertEqual(listed, sorted(titles))
        identity = dbadmin.check()
        self.assertEqual(identity["collation"], {"provider": "builtin", "locale": "C.UTF-8"})


class SchemaAndRolesTest(PostgresTest):
    def test_migration_matches_the_models_exactly(self):
        with dbadmin.engine_for("migrator").connect() as connection:
            context = MigrationContext.configure(connection, opts={"compare_type": True,
                                                                  "compare_server_default": True})
            differences = compare_metadata(context, Base.metadata)
        self.assertEqual(differences, [])

    def test_each_role_has_only_what_it_needs(self):
        with engine.connect() as connection:
            self.assertFalse(connection.execute(text(
                "SELECT rolsuper OR rolcreatedb OR rolcreaterole FROM pg_roles WHERE rolname = current_user")).scalar())
        viewer = dbadmin.engine_for("viewer")
        for role_engine, statement, refusal in [
            (engine, "CREATE TABLE intruder (id int)", "permission denied"),
            (engine, "UPDATE alembic_version SET version_num = 'x'", "permission denied"),
            (engine, "DROP TABLE series", "must be owner"),
            (viewer, "SELECT password_hash FROM users", "permission denied"),
            (viewer, "SELECT * FROM logins", "permission denied"),
            (viewer, "SELECT * FROM adult_verification_requests", "permission denied"),
            (viewer, "INSERT INTO effect_prices VALUES ('x', 1)", "read-only transaction"),
        ]:
            with self.subTest(statement), self.assertRaisesRegex(DBAPIError, refusal):
                with role_engine.begin() as connection:
                    connection.exec_driver_sql(statement)
        with viewer.connect() as connection:
            columns = connection.execute(text("SELECT * FROM users_overview LIMIT 0")).keys()
            self.assertEqual(list(columns), ["id", "email", "name", "role", "created_at", "adult"])


class FailClosedTest(PostgresTest):
    def start_api(self, **changes):
        env = {**os.environ, "NOVELLE_DATA_DIR": sandbox.name}
        for name, value in changes.items():
            env.pop(name, None) if value is None else env.__setitem__(name, value)
        return subprocess.run([sys.executable, "-c", "import app"], cwd=HERE, env=env,
                              capture_output=True, text=True, timeout=60)

    def test_the_api_refuses_to_start_without_a_usable_database(self):
        password = Path(os.environ["NOVELLE_DB_PASSWORD_FILE"]).read_text().strip()
        cases = [
            ({"NOVELLE_DB_PORT": "1"}, "Cannot connect to PostgreSQL"),
            ({"NOVELLE_DB_PASSWORD_FILE": "/nonexistent/password"}, "Cannot read the file named by"),
            ({"NOVELLE_DB_BACKEND": None}, "is set, but NOVELLE_DB_BACKEND is not 'postgresql'"),
            ({"NOVELLE_DB_HOST": None}, "PostgreSQL needs NOVELLE_DB_HOST"),
        ]
        for changes, message in cases:
            with self.subTest(changes):
                result = self.start_api(**changes)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)
                self.assertNotIn(password, result.stdout + result.stderr)
        self.assertEqual(self.start_api().returncode, 0, "the same settings start normally")

    def test_a_schema_from_another_release_stops_startup_and_fails_health(self):
        client = TestClient(app)
        self.assertEqual((client.get("/api/health").status_code, client.get("/api/health").json()),
                         (200, {"status": "ok"}))
        with dbadmin.engine_for("migrator").begin() as connection:
            connection.exec_driver_sql("UPDATE alembic_version SET version_num = '0000_other'")
        try:
            reply = client.get("/api/health")
            self.assertEqual((reply.status_code, reply.json()), (503, {"status": "unavailable"}))
            result = self.start_api()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("schema is at revision 0000_other", result.stderr)
        finally:
            with dbadmin.engine_for("migrator").begin() as connection:
                connection.execute(text("UPDATE alembic_version SET version_num = :revision"),
                                   {"revision": dbadmin.expected_revision()})
        self.assertEqual(client.get("/api/health").status_code, 200)


class ImportTest(PostgresTest):
    @classmethod
    def setUpClass(cls):
        cls.fixture = TemporaryDirectory()
        built = subprocess.run([sys.executable, "make_test_library.py", cls.fixture.name], cwd=HERE,
                               capture_output=True, text=True, timeout=300)
        if built.returncode:
            raise RuntimeError(built.stderr[-2000:])
        cls.snapshot = Path(cls.fixture.name) / "snapshot.sqlite3"
        cls.media = Path(cls.fixture.name) / "library" / "media"

    @classmethod
    def tearDownClass(cls):
        cls.fixture.cleanup()

    def copy(self, name="copy.sqlite3", corrupt=None):
        target = Path(self.fixture.name) / f"{uuid4()}-{name}"
        shutil.copyfile(self.snapshot, target)
        if corrupt:
            with sqlite3.connect(target) as db:
                db.execute("PRAGMA foreign_keys=OFF")
                db.executescript(corrupt)
        return target

    def run_import(self, source=None, *extra, media=None):
        output = StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(StringIO()):
            status = dbadmin.main(["import", "--source", str(source or self.snapshot),
                                   "--media", str(media or self.media), *extra])
        text_output = output.getvalue()
        return status, (json.loads(text_output) if text_output.strip() else None)

    def execute_args(self, source=None):
        return ["--execute", "--confirm-target", os.environ["NOVELLE_DB_NAME"],
                "--confirm-source-sha256", sqlite_import.sha256_file(source or self.snapshot)]

    def assert_target_empty(self):
        self.assertEqual(set(row_counts().values()), {0})

    def test_dry_run_then_execute_copies_every_value(self):
        status, report = self.run_import()
        self.assertEqual((status, report["result"], report["committed"]), (0, "ok", False), report)
        self.assert_target_empty()
        self.assertTrue(all(entry["match"] for entry in report["tables"].values()))
        self.assertEqual(report["media"]["problemCount"], 0)
        self.assertEqual(len(report["tables"]), 13)

        status, report = self.run_import(None, *self.execute_args())
        self.assertEqual((status, report["result"], report["committed"]), (0, "ok", True), report)
        source = sqlite3.connect(f"file:{self.snapshot}?mode=ro", uri=True)
        with dbadmin.engine_for("migrator").connect() as target:
            for query in ["SELECT id, email, password_hash, role, created_at FROM users ORDER BY id",
                          "SELECT refresh_hash, access_hash, access_until, refresh_until, user_id FROM logins "
                          "ORDER BY refresh_hash",
                          "SELECT id, user_id, plan_id, months, price, status, decided_by, pass_id "
                          "FROM premium_orders ORDER BY id",
                          "SELECT id, series_id, number, title, published_at FROM chapters ORDER BY id"]:
                with self.subTest(query):
                    self.assertEqual([tuple(row) for row in target.exec_driver_sql(query)],
                                     source.execute(query).fetchall())
            pages = dict(target.exec_driver_sql("SELECT id, pages FROM chapters").all())
            self.assertEqual(pages, {key: json.loads(value) for key, value in source.execute(
                "SELECT id, pages FROM chapters")})
            passes = target.exec_driver_sql("SELECT starts_on, ends_on FROM reading_passes ORDER BY id").all()
            self.assertEqual([(a.isoformat(), b.isoformat()) for a, b in passes],
                             source.execute("SELECT starts_on, ends_on FROM reading_passes ORDER BY id").fetchall())
        source.close()
        client = TestClient(app)
        reply = client.post("/api/auth/mobile/signin", json={"email": "reader@example.test",
                                                             "password": "Reader-example-123!"})
        self.assertEqual(reply.status_code, 200, "password hashes survive the copy")
        reader = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
        self.assertEqual(sorted(row["title"] for row in client.get("/api/series", headers=reader).json()),
                         ["apple tales", "Ёлка Saga"])
        self.assertEqual([row["title"] for row in client.get("/api/series").json()], ["apple tales"])

        status, report = self.run_import(None, *self.execute_args())
        self.assertEqual((status, report["result"]), (1, "failed"))
        self.assertIn("not empty", report["failure"])

    def test_execute_requires_the_exact_target_and_snapshot(self):
        status, report = self.run_import(None, "--execute")
        self.assertEqual((status, report), (2, None))
        name, digest = os.environ["NOVELLE_DB_NAME"], sqlite_import.sha256_file(self.snapshot)
        for args, message in [
            (["--execute", "--confirm-target", name, "--confirm-source-sha256", "0" * 64], "does not match"),
            (["--execute", "--confirm-target", "postgres", "--confirm-source-sha256", digest], "--confirm-target"),
        ]:
            status, report = self.run_import(None, *args)
            self.assertEqual((status, report["result"], report["committed"]), (1, "failed", False))
            self.assertIn(message, report["failure"])
        self.assert_target_empty()

    def test_an_older_library_gets_only_reviewed_defaults(self):
        source = self.copy(corrupt="""
            ALTER TABLE series DROP COLUMN status_key;
            ALTER TABLE series DROP COLUMN adult;
            ALTER TABLE users DROP COLUMN adult;
            ALTER TABLE users DROP COLUMN name_key;
        """)
        status, report = self.run_import(source, *self.execute_args(source))
        self.assertEqual((status, report["result"]), (0, "ok"), report)
        self.assertEqual(report["legacyDefaults"], {"series.status_key": 2, "series.adult": 2, "users.adult": 3})
        with dbadmin.engine_for("migrator").connect() as target:
            self.assertEqual(set(target.exec_driver_sql("SELECT status_key, adult FROM series").all()),
                             {("ongoing", False)})
            self.assertIn(("Өнөржаргал Ганзориг", "өнөржаргал ганзориг"),
                          target.exec_driver_sql("SELECT name, name_key FROM users").all())

    def test_malformed_data_stops_the_import_before_anything_is_kept(self):
        cases = {
            "NUL in text": ("UPDATE series SET title = 'x' || char(0) WHERE title = 'apple tales'", "NUL"),
            "broken JSON": ("UPDATE chapters SET pages = '[{' WHERE rowid = 1", "invalid JSON"),
            "JSON NaN": ("UPDATE home_layout SET settings = '{\"x\": NaN}'", "invalid JSON"),
            "pages not a list": ("UPDATE chapters SET pages = '{}' WHERE rowid = 1", "JSON list"),
            "impossible date": ("UPDATE reading_passes SET ends_on = '2027-02-30' WHERE rowid = 1", "calendar date"),
            "text price": ("UPDATE effect_prices SET price = 'free'", "whole number"),
            "huge price": (f"UPDATE premium_orders SET price = {2**40} WHERE rowid = 1", "whole number"),
            "flag not 0/1": ("UPDATE series SET adult = 2 WHERE rowid = 1", "0 or 1"),
            "unknown table": ("CREATE TABLE notes (id TEXT)", "tables the target schema does not know: notes"),
            "unknown column": ("ALTER TABLE series ADD COLUMN rating INTEGER", "does not know: rating"),
            "view": ("CREATE VIEW extra AS SELECT 1", "unexpected view"),
            "dangling key": ("UPDATE chapters SET series_id = 'missing' WHERE rowid = 1", "foreign keys"),
        }
        for label, (corrupt, message) in cases.items():
            with self.subTest(label):
                source = self.copy(corrupt=corrupt)
                status, report = self.run_import(source, *self.execute_args(source))
                self.assertEqual((status, report["result"], report["committed"]), (1, "failed", False), report)
                self.assertIn(message, report["failure"])
                self.assertNotIn("Өнөржаргал", json.dumps(report, ensure_ascii=False))
                self.assert_target_empty()

    def test_missing_media_is_reported_and_blocks_the_import(self):
        media = Path(self.fixture.name) / f"media-{uuid4()}"
        shutil.copytree(self.media, media)
        page = next(path for path in media.rglob("*.png"))
        page.unlink()
        status, report = self.run_import(None, *self.execute_args(), media=media)
        self.assertEqual((status, report["result"], report["media"]["problemCount"]), (1, "failed", 1))
        self.assertTrue(report["media"]["problems"][0].startswith("missing page"))
        self.assert_target_empty()

    def test_a_failure_after_inserting_rolls_everything_back(self):
        with mock.patch.object(sqlite_import, "reset_sequences", side_effect=RuntimeError("power cut")):
            status, report = self.run_import(None, *self.execute_args())
        self.assertEqual((status, report["result"], report["committed"]), (1, "failed", False))
        self.assertEqual(report["failure"], "Unexpected RuntimeError; nothing was committed.")
        self.assert_target_empty()


if __name__ == "__main__":
    unittest.main()
