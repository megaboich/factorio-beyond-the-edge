import assert from 'node:assert/strict';
import { createKawoosh, FPS, FRAMES, kawooshState, PRESETS } from '../lib/kawoosh.js';

const preset = PRESETS.vortex;
const state = t => kawooshState(preset, t);
const center = t => preset.length * state(t).ext + state(t).bend;
assert.equal(FRAMES / FPS, 3.2);
assert.equal(state(15 / FPS).phase, 'burst');
assert.equal(state(16 / FPS).phase, 'hold'); // tick 64, scripts/hazards.lua
assert.equal(state(18 / FPS).phase, 'retract');
assert.equal(state(18 / FPS).shear, 0);
assert.ok(state(19 / FPS).shear > 0);
for (let i = 1201; i <= 2500; i++) {
  assert.ok(center(i / 1000) <= center((i - 1) / 1000), 'The returning tip should keep moving inward');
}
const dt = 1e-5;
assert.equal(center(2.5), 0);
assert.ok(Math.abs((center(2.5 + dt) + center(2.5 - dt)) / dt) < .001, 'Velocity must match across recoil');
assert.ok(center(39 / FPS) < 0 && center(44 / FPS) > 0);

// The clock for the underlying current has equal values on either side of the
// turn. In U, the visible spray also retraced this path. Match by seeded phase
// because sorting the cards for blending changes their indices at every frame.
const burst = createKawoosh(preset, { rings: 16, segs: 16 });
function positions(t) {
  const s = state(t);
  burst.update(s);
  const cards = burst.puffMesh;
  const attrs = cards.geometry.getAttribute('puff');
  const result = new Map();
  for (let i = 0; i < cards.count; i++) {
    if (attrs.getY(i) <= .33) continue;
    const z = cards.instanceMatrix.array[i * 16 + 14];
    result.set(attrs.getX(i), z / (s.ext * preset.length));
  }
  return result;
}
const launch = positions(.9);
const returning = positions(1.85);
assert.ok(Math.abs(state(.9).flow - state(1.85).flow) < 1e-9);
const shifts = [];
for (const [seed, u] of returning) {
  if (!launch.has(seed)) continue;
  const shift = Math.abs(u - launch.get(seed));
  if (shift < .5) shifts.push(shift); // omit cards that wrapped around the tip
}
shifts.sort((a, b) => a - b);
const median = shifts[Math.floor(shifts.length / 2)];
assert.ok(shifts.length > 300 && median > .10 && median < .20, `Unexpected spray displacement: ${median}`);
assert.deepEqual(positions(.9), launch, 'Scrubbing must reproduce the same patches');
console.log(`Kawoosh: ${shifts.length} matched patches, median displacement ${(100 * median).toFixed(1)}%`);
