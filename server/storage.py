import logging
import os
import re
import shutil
from datetime import UTC, date, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

from PIL import Image, ImageOps
from sqlalchemy import JSON, Float, ForeignKey, String, UniqueConstraint, create_engine, event, select
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column

DATA = Path(os.environ.get("NOVELLE_DATA_DIR", Path(__file__).parent / "data")).resolve()
MEDIA = DATA / "media"
MEDIA.mkdir(parents=True, exist_ok=True)
MAX_PAGES = 500
MAX_BYTES = 500 * 1024 * 1024
FORMATS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}


engine = create_engine("sqlite:///" + str(DATA / "novelle.sqlite3"), connect_args={"timeout": 30})


@event.listens_for(engine, "connect")
def configure_sqlite(connection, record):
    connection.execute("PRAGMA foreign_keys=ON")
    # SQLite's lower() ignores Cyrillic, so user search folds names with Python instead.
    connection.create_function("casefold", 1, lambda value: value and value.casefold(), deterministic=True)


def begin_write(db):
    """Take SQLite's write lock before reading the rows a change depends on."""
    connection = db.connection()
    connection.exec_driver_sql("BEGIN IMMEDIATE")
    return connection


def iso_now():
    return datetime.now(UTC).isoformat()


class Base(DeclarativeBase):
    pass


class User(Base):
    __tablename__ = "users"
    id: Mapped[str] = mapped_column(String, primary_key=True)
    email: Mapped[str] = mapped_column(String, unique=True)
    name: Mapped[str]
    password_hash: Mapped[str]
    role: Mapped[str]
    created_at: Mapped[str]
    # Admin approves each adult reader; everyone else is treated as a child.
    adult: Mapped[bool] = mapped_column(default=False, server_default="0")


class Login(Base):
    __tablename__ = "logins"
    refresh_hash: Mapped[str] = mapped_column(String, primary_key=True)
    access_hash: Mapped[str] = mapped_column(String, unique=True)
    access_until: Mapped[int]
    refresh_until: Mapped[int]
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"))


class Series(Base):
    __tablename__ = "series"
    id: Mapped[str] = mapped_column(String, primary_key=True)
    name_key: Mapped[str] = mapped_column(String, unique=True)
    title: Mapped[str]
    description: Mapped[str] = mapped_column(default="")
    cover_version: Mapped[str | None]
    status_key: Mapped[str] = mapped_column(default="ongoing", server_default="ongoing")
    # 18+ manhwa is only ever sent to approved adults and administrators.
    adult: Mapped[bool] = mapped_column(default=False, server_default="0")


class Chapter(Base):
    __tablename__ = "chapters"
    __table_args__ = (UniqueConstraint("series_id", "number"),)
    id: Mapped[str] = mapped_column(String, primary_key=True)
    series_id: Mapped[str] = mapped_column(ForeignKey("series.id"), index=True)
    number: Mapped[float] = mapped_column(Float)
    title: Mapped[str]
    published_at: Mapped[str]
    pages: Mapped[list] = mapped_column(JSON)


class ScheduledRelease(Base):
    __tablename__ = "scheduled_releases"
    id: Mapped[str] = mapped_column(primary_key=True)
    series_id: Mapped[str] = mapped_column(ForeignKey("series.id", ondelete="CASCADE"), index=True)
    release_date: Mapped[date] = mapped_column(index=True)
    description: Mapped[str]


class DuplicateChapter(Exception):
    pass


class DuplicateSeries(Exception):
    pass


class MissingSeries(Exception):
    pass


def series_by_title(db, title):
    return db.scalar(select(Series).where(Series.name_key == title.casefold()))


def remove_media(path):
    try:
        if path.is_dir():
            shutil.rmtree(path)
        else:
            path.unlink(missing_ok=True)
    except OSError:
        logging.getLogger(__name__).exception("Could not remove unpublished media %s", path)


def natural_key(name):
    return tuple(
        (1, int(part)) if part.isdecimal() else (0, part)
        for part in re.split(r"(\d+)", name.casefold())
    )


def inspect_image(source):
    try:
        with Image.open(source) as probe:
            width, height = probe.size
            extension = FORMATS.get(probe.format)
            if not extension or width * height > 40_000_000 or getattr(probe, "n_frames", 1) != 1:
                raise ValueError("Use static JPEG, PNG, or WebP images under 40 megapixels.")
            probe.load()
    except (OSError, SyntaxError, Image.DecompressionBombError) as error:
        raise ValueError("The image could not be read.") from error
    source.seek(0)
    return width, height, extension


