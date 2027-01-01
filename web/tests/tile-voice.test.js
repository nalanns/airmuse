import assert from "node:assert/strict";
import { test } from "node:test";
import { wavFrom } from "../js/tile-voice.js";

test("writes 16 kHz mono sound as a wav file", () => {
  const wav = wavFrom(new Float32Array([0, 1, -2]));
  const view = new DataView(wav.buffer);
  assert.equal(wav.length, 50);
  assert.equal(String.fromCharCode(...wav.slice(0, 4), ...wav.slice(8, 12)), "RIFFWAVE");
  assert.equal(view.getUint32(24, true), 16000);
  assert.deepEqual([44, 46, 48].map(at => view.getInt16(at, true)), [0, 32767, -32767]);
});
