// Warp Drive emulator: the view over model.js. The hull, lamps, overlays, shockwaves, anomalies,
// streaks, lightning clouds, and sounds follow the game (game-data.json). The arcs are the game's Tesla
// beam (common/beam.js). The lightning bolt is an engine shader, drawn here as a stand-in.
/** @import { Model, Point, Rgb } from "../common/types.ts" */
/** @import { Painter } from "../common/painter.js" */
/** @import { Action, Choice, Slider, Toggle } from "../common/ui.js" */
/** @import { Texture } from "pixi.js" */
/** @import { Drive, State, Strike } from "./model.js" */
import { loadFloor, loadModel, loadSprites } from "../common/assets.js";
import { SoundBank } from "../common/audio.js";
import { BEAM_SPRITES, drawBeam } from "../common/beam.js";
import { starsTexture } from "../common/ground.js";
import { seeded } from "../common/math.js";
import { startEmulator } from "../common/shell.js";
import { BOLT, PROTOTYPES, SHEET_DATA, STREAMER, anomalyLook, arcLight, createModel, interrupt, overlays, ringLook, setDrive, status,
  streakLook, strikeLook, update } from "./model.js";

// The view in tiles from the drive's centre; the platform floor (sprites/platform.webp) covers 20 by 16 tiles of it, space the rest.
// Wide margins of space around the platform show the warp field's nebulas and streaks.
const BOUNDS = { left: -16, top: -18, right: 16, bottom: 18 };
const P = PROTOTYPES;
const LAMP_SPEED = SHEET_DATA["warp-drive-lamps"]?.animation_speeds[0] ?? 0.0625;
// The stand-in lightning's colours.
/** @type {Record<"CYAN" | "PALE" | "WHITE" | "MAGENTA" | "VIOLET", Rgb>} */
const { CYAN, PALE, WHITE, MAGENTA, VIOLET } = { CYAN: [0.15, 0.6, 1], PALE: [0.6, 0.88, 1], WHITE: [1, 0.96, 1], MAGENTA: [0.85, 0.3, 1],
  VIOLET: [0.45, 0.32, 0.9] };

// The recorded loop starts on a first frame of the 64-tick warp overlay. In this one (with the capture's
// fixed seed) five arcs start and end, and no lightning strikes, so nothing is cut where it repeats.
const CRUISE_START = 64 * 46;

const sounds = new SoundBank("warp-drive/resources/audio", [P.sounds.activation, P.sounds.deactivation, P.hum.file,
  ...P.sounds.background, ...P.sounds.buzz, ...P.sounds.failed]);
// Detector power starts full, so Tachyon detection shows the glow at its brightest.
let state = Object.assign(createModel(seeded(Date.now()), BOUNDS), { detector: 1 });
/** @type {Model} */
let drive;
/** @type {Model} */
let field;
/** @type {Awaited<ReturnType<typeof loadFloor>>} */
let platform;
/** @type {Awaited<ReturnType<typeof loadSprites<typeof BEAM_SPRITES[number] | "lightning-streamers">>>} */
let sprites;
/** @type {Texture} */
let stars;
/** @type {{ drive: Choice<Drive>, actions: Record<"charge" | "abort" | "disengage", Action>, detector: Slider,
 *   level: Choice<"1" | "2" | "3" | "4">, field: Toggle, shadow: Toggle }} */
let ui;
/** @type {{ sound: import("../common/types.ts").SoundHandle, volume: number } | null} */
let hum = null;

/** @param {Drive} next */
function changeDrive(next) {
  setDrive(state, next);
  refresh();
}

function refresh() {
  ui.drive.value = state.drive;
  ui.drive.setCleared(state.drive === "charging");
  ui.actions.charge.setActive(state.drive === "charging");
  ui.actions.abort.setDisabled(state.drive !== "charging");
  ui.actions.disengage.setDisabled(state.drive !== "warp");
}

/** Ribbons in one glowing line. */
const RIBBONS = 7;

/** @param {Rgb} c */
const hex = (c) => (Math.round(c[0] * 255) << 16) | (Math.round(c[1] * 255) << 8) | Math.round(c[2] * 255);

/**
 * A glowing line as a stack of soft-edged ribbons. It narrows to `tip` of its width at the last point.
 * @param {Painter} painter
 * @param {Point[]} points
 * @param {number} width of the whole glow, in tiles
 * @param {number} alpha in the middle
 * @param {Rgb} color
 * @param {number} [tip]
 */
