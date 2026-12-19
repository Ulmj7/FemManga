"""One-shot, typed copy of a verified SQLite snapshot into the empty PostgreSQL schema.

    python dbadmin.py import --source SNAPSHOT.sqlite3 --media MEDIA_DIR --report REPORT.json
    python dbadmin.py import ... --execute --confirm-target novelle --confirm-source-sha256 HEX

Without --execute this is a dry run: everything is inserted, read back and compared inside one
transaction that is then rolled back. With --execute the same transaction is committed only if
every check passed. The import refuses to start unless:

* the snapshot passes SQLite's integrity and foreign-key checks and is opened read-only,
* every snapshot table and column is known to the target schema (nothing is silently skipped),
* the target is at this release's migration revision and every table is empty,
* for --execute, the operator confirms the target database name and the snapshot's SHA-256.

Values are converted explicitly: 0/1 to booleans, ISO dates to dates, JSON text to documents,
with range checks for 32- and 64-bit integers. Anything malformed stops the import with the
table, column and primary key involved, never with the row's contents. IDs, password and session
hashes, expiry times, prices and media filenames are copied unchanged.

The report lists per-table row counts and SHA-256 digests of the canonical row content on both
sides, the media files checked, and the elapsed time. It never contains row data.
"""

import hashlib
import json
import math
import re
import sqlite3
import sys
import time
from datetime import UTC, date, datetime
from pathlib import Path
from urllib.parse import quote

from sqlalchemy import JSON, BigInteger, Boolean, Date, Float, Integer, MetaData, String, insert, select, text
from sqlalchemy.exc import IntegrityError

from dbconfig import WRITE_LOCK_KEY, current_revision, expected_revision

INT32 = (-2**31, 2**31 - 1)
INT64 = (-2**63, 2**63 - 1)
# Columns older libraries lack: the value earlier releases' ALTER TABLE gave every existing row.
LEGACY_DEFAULTS = {("series", "status_key"): "ongoing", ("series", "adult"): False, ("users", "adult"): False}
# Columns derived from another column; recomputed from the source of truth on every import.
DERIVED = {("users", "name_key"): lambda row: row["name"].casefold()}
JSON_SHAPES = {("chapters", "pages"): list, ("home_layout", "settings"): dict}
MAGIC = {
    ".jpg": lambda head: head.startswith(b"\xff\xd8\xff"),
    ".png": lambda head: head.startswith(b"\x89PNG\r\n\x1a\n"),
    ".webp": lambda head: head[:4] == b"RIFF" and head[8:12] == b"WEBP",
    ".mp4": lambda head: head[4:8] == b"ftyp",
}
BATCH = 500


class ImportFailed(Exception):
    """A check failed; the message names the place, never row contents."""


def add_arguments(parser):
    parser.add_argument("--source", type=Path, required=True, help="verified SQLite snapshot (opened read-only)")
    parser.add_argument("--media", type=Path, required=True, help="the library's media folder, for reference checks")
    parser.add_argument("--report", type=Path, help="write the JSON report here (must not exist yet)")
    parser.add_argument("--code-sha", default="", help="Git commit of this release, recorded in the report")
    parser.add_argument("--execute", action="store_true", help="commit the import instead of rolling it back")
    parser.add_argument("--confirm-target", help="required with --execute: the target database name")
    parser.add_argument("--confirm-source-sha256", help="required with --execute: the snapshot's SHA-256")


def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def open_snapshot(path):
    if not path.is_file():
        raise ImportFailed("The snapshot file does not exist.")
    for suffix in ("-wal", "-journal"):
        sidecar = path.with_name(path.name + suffix)
        if sidecar.exists() and sidecar.stat().st_size:
            raise ImportFailed(f"The snapshot has a non-empty {suffix[1:]} file; make a standalone backup copy first.")
    source = sqlite3.connect(f"file:{quote(str(path.resolve()))}?mode=ro", uri=True)
    integrity = source.execute("PRAGMA integrity_check").fetchall()
    if integrity != [("ok",)]:
        raise ImportFailed("The snapshot fails SQLite's integrity check.")
    if source.execute("PRAGMA foreign_key_check").fetchall():
        raise ImportFailed("The snapshot has rows whose foreign keys point nowhere.")
    return source


