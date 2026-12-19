import logging
import math
import re
from datetime import datetime, timedelta
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from fastapi import Depends, FastAPI, HTTPException, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel
from sqlalchemy import delete, select
from sqlalchemy.orm import Session
from starlette.datastructures import UploadFile
from starlette.concurrency import run_in_threadpool

from auth import admin_user, optional_user, router as auth_router, sees_adult
from extras import Reel, ReelLike, ReelView, router as extras_router
from home_layout import curate, remove_series_from_layout, router as home_router
from premium import admin_router as orders_router, router as premium_router
from reading_access import ReaderAccess, admin_router as users_router, reader_router as reading_router
from release_schedule import router as schedule_router
from database import check_database, prepare_database
from storage import (
    Base, MEDIA, MAX_BYTES, MAX_PAGES, Chapter, DuplicateChapter, DuplicateSeries, ScheduledRelease,
    MissingSeries, Series, User, begin_write, engine, publish, remove_media, series_by_title, update_series,
)

app = FastAPI(title="Novelle LAN")
app.include_router(auth_router)
app.include_router(extras_router)
app.include_router(home_router)
app.include_router(schedule_router)
app.include_router(users_router)
app.include_router(reading_router)
app.include_router(premium_router)
app.include_router(orders_router)

log = logging.getLogger(__name__)
# Every table is defined once the routers above are imported. SQLite libraries are created
# or extended in place; PostgreSQL must already be at this release's migration revision.
prepare_database(Base.metadata)

STATUSES = {
    key: {"id": key, "name": label, "color": color, "sortOrder": index,
          "isDefault": key == "ongoing", "isCompleted": key == "completed"}
    for index, (key, label, color) in enumerate([
        ("ongoing", "Ongoing", "#777777"),
        ("completed", "Completed", "#61A983"),
        ("hiatus", "On hiatus", "#BA8138"),
        ("incomplete", "Incomplete", "#7188A2"),
    ])
}
ADULT = {"id": "adult", "slug": "adult", "name": "18+"}


@app.exception_handler(HTTPException)
async def http_error(request, error):
    return JSONResponse({"message": error.detail}, status_code=error.status_code)


@app.exception_handler(RequestValidationError)
async def validation_error(request, error):
    return JSONResponse({"message": "Check the submitted fields."}, status_code=422)


def session():
    with Session(engine) as db:
        yield db


def media_url(request, chapter_id, filename):
    return str(request.url_for("page_image", chapter_id=chapter_id, filename=filename))


def series_json(request, row, cover=None):
    if row.cover_version:
        thumbnail = str(request.url_for("series_cover", series_id=row.id, version=row.cover_version))
    else:
        thumbnail = media_url(request, cover.id, "cover.webp") if cover else ""
    return {"id": row.id, "title": row.title, "status": STATUSES[row.status_key],
            "genres": [ADULT] if row.adult else [], "isAdult": row.adult,
            "description": row.description, "thumbnail": thumbnail, "chatEnabled": False}


def hidden(row, user):
    """18+ manhwa looks missing to children, so its title, cover and chapters never reach them."""
    return row is None or (row.adult and not sees_adult(user))


def visible_series(user):
    query = select(Series)
    return query if sees_adult(user) else query.where(Series.adult.is_(False))


def episode_json(request, chapter, with_pages=False, access=True):
    result = {"id": chapter.id, "seriesId": chapter.series_id, "number": chapter.number,
              "title": chapter.title, "status": "PUBLISHED", "hasAccess": access,
              "publishedAt": chapter.published_at,
              "thumbnail": media_url(request, chapter.id, "cover.webp")}
    if with_pages:
        result["pages"] = [
            {"id": f"{chapter.id}-{index}", "pageNumber": index,
             "imageUrl": media_url(request, chapter.id, page["file"]),
             "width": page["width"], "height": page["height"]}
            for index, page in enumerate(chapter.pages, 1)
        ]
    return result