def update_series(series_id, description, cover, *, title=None, status=None, adult=None):
    with TemporaryDirectory(dir=MEDIA) as staging, Session(engine) as db:
        cover_version = None
        if cover is not None:
            inspect_image(cover)
            cover_version = str(uuid4())
            with Image.open(cover) as image:
                portrait = ImageOps.fit(ImageOps.exif_transpose(image).convert("RGB"), (480, 720))
                portrait.save(Path(staging) / "cover.webp", quality=90)
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        series = db.get(Series, series_id)
        if series is None:
            return False
        if title is not None:
            duplicate = series_by_title(db, title)
            if duplicate is not None and duplicate.id != series_id:
                raise DuplicateSeries
            series.title = title
            series.name_key = title.casefold()
        if status is not None:
            series.status_key = status
        if adult is not None:
            series.adult = adult
        series.description = description
        destination = None
        old_cover = series.cover_version
        if cover_version:
            series.cover_version = cover_version
            covers = MEDIA / "covers"
            covers.mkdir(exist_ok=True)
            destination = covers / f"{cover_version}.webp"
            (Path(staging) / "cover.webp").rename(destination)
        try:
            db.commit()
        except Exception:
            if destination:
                destination.unlink()
            raise
        if destination and old_cover:
            remove_media(MEDIA / "covers" / f"{old_cover}.webp")
        return True


def publish(title, number, chapter_title, sources, *, replace_existing=False, series_id=None):
    if not 1 <= len(sources) <= MAX_PAGES:
        raise ValueError(f"Choose between 1 and {MAX_PAGES} page images.")
    chapter_id = str(uuid4())
    destination = MEDIA / chapter_id
    pages = []
    total = 0
    ordered = sorted(sources, key=lambda entry: natural_key(entry[0]))
    page_numbers = set()
    with TemporaryDirectory(dir=MEDIA) as staging:
        staged = Path(staging)
        for index, (name, source) in enumerate(ordered):
            stem = Path(name).stem
            if stem.isdecimal():
                page_number = int(stem)
                if page_number in page_numbers:
                    raise ValueError(f"More than one file uses page number {page_number}.")
                page_numbers.add(page_number)
            source.seek(0, os.SEEK_END)
            total += source.tell()
            if total > MAX_BYTES:
                raise ValueError("Chapter images cannot exceed 500 MiB.")
            source.seek(0)
            # Keep the original image bytes after validating the format and dimensions.
            try:
                width, height, extension = inspect_image(source)
            except ValueError as error:
                raise ValueError(f"Page {name or index + 1}: {error}") from error
            filename = f"{index}.{extension}"
            with (staged / filename).open("wb") as output:
                shutil.copyfileobj(source, output)
            pages.append({"file": filename, "width": width, "height": height})
        # Use a small portrait from the first page as the series cover.
        with Image.open(staged / pages[0]["file"]) as first:
            width, height = first.size
            cover_height = min(height, width * 3 // 2)
            cover = first.crop((0, 0, width, max(1, cover_height))).convert("RGB")
            ImageOps.fit(cover, (360, 540)).save(staged / "cover.webp", quality=82)
        # Serialize writers so concurrent uploads of the same title and number
        # cannot create duplicate chapters or replace already published pages.
        with Session(engine) as db:
            db.connection().exec_driver_sql("BEGIN IMMEDIATE")
            series = db.get(Series, series_id) if series_id else series_by_title(db, title)
            published_at = iso_now()
            if series is None:
                if series_id:
                    raise MissingSeries
                series = Series(id=str(uuid4()), name_key=title.casefold(), title=title)
                db.add(series)
                db.flush()
            else:
                existing = db.scalar(select(Chapter).where(Chapter.series_id == series.id, Chapter.number == number))
                if existing is not None:
                    if not replace_existing:
                        raise DuplicateChapter
                    published_at = existing.published_at
                    db.delete(existing)
                    db.flush()
            db.add(Chapter(id=chapter_id, series_id=series.id, number=number,
                           title=chapter_title, published_at=published_at, pages=pages))
            db.flush()
            staged.rename(destination)
            try:
                db.commit()
            except Exception:
                shutil.rmtree(destination)
                raise
    return chapter_id


Base.metadata.create_all(engine)

# Older LAN libraries already have these tables, so add the newer columns in place.
with engine.begin() as connection:
    connection.exec_driver_sql("BEGIN IMMEDIATE")
    for table, column, definition in [
        ("series", "status_key", "TEXT NOT NULL DEFAULT 'ongoing'"),
        ("series", "adult", "BOOLEAN NOT NULL DEFAULT 0"),
        ("users", "adult", "BOOLEAN NOT NULL DEFAULT 0"),
    ]:
        columns = {row[1] for row in connection.exec_driver_sql(f"PRAGMA table_info({table})")}
        if column not in columns:
            connection.exec_driver_sql(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")
