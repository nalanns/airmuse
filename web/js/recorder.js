import { openMicrophone } from "./microphone.js";

const RATE = 16000;

export class VoiceRecorder {
  static async open() {
    return new VoiceRecorder(await openMicrophone({ echoCancellation: false }));
  }

  constructor(microphone) {
    this.microphone = microphone;
    this.parts = [];
    this.recorder = new MediaRecorder(microphone.stream);
    this.recorder.ondataavailable = event => this.parts.push(event.data);
    this.recorder.start();
  }

  pitch() {
    return this.microphone.pitch();
  }

  async finish() {
    const stopped = new Promise(resolve => { this.recorder.onstop = resolve; });
    this.recorder.stop();
    await stopped;
    this.microphone.close();
    const recording = await new Blob(this.parts, { type: this.recorder.mimeType }).arrayBuffer();
    const audio = await new OfflineAudioContext(1, 1, RATE).decodeAudioData(recording);
    return writeNotes(audio.getChannelData(0).slice());
  }

  cancel() {
    if (this.recorder.state !== "inactive") this.recorder.stop();
    this.microphone.close();
  }
}

function writeNotes(samples) {
  const worker = new Worker(new URL("./transcribe-worker.js", import.meta.url), { type: "module" });
  return new Promise((resolve, reject) => {
    worker.onmessage = event => resolve(event.data);
    worker.onerror = () => reject(new Error("The recording could not be read."));
    worker.postMessage({ samples, rate: RATE }, [samples.buffer]);
  }).finally(() => worker.terminate());
}
