// The Stargate's state over time: construction, the gate's states, a walk through, and a train
// through a station gate, as scripts/gate.lua, transfer.lua, and railway.lua run them, with their
// constants and animation sequences from game-data.json.
// Time is in game seconds. No DOM or Pixi here: tests run it in Node.
/** @import { LightOptions, Rgb, SoundEvent } from "../common/types.ts" */
/** @import { Carriage, Direction, GateLook, GateState, Phase, Rails, Train, Transfer, TransferPose, Traveller, TravellerSplash } from "./types.ts" */
/** @import { Beam } from "../common/beam.js" */
import { createBeam } from "../common/beam.js";
import { rgb, sheetData } from "../common/game-data.js";
import { frameAt, smoothstep } from "../common/math.js";
import data from "./game-data.json" with { type: "json" };

export const SCRIPTS = data.scripts;
export const PROTOTYPES = data.prototypes;
export const SHEET_DATA = sheetData(data.sheets);
const G = SCRIPTS.gate, T = SCRIPTS.transfer, RW = SCRIPTS.railway;

export const RING_Z = G.RING_Z;
/** Projected height per tile of height: the sprites' camera looks down at 50°. */
export const COT = 1 / SCRIPTS.charge_arcs.slope;
export const VEIL_DY = SCRIPTS.entities.VEIL_DY;
/** The construction timeline compresses the game's build_ticks (a minute) into 9 seconds. */
export const BUILD_SECONDS = 9;
export const STAGES = /** @type {const} */ (["site", "stage1", "stage2", "stage3", "stage4", "stage5"]);
/** @type {Record<"cyan" | "red" | "yellow", Rgb>} */
export const LAMP = { cyan: rgb(G.LAMP_TINTS.cyan.map((v) => v / 255), "cyan"), red: rgb(G.LAMP_TINTS.red.map((v) => v / 255), "red"),
  yellow: rgb(G.LAMP_TINTS.yellow.map((v) => v / 255), "yellow") };
/** How long the lamps take to turn to a new color (gate_visuals.lua LAMP_FADE_TICKS). */
export const LAMP_FADE_SECONDS = G.LAMP_FADE_TICKS / 60;
/** The console's colour by the gate's direction while linked (gate_visuals.lua CONSOLE_TINTS). */
/** @type {Record<Direction, Rgb>} */
export const CONSOLE = { sending: rgb(G.CONSOLE_TINTS.sending, "sending"), receiving: rgb(G.CONSOLE_TINTS.receiving, "receiving"),
  duplex: rgb(G.CONSOLE_TINTS.duplex, "duplex") };
/** The console's small screen, blinking while something is on its way to the gate. */
export const INCOMING = rgb(SCRIPTS.entities.INCOMING_TINT, "INCOMING_TINT");
/** The opening's veil loop and shutdown: frames per second. */
export const VEIL_FPS = SCRIPTS.entities.VEIL_FRAMES / SCRIPTS.entities.VEIL_TICKS * 60;
/** The closing veil's fade (gate_visuals.lua FADE_TICKS), in seconds. */
export const CLOSING_SECONDS = G.FADE_TICKS / 60;
/** `utility/light_medium` is 300 px at 32 px a tile: 9.375 tiles across at scale 1. */
const LIGHT_MEDIUM_TILES = 9.375;

// The landing glow occupies the final second of the crossing, independently of the camera cut.
export const TRIP_SECONDS = G.TRAVEL_TICKS / 60;
export const ARRIVAL_SECONDS = T.ARRIVAL_TICKS / 60;
export const ARRIVE_AT = G.ARRIVAL_DY;
/** On foot the gate takes the traveller at the front of the portal zone (gate.lua entry_front). */
const VANISH_Y = { person: RING_Z + G.PORTAL_FRONT, vehicle: RING_Z + ARRIVE_AT };
export const RUN_SPEED = T.DRIVE_SPEED * 60;
// Stand-ins: the engineer walks in at 2.2 tiles a second from 5 tiles out.
const WALK_SPEED = 2.2, WALK_FROM = 5;

