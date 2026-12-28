// The Warp Drive's state machine and warp field, as scripts/warp.lua, visuals.lua, arcs.lua,
// shockwaves.lua, and anomalies.lua run them, with their constants and the prototypes' values from
// game-data.json. Time is in ticks. No DOM or Pixi here: tests run it in Node with a seeded random.
/** @import { Bounds, Point, Rgb, SoundEvent } from "../common/types.ts" */
/** @import { Beam } from "../common/beam.js" */
import { createBeam } from "../common/beam.js";
import { rgb, sheetData } from "../common/game-data.js";
import { clamp, smoothstep } from "../common/math.js";
import data from "./game-data.json" with { type: "json" };

export const SCRIPTS = data.scripts;
export const PROTOTYPES = data.prototypes;
export const SHEET_DATA = sheetData(data.sheets);
const W = SCRIPTS.warp, V = SCRIPTS.visuals, A = SCRIPTS.anomalies, R = SCRIPTS.arcs, S = SCRIPTS.shockwaves;

/** The charge takes 10 s here: 20 buzz steps of 0.5 s, as at full power in game. A stand-in: the
 * game's charge time depends on the platform's mass and the power available. */
export const CHARGE_TICKS = 10 * 60;
/** The anomaly field reaches this far beyond the view: the clouds span up to 60 tiles. */
const ANOMALY_MARGIN = 40;

/** @typedef {"idle" | "detecting" | "charging" | "warp"} Drive */
/** @typedef {{ spike: Point, targets: Point[] }} Route */
/** @typedef {{ born: number, ticks: number, beam: Beam, flash: number }} Arc */
/** @typedef {{ born: number, life: number, color: Rgb }} Ring */
/** @typedef {{ points: Point[], from: number }} Branch a line of a bolt, and where along the bolt (0 to 1) it leaves it */
/** @typedef {{ x: number, y: number, picture: number }} Streamer */
/** @typedef {{ born: number, x: number, y: number, top: Point, bolt: Point[], branches: Branch[], streamers: Streamer[] }} Strike */
/** @typedef {{ born: number, x: number, y: number, speed: number, picture: number }} Streak */
/** @typedef {{ born: number, life: number, x: number, y: number, vx: number, vy: number, shape: number,
 *   scaleFrom: number, scaleTo: number, hue: number, hueShift: number, stretch: number, turn: number, spin: number }} Anomaly */

// scripts/arcs.lua: each spike and the column points it can reach, in screen tiles.
/** @param {number} x @param {number} z @param {number} height @returns {Point} */
const screen = (x, z, height) => [x, z - height * R.COT];
/** @type {Route[]} */
export const ROUTES = [[-1, -1], [1, -1], [-1, 1], [1, 1]].map(([sx = 0, sz = 0]) => ({
  spike: screen(sx * R.SPIKE, sz * R.SPIKE, R.SPIKE_TIP),
  targets: R.COILS.map((height) => sz > 0
    ? screen(sx * R.COIL_REACH / Math.SQRT2, sz * R.COIL_REACH / Math.SQRT2 * R.ROUND_DEPTH, height)
    : screen(sx * R.COIL_REACH, 0, height))
}));

/**
 * @param {() => number} random
 * @param {Bounds} view the area the effects fill, in tiles
 */
export function createModel(random, view) {
  return {
    random,
    view,
    /** @type {Drive} */ drive: "idle",
    since: 0,
    now: 0,
    cooldownUntil: 0,
    level: 1,
    targetLevel: 4,
    detector: 0.6,
    /** Overlay frame position, integrated so a speed change does not jump. */
    frame: 0,
    /** @type {{ started: number, step: number | null, next: number } | null} */ charge: null,
    /** @type {{ entered: number, background: number, next: number, sent: number, levelAt: number } | null} */ warp: null,
    /** @type {Ring[]} */ rings: [],
    /** @type {Arc[]} */ arcs: [],
    /** @type {Strike[]} */ strikes: [],
    /** @type {Streak[]} */ streaks: [],
    /** @type {Anomaly[]} */ anomalies: [],
    /** @type {number | null} */ fieldSince: null,
    /** @type {number | null} */ fieldUntil: null,
    lastUpdate: 0,
    /** @type {number | null} */ nextChargeArc: null,
    /** @type {number | null} */ lastSpike: null,
    spikeReady: [0, 0, 0, 0],
    /** Sounds asked for since the page last drained them. @type {SoundEvent[]} */ sounds: [],
    /** The field hum's volume (bte-warp-drive-field-hum's working sound, with its fades). */
    humVolume: 0
  };
}
/** @typedef {ReturnType<typeof createModel>} State */

