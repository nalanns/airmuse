import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { nearLane } from "../js/music.js";
import { PinchFinder, QuickTracker, thumbGap } from "../js/quick-tracker.js";

const recording = JSON.parse(readFileSync(new URL("../../ml/data/player1.json", import.meta.url)));
const toHand = points => Array.from({ length: 21 }, (_, i) => ({ x: points[2 * i], y: points[2 * i + 1] }));

test("finds every quick pinch of a real recording", () => {
  const finder = new PinchFinder();
  const { beeps, frames } = recording.taps;
  const starts = frames.filter(frame => frame.points && finder.push(thumbGap(toHand(frame.points)))).map(frame => frame.time);
  const real = beeps.slice(1);
  assert.equal(real.filter(beep => starts.some(start => Math.abs(start - beep) < 0.4)).length, real.length);
  assert.ok(starts.filter(start => start > beeps[0] - 0.3).length <= real.length + 1);
});

test("a held pinch counts once", () => {
  const finder = new PinchFinder();
  assert.equal([1, 0.5, 0.2, 0.15, 0.2, 0.18, 0.22, 0.16, 1].filter(gap => finder.push(gap)).length, 1);
});

test("one hand plays on both sides of the screen", () => {
  const { points } = recording.samples.find(sample => sample.sign === "pinch");
  const open = recording.samples.find(sample => sample.sign === "open").points;
  for (const shift of [-0.25, 0.25]) {
    const tracker = new QuickTracker({});
    const pinches = [];
    tracker.onPinch = pinch => pinches.push(pinch);
    const move = hand => toHand(hand).map(point => ({ ...point, x: point.x + shift }));
    tracker.read([move(open)], 0);
    tracker.read([move(points)], 20);
    assert.equal(pinches.length, 1);
  }
});

test("a pinch just outside the row still counts", () => {
  assert.ok(nearLane(2.5, 2) && nearLane(3.3, 2) && nearLane(1.7, 2));
  assert.ok(!nearLane(3.5, 2) && !nearLane(1.5, 2));
  assert.ok(nearLane(7.5, 0) && nearLane(0.2, 7));
});