// Trains (scripts/railway.lua). Stand-ins: a carriage 5.2 tiles long, starting 4 tiles beyond the
// gate's edge, and stopping 0.6 inside it while the gate is closed.
export const TRAIN = { spacing: RW.EASE_LENGTH, length: 5.2, height: 1.6, start: RW.EDGE + 4, hold: 4.6 };
export const SPLASH_SECONDS = RW.SPLASH_TICKS / 60;
// transfer.lua glow_shape: a 2 by 4 tile oval and a 4 tile disc, scaled to the character's
// 1.6-tile selection box and the tank's 2.6-tile box.
const GLOW = {
  person: { scale: 0.8 * T.HALO_SCALE, lift: -1, aspect: 0.5, fringe: T.PERSON_FRINGE },
  vehicle: { scale: (2.6 * 0.45 + 0.2) * T.HALO_SCALE, lift: 0, aspect: 1, fringe: 1 }
};
const GLOW_COLOR = rgb(T.CYAN, "CYAN");

/**
 * The glow at ground point y, `ticks` into its fade (or shining, with `ticks` null).
 * @param {State} state
 * @param {number} y
 * @param {number | null} ticks
 * @returns {LightOptions}
 */
function glow(state, y, ticks) {
  const { scale, lift, aspect } = GLOW[state.traveller];
  const intensity = ticks === null ? T.ARRIVAL_INTENSITY : T.FADE_TICKS.filter((end) => ticks < end).length * T.FADE_INTENSITY;
  return { x: 0, y: y + lift, size: 4 * scale * aspect, height: 4 * scale, intensity, color: GLOW_COLOR };
}

/**
 * The radial flash `ticks` after the traveller vanished or appeared at ground point y.
 * @param {State} state
 * @param {number} y
 * @param {number} ticks
 * @returns {TravellerSplash | null}
 */
function travellerSplash(state, y, ticks) {
  const frames = data.sheets["traveller-splash"].frame_count;
  const frame = frameAt(ticks, frames / T.SPLASH_TICKS);
  if (frame < 0 || frame >= frames) return null;
  const { scale, lift, aspect, fringe } = GLOW[state.traveller];
  return { y: y + lift, scaleX: scale * fringe * aspect, scaleY: scale * fringe, frame };
}

const SPLASH_LIGHT = { scale: 3.5, intensity: 0.9, color: /** @type {Rgb} */ ([0.3, 0.85, 1]), ticks: 48 };

// gate_visuals.lua holds the last frame for an extra slot to cover the gate update interval.
// The open veil takes over at VEIL_FORM_TICKS, before that slot starts.
const burstSpeed = G.KAWOOSH.frames / G.KAWOOSH.ticks;
const GAME_BURST = { frameCount: G.VEIL_FORM_TICKS * burstSpeed, fps: 60 * burstSpeed };
/** @typedef {{ frameCount: number, fps: number, veilAlpha?: readonly number[] }} Burst */

/** @param {Burst} [burst] Only a local render supplies opacity weights for the active veil. */
export function createModel(burst = GAME_BURST) {
  return {
    burst,
    time: 0,
    /** @type {Phase} */ phase: "finished",
    /** @type {GateState} */ gate: "closed",
    gateSince: 0,
    /** When the open veil's loop started: it keeps rippling while it fades out. */
    veilSince: 0,
    /** @type {number | null} */ building: null,
    /** @type {Transfer | null} */ transfer: null,
    /** @type {Train | null} */ train: null,
    /** @type {Rails} */ rails: "off",
    /** @type {Direction} */ direction: "sending",
    /** @type {Traveller} */ traveller: "person",
    /** How full the bank was at `gateSince`, 0 to 1. */
    bank: 0,
    /** Whether the network supplies less than the gate needs. */
    short: false,
    /** The lamps' color, or the one they turn to, since `at`. */
    lamp: { tint: /** @type {keyof typeof LAMP} */ ("cyan"), from: LAMP.cyan, at: 0 },
    /** Tiles a second; the game's default SPEED is 0.3 tiles a tick. */
    trainSpeed: RW.SPEED * 60,
    trainCars: 4,
    /** @type {SoundEvent[]} */ sounds: [],
    /** @type {Arc[]} */ arcs: [],
    /** Game ticks to the next charging strike. @type {number | null} */ nextArc: null,
    /** The tips of the last two strikes, which the next one avoids. @type {number[][]} */ recentTips: [],
    random: Math.random
  };
}
/** @typedef {ReturnType<typeof createModel>} State */

