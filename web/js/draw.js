import { LANES_HEIGHT, LANES_TOP } from "./hands.js";
import { LANES, fullName, handHint, laneOf, midiAt, noteColor, noteName, octaveChanges } from "./music.js";
import { pitchDistance } from "./scoring.js";

export const W = 960;
export const H = 720;
const TRAVEL = 3;
const HIT_X = W / 2 + 90;
const SPEED = (W - HIT_X) / TRAVEL;
const TEXT = "#eef0f5";
const INK = "#13151d";
const AMBER = "#ffb547";
const GREEN = "#7bd88f";
const RED = "#ff7a6b";
const GREY = "#5b617a";

const heading = size => `700 ${size}px Rubik, system-ui, sans-serif`;

function box(ctx, x, y, width, height, radius, color) {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, radius);
  ctx.fill();
}

function label(ctx, text, x, y, size, color, align = "left") {
  ctx.font = heading(size);
  ctx.fillStyle = color;
  ctx.textAlign = align;
  ctx.textBaseline = "middle";
  ctx.fillText(text, x, y);
}

function countdown(ctx, time, x, y) {
  if (time >= 0) return;
  const left = Math.ceil(-time);
  if (left > 5) return;
  ctx.globalAlpha = 0.9;
  label(ctx, String(left), x, y, 180, AMBER, "center");
  ctx.globalAlpha = 1;
}

function message(ctx, round, time, x, y, align) {
  const last = round.last;
  if (!last || time - last.time > 0.8) return;
  const color = { Perfect: GREEN, Good: AMBER }[last.label] ?? RED;
  label(ctx, last.label, x, y, 40, color, align);
}

function drawHand(ctx, hand, color) {
  ctx.fillStyle = color;
  for (const point of hand) {
    ctx.beginPath();
    ctx.arc((1 - point.x) * W, point.y * H, 5, 0, Math.PI * 2);
    ctx.fill();
  }
}

function drawOctaveChange(ctx, x, fingers, top) {
  ctx.strokeStyle = AMBER;
  ctx.lineWidth = 3;
  ctx.setLineDash([10, 8]);
  ctx.beginPath();
  ctx.moveTo(x - 10, top - 4);
  ctx.lineTo(x - 10, top + LANES_HEIGHT * H);
  ctx.stroke();
  ctx.setLineDash([]);
  box(ctx, x - 12, top - 40, 112, 34, 10, AMBER);
  label(ctx, `${fingers} finger${fingers > 1 ? "s" : ""}`, x + 44, top - 22, 20, INK, "center");
}

function drawLeftHand(ctx, { tracker, round, time }) {
  const next = round.notes.find(note => note.state === "waiting");
  const hint = next && next.start - time < TRAVEL ? handHint(next.midi, tracker.octave, tracker.shift) : "";
  const fingers = tracker.octave - 2;
  const sign = { "-1": ", flat", 1: ", sharp" }[tracker.shift] ?? "";
  box(ctx, 16, 16, 330, 58, 16, "rgba(19,21,29,0.78)");
  label(ctx, `Left hand: ${fingers} finger${fingers > 1 ? "s" : ""}${sign}`, 32, 46, 24, TEXT);
  if (!hint || time < 0) return;
  box(ctx, 16, H / 2 - 80, W / 2 - 32, 160, 24, AMBER);
  label(ctx, "Left hand now", W / 4, H / 2 - 36, 26, INK, "center");
  label(ctx, hint, W / 4, H / 2 + 22, hint.length > 12 ? 34 : 56, INK, "center");
}

