// The Tesla chain beam as the engine draws it, for the Stargate's and the Warp Drive's arcs: cut into
// segments of about one tile (desired_segment_length), each playing one of the six bodies from a frame
// of its own, stretched to the segment and turned along it. The first segment is always the first body
// and the last one the sixth (the prototype's head and tail). Sparks fan out from the start and burst at
// the end. Timing and placement are measured on screenshots of the game taken every tick.
/** @import { Painter } from "./painter.js" */
/** @import { Point, Sheet } from "./types.ts" */

/** @typedef {{ from: Point, to: Point, segments: { body: number, start: number }[] }} Beam */

/** The pictures drawBeam needs, for loadSprites. */
export const BEAM_SPRITES = /** @type {const} */ (["tesla-chain", "tesla-start", "tesla-end"]);
/** The bodies' and the sparks' frames; one frame lasts two ticks (animation_speed 0.5). */
const BODIES = 6, BODY_FRAMES = 40, SPARK_FRAMES = 20, TICKS_PER_FRAME = 2;
/** From the beam's start to the centre of the start sparks, along the beam, in tiles. */
const START_REACH = 0.73;
/** From the beam's end to the centre of the end sparks, on the screen, in tiles. */
const END_SHIFT = [0.03, 0.08];

/**
 * @param {() => number} random
 * @param {Point} from
 * @param {Point} to
 * @returns {Beam}
 */
export function createBeam(random, from, to) {
  const count = Math.max(1, Math.round(Math.hypot(to[0] - from[0], to[1] - from[1])));
  const segments = Array.from({ length: count }, () => ({
    body: Math.floor(random() * BODIES), start: Math.floor(random() * BODY_FRAMES) }));
  // The tail, the head, and the sparks run in step.
  const start = segments[0]?.start ?? 0;
  segments[count - 1] = { body: BODIES - 1, start };
  segments[0] = { body: 0, start };
  return { from, to, segments };
}

/**
 * Draws a beam `age` ticks after it started.
 * @param {Painter} painter
 * @param {Record<typeof BEAM_SPRITES[number], Sheet>} sprites
 * @param {Beam} beam
 * @param {number} age
 */
export function drawBeam(painter, sprites, beam, age) {
  const step = Math.floor(age / TICKS_PER_FRAME);
  const [x, y] = beam.from, dx = beam.to[0] - x, dy = beam.to[1] - y;
  const length = Math.hypot(dx, dy), n = beam.segments.length, turn = Math.atan2(dy, dx) / (2 * Math.PI);
  if (!length) return;
  beam.segments.forEach(({ body, start }, i) => {
    const t = (i + 0.5) / n;
    painter.sheet(sprites["tesla-chain"], body * BODY_FRAMES + (start + step) % BODY_FRAMES, {
      x: x + dx * t, y: y + dy * t, scaleX: length / n, turn, blend: "add", glow: true });
  });
  const spark = ((beam.segments[0]?.start ?? 0) + step) % SPARK_FRAMES, reach = START_REACH / length;
  painter.sheet(sprites["tesla-start"], spark, { x: x + dx * reach, y: y + dy * reach, turn, blend: "add", glow: true });
  painter.sheet(sprites["tesla-end"], spark, {
    x: beam.to[0] + (END_SHIFT[0] ?? 0), y: beam.to[1] + (END_SHIFT[1] ?? 0), turn: turn + 0.5, blend: "add", glow: true });
}