// --- charging arcs (scripts/charge_arcs.lua): single strikes between far-apart chevron tips, more
// often as the bank fills, at the full-charge rate through the discharge, none once the veil forms.
const A = SCRIPTS.charge_arcs;
/** Emulator shortcut: the bank fills from empty over this many seconds (about 10 s in game). */
export const CHARGE_SECONDS = 4;
export const DISCHARGE_SECONDS = PROTOTYPES.discharge_ticks / 60;
/** The nine V tips, as charge_arcs.lua projects them, from the deck centre (the emulator's origin). */
export const TIPS = Array.from({ length: 9 }, (_, i) => {
  const angle = (90 + i * 40) * Math.PI / 180, height = 2.8 + A.radius * Math.sin(angle);
  return /** @type {Point} */ ([A.radius * Math.cos(angle) * (1 - 0.0055 * Math.max(0, height)), 2 + 0.665 - height / A.slope]);
});
/** Each strike joins tips 3 or 4 apart: across the ring. */
const PAIRS = TIPS.flatMap((_, i) => [3, 4].map((offset) => [i, (i + offset) % 9]));
/** @typedef {[number, number]} Point */
/**
 * One strike: the four beams of charge_arcs.lua bolt().
 * @typedef {{ born: number, from: Point, to: Point, beams: Beam[] }} Arc
 */
/**
 * A jagged bolt from a to b as charge_arcs.lua bolt(): three bends at about each quarter, pushed
 * sideways by 3.5 to 10 % of the length, alternately left and right, the last beam ending on b.
 * @param {State} state @param {Point} a @param {Point} b @returns {Beam[]}
 */
function boltBeams(state, a, b) {
  const random = state.random;
  const dx = b[0] - a[0], dy = b[1] - a[1];
  /** @type {Point[]} */
  const points = [a];
  let sign = random() < 0.5 ? -1 : 1;
  for (let k = 1; k < 4; k++) {
    const t = (k + random() * 0.32 - 0.16) / 4, bend = sign * (0.035 + random() * 0.065);
    points.push([a[0] + t * dx - bend * dy, a[1] + t * dy + bend * dx]);
    sign = -sign;
  }
  points.push(b);
  return points.slice(1).map((to, i) => createBeam(random, points[i] ?? a, to));
}

/** Opening spends this share of the bank (power_bank.lua ACTIVATION_SHARE), and an open gate wins it back in about 37 s. */
const OPENING_SHARE = 0.8, REFILL_SECONDS = 37;

/**
 * How full the bank is, 0 to 1. The view's receiving gate never charged.
 * @param {State} state
 * @param {number} [at]
 */
export function bankFill(state, at = state.time) {
  if (state.direction === "receiving") return 0;
  const { bank, gate } = state, t = Math.max(0, at - state.gateSince);
  if (gate === "charging") return bank + (1 - bank) * Math.min(1, t / CHARGE_SECONDS);
  if (gate === "discharging") return 1 - OPENING_SHARE * Math.min(1, t / DISCHARGE_SECONDS);
  if (gate === "activating") return bank;
  if (gate === "active") return state.short ? bank : Math.min(1, bank + OPENING_SHARE * t / REFILL_SECONDS);
  return bank * Math.exp(-SCRIPTS.power_bank.LEAK_PER_SECOND * t);
}

/**
 * The console's strip (gate_visuals.lua charge_light): how many steps are lit and their color, or
 * null while the bank is empty or the gate frozen.
 * @param {State} state
 * @returns {{ step: number, tint: Rgb } | null}
 */
export function chargeLight(state) {
  const share = bankFill(state), steps = SCRIPTS.entities.CHARGE_STEPS;
  if (!isComplete(state) || state.gate === "frozen" || share <= 0) return null;
  const step = share >= G.CHARGE_FULL ? steps : Math.max(1, Math.floor(share * steps));
  const t = 2 * (step - 1) / (steps - 1), half = t < 1 ? 0 : 1, a = t - half;
  const from = rgb(G.CHARGE_TINTS[half], "CHARGE_TINTS"), to = rgb(G.CHARGE_TINTS[half + 1], "CHARGE_TINTS");
  return { step, tint: [from[0] + (to[0] - from[0]) * a, from[1] + (to[1] - from[1]) * a, from[2] + (to[2] - from[2]) * a] };
}

/** How full the bank is for the strikes: rising while charging, full from the discharge on. @param {State} state */
export function chargeFill(state) {
  return state.gate === "charging" ? bankFill(state) : 1;
}

