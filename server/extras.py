"""Reel publishing and the shared prices for profile cosmetics."""

import asyncio
import json
import math
import shutil
import subprocess
from datetime import UTC, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import FileResponse, StreamingResponse
from pydantic import BaseModel, Field, StrictBool
from sqlalchemy import ForeignKey, func, select, tuple_
from sqlalchemy.orm import Mapped, Session, mapped_column
from starlette.concurrency import run_in_threadpool
from starlette.datastructures import UploadFile

from auth import admin_user, current_user, optional_user, sees_adult
from storage import Base, MEDIA, Series, User, engine, iso_now

router = APIRouter(prefix="/api")
MAX_VIDEO_SIZE = 100 * 1024 * 1024
COSMETICS = {
    "avatar.mad": ("Mad", 0),
    "avatar.solar-king": ("Solar King", 120),
    "avatar.portal-bros": ("Portal Bros", 150),
    "avatar.shogun-lord": ("Lone Samurai", 200),
    "avatar.haunted": ("Haunted", 180),
    "avatar.love-beam": ("Love Beam", 150),
    "avatar.money-neko": ("Money Neko", 200),
    "avatar.sleepy-puppy": ("Sleepy Puppy", 150),
    "avatar.holo-hud": ("Holo HUD", 220),
    "avatar.boxer": ("Boxer", 180),
    "frame.shinto-shrine": ("Shinto Shrine", 0),
    "frame.solar-system": ("Solar System", 0),
    "frame.hologram": ("Hologram", 0),
    "effect.hologram-sync": ("Hologram Sync", 0),
    "effect.shooting-stars": ("Meteor Shower", 0),
    "effect.samurai-fight": ("Samurai's Fight", 500),
    "background.moonlit-heir": ("Moonlit Heir", 0),
    "background.cloud-guardian": ("Cloud Guardian", 0),
    "background.time-whisper": ("Time Whisper", 0),
}
EFFECTS = {key: value for key, value in COSMETICS.items() if key.startswith("effect.")}
price_change = None


class Reel(Base):
    __tablename__ = "reels"

    id: Mapped[str] = mapped_column(primary_key=True)
    series_id: Mapped[str] = mapped_column(ForeignKey("series.id"))
    description: Mapped[str]
    published_at: Mapped[str]
    visible: Mapped[bool]
    duration: Mapped[float]
    width: Mapped[int]
    height: Mapped[int]


class ReelLike(Base):
    __tablename__ = "reel_likes"

    reel_id: Mapped[str] = mapped_column(ForeignKey("reels.id"), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True)


class ReelView(Base):
    __tablename__ = "reel_views"

    reel_id: Mapped[str] = mapped_column(ForeignKey("reels.id"), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True)
    day: Mapped[str] = mapped_column(primary_key=True)


class EffectPrice(Base):
    __tablename__ = "effect_prices"

    id: Mapped[str] = mapped_column(primary_key=True)
    price: Mapped[int]


Base.metadata.create_all(engine)


def session():
    with Session(engine) as db:
        yield db


def known_reel(db, reel_id, *, public=True, user=None, by_link=False):
    reel = db.get(Reel, str(reel_id))
    if reel is None or (public and not reel.visible):
        raise HTTPException(404, "Reel not found.")
    # Reels of 18+ manhwa look missing to children. The player fetches the video without a
    # sign-in, so like chapter images, its link is only ever handed to viewers who may watch.
    if public and not by_link and not sees_adult(user) and db.get(Series, reel.series_id).adult:
        raise HTTPException(404, "Reel not found.")
    return reel


def count(db, model, reel):
    return db.scalar(select(func.count()).select_from(model).where(model.reel_id == reel.id))


def reel_json(request, db, reel, user=None):
    series = db.get(Series, reel.series_id)
    return {
        "id": reel.id,
        "series": {"id": series.id, "title": series.title},
        "description": reel.description,
        "playbackUrl": str(request.url_for("reel_media", reel_id=reel.id)),
        "durationSeconds": reel.duration,
        "width": reel.width,
        "height": reel.height,
        "publishedAt": reel.published_at,
        "likeCount": count(db, ReelLike, reel),
        "viewCount": count(db, ReelView, reel),
        "hasLiked": user is not None and db.get(ReelLike, (reel.id, user.id)) is not None,
    }


def success(data):
    return {"status": "success", "data": data}


