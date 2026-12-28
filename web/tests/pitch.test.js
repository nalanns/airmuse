import assert from "node:assert/strict";
import { test } from "node:test";
import { detectPitch, toMidi } from "../js/pitch.js";

const RATE = 48000;

function voice(frequency, { level = 0.2, noise = 0, harmonics = [1, 0.6, 0.4, 0.2] } = {}) {
  let seed = 1;
  const random = () => (seed = seed * 16807 % 2147483647) / 2147483647 * 2 - 1;
  return Float32Array.from({ length: 2048 }, (_, i) => level * harmonics.reduce(
    (sum, strength, h) => sum + strength * Math.sin(2 * Math.PI * frequency * (h + 1) * i / RATE), 0
  ) + noise * random());
}

test("finds the note from a low to a high voice", () => {
  for (let midi = 41; midi <= 81; midi++) {
    const pitch = toMidi(detectPitch(voice(440 * 2 ** ((midi - 69) / 12)), RATE));
    assert.ok(Math.abs(pitch - midi) < 0.2, `${midi} was heard as ${pitch}`);
  }
});

test("works with a weak fundamental and background noise", () => {
  const pitch = toMidi(detectPitch(voice(261.63, { noise: 0.03, harmonics: [0.3, 1, 0.7, 0.4] }), RATE));
  assert.ok(Math.abs(pitch - 60) < 0.3, `heard ${pitch}`);
});

test("ignores silence and plain noise", () => {
  assert.equal(detectPitch(new Float32Array(2048), RATE), null);
  assert.equal(detectPitch(voice(440, { level: 0, noise: 0.2 }), RATE), null);
});
