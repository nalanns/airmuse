import { rawContext, realSounds } from "./sound.js";

const AHEAD = 1.2;
const TICK_MS = 200;
const COUNT_IN = 2.5;
const DRUMS = [[0, 1], [1, 0.75], [2, 0.6], [3, 0.6]];
const USUAL_VOLUME = 0.6;
const STRUM = 0.012;
const HIGH_CHORD = 55;
const KICK = 0;
const SNARE = 1;
const STICK = 3;
const BASS = 0;
const PARTS = [
  { shape: "triangle", cutoff: 700, level: 0.4 },
  { shape: "sawtooth", cutoff: 1500, level: 0.06 }
];

export function withCountIn(drums, bpm) {
  if (!drums.length || !bpm || drums[0][0] < 0) return drums;
  const beat = 60 / bpm;
  const count = [4, 3, 2, 1].map(left => [-left * beat, STICK]).filter(([time]) => time >= -COUNT_IN);
  return [...count, ...drums];
}

export function withLowString(band) {
  const chords = new Map();
  for (const event of band) if (event[3] !== BASS) chords.set(event[0], [...(chords.get(event[0]) ?? []), event]);
  const low = [...chords.values()].filter(chord => chord.length > 2).flatMap(chord => {
    const [time, length, midi, kind] = chord.reduce((lowest, event) => (event[2] < lowest[2] ? event : lowest));
    return midi < HIGH_CHORD ? [] : [[time, length, midi - 12, kind]];
  });
  return [...band, ...low].sort((a, b) => a[0] - b[0] || a[2] - b[2]);
}

export class Band {
  constructor({ drums = [], band = [] }, startAt, { bpm, volume = 0.6 } = {}) {
    this.context = rawContext();
    this.startAt = startAt;
    const real = realSounds();
    this.sounds = real && Object.fromEntries(["guitar", "bass", "drums"].map(name => [name, real.open(name, volume / USUAL_VOLUME)]));
    this.strum = { at: null, strings: 0 };
    this.parts = [
      { events: withCountIn(drums, bpm), next: 0, play: (at, [, kind]) => (real ? this.realDrum(kind, at) : this.drum(kind, at)) },
      {
        events: real ? withLowString(band) : band,
        next: 0,
        play: (at, [, length, midi, kind]) => (real ? this.realNote(at, length, midi, kind) : this.note(at, length, midi, kind))
      }
    ];
    this.output = this.context.createDynamicsCompressor();
    this.volume = this.context.createGain();
    this.volume.gain.value = volume;
    this.output.connect(this.volume);
    this.volume.connect(this.context.destination);
    this.filters = PARTS.map(({ cutoff }) => {
      const filter = this.context.createBiquadFilter();
      filter.type = "lowpass";
      filter.frequency.value = cutoff;
      filter.connect(this.output);
      return filter;
    });
    this.noise = this.context.createBuffer(1, this.context.sampleRate * 0.3, this.context.sampleRate);
    const samples = this.noise.getChannelData(0);
    for (let i = 0; i < samples.length; i++) samples[i] = Math.random() * 2 - 1;
    this.timer = setInterval(() => this.update(), TICK_MS);
    this.update();
  }

  update() {
    const now = this.context.currentTime;
    for (const part of this.parts) {
      while (part.next < part.events.length) {
        const event = part.events[part.next];
        const at = this.startAt + event[0];
        if (at > now + AHEAD) break;
        if (at >= now) part.play(at, event);
        part.next++;
      }
    }
  }

  realNote(at, length, midi, kind) {
    if (kind === BASS) {
      this.sounds.bass.play(midi, at, length);
      return;
    }
    this.strum = { at, strings: this.strum.at === at ? this.strum.strings + 1 : 0 };
    this.sounds.guitar.play(midi, at + STRUM * this.strum.strings, length, 0.85 + 0.15 * Math.random());
  }

  realDrum(kind, at) {
    const [place, loudness] = DRUMS[kind];
    this.sounds.drums.play(place, at, Infinity, loudness * (0.85 + 0.15 * Math.random()));
  }

  note(at, length, midi, kind) {
    const { shape, level } = PARTS[kind];
    const end = at + Math.max(0.08, length);
    const gain = this.context.createGain();
    gain.gain.setValueAtTime(0, at);
    gain.gain.linearRampToValueAtTime(level, at + 0.01);
    gain.gain.setTargetAtTime(level * (kind === BASS ? 0.6 : 0.3), at + 0.01, 0.3);
    gain.gain.setTargetAtTime(0, end, 0.03);
    gain.connect(this.filters[kind]);
    const tone = this.context.createOscillator();
    tone.type = shape;
    tone.frequency.value = 440 * 2 ** ((midi - 69) / 12);
    tone.connect(gain);
    tone.start(at);
    tone.stop(end + 0.2);
  }

  drum(kind, at) {
    if (kind === KICK) this.kick(at);
    else if (kind === SNARE) this.burst(at, 1500, 0.16, 0.4);
    else if (kind === STICK) this.burst(at, 3000, 0.04, 0.8);
    else this.burst(at, 7000, 0.05, 0.15);
  }

  fade(at, level, seconds) {
    const gain = this.context.createGain();
    gain.gain.setValueAtTime(level, at);
    gain.gain.exponentialRampToValueAtTime(0.001, at + seconds);
    gain.connect(this.output);
    return gain;
  }

  kick(at) {
    const tone = this.context.createOscillator();
    tone.frequency.setValueAtTime(130, at);
    tone.frequency.exponentialRampToValueAtTime(42, at + 0.12);
    tone.connect(this.fade(at, 0.9, 0.28));
    tone.start(at);
    tone.stop(at + 0.3);
  }

  burst(at, cutoff, seconds, level) {
    const source = this.context.createBufferSource();
    source.buffer = this.noise;
    const filter = this.context.createBiquadFilter();
    filter.type = "highpass";
    filter.frequency.value = cutoff;
    source.connect(filter);
    filter.connect(this.fade(at, level, seconds));
    source.start(at);
    source.stop(at + seconds);
  }

  stop() {
    clearInterval(this.timer);
    for (const sound of Object.values(this.sounds ?? {})) sound.stop();
    this.volume.disconnect();
  }
}