def source_schema(source):
    tables = {}
    names = source.execute(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name").fetchall()
    for (name,) in names:
        quoted = '"' + name.replace('"', '""') + '"'
        tables[name] = [row[1] for row in source.execute(f"PRAGMA table_info({quoted})")]
    others = source.execute(
        "SELECT type, name FROM sqlite_master WHERE type IN ('view', 'trigger') ORDER BY name").fetchall()
    if others:
        raise ImportFailed(f"The snapshot has unexpected {others[0][0]} {others[0][1]!r}; review it before importing.")
    return tables


def reject_constant(name):
    raise ValueError(f"non-standard JSON constant {name}")


def convert(value, column, where):
    """Return the PostgreSQL value for one SQLite value, or raise ImportFailed."""
    if value is None:
        if not column.nullable:
            raise ImportFailed(f"{where}: empty value in a required column.")
        return None
    kind = column.type
    if isinstance(value, bytes):
        raise ImportFailed(f"{where}: unexpected binary value.")
    if isinstance(kind, Boolean):
        if type(value) is int and value in (0, 1):
            return bool(value)
        raise ImportFailed(f"{where}: expected 0 or 1 for a yes/no value.")
    if isinstance(kind, Integer):
        low, high = INT64 if isinstance(kind, BigInteger) else INT32
        if type(value) is not int or not low <= value <= high:
            raise ImportFailed(f"{where}: expected a whole number between {low} and {high}.")
        return value
    if isinstance(kind, Float):
        if type(value) not in (int, float) or not math.isfinite(value):
            raise ImportFailed(f"{where}: expected a finite number.")
        return float(value)
    if isinstance(kind, Date):
        if type(value) is not str or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
            raise ImportFailed(f"{where}: expected a YYYY-MM-DD date.")
        try:
            return date.fromisoformat(value)
        except ValueError:
            raise ImportFailed(f"{where}: not a real calendar date.") from None
    if isinstance(kind, JSON):
        if type(value) is not str or "\x00" in value:
            raise ImportFailed(f"{where}: expected JSON text.")
        try:
            return json.loads(value, parse_constant=reject_constant)
        except ValueError:
            raise ImportFailed(f"{where}: invalid JSON.") from None
    if isinstance(kind, String):
        if type(value) is not str:
            raise ImportFailed(f"{where}: expected text, found {type(value).__name__}.")
        if "\x00" in value:
            raise ImportFailed(f"{where}: text contains a NUL character, which PostgreSQL cannot store.")
        return value
    raise ImportFailed(f"{where}: no conversion is defined for {kind!r}.")


def canonical(value):
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, float):
        return repr(value)
    return value


def table_digest(rows, columns):
    digest = hashlib.sha256()
    for row in rows:
        line = json.dumps([canonical(row[name]) for name in columns], sort_keys=True,
                          ensure_ascii=False, separators=(",", ":"))
        digest.update(line.encode() + b"\n")
    return digest.hexdigest()


def pk_of(row, table):
    return tuple(row[column.name] for column in table.primary_key.columns)


def read_source_table(source, table, source_columns, report):
    """Convert every row of one table; fail on anything that does not fit the target column."""
    name = table.name
    target_columns = [column.name for column in table.columns]
    unknown = sorted(set(source_columns) - set(target_columns))
    if unknown:
        raise ImportFailed(f"Table {name} has columns the target schema does not know: {', '.join(unknown)}.")
    absent = [column for column in target_columns if column not in source_columns]
    for column in absent:
        if (name, column) not in LEGACY_DEFAULTS and (name, column) not in DERIVED:
            raise ImportFailed(f"Table {name} lacks column {column}, and no reviewed default exists for it.")
    quoted = ", ".join('"' + column.replace('"', '""') + '"' for column in source_columns)
    rows = []
    defaults_applied = {}
    for raw in source.execute(f'SELECT {quoted} FROM "{name}"'):
        values = dict(zip(source_columns, raw))
        # Login keys are token hashes; name the row without revealing them.
        key = ", ".join("hidden" if "hash" in column.name else str(values.get(column.name))
                        for column in table.primary_key.columns)
        row = {}
        for column in table.columns:
            where = f"{name}.{column.name} (row {key})"
            if (name, column.name) in DERIVED:
                continue
            if column.name in values:
                row[column.name] = convert(values[column.name], column, where)
            else:
                row[column.name] = LEGACY_DEFAULTS[(name, column.name)]
                defaults_applied[column.name] = defaults_applied.get(column.name, 0) + 1
            shape = JSON_SHAPES.get((name, column.name))
            if shape and not isinstance(row[column.name], shape):
                raise ImportFailed(f"{where}: expected a JSON {shape.__name__}.")
        for (table_name, column), derive in DERIVED.items():
            if table_name == name:
                row[column] = derive(row)
                if column in values and values[column] != row[column]:
                    report["derived"][f"{name}.{column}"] = report["derived"].get(f"{name}.{column}", 0) + 1
        rows.append(row)
    keys = [pk_of(row, table) for row in rows]
    if len(set(keys)) != len(keys):
        raise ImportFailed(f"Table {name} repeats a primary key.")
    rows.sort(key=lambda row: pk_of(row, table))
    for column, count in defaults_applied.items():
        report["legacyDefaults"][f"{name}.{column}"] = count
    return rows


