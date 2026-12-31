from unittest import mock

from channels.testing import WebsocketCommunicator
from django.contrib.auth import get_user_model
from django.test import TestCase, TransactionTestCase

from config.asgi import application
from game import rooms
from game.models import SessionToken
from game.rooms import Room, RoomError, RoomRegistry
from game.tests.test_api import make_song

SONG = {
    "id": 1,
    "title": "Scale",
    "bpm": 60,
    "notes": [{"midi": 60 + i, "start": i, "length": 1} for i in range(4)],
}


class RoomTests(TestCase):
    def setUp(self):
        self.room = Room("ABCD", SONG)

    def test_same_names_get_a_number(self):
        names = [self.room.add_player(" nalan ").name for _ in range(3)]
        self.assertEqual(names, ["nalan", "nalan 2", "nalan 3"])

    def test_empty_name_is_rejected(self):
        with self.assertRaises(RoomError):
            self.room.add_player("  ")

    def test_only_first_result_of_a_note_counts(self):
        player = self.room.add_player("nalan")
        self.assertFalse(self.room.record(player, 0, 0))
        self.room.start()
        self.assertTrue(self.room.record(player, 0, 125))
        self.assertFalse(self.room.record(player, 0, 0))
        self.assertEqual(player.points, 79)

    def test_bad_results_are_ignored(self):
        player = self.room.add_player("nalan")
        self.room.start()
        for index, error in ((9, 0), (-1, 0), ("0", 0), (0, "0"), (0, float("nan")), (0, True)):
            self.assertFalse(self.room.record(player, index, error), (index, error))

    def test_ranking_orders_by_points(self):
        first, second = self.room.add_player("a"), self.room.add_player("b")
        self.room.start()
        self.room.record(first, 0, 200)
        self.room.record(second, 0, 0)
        self.assertEqual([row["name"] for row in self.room.ranking()], ["b", "a"])

    def test_a_new_round_clears_the_results(self):
        player = self.room.add_player("nalan")
        self.room.start()
        self.room.record(player, 0, 0)
        self.room.finish()
        self.room.start()
        self.assertEqual(player.points, 0)

    def test_cannot_start_an_empty_room(self):
        with self.assertRaises(RoomError):
            self.room.start()

    def test_solo_players_keep_their_best_round(self):
        room = Room("ABCD", SONG, solo=True)
        player = room.add_player("nalan")
        self.assertFalse(room.record(player, 0, 0))
        room.begin(player)
        self.assertTrue(room.record(player, 0, 0))
        self.assertTrue(room.record(player, 1, None))
        self.assertTrue(room.wrong(player))
        self.assertEqual(room.ranking()[0]["points"], 50)
        self.assertTrue(room.end(player, [0, 0, 0, None], 2))
        self.assertEqual(room.ranking()[0]["points"], 225)
        self.assertEqual(room.ranking()[0]["accuracy"], 75)
        room.begin(player)
        self.assertTrue(room.end(player, [None] * 4, 0))
        self.assertEqual((player.best[0], player.rounds), (225, 2))
        self.assertFalse(room.end(player, [0] * 4, 0))

    def test_solo_results_are_checked(self):
        room = Room("ABCD", SONG, solo=True)
        player = room.add_player("nalan")
        for results, wrong in (([0] * 9, 0), ("x", 0), ([True, "0", 9999, {}], -5), (None, None)):
            room.begin(player)
            self.assertTrue(room.end(player, results, wrong))
            self.assertEqual(player.best[0], 0, results)

    def test_codes_are_found_in_any_case(self):
        registry = RoomRegistry()
        room = registry.create(SONG)
        self.assertIs(registry.get(room.code.lower()), room)
        with self.assertRaises(RoomError):
            registry.get("----")


