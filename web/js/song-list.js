import { el } from "./dom.js";

const OWN = "own-";
const PRACTICE = "practice-";
const ORIGINAL = "AirMuse original";
const LEVELS = { 1: "Easy", 2: "Medium", 3: "Hard" };
const GROUPS = ["Pop and rock", "AirMuse originals", "Classics", "Recorded"];
const EMPTY = {
  practice: "Nothing here yet. Finish a song and ask the coach, it builds a level for you."
};

export function shelfOf(song) {
  return song.slug.startsWith(PRACTICE) ? "practice" : "songs";
}

function groupOf(song) {
  if (song.author) return GROUPS[3];
  if (song.slug.startsWith(OWN)) return GROUPS[0];
  return song.composer === ORIGINAL ? GROUPS[1] : GROUPS[2];
}

export function groupsOn(shelf, songs) {
  const here = songs.filter(song => shelfOf(song) === shelf);
  if (shelf !== "songs") return here.length ? [{ songs: here }] : [];
  return GROUPS.map(name => ({ name, songs: here.filter(song => groupOf(song) === name) }))
    .filter(group => group.songs.length);
}

const minutes = seconds => `${Math.floor(seconds / 60)}:${String(Math.round(seconds) % 60).padStart(2, "0")}`;

function row(song, onSelect) {
  const by = song.author && !song.composer ? `Recorded by ${song.author}` : song.composer;
  const level = LEVELS[song.level];
  const button = el("button", { onclick: () => onSelect(song) },
    el("b", { textContent: song.title.replace(/^Practice: /, "") }),
    el("small", { textContent: by }),
    el("span", { className: "facts" },
      level ? el("i", { className: `pill level-${song.level}`, textContent: level }) : null,
      el("span", { textContent: minutes(song.duration) })));
  button.dataset.song = song.id;
  return el("li", {}, button);
}

export function songRows(shelf, songs, onSelect) {
  const groups = groupsOn(shelf, songs);
  if (!groups.length) return [el("li", { className: "empty", textContent: EMPTY[shelf] })];
  return groups.flatMap(group => [
    ...(group.name ? [el("li", { className: "group", textContent: group.name })] : []),
    ...group.songs.map(song => row(song, onSelect))
  ]);
}
