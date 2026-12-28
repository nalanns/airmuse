import { signNamed } from "./signs.js";

const PINCH_ON = 0.6;
const PINCH_OFF = 0.35;
const SURE = 0.5;

export function features(hand, aspect) {
  const [wrist, middle] = [hand[0], hand[9]];
  const scale = Math.hypot((middle.x - wrist.x) * aspect, middle.y - wrist.y) || 1;
  return hand.slice(1).flatMap(point => [(point.x - wrist.x) * aspect / scale, (point.y - wrist.y) / scale]);
}

export function forward(layers, input) {
  let values = input;
  layers.forEach(({ weight, bias }, index) => {
    values = weight.map((row, i) => row.reduce((sum, w, j) => sum + w * values[j], bias[i]));
    if (index < layers.length - 1) values = values.map(value => Math.max(0, value));
  });
  const largest = Math.max(...values);
  const powers = values.map(value => Math.exp(value - largest));
  const total = powers.reduce((a, b) => a + b, 0);
  return powers.map(power => power / total);
}

export class HandModel {
  constructor({ signs, layers }) {
    this.layers = layers;
    this.signs = signs.map(signNamed);
    this.pinch = this.signs.findIndex(sign => sign.pinch);
  }

  static async load(address) {
    const response = await fetch(address);
    if (!response.ok) throw new Error(`The hand model was not found (${response.status}).`);
    return new HandModel(await response.json());
  }

  predict(hand, aspect) {
    return forward(this.layers, features(hand, aspect));
  }

  pinched(hand, before, aspect) {
    return this.predict(hand, aspect)[this.pinch] > (before ? PINCH_OFF : PINCH_ON);
  }

  leftHand(hand, before, aspect) {
    const chances = this.predict(hand, aspect);
    const best = chances.indexOf(Math.max(...chances));
    const sign = this.signs[best];
    if (chances[best] < SURE || !sign.octave) return { octave: null, shift: 0 };
    return { octave: sign.octave, shift: sign.shift };
  }
}
