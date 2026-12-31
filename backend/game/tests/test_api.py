import json
import shutil
import tempfile
from datetime import timedelta
from io import StringIO
from pathlib import Path

from django.conf import settings
from django.core.cache import cache
from django.core.management import call_command
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from game.models import LoginCode, Score, SessionToken, Song


def make_song(**overrides):
    values = {
        "slug": "scale",
        "title": "Scale",
        "bpm": 60,
        "notes": [{"midi": 60 + i, "start": i, "length": 1} for i in range(4)],
    }
    return Song.objects.create(**{**values, **overrides})


class ApiTestCase(TestCase):
    def setUp(self):
        cache.clear()
        self.client = APIClient()

    def sign_up(self, username="nalan"):
        response = APIClient().post(
            "/api/auth/register", {"username": username, "password": "secret12"}, format="json"
        )
        self.assertEqual(response.status_code, 201, response.data)
        client = APIClient()
        client.credentials(HTTP_AUTHORIZATION=f"Bearer {response.data['token']}")
        return client


class AccountTests(ApiTestCase):
    def test_register_then_login(self):
        self.sign_up()
        response = self.client.post(
            "/api/auth/login", {"username": "nalan", "password": "secret12"}, format="json"
        )
        self.assertEqual(response.status_code, 200)
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {response.data['token']}")
        self.assertEqual(self.client.get("/api/me").data, {"username": "nalan"})

    def test_wrong_password_is_rejected(self):
        self.sign_up()
        response = self.client.post(
            "/api/auth/login", {"username": "nalan", "password": "nope"}, format="json"
        )
        self.assertEqual(response.status_code, 401)

    def test_usernames_are_unique_ignoring_case(self):
        self.sign_up()
        response = self.client.post(
            "/api/auth/register", {"username": "Nalan", "password": "secret12"}, format="json"
        )
        self.assertEqual(response.status_code, 400)

    def test_short_password_is_rejected(self):
        response = self.client.post(
            "/api/auth/register", {"username": "nalan", "password": "123"}, format="json"
        )
        self.assertEqual(response.status_code, 400)

    def test_logout_ends_only_this_session(self):
        phone = self.sign_up()
        web = self.client.post(
            "/api/auth/login", {"username": "nalan", "password": "secret12"}, format="json"
        )
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {web.data['token']}")
        self.assertEqual(self.client.post("/api/auth/logout").status_code, 204)
        self.assertEqual(self.client.get("/api/me").status_code, 401)
        self.assertEqual(phone.get("/api/me").status_code, 200)

    def test_tokens_are_stored_hashed(self):
        self.sign_up()
        token = SessionToken.objects.get()
        self.assertEqual(len(token.key_hash), 64)


class QrLoginTests(ApiTestCase):
    def setUp(self):
        super().setUp()
        self.phone = self.sign_up()
        self.qr = self.client.post("/api/auth/qr").data

    def claim(self, secret=None):
        return self.client.post(
            f"/api/auth/qr/{self.qr['code']}/claim",
            {"secret": secret or self.qr["secret"]},
            format="json",
        )

    def approve(self, client=None):
        return (client or self.phone).post(f"/api/auth/qr/{self.qr['code']}/approve")

    def test_web_gets_its_own_session_after_approval(self):
        self.assertEqual(self.claim().data, {"status": "pending"})
        self.assertEqual(self.approve().status_code, 200)
        claimed = self.claim()
        self.assertEqual(claimed.data["status"], "approved")
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {claimed.data['token']}")
        self.assertEqual(self.client.get("/api/me").data["username"], "nalan")

    def test_code_works_only_once(self):
        self.approve()
        self.claim()
        self.assertEqual(self.claim().status_code, 410)
        self.assertEqual(self.approve().status_code, 410)

    def test_second_phone_cannot_take_over(self):
        self.approve()
        self.assertEqual(self.approve(self.sign_up("other")).status_code, 409)
        self.assertEqual(self.claim().data["username"], "nalan")

    def test_photographed_code_is_useless_without_the_secret(self):
        self.approve()
        self.assertEqual(self.claim(secret="guess").status_code, 410)

    def test_expired_code_is_rejected(self):
        LoginCode.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.assertEqual(self.approve().status_code, 410)
        self.assertEqual(self.claim().status_code, 410)

    def test_approval_needs_a_signed_in_phone(self):
        self.assertEqual(self.approve(APIClient()).status_code, 401)


