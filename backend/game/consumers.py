import asyncio
import json
import time

from channels.db import database_sync_to_async
from channels.generic.websocket import AsyncWebsocketConsumer

from .models import SessionToken, Song
from .rooms import PLAYING, RoomError, registry

BROADCAST_INTERVAL = 0.25
connections = {}
pending = {}


@database_sync_to_async
def find_user(key):
    token = SessionToken.find(str(key))
    return token.user.username if token else None


@database_sync_to_async
def find_song(song_id):
    song = Song.objects.filter(pk=song_id).first() if isinstance(song_id, int) else None
    if song is None:
        raise RoomError("This song does not exist.")
    return {"id": song.id, "title": song.title, "bpm": song.bpm, "notes": song.notes}


async def broadcast(room, message):
    text = json.dumps(message)
    sockets = list(connections.get(room.code, ()))
    sends = [socket.send(text_data=text) for socket in sockets]
    await asyncio.gather(*sends, return_exceptions=True)


async def broadcast_ranking(room):
    await asyncio.sleep(BROADCAST_INTERVAL)
    pending.pop(room.code, None)
    await broadcast(room, {"type": "players", "players": room.ranking()})


def schedule_ranking(room):
    if room.code not in pending:
        pending[room.code] = asyncio.create_task(broadcast_ranking(room))


async def finish_later(room, start_at):
    await asyncio.sleep(max(0, room.end_at - time.time()))
    if room.status == PLAYING and room.start_at == start_at:
        room.finish()
        await broadcast(room, room.snapshot())


class RoomConsumer(AsyncWebsocketConsumer):
    room = None
    player = None
    hosting = False

    async def receive(self, text_data=None, bytes_data=None):
        try:
            message = json.loads(text_data or "")
            handler = getattr(self, f"on_{message['type']}", None)
        except (ValueError, KeyError, TypeError):
            return await self.fail("Unknown message.")
        if handler is None:
            return await self.fail("Unknown message.")
        try:
            await handler(message)
        except RoomError as error:
            await self.fail(str(error))

    async def disconnect(self, code):
        if self.room is None:
            return
        sockets = connections.get(self.room.code, set())
        sockets.discard(self)
        if not sockets:
            connections.pop(self.room.code, None)
        if self.player and not any(socket.player is self.player for socket in sockets):
            self.player.online = False
            schedule_ranking(self.room)

    async def reply(self, message):
        await self.send(text_data=json.dumps(message))

    async def fail(self, detail):
        await self.reply({"type": "error", "detail": detail})

    async def enter(self, room):
        if self.room is not None:
            raise RoomError("You are already in a room.")
        self.room = room
        connections.setdefault(room.code, set()).add(self)

    def require_host(self):
        if not self.hosting:
            raise RoomError("Only the host can do this.")

    async def on_ping(self, message):
        await self.reply({"type": "pong", "t": message.get("t"), "now": time.time()})

    async def on_create(self, message):
        username = await find_user(message.get("token"))
        if username is None:
            raise RoomError("Please sign in again.")
        room = registry.create(
            await find_song(message.get("song")), solo=message.get("solo") is True
        )
        await self.enter(room)
        self.hosting = True
        if message.get("play"):
            self.player = room.host_player = room.add_player(username)
        await self.reply(
            {
                "type": "created",
                "key": room.host_key,
                "player_id": self.player.id if self.player else None,
            }
        )
        await self.reply(room.snapshot())

    async def on_join(self, message):
        room = registry.get(message.get("code"))
        player = room.add_player(message.get("name"))
        await self.enter(room)
        self.player = player
        await self.reply({"type": "joined", "key": player.key, "player_id": player.id})
        await self.reply(room.snapshot())
        schedule_ranking(room)

    async def on_resume(self, message):
        room = registry.get(message.get("code"))
        key = message.get("key")
        hosting = room.is_host(key)
        player = room.host_player if hosting else room.find_player(key)
        await self.enter(room)
        self.hosting = hosting
        self.player = player
        if player:
            player.online = True
        await self.reply(
            {
                "type": "created" if hosting else "joined",
                "key": key,
                "player_id": player.id if player else None,
            }
        )
        await self.reply(room.snapshot())
        schedule_ranking(room)

    async def on_song(self, message):
        self.require_host()
        self.room.choose_song(await find_song(message.get("song")))
        await broadcast(self.room, self.room.snapshot())

    async def on_start(self, message):
        self.require_host()
        start_at = self.room.start()
        await broadcast(self.room, self.room.snapshot())
        self.room.timer = asyncio.create_task(finish_later(self.room, start_at))

    def require_player(self):
        if self.player is None:
            raise RoomError("Join the room first.")

    async def on_begin(self, message):
        self.require_player()
        self.room.begin(self.player)
        schedule_ranking(self.room)

    async def on_wrong(self, message):
        self.require_player()
        if self.room.wrong(self.player):
            schedule_ranking(self.room)

    async def on_end(self, message):
        self.require_player()
        if self.room.end(self.player, message.get("results"), message.get("wrong")):
            schedule_ranking(self.room)

    async def on_note(self, message):
        self.require_player()
        if self.room.record(self.player, message.get("index"), message.get("error_ms")):
            schedule_ranking(self.room)