/** @param {State} state @param {string} file */
const play = (state, file) => state.sounds.push({ file, volume: 1 });

/**
 * @param {State} state
 * @param {Drive} next
 */
export function setDrive(state, next) {
  const now = state.now, was = state.drive;
  if (was === "warp" && next !== "warp") {
    play(state, PROTOTYPES.sounds.deactivation);
    state.cooldownUntil = now + W.COOLDOWN_TICKS;
    state.warp = null;
    state.fieldUntil = now;
    state.fieldSince = null;
  }
  if (next === "warp" && was !== "warp") enterWarp(state);
  state.charge = next === "charging" ? { started: now, step: null, next: now } : null;
  state.drive = next;
  state.since = now;
}

/** @param {State} state */
function enterWarp(state) {
  const now = state.now;
  play(state, PROTOTYPES.sounds.activation);
  state.warp = { entered: now, background: 0, next: now + W.WARP_ACTIVATION_SOUND_TICKS, sent: 0, levelAt: now };
  state.level = 1;
  state.fieldSince = now;
  state.fieldUntil = null;
  // Arcs.burst: all four spikes at once, for MAX_TICKS + 10.
  for (const route of ROUTES) addArc(state, route, null, R.MAX_TICKS + 10);
}

/** The failed activation plays the charge step reached; before the first step it stays silent. @param {State} state */
export function interrupt(state) {
  const step = state.charge?.step;
  if (step) {
    play(state, PROTOTYPES.sounds.failed[step - 1] ?? "");
    state.cooldownUntil = state.now + W.FAILED_ACTIVATION_COOLDOWN_TICKS;
  }
  setDrive(state, "idle");
}

/** @param {State} state */
export function chargeFill(state) {
  return state.charge ? Math.min(1, (state.now - state.charge.started) / CHARGE_TICKS) : 0;
}

/**
 * Advances the model to tick `now`.
 * @param {State} state
 * @param {number} now
 */
export function update(state, now) {
  const dt = Math.max(0, now - state.now);
  state.now = now;
  // Sounds run on their own deadlines; effects on the drive's 10-tick update. As in warp.lua, a
  // completed charge enters warp before the charge sound updates, so no buzz plays on that tick.
  if (state.drive === "charging" && state.charge) {
    const fill = chargeFill(state);
    if (fill >= 1) setDrive(state, "warp");
    else if (now >= state.charge.next) {
      const step = Math.min(W.CHARGE_SOUND_COUNT, Math.floor(fill * W.CHARGE_SOUND_COUNT + 1e-6) + 1);
      play(state, PROTOTYPES.sounds.buzz[step - 1] ?? "");
      state.charge.step = step;
      state.charge.next += W.CHARGE_SOUND_TICKS;
    }
  }
  const warp = state.warp;
  if (warp) {
    if (now >= warp.next) {
      play(state, PROTOTYPES.sounds.background[warp.background] ?? "");
      warp.background = 1 - warp.background;
      warp.next += W.WARP_BACKGROUND_TICKS;
    }
    for (let wave = S.WAVES[warp.sent]; wave && now - warp.entered >= wave.delay; wave = S.WAVES[warp.sent]) {
      const reach = W.SHOCKWAVE_REACHES[0] ?? 32;
      state.rings.push({ born: warp.entered + wave.delay, life: Math.ceil((reach - S.START) / S.SPEED), color: rgb(wave.color, "wave") });
      warp.sent++;
    }
    if (state.level < state.targetLevel && now - warp.levelAt >= W.WARP_LEVEL_SECONDS * 60) { state.level++; warp.levelAt = now; }
    if (state.level > state.targetLevel) state.level = state.targetLevel;
  }
  // bte-warp-drive-field-hum: fades in over fade_in_ticks while warp holds, out over fade_out_ticks.
  const hum = PROTOTYPES.hum;
  state.humVolume = state.drive === "warp"
    ? Math.min(hum.volume, state.humVolume + hum.volume * dt / hum.fade_in_ticks)
    : Math.max(0, state.humVolume - hum.volume * dt / hum.fade_out_ticks);
  const look = overlayState(state);
  state.frame += overlaySpeed(state, look) * dt;
  if (state.lastUpdate > now) state.lastUpdate = now;
  while (state.lastUpdate + W.UPDATE_TICKS <= now) {
    state.lastUpdate += W.UPDATE_TICKS;
    tenTicks(state, state.lastUpdate);
  }
  moveAnomalies(state, dt);
  state.arcs = state.arcs.filter((arc) => now - arc.born < arc.ticks);
  state.streaks = state.streaks.filter((s) => now - s.born < PROTOTYPES.streak.life_time);
  state.rings = state.rings.filter((r) => now - r.born < r.life);
  state.strikes = state.strikes.filter((s) => now - s.born < PROTOTYPES.lightning.effect_duration);
}

