import math
import secrets
import time

from .models import Mode
from .scoring import play_points, summarize

CODE_LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ"
MAX_PLAYERS = 60
MAX_AGE = 3 * 60 * 60
COUNTDOWN = 5
GRACE = 1.5

LOBBY, PLAYING, FINISHED = "lobby", "playing", "finished"


class RoomError(Exception):
    pass


class Player:
    def __init__(self, player_id, name):
        self.id = player_id
        self.key = secrets.token_urlsafe(16)
        self.name = name
        self.online = True
        self.results = {}

    @property
    def points(self):
        return sum(play_points(error) for error in self.results.values())


class Room:
    def __init__(self, code, song):
        self.code = code
        self.host_key = secrets.token_urlsafe(16)
        self.host_player = None
        self.song = song
        self.players = {}
        self.status = LOBBY
        self.start_at = None
        self.created_at = time.time()

    def add_player(self, name):
        name = " ".join(str(name or "").split())[:20]
        if not name:
            raise RoomError("Enter your name.")
        if len(self.players) >= MAX_PLAYERS:
            raise RoomError("This room is full.")
        taken = {player.name.casefold() for player in self.players.values()}
        base, suffix = name, 2
        while name.casefold() in taken:
            name = f"{base[:17]} {suffix}"
            suffix += 1
        player = Player(len(self.players) + 1, name)
        self.players[player.id] = player
        return player

    def find_player(self, key):
        for player in self.players.values():
            if secrets.compare_digest(player.key, str(key)):
                return player
        raise RoomError("This player is not in the room.")

    def is_host(self, key):
        return secrets.compare_digest(self.host_key, str(key))

    def choose_song(self, song):
        if self.status == PLAYING:
            raise RoomError("Wait until the song ends.")
        self.song = song
        self.status = LOBBY
        for player in self.players.values():
            player.results = {}

    def start(self, now=None):
        if self.status == PLAYING:
            raise RoomError("The song is already playing.")
        if not self.players:
            raise RoomError("Wait for at least one player.")
        for player in self.players.values():
            player.results = {}
        self.status = PLAYING
        self.start_at = (now or time.time()) + COUNTDOWN
        return self.start_at

    @property
    def end_at(self):
        last = self.song["notes"][-1]
        return self.start_at + last["start"] + last["length"] + GRACE

    def record(self, player, index, error_ms):
        if self.status != PLAYING:
            return False
        if not isinstance(index, int) or not 0 <= index < len(self.song["notes"]):
            return False
        if index in player.results:
            return False
        if error_ms is not None and not (
            type(error_ms) in (int, float) and math.isfinite(error_ms)
        ):
            return False
        player.results[index] = error_ms
        return True

    def finish(self):
        self.status = FINISHED

    def ranking(self):
        total = len(self.song["notes"])
        rows = []
        for player in self.players.values():
            results = [player.results.get(index) for index in range(total)]
            points, accuracy = summarize(Mode.PLAY, results)
            rows.append(
                {
                    "id": player.id,
                    "name": player.name,
                    "points": points,
                    "accuracy": accuracy,
                    "online": player.online,
                }
            )
        return sorted(rows, key=lambda row: (-row["points"], row["id"]))

    def snapshot(self):
        return {
            "type": "state",
            "code": self.code,
            "status": self.status,
            "song": self.song,
            "start_at": self.start_at if self.status == PLAYING else None,
            "players": self.ranking(),
        }


class RoomRegistry:
    def __init__(self):
        self.rooms = {}

    def create(self, song):
        now = time.time()
        for code, room in list(self.rooms.items()):
            if now - room.created_at > MAX_AGE:
                del self.rooms[code]
        while True:
            code = "".join(secrets.choice(CODE_LETTERS) for _ in range(4))
            if code not in self.rooms:
                break
        room = self.rooms[code] = Room(code, song)
        return room

    def get(self, code):
        room = self.rooms.get(str(code or "").strip().upper())
        if room is None:
            raise RoomError("There is no room with this code.")
        return room


registry = RoomRegistry()