def check_media(media, data, report):
    media = media.resolve()
    if not media.is_dir():
        raise ImportFailed("The media folder does not exist.")
    problems = []
    checked = 0

    def verify(path, label):
        nonlocal checked
        checked += 1
        try:
            resolved = path.resolve()
            if media not in resolved.parents or not resolved.is_file() or resolved.stat().st_size == 0:
                problems.append(f"missing {label}")
                return
            with resolved.open("rb") as handle:
                head = handle.read(16)
        except OSError:
            problems.append(f"unreadable {label}")
            return
        test = MAGIC.get(resolved.suffix.lower())
        if test is None or not test(head):
            problems.append(f"wrong file type {label}")

    referenced = {"covers", "reels"}
    for chapter in data.get("chapters", []):
        referenced.add(chapter["id"])
        for page in chapter["pages"]:
            filename = page.get("file") if isinstance(page, dict) else None
            if not isinstance(filename, str) or "/" in filename or "\\" in filename or filename in ("", ".", ".."):
                problems.append(f"invalid page filename in chapter {chapter['id']}")
                continue
            verify(media / chapter["id"] / filename, f"page {chapter['id']}/{filename}")
    for series in data.get("series", []):
        if series["cover_version"]:
            verify(media / "covers" / f"{series['cover_version']}.webp", f"cover {series['cover_version']}")
    for reel in data.get("reels", []):
        verify(media / "reels" / f"{reel['id']}.mp4", f"reel {reel['id']}")
    unreferenced = sorted(entry.name for entry in media.iterdir()
                          if entry.is_dir() and entry.name not in referenced and not entry.name.startswith("tmp"))
    report["media"] = {"filesChecked": checked, "problems": problems[:100], "problemCount": len(problems),
                       "unreferencedFolders": len(unreferenced)}
    if problems:
        raise ImportFailed(f"{len(problems)} referenced media file(s) are missing or invalid; see the report.")


def target_schema(connection):
    metadata = MetaData()
    metadata.reflect(connection)
    metadata.remove(metadata.tables["alembic_version"])
    return metadata


def reset_sequences(connection, metadata):
    for table in metadata.sorted_tables:
        for column in table.primary_key.columns:
            sequence = connection.execute(
                text("SELECT pg_get_serial_sequence(:table, :column)"),
                {"table": table.name, "column": column.name}).scalar()
            if sequence:
                connection.execute(text(
                    f'SELECT setval(:sequence, coalesce((SELECT max("{column.name}") FROM "{table.name}"), 1), '
                    f'(SELECT max("{column.name}") FROM "{table.name}") IS NOT NULL)'), {"sequence": sequence})


