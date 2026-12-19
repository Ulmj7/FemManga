"""Exercise every LAN API endpoint against a disposable SQLite library."""

import asyncio
from datetime import date, timedelta
from io import BytesIO
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
from uuid import uuid4

from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy.orm import Session

sandbox = TemporaryDirectory()
os.environ["NOVELLE_DATA_DIR"] = sandbox.name

from app import app
from auth import new_user
from extras import Price, publish_price
from reading_access import LOCKED_MESSAGE, add_months, today
from storage import MEDIA, engine

successful_routes = set()


@app.middleware("http")
async def record_success(request, call_next):
    response = await call_next(request)
    route = request.scope.get("route")
    if route is not None and 200 <= response.status_code < 300:
        successful_routes.add((request.method, route.path))
    return response


def image(color, image_format="PNG"):
    output = BytesIO()
    Image.new("RGB", (24, 48), color).save(output, image_format)
    return output.getvalue()


class LanApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        successful_routes.clear()

    @classmethod
    def tearDownClass(cls):
        paths = app.openapi()["paths"]
        expected = {
            (method.upper(), path)
            for path, operations in paths.items()
            for method in operations
        }
        if missing := expected - successful_routes:
            raise AssertionError(f"API routes without a successful request: {sorted(missing)}")
        print(f"Successful requests exercised all {len(expected)} API routes.")

    def test_authentication_lifecycle(self):
        info = {
            "email": "session@example.test",
            "password": "Session-example-123!",
            "name": "Session Reader",
        }
        auth = "/api/auth/mobile"
        with TestClient(app) as client:
            self.assertEqual(client.get(f"{auth}/me").status_code, 401)
            self.assertEqual(client.post(f"{auth}/signup", json={**info, "password": "short"}).status_code, 400)
            created = client.post(f"{auth}/signup", json=info)
            self.assertEqual(created.status_code, 201)
            self.assertEqual(client.post(f"{auth}/signup", json=info).status_code, 409)
            self.assertEqual(client.post(f"{auth}/signin", json={**info, "password": "wrong"}).status_code, 401)
            signed_in = client.post(f"{auth}/signin", json=info)
            self.assertEqual(signed_in.status_code, 200)
            state = signed_in.json()
            first_headers = {"Authorization": f"Bearer {state['accessToken']}"}
            self.assertEqual(client.get(f"{auth}/me", headers=first_headers).json(), state["user"])

            previous_refresh = {"refreshToken": state["refreshToken"]}
            rotated = client.post(f"{auth}/refresh", json=previous_refresh)
            self.assertEqual(rotated.status_code, 200)
            self.assertNotEqual(rotated.json()["accessToken"], state["accessToken"])
            self.assertNotEqual(rotated.json()["refreshToken"], state["refreshToken"])
            self.assertEqual(client.get(f"{auth}/me", headers=first_headers).status_code, 401)
            self.assertEqual(client.post(f"{auth}/refresh", json=previous_refresh).status_code, 401)
            renewed = rotated.json()
            renewed_headers = {"Authorization": f"Bearer {renewed['accessToken']}"}
            self.assertEqual(client.get(f"{auth}/me", headers=renewed_headers).json(), state["user"])
            current_refresh = {"refreshToken": renewed["refreshToken"]}
            self.assertEqual(client.post(f"{auth}/logout", json=current_refresh).status_code, 204)
            self.assertEqual(client.get(f"{auth}/me", headers=renewed_headers).status_code, 401)
            self.assertEqual(client.post(f"{auth}/refresh", json=current_refresh).status_code, 401)

    def test_reel_visibility_playback_and_profile_effect_prices(self):
        video = Path(sandbox.name) / "fixture.mp4"
        subprocess.run([
            "ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i",
            "color=c=blue:s=64x112:d=0.5", "-an", "-c:v", "libx264",
            "-pix_fmt", "yuv420p", str(video),
        ], check=True, timeout=15)
        with TestClient(app) as client:
            credentials = {"email": "media-admin@example.test", "password": "Media-example-123!"}
            with Session(engine) as db:
                db.add(new_user(credentials["email"], "Media Test", credentials["password"], "ADMIN"))
                db.commit()
            admin = client.post("/api/auth/mobile/signin", json=credentials).json()
            admin_headers = {"Authorization": f"Bearer {admin['accessToken']}"}
            reader = client.post("/api/auth/mobile/signup", json={
                "email": "media-reader@example.test", "password": "Reader-example-123!", "name": "Reader",
            }).json()
            reader_headers = {"Authorization": f"Bearer {reader['accessToken']}"}
            chapter = client.post(
                "/api/admin/chapters", data={"seriesTitle": "Reel test series", "chapterNumber": "1"},
                files={"pages": ("1.png", image("blue"))}, headers=admin_headers,
            )
            self.assertEqual(chapter.status_code, 201, chapter.text)
            series, = client.get("/api/series", params={"q": "Reel test series"}).json()
            fields = {"seriesId": series["id"], "description": "A usable reel"}
            clip = {"video": ("reel.mp4", video.read_bytes())}
            self.assertEqual(client.post("/api/admin/reels", data=fields, files=clip,
                                         headers=reader_headers).status_code, 403)
            self.assertEqual(client.post("/api/admin/reels", data=fields,
                                         files={"video": ("invalid.mp4", b"invalid")},
                                         headers=admin_headers).status_code, 400)
            uploaded = client.post("/api/admin/reels", data=fields, files=clip, headers=admin_headers)
            self.assertEqual(uploaded.status_code, 201, uploaded.text)
            reel_id = uploaded.json()["id"]
            feed, = client.get("/api/short-videos/feed").json()["data"]["videos"]
            self.assertEqual(feed["id"], reel_id)
            public = f"/api/short-videos/{reel_id}"
            self.assertEqual(client.get(public).json()["data"], feed)
            sample = client.get(feed["playbackUrl"], headers={"Range": "bytes=0-15"})
            self.assertEqual(sample.status_code, 206)
            self.assertEqual(sample.content[4:8], b"ftyp")

            liked = client.put(f"{public}/like", headers=reader_headers).json()["data"]
            self.assertEqual(liked["likeCount"], 1)
            self.assertTrue(client.get(public, headers=reader_headers).json()["data"]["hasLiked"])
            self.assertEqual(client.put(f"{public}/like", headers=reader_headers).json()["data"], liked)
            self.assertEqual(client.delete(f"{public}/like", headers=reader_headers).json()["data"]["likeCount"], 0)
            for expected in (True, False):
                view = client.post(f"{public}/views", json={"watchedMs": 1000}, headers=reader_headers)
                self.assertEqual(view.json()["data"]["counted"], expected)
                self.assertEqual(view.json()["data"]["viewCount"], 1)

            admin_path = f"/api/admin/reels/{reel_id}"
            self.assertEqual(client.patch(admin_path, json={"visible": False},
                                          headers=reader_headers).status_code, 403)
            self.assertEqual(client.patch(admin_path, json={"visible": False},
                                          headers=admin_headers).status_code, 204)
            self.assertEqual(client.get("/api/short-videos/feed").json()["data"]["videos"], [])
            self.assertEqual(client.get(public).status_code, 404)
            self.assertEqual(client.get(feed["playbackUrl"]).status_code, 404)
            reels, = client.get("/api/admin/reels", headers=admin_headers).json()
            self.assertFalse(reels["visible"])
            self.assertEqual(client.patch(admin_path, json={"visible": True},
                                          headers=admin_headers).status_code, 204)
            self.assertEqual(client.get(public).status_code, 200)

            price_path = "/api/admin/effect-prices/effect.samurai-fight"
            self.assertEqual(client.patch(price_path, json={"price": 300}, headers=reader_headers).status_code, 403)
            self.assertEqual(client.patch(price_path, json={"price": -1}, headers=admin_headers).status_code, 422)
            self.assertEqual(client.patch(price_path, json={"price": 300}, headers=admin_headers).status_code, 204)
            prices = {row["id"]: row["price"] for row in client.get("/api/profile/effect-prices").json()}
            self.assertEqual(prices["effect.samurai-fight"], 300)
            self.assertEqual(prices["effect.shooting-stars"], 0)
            self.assertEqual(client.put(f"{public}/like", headers=reader_headers).status_code, 200)
            self.assertEqual(client.delete(f"/api/admin/series/{series['id']}", headers=admin_headers).status_code, 204)
            self.assertEqual(client.get(public).status_code, 404)
            self.assertEqual(client.get(feed["playbackUrl"]).status_code, 404)
            self.assertFalse((MEDIA / "reels" / f"{reel_id}.mp4").exists())

    def test_admin_publish_and_edit_are_visible_in_reader(self):
        fields = {"seriesTitle": "Testing", "chapterNumber": "1.5", "chapterTitle": ""}
        red = image("red")
        blue = image("blue")
        pages = [("pages", ("10.png", blue)), ("pages", ("2.png", red))]
        with TestClient(app) as client:
            self.assertEqual(client.get("/api/health").json(), {"status": "ok"})
            self.assertEqual(client.get("/api/genres").json(), [])
            self.assertEqual(client.get("/api/series/trending").json(), {"period": "7d", "items": []})
            self.assertEqual(client.get("/api/comments/home").json(), {
                "status": "success", "data": {"comments": [], "nextCursor": None},
            })
            self.assertEqual(client.post("/api/admin/chapters", data=fields, files=pages).status_code, 401)
            reader = client.post("/api/auth/mobile/signup", json={
                "email": "reader@example.test", "password": "Reader-example-123!", "name": "Reader",
                "role": "ADMIN",
            })
            self.assertEqual(reader.status_code, 201)
            self.assertEqual(reader.json()["user"]["role"], "USER")
            reader_headers = {"Authorization": f"Bearer {reader.json()['accessToken']}"}
            self.assertEqual(client.post("/api/admin/chapters", data=fields, files=pages,
                                         headers=reader_headers).status_code, 403)

            with Session(engine) as db:
                db.add(new_user("admin@example.test", "Admin", "Admin-example-123!", "ADMIN"))
                db.commit()
            login = client.post("/api/auth/mobile/signin", json={
                "email": "admin@example.test", "password": "Admin-example-123!",
            })
            self.assertEqual(login.status_code, 200)
            self.assertEqual(login.json()["user"]["role"], "ADMIN")
            admin_headers = {"Authorization": f"Bearer {login.json()['accessToken']}"}

            invalid_page = client.post(
                "/api/admin/chapters", data=fields,
                files={"pages": ("bad.png", b"not an image")}, headers=admin_headers,
            )
            self.assertEqual(invalid_page.status_code, 400)
            self.assertEqual(client.get("/api/series").json(), [])
            response = client.post("/api/admin/chapters", data=fields, files=pages, headers=admin_headers)
            self.assertEqual(response.status_code, 201, response.text)
            chapter = response.json()["id"]
            self.assertEqual(client.post("/api/admin/chapters", data=fields, files=pages,
                                         headers=admin_headers).status_code, 409)
            row, = client.get("/api/series").json()
            series = row["id"]
            status = client.get("/api/series-statuses").json()[0]
            self.assertEqual(row["status"], status)
            self.assertEqual(client.get("/api/series", params={"q": " TEST ", "status": status["id"]}).json(), [row])
            self.assertEqual(client.get("/api/series", params={"q": "missing"}).json(), [])
            self.assertEqual(client.get("/api/series", params={"status": "missing"}).json(), [])
            self.assertEqual(client.get(f"/api/series/{uuid4()}").status_code, 404)
            self.assertEqual(client.get(row["thumbnail"]).status_code, 200)
            detail = client.get(f"/api/episodes/{chapter}").json()
            self.assertEqual(client.get(f"/api/episodes/series/{series}/reader/1.5").json(), detail)
            self.assertEqual(client.get(f"/api/episodes/series/{series}/reader/999").status_code, 404)
            self.assertEqual(client.get(f"/api/episodes/{uuid4()}").status_code, 404)
            latest, = client.get("/api/episodes/latest").json()
            self.assertEqual((latest["id"], latest["series"]["id"]), (chapter, series))
            self.assertEqual(client.get(detail["pages"][0]["imageUrl"]).content, red)
            self.assertEqual(client.get(detail["pages"][1]["imageUrl"]).content, blue)
            self.assertEqual(client.get(f"/api/media/{chapter}/999.png").status_code, 404)
            self.assertEqual(client.get(f"/api/episodes/series/{series}").json()[0]["id"], chapter)

            edit_path = f"/api/admin/series/{series}"
            edit = {"description": "A new introduction."}
            cover = {"cover": ("cover.png", blue)}
            self.assertEqual(client.patch(edit_path, data=edit, files=cover, headers=reader_headers).status_code, 403)
            self.assertEqual(client.patch(edit_path, data=edit, files=cover).status_code, 401)
            bad_cover = client.patch(edit_path, data=edit,
                                     files={"cover": ("bad.png", b"not an image")}, headers=admin_headers)
            self.assertEqual(bad_cover.status_code, 400)
            self.assertEqual(client.get(f"/api/series/{series}").json()["description"], "")
            saved = client.patch(edit_path, data=edit, files=cover, headers=admin_headers)
            self.assertEqual(saved.status_code, 204, saved.text)
            updated = client.get(f"/api/series/{series}").json()
            self.assertNotEqual(updated["thumbnail"], row["thumbnail"])
            self.assertEqual(updated["description"], edit["description"])
            hero = client.get("/api/curation/home").json()["sections"]["HERO"][0]["series"]
            self.assertEqual(hero["thumbnail"], updated["thumbnail"])
            self.assertEqual(client.get(hero["thumbnail"]).headers["content-type"], "image/webp")

            replaced = client.patch(edit_path, data={"description": ""}, headers=admin_headers)
            self.assertEqual(replaced.status_code, 204, replaced.text)
            updated = client.get(f"/api/series/{series}").json()
            self.assertEqual(updated["thumbnail"], hero["thumbnail"])
            self.assertEqual(updated["description"], "")

    def test_home_layout_and_status_updates_reach_the_public_feed(self):
        with TestClient(app) as client:
            with Session(engine) as db:
                db.add(new_user("home-admin@example.test", "Home editor", "Home-layout-123!", "ADMIN"))
                db.commit()
            reply = client.post("/api/auth/mobile/signin", json={
                "email": "home-admin@example.test", "password": "Home-layout-123!",
            })
            admin = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
            initial = client.get("/api/admin/home", headers=admin).json()
            self.assertEqual(initial["sections"]["HERO"]["mode"], "auto")
            self.assertEqual(initial["sections"]["MANHWA_RANK"]["mode"], "auto")
            self.assertEqual(client.get("/api/admin/home").status_code, 401)
            self.assertEqual(client.put("/api/admin/home", json={}).status_code, 401)
            self.assertEqual(client.put("/api/admin/home", headers=admin, json={
                "sections": {"HERO": {"mode": "manual", "seriesIds": [str(uuid4())]}},
            }).status_code, 409)
            ids = []
            try:
                for title in ("Home layout first", "Home layout second"):
                    response = client.post("/api/admin/series", json={"title": title}, headers=admin)
                    self.assertEqual(response.status_code, 201)
                    ids.append(response.json()["id"])
                    chapter = client.post("/api/admin/chapters", headers=admin,
                                          data={"seriesId": ids[-1], "chapterNumber": "1"},
                                          files={"pages": ("1.png", image("blue"))})
                    self.assertEqual(chapter.status_code, 201)
                first, second = ids
                # Automatic ranks put the title with more chapters first.
                more = client.post("/api/admin/chapters", headers=admin,
                                   data={"seriesId": second, "chapterNumber": "2"},
                                   files={"pages": ("1.png", image("blue"))})
                self.assertEqual(more.status_code, 201, more.text)
                ranked = client.get("/api/curation/home").json()["sections"]["MANHWA_RANK"]
                self.assertLessEqual(len(ranked), 3)
                ranked_ids = [row["series"]["id"] for row in ranked]
                if first in ranked_ids and second in ranked_ids:
                    self.assertLess(ranked_ids.index(second), ranked_ids.index(first))
                self.assertEqual(client.put("/api/admin/home", headers=admin, json={
                    "sections": {"MANHWA_RANK": {"mode": "manual",
                                                 "seriesIds": [first, second, first]}},
                }).status_code, 400)
                too_many = [str(uuid4()) for _ in range(4)]
                self.assertEqual(client.put("/api/admin/home", headers=admin, json={
                    "sections": {"MANHWA_RANK": {"mode": "manual", "seriesIds": too_many}},
                }).status_code, 400)
                path = f"/api/admin/series/{first}"
                for status in ("hiatus", "incomplete", "ongoing", "completed"):
                    changed = client.patch(path, data={"description": "", "status": status}, headers=admin)
                    self.assertEqual(changed.status_code, 204, changed.text)
                    self.assertEqual(client.get(f"/api/series/{first}").json()["status"]["id"], status)
                self.assertEqual(client.patch(path, data={"description": "", "status": "wrong"},
                                              headers=admin).status_code, 400)
                saved = client.put("/api/admin/home", headers=admin, json={
                    "sections": {
                        "HERO": {"mode": "manual", "seriesIds": [second, first]},
                        "RECOMMENDED": {"mode": "hidden"},
                        "LATEST_CHAPTER": {"mode": "manual", "seriesIds": [first]},
                        "MANHWA_RANK": {"mode": "manual", "seriesIds": [first, second]},
                    },
                    "continueReading": False,
                    "announcement": {"seriesId": second, "text": "Try this title"},
                })
                self.assertEqual(saved.status_code, 200, saved.text)
                engine.dispose()
                home = client.get("/api/curation/home").json()
                self.assertEqual([row["series"]["id"] for row in home["sections"]["HERO"]], [second, first])
                self.assertEqual([row["series"]["id"] for row in home["sections"]["LATEST_CHAPTER"]], [first])
                self.assertEqual(home["sections"]["LATEST_CHAPTER"][0]["series"]["homeChapter"]["number"], 1)
                self.assertEqual([row["series"]["id"] for row in home["sections"]["MANHWA_RANK"]],
                                 [first, second])
                self.assertIn("RECOMMENDED", home["display"]["hiddenSections"])
                self.assertFalse(home["display"]["continueReading"])
                self.assertEqual(home["display"]["announcement"]["seriesId"], second)
                self.assertIn(first, [row["series"]["id"] for row in home["sections"]["COMPLETED"]])
                self.assertEqual([row["id"] for row in client.get("/api/series?status=completed").json()], [first])
                self.assertEqual(client.delete(f"/api/admin/series/{second}", headers=admin).status_code, 204)
                cleaned = client.get("/api/admin/home", headers=admin).json()
                self.assertEqual(cleaned["sections"]["HERO"]["seriesIds"], [first])
                self.assertEqual(cleaned["sections"]["MANHWA_RANK"]["seriesIds"], [first])
                hidden = client.put("/api/admin/home", headers=admin, json={
                    "sections": {"MANHWA_RANK": {"mode": "hidden", "seriesIds": [first]}},
                })
                self.assertEqual(hidden.status_code, 200, hidden.text)
                self.assertEqual(client.get("/api/curation/home").json()["sections"]["MANHWA_RANK"], [])
                self.assertIsNone(cleaned["announcement"])
            finally:
                for series_id in ids:
                    client.delete(f"/api/admin/series/{series_id}", headers=admin)
                client.put("/api/admin/home", json=initial, headers=admin)

    def test_reading_passes_unlock_chapters_after_the_free_three(self):
        with TestClient(app) as client:
            with Session(engine) as db:
                db.add(new_user("pass-admin@example.test", "Pass Admin", "Pass-admin-123!", "ADMIN"))
                db.commit()
            reply = client.post("/api/auth/mobile/signin", json={
                "email": "pass-admin@example.test", "password": "Pass-admin-123!",
            })
            admin = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
            signup = client.post("/api/auth/mobile/signup", json={
                "email": "bold@example.test", "password": "Reader-example-123!", "name": "Болд Батаа",
            }).json()
            reader_id = signup["user"]["id"]
            reader = {"Authorization": f"Bearer {signup['accessToken']}"}

            # Position decides the free chapters, so 0, 1 and 2.5 are free and 3 is locked.
            chapters = {}
            for number in ["3", "0", "2.5", "1"]:
                created = client.post("/api/admin/chapters", headers=admin, data={
                    "seriesTitle": "Reading pass", "chapterNumber": number, "chapterTitle": "",
                }, files=[("pages", ("0.png", image("green")))])
                self.assertEqual(created.status_code, 201, created.text)
                chapters[float(number)] = created.json()["id"]
            series = client.get("/api/series", params={"q": "reading pass"}).json()[0]["id"]
            locked = chapters[3.0]

            def access(headers=None):
                rows = client.get(f"/api/episodes/series/{series}", headers=headers).json()
                return {row["number"]: row["hasAccess"] for row in rows}

            free_only = {0: True, 1: True, 2.5: True, 3: False}
            self.assertEqual(access(), free_only)
            self.assertEqual(access(reader), free_only)
            self.assertEqual(set(access(admin).values()), {True})
            for path in [f"/api/episodes/{locked}", f"/api/episodes/series/{series}/reader/3"]:
                refused = client.get(path, headers=reader)
                self.assertEqual((refused.status_code, refused.json()["message"]), (403, LOCKED_MESSAGE))
                self.assertEqual(client.get(path, headers=admin).status_code, 200)
            self.assertEqual(client.get(f"/api/episodes/{chapters[2.5]}").status_code, 200)

            self.assertEqual(client.get("/api/user/reading-access").status_code, 401)
            self.assertEqual(client.get("/api/user/reading-access", headers=reader).json(), {
                "status": "none", "from": None, "until": None, "daysLeft": None, "freeChapters": 3,
                "adult": False, "adultVerification": "none",
            })
            self.assertEqual(client.get("/api/user/reading-access", headers=admin).json()["status"], "unlimited")

            users = "/api/admin/users"
            self.assertEqual(client.get(users, headers=reader).status_code, 403)
            for query in ["бОЛД", " BOLD@EXAMPLE "]:
                found = client.get(users, params={"q": query}, headers=admin).json()
                self.assertEqual([row["id"] for row in found["users"]], [reader_id])
                self.assertEqual(found["users"][0]["access"]["status"], "none")
            self.assertEqual(client.get(users, params={"q": "%"}, headers=admin).json()["total"], 0)
            page = client.get(users, params={"limit": 1, "offset": 1}, headers=admin).json()
            self.assertGreaterEqual(page["total"], 2)
            self.assertEqual(len(page["users"]), 1)
            self.assertEqual(client.get(f"{users}/{uuid4()}", headers=admin).status_code, 404)
            detail = client.get(f"{users}/{reader_id}", headers=admin).json()
            self.assertEqual((detail["email"], detail["passes"]), ("bold@example.test", []))

            this_month = today().replace(day=1)
            def month(offset):
                return add_months(this_month, offset).strftime("%Y-%m")

            def last_day(offset):
                return (add_months(this_month, offset + 1) - timedelta(days=1)).isoformat()

            grant = f"{users}/{reader_id}/passes"
            self.assertEqual(client.post(grant, json={"startMonth": month(-1), "months": 1},
                                         headers=admin).status_code, 400)
            for months in [0, 121, "2"]:
                self.assertEqual(client.post(grant, json={"startMonth": month(0), "months": months},
                                             headers=admin).status_code, 422)
            self.assertEqual(client.post(f"{users}/{uuid4()}/passes", json={"startMonth": month(0), "months": 1},
                                         headers=admin).status_code, 404)
            first = client.post(grant, json={"startMonth": month(0), "months": 2}, headers=admin)
            self.assertEqual(first.status_code, 201, first.text)
            self.assertEqual(first.json()["access"]["until"], last_day(1))
            self.assertEqual(first.json()["access"]["status"], "active")
            overlap = client.post(grant, json={"startMonth": month(1), "months": 1}, headers=admin)
            self.assertEqual(overlap.status_code, 409)
            second = client.post(grant, json={"startMonth": month(2), "months": 3}, headers=admin).json()
            self.assertEqual(second["access"]["from"], this_month.isoformat())
            self.assertEqual(second["access"]["until"], last_day(4))
            self.assertEqual([row["startMonth"] for row in second["passes"]], [month(2), month(0)])
            self.assertEqual([row["status"] for row in second["passes"]], ["scheduled", "active"])

            self.assertEqual(set(access(reader).values()), {True})
            self.assertEqual(client.get(f"/api/episodes/{locked}", headers=reader).status_code, 200)
            mine = client.get("/api/user/reading-access", headers=reader).json()
            self.assertEqual((mine["status"], mine["until"]), ("active", last_day(4)))
            self.assertEqual(access(), free_only)

            active = second["passes"][1]["id"]
            self.assertEqual(client.delete(f"{users}/{uuid4()}/passes/{active}", headers=admin).status_code, 404)
            self.assertEqual(client.delete(f"{grant}/{active}", headers=reader).status_code, 403)
            self.assertEqual(client.delete(f"{grant}/{active}", headers=admin).status_code, 204)
            self.assertEqual(client.delete(f"{grant}/{active}", headers=admin).status_code, 404)
            self.assertEqual(access(reader), free_only)
            mine = client.get("/api/user/reading-access", headers=reader).json()
            self.assertEqual((mine["status"], mine["from"]), ("scheduled", add_months(this_month, 2).isoformat()))

    def test_adult_manhwa_reaches_only_approved_adults(self):
        video = Path(sandbox.name) / "adult-fixture.mp4"
        subprocess.run([
            "ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i",
            "color=c=red:s=64x112:d=0.5", "-an", "-c:v", "libx264",
            "-pix_fmt", "yuv420p", str(video),
        ], check=True, timeout=15)
        with TestClient(app) as client:
            with Session(engine) as db:
                db.add(new_user("adult-admin@example.test", "Adult Admin", "Adult-admin-123!", "ADMIN"))
                db.commit()
            signed_in = client.post("/api/auth/mobile/signin", json={
                "email": "adult-admin@example.test", "password": "Adult-admin-123!",
            }).json()
            admin = {"Authorization": f"Bearer {signed_in['accessToken']}"}
            self.assertTrue(signed_in["user"]["adult"])

            def reader(email):
                reply = client.post("/api/auth/mobile/signup", json={
                    "email": email, "password": "Reader-example-123!", "name": "Reader",
                }).json()
                self.assertFalse(reply["user"]["adult"])
                return reply["user"]["id"], {"Authorization": f"Bearer {reply['accessToken']}"}

            child_id, child = reader("child@example.test")
            grown_id, grown = reader("grown@example.test")

            def create(title, **extra):
                reply = client.post("/api/admin/series", json={"title": title, **extra}, headers=admin)
                self.assertEqual(reply.status_code, 201, reply.text)
                series_id = reply.json()["id"]
                chapter = client.post("/api/admin/chapters", headers=admin, data={
                    "seriesId": series_id, "chapterNumber": "1",
                }, files=[("pages", ("0.png", image("red")))])
                self.assertEqual(chapter.status_code, 201, chapter.text)
                return series_id, chapter.json()["id"]

            adult_id, adult_chapter = create("Night title", adult=True)
            plain_id, _ = create("Day title")
            self.assertEqual(client.post("/api/admin/series", json={"title": "Bad", "adult": "maybe"},
                                         headers=admin).status_code, 422)
            today = date.fromisoformat(client.get("/api/schedule").json()["from"])
            release = client.post("/api/admin/schedule", headers=admin, json={
                "seriesId": adult_id, "date": today.isoformat(), "description": "Night chapter",
            })
            self.assertEqual(release.status_code, 201, release.text)
            reel = client.post("/api/admin/reels", headers=admin, data={"seriesId": adult_id},
                               files={"video": ("reel.mp4", video.read_bytes())})
            self.assertEqual(reel.status_code, 201, reel.text)
            reel_id = reel.json()["id"]
            layout = client.put("/api/admin/home", headers=admin, json={"sections": {
                "HERO": {"mode": "manual", "seriesIds": [adult_id, plain_id]},
            }, "announcement": {"seriesId": adult_id, "text": "Out tonight"}})
            self.assertEqual(layout.status_code, 200, layout.text)

            def sees(headers=None):
                """What one viewer can find of the 18+ title, by every route that could show it."""
                def ids(rows):
                    return {row["id"] for row in rows}
                home = client.get("/api/curation/home", headers=headers).json()
                found = {
                    "list": adult_id in ids(client.get("/api/series", headers=headers).json()),
                    "search": adult_id in ids(client.get("/api/series", params={"q": "night"},
                                                         headers=headers).json()),
                    "category": ids(client.get("/api/series", params={"genre": "adult"},
                                               headers=headers).json()) == {adult_id},
                    "genres": client.get("/api/genres", headers=headers).json() == [
                        {"id": "adult", "slug": "adult", "name": "18+", "count": 1}],
                    "home": [row["series"]["id"] for row in home["sections"]["HERO"]] == [adult_id, plain_id],
                    "announcement": home["display"]["announcement"] is not None,
                    "latest": adult_id in {row["seriesId"] for row in client.get(
                        "/api/episodes/latest", headers=headers).json()},
                    "schedule": [item["series"]["id"] for item in client.get(
                        "/api/schedule", headers=headers).json()["days"][0]["items"]] == [adult_id],
                    "reels": reel_id in {row["id"] for row in client.get(
                        "/api/short-videos/feed", headers=headers).json()["data"]["videos"]},
                }
                paths = {
                    "detail": f"/api/series/{adult_id}",
                    "chapters": f"/api/episodes/series/{adult_id}",
                    "chapter": f"/api/episodes/{adult_chapter}",
                    "reader": f"/api/episodes/series/{adult_id}/reader/1",
                    "page": "/api/genres/adult/series",
                    "reel": f"/api/short-videos/{reel_id}",
                }
                for name, path in paths.items():
                    status = client.get(path, headers=headers).status_code
                    self.assertIn(status, (200, 404), f"{name}: {status}")
                    found[name] = status == 200
                return found

            nothing = sees()
            self.assertEqual(set(nothing.values()), {False}, nothing)
            self.assertEqual(sees(child), nothing)
            self.assertEqual(set(sees(admin).values()), {True}, sees(admin))
            self.assertEqual(client.get(f"/api/series/{plain_id}", headers=child).status_code, 200)
            kid_home = client.get("/api/curation/home", headers=child).json()["sections"]["HERO"]
            self.assertEqual([row["series"]["id"] for row in kid_home], [plain_id])

            detail = client.get(f"/api/series/{adult_id}", headers=admin).json()
            self.assertEqual((detail["isAdult"], detail["genres"]),
                             (True, [{"id": "adult", "slug": "adult", "name": "18+"}]))
            page = client.get("/api/genres/adult/series", params={"limit": 1, "sort": "latest"},
                              headers=admin).json()
            self.assertEqual((page["genre"]["slug"], [row["id"] for row in page["items"]]), ("adult", [adult_id]))
            self.assertEqual((page["total"], page["totalPages"], page["hasNextPage"]), (1, 1, False))
            self.assertEqual(client.get("/api/genres/romance/series", headers=admin).status_code, 404)
            self.assertEqual(client.get("/api/genres/adult/series", params={"sort": "views"},
                                        headers=admin).status_code, 422)
            self.assertEqual(client.get("/api/series", params={"genre": "romance"}, headers=admin).json(), [])
            # Images and videos are fetched by their unguessable links, which children never receive.
            pages = client.get(f"/api/episodes/{adult_chapter}", headers=admin).json()["pages"]
            self.assertEqual(client.get(pages[0]["imageUrl"]).status_code, 200)

            users = "/api/admin/users"
            approve = f"{users}/{grown_id}/adult"
            submit = "/api/user/adult-verification"
            self.assertEqual(client.post(submit).status_code, 401)
            self.assertEqual(client.post(submit, headers=grown).json()["adultVerification"], "pending")
            self.assertEqual(client.get(users, params={"pendingAdult": True}, headers=grown).status_code, 403)
            pending = client.get(users, params={"pendingAdult": True}, headers=admin).json()
            self.assertEqual([row["id"] for row in pending["users"]], [grown_id])
            first_id = pending["users"][0]["adultRequest"]["id"]
            self.assertEqual(client.post(submit, headers=grown).json()["adultVerification"], "pending")
            self.assertEqual(client.get(f"{users}/{grown_id}", headers=admin).json()["adultRequest"]["id"],
                             first_id)
            self.assertEqual(sees(grown), nothing)
            declined = client.put(approve, json={"adult": False, "requestId": first_id}, headers=admin)
            self.assertEqual(declined.json()["adultRequest"]["status"], "declined")
            self.assertEqual(client.get("/api/user/reading-access", headers=grown).json()["adultVerification"],
                             "declined")
            self.assertEqual(client.get(users, params={"pendingAdult": True}, headers=admin).json()["total"], 0)
            self.assertEqual(sees(grown), nothing)
            self.assertEqual(client.post(submit, headers=grown).json()["adultVerification"], "pending")
            request_id = client.get(f"{users}/{grown_id}", headers=admin).json()["adultRequest"]["id"]
            self.assertNotEqual(request_id, first_id)
            self.assertEqual(client.put(approve, json={"adult": True, "requestId": first_id},
                                        headers=admin).status_code, 409)
            self.assertEqual(client.put(approve, json={"adult": True}, headers=grown).status_code, 403)
            self.assertEqual(client.put(f"{users}/{uuid4()}/adult", json={"adult": True},
                                        headers=admin).status_code, 404)
            self.assertEqual(client.put(approve, json={"adult": "true"}, headers=admin).status_code, 422)
            admin_id = signed_in["user"]["id"]
            self.assertEqual(client.put(f"{users}/{admin_id}/adult", json={"adult": False},
                                        headers=admin).status_code, 400)
            approved = client.put(approve, json={"adult": True, "requestId": request_id}, headers=admin)
            self.assertEqual((approved.status_code, approved.json()["adult"]), (200, True))
            self.assertEqual(approved.json()["adultRequest"]["status"], "approved")
            self.assertEqual(client.post(submit, headers=grown).json()["adultVerification"], "approved")
            self.assertEqual(client.get(f"{users}/{grown_id}", headers=admin).json()["adult"], True)
            self.assertEqual(client.get(f"{users}/{child_id}", headers=admin).json()["adult"], False)
            self.assertEqual(client.get("/api/auth/mobile/me", headers=grown).json()["adult"], True)
            self.assertEqual(client.get("/api/user/reading-access", headers=grown).json()["adult"], True)
            self.assertEqual(set(sees(grown).values()), {True})
            self.assertEqual(sees(child), nothing)
            liked = client.put(f"/api/short-videos/{reel_id}/like", headers=grown)
            self.assertEqual(liked.status_code, 200, liked.text)
            self.assertEqual(client.put(f"/api/short-videos/{reel_id}/like", headers=child).status_code, 404)
            self.assertEqual(client.post(f"/api/short-videos/{reel_id}/views", json={"watchedMs": 5000},
                                         headers=child).status_code, 404)

            self.assertEqual(client.put(approve, json={"adult": False}, headers=admin).json()["adult"], False)
            self.assertEqual(client.get("/api/user/reading-access", headers=grown).json()["adultVerification"],
                             "none")
            self.assertEqual(sees(grown), nothing)

            edit = f"/api/admin/series/{adult_id}"
            self.assertEqual(client.patch(edit, data={"description": "", "adult": "maybe"},
                                          headers=admin).status_code, 400)
            self.assertEqual(client.patch(edit, data={"description": "", "adult": "false"},
                                          headers=admin).status_code, 204)
            self.assertEqual(client.get(f"/api/series/{adult_id}", headers=child).json()["isAdult"], False)
            self.assertEqual(client.patch(edit, data={"description": ""}, headers=admin).status_code, 204)
            self.assertEqual(client.get(f"/api/series/{adult_id}", headers=child).status_code, 200)
            self.assertEqual(client.patch(edit, data={"description": "", "adult": "true"},
                                          headers=admin).status_code, 204)
            self.assertEqual(sees(child), nothing)

            for series_id in (adult_id, plain_id):
                self.assertEqual(client.delete(f"/api/admin/series/{series_id}", headers=admin).status_code, 204)
            client.put("/api/admin/home", headers=admin, json={})

    def test_manhwa_and_chapter_management(self):
        with TestClient(app) as client:
            with Session(engine) as db:
                db.add(new_user("library-admin@example.test", "Admin", "Library-example-123!", "ADMIN"))
                db.commit()
            reply = client.post("/api/auth/mobile/signin", json={
                "email": "library-admin@example.test", "password": "Library-example-123!",
            })
            admin = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
            reader = client.post("/api/auth/mobile/signup", json={
                "email": "library-reader@example.test", "password": "Reader-example-123!", "name": "Reader",
            })
            reader_headers = {"Authorization": f"Bearer {reader.json()['accessToken']}"}
            payload = {"title": "Library management", "description": "Available soon."}
            self.assertEqual(client.post("/api/admin/series", json=payload, headers=reader_headers).status_code, 403)
            created = client.post("/api/admin/series", json=payload, headers=admin)
            self.assertEqual(created.status_code, 201, created.text)
            series_id = created.json()["id"]
            series_path = f"/api/series/{series_id}"
            admin_path = f"/api/admin/series/{series_id}"
            self.assertEqual(client.get(admin_path, headers=admin).json()["chapters"], [])
            self.assertEqual(client.get(series_path).json()["description"], "Available soon.")
            schedule_path = "/api/schedule"
            admin_schedule = "/api/admin/schedule"
            schedule = client.get(schedule_path)
            self.assertEqual(schedule.headers["cache-control"], "no-store")
            self.assertEqual(len(schedule.json()["days"]), 7)
            for query in ("days=07", "days=31", "days=7&days=8", "unknown=7"):
                self.assertEqual(client.get(f"{schedule_path}?{query}").status_code, 400)
            today = date.fromisoformat(schedule.json()["from"])
            tomorrow = (today + timedelta(days=1)).isoformat()
            release = {"seriesId": series_id, "date": today.isoformat(), "description": "Chapter 1"}
            self.assertEqual(client.get(admin_schedule, headers=reader_headers).status_code, 403)
            self.assertEqual(client.post(admin_schedule, json=release, headers=reader_headers).status_code, 403)
            created_release = client.post(admin_schedule, json=release, headers=admin)
            self.assertEqual(created_release.status_code, 201, created_release.text)
            scheduled = created_release.json()
            release_path = f"{admin_schedule}/{scheduled['id']}"
            self.assertEqual(client.get(admin_schedule, headers=admin).json(), [scheduled])
            first_entry, = client.get(schedule_path).json()["days"][0]["items"]
            self.assertEqual(first_entry["series"]["id"], series_id)
            self.assertEqual(first_entry["description"], "Chapter 1")
            self.assertEqual(client.put(release_path, json=release, headers=reader_headers).status_code, 403)
            moved = client.put(release_path, json={**release, "date": tomorrow}, headers=admin)
            self.assertEqual(moved.status_code, 200, moved.text)
            engine.dispose()
            days = client.get(f"{schedule_path}?days=30").json()["days"]
            self.assertEqual(len(days), 30)
            self.assertEqual(days[0]["items"], [])
            self.assertEqual(days[1]["items"][0]["id"], scheduled["id"])
            self.assertEqual(client.delete(release_path, headers=reader_headers).status_code, 403)
            self.assertEqual(client.delete(release_path, headers=admin).status_code, 204)
            self.assertEqual(client.get(schedule_path).json()["days"][1]["items"], [])
            self.assertEqual(client.post(admin_schedule, json=release, headers=admin).status_code, 201)
            self.assertEqual(client.post("/api/admin/series", json={
                "title": "LIBRARY MANAGEMENT",
            }, headers=admin).status_code, 409)

            upload_path = "/api/admin/chapters"
            page = {"pages": ("1.png", image("yellow"))}
            chapter_fields = {"seriesId": series_id, "chapterNumber": "1"}
            zero = image("red", "JPEG")
            one = image("green", "WEBP")
            two = image("blue")
            ten = image("yellow")
            invalid = client.post(upload_path, data=chapter_fields, headers=admin,
                                  files=[("pages", ("0.jpg", zero)), ("pages", ("00.png", two))])
            self.assertEqual(invalid.status_code, 400, invalid.text)
            self.assertEqual(client.get(admin_path, headers=admin).json()["chapters"], [])
            first = client.post(upload_path, data={"seriesId": series_id, "chapterNumber": "1"},
                                files=[("pages", ("10.png", ten)), ("pages", ("2.png", two)),
                                       ("pages", ("0.jpg", zero)), ("pages", ("1.webp", one))],
                                headers=admin)
            self.assertEqual(first.status_code, 201, first.text)
            first_id = first.json()["id"]
            first_path = f"/api/episodes/{first_id}"
            published_pages = client.get(first_path).json()["pages"]
            urls = [page["imageUrl"] for page in published_pages]
            self.assertEqual([url.rsplit("/", 1)[-1] for url in urls],
                             ["0.jpg", "1.webp", "2.png", "3.png"])
            self.assertEqual([client.get(url).content for url in urls], [zero, one, two, ten])
            first_image = urls[0]
            self.assertEqual(client.delete(f"{upload_path}/{first_id}", headers=reader_headers).status_code, 403)
            self.assertEqual(client.delete(admin_path).status_code, 401)
            self.assertEqual(client.patch(admin_path, data={
                "title": "Library management renamed", "description": "Updated description.",
            }, headers=admin).status_code, 204)
            self.assertEqual(client.get(series_path).json()["title"], "Library management renamed")
            self.assertEqual(client.get(series_path).json()["description"], "Updated description.")
            second = client.post(upload_path, data={"seriesId": series_id, "chapterNumber": "2"},
                                 files=page, headers=admin)
            self.assertEqual(second.status_code, 201, second.text)
            second_id = second.json()["id"]
            self.assertEqual([row["id"] for row in client.get(admin_path, headers=admin).json()["chapters"]],
                             [second_id, first_id])
            self.assertEqual(client.delete(f"{upload_path}/{first_id}", headers=admin).status_code, 204)
            self.assertEqual(client.get(first_path).status_code, 404)
            self.assertEqual(client.get(first_image).status_code, 404)
            self.assertFalse((MEDIA / first_id).exists())
            self.assertEqual(client.get(f"/api/episodes/series/{series_id}").json()[0]["id"], second_id)
            self.assertEqual(client.delete(admin_path, headers=admin).status_code, 204)
            self.assertEqual(client.get(admin_schedule, headers=admin).json(), [])
            self.assertEqual(client.get(series_path).status_code, 404)
            self.assertEqual(client.get(f"/api/episodes/{second_id}").status_code, 404)
            self.assertFalse((MEDIA / second_id).exists())
            self.assertEqual(client.post(upload_path, data={"seriesId": series_id, "chapterNumber": "3"},
                                         files=page, headers=admin).status_code, 404)

    def test_premium_requests_become_access_when_admin_approves(self):
        with TestClient(app) as client:
            self.assertEqual(client.get("/api/premium/plans").json(), [
                {"id": "crescent", "name": "Хавирган сар", "months": 1, "price": 5000, "currency": "MNT"},
                {"id": "half-moon", "name": "Хагас сар", "months": 3, "price": 13000, "currency": "MNT"},
                {"id": "full-moon", "name": "Тэргэл сар", "months": 6, "price": 25000, "currency": "MNT"},
                {"id": "golden-sun", "name": "Алтан нар", "months": 12, "price": 45000, "currency": "MNT"},
            ])
            with Session(engine) as db:
                db.add(new_user("orders-admin@example.test", "Orders Admin", "Orders-admin-123!", "ADMIN"))
                db.commit()
            reply = client.post("/api/auth/mobile/signin", json={
                "email": "orders-admin@example.test", "password": "Orders-admin-123!",
            })
            admin = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
            signup = client.post("/api/auth/mobile/signup", json={
                "email": "saraa@example.test", "password": "Reader-example-123!", "name": "Сараа",
            }).json()
            reader = {"Authorization": f"Bearer {signup['accessToken']}"}

            orders = "/api/premium/orders"
            self.assertEqual(client.post(orders, json={"planId": "full-moon"}).status_code, 401)
            self.assertEqual(client.post(orders, json={"planId": "comet"}, headers=reader).status_code, 404)
            self.assertEqual(client.post(orders, json={"planId": "full-moon"}, headers=admin).status_code, 409)
            first = client.post(orders, json={"planId": "full-moon"}, headers=reader)
            self.assertEqual(first.status_code, 201, first.text)
            self.assertEqual({key: first.json()[key] for key in ["planName", "months", "price", "status"]},
                             {"planName": "Тэргэл сар", "months": 6, "price": 25000, "status": "pending"})
            self.assertEqual(client.post(orders, json={"planId": "crescent"}, headers=reader).status_code, 409)
            self.assertEqual([row["id"] for row in client.get(orders, headers=reader).json()], [first.json()["id"]])
            self.assertEqual(client.delete(f"{orders}/{uuid4()}", headers=reader).status_code, 404)
            self.assertEqual(client.delete(f"{orders}/{first.json()['id']}", headers=reader).status_code, 204)
            self.assertEqual(client.delete(f"{orders}/{first.json()['id']}", headers=reader).status_code, 409)

            order = client.post(orders, json={"planId": "golden-sun"}, headers=reader).json()
            queue = "/api/admin/premium-orders"
            self.assertEqual(client.get(queue, headers=reader).status_code, 403)
            pending = client.get(queue, headers=admin).json()
            self.assertGreaterEqual(pending["pendingCount"], 1)
            mine, = [row for row in pending["orders"] if row["id"] == order["id"]]
            self.assertEqual((mine["user"]["email"], mine["price"]), ("saraa@example.test", 45000))

            this_month = today().replace(day=1)
            def month(offset):
                return add_months(this_month, offset).strftime("%Y-%m")

            approve = f"{queue}/{order['id']}/approve"
            self.assertEqual(client.post(approve, json={"startMonth": month(-1)}, headers=admin).status_code, 400)
            approved = client.post(approve, json={"startMonth": month(0)}, headers=admin)
            self.assertEqual(approved.status_code, 200, approved.text)
            last_day = (add_months(this_month, 12) - timedelta(days=1)).isoformat()
            self.assertEqual((approved.json()["status"], approved.json()["accessUntil"]), ("approved", last_day))
            self.assertEqual(client.post(approve, json={"startMonth": month(0)}, headers=admin).status_code, 409)
            access = client.get("/api/user/reading-access", headers=reader).json()
            self.assertEqual((access["status"], access["until"]), ("active", last_day))

            extra = client.post(orders, json={"planId": "crescent"}, headers=reader).json()
            overlap = client.post(f"{queue}/{extra['id']}/approve", json={"startMonth": month(3)}, headers=admin)
            self.assertEqual(overlap.status_code, 409)
            rejected = client.post(f"{queue}/{extra['id']}/reject", headers=admin)
            self.assertEqual(rejected.json()["status"], "rejected")
            self.assertEqual(client.post(f"{queue}/{extra['id']}/reject", headers=admin).status_code, 409)
            self.assertEqual(client.post(f"{queue}/{uuid4()}/reject", headers=admin).status_code, 404)

            history = client.get(queue, params={"status": "all"}, headers=admin).json()["orders"]
            statuses = {row["id"]: row["status"] for row in history}
            self.assertEqual([statuses[first.json()["id"]], statuses[order["id"]], statuses[extra["id"]]],
                             ["cancelled", "approved", "rejected"])
            self.assertEqual([row["status"] for row in client.get(orders, headers=reader).json()],
                             ["rejected", "approved", "cancelled"])

    def test_profile_prices_are_public_and_stream_to_readers(self):
        path = "/api/profile/cosmetic-prices"
        with TestClient(app) as client:
            with Session(engine) as db:
                db.add(new_user("shop-admin@example.test", "Admin", "Shop-example-123!", "ADMIN"))
                db.commit()
            reply = client.post("/api/auth/mobile/signin", json={
                "email": "shop-admin@example.test", "password": "Shop-example-123!",
            })
            admin = {"Authorization": f"Bearer {reply.json()['accessToken']}"}
            before = {item["id"]: item["price"] for item in client.get(path).json()}
            for id in ["avatar.solar-king", "frame.hologram", "effect.samurai-fight", "background.cloud-guardian"]:
                admin_path = f"/api/admin/cosmetic-prices/{id}"
                self.assertIn(id, before)
                self.assertEqual(client.patch(admin_path, json={"price": 0}).status_code, 401)
                self.assertEqual(client.patch(admin_path, json={"price": 180}, headers=admin).status_code, 204)
                self.assertEqual(client.patch(admin_path, json={"price": 0}, headers=admin).status_code, 204)
            prices = {item["id"]: item["price"] for item in client.get(path).json()}
            self.assertEqual(prices["avatar.solar-king"], 0)
            self.assertEqual(prices["background.cloud-guardian"], 0)

        async def check_stream():
            disconnect = asyncio.Event()
            received = []
            status = []

            async def receive():
                await disconnect.wait()
                return {"type": "http.disconnect"}

            async def send(message):
                if message["type"] == "http.response.start":
                    status.append(message["status"])
                if message["type"] != "http.response.body":
                    return
                data = message.get("body", b"")
                if not data.startswith(b"data: "):
                    return
                rows = json.loads(data.removeprefix(b"data: "))
                received.append({item["id"]: item["price"] for item in rows})
                if len(received) == 1:
                    await publish_price("background.cloud-guardian", Price(price=25))
                else:
                    disconnect.set()

            await asyncio.wait_for(app({
                "type": "http", "method": "GET", "path": f"{path}/stream",
                "scheme": "http", "query_string": b"", "headers": [],
            }, receive, send), timeout=3)
            self.assertEqual(status, [200])
            self.assertEqual([row["background.cloud-guardian"] for row in received], [0, 25])

        asyncio.run(check_stream())


if __name__ == "__main__":
    unittest.main()
