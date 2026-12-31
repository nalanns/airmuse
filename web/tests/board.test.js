import assert from "node:assert/strict";
import { test } from "node:test";
import { boardTitle } from "../js/board.js";

test("says how many players are here and how many play", () => {
  assert.equal(boardTitle([]), "Nobody is here yet");
  assert.equal(boardTitle([{}]), "1 player");
  assert.equal(boardTitle([{}, { progress: 0 }, { progress: 40 }]), "3 players, 2 playing now");
});