export function drawPlay(ctx, { tracker, round, time, lanes }) {
  const laneHeight = LANES_HEIGHT * H / LANES;
  const top = LANES_TOP * H;
  ctx.clearRect(0, 0, W, H);

  for (let lane = 0; lane < LANES; lane++) {
    const midi = lanes ? midiAt(lane, 4, 0) : midiAt(lane, tracker.octave, tracker.shift);
    const name = lanes ? noteName(midi) : fullName(midi, tracker.shift < 0);
    box(ctx, W / 2, top + lane * laneHeight + 3, W / 2 + 20, laneHeight - 6, 10,
      lane === tracker.lane ? "rgba(255,181,71,0.38)" : "rgba(19,21,29,0.62)");
    label(ctx, name, W / 2 + 12, top + (lane + 0.5) * laneHeight, lanes ? 24 : 19, TEXT);
  }

  ctx.save();
  ctx.beginPath();
  ctx.rect(W / 2, 0, W / 2, H);
  ctx.clip();
  const waiting = round.notes.filter(note => note.state === "waiting");
  const changes = lanes ? new Map() : octaveChanges(waiting, tracker.octave);
  round.notes.forEach((note, index) => {
    const x = HIT_X + (note.start - time) * SPEED;
    const width = Math.max(22, note.length * SPEED * 0.88);
    if (x > W || x + width < W / 2) return;
    const lane = lanes ? lanes[index] : laneOf(note.midi, tracker.octave, tracker.shift);
    const y = top + lane * laneHeight + 12;
    const color = { hit: GREEN, wrong: RED, missed: GREY }[note.state] ?? noteColor(note.midi);
    ctx.globalAlpha = note.state === "waiting" ? 1 : 0.55;
    box(ctx, x, y, width, laneHeight - 24, 12, color);
    ctx.globalAlpha = 1;
    label(ctx, lanes ? noteName(note.midi) : fullName(note.midi), x + 7, y + (laneHeight - 24) / 2 + 1, 20, INK);
    const fingers = changes.get(waiting.indexOf(note));
    if (fingers) drawOctaveChange(ctx, x, fingers, top);
  });
  ctx.fillStyle = AMBER;
  ctx.fillRect(HIT_X - 3, top - 6, 6, LANES_HEIGHT * H + 12);
  ctx.restore();

  if (tracker.left && !lanes) drawHand(ctx, tracker.left, "#c59bff");
  if (tracker.right) {
    drawHand(ctx, tracker.right, AMBER);
    const thumb = tracker.right[4], finger = tracker.right[8];
    ctx.strokeStyle = tracker.pinched ? GREEN : RED;
    ctx.lineWidth = 5;
    ctx.beginPath();
    ctx.moveTo((1 - thumb.x) * W, thumb.y * H);
    ctx.lineTo((1 - finger.x) * W, finger.y * H);
    ctx.stroke();
  }

  if (tracker.lost) label(ctx, "I cannot see your hand", W / 4, H - 34, 26, AMBER, "center");
  if (!lanes) drawLeftHand(ctx, { tracker, round, time });
  message(ctx, round, time, W - 20, H - 34, "right");
  countdown(ctx, time, W / 4, H / 2);
}

const SING_X = 260;
const SING_SPEED = (W - SING_X) / 4;

export function singRange(notes) {
  const pitches = notes.map(note => note.midi);
  const low = Math.min(...pitches), high = Math.max(...pitches);
  const pad = Math.max(3, Math.ceil((12 - (high - low)) / 2));
  return { low: low - pad, high: high + pad };
}

function drawWords(ctx, parts, time, y, size, color) {
  ctx.font = heading(size);
  const full = ctx.measureText(parts.map(part => part.text).join("").trimEnd()).width;
  const fitted = Math.floor(size * Math.min(1, (W - 60) / full));
  ctx.font = heading(fitted);
  const width = ctx.measureText(parts.map(part => part.text).join("").trimEnd()).width;
  let before = "";
  for (const part of parts) {
    const x = (W - width) / 2 + ctx.measureText(before).width;
    label(ctx, part.text, x, y, fitted, time >= part.start ? AMBER : color);
    before += part.text;
  }
}

function drawLyrics(ctx, lines, time) {
  const index = lines.findIndex(line => time < line.end + 0.15);
  if (index < 0) return;
  drawWords(ctx, lines[index].parts, time, H - 96, 44, TEXT);
  if (lines[index + 1]) drawWords(ctx, lines[index + 1].parts, time, H - 38, 26, "#a3a9b8");
}