/** Starts the strikes due by now, on the gate's three-tick updates (Arcs.update). @param {State} state */
function chargeArcs(state) {
  const tick = Math.floor(state.time * 60 / 3) * 3;
  state.nextArc ??= tick;
  while (state.nextArc <= tick) {
    const fill = chargeFill(state);
    const mean = 7.5 + 52.5 * (1 - fill) ** 2;
    const gap = mean + (2 * state.random() - 1) * Math.min(mean * 0.45, mean - 6);
    const born = state.nextArc / 60;
    state.nextArc += Math.max(3, 3 * Math.floor(gap / 3 + state.random()));
    // Two tracks hide tips 4 and 5; a strike avoids the tips of the last two.
    const hidden = state.rails === "double" ? [4, 5] : [];
    const recent = state.recentTips.flat();
    const free = PAIRS.filter((p) => !p.some((t) => hidden.includes(t) || recent.includes(t)));
    const pair = free[Math.floor(state.random() * free.length)];
    if (!pair) continue;
    const [a, b] = state.random() < 0.5 ? pair : [pair[1], pair[0]];
    state.recentTips = [pair, ...state.recentTips].slice(0, 2);
    if ((state.time - born) * 60 < A.FLASH_TICKS) {
      const from = TIPS[a ?? 0] ?? [0, 0], to = TIPS[b ?? 0] ?? [0, 0];
      state.arcs.push({ born, from, to, beams: boltBeams(state, from, to) });
      sound(state, "charge-zap");
    }
  }
}

/** A strike's soft blue light at its midpoint (charge_arcs.lua glow: light_medium at scale 3.5). @param {Arc} arc @returns {LightOptions} */
export function arcLight(arc) {
  return { x: (arc.from[0] + arc.to[0]) / 2, y: (arc.from[1] + arc.to[1]) / 2, size: LIGHT_MEDIUM_TILES * 3.5, intensity: 0.24, color: [0.32, 0.75, 1] };
}

/**
 * Plays a sound prototype: one of its variations at random, at its volume.
 * @param {State} state
 * @param {keyof typeof PROTOTYPES.sounds} name
 * @param {number} [gain] Factorio's volume_modifier
 */
function sound(state, name, gain = 1) {
  const { files, volume } = PROTOTYPES.sounds[name];
  const file = files[Math.floor(state.random() * files.length)];
  if (file) state.sounds.push({ file, volume: volume * gain });
}

/** @param {State} state @returns {keyof typeof LAMP} */
function lampTarget(state) {
  // As the game: yellow from the discharge until the veil settles, red while charging or short of power.
  if (state.gate === "discharging" || state.gate === "activating") return "yellow";
  return state.short || state.gate === "charging" ? "red" : "cyan";
}

/** The lamps' color at a moment, on its way from the last one (gate_visuals.lua Visuals.fade_lamps). @param {State} state @param {number} [at] @returns {Rgb} */
export function lampColor(state, at = state.time) {
  const { tint, from } = state.lamp, to = LAMP[tint];
  const a = smoothstep((at - state.lamp.at) / LAMP_FADE_SECONDS);
  return [from[0] * (1 - a) + to[0] * a, from[1] * (1 - a) + to[1] * a, from[2] * (1 - a) + to[2] * a];
}

/** Starts the lamps' turn to the color the gate now calls for. @param {State} state @param {number} at */
function turnLamps(state, at) {
  const tint = lampTarget(state);
  if (tint !== state.lamp.tint) state.lamp = { tint, from: lampColor(state, at), at };
}

/** Shows the lamps' color at once, for recordings that start in the middle. @param {State} state */
export function settleLamps(state) {
  const tint = lampTarget(state);
  state.lamp = { tint, from: LAMP[tint], at: state.time };
}

/** @param {GateState} gate */
const isOpen = (gate) => gate === "activating" || gate === "active";

/** The machine runs one working sound from charging until shutdown. @param {State} state */
export function isHumming(state) {
  return isComplete(state) && (state.gate === "charging" || state.gate === "discharging" || isOpen(state.gate));
}

/**
 * The game's open and close sounds, as the veil forms and collapses.
 * @param {State} state
 * @param {GateState} gate
 * @param {number} [at]
 */