def chapters_for(db, series_id):
    return db.scalars(select(Chapter).where(Chapter.series_id == series_id)
                      .order_by(Chapter.number.desc())).all()


def series_list(request, db, user, *, chapters=None, adult_only=False):
    covers = {}
    if chapters is None:
        chapters = db.scalars(select(Chapter).order_by(Chapter.number))
    for chapter in chapters:
        covers.setdefault(chapter.series_id, chapter)
    query = visible_series(user)
    if adult_only:
        query = query.where(Series.adult.is_(True))
    return [series_json(request, row, covers.get(row.id))
            for row in db.scalars(query.order_by(Series.title))]


@app.get("/api/health")
def health():
    try:
        check_database()
    except Exception as error:
        # Name the failure type only; connection errors can mention hosts or settings.
        log.warning("Health check failed: %s", type(error).__name__)
        return JSONResponse({"status": "unavailable"}, status_code=503)
    return {"status": "ok"}


@app.get("/api/schedule")
def schedule(request: Request, response: Response, db: Session = Depends(session),
             user: User | None = Depends(optional_user)):
    parameters = request.query_params.multi_items()
    days = request.query_params.get("days", "7")
    if (len(parameters) > 1 or any(key != "days" for key, _ in parameters)
            or not re.fullmatch(r"[7-9]|[12][0-9]|30", days)):
        raise HTTPException(400, "Choose between 7 and 30 schedule days.")
    timezone = ZoneInfo("Asia/Ulaanbaatar")
    first = datetime.now(timezone).date()
    dates = {first + timedelta(days=index): [] for index in range(int(days))}
    last = next(reversed(dates))
    rows = db.scalars(select(ScheduledRelease)
                     .where(ScheduledRelease.release_date.between(first, last))
                     .order_by(ScheduledRelease.release_date, ScheduledRelease.id)).all()
    if rows:
        series = {row["id"]: row for row in series_list(request, db, user)}
        for row in rows:
            title = series.get(row.series_id)
            if title is None:
                continue
            dates[row.release_date].append({
                "id": row.id, "description": row.description,
                "series": {"id": title["id"], "title": title["title"],
                           "thumbnail": title["thumbnail"], "isAdult": title["isAdult"], "isAvailable": True},
            })
    response.headers["Cache-Control"] = "no-store"
    return {"from": first, "to": last, "timezone": timezone.key,
            "days": [{"date": date, "items": items} for date, items in dates.items()]}


@app.get("/api/series")
def series(request: Request, q: str = "", status: str = "", genre: str = "",
           db: Session = Depends(session), user: User | None = Depends(optional_user)):
    if genre and (genre != ADULT["slug"] or not sees_adult(user)):
        return []
    return [
        row for row in series_list(request, db, user, adult_only=bool(genre))
        if (not status or row["status"]["id"] == status)
        and q.strip().casefold() in row["title"].casefold()
    ]


@app.get("/api/curation/home")
def home(request: Request, db: Session = Depends(session), user: User | None = Depends(optional_user)):
    chapters = list(db.scalars(select(Chapter).order_by(Chapter.number)))
    layout = curate(db, series_list(request, db, user, chapters=chapters), chapters)
    if layout["display"]["manualLatest"]:
        access = ReaderAccess(db, user)
        newest = {}
        for chapter in sorted(chapters, key=lambda chapter: (chapter.published_at, chapter.number), reverse=True):
            newest.setdefault(chapter.series_id, chapter)
        for item in layout["sections"]["LATEST_CHAPTER"]:
            series = item["series"]
            # Keep the Home-only chapter field out of the shared catalog row.
            chapter = newest[series["id"]]
            item["series"] = {**series, "homeChapter": episode_json(request, chapter, access=access(chapter))}
    return layout


@app.get("/api/series/trending")
def trending():
    return {"period": "7d", "items": []}


@app.get("/api/comments/home")
def home_comments():
    return {"status": "success", "data": {"comments": [], "nextCursor": None}}


@app.get("/api/series-statuses")
def statuses():
    return list(STATUSES.values())


