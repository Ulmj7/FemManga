"""Monthly reading passes: who may read past each manhwa's free chapters."""

from datetime import date, datetime, timedelta
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import CheckConstraint, ForeignKey, func, or_, select
from sqlalchemy.orm import Mapped, Session, mapped_column

from auth import admin_user, current_user, sees_adult, serialize
from storage import Base, Chapter, User, begin_write, engine, iso_now

FREE_CHAPTERS = 3
MAX_MONTHS = 120
TIMEZONE = ZoneInfo("Asia/Ulaanbaatar")
LOCKED_MESSAGE = ("Энэ бүлгийг уншихын тулд унших эрх хэрэгтэй. "
                  f"Манхва бүрийн эхний {FREE_CHAPTERS} бүлэг үнэгүй.")

admin_router = APIRouter(prefix="/api/admin/users", dependencies=[Depends(admin_user)])
reader_router = APIRouter(prefix="/api/user")


class ReadingPass(Base):
    """Access for whole calendar months, from starts_on up to (not including) ends_on."""

    __tablename__ = "reading_passes"

    id: Mapped[str] = mapped_column(primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    starts_on: Mapped[date]
    ends_on: Mapped[date]
    months: Mapped[int]
    granted_by: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    created_at: Mapped[str]


class AdultVerificationRequest(Base):
    __tablename__ = "adult_verification_requests"
    __table_args__ = (
        CheckConstraint("status IN ('pending', 'approved', 'declined')",
                        name="adult_verification_requests_status_check"),
    )

    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    id: Mapped[str] = mapped_column(unique=True)
    status: Mapped[str]
    requested_at: Mapped[str]



def today():
    return datetime.now(TIMEZONE).date()


def add_months(first_day, months):
    index = first_day.year * 12 + first_day.month - 1 + months
    return date(index // 12, index % 12 + 1, 1)


def has_pass(db, user_id, on=None):
    on = on or today()
    return db.scalar(select(ReadingPass.id).where(
        ReadingPass.user_id == user_id, ReadingPass.starts_on <= on, ReadingPass.ends_on > on,
    ).limit(1)) is not None


def free_chapter_ids(db, series_id=None):
    """The lowest-numbered chapters of each series, which everyone may read."""
    rank = func.row_number().over(partition_by=Chapter.series_id,
                                  order_by=(Chapter.number, Chapter.id)).label("rank")
    ranked = select(Chapter.id, rank)
    if series_id is not None:
        ranked = ranked.where(Chapter.series_id == series_id)
    ranked = ranked.subquery()
    return set(db.scalars(select(ranked.c.id).where(ranked.c.rank <= FREE_CHAPTERS)))


class ReaderAccess:
    """Answers whether one reader may open a chapter, loading the free list only when needed."""

    def __init__(self, db, user, series_id=None):
        self.everything = user is not None and (user.role == "ADMIN" or has_pass(db, user.id))
        self._db, self._series_id, self._free = db, series_id, None

    def __call__(self, chapter):
        if self.everything:
            return True
        if self._free is None:
            self._free = free_chapter_ids(self._db, self._series_id)
        return chapter.id in self._free

    def require(self, chapter):
        if not self(chapter):
            raise HTTPException(403, LOCKED_MESSAGE)


def summary(passes, on):
    """The continuous access that includes `on`, otherwise the next one that is booked."""
    merged = []
    for start, end in sorted((row.starts_on, row.ends_on) for row in passes):
        if merged and start <= merged[-1][1]:
            merged[-1][1] = max(merged[-1][1], end)
        else:
            merged.append([start, end])
    for start, end in merged:
        if end > on:
            return {"status": "active" if start <= on else "scheduled",
                    "from": start.isoformat(), "until": (end - timedelta(days=1)).isoformat(),
                    "daysLeft": (end - on).days if start <= on else None}
    return {"status": "none", "from": None, "until": None, "daysLeft": None}


def pass_json(row, on):
    return {"id": row.id, "startMonth": row.starts_on.strftime("%Y-%m"), "months": row.months,
            "from": row.starts_on.isoformat(), "until": (row.ends_on - timedelta(days=1)).isoformat(),
            "status": "expired" if row.ends_on <= on else "active" if row.starts_on <= on else "scheduled",
            "createdAt": row.created_at}


def user_json(user, passes, on, request):
    result = {**serialize(user), "access": summary(passes, on)}
    if request is not None:
        result["adultRequest"] = {"id": request.id, "status": request.status,
                                  "requestedAt": request.requested_at}
    return result


def passes_by_user(db, user_ids):
    rows = {user_id: [] for user_id in user_ids}
    if user_ids:
        for row in db.scalars(select(ReadingPass).where(ReadingPass.user_id.in_(user_ids))):
            rows[row.user_id].append(row)
    return rows


@admin_router.get("")
def list_users(q: str = Query("", max_length=100), offset: int = Query(0, ge=0),
               limit: int = Query(50, ge=1, le=100), pendingAdult: bool = False):
    query = select(User, AdultVerificationRequest).outerjoin(
        AdultVerificationRequest, AdultVerificationRequest.user_id == User.id)
    term = q.strip().casefold()
    if term:
        pattern = "%" + term.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        query = query.where(or_(User.name_key.like(pattern, escape="\\"),
                                User.email.like(pattern, escape="\\")))
    if pendingAdult:
        query = query.where(AdultVerificationRequest.status == "pending")
        query = query.order_by(AdultVerificationRequest.requested_at)
    with Session(engine) as db:
        total = db.scalar(select(func.count()).select_from(query.subquery()))
        users = db.execute(query.order_by(User.created_at.desc(), User.id).offset(offset).limit(limit)).all()
        passes = passes_by_user(db, [user.id for user, _ in users])
        on = today()
        return {"total": total,
                "users": [user_json(user, passes[user.id], on, request) for user, request in users]}


def user_detail(db, user_id):
    user = db.get(User, str(user_id))
    if user is None:
        raise HTTPException(404, "User not found.")
    passes = passes_by_user(db, [user.id])[user.id]
    on = today()
    request = db.get(AdultVerificationRequest, user.id)
    return {**user_json(user, passes, on, request),
            "passes": [pass_json(row, on) for row in sorted(passes, key=lambda row: row.starts_on, reverse=True)]}


@admin_router.get("/{user_id}")
def read_user(user_id: UUID):
    with Session(engine) as db:
        return user_detail(db, user_id)


class PassInput(BaseModel):
    startMonth: str = Field(pattern=r"^\d{4}-(0[1-9]|1[0-2])$")
    months: int = Field(strict=True, ge=1, le=MAX_MONTHS)


def add_pass(db, user_id, start_month, months, granted_by):
    """Book whole months for a user inside the caller's write transaction."""
    starts_on = date.fromisoformat(start_month + "-01")
    if starts_on < today().replace(day=1):
        raise HTTPException(400, "Choose this month or a later starting month.")
    ends_on = add_months(starts_on, months)
    if db.get(User, str(user_id)) is None:
        raise HTTPException(404, "User not found.")
    overlap = db.scalar(select(ReadingPass).where(
        ReadingPass.user_id == str(user_id),
        ReadingPass.starts_on < ends_on, ReadingPass.ends_on > starts_on,
    ).order_by(ReadingPass.starts_on).limit(1))
    if overlap is not None:
        last = (overlap.ends_on - timedelta(days=1)).strftime("%Y-%m")
        raise HTTPException(409, f"This user already has access from {overlap.starts_on:%Y-%m} "
                                 f"to {last}. Choose months outside that period.")
    row = ReadingPass(id=str(uuid4()), user_id=str(user_id), starts_on=starts_on, ends_on=ends_on,
                      months=months, granted_by=granted_by, created_at=iso_now())
    db.add(row)
    db.flush()
    return row


@admin_router.post("/{user_id}/passes", status_code=201)
def grant_pass(user_id: UUID, body: PassInput, admin: User = Depends(admin_user)):
    with Session(engine) as db:
        begin_write(db)
        add_pass(db, user_id, body.startMonth, body.months, admin.id)
        db.commit()
        return user_detail(db, user_id)


class AdultInput(BaseModel):
    adult: bool = Field(strict=True)
    requestId: UUID | None = None


@admin_router.put("/{user_id}/adult")
def set_adult(user_id: UUID, body: AdultInput):
    """Only Admin decides who is an adult; readers cannot approve themselves."""
    with Session(engine) as db:
        begin_write(db)
        user = db.get(User, str(user_id))
        if user is None:
            raise HTTPException(404, "User not found.")
        if user.role == "ADMIN":
            raise HTTPException(400, "Administrators always see 18+ manhwa.")
        request = db.get(AdultVerificationRequest, user.id)
        if body.requestId is not None and (
            request is None or request.id != str(body.requestId) or request.status != "pending"
        ):
            raise HTTPException(409, "This request changed. Refresh to see the latest status.")
        user.adult = body.adult
        if request is not None:
            if body.adult:
                request.status = "approved"
            elif request.status == "pending":
                request.status = "declined"
            elif request.status == "approved":
                db.delete(request)
        db.commit()
        return user_detail(db, user_id)


@admin_router.delete("/{user_id}/passes/{pass_id}", status_code=204)
def revoke_pass(user_id: UUID, pass_id: UUID):
    with Session(engine) as db:
        begin_write(db)
        row = db.get(ReadingPass, str(pass_id))
        if row is None or row.user_id != str(user_id):
            raise HTTPException(404, "Access period not found.")
        db.delete(row)
        db.commit()


@reader_router.get("/reading-access")
def my_reading_access(user: User = Depends(current_user)):
    with Session(engine) as db:
        return reading_access_json(db, user)


def reading_access_json(db, user):
    if user.role == "ADMIN":
        return {"status": "unlimited", "from": None, "until": None, "daysLeft": None,
                "freeChapters": FREE_CHAPTERS, "adult": True, "adultVerification": "approved"}
    passes = passes_by_user(db, [user.id])[user.id]
    request = db.get(AdultVerificationRequest, user.id)
    if user.adult:
        status = "approved"
    elif request is not None and request.status in ("pending", "declined"):
        status = request.status
    else:
        status = "none"
    return {**summary(passes, today()), "freeChapters": FREE_CHAPTERS,
            "adult": sees_adult(user), "adultVerification": status}


@reader_router.post("/adult-verification")
def request_adult_verification(user: User = Depends(current_user)):
    with Session(engine) as db:
        begin_write(db)
        reader = db.get(User, user.id)
        if reader is None:
            raise HTTPException(404, "User not found.")
        if not sees_adult(reader):
            request = db.get(AdultVerificationRequest, reader.id)
            if request is None:
                request = AdultVerificationRequest(user_id=reader.id)
                db.add(request)
            if request.status != "pending":
                request.id = str(uuid4())
                request.status = "pending"
                request.requested_at = iso_now()
        result = reading_access_json(db, reader)
        db.commit()
        return result
