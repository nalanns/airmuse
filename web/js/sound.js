const Tone = globalThis.Tone;

export async function unlockSound() {
  await Tone.start();
  Tone.getContext().lookAhead = 0;
}

export const audioTime = () => Tone.getContext().rawContext.currentTime;
export const rawContext = () => Tone.getContext().rawContext;

export class Instrument {
  constructor(volume = -8) {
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
