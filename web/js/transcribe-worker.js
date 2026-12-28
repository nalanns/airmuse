import { transcribe } from "./transcribe.js";

onmessage = event => postMessage(transcribe(event.data.samples, event.data.rate));
