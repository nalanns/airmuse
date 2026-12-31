import { loadSamples } from "./samples.js";

let context = null;
let piano = null;

function unlock() {
  if (!context) {
    if (navigator.audioSession) navigator.audioSession.type = "playback";
    context = new AudioContext({ latencyHint: "interactive" });
    loadSamples(context, ["piano"])
      .then(samples => { piano = samples.open("piano", 1.3); })
      .catch(error => console.warn(error.message));
  }
  context.resume();
  navigator.wakeLock?.request("screen").catch(() => null);
}

function play(midi, seconds, delay) {
  piano?.play(midi, context.currentTime + delay, Math.max(0.5, seconds));
}

function wrong() {
  if (!context) return;
  const tone = context.createOscillator();
  const gain = context.createGain();
  const now = context.currentTime;
  tone.type = "triangle";
  tone.frequency.setValueAtTime(110, now);
  tone.frequency.exponentialRampToValueAtTime(70, now + 0.16);
  gain.gain.setValueAtTime(0.25, now);
  gain.gain.exponentialRampToValueAtTime(0.001, now + 0.18);
  tone.connect(gain);
  gain.connect(context.destination);
  tone.start(now);
  tone.stop(now + 0.2);
}

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && context) unlock();
});

globalThis.airMuseSounds = { unlock, play, wrong };
