import { api } from "./api.js";
import { $ } from "./dom.js";
import { HandTracker } from "./hands.js";
import { SIGNS } from "./signs.js";
import { audioTime, openInstrument, unlockSound } from "./sound.js";

const PREPARE = 2;
const RECORD = 2.5;
const TAPS = 24;
const TAP_EVERY = 0.9;
const TAP_LEAD = 3;
const ROUNDS = [
  { split: "train", hand: () => "right" },
  { split: "train", hand: () => "left" },
  { split: "test", hand: sign => sign.hand }
];
const AMBER = "#ffb547";
const GREY = "#3a3f58";
const GREEN = "#7bd88f";

const tracker = new HandTracker($("video"));
const screen = $("canvas").getContext("2d");
const samples = [];
let onHand = () => {};

tracker.read = (hands, now) => {
  const { width, height } = screen.canvas;
  screen.clearRect(0, 0, width, height);
  screen.fillStyle = AMBER;
  for (const point of hands[0] ?? []) {
    screen.beginPath();
    screen.arc((1 - point.x) * width, point.y * height, 6, 0, Math.PI * 2);
    screen.fill();
  }
  onHand(hands[0] ?? null, now);
};

const round = value => Math.round(value * 10000) / 10000;
const flat = hand => hand.flatMap(point => [round(point.x), round(point.y)]);
const frame = () => new Promise(resolve => requestAnimationFrame(resolve));

function drawSign(sign, mirrored) {
  const ctx = $("sign").getContext("2d");
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.clearRect(0, 0, 420, 420);
  if (mirrored) ctx.setTransform(-1, 0, 0, 1, 420, 0);
  const bar = (x, y, length, angle, open) => {
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(angle);
    ctx.fillStyle = open ? AMBER : GREY;
    ctx.beginPath();
    ctx.roundRect(-20, -length, 40, length + 20, 20);
    ctx.fill();
    ctx.restore();
  };
  const lengths = [0, 170, 185, 170, 135];
  for (let i = 1; i < 5; i++) {
    bar(95 + i * 50, 235 + (i === 4 ? 12 : 0), sign.open[i] ? lengths[i] : 30, (i - 2.4) * 0.08, sign.open[i]);
  }
  ctx.fillStyle = "#5b617a";
  ctx.beginPath();
  ctx.roundRect(122, 225, 200, 165, 44);
  ctx.fill();
  if (sign.pinch) {
    bar(148, 232, 95, -0.95, true);
    bar(140, 330, 130, -0.62, true);
    ctx.fillStyle = GREEN;
    ctx.beginPath();
    ctx.arc(65, 200, 26, 0, Math.PI * 2);
    ctx.fill();
  } else {
    bar(140, 330, sign.open[0] ? 120 : 24, sign.open[0] ? -1.05 : 0.5, sign.open[0]);
  }
}

async function waitForHand(seconds, use) {
  let done = 0, last = null;
  onHand = (hand, now) => {
    const passed = last === null ? 0 : Math.min(0.1, (now - last) / 1000);
    last = now;
    if (hand) {
      done += passed;
      use?.(hand, now);
    }
    $("hint").textContent = hand ? "" : "I cannot see your hand";
    $("meter").style.width = use ? `${Math.min(100, 100 * done / seconds)}%` : "0";
  };
  while (done < seconds) {
    tracker.update();
    await frame();
  }
  onHand = () => {};
}

async function recordSigns(beeper) {
  let step = 0;
  for (const [index, { split, hand }] of ROUNDS.entries()) {
    for (const sign of SIGNS) {
      const side = hand(sign);
      step++;
      $("step").textContent = `${step} of ${ROUNDS.length * SIGNS.length}, ${side} hand`;
      $("sign-text").textContent = sign.text;
      drawSign(sign, side === "left");
      await waitForHand(PREPARE);
      beeper.play(76, 0.1);
      await waitForHand(RECORD, (points, now) => {
        samples.push({ sign: sign.name, round: index + 1, split, side, time: round(now / 1000), points: flat(points) });
      });
    }
  }
}

async function recordTaps(beeper) {
  const pinch = SIGNS.find(sign => sign.pinch);
  $("step").textContent = "Last step, right hand";
  $("sign-text").textContent = `Pinch on every beep, ${TAPS} times`;
  drawSign(pinch, false);
  await waitForHand(PREPARE);
  const first = audioTime() + TAP_LEAD;
  const offset = performance.now() / 1000 - audioTime();
  const beeps = Array.from({ length: TAPS }, (_, i) => first + i * TAP_EVERY);
  beeps.forEach((at, i) => beeper.play(i % 4 ? 72 : 79, 0.08, at));
  const frames = [];
  onHand = (hand, now) => frames.push({ time: round(now / 1000), points: hand ? flat(hand) : null });
  const end = beeps.at(-1) + 1;
  while (audioTime() < end) {
    tracker.update();
    const left = first - audioTime();
    $("hint").textContent = left > 0 ? `Starts in ${Math.ceil(left)}` : "";
    $("meter").style.width = `${Math.max(0, 100 * (audioTime() - first) / (end - first))}%`;
    await frame();
  }
  onHand = () => {};
  return { beeps: beeps.map(at => round(at + offset)), frames };
}

$("begin").onclick = async () => {
  $("begin").disabled = true;
  $("collect-status").textContent = "Starting the camera…";
  try {
    await unlockSound();
    await tracker.start();
  } catch (error) {
    $("collect-status").textContent = `The camera could not start: ${error.message}`;
    $("begin").disabled = false;
    return;
  }
  $("intro").hidden = true;
  samples.length = 0;
  const beeper = openInstrument(-12);
  await recordSigns(beeper);
  const taps = await recordTaps(beeper);
  beeper.stop();
  tracker.stop();
  $("intro").hidden = false;
  $("collect-status").textContent = "Saving…";
  try {
    const { file } = await api.post("hand-recordings", { aspect: round(tracker.aspect), samples, taps });
    $("collect-status").textContent = `Saved as ${file}. Thank you!`;
    $("begin").textContent = "Record another person";
  } catch (error) {
    $("collect-status").textContent = error.message;
  }
  $("begin").disabled = false;
};
