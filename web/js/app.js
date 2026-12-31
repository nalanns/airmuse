import { api, getToken, setToken } from "./api.js";
import { Coach } from "./coach.js";
import { $, el, rankingRow, show } from "./dom.js";
import { DemoGame, PlayGame, SingGame } from "./games.js";
import { HandTracker } from "./hands.js";
import { openMicrophone } from "./microphone.js";
import { savePlay } from "./play-log.js";
import { drawQr } from "./qr.js";
import { QuickTracker } from "./quick-tracker.js";
import { RecordView } from "./record-view.js";
import { Board, hasTiles } from "./board.js";
import { RoomClient } from "./room-client.js";
import { useOldRules } from "./scoring.js";
import { groupsOn, shelfOf, songRows } from "./song-list.js";
import { audioTime, openInstrument, unlockSound, useRealSounds } from "./sound.js";

const QR_POLL_MS = 1500;
const SHELVES = ["songs", "practice"];
const OWN = "own-";
const LEVELS = { 0: "My song", 1: "Easy", 2: "Medium", 3: "Hard" };
const HELP = {
  play: [
    ["Right hand", "move it up and down to the row of the note"],
    ["Pinch", "touch thumb and index finger when the note reaches the line"]
  ],
  leftHand: [
    ["Right hand", "move it up and down to the row of the note"],
    ["Pinch", "touch thumb and index finger when the note reaches the line"],
    ["Left hand", "show 1, 2 or 3 fingers when the screen says so"],
    ["Sharp and flat", "open the left little finger or thumb"]
  ],
  sing: [
    ["Sing", "each word while it crosses the line"],
    ["Hold", "it as long as its bar"],
    ["Any key", "is fine, the game follows your voice"],
    ["First note", "you hear it once before the song starts"]
  ],
  rhythm: [
    ["Sing", "each word while it crosses the line"],
    ["Rhythm", "is what counts here, not the melody"],
    ["Headphones", "keep the band out of the microphone"]
  ]
};

const NEW = !new URLSearchParams(location.search).has("old");
if (NEW) useRealSounds();
else useOldRules();
const tracker = NEW ? new QuickTracker($("video")) : new HandTracker($("video"));
const state = { username: null, songs: [], song: null, tab: "play", mode: null, game: null, room: null };
let poll = 0;
let toastTimer = 0;

function toast(text) {
  $("toast").textContent = text;
  $("toast").hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $("toast").hidden = true; }, 5000);
}

async function guard(action) {
  try {
    return await action();
  } catch (error) {
    if (error.status === 401 && state.username) signOut();
    toast(error.message);
    return undefined;
  }
}

function deviceMessage(error, device) {
  if (error.name === "NotAllowedError") return `Allow the ${device} in the browser, then try again.`;
  if (error.name === "NotFoundError") return `No ${device} was found.`;
  if (!navigator.mediaDevices) return `The ${device} works only on localhost or an https address.`;
  return `The ${device} could not start: ${error.message}`;
}

function signIn({ token, username }) {
  clearTimeout(poll);
  poll = 0;
  setToken(token);
  state.username = username;
  $("who").textContent = username;
  $("top").hidden = false;
  return openHome();
}

function signOut() {
  leaveStage();
  board.close();
  setToken(null);
  state.username = null;
  state.song = null;
  $("top").hidden = true;
  openLogin();
}

function openLogin() {
  show("login");
  chooseLogin(false);
}

function chooseLogin(withAccount) {
  $("account").hidden = !withAccount;
  $("qr-login").hidden = withAccount;
  $("login-switch").textContent = withAccount ? "Use the QR code" : "Sign in without the phone";
  clearTimeout(poll);
  poll = 0;
  if (!withAccount) newLoginCode();
}