@app.get("/api/genres")
def genres(db: Session = Depends(session), user: User | None = Depends(optional_user)):
    if not sees_adult(user):
        return []
    count = len(db.scalars(select(Series.id).where(Series.adult.is_(True))).all())
    return [{**ADULT, "count": count}] if count else []


@app.get("/api/genres/{slug}/series")
def genre_series(request: Request, slug: str, sort: str = Query("popular", pattern="^(popular|latest)$"),
                 page: int = Query(1, ge=1), limit: int = Query(24, ge=1, le=100),
                 db: Session = Depends(session), user: User | None = Depends(optional_user)):
    if slug != ADULT["slug"] or not sees_adult(user):
        raise HTTPException(404, "Category not found.")
    chapters = list(db.scalars(select(Chapter).order_by(Chapter.number)))
    rows = series_list(request, db, user, chapters=chapters, adult_only=True)
    counts, newest = {}, {}
    for chapter in chapters:
        counts[chapter.series_id] = counts.get(chapter.series_id, 0) + 1
        newest[chapter.series_id] = max(newest.get(chapter.series_id, ""), chapter.published_at)
    if sort == "latest":
        rows.sort(key=lambda row: newest.get(row["id"], ""), reverse=True)
    else:
        rows.sort(key=lambda row: -counts.get(row["id"], 0))
    pages = math.ceil(len(rows) / limit)
    return {"genre": ADULT, "items": rows[(page - 1) * limit:page * limit], "page": page, "limit": limit,
            "total": len(rows), "totalPages": pages, "hasNextPage": page < pages}


@app.get("/api/series/{series_id}")
def detail(request: Request, series_id: UUID, db: Session = Depends(session),
           user: User | None = Depends(optional_user)):
    row = db.get(Series, str(series_id))
    if hidden(row, user):
        raise HTTPException(404, "Series not found.")
    chapters = chapters_for(db, row.id)
    return {**series_json(request, row, chapters[-1] if chapters else None),
            "_count": {"episodes": len(chapters)}}


@app.get("/api/episodes/latest")
def latest(request: Request, db: Session = Depends(session), user: User | None = Depends(optional_user)):
    # Chapter access is checked when a chapter opens; 18+ titles are left out here already.
    series_by_id = {row["id"]: row for row in series_list(request, db, user)}
    shown = visible_series(user).with_only_columns(Series.id)
    chapters = db.scalars(select(Chapter).where(Chapter.series_id.in_(shown))
                          .order_by(Chapter.published_at.desc()).limit(50))
    return [{**episode_json(request, chapter), "series": series_by_id[chapter.series_id]}
            for chapter in chapters]


@app.get("/api/episodes/series/{series_id}")
def episodes(request: Request, series_id: UUID, db: Session = Depends(session),
             user: User | None = Depends(optional_user)):
    row = db.get(Series, str(series_id))
    if row is not None and hidden(row, user):
        raise HTTPException(404, "Series not found.")
    access = ReaderAccess(db, user, str(series_id))
    return [episode_json(request, chapter, access=access(chapter))
            for chapter in chapters_for(db, str(series_id))]


@app.get("/api/episodes/series/{series_id}/reader/{number}")
def reader_number(request: Request, series_id: UUID, number: float, db: Session = Depends(session),
                  user: User | None = Depends(optional_user)):
    chapter = db.scalar(select(Chapter).where(Chapter.series_id == str(series_id), Chapter.number == number))
    if chapter is None or hidden(db.get(Series, chapter.series_id), user):
        raise HTTPException(404, "Chapter not found.")
    ReaderAccess(db, user, chapter.series_id).require(chapter)
    return episode_json(request, chapter, with_pages=True)


@app.get("/api/episodes/{chapter_id}")
def reader(request: Request, chapter_id: UUID, db: Session = Depends(session),
           user: User | None = Depends(optional_user)):
    chapter = db.get(Chapter, str(chapter_id))
    if chapter is None or hidden(db.get(Series, chapter.series_id), user):
        raise HTTPException(404, "Chapter not found.")
    ReaderAccess(db, user, chapter.series_id).require(chapter)
    return episode_json(request, chapter, with_pages=True)