/**
 * @param {State} state
 * @param {number} now
 */
function tenTicks(state, now) {
  const random = state.random;
  if (state.drive === "charging") chargeArcs(state, now, chargeFill(state));
  if (state.drive === "warp") {
    if (random() < R.ARC_CHANCE) addArc(state, null, null, R.MIN_TICKS + Math.floor(random() * (R.MAX_TICKS - R.MIN_TICKS + 1)));
    if (random() < W.LIGHTNING_DRIVE_STRIKE_CHANCE) {
      const angle = random() * Math.PI * 2, distance = W.LIGHTNING_DRIVE_RADIUS * Math.sqrt(random());
      state.strikes.push(createStrike(random, now, distance * Math.cos(angle), distance * Math.sin(angle)));
    }
    spawnStreaks(state, now);
  }
  anomalyUpkeep(state, now);
}

// --- arcs (scripts/arcs.lua): a spike that has struck rests until its arc ends.
/**
 * @param {State} state
 * @param {Route | null} route
 * @param {Point | null} target
 * @param {number} ticks
 * @param {number} [flash]
 */
function addArc(state, route, target, ticks, flash = 0) {
  const now = state.now, random = state.random;
  if (!route) {
    const indices = ROUTES.map((_, i) => i);
    const ready = (/** @type {number} */ i) => state.spikeReady[i] ?? 0;
    const free = indices.filter((i) => ready(i) <= now && i !== state.lastSpike);
    const others = indices.filter((i) => i !== state.lastSpike).sort((a, b) => ready(a) - ready(b));
    const index = free.length ? free[Math.floor(random() * free.length)] ?? 0 : others[0] ?? 0;
    state.lastSpike = index;
    state.spikeReady[index] = now + ticks;
    route = ROUTES[index] ?? null;
    if (!route) return;
  }
  const to = target ?? route.targets[Math.floor(random() * route.targets.length)];
  if (to) state.arcs.push({ born: now, ticks, beam: createBeam(random, route.spike, to), flash });
}

/**
 * While charging, the mean gap between strikes shrinks with the square of the missing charge.
 * @param {State} state
 * @param {number} now
 * @param {number} fill
 */
function chargeArcs(state, now, fill) {
  let next = state.nextChargeArc ?? now;
  let strikes = 0;
  while (next < now + W.UPDATE_TICKS && strikes < 3) {
    addArc(state, null, null, R.CHARGE_FLASH_TICKS, fill);
    strikes++;
    const mean = R.CHARGE_GAP_FULL + (R.CHARGE_GAP_EMPTY - R.CHARGE_GAP_FULL) * (1 - fill) ** 2;
    const gap = mean + (2 * state.random() - 1) * Math.min(mean * 0.45, mean - 3);
    next = Math.max(next, now) + Math.floor(gap + state.random());
  }
  state.nextChargeArc = next;
}

/**
 * The charge flash light of an arc (arcs.lua charge_strike): `utility/light_medium` at
 * scale 2 + 1.5 * fill, so 9.375 tiles across at scale 1.
 * @param {Arc} arc
 */
export function arcLight(arc) {
  const { from, to } = arc.beam;
  return { x: (from[0] + to[0]) / 2, y: (from[1] + to[1]) / 2, size: 9.375 * (2 + 1.5 * arc.flash),
    intensity: 0.15 + 0.25 * arc.flash, color: /** @type {Rgb} */ ([0.32, 0.75, 1]) };
}

