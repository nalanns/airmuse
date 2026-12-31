import assert from "node:assert/strict";
import { test } from "node:test";
import { questionFrom } from "../js/question.js";

test("keeps only the words of a question", () => {
  assert.equal(questionFrom(" What should  I practise? "), "What should I practise?");
  assert.equal(questionFrom("[MUSIC] (laughs) How was my timing?"), "How was my timing?");
  assert.equal(questionFrom("[BLANK_AUDIO]"), "");
  assert.equal(questionFrom(" ... "), "");
  assert.equal(questionFrom("a".repeat(400)).length, 300);
});