@app.get("/api/media/{chapter_id}/{filename}", name="page_image")
def page_image(chapter_id: UUID, filename: str, db: Session = Depends(session)):
    if not re.fullmatch(r"(?:cover\.webp|(?:0|[1-9]\d{0,2})\.(?:jpg|png|webp))", filename):
        raise HTTPException(404, "Image not found.")
    image = MEDIA / str(chapter_id) / filename
    if db.get(Chapter, str(chapter_id)) is None or not image.is_file():
        raise HTTPException(404, "Image not found.")
    return FileResponse(image, headers={"Cache-Control": "private, max-age=86400"})


@app.get("/api/covers/{series_id}/{version}.webp", name="series_cover")
def series_cover(series_id: UUID, version: UUID, db: Session = Depends(session)):
    row = db.get(Series, str(series_id))
    image = MEDIA / "covers" / f"{version}.webp"
    if row is None or row.cover_version != str(version) or not image.is_file():
        raise HTTPException(404, "Cover not found.")
    return FileResponse(image, headers={"Cache-Control": "private, max-age=86400"})


def check_upload_size(request, limit):
    try:
        request_size = int(request.headers.get("content-length", "0"))
    except ValueError:
        request_size = 0
    if request_size <= 0:
        raise HTTPException(411, "Upload size is required.")
    if request_size > limit + 1024 * 1024:
        raise HTTPException(413, f"Upload exceeds {limit // (1024 * 1024)} MiB.")


def clean_series_title(value):
    if not isinstance(value, str) or not 1 <= len(value.strip()) <= 150:
        raise HTTPException(400, "Enter a manhwa title of up to 150 characters.")
    return value.strip()


class NewSeries(BaseModel):
    title: str
    description: str = ""
    adult: bool = False


@app.post("/api/admin/series", status_code=201, dependencies=[Depends(admin_user)])
def create_series(body: NewSeries, db: Session = Depends(session)):
    title = clean_series_title(body.title)
    if len(body.description) > 8000:
        raise HTTPException(400, "Enter an introduction of up to 8,000 characters.")
    begin_write(db)
    if series_by_title(db, title) is not None:
        raise HTTPException(409, "A manhwa already uses that title.")
    series_id = str(uuid4())
    db.add(Series(id=series_id, name_key=title.casefold(), title=title,
                  description=body.description.strip(), adult=body.adult))
    db.commit()
    return {"id": series_id}


@app.get("/api/admin/series/{series_id}", dependencies=[Depends(admin_user)])
def admin_series(request: Request, series_id: UUID, db: Session = Depends(session)):
    row = db.get(Series, str(series_id))
    if row is None:
        raise HTTPException(404, "Manhwa not found.")
    chapters = chapters_for(db, row.id)
    return {
        **series_json(request, row, chapters[-1] if chapters else None),
        "chapters": [episode_json(request, chapter) for chapter in chapters],
    }


@app.patch("/api/admin/series/{series_id}", status_code=204, dependencies=[Depends(admin_user)])
async def edit_series(request: Request, series_id: UUID):
    limit = 20 * 1024 * 1024
    check_upload_size(request, limit)
    async with request.form(max_files=1, max_fields=4, max_part_size=32768) as form:
        description = form.get("description")
        title = clean_series_title(form["title"]) if "title" in form else None
        cover = form.get("cover")
        status = form.get("status")
        adult = form.get("adult")
        if status is not None and (not isinstance(status, str) or status not in STATUSES):
            raise HTTPException(400, "Choose a valid publication status.")
        if adult is not None and adult not in ("true", "false"):
            raise HTTPException(400, "Choose whether the manhwa is 18+.")
        if not isinstance(description, str) or len(description) > 8000:
            raise HTTPException(400, "Enter an introduction of up to 8,000 characters.")
        if cover is not None and (not isinstance(cover, UploadFile) or not 0 < (cover.size or 0) <= limit):
            raise HTTPException(400, "Choose a cover image under 20 MiB.")
        try:
            updated = await run_in_threadpool(
                update_series, str(series_id), description.strip(), None if cover is None else cover.file,
                title=title, status=status, adult=None if adult is None else adult == "true",
            )
        except DuplicateSeries as error:
            raise HTTPException(409, "A manhwa already uses that title.") from error
        except (ValueError, OSError) as error:
            raise HTTPException(400, "The cover is unreadable or unsupported.") from error
        if not updated:
            raise HTTPException(404, "Series not found.")


