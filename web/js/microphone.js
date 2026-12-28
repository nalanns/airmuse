import { detectPitch, toMidi } from "./pitch.js";
import { rawContext } from "./sound.js";

export async function openMicrophone({ echoCancellation = true } = {}) {
  const stream = await navigator.mediaDevices.getUserMedia({
    audio: { echoCancellation, noiseSuppression: false, autoGainControl: true }
  });
  const context = rawContext();
  const analyser = context.createAnalyser();
  analyser.fftSize = 2048;
  const source = context.createMediaStreamSource(stream);
  source.connect(analyser);
  const samples = new Float32Array(analyser.fftSize);
  return {
    stream,
    pitch() {
      analyser.getFloatTimeDomainData(samples);
      const frequency = detectPitch(samples, context.sampleRate);
      return frequency === null ? null : toMidi(frequency);
    },
    close() {
      source.disconnect();
      for (const track of stream.getTracks()) track.stop();
    }
  };
}