// --- lightning: a stand-in for the engine's bolt, whose shape is generated and drawn by a shader.
/** Ticks until the bolt has grown down to the ground (time_to_damage), and until its white flash is over. */
export const BOLT = { GROW: 8, FLASH: 12 };
/** The ground streamers' pictures, frames, and ticks per frame (sprites/lightning-streamers.webp). */
export const STREAMER = { pictures: 8, frames: 12, ticksPerFrame: 3 };

/**
 * A line from a to b, bent by moving each half's midpoint sideways, `levels` times.
 * @param {() => number} random @param {Point} a @param {Point} b @param {number} levels @param {number} bend share of the length
 * @returns {Point[]}
 */
function jagged(random, a, b, levels, bend) {
  let points = [a, b];
  for (let level = 0; level < levels; level++) {
    points = points.flatMap((p, i) => {
      const q = points[i + 1];
      if (!q) return [p];
      const o = (random() - 0.5) * 2 * bend;
      return [p, /** @type {Point} */ ([(p[0] + q[0]) / 2 - (q[1] - p[1]) * o, (p[1] + q[1]) / 2 + (q[0] - p[0]) * o])];
    });
  }
  return points;
}

/** @param {() => number} random @param {number} born @param {number} x @param {number} y @returns {Strike} */
function createStrike(random, born, x, y) {
  const [ox = 0, oy = 0] = PROTOTYPES.lightning.source_offset;
  /** @type {Point} */
  const top = [x + ox + (random() - 0.5) * 8, y + oy];
  const bolt = jagged(random, top, [x, y], 6, 0.16);
  const branches = Array.from({ length: 9 }, () => {
    const from = 0.15 + random() * 0.75, start = bolt[Math.round(from * (bolt.length - 1))] ?? top;
    const angle = Math.PI / 2 + (random() < 0.5 ? -1 : 1) * (0.25 + random() * 0.6), length = 1.2 + random() * 2.8;
    return { from, points: jagged(random, start, [start[0] + Math.cos(angle) * length, start[1] + Math.sin(angle) * length], 4, 0.2) };
  });
  const streamers = Array.from({ length: 6 }, () => {
    const angle = random() * Math.PI * 2, distance = 2 + random() * 4;
    return { x: x + Math.cos(angle) * distance, y: y + Math.sin(angle) * distance, picture: Math.floor(random() * STREAMER.pictures) };
  });
  return { born, x, y, top, bolt, branches, streamers };
}

// --- streaks: the game's density of one per WARP_STREAK_TILES over the effect field (here the view).
/**
 * @param {State} state
 * @param {number} now
 */
function spawnStreaks(state, now) {
  const b = grow(state.view, 4);
  const width = b.right - b.left, height = b.bottom - b.top;
  const life = PROTOTYPES.streak.life_time;
  const speed = W.WARP_STREAK_SPEED * state.level, travel = life * speed;
  let spawns = width * height / W.WARP_STREAK_TILES * W.UPDATE_TICKS / life * (height + travel) / height;
  while (spawns > 0) {
    if (spawns < 1 && state.random() >= spawns) break;
    spawns--;
    state.streaks.push({ born: now, x: b.left + state.random() * width, y: b.top - travel + state.random() * (height + travel),
      speed, picture: Math.floor(state.random() * PROTOTYPES.streak.pictures.length) });
  }
}

/**
 * @param {Bounds} b
 * @param {number} margin
 */
const grow = (b, margin) => ({ left: b.left - margin, right: b.right + margin, top: b.top - margin, bottom: b.bottom + margin });

// --- anomalies: pastel clouds drifting south, one per TILES_PER_ANOMALY of field.
/** @param {number} hue @returns {Rgb} */
export function pastel(hue) {
  const h = (((hue % 1) + 1) % 1) * 6, i = Math.floor(h), f = h - i, s = A.SATURATION;
  const p = 1 - s, q = 1 - s * f, t = 1 - s * (1 - f);
  /** @type {Rgb[]} */
  const sextants = [[1, t, p], [q, 1, p], [p, 1, t], [p, q, 1], [t, p, 1], [1, p, q]];
  return sextants[i] ?? [1, 1, 1];
}

