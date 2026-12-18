import os
import re
import shutil
from datetime import UTC, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import uuid4

from PIL import Image, ImageOps
from sqlalchemy import JSON, Float, ForeignKey, String, UniqueConstraint, create_engine, event, select
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column

DATA = Path(os.environ.get("NOVELLE_DATA_DIR", Path(__file__).parent / "data")).resolve()
MEDIA = DATA / "media"
MEDIA.mkdir(parents=True, exist_ok=True)
engine = create_engine("sqlite:///" + str(DATA / "novelle.sqlite3"), connect_args={"timeout": 30})
MAX_PAGES = 500
MAX_BYTES = 500 * 1024 * 1024
FORMATS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}


@event.listens_for(engine, "connect")
def configure_sqlite(connection, record):
    connection.execute("PRAGMA foreign_keys=ON")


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


class Chapter(Base):
    __tablename__ = "chapters"
    __table_args__ = (UniqueConstraint("series_id", "number"),)
    id: Mapped[str] = mapped_column(String, primary_key=True)
    series_id: Mapped[str] = mapped_column(ForeignKey("series.id"), index=True)
    number: Mapped[float] = mapped_column(Float)
    title: Mapped[str]
    published_at: Mapped[str]
    pages: Mapped[list] = mapped_column(JSON)


class DuplicateChapter(Exception):
    pass


def natural_key(name):
    return tuple(
        (1, int(part)) if part.isdecimal() else (0, part)
        for part in re.split(r"(\d+)", name.casefold())
    )


def inspect_image(source):
    try:
        probe = Image.open(source)
        width, height = probe.size
        extension = FORMATS.get(probe.format)
        if not extension or width * height > 40_000_000 or getattr(probe, "n_frames", 1) != 1:
            raise ValueError("Use static JPEG, PNG, or WebP images under 40 megapixels.")
        probe.verify()
    except (OSError, SyntaxError, Image.DecompressionBombError) as error:
        raise ValueError("The image could not be read.") from error
    source.seek(0)
    return width, height, extension


def update_series(series_id, description, cover):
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
        series.description = description
        destination = None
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
        return True


def publish(title, number, chapter_title, sources, *, replace_existing=False):
    if not 1 <= len(sources) <= MAX_PAGES:
        raise ValueError(f"Choose between 1 and {MAX_PAGES} page images.")
    chapter_id = str(uuid4())
    destination = MEDIA / chapter_id
    pages = []
    total = 0
    with TemporaryDirectory(dir=MEDIA) as staging:
        staged = Path(staging)
        for index, (name, source) in enumerate(sorted(sources, key=lambda entry: natural_key(entry[0])), 1):
            source.seek(0, os.SEEK_END)
            total += source.tell()
            if total > MAX_BYTES:
                raise ValueError("Chapter images cannot exceed 500 MiB.")
            source.seek(0)
            # Keep the original image bytes after validating the format and dimensions.
            try:
                width, height, extension = inspect_image(source)
            except ValueError as error:
                raise ValueError(f"Page {index}: {error}") from error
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
            series = db.scalar(select(Series).where(Series.name_key == title.casefold()))
            published_at = iso_now()
            if series is None:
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
