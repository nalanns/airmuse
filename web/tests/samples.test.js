import assert from "node:assert/strict";
import { test } from "node:test";
import { withLowString } from "../js/band.js";
import { closest } from "../js/samples.js";

test("uses the nearest recorded key and corrects the pitch", () => {
  const piano = { lowest: 45, step: 3 };
  assert.deepEqual(closest(piano, 18, 60), { index: 5, rate: 1 });
  const { index, rate } = closest(piano, 18, 61);
  assert.equal(index, 5);
  assert.ok(Math.abs(rate - 2 ** (1 / 12)) < 1e-9);
  assert.equal(closest(piano, 18, 30).index, 0);
  assert.equal(closest(piano, 18, 110).index, 17);
});

test("adds a low string only to full high chords", () => {
  const chord = [[0, 1, 60, 1], [0, 1, 64, 1], [0, 1, 67, 1]];
  assert.deepEqual(withLowString(chord).map(event => event[2]), [48, 60, 64, 67]);
  const low = [[0, 1, 48, 1], [0, 1, 52, 1], [0, 1, 55, 1]];
  assert.deepEqual(withLowString(low), low);
  assert.deepEqual(withLowString([[0, 1, 30, 0], [0, 1, 60, 1]]).length, 2);
});
