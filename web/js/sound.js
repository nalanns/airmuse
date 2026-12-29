import { loadSamples } from "./samples.js";

const Tone = globalThis.Tone;
const USUAL_VOLUME = -8;
const SHORTEST_PIANO = 0.45;
let loading = null;
let samples = null;

export function useRealSounds() {
  loading = loadSamples(rawContext()).then(loaded => { samples = loaded; }).catch(error => console.warn(error.message));
}

export const realSounds = () => samples;

export async function unlockSound() {
  await Tone.start();
  Tone.getContext().lookAhead = 0;
  await loading;
}

export const audioTime = () => Tone.getContext().rawContext.currentTime;
export const rawContext = () => Tone.getContext().rawContext;

class Synth {
  constructor(volume) {
    this.synth = new Tone.PolySynth(Tone.Synth, {
      oscillator: { type: "triangle" },
      envelope: { attack: 0.01, decay: 0.2, sustain: 0.4, release: 0.6 }
    }).toDestination();
    this.synth.volume.value = volume;
  }

  play(midi, seconds = 0.3, at = undefined) {
    this.synth.triggerAttackRelease(Tone.Frequency(midi, "midi").toFrequency(), seconds, at);
  }

  stop() {
    this.synth.releaseAll();
    this.synth.dispose();
  }
}

class Piano {
  constructor(volume) {
    this.sound = samples.open("piano", 10 ** ((volume - USUAL_VOLUME) / 20));
  }

  play(midi, seconds = 0.3, at = undefined) {
    this.sound.play(midi, at, Math.max(SHORTEST_PIANO, seconds));
  }

  stop() {
    this.sound.stop();
  }
}

export const openInstrument = (volume = USUAL_VOLUME) => (samples ? new Piano(volume) : new Synth(volume));
