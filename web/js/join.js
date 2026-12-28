import { $, rankingRow, show } from "./dom.js";
import { drawButtons } from "./draw.js";
import { buttonsFor } from "./music.js";
import { RoomClient } from "./room-client.js";
import { PlayRound } from "./scoring.js";

const SAVED = "airmuse-room";
const canvas = $("pads");
const ctx = canvas.getContext("2d");
const pressed = [false, false, false, false];
let client = null;
let game = null;
let wakeLock = null;
let toastTimer = 0;

const memory = {
  read() {
    try {
      return JSON.parse(sessionStorage.getItem(SAVED));
    } catch {
      return null;
    }
  },
  write(value) {
    try {
      if (value) sessionStorage.setItem(SAVED, JSON.stringify(value));
      else sessionStorage.removeItem(SAVED);
    } catch {
      return;
    }
  }
};

function toast(text) {
  $("toast").textContent = text;
  $("toast").hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $("toast").hidden = true; }, 4000);
}

async function keepAwake() {
  try {
    wakeLock = await navigator.wakeLock?.request("screen");
  } catch {
    wakeLock = null;
  }
}

function enter(first) {
  client?.close();
  let entered = false;
  client = new RoomClient(first, {
    joined: () => { entered = true; },
    state: showState,
    players: message => showRank(message.players),
    online: online => { if (!online) toast("Connection lost. Reconnecting…"); },
    error: detail => {
      toast(detail);
      if (entered) return;
      client.close();
      memory.write(null);
      show("enter");
    }
  });
}

function showState(room) {
  memory.write({ code: room.code, key: client.key });
  $("waiting-song").textContent = room.song.title;
  if (room.status === "playing") startGame(room);
  else {
    game = null;
    show(room.status === "finished" ? "ended" : "waiting");
  }
  showRank(room.players);
}

function ordinal(number) {
  const ending = number % 100 > 10 && number % 100 < 14 ? "th" : { 1: "st", 2: "nd", 3: "rd" }[number % 10];
  return `${number}${ending ?? "th"}`;
}

function showRank(players) {
  const index = players.findIndex(player => player.id === client.playerId);
  if (index < 0) return;
  const me = players[index];
  $("my-name").textContent = me.name;
  $("my-rank").textContent = `${index + 1} of ${players.length}`;
  $("end-rank").textContent = index === 0 ? "You won!" : `${ordinal(index + 1)} place`;
  $("end-points").textContent = `${me.points} points, ${me.accuracy}% of notes hit`;
  $("end-list").replaceChildren(...players.slice(0, 5).map((player, i) =>
    rankingRow(i + 1, player.name, player.points, player.id === me.id, !player.online)));
}

function startGame(room) {
  if (game?.startAt === room.start_at) return;
  game = {
    startAt: room.start_at,
    round: new PlayRound(room.song.notes),
    buttons: buttonsFor(room.song.notes)
  };
  show("tapping");
  $("my-points").textContent = "0";
  resize();
  requestAnimationFrame(frame);
}

const songTime = () => client.clockFor(game.startAt)(performance.now());

function frame() {
  if (!game) return;
  const time = songTime();
  game.round.update(time);
  const ratio = devicePixelRatio || 1;
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  drawButtons(ctx, {
    round: game.round, buttons: game.buttons, time, pressed,
    width: canvas.clientWidth, height: canvas.clientHeight
  });
  requestAnimationFrame(frame);
}

function resize() {
  const ratio = devicePixelRatio || 1;
  canvas.width = canvas.clientWidth * ratio;
  canvas.height = canvas.clientHeight * ratio;
}

function press(column) {
  if (!game) return;
  pressed[column] = true;
  setTimeout(() => { pressed[column] = false; }, 120);
  const { round, buttons } = game;
  const hit = round.hit(songTime(), note => buttons[round.notes.indexOf(note)] === column);
  if (!hit) return;
  navigator.vibrate?.(15);
  $("my-points").textContent = round.points;
  client.send({ type: "note", index: hit.index, error_ms: hit.error });
}

canvas.addEventListener("pointerdown", event => {
  event.preventDefault();
  const bounds = canvas.getBoundingClientRect();
  const column = Math.floor((event.clientX - bounds.left) / (bounds.width / 4));
  press(Math.min(3, Math.max(0, column)));
});
addEventListener("resize", () => { if (game) resize(); });
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && client) keepAwake();
});

$("enter-form").onsubmit = event => {
  event.preventDefault();
  keepAwake();
  enter({ type: "join", code: $("code").value.trim().toUpperCase(), name: $("name").value.trim() });
};

const room = new URLSearchParams(location.search).get("room");
const saved = memory.read();
$("code").value = room ?? "";
if (saved && (!room || room === saved.code)) enter({ type: "resume", code: saved.code, key: saved.key });
else if (room) $("name").focus();
