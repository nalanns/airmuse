export let WINDOW = 0.3;
let nearestOnly = false;
const WRONG_WITHIN = 0.12;
const SING_FULL_RATIO = 0.7;
const SING_HIT_RATIO = 0.35;
const SING_TOLERANCE = 1.25;

export function useOldRules() {
  WINDOW = 0.25;
  nearestOnly = true;
}

export function playPoints(errorMs) {
  if (errorMs === null || Math.abs(errorMs) > WINDOW * 1000) return 0;
  return 50 + Math.round(50 * (1 - Math.abs(errorMs) / (WINDOW * 1000)));
}

export const singPoints = ratio => Math.round(100 * Math.min(1, Math.max(0, ratio) / SING_FULL_RATIO));

export function rating(points) {
  if (points >= 85) return "Perfect";
  return points >= 50 ? "Good" : "Miss";
}

class Round {
  constructor(notes) {
    this.notes = notes.map(note => ({ ...note, state: "waiting", points: 0 }));
    this.last = null;
  }

  get points() {
    return this.notes.reduce((sum, note) => sum + note.points, 0);
  }

  get hits() {
    return this.notes.filter(note => note.state === "hit").length;
  }

  get accuracy() {
    return Math.round(100 * this.hits / this.notes.length);
  }

  settle(note, state, points, time) {
    note.state = state;
    note.points = points;
    this.last = { note, time, label: state === "wrong" ? "Wrong note" : rating(points) };
  }
}

export class PlayRound extends Round {
  hit(time, matches) {
    const gap = note => Math.abs(time - note.start);
    const near = this.notes
      .filter(note => note.state === "waiting" && gap(note) <= WINDOW)
      .sort((a, b) => gap(a) - gap(b));
    const best = nearestOnly ? near.slice(0, 1).find(matches) : near.find(matches);
    if (!best) {
      if (near.length && (nearestOnly || gap(near[0]) <= WRONG_WITHIN)) this.settle(near[0], "wrong", 0, time);
      return null;
    }
    best.error = Math.round((time - best.start) * 1000);
    this.settle(best, "hit", playPoints(best.error), time);
    return { index: this.notes.indexOf(best), error: best.error, points: best.points };
  }

  update(time) {
    for (const note of this.notes) {
      if (note.state === "waiting" && time - note.start > WINDOW) this.settle(note, "missed", 0, time);
    }
  }

  get results() {
    return this.notes.map(note => note.state === "hit" ? note.error : null);
  }

  get averageError() {
    const errors = this.results.filter(error => error !== null);
    return errors.length ? Math.round(errors.reduce((a, b) => a + b, 0) / errors.length) : null;
  }
}

export function pitchDistance(sung, target) {
  const gap = (((sung - target) % 12) + 12) % 12;
  return gap > 6 ? gap - 12 : gap;
}

const KEY_BINS = 48;
const KEY_REACH = 3;
const KEY_MEMORY = 12;

export class KeyFinder {
  constructor() {
    this.weights = new Float64Array(KEY_BINS);
    this.offset = 0;
  }

  hear(distance, seconds) {
    const fade = 0.5 ** (seconds / KEY_MEMORY);
    for (let i = 0; i < KEY_BINS; i++) this.weights[i] *= fade;
    const at = index => (index % KEY_BINS + KEY_BINS) % KEY_BINS;
    this.weights[at(Math.round(distance * 4))] += seconds;
    let best = 0, bestWeight = -1;
    for (let i = 0; i < KEY_BINS; i++) {
      let weight = 0, moment = 0;
      for (let j = -KEY_REACH; j <= KEY_REACH; j++) {
        weight += this.weights[at(i + j)];
        moment += this.weights[at(i + j)] * j;
      }
      if (weight > bestWeight + 1e-9) {
        bestWeight = weight;
        best = i + (weight ? moment / weight : 0);
      }
    }
    this.offset = pitchDistance(best / 4, 0);
  }
}

export class SingRound extends Round {
  constructor(notes, { freePitch = false } = {}) {
    super(notes);
    this.freePitch = freePitch;
    this.key = new KeyFinder();
    for (const note of this.notes) note.held = 0;
  }

  at(time) {
    return this.notes.find(note => time >= note.start && time < note.start + note.length) ?? null;
  }

  sing(time, pitch, seconds) {
    const note = this.at(time);
    if (note === null || pitch === null) return false;
    if (this.freePitch) {
      note.held += seconds;
      return true;
    }
    const distance = pitchDistance(pitch, note.midi);
    this.key.hear(distance, seconds);
    const inTune = Math.abs(pitchDistance(distance, this.key.offset)) <= SING_TOLERANCE;
    if (inTune) note.held += seconds;
    return inTune;
  }

  update(time) {
    for (const note of this.notes) {
      if (note.state !== "waiting" || time < note.start + note.length) continue;
      note.ratio = Math.min(1, note.held / note.length);
      this.settle(note, note.ratio >= SING_HIT_RATIO ? "hit" : "missed", singPoints(note.ratio), time);
    }
  }

  get results() {
    return this.notes.map(note => note.ratio === undefined ? null : Number(note.ratio.toFixed(4)));
  }
}