function glowLine(painter, points, width, alpha, color, tip = 1) {
  if (points.length < 2 || alpha <= 0) return;
  const shape = painter.shape("add"), last = points.length - 1;
  // The sideways direction at each point, from its neighbours.
  const normals = points.map((_, i) => {
    const a = points[Math.max(0, i - 1)] ?? [0, 0], b = points[Math.min(last, i + 1)] ?? [0, 0];
    const dx = b[0] - a[0], dy = b[1] - a[1], length = Math.hypot(dx, dy) || 1;
    return [-dy / length, dx / length];
  });
  for (let k = 1; k <= RIBBONS; k++) {
    /** @param {number} side */
    const edge = (side) => points.map(([x, y], i) => {
      const half = side * width / 2 * (k / RIBBONS) ** 1.6 * (1 + (tip - 1) * i / last), [nx = 0, ny = 0] = normals[i] ?? [];
      return [x + nx * half, y + ny * half];
    });
    shape.poly([...edge(1), ...edge(-1).reverse()].flat()).fill({ color: hex(color), alpha: alpha / RIBBONS });
  }
}

/**
 * Lightning in the colours of the engine's shader (space-age/prototypes/entity/explosions.lua): cyan
 * while it grows down, a white and magenta flash as it hits, then violet as it fades. Widths and
 * timing are matched by eye to screenshots of the game taken every other tick.
 * @param {Painter} painter
 * @param {State} s
 * @param {Strike} strike
 */
function lightning(painter, s, strike) {
  const { age, grown, flash, fade } = strikeLook(s, strike);
  const shown = strike.bolt.slice(0, Math.ceil(grown * strike.bolt.length));
  for (const { points, from } of strike.branches) {
    if (from > grown) continue;
    glowLine(painter, points, 0.4, 0.45 * fade * fade, CYAN, 0.3);
    glowLine(painter, points, 0.09, 0.9 * fade * fade, PALE, 0.3);
  }
  if (flash) {
    glowLine(painter, shown, 1.5, 0.75, MAGENTA, 0.35);
    glowLine(painter, shown, 0.6, 1.6, WHITE, 0.3);
  } else if (age < BOLT.GROW) {
    glowLine(painter, shown, 0.9, 0.5, CYAN, 0.5);
    glowLine(painter, shown, 0.16, 0.9, PALE, 0.5);
  } else {
    glowLine(painter, shown, 1, 0.45 * fade, VIOLET, 0.6);
    glowLine(painter, shown, 0.4, 0.8 * fade ** 3, CYAN, 0.6);
    glowLine(painter, shown, 0.13, 0.9 * fade ** 5, PALE, 0.6);
  }
  const frame = Math.floor(age / STREAMER.ticksPerFrame);
  for (const { x, y, picture } of strike.streamers) {
    painter.sheet(sprites["lightning-streamers"], picture * STREAMER.frames + Math.min(frame, STREAMER.frames - 1), { x, y, blend: "add", glow: true });
  }
}

/**
 * @param {Painter} painter
 * @param {State} s
 */
function drawScene(painter, s) {
  const now = s.now, f = field.sheets, d = drive.sheets;
  painter.image(stars, BOUNDS);
  if (ui.field.value) for (const a of s.anomalies) {
    const look = anomalyLook(s, a);
    if (look.alpha > 0.003) painter.sheet(f.anomaly, look.frame, look);
  }
  painter.image(platform.texture, platform.rect);
  if (ui.shadow.value) painter.sheet(d.shadow, 0);
  painter.sheet(d.main, 0);
  const o = overlays(s);
  painter.sheet(d.interior, o.interior);
  painter.sheet(d[o.glow], o.frame, o.tint ? { tint: o.tint } : {});
  painter.sheet(d.lamps, now * LAMP_SPEED);
  for (const arc of s.arcs) {
    if (arc.flash) painter.light(arcLight(arc));
    drawBeam(painter, sprites, arc.beam, now - arc.born);
  }
  if (!ui.field.value) return;
  for (const streak of s.streaks) {
    const look = streakLook(s, streak);
    // Picture scales are Factorio scales; the sheet is stored at scale 0.5.
    painter.sheet(f.streak, look.frame, { ...look, scale: look.scale / 0.5 });
  }
  for (const ring of s.rings) {
    const look = ringLook(s, ring);
    if (look.visible) painter.sheet(f.shockwave, 0, look);
  }
  for (const strike of s.strikes) {
    const look = strikeLook(s, strike);
    painter.sheet(f.nebula, look.cloudFrame, { tint: look.cloudTint, scale: look.cloudScale / 0.5, x: strike.top[0], y: strike.top[1] });
    lightning(painter, s, strike);
  }
}