export function setGate(state, gate, at = state.time) {
  if (gate !== "charging" && gate !== "discharging") { state.arcs = []; state.nextArc = null; }
  if (gate === "activating" || (gate === "active" && !isOpen(state.gate))) sound(state, "open");
  // Activate is a replay button. Starting another take should not play shutdown over its charge.
  if (!isOpen(gate) && isOpen(state.gate) && gate !== "charging") sound(state, "close");
  if (gate === "active" && state.gate !== "active") state.veilSince = at;
  // Opening leaves a reserve, also when a button skips the charge.
  const bank = bankFill(state, at);
  state.bank = isOpen(gate) ? Math.max(bank, 1 - OPENING_SHARE) : bank;
  state.gate = gate;
  state.gateSince = at;
  turnLamps(state, at);
}

/**
 * Opens the gate as the game does: a receiving gate forms its veil with the sender's, without
 * charging or discharging its own bank (gate.lua engage_receiver).
 * @param {State} state
 */
export function activate(state) {
  setGate(state, state.direction === "receiving" ? "activating" : "charging");
}

/** @param {State} state @param {Direction} direction */
export function setDirection(state, direction) {
  state.direction = direction;
  if (direction === "receiving" && (state.gate === "charging" || state.gate === "discharging")) activate(state);
}

/**
 * What the console shows (gate_visuals.lua console_state): the gate's direction from activation until the link
 * ends, and through the fade of a receiving veil. On a one-way link the view stands for the sending
 * gate while something leaves and for the receiving gate while it arrives.
 * @param {State} state
 * @returns {Direction | null}
 */
export function consoleState(state) {
  if (!isComplete(state) || state.gate === "closed" || state.gate === "frozen") return null;
  if (state.gate === "closing") return state.direction === "receiving" ? "receiving" : null;
  if (state.direction === "duplex" || !isOpen(state.gate)) return state.direction;
  const pose = transferPose(state);
  if (pose) return pose.arriving ? "receiving" : "sending";
  if (state.train && state.rails !== "off") return state.train.only === "out" ? "receiving" : "sending";
  return state.direction;
}

/**
 * Whether the console's small screen shows orange now: it blinks while something is on its
 * way to the gate shown (gate_visuals.lua signals_arrival). A one-way sending gate expects nothing.
 * @param {State} state
 */
export function showsIncoming(state) {
  const role = consoleState(state);
  if (role === null || role === "sending") return false;
  const { transfer, train } = state;
  const coming = transfer ? transfer.departed && !transfer.arrived
    : train !== null && state.rails !== "off" && state.gate === "active" && train.only === "out" && train.gone.length < state.trainCars;
  return !!coming && Math.floor(state.time * 60 / SCRIPTS.entities.INCOMING_TICKS) % 2 === 0;
}

/** @param {State} state @param {Phase} phase */
export function setPhase(state, phase) {
  state.building = null;
  state.phase = phase;
  state.transfer = null;
  setGate(state, "closed");
}

/** @param {State} state */
export function startBuild(state) {
  state.building = state.time;
  state.transfer = null;
}

/** @param {State} state */
export function isComplete(state) {
  return state.phase === "finished" && state.building === null;
}

/** @param {State} state */
export function startTransfer(state) {
  state.transfer = { at: state.time };
}

/** @param {State} state @param {"in" | "out"} only */
export function startTrain(state, only) {
  state.train = { at: state.time, gone: [], flash: [], come: [], only, travel: 0, last: state.time };
}

/**
 * Advances the model to `time` (game seconds), playing sounds on the way.
 * @param {State} state
 * @param {number} time
 */
export function update(state, time) {
  const dt = Math.max(0, time - state.time);
  state.time = time;
  turnLamps(state, time);
  if (state.building !== null && time - state.building >= BUILD_SECONDS) {
    state.building = null;
    state.phase = "finished";
    setGate(state, "closed", time);
  }
  const since = time - state.gateSince;
  if (state.gate === "activating" && frameAt(since, state.burst.fps) >= state.burst.frameCount) {
    setGate(state, "active", state.gateSince + state.burst.frameCount / state.burst.fps);
  }
  if (state.gate === "closing" && since >= CLOSING_SECONDS) setGate(state, "closed", state.gateSince + CLOSING_SECONDS);
  if (state.gate === "charging" && since >= CHARGE_SECONDS) setGate(state, "discharging", state.gateSince + CHARGE_SECONDS);
  if (state.gate === "discharging" && time - state.gateSince >= DISCHARGE_SECONDS) setGate(state, "activating", state.gateSince + DISCHARGE_SECONDS);
  if (state.gate === "charging" || state.gate === "discharging") chargeArcs(state);
  state.arcs = state.arcs.filter((arc) => (time - arc.born) * 60 < A.FLASH_TICKS);
  if (state.transfer) updateTransfer(state);
  if (state.train) updateTrain(state, dt);
}