class RoomSocketTests(TransactionTestCase):
    def setUp(self):
        self.song = make_song(
            notes=[
                {"midi": 60, "start": 0, "length": 0.2},
                {"midi": 62, "start": 0.2, "length": 0.2},
            ]
        )
        user = get_user_model().objects.create_user("nalan", password="secret12")
        self.token = SessionToken.issue(user)

    async def connect(self):
        socket = WebsocketCommunicator(application, "/ws/room")
        connected, _ = await socket.connect()
        self.assertTrue(connected)
        return socket

    async def wait_for(self, socket, kind, check=lambda message: True):
        while True:
            message = await socket.receive_json_from(timeout=5)
            if message["type"] == kind and check(message):
                return message

    async def test_a_whole_round(self):
        host, phone = await self.connect(), await self.connect()
        await host.send_json_to(
            {"type": "create", "token": self.token, "song": self.song.id, "play": True}
        )
        await self.wait_for(host, "created")
        state = await self.wait_for(host, "state")
        await phone.send_json_to({"type": "join", "code": state["code"], "name": "player1"})
        joined = await self.wait_for(phone, "joined")
        await self.wait_for(host, "players", lambda m: len(m["players"]) == 2)

        await phone.send_json_to({"type": "start"})
        self.assertIn("host", (await self.wait_for(phone, "error"))["detail"])

        with mock.patch.object(rooms, "COUNTDOWN", 0), mock.patch.object(rooms, "GRACE", 0.5):
            await host.send_json_to({"type": "start"})
            await self.wait_for(phone, "state", lambda m: m["status"] == "playing")
            await phone.send_json_to({"type": "note", "index": 0, "error_ms": 0})
            await phone.send_json_to({"type": "note", "index": 1, "error_ms": 50})
            await host.send_json_to({"type": "note", "index": 0, "error_ms": 100})
            final = await self.wait_for(host, "state", lambda m: m["status"] == "finished")
        self.assertEqual(
            [(row["name"], row["points"]) for row in final["players"]],
            [("player1", 192), ("nalan", 83)],
        )

        await phone.disconnect()
        await self.wait_for(host, "players", lambda m: not m["players"][0]["online"])
        again = await self.connect()
        await again.send_json_to({"type": "resume", "code": state["code"], "key": joined["key"]})
        self.assertEqual((await self.wait_for(again, "joined"))["player_id"], joined["player_id"])
        await again.disconnect()
        await host.disconnect()

    async def test_players_of_a_solo_room_play_when_they_want(self):
        host, first, second = [await self.connect() for _ in range(3)]
        await host.send_json_to(
            {"type": "create", "token": self.token, "song": self.song.id, "solo": True}
        )
        state = await self.wait_for(host, "state")
        self.assertTrue(state["solo"])
        await host.send_json_to({"type": "start"})
        self.assertIn("own phone", (await self.wait_for(host, "error"))["detail"])
        await host.send_json_to({"type": "begin"})
        self.assertIn("Join", (await self.wait_for(host, "error"))["detail"])

        for socket, name in ((first, "ece"), (second, "berkay")):
            await socket.send_json_to({"type": "join", "code": state["code"], "name": name})
            await self.wait_for(socket, "state")
        total = len(state["song"]["notes"])
        await first.send_json_to({"type": "begin"})
        await first.send_json_to({"type": "note", "index": 0, "error_ms": 0})
        live = await self.wait_for(host, "players", lambda m: m["players"][0]["points"] == 100)
        self.assertEqual(live["players"][0]["progress"], round(100 / total))
        await first.send_json_to({"type": "end", "results": [0] * total, "wrong": 1})
        done = await self.wait_for(host, "players", lambda m: m["players"][0]["rounds"] == 1)
        self.assertEqual(done["players"][0]["points"], 100 * total - 25)
        self.assertNotIn("progress", done["players"][0])

        await host.send_json_to({"type": "song", "song": self.song.id})
        await self.wait_for(first, "state", lambda m: m["players"][0]["points"] == 0)
        for socket in (host, first, second):
            await socket.disconnect()

    async def test_host_can_come_back(self):
        host = await self.connect()
        await host.send_json_to({"type": "create", "token": self.token, "song": self.song.id})
        created = await self.wait_for(host, "created")
        code = (await self.wait_for(host, "state"))["code"]
        await host.disconnect()
        host = await self.connect()
        await host.send_json_to({"type": "resume", "code": code, "key": created["key"]})
        await self.wait_for(host, "created")
        await host.send_json_to({"type": "song", "song": self.song.id})
        await self.wait_for(host, "state")
        await host.disconnect()

    async def test_only_accounts_can_host(self):
        socket = await self.connect()
        await socket.send_json_to({"type": "create", "token": "nope", "song": self.song.id})
        await self.wait_for(socket, "error")
        await socket.disconnect()

    async def test_unknown_messages_get_an_error(self):
        socket = await self.connect()
        for text in ("nope", "[]", '{"type": "nope"}', "{}"):
            await socket.send_to(text_data=text)
            await self.wait_for(socket, "error")
        await socket.send_json_to({"type": "ping", "t": 5})
        self.assertEqual((await self.wait_for(socket, "pong"))["t"], 5)
        await socket.disconnect()