@app.delete("/api/admin/chapters/{chapter_id}", status_code=204, dependencies=[Depends(admin_user)])
def delete_chapter(chapter_id: UUID, db: Session = Depends(session)):
    begin_write(db)
    chapter = db.get(Chapter, str(chapter_id))
    if chapter is None:
        raise HTTPException(404, "Chapter not found.")
    db.delete(chapter)
    db.commit()
    remove_media(MEDIA / str(chapter_id))


@app.delete("/api/admin/series/{series_id}", status_code=204, dependencies=[Depends(admin_user)])
def delete_series(series_id: UUID, db: Session = Depends(session)):
    begin_write(db)
    row = db.get(Series, str(series_id))
    if row is None:
        raise HTTPException(404, "Manhwa not found.")
    chapter_ids = list(db.scalars(select(Chapter.id).where(Chapter.series_id == row.id)))
    series_reels = select(Reel.id).where(Reel.series_id == row.id)
    reel_ids = list(db.scalars(series_reels))
    cover = row.cover_version
    db.execute(delete(ReelLike).where(ReelLike.reel_id.in_(series_reels)))
    db.execute(delete(ReelView).where(ReelView.reel_id.in_(series_reels)))
    db.execute(delete(Reel).where(Reel.series_id == row.id))
    db.execute(delete(Chapter).where(Chapter.series_id == row.id))
    remove_series_from_layout(db, row.id)
    db.delete(row)
    db.commit()
    for chapter_id in chapter_ids:
        remove_media(MEDIA / chapter_id)
    for reel_id in reel_ids:
        remove_media(MEDIA / "reels" / f"{reel_id}.mp4")
    if cover:
        remove_media(MEDIA / "covers" / f"{cover}.webp")


@app.post("/api/admin/chapters", status_code=201, dependencies=[Depends(admin_user)])
async def upload(request: Request):
    check_upload_size(request, MAX_BYTES)
    async with request.form(max_files=MAX_PAGES, max_fields=3, max_part_size=1024) as form:
        title = None
        series_id = None
        if "seriesId" in form:
            try:
                series_id = str(UUID(str(form["seriesId"])))
            except ValueError as error:
                raise HTTPException(400, "Choose a valid manhwa.") from error
        else:
            title = clean_series_title(form.get("seriesTitle"))
        chapter_title = str(form.get("chapterTitle", "")).strip()
        try:
            number = float(str(form.get("chapterNumber", "")))
        except ValueError:
            number = -1
        if len(chapter_title) > 150 or not math.isfinite(number) or not 0 <= number <= 100000:
            raise HTTPException(400, "Enter a valid chapter number and a title of up to 150 characters.")
        files = form.getlist("pages")
        if not all(isinstance(file, UploadFile) for file in files):
            raise HTTPException(400, "Choose chapter page images.")
        try:
            chapter_id = await run_in_threadpool(
                publish, title, number, chapter_title or f"Chapter {number:g}",
                [(file.filename or "", file.file) for file in files],
                series_id=series_id,
            )
        except MissingSeries as error:
            raise HTTPException(404, "Manhwa not found.") from error
        except DuplicateChapter as error:
            raise HTTPException(409, "That series already has this chapter number.") from error
        except ValueError as error:
            raise HTTPException(400, str(error)) from error
    return {"id": chapter_id}
