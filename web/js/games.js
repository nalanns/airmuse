import { Band } from "./band.js";
import { W, H, drawPlay, drawSing, singRange } from "./draw.js";
import { lanesFor, lyricLines, midiInLane, nearLane, sameLane, songEnd } from "./music.js";
import { PlayRound, SingRound, WINDOW } from "./scoring.js";
import { audioTime, openInstrument } from "./sound.js";

const LEAD_IN = 4;
const TAIL = 0.6;
const MIC_DELAY = 0.08;
const TRAIL_SECONDS = 1.6;

class Game {
  constructor(canvas, { onPoints = () => {}, onEnd = () => {} }) {
    canvas.width = W;
    canvas.height = H;
    this.ctx = canvas.getContext("2d");
    this.onPoints = onPoints;
    this.onEnd = onEnd;
    this.running = false;
    this.shown = -1;
  }

  run() {
    this.running = true;
    const frame = () => {
      if (!this.running) return;
      const time = this.time();
      this.step(time);
      if (this.round.points !== this.shown) {
        this.shown = this.round.points;
        this.onPoints(this.shown);
      }
      if (time > this.end) {
        this.stop();
        this.onEnd(this.round);
        return;
      }
      requestAnimationFrame(frame);
    };
    requestAnimationFrame(frame);
  }

  stop() {
    this.running = false;
  }
}

export class PlayGame extends Game {
  constructor(canvas, { tracker, notes, music = {}, bpm, clock, leftHand = false, onNote = () => {}, ...options }) {
    super(canvas, options);
    this.tracker = tracker;
    this.round = new PlayRound(notes);
    this.end = songEnd(notes) + TAIL;
    this.instrument = openInstrument();
    const startAt = performance.now() / 1000 + LEAD_IN;
    this.clock = clock ?? (milliseconds => milliseconds / 1000 - startAt);
    this.band = new Band(music, audioTime() - this.time(), { bpm });
    this.lanes = leftHand ? null : lanesFor(notes);
    this.pinches = [];
    tracker.onPinch = (pinch, now) => {
      const time = this.clock(now);
      if (pinch.position !== undefined) pinch = this.helped(pinch, time);
      this.pinches.push({ time, lane: pinch.lane });
      this.instrument.play(leftHand ? pinch.midi : this.midiFor(pinch.lane, time));
      const hit = this.round.hit(time, note => (leftHand
        ? note.midi === pinch.midi
        : sameLane(this.lanes[this.round.notes.indexOf(note)], pinch.lane)));
      if (hit) onNote(hit);
    };
    this.run();
  }

  time() {
    return this.clock(performance.now());
  }

  step(time) {
    this.tracker.update();
    this.round.update(time);
    drawPlay(this.ctx, { tracker: this.tracker, round: this.round, time, lanes: this.lanes });
  }

  helped(pinch, time) {
    const near = this.round.notes
      .map((note, index) => ({ note, lane: this.lanes[index], gap: Math.abs(note.start - time) }))
      .filter(({ note, lane, gap }) => note.state === "waiting" && gap <= WINDOW && nearLane(pinch.position, lane))
      .sort((a, b) => a.gap - b.gap)[0];
    return near ? { ...pinch, lane: near.lane } : pinch;
  }

  midiFor(lane, time) {
    const gap = note => Math.abs(note.start - time);
    const { notes } = this.round;
    const index = notes.reduce((best, note, i) => (gap(note) < gap(notes[best]) ? i : best), 0);
    if (sameLane(this.lanes[index], lane)) return notes[index].midi;
    return midiInLane(lane, notes[index], this.lanes[index]);
  }

  stop() {
    super.stop();
    this.tracker.onPinch = () => {};
    this.instrument.stop();
    this.band.stop();
  }
}

const NO_HANDS = { octave: 4, shift: 0, lane: -1, left: null, right: null };

export class DemoGame extends Game {
  constructor(canvas, { notes, music = {}, bpm, clock, ...options }) {
    super(canvas, options);
    this.round = new PlayRound(notes);
    this.lanes = lanesFor(notes);
    this.end = songEnd(notes) + TAIL;
    this.clock = clock;
    this.band = new Band(music, audioTime() - this.time(), { bpm });
    this.run();
  }

  time() {
    return this.clock(performance.now());
  }

  step(time) {
    for (const note of this.round.notes) {
      if (note.state === "waiting" && time >= note.start) this.round.hit(note.start, target => target === note);
    }
    this.round.last = null;
    drawPlay(this.ctx, { tracker: NO_HANDS, round: this.round, time, lanes: this.lanes });
  }

  stop() {
    super.stop();
    this.band.stop();
  }
}

export class SingGame extends Game {
  constructor(canvas, { microphone, notes, music = {}, bpm, guide, freePitch = false, ...options }) {
    super(canvas, options);
    this.microphone = microphone;
    this.guide = guide;
    this.round = new SingRound(notes, { freePitch });
    this.end = songEnd(notes) + TAIL;
    this.range = singRange(notes);
    this.lines = lyricLines(notes);
    this.trail = [];
    this.previous = null;
    this.instrument = openInstrument(-14);
    this.startAt = audioTime() + LEAD_IN;
    const beats = guide ? notes : [];
    for (const note of beats) this.instrument.play(note.midi, note.length * 0.9, this.startAt + note.start);
    if (!guide && !freePitch) this.instrument.play(notes[0].midi, 1, this.startAt - LEAD_IN + 0.3);
    this.band = new Band(music, this.startAt, { bpm, volume: 0.5 });
    this.run();
  }

  time() {
    return audioTime() - this.startAt;
  }

  step(time) {
    const heardAt = time - MIC_DELAY;
    const seconds = this.previous === null ? 0 : Math.min(0.1, Math.max(0, time - this.previous));
    this.previous = time;
    const pitch = time > -0.5 ? this.microphone.pitch() : null;
    const inTune = this.round.sing(heardAt, pitch, seconds);
    this.round.update(heardAt);
    const target = this.round.at(heardAt);
    if (pitch !== null && target) {
      const shifted = this.round.freePitch ? target.midi : pitch - this.round.key.offset;
      this.trail.push({ time: heardAt, pitch: shifted, target: target.midi, inTune });
    }
    while (this.trail.length && time - this.trail[0].time > TRAIL_SECONDS) this.trail.shift();
    drawSing(this.ctx, {
      round: this.round, time, range: this.range, trail: this.trail,
      guide: this.guide, lines: this.lines
    });
  }

  stop() {
    super.stop();
    this.instrument.stop();
    this.band.stop();
    this.microphone.close();
  }
}