/**
 * How the veil looks now.
 * @param {State} state
 * @returns {GateLook}
 */
export function gateLook(state) {
  if (!isComplete(state)) return { alpha: 0 };
  const since = state.time - state.gateSince;
  switch (state.gate) {
    case "activating": {
      const { fps, frameCount, veilAlpha } = state.burst;
      const slot = Math.min(frameCount - 1, frameAt(since, fps));
      if (veilAlpha) return { alpha: veilAlpha[slot] ?? 0, burst: slot };
      const burst = PROTOTYPES.opening.burst_sequence[slot], veilFrame = PROTOTYPES.opening.veil_sequence[slot];
      if (burst === undefined || veilFrame === undefined) throw new Error(`Missing opening frame ${slot}`);
      return { alpha: 1, burst, veilFrame };
    }
    case "active": return { alpha: 1 };
    case "closing": return { alpha: closingAlpha(since) };
    default: return { alpha: 0 };
  }
}

/** The veil loop's time: the loop restarts when the gate opens and runs on while it fades. @param {State} state */
export function veilTime(state) {
  return state.gate === "active" || state.gate === "closing" ? state.time - state.veilSince : state.time;
}

/**
 * How much of the veil and its light is left while it dissolves (gate_visuals.lua Visuals.fade_veils): the
 * open veil, still rippling, fades out eased over FADE_TICKS.
 * @param {number} closing seconds
 */
export function closingAlpha(closing) {
  return 1 - smoothstep(Math.min(1, closing / CLOSING_SECONDS));
}

/**
 * The veil's light (gate_visuals.lua veil_glow): it crests as the aperture fills, then eases into the steady
 * pool, at RING_Z - VEIL_LIGHT_UP. Only while the gate is open.
 * @param {State} state
 * @returns {LightOptions | null}
 */
export function veilLight(state) {
  if (!isComplete(state) || !(isOpen(state.gate) || state.gate === "closing")) return null;
  const { scale, intensity: steady, color } = G.VEIL_LIGHT;
  let intensity = steady;
  if (state.gate === "closing") {
    intensity = steady * closingAlpha(state.time - state.gateSince);
  } else if (state.gate === "activating") {
    const t = (state.time - state.gateSince) * 60;
    const crest = 0.8 * G.VEIL_FORM_TICKS, peak = 0.7;
    intensity = t <= crest ? peak * smoothstep(t / crest) : peak + (steady - peak) * smoothstep((t - crest) / (G.VEIL_LIGHT_STEADY - crest));
  }
  return { x: 0, y: RING_Z - G.VEIL_LIGHT_UP, size: LIGHT_MEDIUM_TILES * scale, intensity, color: rgb(color, "VEIL_LIGHT") };
}

// --- a walk through: the engineer walks north into the portal and comes out of the partner.
/** @param {State} state */
function updateTransfer(state) {
  const transfer = state.transfer;
  if (!transfer) return;
  const t = state.time - transfer.at;
  const y = RING_Z + WALK_FROM - t * WALK_SPEED;
  const open = state.gate === "active" || state.gate === "activating";
  if (!open || !isComplete(state)) {
    if (y < -8) state.transfer = null;
    return;
  }
  const after = (VANISH_Y[state.traveller] - y) / WALK_SPEED;
  if (after < 0) return;
  // A random splash with a soft whoosh as he vanishes, and again as he appears at the partner.
  const cross = () => {
    sound(state, state.traveller === "person" ? "person" : "vehicle");
    sound(state, "traveller");
  };
  if (!transfer.departed) { transfer.departed = true; cross(); }
  if (after >= TRIP_SECONDS && !transfer.arrived) { transfer.arrived = true; cross(); }
  const run = (after - TRIP_SECONDS) * RUN_SPEED;
  if (run > T.EXIT_DISTANCE + 2) state.transfer = null;
}

/**
 * Where the traveller is now.
 * @param {State} state
 * @returns {TransferPose | null}
 */
