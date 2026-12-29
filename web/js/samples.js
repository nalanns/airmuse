const FOLDER = new URL("../sounds/", import.meta.url);
const SOUNDS = {
  piano: { lowest: 45, step: 3, slot: 3, level: 0.75, fade: 0.12, room: 0.16 },
  guitar: { lowest: 37, step: 3, slot: 2, level: 0.1, fade: 0.08, room: 0.14 },
  bass: { lowest: 24, step: 4, slot: 2, level: 0.23, fade: 0.05, room: 0 },
  drums: { lowest: 0, step: 1, slot: 0.6, level: 0.39, fade: 0.05, room: 0.06 }
};
const ROOM_SECONDS = 1.6;

function room(context) {
  const length = Math.round(ROOM_SECONDS * context.sampleRate);
  const echo = context.createBuffer(2, length, context.sampleRate);
  for (let channel = 0; channel < 2; channel++) {
    const samples = echo.getChannelData(channel);
    for (let i = 0; i < length; i++) samples[i] = (Math.random() * 2 - 1) * Math.exp(-5 * i / length);
  }
  const convolver = context.createConvolver();
  convolver.buffer = echo;
  convolver.connect(context.destination);
  return convolver;
}

export function closest({ lowest, step }, count, midi) {
  const index = Math.max(0, Math.min(count - 1, Math.round((midi - lowest) / step)));
  return { index, rate: 2 ** ((midi - lowest - index * step) / 12) };
}

export async function loadSamples(context) {
  const names = Object.keys(SOUNDS);
  const buffers = await Promise.all(names.map(async name => {
    const response = await fetch(new URL(`${name}.flac`, FOLDER));
    if (!response.ok) throw new Error(`The sound of the ${name} is missing.`);
    return context.decodeAudioData(await response.arrayBuffer());
  }));
  return new Samples(context, Object.fromEntries(names.map((name, i) => [name, buffers[i]])));
}

export class Samples {
  constructor(context, buffers) {
    this.context = context;
    this.buffers = buffers;
    this.room = room(context);
  }

  open(name, volume = 1) {
    const output = this.context.createGain();
    output.gain.value = volume * SOUNDS[name].level;
    output.connect(this.context.destination);
    const send = this.context.createGain();
    send.gain.value = SOUNDS[name].room;
    output.connect(send);
    send.connect(this.room);
    return {
      play: (midi, at, seconds, loudness) => this.play(name, output, midi, at, seconds, loudness),
      stop: () => {
        output.gain.setTargetAtTime(0, this.context.currentTime, 0.03);
        setTimeout(() => {
          output.disconnect();
          send.disconnect();
        }, 300);
      }
    };
  }

  play(name, output, midi, at = this.context.currentTime, seconds = Infinity, loudness = 1) {
    const { slot, fade } = SOUNDS[name];
    const buffer = this.buffers[name];
    const { index, rate } = closest(SOUNDS[name], Math.round(buffer.duration / slot), midi);
    const source = this.context.createBufferSource();
    source.buffer = buffer;
    source.playbackRate.value = rate;
    const gain = this.context.createGain();
    gain.gain.setValueAtTime(loudness, at);
    if (seconds < slot) gain.gain.setTargetAtTime(0, at + seconds, fade);
    source.connect(gain);
    gain.connect(output);
    source.start(at, index * slot, Math.min(slot, (seconds + 8 * fade) * rate));
  }
}
