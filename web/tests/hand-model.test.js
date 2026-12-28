import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { HandModel, forward } from "../js/hand-model.js";
import { rules } from "../js/hand-rules.js";
import { SIGNS } from "../js/signs.js";

const read = name => JSON.parse(readFileSync(new URL(name, import.meta.url)));
const toHand = points => Array.from({ length: 21 }, (_, i) => ({ x: points[2 * i], y: points[2 * i + 1] }));
const trained = existsSync(new URL("../js/hand-model.json", import.meta.url));

test("the layers give chances that add up to one", () => {
  const layers = [
    { weight: [[1, 0], [0, -1]], bias: [0, 0] },
    { weight: [[1, 0], [0, 1]], bias: [0, 0] }
  ];
  const chances = forward(layers, [Math.log(3), 5]);
  assert.ok(Math.abs(chances[0] - 0.75) < 1e-9 && Math.abs(chances[1] - 0.25) < 1e-9);
});

test("the browser gives the same answers as PyTorch", { skip: !trained }, () => {
  const model = new HandModel(read("../js/hand-model.json"));
  assert.ok(model.signs.every(Boolean));
  assert.equal(model.signs.length, SIGNS.length);
  const { aspect, examples } = read("./hand-model.fixture.json");
  for (const { points, chances } of examples) {
    model.predict(toHand(points), aspect).forEach((chance, i) => assert.ok(Math.abs(chance - chances[i]) < 0.002));
  }
});

test("without a model the rules read a pinch", () => {
  const hand = toHand(Array(42).fill(0).map((_, i) => (i % 2 ? 0.8 - i / 100 : 0.5)));
  hand[4] = { x: 0.5, y: 0.5 };
  hand[8] = { x: 0.51, y: 0.5 };
  assert.equal(rules.pinched(hand, false), true);
  hand[8] = { x: 0.8, y: 0.5 };
  assert.equal(rules.pinched(hand, true), false);
});
