import { api } from "./api.js";

const LOCAL = ["localhost", "127.0.0.1"];
const short = value => Math.round(value * 10000) / 10000;

export async function savePlay(song, game, tracker) {
  if (!LOCAL.includes(location.hostname) || !tracker.frames.length) return;
  await api.post("play-recordings", {
    song: song.slug,
    aspect: short(tracker.video.videoWidth / tracker.video.videoHeight),
    frames: tracker.frames.map(({ now, hand }) => ({
      time: short(game.clock(now)),
      points: hand && hand.flatMap(point => [short(point.x), short(point.y)])
    })),
    pinches: game.pinches.map(({ time, lane }) => ({ time: short(time), lane })),
    notes: game.round.notes.map((note, index) => ({
      start: note.start, lane: game.lanes?.[index] ?? -1, state: note.state, error: note.error ?? null
    }))
  }).catch(() => null);
}
