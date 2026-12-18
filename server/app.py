import math
import re
from uuid import UUID

from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy import select
from sqlalchemy.orm import Session
from starlette.datastructures import UploadFile
from starlette.concurrency import run_in_threadpool

from auth import admin_user, router as auth_router
from extras import router as extras_router
from storage import MEDIA, MAX_BYTES, MAX_PAGES, Chapter, DuplicateChapter, Series, engine, publish, update_series

app = FastAPI(title="Novelle LAN")
app.include_router(auth_router)
app.include_router(extras_router)

STATUS = {"id": "ongoing", "name": "Ongoing", "color": "#777777",
          "sortOrder": 0, "isDefault": True, "isCompleted": False}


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
    return {"id": row.id, "title": row.title, "status": STATUS, "genres": [],
            "description": row.description, "thumbnail": thumbnail, "chatEnabled": False}


def episode_json(request, chapter, with_pages=False):
    result = {"id": chapter.id, "seriesId": chapter.series_id, "number": chapter.number,
              "title": chapter.title, "status": "PUBLISHED", "hasAccess": True,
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


def series_list(request, db):
    covers = {}
    for chapter in db.scalars(select(Chapter).order_by(Chapter.number)):
        covers.setdefault(chapter.series_id, chapter)
    return [series_json(request, row, covers.get(row.id))
            for row in db.scalars(select(Series).order_by(Series.title))]


@app.get("/api/health")
def health():
    return {"status": "ok"}


@app.get("/api/series")
def series(request: Request, q: str = "", status: str = "", genre: str = "",
           db: Session = Depends(session)):
    if (status and status != STATUS["id"]) or genre:
        return []
    return [row for row in series_list(request, db) if q.strip().casefold() in row["title"].casefold()]


@app.get("/api/curation/home")
def home(request: Request, db: Session = Depends(session)):
    return {"sections": {"HERO": [
        {"position": index, "series": row}
        for index, row in enumerate(series_list(request, db)[:8])
    ]}}


@app.get("/api/series/trending")
def trending():
    return {"period": "7d", "items": []}


@app.get("/api/comments/home")
def home_comments():
    return {"status": "success", "data": {"comments": [], "nextCursor": None}}


@app.get("/api/series-statuses")
def statuses():
    return [STATUS]


@app.get("/api/genres")
def genres():
    return []


@app.get("/api/series/{series_id}")
def detail(request: Request, series_id: UUID, db: Session = Depends(session)):
    row = db.get(Series, str(series_id))
    if row is None:
        raise HTTPException(404, "Series not found.")
    chapters = chapters_for(db, row.id)
    return {**series_json(request, row, chapters[-1] if chapters else None),
            "_count": {"episodes": len(chapters)}}


@app.get("/api/episodes/latest")
def latest(request: Request, db: Session = Depends(session)):
    series_by_id = {row["id"]: row for row in series_list(request, db)}
    chapters = db.scalars(select(Chapter).order_by(Chapter.published_at.desc()).limit(50))
    return [{**episode_json(request, chapter), "series": series_by_id[chapter.series_id]}
            for chapter in chapters]


@app.get("/api/episodes/series/{series_id}")
def episodes(request: Request, series_id: UUID, db: Session = Depends(session)):
    return [episode_json(request, chapter) for chapter in chapters_for(db, str(series_id))]


@app.get("/api/episodes/series/{series_id}/reader/{number}")
def reader_number(request: Request, series_id: UUID, number: float, db: Session = Depends(session)):
    chapter = db.scalar(select(Chapter).where(Chapter.series_id == str(series_id), Chapter.number == number))
    if chapter is None:
        raise HTTPException(404, "Chapter not found.")
    return episode_json(request, chapter, with_pages=True)


@app.get("/api/episodes/{chapter_id}")
def reader(request: Request, chapter_id: UUID, db: Session = Depends(session)):
    chapter = db.get(Chapter, str(chapter_id))
    if chapter is None:
        raise HTTPException(404, "Chapter not found.")
    return episode_json(request, chapter, with_pages=True)


@app.get("/api/media/{chapter_id}/{filename}", name="page_image")
def page_image(chapter_id: UUID, filename: str, db: Session = Depends(session)):
    if not re.fullmatch(r"(?:cover\.webp|[1-9]\d{0,2}\.(?:jpg|png|webp))", filename):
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


@app.patch("/api/admin/series/{series_id}", status_code=204, dependencies=[Depends(admin_user)])
async def edit_series(request: Request, series_id: UUID):
    limit = 20 * 1024 * 1024
    check_upload_size(request, limit)
    async with request.form(max_files=1, max_fields=1, max_part_size=32768) as form:
        description = form.get("description")
        cover = form.get("cover")
        if not isinstance(description, str) or len(description) > 8000:
            raise HTTPException(400, "Enter an introduction of up to 8,000 characters.")
        if cover is not None and (not isinstance(cover, UploadFile) or not 0 < (cover.size or 0) <= limit):
            raise HTTPException(400, "Choose a cover image under 20 MiB.")
        try:
            updated = await run_in_threadpool(
                update_series, str(series_id), description.strip(), None if cover is None else cover.file,
            )
        except (ValueError, OSError) as error:
            raise HTTPException(400, "The cover is unreadable or unsupported.") from error
        if not updated:
            raise HTTPException(404, "Series not found.")


@app.post("/api/admin/chapters", status_code=201, dependencies=[Depends(admin_user)])
async def upload(request: Request):
    check_upload_size(request, MAX_BYTES)
    async with request.form(max_files=MAX_PAGES, max_fields=3, max_part_size=1024) as form:
        title = str(form.get("seriesTitle", "")).strip()
        chapter_title = str(form.get("chapterTitle", "")).strip()
        try:
            number = float(str(form.get("chapterNumber", "")))
        except ValueError:
            number = -1
        if not title or len(title) > 150 or len(chapter_title) > 150 or not math.isfinite(number) or not 0 <= number <= 100000:
            raise HTTPException(400, "Enter a series title and a valid chapter number.")
        files = form.getlist("pages")
        if not all(isinstance(file, UploadFile) for file in files):
            raise HTTPException(400, "Choose chapter page images.")
        try:
            chapter_id = await run_in_threadpool(
                publish, title, number, chapter_title or f"Chapter {number:g}",
                [(file.filename or "", file.file) for file in files],
            )
        except DuplicateChapter as error:
            raise HTTPException(409, "That series already has this chapter number.") from error
        except ValueError as error:
            raise HTTPException(400, str(error)) from error
    return {"id": chapter_id}
