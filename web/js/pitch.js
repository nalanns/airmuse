const LOWEST = 70;
const HIGHEST = 1100;
const THRESHOLD = 0.15;
const QUIET = 0.008;

export const toMidi = frequency => 69 + 12 * Math.log2(frequency / 440);

export function detectPitch(samples, sampleRate) {
  const maxLag = Math.floor(sampleRate / LOWEST);
  const minLag = Math.floor(sampleRate / HIGHEST);
  const size = samples.length - maxLag;
  let energy = 0;
  for (const sample of samples) energy += sample * sample;
  if (size <= 0 || Math.sqrt(energy / samples.length) < QUIET) return null;

  const normalized = new Float32Array(maxLag + 1);
  normalized[0] = 1;
  let sum = 0;
  for (let lag = 1; lag <= maxLag; lag++) {
    let difference = 0;
    for (let i = 0; i < size; i++) {
      const delta = samples[i] - samples[i + lag];
      difference += delta * delta;
    }
    sum += difference;
    normalized[lag] = sum ? difference * lag / sum : 1;
  }

  for (let lag = minLag; lag < maxLag; lag++) {
    if (normalized[lag] >= THRESHOLD) continue;
    while (lag + 1 < maxLag && normalized[lag + 1] < normalized[lag]) lag++;
    const before = normalized[lag - 1], here = normalized[lag], after = normalized[lag + 1];
    const curve = before - 2 * here + after;
    const exact = curve ? lag + (before - after) / (2 * curve) : lag;
    return sampleRate / exact;
  }
  return null;
}
