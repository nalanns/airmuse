import assert from "node:assert/strict";
import { test } from "node:test";

globalThis.Tone = {};
const { withCountIn } = await import("../js/band.js");

test("four sticks count in", () => {
  assert.deepEqual(withCountIn([[0, 0]], 120), [[-2, 3], [-1.5, 3], [-1, 3], [-0.5, 3], [0, 0]]);
  assert.equal(withCountIn([[0, 0]], 60).length, 3);
});

test("songs with their own intro or without drums stay as they are", () => {
  assert.deepEqual(withCountIn([[-0.5, 2], [0, 0]], 120), [[-0.5, 2], [0, 0]]);
  assert.deepEqual(withCountIn([], 120), []);
});
