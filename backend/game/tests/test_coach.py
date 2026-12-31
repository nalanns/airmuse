import json
from unittest.mock import patch

from django.test import override_settings

from game.coach import agent, speech
from game.coach.sections import analyze, slow_part, split_sections
from game.models import CoachTip, Score, Song

from .test_api import ApiTestCase, make_song


def call(name, **arguments):
    return {"id": name, "function": {"name": name, "arguments": json.dumps(arguments)}}


class FakeModel:
    def __init__(self, *answers):
        self.answers = list(answers)
        self.seen = []

    def __call__(self, messages):
        self.seen.append(json.loads(json.dumps(messages)))
        return self.answers.pop(0)


class SectionTests(ApiTestCase):
    def test_lines_and_rests_make_sections(self):
        words = [{"start": i, "length": 1, "text": t} for i, t in enumerate(["a ", "b\n", "c\n"])]
        self.assertEqual(split_sections(words), [(0, 1), (2, 2)])
        silent = [{"start": start, "length": 1} for start in (0, 1, 3, 4)]
        self.assertEqual(split_sections(silent), [(0, 1), (2, 3)])
        long = [{"start": i, "length": 1} for i in range(40)]
        self.assertEqual(split_sections(long), [(0, 15), (16, 31), (32, 39)])

    def test_a_slow_part_repeats_and_keeps_the_band(self):
        song = make_song(
            music={"drums": [[0, 0], [1, 1], [2, 0]], "band": [[1.5, 0.5, 40, 0], [3, 1, 40, 0]]}
        )
        notes, music = slow_part(song, 1, 2, 0.5)
        self.assertEqual([note["start"] for note in notes], [0, 2, 5.5, 7.5])
        self.assertEqual({note["length"] for note in notes}, {2})
        self.assertEqual(music["drums"], [[0, 1], [2, 0], [5.5, 1], [7.5, 0]])
        self.assertEqual(music["band"], [[1, 1, 40, 0], [6.5, 1, 40, 0]])


