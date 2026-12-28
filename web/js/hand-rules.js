const PINCH_ON = 0.25;
const PINCH_OFF = 0.4;
const FINGER_OPEN = 1.15;
const THUMB_OPEN = 0.6;
const FINGER_OCTAVES = { 1: 3, 2: 4, 3: 5 };

const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const openness = (hand, tip, joint) => distance(hand[tip], hand[0]) / distance(hand[joint], hand[0]);

export const rules = {
  pinched(hand, before) {
    const gap = distance(hand[4], hand[8]) / distance(hand[0], hand[9]);
    return before ? gap <= PINCH_OFF : gap < PINCH_ON;
  },

  leftHand(hand) {
    const fingers = [[8, 6], [12, 10], [16, 14]]
      .filter(([tip, joint]) => openness(hand, tip, joint) > FINGER_OPEN).length;
    const sharp = openness(hand, 20, 18) > FINGER_OPEN;
    const flat = distance(hand[4], hand[5]) / distance(hand[0], hand[9]) > THUMB_OPEN;
    return { octave: FINGER_OCTAVES[fingers] ?? null, shift: Number(sharp) - Number(flat) };
  }
};