void startEmulator({
  title: "Warp Drive",
  bounds: BOUNDS,
  sounds,
  renderCommand: "node render.mjs warp-drive",

  async load() {
    [drive, field, platform, sprites] = await Promise.all([
      loadModel({ model: "warp-drive", prefix: "warp-drive/graphics/entity/warp-drive/warp-drive", fallback: true, data: SHEET_DATA,
        layers: ["shadow", "main", "interior", "glow-standby", "glow-charge", "glow-warp", "lamps"] }),
      loadModel({ model: "warp-field", prefix: "warp-drive/graphics/entity/warp-field/warp-field", fallback: true, data: SHEET_DATA,
        layers: ["shockwave", "nebula", "anomaly", "streak"] }),
      loadFloor("platform"),
      loadSprites([...BEAM_SPRITES, "lightning-streamers"])
    ]);
    stars = starsTexture(BOUNDS);
  },

  controls(panel) {
    const driveChoice = panel.quick().choice({
      options: [{ value: "idle", label: "Idle" }, { value: "detecting", label: "Tachyon detection" }, { value: "warp", label: "Warp" }],
      value: /** @type {Drive} */ ("idle"),
      onChange: changeDrive
    });
    const actions = panel.quick().actions({
      charge: { label: "Charge and engage", onClick: () => changeDrive("charging") },
      abort: { label: "Interrupt charge", onClick: () => { interrupt(state); refresh(); } },
      disengage: { label: "Disengage", onClick: () => changeDrive("idle") }
    });
    const levels = panel.section("Levels");
    const detector = levels.slider({ label: "Detector power", min: 0, max: 1, step: 0.05, value: state.detector,
      format: (v) => `${Math.round(v * 100)}%`, onChange: (v) => { state.detector = v; } });
    const level = levels.choice({
      label: "Warp level",
      options: [{ value: "1", label: "Warp-1" }, { value: "2", label: "Warp-2" }, { value: "3", label: "Warp-3" }, { value: "4", label: "Warp-4" }],
      value: /** @type {"1" | "2" | "3" | "4"} */ ("4"),
      onChange: (v) => { state.targetLevel = +v; }
    });
    const scene = panel.section("Scene");
    ui = { drive: driveChoice, actions, detector, level,
      field: scene.toggle({ label: "Warp field", value: true }),
      shadow: scene.toggle({ label: "Shadow", value: true }) };
    refresh();
  },

  update(clock) {
    const before = state.drive;
    update(state, clock.time * 60);
    if (state.drive !== before) refresh();
    sounds.playAll(state.sounds.splice(0));
    if (state.humVolume > 0 && !hum) {
      const sound = sounds.play(P.hum.file, { volume: 0, loop: true });
      if (sound) hum = { sound, volume: 0 };
    }
    if (hum) {
      hum.sound.setVolume(state.humVolume);
      if (state.humVolume <= 0) { hum.sound.stop(); hum = null; }
    }
  },

  draw(painter) {
    drawScene(painter, state);
  },

  status: () => status(state),

  capture() {
    return {
      meta: drive.meta,
      // Indices are ticks. `cruise` is one 64-tick loop of the warp overlay, after the entry shockwaves have gone.
      fps: 60,
      periods: { idle: 32, detecting: 32, charging: 32, warp: 128, cruise: 64 },
      // Each recording replays the drive from tick 0 with a fixed seed, so frames are repeatable.
      show(variant, index) {
        state = createModel(seeded(1), BOUNDS);
        const start = variant === "charging" ? 300 : variant === "cruise" ? CRUISE_START : 0;
        const next = /** @type {Drive} */ (variant === "cruise" ? "warp" : variant);
        for (let t = 0; t <= start + index; t++) {
          if (t === 0 && next !== "idle") setDrive(state, next);
          update(state, t);
        }
        state.sounds.length = 0;
        return (start + index) / 60;
      }
    };
  }
});