def probe_video(path):
    try:
        with path.open("rb") as video:
            if video.read(8)[4:] != b"ftyp":
                raise ValueError("Choose an MP4 video.")
        raw = subprocess.run(
            ["ffprobe", "-v", "error", "-protocol_whitelist", "file",
             "-show_entries", "format=duration:stream=codec_type,codec_name,width,height",
             "-of", "json", "-i", str(path)],
            capture_output=True, check=True, timeout=15,
        )
        info = json.loads(raw.stdout)
        duration = float(info["format"]["duration"])
        video = next(stream for stream in info["streams"] if stream["codec_type"] == "video")
        audio = [stream["codec_name"] for stream in info["streams"] if stream["codec_type"] == "audio"]
        width, height = video["width"], video["height"]
        if (video["codec_name"] != "h264" or any(codec != "aac" for codec in audio)
                or not math.isfinite(duration) or not 0 < duration <= 180
                or not 0 < width <= 1920 or not 0 < height <= 1920):
            raise ValueError("Use H.264 MP4 with AAC audio, up to 3 minutes and 1920 pixels per side.")
        return duration, width, height
    except (KeyError, StopIteration, TypeError, json.JSONDecodeError, subprocess.SubprocessError) as error:
        raise ValueError("The uploaded video could not be read.") from error
    except FileNotFoundError as error:
        raise HTTPException(503, "The server needs ffprobe to accept reels.") from error


def store_reel(series_id, description, source):
    reels_dir = MEDIA / "reels"
    reels_dir.mkdir(exist_ok=True)
    with Session(engine) as db, TemporaryDirectory(dir=reels_dir) as staging:
        path = Path(staging) / "video.mp4"
        with path.open("wb") as output:
            shutil.copyfileobj(source, output)
        duration, width, height = probe_video(path)
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        if db.get(Series, series_id) is None:
            raise HTTPException(404, "Series not found.")
        reel_id = str(uuid4())
        destination = reels_dir / f"{reel_id}.mp4"
        db.add(Reel(id=reel_id, series_id=series_id, description=description, visible=True,
                    published_at=iso_now(), duration=duration, width=width, height=height))
        path.rename(destination)
        try:
            db.commit()
        except Exception:
            destination.unlink()
            raise
        return reel_id


@router.get("/short-videos/feed")
def feed(request: Request, cursor: UUID | None = None, limit: int = Query(10, ge=1, le=20),
         db: Session = Depends(session), user: User | None = Depends(optional_user)):
    query = select(Reel).where(Reel.visible.is_(True))
    if not sees_adult(user):
        query = query.where(Reel.series_id.in_(select(Series.id).where(Series.adult.is_(False))))
    if cursor is not None:
        previous = db.get(Reel, str(cursor))
        if previous is None:
            raise HTTPException(410, "Refresh the reel feed.")
        query = query.where(tuple_(Reel.published_at, Reel.id) < (previous.published_at, previous.id))
    items = db.scalars(query.order_by(Reel.published_at.desc(), Reel.id.desc()).limit(limit + 1)).all()
    return success({
        "videos": [reel_json(request, db, reel, user) for reel in items[:limit]],
        "nextCursor": items[limit - 1].id if len(items) > limit else None,
    })


@router.get("/short-videos/{reel_id}")
def read_reel(request: Request, reel_id: UUID, db: Session = Depends(session),
              user: User | None = Depends(optional_user)):
    return success(reel_json(request, db, known_reel(db, reel_id, user=user), user))


@router.get("/reel-media/{reel_id}.mp4", name="reel_media")
def reel_media(reel_id: UUID, db: Session = Depends(session)):
    known_reel(db, reel_id, by_link=True)
    path = MEDIA / "reels" / f"{reel_id}.mp4"
    if not path.is_file():
        raise HTTPException(404, "Video not found.")
    return FileResponse(path, media_type="video/mp4", headers={"Cache-Control": "no-store"})


def set_like(db, reel_id, user, liked):
    db.connection().exec_driver_sql("BEGIN IMMEDIATE")
    reel = known_reel(db, reel_id, user=user)
    existing = db.get(ReelLike, (reel.id, user.id))
    if liked and existing is None:
        db.add(ReelLike(reel_id=reel.id, user_id=user.id))
    elif not liked and existing is not None:
        db.delete(existing)
    db.flush()
    result = success({"videoId": reel.id, "hasLiked": liked, "likeCount": count(db, ReelLike, reel)})
    db.commit()
    return result


@router.put("/short-videos/{reel_id}/like")
def like(reel_id: UUID, user: User = Depends(current_user), db: Session = Depends(session)):
    return set_like(db, reel_id, user, True)


@router.delete("/short-videos/{reel_id}/like")
def unlike(reel_id: UUID, user: User = Depends(current_user), db: Session = Depends(session)):
    return set_like(db, reel_id, user, False)


class WatchTime(BaseModel):
    watchedMs: int = Field(ge=0)


@router.post("/short-videos/{reel_id}/views")
def record_view(reel_id: UUID, body: WatchTime, user: User = Depends(current_user), db: Session = Depends(session)):
    db.connection().exec_driver_sql("BEGIN IMMEDIATE")
    reel = known_reel(db, reel_id, user=user)
    day = datetime.now(UTC).date().isoformat()
    counted = (body.watchedMs >= min(3000, math.ceil(reel.duration * 1000))
               and db.get(ReelView, (reel.id, user.id, day)) is None)
    if counted:
        db.add(ReelView(reel_id=reel.id, user_id=user.id, day=day))
        db.flush()
    result = success({"videoId": reel.id, "counted": counted, "viewCount": count(db, ReelView, reel)})
    db.commit()
    return result


