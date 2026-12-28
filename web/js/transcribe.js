import { detectPitch, toMidi } from "./pitch.js";

const HOP = 0.01;
const FRAME = 1024;
const NEW_NOTE = 0.65;
const NEW_NOTE_FRAMES = 6;
const GAP_FRAMES = 4;
const SHORTEST = 0.09;
const LEGATO = 0.12;
const DIP = 0.45;
const SLIDE = 0.16;
const LOUD = 0.12;
const LARGEST_GAIN = 6;
const LATE_START = 3;

const median = values => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[sorted.length >> 1];
};

function readFrames(samples, rate) {
  const frames = [];
  const hop = Math.round(HOP * rate);
  for (let start = 0; start + FRAME <= samples.length; start += hop) {
    const part = samples.subarray(start, start + FRAME);
    const middle = FRAME >> 1;
    let energy = 0;
    for (let i = middle - 160; i < middle + 160; i++) energy += part[i] * part[i];
    const frequency = detectPitch(part, rate);
    frames.push({
      time: (start + middle) / rate,
      level: Math.sqrt(energy / 320),
      pitch: frequency === null ? null : toMidi(frequency)
    });
  }
  return frames;
}

function smooth(frames) {
  return frames.map((frame, index) => {
    if (frame.pitch === null) return frame;
    const near = frames.slice(Math.max(0, index - 3), index + 4)
      .map(other => other.pitch).filter(pitch => pitch !== null);
    return { ...frame, pitch: median(near) };
  });
}

function tuning(frames) {
  let x = 0, y = 0;
  for (const { pitch, level } of frames) {
    if (pitch === null) continue;
    x += level * Math.cos(2 * Math.PI * pitch);
    y += level * Math.sin(2 * Math.PI * pitch);
  }
  return Math.atan2(y, x) / (2 * Math.PI);
}

function split(frames) {
  const groups = [];
  let group = [], silent = 0, away = [], peak = 0, dipped = false, slid = false;
  const close = () => {
    if (group.length) groups.push({ frames: group, slid });
    group = [];
    slid = false;
    away = [];
    peak = 0;
    dipped = false;
  };
  for (const frame of frames) {
    if (frame.pitch === null) {
      silent++;
      if (silent >= GAP_FRAMES) close();
      continue;
    }
    silent = 0;
    if (group.length) {
      peak = Math.max(peak * 0.995, frame.level);
      if (frame.level < peak * DIP) dipped = true;
      else if (dipped && frame.level > peak * (DIP + 0.25)) close();
    }
    if (group.length > 3) {
      const centre = median(group.slice(-25).map(other => other.pitch));
      if (Math.abs(frame.pitch - centre) > NEW_NOTE) {
        away.push(frame);
        if (away.length >= NEW_NOTE_FRAMES) {
          const moved = away;
          close();
          group = moved;
          slid = true;
          peak = frame.level;
        }
        continue;
      }
      if (away.length) {
        group.push(...away);
        away = [];
      }
    }
    group.push(frame);
    peak = Math.max(peak, frame.level);
  }
  group.push(...away);
  close();
  return groups;
}

function joinSlides(notes) {
  for (let i = 0; i + 1 < notes.length; i++) {
    const note = notes[i], next = notes[i + 1], previous = notes[i - 1];
    if (!next.slid) continue;
    const low = Math.min(previous?.midi ?? note.midi, next.midi);
    const high = Math.max(previous?.midi ?? note.midi, next.midi);
    const passing = note.end - note.start < SLIDE && note.midi >= low && note.midi <= high;
    if (note.midi !== next.midi && !passing) continue;
    next.start = note.start;
    next.slid = note.slid;
    notes.splice(i, 1);
    i = Math.max(-1, i - 2);
  }
}

function louder(samples, rate) {
  const size = Math.round(rate / 20);
  const levels = [];
  for (let start = 0; start + size <= samples.length; start += size) {
    let energy = 0;
    for (let i = start; i < start + size; i++) energy += samples[i] * samples[i];
    levels.push(Math.sqrt(energy / size));
  }
  const loud = levels.sort((a, b) => a - b)[Math.floor(levels.length * 0.9)] ?? 0;
  const gain = Math.min(LARGEST_GAIN, LOUD / Math.max(loud, 1e-6));
  return gain > 1 ? samples.map(sample => sample * gain) : samples;
}

export function transcribe(samples, rate) {
  const frames = smooth(readFrames(louder(samples, rate), rate));
  const offset = tuning(frames);
  const notes = [];
  for (const { frames: group, slid } of split(frames)) {
    const start = group[0].time, end = group.at(-1).time + HOP;
    const trim = Math.floor(group.length * 0.25);
    const steady = group.slice(trim, group.length - Math.floor(trim / 2));
    notes.push({ midi: Math.round(median(steady.map(frame => frame.pitch)) - offset), start, end, slid });
  }
  joinSlides(notes);
  const kept = [];
  for (const note of notes) {
    const previous = kept.at(-1);
    if (note.end - note.start >= SHORTEST) kept.push(note);
    else if (previous && note.start - previous.end < 0.03) previous.end = note.end;
  }
  if (!kept.length) return [];
  const first = kept[0].start;
  return kept.map((note, index) => {
    const next = kept[index + 1];
    const end = next && next.start - note.end < LEGATO ? next.start : note.end;
    const round = value => Math.round(value * 1000) / 1000;
    const start = round(note.start - first);
    return { midi: note.midi, start, length: round(round(end - first) - start) };
  });
}

