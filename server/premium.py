"""Premium plans readers can request, and the Admin queue that turns paid requests into access."""

from datetime import timedelta
from typing import Literal
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import ForeignKey, func, select
from sqlalchemy.orm import Mapped, Session, mapped_column

from auth import admin_user, current_user
from reading_access import ReadingPass, add_pass
from storage import Base, User, begin_write, engine, iso_now

# The moon grows with the plan, and a whole year earns the sun ("сар" is both moon and month).
PLANS = {
    "crescent": ("Хавирган сар", 1, 5_000),
    "half-moon": ("Хагас сар", 3, 13_000),
    "full-moon": ("Тэргэл сар", 6, 25_000),
    "golden-sun": ("Алтан нар", 12, 45_000),
}

router = APIRouter(prefix="/api/premium")
admin_router = APIRouter(prefix="/api/admin/premium-orders", dependencies=[Depends(admin_user)])


class PremiumOrder(Base):
    """A reader's request to buy a plan; the price and length are copied so later price changes keep history."""

    __tablename__ = "premium_orders"

    id: Mapped[str] = mapped_column(primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    plan_id: Mapped[str]
    plan_name: Mapped[str]
    months: Mapped[int]
    price: Mapped[int]
    status: Mapped[str] = mapped_column(index=True)  # pending, approved, rejected or cancelled
    created_at: Mapped[str]
    decided_at: Mapped[str | None]
    decided_by: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    pass_id: Mapped[str | None] = mapped_column(ForeignKey("reading_passes.id", ondelete="SET NULL"))


Base.metadata.create_all(engine)


def plan_json(plan_id):
    name, months, price = PLANS[plan_id]
    return {"id": plan_id, "name": name, "months": months, "price": price, "currency": "MNT"}


def order_json(db, order, user=None):
    granted = db.get(ReadingPass, order.pass_id) if order.pass_id else None
    result = {"id": order.id, "planId": order.plan_id, "planName": order.plan_name,
              "months": order.months, "price": order.price, "status": order.status,
              "createdAt": order.created_at, "decidedAt": order.decided_at,
              "accessFrom": granted.starts_on.isoformat() if granted else None,
              "accessUntil": (granted.ends_on - timedelta(days=1)).isoformat() if granted else None}
    if user is not None:
        result["user"] = {"id": user.id, "name": user.name, "email": user.email}
    return result


@router.get("/plans")
def plans():
    return [plan_json(plan_id) for plan_id in PLANS]


@router.get("/orders")
def my_orders(user: User = Depends(current_user)):
    with Session(engine) as db:
        rows = db.scalars(select(PremiumOrder).where(PremiumOrder.user_id == user.id)
                          .order_by(PremiumOrder.created_at.desc(), PremiumOrder.id).limit(20))
        return [order_json(db, row) for row in rows]


class OrderInput(BaseModel):
    planId: str = Field(max_length=40)


@router.post("/orders", status_code=201)
def request_plan(body: OrderInput, user: User = Depends(current_user)):
    if body.planId not in PLANS:
        raise HTTPException(404, "Ийм багц олдсонгүй.")
    if user.role == "ADMIN":
        raise HTTPException(409, "Админ бүх бүлгийг худалдан авалтгүйгээр уншина.")
    name, months, price = PLANS[body.planId]
    with Session(engine) as db:
        begin_write(db)
        if db.scalar(select(PremiumOrder.id).where(PremiumOrder.user_id == user.id,
                                                   PremiumOrder.status == "pending").limit(1)):
            raise HTTPException(409, "Таны өмнөх хүсэлт хүлээгдэж байна. Түүнийг цуцалсны дараа шинээр сонгоно уу.")
        order = PremiumOrder(id=str(uuid4()), user_id=user.id, plan_id=body.planId, plan_name=name,
                             months=months, price=price, status="pending", created_at=iso_now())
        db.add(order)
        db.flush()
        result = order_json(db, order)
        db.commit()
        return result


@router.delete("/orders/{order_id}", status_code=204)
def cancel_request(order_id: UUID, user: User = Depends(current_user)):
    with Session(engine) as db:
        begin_write(db)
        order = db.get(PremiumOrder, str(order_id))
        if order is None or order.user_id != user.id:
            raise HTTPException(404, "Хүсэлт олдсонгүй.")
        if order.status != "pending":
            raise HTTPException(409, "Энэ хүсэлтийг аль хэдийн шийдвэрлэсэн байна.")
        order.status, order.decided_at = "cancelled", iso_now()
        db.commit()


@admin_router.get("")
def list_orders(status: Literal["pending", "all"] = "pending"):
    with Session(engine) as db:
        query = select(PremiumOrder, User).join(User, User.id == PremiumOrder.user_id)
        if status == "pending":
            query = query.where(PremiumOrder.status == "pending").order_by(PremiumOrder.created_at, PremiumOrder.id)
        else:
            query = query.order_by(PremiumOrder.created_at.desc(), PremiumOrder.id).limit(200)
        pending = db.scalar(select(func.count()).select_from(PremiumOrder)
                            .where(PremiumOrder.status == "pending"))
        return {"pendingCount": pending,
                "orders": [order_json(db, order, user) for order, user in db.execute(query)]}


def pending_order(db, order_id):
    order = db.get(PremiumOrder, str(order_id))
    if order is None:
        raise HTTPException(404, "Purchase request not found.")
    if order.status != "pending":
        raise HTTPException(409, f"This request is already {order.status}.")
    return order


class Approval(BaseModel):
    startMonth: str = Field(pattern=r"^\d{4}-(0[1-9]|1[0-2])$")


@admin_router.post("/{order_id}/approve")
def approve(order_id: UUID, body: Approval, admin: User = Depends(admin_user)):
    with Session(engine) as db:
        begin_write(db)
        order = pending_order(db, order_id)
        granted = add_pass(db, order.user_id, body.startMonth, order.months, admin.id)
        order.status, order.decided_at, order.decided_by, order.pass_id = "approved", iso_now(), admin.id, granted.id
        db.flush()
        result = order_json(db, order, db.get(User, order.user_id))
        db.commit()
        return result


@admin_router.post("/{order_id}/reject")
def reject(order_id: UUID, admin: User = Depends(admin_user)):
    with Session(engine) as db:
        begin_write(db)
        order = pending_order(db, order_id)
        order.status, order.decided_at, order.decided_by = "rejected", iso_now(), admin.id
        db.flush()
        result = order_json(db, order, db.get(User, order.user_id))
        db.commit()
        return result
