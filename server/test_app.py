"""Exercise every LAN API endpoint against a disposable SQLite library."""

from io import BytesIO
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
from storage import engine

successful_routes = set()


@app.middleware("http")
async def record_success(request, call_next):
    response = await call_next(request)
    route = request.scope.get("route")
    if route is not None and 200 <= response.status_code < 300:
        successful_routes.add((request.method, route.path))
    return response


def image(color):
    output = BytesIO()
    Image.new("RGB", (24, 48), color).save(output, "PNG")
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
            status, = client.get("/api/series-statuses").json()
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


if __name__ == "__main__":
    unittest.main()