async function newLoginCode() {
  const login = await guard(() => api.post("auth/qr"));
  if (!login) return;
  const address = await publicAddress();
  drawQr($("qr"), `${address}/?login=${login.code}`);
  const deadline = Date.now() + (login.expires_in - 5) * 1000;
  const check = async () => {
    const mine = poll;
    if (Date.now() > deadline) return newLoginCode();
    const answer = await api.post(`auth/qr/${login.code}/claim`, { secret: login.secret }).catch(error => error);
    if (poll !== mine) return undefined;
    if (answer.status === "approved") return signIn(answer);
    if (answer.status === 410) return newLoginCode();
    poll = setTimeout(check, QR_POLL_MS);
    return undefined;
  };
  clearTimeout(poll);
  poll = setTimeout(check, QR_POLL_MS);
}

const recordView = new RecordView({
  deviceMessage,
  onError: error => {
    if (error.status === 401) signOut();
    toast(error.message);
  },
  onSaved: song => {
    state.song = song;
    openHome();
  }
});

const coach = new Coach({
  onError: error => toast(error.message),
  onPractice: song => {
    state.song = song;
    musicCache.clear();
    prepare(state.mode);
  }
});

let creating = false;
function chooseAccount(create) {
  creating = create;
  $("account-title").textContent = create ? "Create an account" : "Sign in";
  $("account-submit").textContent = create ? "Create account" : "Sign in";
  $("account-switch").textContent = create ? "I already have an account" : "Create an account";
  $("password").autocomplete = create ? "new-password" : "current-password";
}

async function openHome() {
  show("home");
  const songs = await guard(() => api.get("songs"));
  if (!songs) return;
  state.songs = songs;
  if (NEW) {
    if (!state.opened) {
      state.opened = true;
      if (board.resume(songs)) return;
    }
    openShelf(state.song && songs.some(song => song.id === state.song.id) ? shelfOf(state.song) : "songs");
    return;
  }
  $("songs").replaceChildren(...songs.map(song => {
    const button = el("button", { onclick: () => selectSong(song) },
      el("b", { textContent: song.title }),
      el("small", { textContent: song.author && !song.composer ? `Recorded by ${song.author}` : song.composer }),
      el("span", { className: "level", textContent: song.author ? "" : LEVELS[song.level] }));
    button.dataset.song = song.id;
    return el("li", {}, button);
  }));
  const current = songs.find(song => song.id === state.song?.id) ?? songs[0];
  if (current) selectSong(current);
}

function openShelf(shelf) {
  $("songs-heading").hidden = true;
  $("shelves").hidden = false;
  for (const name of SHELVES) {
    const count = state.songs.filter(song => shelfOf(song) === name).length;
    $(`shelf-${name}`).setAttribute("aria-selected", String(name === shelf));
    $(`shelf-${name}`).querySelector("span").textContent = count || "";
  }
  $("record-open").hidden = true;
  $("songs").replaceChildren(...songRows(shelf, state.songs, selectSong));
  const here = state.songs.filter(song => shelfOf(song) === shelf);
  const current = here.find(song => song.id === state.song?.id) ?? groupsOn(shelf, state.songs)[0]?.songs[0];
  if (current) selectSong(current);
}

const hasWords = song => song.notes.some(note => note.text);
const canEditWords = song => song.author === state.username || song.slug.startsWith(OWN);

function selectSong(song) {
  state.song = song;
  for (const button of $("songs").querySelectorAll("button")) {
    button.setAttribute("aria-pressed", String(button.dataset.song === String(song.id)));
  }
  $("song-title").textContent = song.title;
  $("song-info").textContent = `${song.notes.length} notes, ${Math.round(song.duration)} seconds`;
  $("sing-info").textContent = song.can_sing
    ? (hasWords(song) ? "with your voice" : "add the words or hum it")
    : "this file has no voice part";
  $("song-delete").hidden = song.author !== state.username;
  $("song-words").hidden = !canEditWords(song);
  $("song-words").textContent = hasWords(song) ? "Change the words" : "Add the words";
  $("sing").disabled = !song.can_sing;
  loadRanking($("leaderboard"), state.tab);
}

