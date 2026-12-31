const LIBRARY = "https://cdn.jsdelivr.net/npm/@huggingface/transformers@3.7.1";
const MODEL = "onnx-community/whisper-base";

let whisper = null;

async function open() {
  const { pipeline } = await import(LIBRARY);
  const files = new Map();
  return pipeline("automatic-speech-recognition", MODEL, {
    dtype: "q8",
    device: "wasm",
    progress_callback: ({ status, file, loaded, total }) => {
      if (status !== "progress" || !total) return;
      files.set(file, [loaded, total]);
      const [done, all] = [...files.values()].reduce(([a, b], [c, d]) => [a + c, b + d], [0, 0]);
      postMessage({ type: "loading", percent: Math.round(100 * done / all) });
    }
  });
}

onmessage = async ({ data }) => {
  try {
    whisper ??= open().catch(error => {
      whisper = null;
      throw error;
    });
    const transcribe = await whisper;
    postMessage({ type: "listening" });
    const { text } = await transcribe(data, { language: "en", task: "transcribe" });
    postMessage({ type: "done", text });
  } catch (error) {
    postMessage({ type: "failed", message: error.message });
  }
};
