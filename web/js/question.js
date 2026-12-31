const LONGEST = 15;
const RATE = 16000;

let worker = null;

export function questionFrom(text) {
  const words = text.replace(/\[[^\]]*\]|\([^)]*\)|♪/g, " ").replace(/\s+/g, " ").trim();
  return /\p{L}/u.test(words) ? words.slice(0, 300) : "";
}

export class VoiceQuestion {
  static async open(onLimit) {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } });
    return new VoiceQuestion(stream, onLimit);
  }

  constructor(stream, onLimit) {
    this.stream = stream;
    this.parts = [];
    this.recorder = new MediaRecorder(stream);
    this.recorder.ondataavailable = event => this.parts.push(event.data);
    this.recorder.start();
    this.timer = setTimeout(onLimit, LONGEST * 1000);
  }

  async finish() {
    clearTimeout(this.timer);
    const stopped = new Promise(resolve => { this.recorder.onstop = resolve; });
    this.recorder.stop();
    await stopped;
    this.release();
    const data = await new Blob(this.parts, { type: this.recorder.mimeType }).arrayBuffer();
    const sound = await new OfflineAudioContext(1, 1, RATE).decodeAudioData(data);
    return sound.getChannelData(0);
  }

  cancel() {
    clearTimeout(this.timer);
    if (this.recorder.state !== "inactive") this.recorder.stop();
    this.release();
  }

  release() {
    for (const track of this.stream.getTracks()) track.stop();
  }
}

export function writeQuestion(samples, onStatus) {
  worker ??= new Worker(new URL("./whisper-worker.js", import.meta.url), { type: "module" });
  return new Promise((resolve, reject) => {
    const fail = message => {
      worker.terminate();
      worker = null;
      reject(new Error(`Whisper could not start: ${message}`));
    };
    worker.onerror = event => fail(event.message || "no connection");
    worker.onmessage = ({ data }) => {
      if (data.type === "loading") onStatus(`Downloading Whisper, only the first time: ${data.percent}%`);
      else if (data.type === "listening") onStatus("Whisper is writing your question…");
      else if (data.type === "done") resolve(questionFrom(data.text));
      else fail(data.message);
    };
    worker.postMessage(samples);
  });
}
