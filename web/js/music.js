export const STEPS = [12, 11, 9, 7, 5, 4, 2, 0];
export const LANES = STEPS.length;
const SHARPS = ["Do", "Do#", "Re", "Re#", "Mi", "Fa", "Fa#", "Sol", "Sol#", "La", "La#", "Si"];
const FLATS = ["Do", "Re♭", "Re", "Mi♭", "Mi", "Fa", "Sol♭", "Sol", "La♭", "La", "Si♭", "Si"];
const COLORS = {
  0: "#ff8a6b", 2: "#ffc857", 4: "#8fdb7c", 5: "#4fd1c5", 7: "#5ec8f2", 9: "#8fa8ff", 11: "#c59bff"
};

export const isSharp = midi => SHARPS[midi % 12].endsWith("#");
export const octaveOf = midi => Math.floor(midi / 12) - 1;
export const noteName = (midi, flats = false) => (flats ? FLATS : SHARPS)[midi % 12];
export const fullName = (midi, flats = false) => `${noteName(midi, flats)}${octaveOf(midi)}`;
export const noteColor = midi => COLORS[(isSharp(midi) ? midi - 1 : midi) % 12];
export const midiAt = (lane, octave, shift) => 12 * (octave + 1) + STEPS[lane] + shift;

export function reachable(midi, octave, shift) {
  return STEPS.some((_, lane) => midiAt(lane, octave, shift) === midi);
}

export function laneOf(midi, octave, shift) {
  const lane = STEPS.findIndex((_, i) => midiAt(i, octave, shift) === midi);
  if (lane >= 0) return lane;
  return STEPS.lastIndexOf((isSharp(midi) ? midi - 1 : midi) % 12);
}

export function handHint(midi, octave, shift) {
  if (reachable(midi, octave, shift)) return "";
  const natural = isSharp(midi) ? midi - 1 : midi;
  const fingers = Math.min(3, Math.max(1, octaveOf(natural) - 2));
  const parts = [];
  if (!reachable(natural, octave, 0)) parts.push(`${fingers} finger${fingers > 1 ? "s" : ""}`);
  if (isSharp(midi) && shift !== 1) parts.push("little finger");
  if (!isSharp(midi) && shift !== 0) parts.push("no sharp or flat");
  return parts.join(" + ");
}

const naturalOf = midi => (isSharp(midi) ? midi - 1 : midi);
const TOP = 0;
const BOTTOM = LANES - 1;

export function lanesFor(notes) {
  return notes.map((note, index) => {
    const step = naturalOf(note.midi) % 12;
    if (step !== 0) return STEPS.indexOf(step);
    const other = notes.slice(0, index).findLast(before => before.midi !== note.midi)
      ?? notes.slice(index).find(after => after.midi !== note.midi);
    return other && other.midi < note.midi ? TOP : BOTTOM;
  });
}

export const sameLane = (a, b) => a === b || (STEPS[a] % 12 === 0 && STEPS[b] % 12 === 0);

const LANE_HELP = 0.35;

export function nearLane(position, lane) {
  const rows = STEPS[lane] % 12 === 0 ? [TOP, BOTTOM] : [lane];
  return rows.some(row => position > row - LANE_HELP && position < row + 1 + LANE_HELP);
}

export const midiInLane = (lane, note, noteLane) => naturalOf(note.midi) - STEPS[noteLane] + STEPS[lane];

export function octaveChanges(notes, octave) {
  const changes = new Map();
  let current = octave;
  notes.forEach((note, index) => {
    const natural = naturalOf(note.midi);
    if (reachable(natural, current, 0)) return;
    current = Math.min(5, Math.max(3, octaveOf(natural)));
    changes.set(index, current - 2);
  });
  return changes;
}

export function buttonsFor(notes, count = 4) {
  const pitches = [...new Set(notes.map(note => note.midi))].sort((a, b) => a - b);
  return notes.map(note => Math.floor(pitches.indexOf(note.midi) * count / Math.max(count, pitches.length)));
}

const LINE_LENGTH = 40;

export function lyricLines(notes) {
  const lines = [];
  let line = null;
  for (const note of notes) {
    const written = line?.parts.map(part => part.text).join("") ?? "";
    const wordStarts = written.endsWith(" ") || note.text?.startsWith(" ");
    if (note.text && wordStarts && written.length + note.text.length > LINE_LENGTH) {
      lines.push(line);
      line = null;
    }
    line ??= { start: note.start, parts: [] };
    line.end = note.start + note.length;
    if (note.text) line.parts.push({ text: note.text.replace("\n", ""), start: note.start });
    if (note.text?.includes("\n")) {
      lines.push(line);
      line = null;
    }
  }
  if (line?.parts.length) lines.push(line);
  return lines;
}

export const songEnd = notes => Math.max(...notes.map(note => note.start + note.length));
