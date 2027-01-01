import json
from unittest.mock import patch

from django.test import override_settings

from game.coach import agent

from .test_api import ApiTestCase, make_song
from .test_coach import FakeModel, call


class TilesCoachTests(ApiTestCase):
    def setUp(self):
        super().setUp()
        self.nalan = self.sign_up()
        self.song = make_song(
            notes=[
                {"midi": 60 + i, "start": i, "length": 1, "text": "la\n" if i % 4 == 3 else "la "}
                for i in range(8)
            ]
        )

    def send(self, mode="tiles", wrong_taps=2):
        results = [0, 0, 0, 0, 150, None, None, None]
        body = {"song": self.song.id, "mode": mode, "results": results, "wrong_taps": wrong_taps}
        return self.nalan.post("/api/scores", body, format="json")

    def test_mistakes_cost_points_only_in_the_tile_game(self):
        self.assertEqual(self.send().data["points"], 475 - 25 * 5)
        self.assertEqual(self.send(wrong_taps=200).data["points"], 0)
        self.assertEqual(self.send("play").data["points"], 475)
        self.assertEqual(self.send(wrong_taps=-1).status_code, 400)
        for mode, points in (("tiles", 350), ("play", 475)):
            rows = self.nalan.get(f"/api/songs/{self.song.id}/leaderboard?mode={mode}").data["rows"]
            self.assertEqual([row["points"] for row in rows], [points])

    def test_a_tip_without_the_ai_service(self):
        tip = self.nalan.post(f"/api/scores/{self.send().data['id']}/coach").data
        self.assertFalse(tip["by_agent"])
        self.assertIn("63% of the tiles", tip["text"])
        self.assertIn("The part at 0:04 was the hardest", tip["text"])
        practice = tip["practice"]
        again = self.nalan.post(
            "/api/scores",
            {"song": practice["id"], "mode": "tiles", "results": [0] * len(practice["notes"])},
            format="json",
        ).data
        self.assertEqual(again["accuracy"], 100)
        self.assertEqual(self.nalan.post(f"/api/scores/{again['id']}/coach").status_code, 200)

    @override_settings(COACH_KEY="test")
    def test_the_agent_knows_the_tile_game(self):
        score = self.send().data["id"]
        model = FakeModel(
            {"content": None, "tool_calls": [call("get_performance")]},
            {"content": "Good first line. Tap a little earlier at 0:04."},
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            self.assertTrue(self.nalan.post(f"/api/scores/{score}/coach").data["by_agent"])
        seen = json.loads(model.seen[1][-1]["content"])
        self.assertEqual((seen["mode"], seen["wrong_taps"]), ("tiles", 2))
        self.assertEqual(seen["sections"][1]["average_timing_ms"], 150)