async function loadRanking(list, mode) {
  for (const name of ["play", "sing"]) $(`tab-${name}`).setAttribute("aria-selected", String(name === state.tab));
  const song = state.song;
  const data = await guard(() => api.get(`songs/${song.id}/leaderboard?mode=${mode}`));
  if (!data || state.song !== song) return undefined;
  const rows = data.rows.map(row => rankingRow(row.rank, row.username, row.points, row.username === state.username));
  if (data.me && data.me.rank > data.rows.length) {
    rows.push(rankingRow(data.me.rank, data.me.username, data.me.points, true));
  }
  if (!rows.length) rows.push(el("li", { className: "empty", textContent: "No scores yet. Be the first." }));
  list.replaceChildren(...rows);
  return data.me;
}

function leaveStage() {
  recordView.close();
  coach.hide();
  state.game?.stop();
  state.game = null;
  state.backing?.stop();
  state.backing = null;
  state.room?.close();
  state.room = null;
  tracker.stop();
}

function openStage(mode, title) {
  show("stage");
  state.mode = mode;
  $("result").hidden = true;
  $("ready").hidden = true;
  $("side-title").textContent = title;
  $("points").textContent = "0";
  $("video").hidden = mode !== "play";
  $("canvas").getContext("2d").clearRect(0, 0, $("canvas").width, $("canvas").height);
}

const musicCache = new Map();
function loadMusic(id) {
  if (!musicCache.has(id)) {
    musicCache.set(id, api.get(`songs/${id}/music`).catch(() => {
      musicCache.delete(id);
      return undefined;
    }));
  }
  return musicCache.get(id);
}

function showHelp() {
  let help = state.mode;
  if (help === "sing" && state.song.free_pitch) help = "rhythm";
  if (help === "play" && $("left-hand").checked) help = "leftHand";
  $("ready-help").replaceChildren(...HELP[help].map(([name, text]) =>
    el("li", {}, el("b", { textContent: name }), ` ${text}`)));
}

async function prepare(mode) {
  openStage(mode, state.song.title);
  $("side-list-title").textContent = "Ranking";
  loadRanking($("side-list"), mode);
  $("ready-title").textContent = mode === "play" ? "Play with your hands" : "Sing the song";
  showHelp();
  $("left-choice").hidden = mode !== "play";
  $("guide-choice").hidden = mode !== "sing" || state.song.free_pitch;
  $("ready-words").hidden = mode !== "sing" || hasWords(state.song) || !canEditWords(state.song);
  $("music-choice").hidden = !state.song.has_music;
  $("ready").hidden = false;
  $("ready-start").disabled = false;
  $("ready-status").textContent = "";
  loadMusic(state.song.id);
  if (mode === "play") await prepareCamera($("ready-status"), $("ready-start"));
}

async function prepareCamera(status, button) {
  button.disabled = true;
  status.textContent = "Starting the camera and hand tracking…";
  try {
    await tracker.start();
    status.textContent = "Camera is ready.";
    return true;
  } catch (error) {
    status.textContent = deviceMessage(error, "camera");
    return false;
  } finally {
    button.disabled = false;
  }
}

async function startSolo() {
  const { mode, song } = state;
  $("ready-start").disabled = true;
  try {
    await unlockSound();
    const options = {
      notes: song.notes,
      music: $("music").checked ? await loadMusic(song.id) : undefined,
      bpm: song.bpm,
      onPoints: points => { $("points").textContent = points; },
      onEnd: round => finishSolo(mode, song, round)
    };
    if (mode === "play") {
      if (!tracker.landmarker || !$("video").srcObject) {
        if (!await prepareCamera($("ready-status"), $("ready-start"))) return;
      }
      tracker.oneHand = !$("left-hand").checked;
      tracker.frames = [];
      state.game = new PlayGame($("canvas"), { tracker, leftHand: $("left-hand").checked, ...options });
      state.played = state.game;
    } else {
      $("ready-status").textContent = "Starting the microphone…";
      const microphone = await openMicrophone();
      state.game = new SingGame($("canvas"), { microphone, guide: $("guide").checked && !song.free_pitch, freePitch: song.free_pitch, ...options });
    }
    $("ready").hidden = true;
    $("result").hidden = true;
    coach.hide();
    $("points").textContent = "0";
  } catch (error) {
    $("ready").hidden = false;
    $("ready-status").textContent = deviceMessage(error, mode === "play" ? "camera" : "microphone");
  } finally {
    $("ready-start").disabled = false;
  }
}