@router.get("/admin/reels", dependencies=[Depends(admin_user)])
def list_reels(db: Session = Depends(session)):
    rows = db.execute(select(Reel, Series.title).join(Series).order_by(Reel.published_at.desc()))
    return [{"id": reel.id, "seriesTitle": title, "description": reel.description, "visible": reel.visible}
            for reel, title in rows]


@router.post("/admin/reels", status_code=201, dependencies=[Depends(admin_user)])
async def upload_reel(request: Request):
    length = request.headers.get("content-length", "0")
    if not length.isdigit() or int(length) == 0:
        raise HTTPException(411, "Upload size is required.")
    if int(length) > MAX_VIDEO_SIZE + 1024 * 1024:
        raise HTTPException(413, "Reels must be 100 MiB or smaller.")
    async with request.form(max_files=1, max_fields=2, max_part_size=8192) as form:
        try:
            series_id = str(UUID(str(form.get("seriesId", ""))))
        except ValueError as error:
            raise HTTPException(400, "Choose a series.") from error
        description, video = form.get("description", ""), form.get("video")
        if not isinstance(description, str) or len(description) > 500:
            raise HTTPException(400, "Use a caption of up to 500 characters.")
        if not isinstance(video, UploadFile) or not 0 < (video.size or 0) <= MAX_VIDEO_SIZE:
            raise HTTPException(400, "Choose an MP4 video of up to 100 MiB.")
        try:
            reel_id = await run_in_threadpool(store_reel, series_id, description.strip(), video.file)
        except ValueError as error:
            raise HTTPException(400, str(error)) from error
    return {"id": reel_id}


class Visibility(BaseModel):
    visible: StrictBool


@router.patch("/admin/reels/{reel_id}", status_code=204, dependencies=[Depends(admin_user)])
def set_visibility(reel_id: UUID, body: Visibility, db: Session = Depends(session)):
    reel = known_reel(db, reel_id, public=False)
    reel.visible = body.visible
    db.commit()


def list_prices(db, items):
    stored = {row.id: row.price for row in db.scalars(select(EffectPrice))}
    return [{"id": cosmetic_id, "name": name, "price": stored.get(cosmetic_id, default)}
            for cosmetic_id, (name, default) in items.items()]


@router.get("/profile/effect-prices")
def effect_prices(db: Session = Depends(session)):
    return list_prices(db, EFFECTS)


@router.get("/profile/cosmetic-prices")
def cosmetic_prices(db: Session = Depends(session)):
    return list_prices(db, COSMETICS)


def current_prices():
    with Session(engine) as db:
        return list_prices(db, COSMETICS)


def price_signal():
    global price_change
    if price_change is None:
        price_change = asyncio.Event()
    return price_change


@router.get("/profile/cosmetic-prices/stream")
async def stream_cosmetic_prices():
    async def events():
        previous = None
        while True:
            signal = price_signal()
            prices = await run_in_threadpool(current_prices)
            if previous != prices:
                previous = prices
                yield f"data: {json.dumps(prices)}\n\n"
            try:
                await asyncio.wait_for(signal.wait(), timeout=10)
            except TimeoutError:
                yield ": keepalive\n\n"

    return StreamingResponse(events(), media_type="text/event-stream",
                             headers={"Cache-Control": "no-cache"})


class Price(BaseModel):
    price: int = Field(strict=True, ge=0, le=1_000_000)


def save_price(cosmetic_id, amount):
    with Session(engine) as db:
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        price = db.get(EffectPrice, cosmetic_id)
        if price is None:
            db.add(EffectPrice(id=cosmetic_id, price=amount))
        else:
            price.price = amount
        db.commit()


async def publish_price(cosmetic_id, body):
    global price_change
    await run_in_threadpool(save_price, cosmetic_id, body.price)
    previous = price_change
    price_change = None
    if previous is not None:
        previous.set()


@router.patch("/admin/effect-prices/{effect_id}", status_code=204, dependencies=[Depends(admin_user)])
async def set_price(effect_id: str, body: Price):
    if effect_id not in EFFECTS:
        raise HTTPException(404, "Profile effect not found.")
    await publish_price(effect_id, body)


@router.patch("/admin/cosmetic-prices/{cosmetic_id}", status_code=204, dependencies=[Depends(admin_user)])
async def set_cosmetic_price(cosmetic_id: str, body: Price):
    if cosmetic_id not in COSMETICS:
        raise HTTPException(404, "Profile cosmetic not found.")
    await publish_price(cosmetic_id, body)