class ScoreTests(ApiTestCase):
    def setUp(self):
        super().setUp()
        self.song = make_song()
        self.nalan = self.sign_up()

    def submit(self, client, results, mode="play"):
        return client.post(
            "/api/scores", {"song": self.song.id, "mode": mode, "results": results}, format="json"
        )

    def test_server_calculates_the_score(self):
        response = self.submit(self.nalan, [0, 150, None, -300])
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data["points"], 100 + 75 + 0 + 50)
        self.assertEqual(response.data["accuracy"], 75)
        self.assertTrue(response.data["personal_best"])

    def test_sing_score(self):
        response = self.submit(self.nalan, [1, 0.35, 0.1, None], mode="sing")
        self.assertEqual(response.data["points"], 100 + 50 + 14 + 0)
        self.assertEqual(response.data["accuracy"], 50)

    def test_invalid_results_are_rejected(self):
        for results in ([0, 0], [0, 0, 0, 999], [0, 0, 0, "x"], [0, 0, 0, "nan"]):
            self.assertEqual(self.submit(self.nalan, results).status_code, 400, results)
        self.assertEqual(self.submit(self.nalan, [0, 0, 0, 2], mode="sing").status_code, 400)

    def test_scores_need_an_account(self):
        self.assertEqual(self.submit(APIClient(), [0, 0, 0, 0]).status_code, 401)

    def test_leaderboard_keeps_the_best_score_of_each_player(self):
        other = self.sign_up("player1")
        self.submit(self.nalan, [0, None, None, None])
        self.submit(self.nalan, [0, 0, 0, None])
        self.submit(self.nalan, [0, 0, None, None])
        self.submit(other, [0, 0, 0, 0])
        self.submit(other, [1, 1, 1, 1], mode="sing")
        response = self.nalan.get(f"/api/songs/{self.song.id}/leaderboard")
        self.assertEqual(
            response.data["rows"],
            [
                {"rank": 1, "username": "player1", "points": 400},
                {"rank": 2, "username": "nalan", "points": 300},
            ],
        )
        self.assertEqual(response.data["me"]["rank"], 2)
        sing = self.nalan.get(f"/api/songs/{self.song.id}/leaderboard?mode=sing")
        self.assertEqual([row["username"] for row in sing.data["rows"]], ["player1"])
        self.assertIsNone(sing.data["me"])

    def test_history_shows_only_own_scores(self):
        self.submit(self.nalan, [0, 0, 0, 0])
        self.submit(self.sign_up("player1"), [0, 0, 0, 0])
        history = self.nalan.get("/api/me/scores").data
        self.assertEqual(len(history), 1)
        self.assertEqual(history[0]["song"], "Scale")
        self.assertEqual(Score.objects.count(), 2)


