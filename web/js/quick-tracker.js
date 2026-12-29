import { HandTracker, LANES_HEIGHT, LANES_TOP } from "./hands.js";
import { STEPS, midiAt } from "./music.js";

const TOUCHING = 0.3;
const CLOSING = 0.05;
const RELEASE = 0.1;
const SURELY_OPEN = 0.45;
const SMOOTHING = 0.55;
const LANE_EDGE = 0.12;

const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
export const thumbGap = hand => distance(hand[4], hand[8]) / distance(hand[0], hand[9]);

export class PinchFinder {
  constructor() {
    this.pinched = false;
    this.smallest = Infinity;
    this.largest = 0;
  }

  push(gap) {
    if (this.pinched) {
      this.smallest = Math.min(this.smallest, gap);
      if (gap > this.smallest + RELEASE || gap > SURELY_OPEN) {
        this.pinched = false;
        this.largest = gap;
      }
      return false;
    }
    this.largest = Math.max(this.largest, gap);
    if (gap >= TOUCHING || gap > this.largest - CLOSING) return false;
    this.pinched = true;
    this.smallest = gap;
    return true;
  }
}

export class QuickTracker extends HandTracker {
  constructor(video) {
    super(video);
    this.oneHand = true;
    this.finder = new PinchFinder();
    this.position = null;
    this.frames = [];
  }

  get lost() {
    return this.oneHand && !this.right;
  }

  read(hands, now) {
    if (!this.oneHand) {
      super.read(hands, now);
      return;
    }
    this.left = null;
    const sides = [...hands].sort((a, b) => a[0].x - b[0].x);
    this.right = sides[0] ?? null;
    this.frames.push({ now, hand: this.right });
    this.readRight(now);
  }

  readRight(now) {
    if (!this.oneHand) {
      super.readRight(now);
      return;
    }
    if (!this.right) {
      this.lane = -1;
      this.position = null;
      return;
    }
    const target = (this.right[9].y - LANES_TOP) / (LANES_HEIGHT / STEPS.length);
    this.position = this.position === null ? target : this.position + (target - this.position) * SMOOTHING;
    const inside = this.position > this.lane - LANE_EDGE && this.position < this.lane + 1 + LANE_EDGE;
    if (this.lane < 0 || !inside) this.lane = Math.min(STEPS.length - 1, Math.max(0, Math.floor(this.position)));
    const started = this.finder.push(thumbGap(this.right));
    this.pinched = this.finder.pinched;
    if (started) this.onPinch({ lane: this.lane, position: target, midi: midiAt(this.lane, 4, 0) }, now);
  }
}