export function transferPose(state) {
  const transfer = state.transfer;
  if (!transfer || !isComplete(state) || state.gate === "frozen") return null;
  const t = state.time - transfer.at;
  const y = RING_Z + WALK_FROM - t * WALK_SPEED;
  if (state.gate !== "active" && state.gate !== "activating") return { y, alpha: 1, walk: t * 2.5, label: "Gate closed: nothing happens" };
  const entry = VANISH_Y[state.traveller];
  if (y > entry) return { y, alpha: 1, walk: t * 2.5, label: "Walking into the portal…" };
  const after = (entry - y) / WALK_SPEED;
  // Departure: he fades into the veil, leaving a fading glow his shape.
  if (after < TRIP_SECONDS - ARRIVAL_SECONDS) {
    return { y: entry, alpha: Math.max(0, 1 - after * 6), walk: t * 2.5, glow: glow(state, entry, after * 60),
      splash: travellerSplash(state, entry, after * 60),
      label: "In transit… (the gate he left)" };
  }
  // Arrival at the partner: the glow shines where he will step out.
  const arrived = after - TRIP_SECONDS;
  if (arrived < 0) {
    return { y: RING_Z, alpha: 0, walk: 0, arriving: true, glow: glow(state, RING_Z + ARRIVE_AT, null), label: "Arriving at the paired gate…" };
  }
  const run = arrived * RUN_SPEED;
  const out = RING_Z + ARRIVE_AT + Math.min(run, T.EXIT_DISTANCE);
  return { y: out, alpha: 1, walk: run < T.EXIT_DISTANCE ? t * 5 : 0, south: true, arriving: true, glow: glow(state, out, arrived * 60),
    splash: travellerSplash(state, RING_Z + ARRIVE_AT, arrived * 60),
    label: "Arrived: runs out of the paired gate" };
}

// --- trains (scripts/railway.lua): carriages driven north up the departure lane, each vanishing
// behind the veil with a splash and the wagon sound; at the partner (this gate standing in for it)
// each appears on the arrival lane with a splash and the same sound. The train body starts on each
// side with the first carriage, and its loop replays every BODY_TICKS until the last has gone. `only` shows one side: "in" (leaving) or "out" (arriving).

/** @param {State} state */
export function trainLanes(state) {
  return state.rails === "single" ? RW.LAYOUTS.single : RW.LAYOUTS.right;
}

/**
 * @param {State} state
 * @param {number} dt seconds
 */
function updateTrain(state, dt) {
  const tr = state.train;
  if (!tr) return;
  if (state.rails === "off" || state.gate === "frozen") { state.train = null; return; }
  const now = state.time, speed = state.trainSpeed, count = state.trainCars;
  // As in railway.lua, compensate for overlapping carriages. The slider uses tiles per second.
  const whoosh = speed > RW.WHOOSH_SPEED * 60 ? Math.sqrt(RW.WHOOSH_SPEED * 60 / speed) : 1;
  const leaves = tr.only !== "out", arrives = tr.only !== "in";
  const step = dt * speed;
  tr.travel = state.gate === "active" ? (tr.travel ?? 0) + step : Math.min(TRAIN.hold, (tr.travel ?? 0) + step);
  const front0 = TRAIN.start - tr.travel;
  for (let i = 0; i < count; i++) {
    const front = front0 + i * TRAIN.spacing, rear = front + TRAIN.length;
    // Each splash peaks SPLASH_PEAK_TICKS after it starts: the departing one when the carriage is
    // seen to vanish (DEPART_LEAD_TICKS after its centre passes the ring), the arriving one when
    // its rear passes and it is sent.
    if ((front + rear) / 2 <= RING_Z + speed * RW.DEPART_LEAD_TICKS / 60 && tr.flash[i] === undefined) {
      tr.flash[i] = now;
      if (leaves) { sound(state, "wagon", whoosh); if (i === 0) sound(state, "train-body"); }
    }
    if (rear <= RING_Z + speed * RW.SPLASH_PEAK_TICKS / 60 && tr.come[i] === undefined) {
      tr.come[i] = now;
      if (arrives) { sound(state, "wagon", whoosh); if (i === 0) sound(state, "train-body"); }
    }
    if (rear <= RING_Z) tr.gone[i] ??= now;
  }
  const started = tr.come[0] ?? tr.flash[0];
  if (started !== undefined && tr.gone[count - 1] === undefined) {
    tr.body ??= started;
    if (now - tr.body >= RW.BODY_TICKS / 60) {
      tr.body = now;
      if (leaves) sound(state, "train-body-loop");
      if (arrives) sound(state, "train-body-loop");
    }
  }
  const last = tr.gone[count - 1];
  if (last !== undefined && now - last > (arrives ? 2.5 : SPLASH_SECONDS)) state.train = null;
}

