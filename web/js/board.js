import { getToken } from "./api.js";
import { $, el, show } from "./dom.js";
import { drawQr } from "./qr.js";
import { RoomClient } from "./room-client.js";
import { groupsOn } from "./song-list.js";

const SAVED = "airmuse-board";
const SHOWN = 10;
const MOVE_MS = 450;

export const hasTiles = () =>
  fetch("tiles/index.html", { method: "HEAD" }).then(answer => answer.ok, () => false);

export function boardTitle(players) {
  if (!players.length) return "Nobody is here yet";
  const playing = players.filter(player => player.progress !== undefined).length;
  const here = players.length === 1 ? "1 player" : `${players.length} players`;
  return playing ? `${here}, ${playing} playing now` : here;
}

function readSaved() {
  try {
    return JSON.parse(sessionStorage.getItem(SAVED));
  } catch {
    return null;
  }
}

function writeSaved(value) {
  try {
    if (value) sessionStorage.setItem(SAVED, JSON.stringify(value));
    else sessionStorage.removeItem(SAVED);
  } catch {
    return;
  }
}

export class Board {
  constructor({ address, onLeave, onError }) {
    this.address = address;
    this.onLeave = onLeave;
    this.onError = onError;
    this.client = null;
    this.rows = new Map();
    $("board-leave").onclick = () => {
      this.close();
      onLeave();
    };
    $("board-songs").onchange = () =>
      this.client.send({ type: "song", song: Number($("board-songs").value) });
  }

  open(songs, song) {
    this.start({ type: "create", token: getToken(), song: song.id, solo: true }, songs);
  }

  resume(songs) {
    const saved = readSaved();
    if (!saved) return false;
    this.start({ type: "resume", ...saved }, songs);
    return true;
  }

  start(first, songs) {
    this.client?.close();
    this.rows.clear();
    $("board-list").replaceChildren();
    $("board-songs").replaceChildren(...groupsOn("songs", songs).map(group =>
      el("optgroup", { label: group.name },
        ...group.songs.map(song => el("option", { value: song.id, textContent: song.title })))));
    let entered = false;
    this.client = new RoomClient(first, {
      state: room => {
        entered = true;
        this.showRoom(room);
      },
      players: message => this.showPlayers(message.players),
      online: online => { if (!online) this.onError("Connection lost. Reconnecting…"); },
      error: detail => {
        if (entered || first.type === "create") this.onError(detail);
        if (entered) return;
        this.close();
        this.onLeave();
      }
    });
  }

  async showRoom(room) {
    writeSaved({ code: room.code, key: this.client.key });
    show("board");
    $("board-song").textContent = room.song.title;
    $("board-songs").value = room.song.id;
    $("board-code").textContent = room.code;
    this.showPlayers(room.players);
    const address = await this.address();
    drawQr($("board-qr"), `${address}/tiles/?room=${room.code}`);
    $("board-link").textContent = `${address.replace(/^https?:\/\//, "")}/tiles`;
  }

  showPlayers(players) {
    $("board-count").textContent = boardTitle(players);
    const shown = players.slice(0, SHOWN);
    const before = new Map([...this.rows].map(([id, row]) => [id, row.offsetTop]));
    const rows = shown.map((player, index) => {
      const row = this.rows.get(player.id) ?? this.makeRow(player);
      this.fillRow(row, player, index);
      return row;
    });
    this.rows = new Map(shown.map((player, index) => [player.id, rows[index]]));
    $("board-list").replaceChildren(...rows);
    $("board-more").textContent = players.length > SHOWN ? `and ${players.length - SHOWN} more` : "";
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    for (const [id, row] of this.rows) {
      const moved = before.has(id) ? before.get(id) - row.offsetTop : 0;
      if (moved) row.animate([{ transform: `translateY(${moved}px)` }, { transform: "none" }], { duration: MOVE_MS, easing: "cubic-bezier(.2,.8,.2,1)" });
    }
  }

  makeRow() {
    return el("li", { className: "board-row" },
      el("span", { className: "rank" }),
      el("span", { className: "name" }),
      el("progress", { max: 100 }),
      el("span", { className: "points" }));
  }

  fillRow(row, player, index) {
    const [rank, name, progress, points] = row.children;
    row.classList.toggle("first", index === 0 && player.points > 0);
    row.classList.toggle("away", !player.online);
    rank.textContent = index + 1;
    name.textContent = player.name;
    progress.hidden = player.progress === undefined;
    progress.value = player.progress ?? 0;
    points.textContent = player.points || player.rounds ? player.points : "ready";
  }

  close() {
    this.client?.close();
    this.client = null;
    writeSaved(null);
  }
}
