"""Build a small legacy SQLite library through the real API, for the PostgreSQL import tests.

    python make_test_library.py DIRECTORY

Creates DIRECTORY/library (NOVELLE_DATA_DIR with media) and DIRECTORY/snapshot.sqlite3, a standalone
copy made with SQLite's backup API. Every account and title is synthetic. Always uses SQLite.
"""

import os
import sqlite3
import sys
from datetime import date
from io import BytesIO
from pathlib import Path
from uuid import uuid4

root = Path(sys.argv[1]).resolve()
os.environ["NOVELLE_DATA_DIR"] = str(root / "library")
for setting in [name for name in os.environ if name.startswith("NOVELLE_DB_")]:
    del os.environ[setting]

from fastapi.testclient import TestClient  # noqa: E402
from PIL import Image  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app import app  # noqa: E402
from auth import new_user  # noqa: E402
from extras import EffectPrice, Reel  # noqa: E402
from reading_access import add_months, today  # noqa: E402
from storage import MEDIA, engine, iso_now, publish, update_series  # noqa: E402


def png(color, size=(24, 48)):
    output = BytesIO()
    Image.new("RGB", size, color).save(output, "PNG")
    output.seek(0)
    return output


def ok(response, status=200):
    if response.status_code != status:
        raise SystemExit(f"{response.request.method} {response.request.url.path}: "
                         f"{response.status_code} {response.text[:200]}")
    return response.json() if response.content else None


with Session(engine) as db:
    db.add(new_user("admin@example.test", "Админ Батаа", "Admin-example-123!", "ADMIN"))
    db.commit()

client = TestClient(app)
auth = "/api/auth/mobile"
admin = {"Authorization": "Bearer " + ok(client.post(f"{auth}/signin", json={
    "email": "admin@example.test", "password": "Admin-example-123!"}))["accessToken"]}
reader_reply = ok(client.post(f"{auth}/signup", json={
    "email": "reader@example.test", "name": "Өнөржаргал Ганзориг", "password": "Reader-example-123!"}), 201)
reader = {"Authorization": "Bearer " + reader_reply["accessToken"]}
reader_id = reader_reply["user"]["id"]
zoe = ok(client.post(f"{auth}/signup", json={
    "email": "zoe@example.test", "name": "Zoë 100%_real", "password": "Zoe-example-12345!"}), 201)
# A rotated refresh token leaves one current login and removes the old one.
zoe = ok(client.post(f"{auth}/refresh", json={"refreshToken": zoe["refreshToken"]}))

publish("Ёлка Saga", 1, "Эхлэл", [("1.png", png("red")), ("2.png", png("blue"))])
publish("Ёлка Saga", 1.5, "Хагас бүлэг", [("1.png", png("green"))])
publish("apple tales", 2, "Two", [("01.png", png("white"))])
titles = {row["title"]: row["id"] for row in ok(client.get("/api/series", headers=admin))}
saga = titles["Ёлка Saga"]
update_series(saga, "Тайлбар: 100% \\ _шинэ_", png("purple", (480, 720)), status="completed", adult=True)

ok(client.post("/api/admin/schedule", headers=admin, json={
    "seriesId": saga, "date": "2027-01-15", "description": "Шинэ бүлэг"}), 201)
ok(client.put("/api/admin/home", headers=admin, json={
    "sections": {"HERO": {"mode": "manual", "seriesIds": [saga, titles["apple tales"]]},
                 "COMPLETED": {"mode": "hidden", "seriesIds": []}},
    "announcement": {"seriesId": saga, "text": "Шинэ улирал эхэллээ!"}}))

this_month = today().replace(day=1)
order = ok(client.post("/api/premium/orders", headers=reader, json={"planId": "full-moon"}), 201)
ok(client.post(f"/api/admin/premium-orders/{order['id']}/approve", headers=admin,
               json={"startMonth": this_month.strftime("%Y-%m")}))
rejected = ok(client.post("/api/premium/orders", headers={"Authorization": "Bearer " + zoe["accessToken"]},
                          json={"planId": "crescent"}), 201)
ok(client.post(f"/api/admin/premium-orders/{rejected['id']}/reject", headers=admin))
ok(client.post(f"/api/admin/users/{reader_id}/passes", headers=admin, json={
    "startMonth": add_months(this_month, 7).strftime("%Y-%m"), "months": 2}), 201)
ok(client.put(f"/api/admin/users/{reader_id}/adult", headers=admin, json={"adult": True}))

reel_id = str(uuid4())
with Session(engine) as db:
    db.add(Reel(id=reel_id, series_id=saga, description="Трейлер", published_at=iso_now(),
                visible=True, duration=4.5, width=720, height=1280))
    db.add(EffectPrice(id="effect.samurai-fight", price=750))
    db.commit()
(MEDIA / "reels").mkdir(exist_ok=True)
(MEDIA / "reels" / f"{reel_id}.mp4").write_bytes(b"\x00\x00\x00\x18ftypisom" + bytes(64))
ok(client.put(f"/api/short-videos/{reel_id}/like", headers=reader))
ok(client.post(f"/api/short-videos/{reel_id}/views", headers=reader, json={"watchedMs": 5000}))

snapshot = root / "snapshot.sqlite3"
with sqlite3.connect(root / "library" / "novelle.sqlite3") as source, sqlite3.connect(snapshot) as target:
    source.backup(target)
engine.dispose()
print(f"built {snapshot} on {date.today().isoformat()}")
