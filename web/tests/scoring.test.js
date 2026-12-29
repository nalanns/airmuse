import assert from "node:assert/strict";
import { test } from "node:test";
import { KeyFinder, PlayRound, SingRound, pitchDistance, playPoints, rating, singPoints } from "../js/scoring.js";

const notes = [
  { midi: 60, start: 0, length: 0.5 },
  { midi: 62, start: 0.5, length: 0.5 },
  { midi: 64, start: 1, length: 1 }
];
const is = midi => note => note.midi === midi;

test("play points match the server", () => {
  assert.deepEqual([0, 150, -300, 301, null].map(playPoints), [100, 75, 50, 0, 0]);
});

test("sing points match the server", () => {
  assert.deepEqual([1, 0.7, 0.35, 0.1, 0].map(singPoints), [100, 100, 50, 14, 0]);
});

test("a hit scores the nearest note", () => {
  const round = new PlayRound(notes);
  assert.deepEqual(round.hit(0.45, is(62)), { index: 1, error: -50, points: 92 });
  assert.deepEqual(round.results, [null, -50, null]);
});

test("a pinch goes to the note in its row, not to a nearer one", () => {
  const round = new PlayRound(notes);
  assert.equal(round.hit(0.3, is(62)).index, 1);
  assert.equal(round.notes[0].state, "waiting");
});

test("a wrong pinch between two notes uses up nothing", () => {
  const round = new PlayRound(notes);
  assert.equal(round.hit(0.25, is(70)), null);
  assert.ok(round.notes.every(note => note.state === "waiting"));
});

test("a wrong pitch uses up the note", () => {
  const round = new PlayRound(notes);
  assert.equal(round.hit(0, is(64)), null);
  assert.equal(round.hit(0.01, is(60)), null);
  assert.equal(round.notes[0].state, "wrong");
  assert.equal(round.points, 0);
});

test("a pinch away from every note changes nothing", () => {
  const round = new PlayRound(notes);
  assert.equal(round.hit(-1, is(60)), null);
  assert.ok(round.notes.every(note => note.state === "waiting"));
});

test("late notes are missed", () => {
  const round = new PlayRound(notes);
  round.hit(0.1, is(60));
  round.update(3);
  assert.deepEqual(round.notes.map(note => note.state), ["hit", "missed", "missed"]);
  assert.equal(round.accuracy, 33);
  assert.equal(round.averageError, 100);
});

test("octaves do not matter when singing", () => {
  assert.equal(pitchDistance(48, 60), 0);
  assert.equal(pitchDistance(71, 60), -1);
  assert.equal(pitchDistance(61, 72), 1);
});

test("holding the note in tune earns points", () => {
  const round = new SingRound(notes);
  for (let time = 0; time < 2; time += 0.01) {
    round.sing(time, time < 0.5 ? 48.3 : time < 0.9 ? 66 : null, 0.01);
    round.update(time);
  }
  round.update(2.1);
  assert.equal(round.notes[0].points, 100);
  assert.deepEqual(round.notes.map(note => note.state), ["hit", "missed", "missed"]);
  assert.deepEqual(round.results.slice(1), [0, 0]);
});

const melody = [64, 62, 60, 62, 64, 64, 64, 62, 62, 62, 64, 67, 67].map((midi, i) => ({ midi, start: i / 2, length: 0.5 }));

function perform(voice) {
  const round = new SingRound(melody);
  for (let time = 0; time < 7; time += 0.02) {
    const note = round.at(time);
    round.sing(time, note && voice(note.midi, time), 0.02);
    round.update(time);
  }
  return round;
}

test("any key works when the melody is right", () => {
  for (const shift of [-14.4, -5, 0, 3.4, 6]) {
    assert.ok(perform(midi => midi + shift + Math.random() * 0.6 - 0.3).accuracy === 100, `shift ${shift}`);
  }
});

test("one steady tone or random tones do not win", () => {
  assert.ok(perform(() => 60).accuracy < 60);
  let seed = 7;
  const random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
  assert.ok(perform((midi, time) => 50 + 24 * random()).accuracy < 50);
});

test("free pitch scores only the rhythm", () => {
  const round = new SingRound(notes, { freePitch: true });
  for (let time = 0; time < 2.1; time += 0.01) {
    round.sing(time, time < 1 ? 40 + 20 * Math.sin(time * 9) : null, 0.01);
    round.update(time);
  }
  assert.deepEqual(round.notes.map(note => note.state), ["hit", "hit", "missed"]);
});

test("a wrong first note does not fix the key", () => {
  const round = perform((midi, time) => midi + (time < 0.5 ? 5 : 1));
  assert.ok(round.accuracy >= 80);
  assert.ok(Math.abs(round.key.offset - 1) < 0.3);
});

test("the key wraps around the octave", () => {
  const key = new KeyFinder();
  for (let i = 0; i < 50; i++) key.hear(i % 2 ? 5.9 : -5.9, 0.02);
  assert.ok(Math.abs(Math.abs(key.offset) - 6) < 0.3);
});

test("ratings", () => {
  assert.deepEqual([100, 85, 84, 50, 49].map(rating), ["Perfect", "Perfect", "Good", "Good", "Miss"]);
});
