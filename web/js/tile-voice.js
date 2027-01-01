import { VoiceQuestion } from "./question.js";

const RATE = 16000;

let voice = null;

export function wavFrom(samples) {
  const view = new DataView(new ArrayBuffer(44 + 2 * samples.length));
  const text = (at, word) => [...word].forEach((letter, i) => view.setUint8(at + i, letter.charCodeAt(0)));
  text(0, "RIFF");
  view.setUint32(4, 36 + 2 * samples.length, true);
  text(8, "WAVEfmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, RATE, true);
  view.setUint32(28, 2 * RATE, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  text(36, "data");
  view.setUint32(40, 2 * samples.length, true);
  samples.forEach((value, i) => view.setInt16(44 + 2 * i, 32767 * Math.max(-1, Math.min(1, value)), true));
  return new Uint8Array(view.buffer);
}

function session(type) {
  if (globalThis.navigator?.audioSession) navigator.audioSession.type = type;
}

async function start(onLimit) {
  session("play-and-record");
  try {
    voice = await VoiceQuestion.open(onLimit);
  } catch (error) {
    session("playback");
    throw error;
  }
}

async function finish() {
  const current = voice;
  voice = null;
  try {
    return wavFrom(await current.finish());
  } finally {
    session("playback");
  }
}

function cancel() {
  voice?.cancel();
  voice = null;
  session("playback");
}

globalThis.airMuseVoice = {
  available: () => Boolean(navigator.mediaDevices?.getUserMedia && globalThis.MediaRecorder),
  start,
  finish,
  cancel
};