export function drawSing(ctx, { round, time, range, trail, guide, lines }) {
  ctx.fillStyle = INK;
  ctx.fillRect(0, 0, W, H);
  const bottom = lines.length ? H - 160 : H - 70;
  const step = (bottom - 90) / (range.high - range.low);
  const yOf = midi => bottom - (midi - range.low) * step;

  ctx.fillStyle = "rgba(238,240,245,0.05)";
  for (let midi = range.low; midi <= range.high; midi++) ctx.fillRect(0, yOf(midi) - 1, W, 2);

  for (const note of round.notes) {
    const x = SING_X + (note.start - time) * SING_SPEED;
    const width = note.length * SING_SPEED - 6;
    if (x > W || x + width < 0) continue;
    const height = Math.max(26, step * 1.3);
    const y = yOf(note.midi) - height / 2;
    ctx.globalAlpha = note.state === "missed" ? 0.35 : 1;
    box(ctx, x, y, width, height, 12, "#2e3247");
    const held = Math.min(1, note.held / note.length);
    if (held > 0) box(ctx, x, y, Math.max(12, width * held), height, 12, noteColor(note.midi));
    const caption = lines.length ? (note.text ?? "").trim() : noteName(note.midi);
    label(ctx, caption, x + 10, y + height / 2 + 1, 20, held > 0.15 ? INK : TEXT);
    ctx.globalAlpha = 1;
  }

  ctx.fillStyle = AMBER;
  ctx.fillRect(SING_X - 3, 64, 6, bottom - 40);

  for (const point of trail) {
    const x = SING_X + (point.time - time) * SING_SPEED;
    if (x < 0) continue;
    const y = yOf(point.target + pitchDistance(point.pitch, point.target));
    ctx.fillStyle = point.inTune ? GREEN : RED;
    ctx.globalAlpha = Math.max(0.15, 1 - (time - point.time) / 1.6);
    ctx.beginPath();
    ctx.arc(x, y, 6, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1;
  if (lines.length) drawLyrics(ctx, lines, time);
  message(ctx, round, time, 24, 38, "left");
  if (guide) label(ctx, "Guide melody on", W - 20, 38, 20, "#a3a9b8", "right");
  countdown(ctx, time, W / 2, H / 2);
}

const FALL = 2;

export function drawButtons(ctx, { round, buttons, time, width, height, pressed }) {
  ctx.clearRect(0, 0, width, height);
  const column = width / 4;
  const line = height - 110;
  for (let i = 0; i < 4; i++) {
    box(ctx, i * column + 4, 0, column - 8, height, 18, pressed[i] ? "#333a55" : "#1e2130");
  }
  round.notes.forEach((note, index) => {
    const y = line - (note.start - time) * (line / FALL);
    const size = 64;
    if (y < -size || y > height + size || note.state === "hit") return;
    const color = { wrong: RED, missed: GREY }[note.state] ?? ["#5ec8f2", "#8fdb7c", "#ffc857", "#ff8a6b"][buttons[index]];
    ctx.globalAlpha = note.state === "waiting" ? 1 : 0.4;
    box(ctx, buttons[index] * column + 12, y - size / 2, column - 24, size, 18, color);
    label(ctx, noteName(note.midi), (buttons[index] + 0.5) * column, y, 22, INK, "center");
    ctx.globalAlpha = 1;
  });
  ctx.fillStyle = AMBER;
  ctx.fillRect(0, line - 3, width, 6);
  const last = round.last;
  if (last && time - last.time < 0.6) {
    const color = { Perfect: GREEN, Good: AMBER }[last.label] ?? RED;
    label(ctx, last.label, width / 2, height * 0.3, 44, color, "center");
  }
  countdown(ctx, time, width / 2, height / 2);
}

export function drawNotes(canvas, notes, time) {
  const ctx = canvas.getContext("2d");
  const { width, height } = canvas;
  ctx.clearRect(0, 0, width, height);
  if (!notes.length) return;
  const { low, high } = singRange(notes);
  const speed = 110;
  const playhead = width * 0.3;
  const left = time === null ? 24 : playhead - time * speed;
  const step = (height - 60) / (high - low);
  for (const note of notes) {
    const x = left + note.start * speed;
    const size = note.length * speed - 4;
    if (x > width || x + size < 0) continue;
    const y = height - 30 - (note.midi - low) * step;
    box(ctx, x, y - 15, Math.max(6, size), 30, 8, noteColor(note.midi));
    ctx.save();
    ctx.beginPath();
    ctx.rect(x, y - 15, Math.max(6, size), 30);
    ctx.clip();
    label(ctx, (note.text ?? noteName(note.midi)).trim(), x + 6, y + 1, 18, INK);
    ctx.restore();
  }
  if (time === null) return;
  ctx.fillStyle = AMBER;
  ctx.fillRect(playhead - 2, 0, 4, height);
}