class SongTests(ApiTestCase):
    def test_players_can_add_and_delete_recordings(self):
        nalan, other = self.sign_up(), self.sign_up("other")
        notes = [{"midi": 40 + i, "start": i, "length": 0.9, "text": "la "} for i in range(4)]
        song = {"title": "My hit", "notes": notes}
        self.assertEqual(self.client.post("/api/songs", song, format="json").status_code, 401)
        response = nalan.post("/api/songs", song, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data["author"], "nalan")
        self.assertEqual([note["midi"] for note in response.data["notes"]], [52, 53, 54, 55])
        call_command("load_songs", own=Path("none"), stdout=StringIO())
        path = f"/api/songs/{response.data['id']}"
        self.assertEqual(other.delete(path).status_code, 404)
        self.assertEqual(nalan.delete(path).status_code, 204)
        self.assertEqual(nalan.delete(path).status_code, 404)

    def test_words_can_be_added(self):
        nalan, other = self.sign_up(), self.sign_up("other")
        notes = [{"midi": 60, "start": i, "length": 0.5} for i in range(3)]
        song = nalan.post("/api/songs", {"title": "x", "notes": notes}, format="json").data
        path = f"/api/songs/{song['id']}/words"
        words = {"texts": ["one ", None, "two\n"]}
        self.assertEqual(other.put(path, words, format="json").status_code, 404)
        self.assertEqual(nalan.put(path, {"texts": ["a"]}, format="json").status_code, 400)
        saved = nalan.put(path, words, format="json").data
        self.assertEqual([note.get("text") for note in saved["notes"]], words["texts"])
        bundled = make_song()
        texts = {"texts": [None] * len(bundled.notes)}
        response = nalan.put(f"/api/songs/{bundled.id}/words", texts, format="json")
        self.assertEqual(response.status_code, 404)

    def test_the_band_of_a_song(self):
        call_command("load_songs", own=Path("none"), stdout=StringIO())
        song = Song.objects.get(slug="final-haftasi")
        music = self.client.get(f"/api/songs/{song.id}/music").json()
        self.assertTrue(music["drums"] and music["band"])

    def test_own_songs_keep_their_words_when_loaded_again(self):
        folder = Path(tempfile.mkdtemp())
        shutil.copy(settings.BASE_DIR / "songs" / "fur_elise.mid", folder / "Me - Tune.mid")
        (folder / "songs.json").write_text(
            json.dumps({"Me - Tune.mid": {"title": "Mine", "to": 5, "sing": False}})
        )
        call_command("load_songs", own=folder, stdout=StringIO())
        song = Song.objects.get(slug="own-me-tune")
        self.assertEqual((song.title, song.composer, song.can_sing), ("Mine", "Me", False))
        self.assertLess(song.duration, 7)
        texts = ["la "] * len(song.notes)
        response = self.sign_up().put(
            f"/api/songs/{song.id}/words", {"texts": texts}, format="json"
        )
        self.assertEqual(response.status_code, 200)
        call_command("load_songs", own=folder, stdout=StringIO())
        song.refresh_from_db()
        self.assertEqual([note["text"] for note in song.notes], texts)
        new_texts = ["lo ", None, *texts[2:]]
        (folder / "new_words.json").write_text(json.dumps({"Me - Tune.mid": new_texts}))
        for _ in range(2):
            call_command("load_songs", own=folder, stdout=StringIO())
            song.refresh_from_db()
            self.assertEqual([note.get("text") for note in song.notes], new_texts)
        self.assertFalse((folder / "new_words.json").exists())

    def test_bad_recordings_are_rejected(self):
        nalan = self.sign_up()
        good = [{"midi": 60, "start": i, "length": 0.5} for i in range(4)]
        for notes in (
            [],
            good[:2],
            [*good, {"midi": 60, "start": 1, "length": 1}],
            [*good, {"midi": 200, "start": 9, "length": 1}],
            [*good, {"midi": 60, "start": "nan", "length": 1}],
            [*good, {"midi": 60, "start": 9999, "length": 1}],
        ):
            response = nalan.post("/api/songs", {"title": "x", "notes": notes}, format="json")
            self.assertEqual(response.status_code, 400, notes)

    def test_own_songs_follow_the_folder(self):
        folder = Path(tempfile.mkdtemp())
        shutil.copy(
            settings.BASE_DIR / "songs/twinkle_twinkle.mid", folder / "Mozart - My Star.mid"
        )
        (folder / "broken.kar").write_bytes(b"nope")
        errors = StringIO()
        call_command("load_songs", own=folder, stdout=StringIO(), stderr=errors)
        song = self.client.get("/api/songs").data[0]
        self.assertEqual((song["title"], song["composer"]), ("My Star", "Mozart"))
        self.assertIn("Skipped broken.kar", errors.getvalue())
        (folder / "Mozart - My Star.mid").unlink()
        call_command("load_songs", own=folder, stdout=StringIO(), stderr=StringIO())
        self.assertFalse(Song.objects.filter(title="My Star").exists())

    def test_bundled_songs_load_twice_without_duplicates(self):
        call_command("load_songs", own=Path("none"), stdout=StringIO())
        call_command("load_songs", own=Path("none"), stdout=StringIO())
        songs = self.client.get("/api/songs").data
        self.assertEqual(len(songs), 17)
        self.assertTrue(all(song["has_music"] for song in songs if song["slug"] != "fur-elise"))
        for song in songs:
            self.assertTrue(all(48 <= note["midi"] <= 84 for note in song["notes"]))
        words = {song["slug"]: "".join(n.get("text", "") for n in song["notes"]) for song in songs}
        silent = [slug for slug, text in words.items() if not text]
        self.assertEqual(silent, ["korobeiniki", "mountain-king", "can-can", "fur-elise"])
        self.assertTrue(words["uskudar"].startswith("Üsküdar’a gider iken\naldı da bir yağmur,\n"))


class HandRecordingTests(ApiTestCase):
    def test_recordings_are_saved_only_during_development(self):
        points = [0.5] * 42
        sample = {"sign": "pinch", "round": 1, "split": "train", "side": "left", "time": 1.5}
        recording = {
            "aspect": 1.3333,
            "samples": [{**sample, "points": points}],
            "taps": {"beeps": [2.0], "frames": [{"time": 1.9, "points": None}]},
        }
        with self.settings(HAND_RECORDINGS=None):
            response = self.client.post("/api/hand-recordings", recording, format="json")
            self.assertEqual(response.status_code, 404)
        folder = Path(tempfile.mkdtemp()) / "data"
        with self.settings(HAND_RECORDINGS=folder):
            for number in (1, 2):
                response = self.client.post("/api/hand-recordings", recording, format="json")
                self.assertEqual(response.data, {"file": f"player{number}.json"})
            recording["samples"][0]["points"] = [0.5]
            response = self.client.post("/api/hand-recordings", recording, format="json")
            self.assertEqual(response.status_code, 400)
        saved = json.loads((folder / "player1.json").read_text())
        self.assertEqual(saved["samples"][0]["points"], points)

    def test_plays_are_saved_for_training(self):
        play = {
            "song": "x",
            "aspect": 1.3333,
            "frames": [{"time": 0.1, "points": [0.5] * 42}, {"time": 0.2, "points": None}],
            "pinches": [{"time": 0.1, "lane": 3}],
            "notes": [{"start": 0, "lane": 3, "state": "hit", "error": 12}],
        }
        folder = Path(tempfile.mkdtemp())
        nalan = self.sign_up()
        with self.settings(HAND_RECORDINGS=folder):
            response = nalan.post("/api/play-recordings", play, format="json")
            self.assertEqual(response.data, {"file": "play1.json"})
        with self.settings(HAND_RECORDINGS=None):
            response = nalan.post("/api/play-recordings", play, format="json")
            self.assertEqual(response.status_code, 404)
        self.assertTrue((folder / "plays" / "play1.json").exists())
