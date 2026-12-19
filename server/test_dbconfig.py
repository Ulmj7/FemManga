"""Database settings and import conversions that need no database server."""

import base64
import hashlib
import hmac
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from sqlalchemy import JSON, BigInteger, Boolean, Column, Date, Float, Integer, String

from dbadmin import scram_verifier
from dbconfig import DatabaseConfigError, postgres_url, selected_backend
from sqlite_import import ImportFailed, convert


class BackendSelectionTest(unittest.TestCase):
    def test_sqlite_is_the_explicit_default_and_typos_fail(self):
        self.assertEqual(selected_backend({}), "sqlite")
        self.assertEqual(selected_backend({"NOVELLE_DB_BACKEND": "postgresql"}), "postgresql")
        with self.assertRaisesRegex(DatabaseConfigError, "must be 'sqlite' or 'postgresql'"):
            selected_backend({"NOVELLE_DB_BACKEND": "postgres"})

    def test_postgres_settings_never_silently_reopen_sqlite(self):
        with self.assertRaisesRegex(DatabaseConfigError, "NOVELLE_DB_HOST is set"):
            selected_backend({"NOVELLE_DB_HOST": "db"})
        with self.assertRaisesRegex(DatabaseConfigError, "NOVELLE_DB_HOST is set"):
            selected_backend({"NOVELLE_DB_BACKEND": "sqlite", "NOVELLE_DB_HOST": "db"})


class PostgresUrlTest(unittest.TestCase):
    def setUp(self):
        self.folder = TemporaryDirectory()
        self.secret = Path(self.folder.name) / "password"
        self.secret.write_text("s3cret-password-value\n")
        self.env = {"NOVELLE_DB_HOST": "db", "NOVELLE_DB_NAME": "novelle", "NOVELLE_DB_USER": "novelle_app",
                    "NOVELLE_DB_PASSWORD_FILE": str(self.secret)}

    def tearDown(self):
        self.folder.cleanup()

    def test_builds_a_url_without_exposing_the_password(self):
        url = postgres_url(self.env)
        self.assertEqual((url.drivername, url.host, url.port, url.database, url.username),
                         ("postgresql+psycopg", "db", 5432, "novelle", "novelle_app"))
        self.assertEqual(url.password, "s3cret-password-value")
        self.assertNotIn("s3cret", str(url))
        self.assertNotIn("s3cret", repr(url))

    def test_missing_or_unreadable_settings_fail_with_their_names(self):
        with self.assertRaisesRegex(DatabaseConfigError, "NOVELLE_DB_HOST, NOVELLE_DB_PASSWORD_FILE"):
            postgres_url({"NOVELLE_DB_NAME": "novelle", "NOVELLE_DB_USER": "novelle_app"})
        for path, message in [(Path(self.folder.name) / "missing", "Cannot read"), (self.secret, "is empty")]:
            if path == self.secret:
                self.secret.write_text("\n")
            with self.assertRaisesRegex(DatabaseConfigError, message) as raised:
                postgres_url({**self.env, "NOVELLE_DB_PASSWORD_FILE": str(path)})
            self.assertNotIn(str(path), str(raised.exception))
        with self.assertRaisesRegex(DatabaseConfigError, "TCP port"):
            postgres_url({**self.env, "NOVELLE_DB_PORT": "70000"})


class ScramVerifierTest(unittest.TestCase):
    def test_matches_postgresql_scram_sha_256(self):
        password = "a-long-generated-password-123"
        verifier = scram_verifier(password)
        method, rest = verifier.split("$", 1)
        iterations_salt, keys = rest.split("$")
        iterations, salt = iterations_salt.split(":")
        stored_key, server_key = (base64.b64decode(value) for value in keys.split(":"))
        salted = hashlib.pbkdf2_hmac("sha256", password.encode(), base64.b64decode(salt), int(iterations))
        client_key = hmac.new(salted, b"Client Key", "sha256").digest()
        self.assertEqual((method, iterations), ("SCRAM-SHA-256", "4096"))
        self.assertEqual(stored_key, hashlib.sha256(client_key).digest())
        self.assertEqual(server_key, hmac.new(salted, b"Server Key", "sha256").digest())
        self.assertNotEqual(scram_verifier(password), verifier, "each verifier uses a fresh salt")

    def test_rejects_weak_or_ambiguous_passwords(self):
        for password in ["short", "has a space but is long enough", "кириллица-тоже-нельзя-нууц"]:
            with self.assertRaises(DatabaseConfigError):
                scram_verifier(password)


class ConversionTest(unittest.TestCase):
    def check(self, kind, value, expected=None, *, nullable=False, fails=None):
        column = Column("value", kind, nullable=nullable)
        if fails:
            with self.assertRaisesRegex(ImportFailed, fails) as raised:
                convert(value, column, "table.value (row 1)")
            self.assertTrue(str(raised.exception).startswith("table.value (row 1)"))
            if isinstance(value, str) and len(value) > 3:
                self.assertNotIn(value, str(raised.exception), "errors never echo row contents")
        else:
            self.assertEqual(convert(value, column, "table.value (row 1)"), expected)

    def test_each_type_converts_explicitly(self):
        self.check(Boolean(), 1, True)
        self.check(Boolean(), 0, False)
        self.check(Integer(), 2**31 - 1, 2**31 - 1)
        self.check(BigInteger(), 4_102_444_800, 4_102_444_800)
        self.check(Float(), 12, 12.0)
        self.check(Float(), 10.5, 10.5)
        self.check(Date(), "2027-02-28", date(2027, 2, 28))
        self.check(JSON(), '[{"file": "0.png", "width": 24}]', [{"file": "0.png", "width": 24}])
        self.check(String(), "Өнөржаргал 100%", "Өнөржаргал 100%")
        self.check(String(), None, None, nullable=True)

    def test_malformed_values_fail_instead_of_being_coerced(self):
        self.check(Boolean(), 2, fails="0 or 1")
        self.check(Boolean(), "true", fails="0 or 1")
        self.check(Integer(), 2**31, fails="whole number")
        self.check(Integer(), "12", fails="whole number")
        self.check(BigInteger(), 2**63, fails="whole number")
        self.check(Float(), float("inf"), fails="finite")
        self.check(Date(), "2027-02-30", fails="calendar date")
        self.check(Date(), "27-2-3", fails="YYYY-MM-DD")
        self.check(JSON(), '{"x": NaN}', fails="invalid JSON")
        self.check(JSON(), "[{", fails="invalid JSON")
        self.check(String(), "secret\x00value", fails="NUL")
        self.check(String(), 12, fails="expected text")
        self.check(String(), b"raw", fails="binary")
        self.check(String(), None, fails="required column")


if __name__ == "__main__":
    unittest.main()
