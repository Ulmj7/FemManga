"""Persist and validate the library's Home layout."""

from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import JSON, select
from sqlalchemy.orm import Mapped, Session, mapped_column

from auth import admin_user
from storage import Base, Series, engine

# MANHWA_RANK is the Rank tab's top three, not a Home row.
LIMITS = {"HERO": 8, "NEW_RELEASE": 10, "LATEST_CHAPTER": 10,
          "RECOMMENDED": 10, "COMPLETED": 10, "TOP_PICKS": 5, "MANHWA_RANK": 3}
router = APIRouter(prefix="/api/admin/home", dependencies=[Depends(admin_user)])


class HomeLayout(Base):
    __tablename__ = "home_layout"
    id: Mapped[int] = mapped_column(primary_key=True)
    settings: Mapped[dict] = mapped_column(JSON)


class Section(BaseModel):
    mode: Literal["auto", "manual", "hidden"] = "auto"
    seriesIds: list[UUID] = Field(default_factory=list, max_length=10)


class Announcement(BaseModel):
    seriesId: UUID
    text: str = Field(min_length=1, max_length=500)


class Layout(BaseModel):
    sections: dict[str, Section] = Field(default_factory=dict)
    continueReading: bool = True
    readerNotes: bool = True
    announcement: Announcement | None = None


def layout_for(db):
    row = db.get(HomeLayout, 1)
    settings = Layout.model_validate(row.settings) if row else Layout()
    for key in LIMITS:
        settings.sections.setdefault(key, Section())
    return settings


@router.get("")
def get_layout():
    with Session(engine) as db:
        return layout_for(db)


@router.put("")
def save_layout(settings: Layout):
    with Session(engine) as db:
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        available = set(db.scalars(select(Series.id)))
        for key, section in settings.sections.items():
            if key not in LIMITS:
                raise HTTPException(400, "Unknown Home section.")
            ids = [str(value) for value in section.seriesIds]
            if len(ids) > LIMITS[key] or len(ids) != len(set(ids)):
                raise HTTPException(400, f"Choose up to {LIMITS[key]} different titles.")
            if any(value not in available for value in ids):
                raise HTTPException(409, "A selected manhwa was deleted. Reload Home settings.")
        if settings.announcement:
            settings.announcement.text = settings.announcement.text.strip()
            if not settings.announcement.text or str(settings.announcement.seriesId) not in available:
                raise HTTPException(400, "Enter an announcement and choose a manhwa.")
        stored = settings.model_dump(mode="json")
        row = db.get(HomeLayout, 1)
        if row is None:
            db.add(HomeLayout(id=1, settings=stored))
        else:
            row.settings = stored
        db.commit()
        return layout_for(db)


def curate(db, rows, chapters):
    layout = layout_for(db)
    by_id = {row["id"]: row for row in rows}
    published = {}
    for chapter in chapters:
        # Rows hold only what this viewer may see, so 18+ chapters are skipped for children.
        if chapter.series_id not in by_id:
            continue
        times = published.setdefault(chapter.series_id, [])
        times.append(chapter.published_at)
    newest = sorted(published, key=lambda key: (min(published[key]), key), reverse=True)
    recent_updates = sorted(published, key=lambda key: (max(published[key]), key), reverse=True)
    picks = [key for key in by_id if key in published]
    defaults = {
        "HERO": recent_updates,
        "NEW_RELEASE": newest,
        "LATEST_CHAPTER": [],
        "RECOMMENDED": picks,
        "COMPLETED": [key for key in recent_updates if by_id[key]["status"]["isCompleted"]],
        "TOP_PICKS": sorted(picks, key=lambda key: -len(published[key])),
        "MANHWA_RANK": sorted(picks, key=lambda key: -len(published[key])),
    }
    sections = {}
    for key, default in defaults.items():
        view = layout.sections[key]
        ids = [str(value) for value in view.seriesIds] if view.mode == "manual" else default
        if view.mode == "hidden" and key in {"HERO", "TOP_PICKS", "MANHWA_RANK"}:
            ids = []
        if key == "LATEST_CHAPTER":
            ids = [value for value in ids if value in published]
        if key == "COMPLETED":
            ids = [value for value in ids if value in by_id and by_id[value]["status"]["isCompleted"]]
        items = [by_id[value] for value in ids if value in by_id][:LIMITS[key]]
        sections[key] = [{"position": index, "series": row} for index, row in enumerate(items)]
    announcement = layout.announcement
    return {
        "sections": sections,
        "display": {
            "hiddenSections": [key for key, section in layout.sections.items() if section.mode == "hidden"],
            "manualLatest": layout.sections["LATEST_CHAPTER"].mode == "manual",
            "continueReading": layout.continueReading,
            "readerNotes": layout.readerNotes,
            "announcement": (
                announcement.model_dump(mode="json")
                if announcement and str(announcement.seriesId) in by_id else None
            ),
        },
    }


def remove_series_from_layout(db, series_id):
    row = db.get(HomeLayout, 1)
    if row is None:
        return
    settings = layout_for(db)
    for section in settings.sections.values():
        section.seriesIds = [value for value in section.seriesIds if str(value) != series_id]
    if settings.announcement and str(settings.announcement.seriesId) == series_id:
        settings.announcement = None
    row.settings = settings.model_dump(mode="json")


HomeLayout.__table__.create(engine, checkfirst=True)
