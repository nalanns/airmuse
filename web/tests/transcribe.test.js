import assert from "node:assert/strict";
import { test } from "node:test";
import { addWords, cleanLyrics, syllables, transcribe } from "../js/transcribe.js";

const RATE = 16000;

function sing(notes, { tuning = 0, vibrato = 0.25, glide = 0.05, noise = 0.004, gap = 0.05 } = {}) {
  let seed = 3;
  const random = () => (seed = seed * 16807 % 2147483647) / 2147483647 * 2 - 1;
  const end = notes.at(-1).start + notes.at(-1).length + 0.5;
  const samples = new Float32Array(Math.round((end + 0.3) * RATE));
  let phase = 0, midi = notes[0].midi;
  for (let i = 0; i < samples.length; i++) {
    const time = i / RATE - 0.3;
    const note = notes.find(other => time >= other.start && time < other.start + other.length);
    if (note) midi += (note.midi - midi) * (1 - Math.exp(-1 / (glide / 3 * RATE)));
    const wobble = vibrato * Math.sin(2 * Math.PI * 5.5 * time);
    phase += 440 * 2 ** ((midi + tuning + wobble - 69) / 12) / RATE;
    let level = 0;
    if (note) {
      const since = time - note.start, left = note.start + note.length - time;
      level = Math.min(1, since / 0.03, Math.max(0, (left - gap * 0.6) / 0.03));
    }
    let voice = 0;
    for (let h = 1; h <= 6; h++) voice += Math.sin(2 * Math.PI * phase * h) / h ** 1.2;
    samples[i] = 0.12 * level * voice + noise * random();
  }
  return samples;
}

const MELODY = [64, 62, 60, 62, 64, 64, 64, 62, 62, 62, 64, 67, 67, 72, 71, 69, 60]
  .map((midi, i) => ({ midi, start: i * 0.45, length: 0.45 }));

test("writes down a sung melody", () => {
  for (const options of [{}, { tuning: 0.4 }, { vibrato: 0.45 }, { glide: 0.1, noise: 0.01 }, { tuning: -12.3, gap: 0.03 }]) {
    const notes = transcribe(sing(MELODY, options), RATE);
    const steps = notes.map(note => note.midi - notes[0].midi);
    assert.deepEqual(steps, MELODY.map(note => note.midi - 64), JSON.stringify(options));
    notes.forEach((note, i) => assert.ok(Math.abs(note.start - MELODY[i].start) < 0.09, `start ${i}: ${note.start}`));
  }
});

test("one long note with vibrato stays one note", () => {
  const notes = transcribe(sing([{ midi: 57, start: 0, length: 2 }], { vibrato: 0.5 }), RATE);
  assert.equal(notes.length, 1);
  assert.ok(notes[0].length > 1.7);
});

test("silence gives no notes and notes never overlap", () => {
  assert.deepEqual(transcribe(new Float32Array(RATE), RATE), []);
  const notes = transcribe(sing(MELODY), RATE);
  notes.slice(1).forEach((note, i) => assert.ok(note.start >= notes[i].start + notes[i].length - 0.002));
});

test("splits Turkish and English words", () => {
  assert.deepEqual(syllables("haftası"), ["haf", "ta", "sı"]);
  assert.deepEqual(syllables("geceler", true), ["ge", "ce", "ler"]);
  assert.deepEqual(syllables("saat").join(""), "saat");
  assert.deepEqual(syllables("finger"), ["fin", "ger"]);
  assert.deepEqual(syllables("hmm"), ["hmm"]);
  const counts = {
    love: 1, "loved,": 1, times: 1, the: 1, "we're": 1, "don't": 1, "can't": 1, lonely: 2, someone: 2, sometimes: 2,
    table: 2, tables: 2, pulled: 1, wanted: 2, faces: 2, "isn't": 2, "didn't": 2, maybe: 2, every: 2, going: 2, playing: 2, SpongeBob: 2,
    nation: 2, idiot: 3, media: 3, everything: 3, everybody: 4, believe: 2, desire: 2, television: 4, tomorrow: 3
  };
  for (const [word, count] of Object.entries(counts)) {
    assert.equal(syllables(word).length, count, word);
    assert.equal(syllables(word).join(""), word);
  }
});

test("a new line of words starts after a rest", () => {
  const notes = [0, 1, 2, 3, 5, 6, 7, 8, 9].map(start => ({ midi: 60, start, length: 1 }));
  const words = addWords(notes, "one two three\n\nfour five six seven eight").map(note => note.text?.trim());
  assert.deepEqual(words, ["one", "two", "three", undefined, "four five", "six", "se", "ven", "eight"]);
  assert.equal(addWords(notes, "one two three\nfour five six seven eight").filter(note => note.text?.endsWith("\n")).length, 2);
});

test("finds the sung part inside longer words", () => {
  const lengths = [3, 5, 2, 6];
  const notes = lengths.flatMap((length, line) =>
    Array.from({ length }, (_, i) => ({ midi: 60, start: line * 8 + i, length: 1 })));
  const row = (length, word) => Array(length).fill(word).join(" ");
  const part = lengths.map((length, line) => row(length, ["one", "two", "three", "four"][line]));
  const longer = [row(9, "no"), row(8, "no"), ...part, row(9, "no")].join("\n");
  const found = addWords(notes, longer).map(note => note.text).join("");
  assert.equal(found, `${part.join("\n")}\n`);
});

test("cleans pasted words", () => {
  const pasted = "[Chorus]\n[la la](https://example.com/1)\nla (oh yeah) la\n\n123\n[Verse 1]";
  assert.deepEqual(cleanLyrics(pasted), ["la la", "la   la"]);
});

test("puts the words on the notes in order", () => {
  const notes = Array.from({ length: 6 }, (_, i) => ({ midi: 60, start: i, length: 1 }));
  const same = addWords(notes, "gece yarısı\n");
  assert.deepEqual(same.map(note => note.text), ["ge", "ce ", "ya", "rı", "sı\n", undefined]);
  const many = addWords(notes, "la la la la la la la la la la la la");
  assert.equal(many.map(note => note.text).join(""), "la ".repeat(11) + "la\n");
  assert.ok(addWords(notes, "").every(note => note.text === undefined));
});