const VOWELS = /[aeıioöuüâîûyáàéèêëíìïóòôúù]+/giu;
const TURKISH_VOWELS = /[aeıioöuüâîû]/giu;
const TURKISH = /[ıöüşğçİâîû]/iu;
const SILENT = [
  /[^aeiouy\W](e)\W*$/i,
  /[^aeiouysxzcgh\W](e)s\W*$/i,
  /[^aeiouytd\W](e)d\W*$/i,
  /[^aeiouy\W](e)(?:ly|less|ness|ful|ment)\W*$/i,
  /^\W*som(e)[a-z]/i,
  /^\W*ev(e)ry/i
];
const SPOKEN = /[^aeiouyl\W]le[sd]?\W*$|^\W*maybe\W*$/i;
const HIATUS = [/[^tscgx\W]i(?=[aou])/gi, /li(?=en)/gi, /[aeiouy](?=ing)/gi];
const SPOKEN_NOT = /[sd](?=n['’]t)/gi;

function silentPlaces(word) {
  if (SPOKEN.test(word)) return [];
  return SILENT.map(pattern => word.match(pattern))
    .filter(Boolean)
    .map(match => match.index + match[0].indexOf(match[1], match[0].length > 1 ? 1 : 0));
}

function nuclei(word) {
  const cuts = HIATUS.flatMap(pattern => [...word.matchAll(pattern)].map(match => match.index + match[0].length));
  const places = [];
  for (const match of word.matchAll(VOWELS)) {
    let from = match.index;
    const end = from + match[0].length;
    for (const cut of cuts.filter(cut => cut > match.index && cut < end).sort((a, b) => a - b)) {
      places.push([from, cut]);
      from = cut;
    }
    places.push([from, end]);
  }
  const silent = silentPlaces(word);
  const spoken = places.filter(([from, to]) => to - from > 1 || !silent.includes(from));
  for (const match of word.matchAll(SPOKEN_NOT)) spoken.push([match.index + 1, match.index + 2]);
  return (spoken.length ? spoken : places).sort((a, b) => a[0] - b[0]);
}

export function syllables(word, turkish = TURKISH.test(word)) {
  if (!turkish && /[a-z][A-Z]/.test(word)) {
    return word.split(/(?<=[a-z])(?=[A-Z])/).flatMap(part => syllables(part, false));
  }
  const places = turkish
    ? [...word.matchAll(TURKISH_VOWELS)].map(match => [match.index, match.index + 1])
    : nuclei(word);
  if (places.length < 2) return [word];
  const parts = [];
  let from = 0;
  for (let i = 0; i + 1 < places.length; i++) {
    const between = places[i + 1][0] - places[i][1];
    const cut = places[i][1] + Math.max(0, between - 1);
    parts.push(word.slice(from, cut));
    from = cut;
  }
  parts.push(word.slice(from));
  return parts;
}

function piecesOf(line, turkish) {
  return line.trim().split(/\s+/).flatMap(word => {
    const parts = syllables(word, turkish);
    parts[parts.length - 1] += " ";
    return parts;
  });
}

export function cleanLyrics(text) {
  return text
    .replace(/\[([^\]]*)\]\([^)\s]*\)/g, "$1")
    .replace(/\([^)]*\)/g, " ")
    .split("\n")
    .filter(line => /\p{Script=Latin}/u.test(line) && !/^\s*\[.*\]\s*$/.test(line));
}

function placeLines(notes, lines) {
  const count = notes.length;
  const rest = index => (index === count
    ? 0
    : Math.min(1, 2 * (notes[index].start - notes[index - 1].start - notes[index - 1].length) + notes[index - 1].length / 4));
  let costs = new Array(count + 1).fill(Infinity);
  let best = Infinity, bestLine = -1;
  const choices = lines.map((pieces, line) => {
    costs[0] = Math.min(LATE_START, line / 2);
    const next = new Array(count + 1).fill(Infinity);
    const from = new Array(count + 1).fill(0);
    for (let end = 1; end <= count; end++) {
      for (let start = Math.max(0, end - 2 * pieces.length - 8); start < end; start++) {
        const cost = costs[start] + Math.abs(end - start - pieces.length) - 3 * rest(end);
        if (cost < next[end]) {
          next[end] = cost;
          from[end] = start;
        }
      }
    }
    costs = next;
    if (costs[count] < best) {
      best = costs[count];
      bestLine = line;
    }
    return from;
  });
  const placed = [];
  for (let line = bestLine, end = count; end > 0 && line >= 0; line--) {
    const start = choices[line][end];
    placed.unshift({ pieces: lines[line], start, end });
    end = start;
  }
  return placed;
}

export function addWords(notes, lyrics) {
  const turkish = TURKISH.test(lyrics);
  const lines = cleanLyrics(lyrics).map(line => piecesOf(line, turkish));
  const result = notes.map(note => ({ ...note }));
  if (!lines.length) return result;
  let placed = placeLines(notes, lines);
  if (!placed.length) placed = [{ pieces: lines.flat(), start: 0, end: notes.length }];
  for (const { pieces, start, end } of placed) {
    const count = end - start;
    const spread = pieces.length > count || pieces.length < count * 0.6;
    pieces.forEach((piece, index) => {
      const place = start + (spread ? Math.floor(index * count / pieces.length) : index);
      result[place].text = (result[place].text ?? "") + piece;
    });
    const last = result.slice(start, end).findLast(note => note.text);
    last.text = `${last.text.trimEnd()}\n`;
  }
  return result;
}