class CoachTests(ApiTestCase):
    def setUp(self):
        super().setUp()
        self.nalan = self.sign_up()
        self.song = make_song(
            notes=[
                {"midi": 60 + i, "start": i, "length": 1, "text": "la\n" if i % 4 == 3 else "la "}
                for i in range(8)
            ]
        )
        results = [10, 20, 30, 40, None, None, 200, None]
        self.score = self.nalan.post(
            "/api/scores", {"song": self.song.id, "mode": "play", "results": results}, format="json"
        ).data["id"]

    def tip(self, client=None):
        return (client or self.nalan).post(f"/api/scores/{self.score}/coach")

    def test_analysis(self):
        rows = analyze(Score.objects.get(pk=self.score))
        self.assertEqual([row["hit_percent"] for row in rows], [100, 25])
        self.assertEqual([row["average_timing_ms"] for row in rows], [25, 200])
        self.assertEqual(rows[1]["starts_at"], "0:04")

    @override_settings(COACH_KEY="test")
    def test_the_agent_uses_its_tools(self):
        model = FakeModel(
            {"content": None, "tool_calls": [call("get_performance"), call("get_ranking")]},
            {
                "content": "",
                "tool_calls": [
                    call("make_practice_level", first_section=2, last_section=2, speed=0.1)
                ],
            },
            {"content": "<think>hm</think>**Nice** start. The part at 0:04 needs work."},
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            data = self.tip().data
            again = self.tip().data
        self.assertEqual(data["text"], "Nice start. The part at 0:04 needs work.")
        self.assertTrue(data["by_agent"])
        self.assertEqual(data["steps"], ["get_performance", "get_ranking", "make_practice_level"])
        self.assertEqual(data["practice"]["title"], "Practice: Scale")
        self.assertEqual(data["practice"]["composer"], "Part 2, 50% speed")
        self.assertEqual(again["id"], data["id"])
        results = [json.loads(m["content"]) for m in model.seen[-1] if m["role"] == "tool"]
        self.assertEqual(results[0]["weakest_section"], 2)
        self.assertEqual(results[1], {"place": 1, "players": 1, "points_to_next_place": 0})

    @override_settings(COACH_KEY="test")
    def test_a_practice_level_must_be_real(self):
        claim = "Nice rhythm. I've built a slower practice level for you."
        model = FakeModel(
            {"tool_calls": [call("get_performance")]},
            {"content": claim},
            {"tool_calls": [call("make_practice_level", first_section=2, last_section=2, speed=1)]},
            {"content": claim},
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            data = self.tip().data
        self.assertEqual(data["text"], claim)
        self.assertIsNotNone(data["practice"])
        self.assertEqual(model.seen[2][-1]["content"], agent.REMINDER)

    @override_settings(COACH_KEY="test")
    def test_a_repeated_false_claim_is_removed(self):
        claim = "Nice rhythm. I've built a slower practice level for you."
        model = FakeModel(
            {"tool_calls": [call("get_performance")]}, {"content": claim}, {"content": claim}
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            data = self.tip().data
        self.assertEqual((data["text"], data["practice"]), ("Nice rhythm.", None))

    def test_only_false_claims_are_removed(self):
        for text, claimed in (
            ("You mastered this practice level. Go back to the full song.", False),
            ("A slower level is ready.", True),
            ("Try it a little slower next time.", False),
            ("I put together a practice track.", True),
        ):
            self.assertEqual(agent.split_claims(text)[1], claimed, text)

    def test_a_practice_level_of_a_practice_level_keeps_the_score(self):
        practice = self.tip().data["practice"]
        score = self.nalan.post(
            "/api/scores",
            {"song": practice["id"], "mode": "play", "results": [None] * len(practice["notes"])},
            format="json",
        ).data
        second = self.nalan.post(f"/api/scores/{score['id']}/coach").data["practice"]
        self.assertEqual(second["title"], "Practice: Scale")
        self.assertTrue(Score.objects.filter(pk=score["id"]).exists())

    @override_settings(COACH_KEY="test")
    def test_wrong_tool_calls_do_not_break_the_agent(self):
        model = FakeModel(
            {
                "tool_calls": [
                    call("delete_everything"),
                    call("make_practice_level", speed="fast"),
                    {"id": "x", "function": {"name": "get_performance", "arguments": "{broken"}},
                ]
            },
            {"content": "Well done."},
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            data = self.tip().data
        self.assertEqual((data["text"], data["steps"]), ("Well done.", ["get_performance"]))
        self.assertIsNone(data["practice"])

    @override_settings(COACH_KEY="test", COACH_URL="http://127.0.0.1:9")
    def test_a_simple_tip_when_the_service_is_down(self):
        with self.assertLogs("game.coach.agent", "WARNING"):
            data = self.tip().data
        self.assertFalse(data["by_agent"])
        self.assertIn("The part at 0:04 was the hardest, with 1 of 4 notes.", data["text"])
        self.assertEqual(data["practice"]["composer"], "Part 2, 70% speed")

    def test_practice_levels_are_private_and_replaced(self):
        self.tip()
        first = Song.objects.get(slug__startswith=Song.PRACTICE)
        titles = lambda client: [song["title"] for song in client.get("/api/songs").data]  # noqa: E731
        self.assertIn("Practice: Scale", titles(self.nalan))
        self.assertNotIn("Practice: Scale", titles(self.sign_up("other")))
        self.assertNotIn("Practice: Scale", titles(self.client))
        CoachTip.objects.all().delete()
        self.tip()
        self.assertFalse(Song.objects.filter(pk=first.pk).exists())
        self.assertEqual(Song.objects.filter(slug__startswith=Song.PRACTICE).count(), 1)

    @override_settings(COACH_KEY="test")
    def test_the_player_can_ask_questions(self):
        path = f"/api/scores/{self.score}/questions"
        model = FakeModel(
            {"content": "Hits went well.", "tool_calls": [call("get_performance")]},
            {"content": "You did well."},
            {"content": "Play the part at 0:04 slowly."},
        )
        with patch.object(agent.run_agent, "__defaults__", (model,)):
            self.tip()
            response = self.nalan.post(path, {"question": "What should I practise?"}, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        self.assertEqual(response.data["text"], "Play the part at 0:04 slowly.")
        self.assertEqual(response.data["question"], "What should I practise?")
        said = [(message["role"], message["content"]) for message in model.seen[-1]]
        self.assertEqual(
            said[1:],
            [
                ("user", "I just finished a song. How did I do?"),
                ("assistant", "You did well."),
                ("user", "What should I practise?"),
            ],
        )
        self.assertEqual(self.tip().data["text"], "You did well.")
        for wrong in ({}, {"question": ""}, {"question": "x" * 301}):
            self.assertEqual(self.nalan.post(path, wrong, format="json").status_code, 400)
        self.assertEqual(
            self.sign_up("other").post(path, {"question": "x"}, format="json").status_code, 404
        )

    def test_questions_need_the_ai_service(self):
        path = f"/api/scores/{self.score}/questions"
        response = self.nalan.post(path, {"question": "How did I do?"}, format="json")
        self.assertEqual(response.status_code, 503)
        self.assertIn("right now", response.data["detail"])

    def test_only_the_player_gets_the_tip(self):
        self.assertEqual(self.tip(self.sign_up("other")).status_code, 404)
        self.assertEqual(self.tip(self.client).status_code, 401)
        Score.objects.update(results=[])
        self.assertEqual(self.tip().status_code, 400)

    def test_voice(self):
        path = f"/api/coach/{self.tip().data['id']}/voice"
        self.assertEqual(self.nalan.get(path).status_code, 503)
        with (
            self.settings(SPEECH_KEY="key", SPEECH_REGION="westeurope"),
            patch.object(speech.urllib.request, "urlopen") as urlopen,
        ):
            urlopen.return_value.__enter__.return_value.read.return_value = b"sound"
            response = self.nalan.get(path)
            request = urlopen.call_args.args[0]
        self.assertEqual((response.content, response["Content-Type"]), (b"sound", "audio/mpeg"))
        self.assertIn("westeurope.tts.speech.microsoft.com", request.full_url)
        self.assertIn(b"The part at 0:04", request.data)
        self.assertEqual(self.sign_up("other").get(path).status_code, 404)
