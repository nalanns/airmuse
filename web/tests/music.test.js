import assert from "node:assert/strict";
import { test } from "node:test";
import {
  buttonsFor, fullName, handHint, laneOf, lanesFor, lyricLines, midiAt, midiInLane, octaveChanges, reachable, sameLane
} from "../js/music.js";

test("lanes go from high to low", () => {
  assert.equal(fullName(midiAt(0, 4, 0)), "Do5");
  assert.equal(fullName(midiAt(7, 4, 0)), "Do4");
  assert.equal(fullName(midiAt(5, 4, -1), true), "Mi♭4");
});

test("notes land on the lane that plays them", () => {
  assert.equal(laneOf(67, 4, 0), 3);
  assert.equal(laneOf(72, 4, 0), 0);
  assert.equal(laneOf(75, 4, 0), 6);
});

test("the left hand hint names what is missing", () => {
  assert.equal(handHint(60, 4, 0), "");
  assert.equal(handHint(76, 4, 0), "3 fingers");
  assert.equal(handHint(75, 5, 0), "little finger");
  assert.equal(handHint(75, 4, 0), "3 fingers + little finger");
  assert.equal(handHint(50, 4, 0), "1 finger");
});

test("following the hint always reaches the note", () => {
  for (let midi = 48; midi <= 84; midi++) {
    for (const octave of [3, 4, 5]) {
      const hint = handHint(midi, octave, 0);
      const fingers = hint.match(/(\d) finger/);
      const newOctave = fingers ? Number(fingers[1]) + 2 : octave;
      assert.ok(reachable(midi, newOctave, hint.includes("little") ? 1 : 0), `${midi} from ${octave}: ${hint}`);
    }
  }
});

test("without the left hand every note has one row", () => {
  const rows = pitches => lanesFor(pitches.map(midi => ({ midi })));
  assert.deepEqual(rows([60, 62, 64, 65]), [7, 6, 5, 4]);
  assert.deepEqual(rows([67, 69, 71, 72, 72, 74]), [3, 2, 1, 0, 0, 6]);
  assert.deepEqual(rows([84, 83, 61, 73]), [0, 1, 7, 0]);
  assert.deepEqual(rows([60, 60]), [7, 7]);
  assert.ok(sameLane(0, 7) && sameLane(3, 3) && !sameLane(0, 1));
  assert.equal(midiInLane(3, { midi: 76 }, 5), 79);
});

test("the left hand is told about octave changes ahead of time", () => {
  const changes = pitches => [...octaveChanges(pitches.map(midi => ({ midi })), 4)];
  assert.deepEqual(changes([60, 72, 74, 76, 72, 71]), [[2, 3], [5, 2]]);
  assert.deepEqual(changes([60, 64, 67]), []);
  assert.deepEqual(changes([84, 48]), [[0, 3], [1, 1]]);
});

test("words become lines", () => {
  const notes = ["Twin", "kle ", "star\n", undefined, "how"].map((text, start) => ({ start, length: 1, text }));
  const lines = lyricLines(notes);
  assert.deepEqual(lines.map(line => line.parts.map(part => part.text).join("")), ["Twinkle star", "how"]);
  assert.deepEqual(lines.map(line => [line.start, line.end]), [[0, 3], [3, 5]]);
  assert.deepEqual(lyricLines([{ start: 0, length: 1 }]), []);
});

test("long lines break between words", () => {
  const words = "one two three four five six seven eight nine ten eleven twelve".split(" ");
  for (const spaced of [word => `${word} `, word => ` ${word}`]) {
    const notes = words.map((word, start) => ({ start, length: 1, text: spaced(word) }));
    const lines = lyricLines(notes).map(line => line.parts.map(part => part.text).join(""));
    assert.ok(lines.length > 1 && lines.every(line => line.length <= 42), lines.join("|"));
    assert.equal(lines.join("").replace(/ /g, ""), words.join(""));
  }
});

test("phone buttons keep the order of the pitches", () => {
  const notes = [60, 62, 64, 65, 67].map(midi => ({ midi }));
  assert.deepEqual(buttonsFor(notes), [0, 0, 1, 2, 3]);
  assert.deepEqual(buttonsFor([{ midi: 60 }, { midi: 62 }]), [0, 1]);
});
