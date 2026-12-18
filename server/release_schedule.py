"""Admin editing for the reader's release calendar."""

from datetime import date
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth import admin_user
from storage import ScheduledRelease, Series, engine

router = APIRouter(prefix="/api/admin/schedule", dependencies=[Depends(admin_user)])


class ReleaseInput(BaseModel):
    seriesId: UUID
    date: date
    description: str = Field(default="", max_length=300)


def release_json(row, title):
    return {"id": row.id, "seriesId": row.series_id, "seriesTitle": title,
            "date": row.release_date.isoformat(), "description": row.description}


@router.get("")
def list_releases():
    with Session(engine) as db:
        rows = db.execute(select(ScheduledRelease, Series.title).join(Series)
                          .order_by(ScheduledRelease.release_date, Series.title, ScheduledRelease.id))
        return [release_json(row, title) for row, title in rows]


def save_release(body: ReleaseInput, release_id: UUID | None):
    with Session(engine) as db:
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        series = db.get(Series, str(body.seriesId))
        if series is None:
            raise HTTPException(404, "Manhwa not found.")
        if release_id is None:
            row = ScheduledRelease(id=str(uuid4()))
            db.add(row)
        else:
            row = db.get(ScheduledRelease, str(release_id))
            if row is None:
                raise HTTPException(404, "Schedule entry not found.")
        row.series_id = series.id
        row.release_date = body.date
        row.description = body.description.strip()
        result = release_json(row, series.title)
        db.commit()
        return result


@router.post("", status_code=201)
def create_release(body: ReleaseInput):
    return save_release(body, None)


@router.put("/{release_id}")
def update_release(release_id: UUID, body: ReleaseInput):
    return save_release(body, release_id)


@router.delete("/{release_id}", status_code=204)
def delete_release(release_id: UUID):
    with Session(engine) as db:
        db.connection().exec_driver_sql("BEGIN IMMEDIATE")
        row = db.get(ScheduledRelease, str(release_id))
        if row is None:
            raise HTTPException(404, "Schedule entry not found.")
        db.delete(row)
        db.commit()