/**
 * @param {State} state
 * @param {number} now
 */
function anomalyUpkeep(state, now) {
  const active = state.drive === "warp";
  if (!active && !state.anomalies.length) return;
  state.anomalies = state.anomalies.filter((a) => now - a.born < a.life);
  if (!active) return;
  const r = state.random, b = grow(state.view, ANOMALY_MARGIN);
  /** @param {number} low @param {number} high */
  const between = (low, high) => low + r() * (high - low);
  const first = !state.anomalies.length;
  const target = Math.min(A.MAX_ANOMALIES, Math.floor((b.right - b.left) * (b.bottom - b.top) / A.TILES_PER_ANOMALY));
  while (state.anomalies.length < target) {
    const life = between(A.LIFE_MIN, A.LIFE_MAX), angle = r() * Math.PI * 2, speed = A.DRIFT * Math.sqrt(r());
    state.anomalies.push({ born: now - (first ? r() * life : 0), life, x: between(b.left, b.right), y: between(b.top, b.bottom),
      vx: speed * Math.cos(angle), vy: A.SOUTH_SPEED + speed * Math.sin(angle), shape: Math.floor(r() * A.SHAPES),
      scaleFrom: between(A.SCALE_MIN, A.SCALE_MAX), scaleTo: between(A.SCALE_MIN, A.SCALE_MAX), hue: r(), hueShift: between(-0.25, 0.25),
      stretch: between(0.75, 1.3), turn: r(), spin: between(-A.SPIN, A.SPIN) });
  }
}

/**
 * @param {State} state
 * @param {number} dt ticks
 */
function moveAnomalies(state, dt) {
  const b = grow(state.view, ANOMALY_MARGIN);
  for (const a of state.anomalies) {
    a.x += a.vx * dt * state.level;
    a.y += a.vy * dt * state.level;
    if (a.y > b.bottom) a.y = b.top + (a.y - b.top) % (b.bottom - b.top);
  }
  if (fieldStrength(state) <= 0 && state.drive !== "warp") state.anomalies = [];
}

/** The warp field's presence from 0 to 1, fading over FIELD_FADE_TICKS. @param {State} state */
export function fieldStrength(state) {
  return state.fieldSince !== null ? smoothstep((state.now - state.fieldSince) / A.FIELD_FADE_TICKS)
    : state.fieldUntil !== null ? 1 - smoothstep((state.now - state.fieldUntil) / A.FIELD_FADE_TICKS) : 0;
}

/**
 * How an anomaly looks now: its frame, tint, scales, rotation, and opacity.
 * @param {State} state
 * @param {Anomaly} a
 */
export function anomalyLook(state, a) {
  const b = grow(state.view, ANOMALY_MARGIN);
  const age = state.now - a.born, progress = age / a.life;
  const alpha = smoothstep(progress / A.FADE) * smoothstep((1 - progress) / A.FADE)
    * smoothstep((a.y - b.top) / A.EDGE_FADE) * smoothstep((b.bottom - a.y) / A.EDGE_FADE) * fieldStrength(state) * A.BRIGHTNESS;
  const scale = a.scaleFrom + (a.scaleTo - a.scaleFrom) * smoothstep(progress);
  return { frame: a.shape, tint: pastel(a.hue + a.hueShift * progress), scaleX: scale * a.stretch, scaleY: scale / a.stretch,
    turn: (a.turn + a.spin * age) % 1, x: a.x, y: a.y, alpha };
}

/** The engine draws the particles fainter than their sheet: measured on screenshots of the game, the brightest streaks add about 0.6 of it. */
const STREAK_STRENGTH = 0.6;

/**
 * How a streak looks now: one row of the sheet played once over its life, fading at the end.
 * @param {State} state
 * @param {Streak} s
 */
export function streakLook(state, s) {
  const picture = PROTOTYPES.streak.pictures[s.picture] ?? PROTOTYPES.streak.pictures[0];
  const age = state.now - s.born, life = PROTOTYPES.streak.life_time;
  if (!picture) throw new Error("no streak pictures");
  return { frame: picture.shape * picture.frame_count + Math.min(picture.frame_count - 1, Math.floor(age * picture.animation_speed)),
    tint: rgb(picture.tint, "streak"), scale: picture.scale, x: s.x, y: s.y + age * s.speed,
    alpha: STREAK_STRENGTH * Math.min(1, (life - age) / PROTOTYPES.streak.fade_away_duration) };
}