function describe(mode, round) {
  const parts = [`${round.accuracy}% of notes hit`];
  if (mode === "play" && round.averageError !== null) {
    const error = round.averageError;
    parts.push(Math.abs(error) < 15 ? "right on time" : `${Math.abs(error)} ms ${error > 0 ? "late" : "early"} on average`);
  }
  return parts.join(", ");
}

async function finishSolo(mode, song, round) {
  state.game = null;
  if (NEW && mode === "play") savePlay(song, state.played, tracker);
  $("result-song").textContent = song.title;
  $("result-points").textContent = round.points;
  $("result-detail").textContent = describe(mode, round);
  $("result-note").textContent = "Saving…";
  coach.hide();
  $("result").hidden = false;
  const saved = await guard(() => api.post("scores", { song: song.id, mode, results: round.results }));
  if (!saved) {
    $("result-note").textContent = "The score was not saved.";
    return;
  }
  if (NEW) coach.offer(saved.id);
  const me = await loadRanking($("side-list"), mode);
  const rank = me ? `You are number ${me.rank}.` : "";
  $("result-note").textContent = saved.personal_best ? `New personal best! ${rank}` : rank;
}

function openRoom(withHands) {
  state.room?.close();
  const song = state.song;
  $("host-plays").checked = withHands;
  $("host-camera").textContent = "";
  state.room = new RoomClient({ type: "create", token: getToken(), song: song.id, play: withHands }, {
    state: showRoom,
    players: message => showPlayers(message.players),
    error: toast,
    online: online => { if (!online) toast("Connection lost. Reconnecting…"); }
  });
  show("lobby");
  if (withHands) prepareCamera($("host-camera"), $("room-start"));
}

async function publicAddress() {
  const config = await api.get("config").catch(() => null);
  return config?.public_url || location.origin;
}

const board = new Board({ address: publicAddress, onLeave: () => openHome(), onError: toast });

async function showLobby(room) {
  show("lobby");
  loadMusic(room.song.id).then(music => { state.roomMusic = music; });
  $("room-code").textContent = room.code;
  $("room-song").textContent = room.song.title;
  const address = await publicAddress();
  drawQr($("room-qr"), `${address}/join.html?room=${room.code}`);
  $("room-link").textContent = `${address.replace(/^https?:\/\//, "")}/join.html`;
}

function showRoom(room) {
  state.roomSong = room.song;
  if (room.status === "playing") {
    if (!state.game && !state.backing) startRoomSong(room);
  } else if (room.status === "finished") {
    finishRoomSong(room);
  } else {
    showLobby(room);
  }
  showPlayers(room.players);
}

function showPlayers(players) {
  $("room-count").textContent = players.length === 1 ? "1 player" : `${players.length} players`;
  $("room-players").replaceChildren(...players.map(player =>
    el("li", { className: player.online ? "" : "away", textContent: player.name })));
  const guests = players.length - (state.room?.playerId === null ? 0 : 1);
  $("host-plays").disabled = guests > 0;
  if (state.mode !== "room") return;
  $("side-list").replaceChildren(...players.map((player, index) =>
    rankingRow(index + 1, player.name, player.points, player.id === state.room?.playerId, !player.online)));
}

function startRoomSong(room) {
  openStage("room", room.song.title);
  $("side-list-title").textContent = "Live ranking";
  const client = state.room;
  const clock = client.clockFor(room.start_at);
  const playing = client.playerId !== null;
  $("video").hidden = !playing;
  $("points").hidden = !playing;
  const roomMusic = state.roomMusic;
  const startAt = audioTime() - clock(performance.now());
  state.backing = openInstrument(playing ? -20 : -8);
  for (const note of room.song.notes) {
    const at = startAt + note.start;
    if (at > audioTime()) state.backing.play(note.midi, note.length * 0.9, at);
  }
  if (!playing) {
    state.game = new DemoGame($("canvas"), {
      clock,
      notes: room.song.notes,
      music: roomMusic,
      bpm: room.song.bpm,
      onEnd: () => { state.game = null; }
    });
    return;
  }
  state.game = new PlayGame($("canvas"), {
    tracker,
    clock,
    notes: room.song.notes,
    music: roomMusic,
    bpm: room.song.bpm,
    onPoints: points => { $("points").textContent = points; },
    onNote: hit => client.send({ type: "note", index: hit.index, error_ms: hit.error }),
    onEnd: round => {
      state.game = null;
      api.post("scores", { song: room.song.id, mode: "play", results: round.results })
        .catch(error => toast(error.message));
    }
  });
}