/**
 * The carriages, splashes, and splash lights now.
 * @param {State} state
 */
export function trainView(state) {
  const tr = state.train;
  /** @type {Carriage[]} */
  const cars = [];
  /** @type {{ x: number, frame: number }[]} */
  const splashes = [];
  /** @type {LightOptions[]} */
  const lights = [];
  if (!tr || state.rails === "off") return { cars, splashes, lights, label: "" };
  const now = state.time, speed = state.trainSpeed, count = state.trainCars, lanes = trainLanes(state);
  const leaves = tr.only !== "out", arrives = tr.only !== "in";
  const front0 = TRAIN.start - (tr.travel ?? 0);
  let departed = 0;
  /** @param {number | undefined} at @param {number} x */
  const splash = (at, x) => {
    if (at === undefined || now - at >= SPLASH_SECONDS) return;
    splashes.push({ x, frame: Math.floor((now - at) * 60 * RW.SPLASH_FRAMES / RW.SPLASH_TICKS) });
    if ((now - at) * 60 < SPLASH_LIGHT.ticks) {
      lights.push({ x, y: RW.RING_PLANE - G.VEIL_LIGHT_UP, size: LIGHT_MEDIUM_TILES * SPLASH_LIGHT.scale, intensity: SPLASH_LIGHT.intensity, color: SPLASH_LIGHT.color });
    }
  };
  for (let i = 0; i < count; i++) {
    const front = front0 + i * TRAIN.spacing, rear = front + TRAIN.length;
    if (leaves) splash(tr.flash[i], lanes.depart);
    if (arrives) splash(tr.come[i], lanes.arrive);
    if (rear <= RING_Z) departed++;
    else if (leaves) cars.push({ x: lanes.depart, front, rear, loco: i === 0 });
  }
  // Arrival: carriage i appears behind the veil once sent (front at ARRIVAL_END, the hidden
  // rails' end), coupled one spacing behind the one before, and drives south.
  const first = tr.gone[0];
  for (let i = 0; i < count; i++) {
    if (tr.gone[i] === undefined || first === undefined || !arrives) continue;
    const front = RW.ARRIVAL_END + (now - first) * speed - i * TRAIN.spacing;
    if (front < 16) cars.push({ x: lanes.arrive, front: front + TRAIN.length, rear: front, loco: i === 0, out: true });
  }
  const label = state.gate !== "active" && departed === 0 ? "Train waits at the station until the gate opens"
    : !leaves ? "Train arriving from the paired gate"
    : departed < count ? `Train passing: ${departed} of ${count} carriages through` : "Train arriving at the paired gate (shown here)";
  return { cars, splashes, lights, label };
}

/**
 * The construction model shown now, and the build's progress while the timeline runs.
 * @param {State} state
 * @returns {{ phase: Phase, progress: number | null }}
 */
export function buildView(state) {
  if (state.building === null) return { phase: state.phase, progress: null };
  const f = Math.min(1, (state.time - state.building) / BUILD_SECONDS);
  return { phase: STAGES[Math.min(STAGES.length - 1, Math.floor(f * STAGES.length))] ?? "site", progress: f };
}

/** @param {State} state */
export function status(state) {
  const { phase, progress } = buildView(state);
  const stage = STAGES.indexOf(/** @type {typeof STAGES[number]} */ (phase)) + 1;
  if (progress !== null) return `Building… ${Math.round(progress * 100)}% (phase ${stage} of ${PROTOTYPES.stages}; ${PROTOTYPES.build_ticks / 60} s in game)`;
  if (state.phase === "ruin") return "Remnants of a destroyed gate";
  if (state.phase !== "finished") return `Construction ${state.phase === "site" ? `site (phase 1 of ${PROTOTYPES.stages})` : `phase ${stage} of ${PROTOTYPES.stages}`}`;
  const pose = transferPose(state);
  if (pose) return pose.label;
  if (state.train) return trainView(state).label;
  const fill = Math.round(chargeFill(state) * 100);
  return { frozen: "Frozen: unheated on Aquilo", closed: "Closed: unpaired, off, or unpowered", charging: `Charging: ${fill}%`,
    discharging: "Activating: discharging capacitors", activating: "Activating: forming the veil",
    active: state.direction === "receiving" ? "Open: receiving, uses no power" : "Open: 1 GW, walk through to travel", closing: "Shutting down…" }[state.gate];
}
