import { STEPS, midiAt } from "./music.js";

const VISION = "https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.4.0";
const MODEL = "https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task";
const FINGER_OCTAVES = { 1: 3, 2: 4, 3: 5 };
const PINCH_ON = 0.25;
const PINCH_OFF = 0.4;
const FINGER_OPEN = 1.15;
const THUMB_OPEN = 0.6;
const STABLE_FRAMES = 5;

export const LANES_TOP = 0.1;
export const LANES_HEIGHT = 0.8;

const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const openness = (hand, tip, joint) => distance(hand[tip], hand[0]) / distance(hand[joint], hand[0]);

class Stable {
  constructor(value) {
    this.value = value;
    this.candidate = value;
    this.count = 0;
  }

  push(value) {
    this.count = value === this.candidate ? this.count + 1 : 1;
    this.candidate = value;
    if (this.count >= STABLE_FRAMES) this.value = value;
  }
}

export class HandTracker {
  constructor(video) {
    this.video = video;
    this.onPinch = () => {};
    this.ready = null;
    this.landmarker = null;
    this.left = null;
    this.right = null;
    this.lane = -1;
    this.pinched = false;
    this.octaveState = new Stable(4);
    this.shiftState = new Stable(0);
    this.smoothY = null;
    this.lastFrame = -1;
  }

  get octave() {
    return this.octaveState.value;
  }

  get shift() {
    return this.shiftState.value;
  }

  start() {
    this.ready ??= this.open().catch(error => {
      this.ready = null;
      throw error;
    });
    return this.ready;
  }

  async open() {
    const stream = await navigator.mediaDevices.getUserMedia({ video: { width: 960, height: 720 } });
    this.video.srcObject = stream;
    await this.video.play();
    if (this.landmarker) return;
    const { FilesetResolver, HandLandmarker } = await import(`${VISION}/vision_bundle.mjs`);
    const files = await FilesetResolver.forVisionTasks(`${VISION}/wasm`);
    this.landmarker = await HandLandmarker.createFromOptions(files, {
      baseOptions: { modelAssetPath: MODEL, delegate: "GPU" },
      runningMode: "VIDEO",
      numHands: 2
    });
  }

  stop() {
    for (const track of this.video.srcObject?.getTracks() ?? []) track.stop();
    this.video.srcObject = null;
    this.ready = null;
  }

  update() {
    if (!this.landmarker || this.video.readyState < 2 || this.video.currentTime === this.lastFrame) return;
    this.lastFrame = this.video.currentTime;
    const now = performance.now();
    this.read(this.landmarker.detectForVideo(this.video, now).landmarks, now);
  }

  read(hands, now) {
    this.left = null;
    this.right = null;
    for (const hand of hands) {
      if (1 - hand[0].x < 0.5) this.left = hand;
      else this.right = hand;
    }
    this.readLeft();
    this.readRight(now);
  }

  readLeft() {
    if (!this.left) {
      this.octaveState.count = 0;
      this.shiftState.push(0);
      return;
    }
    const fingers = [[8, 6], [12, 10], [16, 14]]
      .filter(([tip, joint]) => openness(this.left, tip, joint) > FINGER_OPEN).length;
    if (FINGER_OCTAVES[fingers]) this.octaveState.push(FINGER_OCTAVES[fingers]);
    else this.octaveState.count = 0;
    const sharp = openness(this.left, 20, 18) > FINGER_OPEN;
    const flat = distance(this.left[4], this.left[5]) / distance(this.left[0], this.left[9]) > THUMB_OPEN;
    this.shiftState.push(Number(sharp) - Number(flat));
  }

  readRight(now) {
    if (!this.right) {
      this.lane = -1;
      this.smoothY = null;
      return;
    }
    const y = this.right[9].y;
    this.smoothY = this.smoothY === null ? y : this.smoothY * 0.6 + y * 0.4;
    const lane = Math.floor((this.smoothY - LANES_TOP) / (LANES_HEIGHT / STEPS.length));
    this.lane = Math.min(STEPS.length - 1, Math.max(0, lane));
    const gap = distance(this.right[4], this.right[8]) / distance(this.right[0], this.right[9]);
    if (!this.pinched && gap < PINCH_ON) {
      this.pinched = true;
      this.onPinch({ lane: this.lane, midi: midiAt(this.lane, this.octave, this.shift) }, now);
    } else if (this.pinched && gap > PINCH_OFF) {
      this.pinched = false;
    }
  }
}