function finishRoomSong(room) {
  if (state.mode !== "room") return;
  state.backing?.stop();
  state.backing = null;
  const [winner] = room.players;
  $("result-song").textContent = "The winner is";
  $("result-points").textContent = winner ? winner.name : "";
  $("result-detail").textContent = winner ? `${winner.points} points, ${winner.accuracy}% of notes hit` : "";
  $("result-note").textContent = "";
  $("result").hidden = false;
}

function goHome() {
  leaveStage();
  board.close();
  state.mode = null;
  $("points").hidden = false;
  openHome();
}

$("login-switch").onclick = () => chooseLogin($("account").hidden);
$("account-switch").onclick = () => chooseAccount(!creating);
$("account").onsubmit = event => {
  event.preventDefault();
  guard(async () => {
    const data = { username: $("username").value.trim(), password: $("password").value };
    const session = await api.post(creating ? "auth/register" : "auth/login", data);
    $("password").value = "";
    await signIn(session);
  });
};
$("logout").onclick = async () => {
  await api.post("auth/logout").catch(() => null);
  signOut();
};
$("brand").onclick = goHome;
$("play").onclick = () => prepare("play");
$("sing").onclick = () => prepare("sing");
$("host").onclick = async () => {
  if (NEW && await hasTiles()) return board.open(state.songs, state.song);
  await unlockSound();
  openRoom(true);
};
for (const name of ["play", "sing"]) {
  $(`tab-${name}`).onclick = () => {
    state.tab = name;
    loadRanking($("leaderboard"), name);
  };
}
$("ready-start").onclick = startSolo;
$("left-hand").onchange = showHelp;
$("again").onclick = async () => {
  if (state.mode === "room") {
    state.room.send({ type: "song", song: state.roomSong.id });
    return;
  }
  await startSolo();
};
$("back").onclick = goHome;
$("record-back").onclick = goHome;
$("record-open").onclick = () => {
  show("record");
  recordView.open();
};
function openWords() {
  leaveStage();
  show("record");
  recordView.open(state.song);
}
$("song-words").onclick = openWords;
$("ready-words").onclick = openWords;
$("song-delete").onclick = () => {
  if (!confirm(`Delete ${state.song.title} and its scores?`)) return;
  guard(async () => {
    await api.delete(`songs/${state.song.id}`);
    await openHome();
  });
};
$("quit").onclick = goHome;
$("host-plays").onchange = event => {
  if (!event.target.checked) tracker.stop();
  openRoom(event.target.checked);
};
$("room-start").onclick = () => state.room.send({ type: "start" });
$("room-leave").onclick = goHome;

const onPhone = () =>
  matchMedia("(hover: none) and (pointer: coarse)").matches && Math.min(screen.width, screen.height) < 600;

async function begin() {
  const code = new URLSearchParams(location.search).get("login");
  if (code) return location.replace(`login.html?code=${encodeURIComponent(code)}`);
  if (NEW && onPhone() && await hasTiles()) return location.replace("tiles/");
  if (!getToken()) return openLogin();
  const user = await api.get("me").catch(error => error);
  if (user.username) return signIn({ token: getToken(), username: user.username });
  if (user.status === 401) setToken(null);
  else toast(user.message);
  return openLogin();
}

if (!NEW) $("brand").textContent = "AirMuse old";
document.body.classList.toggle("new", NEW);
for (const name of SHELVES) {
  $(`shelf-${name}`).append(el("span"));
  $(`shelf-${name}`).onclick = () => openShelf(name);
}
begin();