def run_import(args, engine, report):
    started = time.monotonic()
    report["source"] = {"file": args.source.name, "bytes": args.source.stat().st_size if args.source.is_file() else None}
    source = open_snapshot(args.source)
    source_hash = sha256_file(args.source)
    report["source"].update({"sha256": source_hash, "integrityCheck": "ok", "foreignKeyErrors": 0})
    if args.execute:
        if args.confirm_source_sha256 != source_hash:
            raise ImportFailed("--confirm-source-sha256 does not match the snapshot; refusing to execute.")
    tables_in_source = source_schema(source)
    report["source"]["tables"] = {name: len(columns) for name, columns in tables_in_source.items()}

    with engine.connect() as connection:
        transaction = connection.begin()
        try:
            database = connection.execute(text("SELECT current_database()")).scalar_one()
            report["target"] = {"database": database,
                                "serverVersion": connection.execute(text("SHOW server_version")).scalar_one()}
            if args.execute and args.confirm_target != database:
                raise ImportFailed("--confirm-target does not name the connected database; refusing to execute.")
            revision, expected = current_revision(connection), expected_revision()
            report["target"]["revision"] = revision
            if revision != expected:
                raise ImportFailed(f"The target schema is at revision {revision or 'none'}, not {expected}.")
            metadata = target_schema(connection)
            unknown = sorted(set(tables_in_source) - set(metadata.tables))
            if unknown:
                raise ImportFailed(f"The snapshot has tables the target schema does not know: {', '.join(unknown)}.")
            report["source"]["absentTables"] = sorted(set(metadata.tables) - set(tables_in_source))
            connection.exec_driver_sql("SET LOCAL lock_timeout = '5s'")
            connection.execute(text("SELECT pg_advisory_xact_lock(:key)"), {"key": WRITE_LOCK_KEY})
            # Nothing else may read or write these tables while they are filled.
            connection.exec_driver_sql("LOCK TABLE " + ", ".join(f'"{name}"' for name in metadata.tables)
                                       + " IN ACCESS EXCLUSIVE MODE")
            for name in metadata.tables:
                if connection.execute(text(f'SELECT EXISTS (SELECT 1 FROM "{name}")')).scalar_one():
                    raise ImportFailed(f"The target table {name} is not empty; the import only fills an empty schema.")

            data = {}
            for table in metadata.sorted_tables:
                columns = tables_in_source.get(table.name)
                data[table.name] = [] if columns is None else read_source_table(source, table, columns, report)
            check_media(args.media, data, report)

            tables = report["tables"]
            for table in metadata.sorted_tables:
                rows = data[table.name]
                for start in range(0, len(rows), BATCH):
                    connection.execute(insert(table), rows[start:start + BATCH])
                tables[table.name] = {"sourceRows": len(rows)}
            reset_sequences(connection, metadata)

            for table in metadata.sorted_tables:
                columns = [column.name for column in table.columns]
                written = [dict(row._mapping) for row in connection.execute(select(table))]
                written.sort(key=lambda row: pk_of(row, table))
                expected_rows = data[table.name]
                entry = tables[table.name]
                entry.update({
                    "targetRows": len(written),
                    "primaryKeysMatch": [pk_of(r, table) for r in written] == [pk_of(r, table) for r in expected_rows],
                    "sourceDigest": table_digest(expected_rows, columns),
                    "targetDigest": table_digest(written, columns),
                })
                entry["match"] = (entry["sourceRows"] == entry["targetRows"] and entry["primaryKeysMatch"]
                                  and entry["sourceDigest"] == entry["targetDigest"])
                if not entry["match"]:
                    raise ImportFailed(f"Table {table.name} does not match after the copy.")
            if sha256_file(args.source) != source_hash:
                raise ImportFailed("The snapshot changed during the import.")
            if args.execute:
                transaction.commit()
                report["committed"] = True
            else:
                transaction.rollback()
        except IntegrityError as error:
            transaction.rollback()
            diag = getattr(error.orig, "diag", None)
            constraint = getattr(diag, "constraint_name", None) or "a constraint"
            raise ImportFailed(f"PostgreSQL rejected the data: {constraint} was violated.") from None
        except BaseException:
            transaction.rollback()
            raise
        finally:
            source.close()
    report["elapsedSeconds"] = round(time.monotonic() - started, 3)


def run(args, engine):
    if args.execute and not (args.confirm_target and args.confirm_source_sha256):
        print("dbadmin import: --execute needs --confirm-target and --confirm-source-sha256.", file=sys.stderr)
        return 2
    if args.report and args.report.exists():
        print("dbadmin import: the report file already exists; choose a new name.", file=sys.stderr)
        return 2
    report = {"mode": "execute" if args.execute else "dry-run", "codeSha": args.code_sha,
              "startedAt": datetime.now(UTC).isoformat(), "committed": False,
              "tables": {}, "legacyDefaults": {}, "derived": {}}
    status = 0
    try:
        run_import(args, engine, report)
        report["result"] = "ok"
    except ImportFailed as error:
        report["result"] = "failed"
        report["failure"] = str(error)
        status = 1
    except Exception as error:
        report["result"] = "failed"
        report["failure"] = f"Unexpected {type(error).__name__}; nothing was committed."
        status = 1
    report["finishedAt"] = datetime.now(UTC).isoformat()
    output = json.dumps(report, indent=2, ensure_ascii=False)
    if args.report:
        args.report.touch(mode=0o600, exist_ok=False)
        args.report.write_text(output + "\n", encoding="utf-8")
    print(output)
    return status