/** @param {State} state @param {Ring} ring */
export function ringLook(state, ring) {
  const progress = (state.now - ring.born) / ring.life;
  const reach = W.SHOCKWAVE_REACHES[0] ?? 32;
  return { visible: progress >= 0, scale: (S.START + (reach - S.START) * progress) / S.RING, alpha: Math.min(1, (1 - progress) / S.FADE), tint: ring.color };
}

/**
 * How a strike looks now: how far its bolt has grown, whether it flashes, and how much is left of it after that.
 * @param {State} state @param {Strike} s
 */
export function strikeLook(state, s) {
  const { effect_duration, cloud } = PROTOTYPES.lightning;
  const age = state.now - s.born;
  return { age, grown: Math.min(1, (age + 1) / BOLT.GROW), flash: age >= BOLT.GROW && age < BOLT.FLASH,
    fade: age < BOLT.FLASH ? 1 : 1 - (age - BOLT.FLASH) / (effect_duration - BOLT.FLASH),
    cloudFrame: Math.floor(age * cloud.frame_count / effect_duration), cloudScale: cloud.scale, cloudTint: rgb(cloud.tint, "cloud") };
}

// --- the building's overlays (scripts/visuals.lua).
/** @typedef {"standby" | "detecting" | "charging" | "warp"} Look */

/** @param {State} state @returns {Look} */
export function overlayState(state) {
  return state.drive === "warp" ? "warp" : state.drive === "charging" ? "charging"
    : state.drive === "detecting" && state.detector > 0.01 ? "detecting" : "standby";
}

/** @param {State} state @param {Look} look */
function overlayLevel(state, look) {
  return look === "charging" ? chargeFill(state) : look === "detecting" ? clamp(state.detector) : 1;
}

/** Overlay frames per tick. @param {State} state @param {Look} look */
function overlaySpeed(state, look) {
  const config = V.STATES[look];
  if (look !== "charging" && look !== "detecting") return config.speed;
  return config.speed * (V.CHARGING_MIN_SPEED + (V.CHARGING_MAX_SPEED - V.CHARGING_MIN_SPEED) * overlayLevel(state, look));
}

/**
 * Which overlay sheets to draw and at which frames.
 * @param {State} state
 * @returns {{ interior: number, glow: "glow-standby" | "glow-charge" | "glow-warp", frame: number, tint: Rgb | null }}
 */
export function overlays(state) {
  const look = overlayState(state);
  if (look === "standby") return { interior: 0, glow: "glow-standby", frame: state.now * V.STATES.standby.speed, tint: null };
  if (look === "warp") {
    // Warp starts on its first frame at entry.
    const t = state.now - (state.warp?.entered ?? state.now);
    return { interior: t * V.STATES.warp.interior_speed, glow: "glow-warp", frame: t * V.STATES.warp.speed, tint: null };
  }
  const glow = V.CHARGING_MIN_GLOW + (1 - V.CHARGING_MIN_GLOW) * overlayLevel(state, look);
  const [r = 1, g = 1, b = 1] = V.STATES[look].color;
  return { interior: state.frame, glow: "glow-charge", frame: state.frame, tint: [r * glow, g * glow, b * glow] };
}

/** @param {State} state */
export function status(state) {
  const now = state.now, cooldown = Math.max(0, state.cooldownUntil - now) / 60;
  const text = {
    idle: "Idle: standby glow, lamps blinking",
    detecting: `Tachyon detection at ${Math.round(state.detector * 100)}% detector power`,
    charging: `Charging: ${Math.round(chargeFill(state) * 100)}% (buzz step ${state.charge?.step ?? "–"} of ${W.CHARGE_SOUND_COUNT})`,
    warp: `Warp-${state.level}${state.level < state.targetLevel ? " (accelerating)" : ""}: streaks ${state.streaks.length}, anomalies ${state.anomalies.length}`
  }[state.drive];
  return cooldown > 0 && state.drive !== "warp" ? `${text}. Cooldown ${cooldown.toFixed(1)} s` : text;
}
