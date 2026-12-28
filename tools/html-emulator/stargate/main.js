// Stargate emulator: the view over model.js. Every look of the gate on one page, with the game's
// own sprites and sounds. The finished gate is drawn in the game's layers: the floor under
// everything, the building (with the lights below the ring's top), the back veil, travellers and
// trains, the upper arc with its own lights, then the front veil and the effects over it.
/** @import { Bounds, Model, Rgb, Sheet, SheetMeta, SheetOptions, SoundHandle } from "../common/types.ts" */
/** @import { Painter } from "../common/painter.js" */
/** @import { Action, Choice, Slider, Toggle } from "../common/ui.js" */
/** @import { BurstJson, Carriage, Direction, GateLook, GateState, Phase, Rails, Traveller } from "./types.ts" */
/** @import { Arc, Burst } from "./model.js" */
import { REPO, loadFloor, loadModel, loadSprites, loadTexture, makeSheet, params, request } from "../common/assets.js";
import { SoundBank } from "../common/audio.js";
import { BEAM_SPRITES, drawBeam } from "../common/beam.js";
import { frameAt, parseVariant, seeded } from "../common/math.js";
import { rgbNumber } from "../common/painter.js";
import { startEmulator } from "../common/shell.js";
import { CONSOLE, INCOMING, PROTOTYPES, SCRIPTS, SHEET_DATA, TRAIN, VEIL_DY, VEIL_FPS, activate, arcLight, buildView, chargeLight, consoleState, createModel, gateLook, isComplete, isHumming, lampColor,
  setDirection, setGate, setPhase, settleLamps, showsIncoming, startBuild, startTrain, startTransfer, status, trainLanes, trainView, transferPose, update, veilLight, veilTime } from "./model.js";

const TILE = 64;
/**
 * A charging strike: its four beams, one after the other.
 * @param {Painter} painter
 * @param {Arc} arc
 * @param {number} time game seconds
 */
function arcBeams(painter, arc, time) {
  for (const beam of arc.beams) drawBeam(painter, sprites, beam, (time - arc.born) * 60);
}
/**
 * The ambient light at midnight (daytime 0.5) on Nauvis, as the lightmap's base. Fitted to a Factorio
 * screenshot of an open gate at night: with the veil light added, the grass, deck, and hull matched
 * the game's colours to within a few levels (docs/dev/generated-assets.md).
 * @type {Rgb}
 */
const NIGHT = [0.19, 0.12, 0.21];
// Layers that belong to the portal artwork, moved by VEIL_DY with it.
const VEIL_LAYERS = /^((?:cover|glow)-veil-(?:back|front)|glow-splash)$/;

/** The lamp pieces each track layout leaves in view (prototypes/entities.lua glows). */
const LANE_PIECES = { off: ["centre", "sides", "both"], single: ["sides"], double: ["centre"] };
/** Rows of glow-locks.png holding the upper pair, all two tracks leave in view. */
const UPPER_LOCKS = 30;

/**
 * Loads the gate's lamp pieces (tools/sprites/stargate-lamps-bake.mjs), cut out of their file as the
 * game reads them.
 * @param {string} prefix
 * @returns {Promise<Record<string, Sheet>>}
 */
async function loadLanes(prefix) {
  const path = `${REPO}${prefix}-glow-lights-lanes`;
  const [text, texture] = await Promise.all([request(`${path}.lua`, "text"), loadTexture(`${path}.png`)]);
  /** @type {Record<string, Sheet>} */
  const pieces = {};
  for (const m of text.matchAll(/(\w+) = \{x = (\d+), y = (\d+), width = (\d+), height = (\d+), shift = \{([-\d.e]+), ([-\d.e]+)\}\}/g)) {
    const [x = 0, y = 0, width = 0, height = 0, dx = 0, dy = 0] = m.slice(2).map(Number);
    /** @type {SheetMeta} */
    const meta = { x, y, width, height, shift: [dx, dy], line_length: 1, frame_count: 1 };
    pieces[`lamps-${m[1]}`] = makeSheet(texture, meta, LAMP_LOOK);
  }
  return pieces;
}

/**
 * Adds the lamp pieces to the gate, and its upper locks cut out of glow-locks: `lamps-centre`,
 * `lamps-sides`, `lamps-both`, and `locks-upper`.
 * @param {Model} model
 * @param {Record<string, Sheet>} lanes
 */
function addLamps(model, lanes) {
  Object.assign(model.sheets, lanes);
  const locks = model.sheets["glow-locks"];
  if (!locks) throw new Error("stargate-glow-locks: not loaded");
  const upper = { ...locks.meta, height: UPPER_LOCKS };
  upper.shift = [locks.meta.shift[0], locks.meta.shift[1] + (UPPER_LOCKS - locks.meta.height) / 2 / 64];
  model.sheets["locks-upper"] = makeSheet(locks.frame(0), upper, LAMP_LOOK);
}

/**
 * Adds the console's lights, cut out of its sheet as in prototypes/entities.lua: `console-role`,
 * `console-incoming`, and the charge strip's steps, `console-charge-1` and up.
 * @param {Model} model
 */
function addConsole(model) {
  const screens = model.sheets.console;
  if (!screens) throw new Error("stargate-console: not loaded");
  const { width, height, shift } = screens.meta;
  const { CONSOLE_LIGHTS, CHARGE_STEPS } = SCRIPTS.entities;
  /** @param {string} name @param {{ x: number, y: number, width: number, height: number }} piece @param {number} [share] */
  const cut = (name, piece, share = 1) => {
    const lit = Math.ceil(piece.width * share);
    const meta = { ...screens.meta, x: piece.x, y: piece.y, width: lit, height: piece.height,
      shift: /** @type {[number, number]} */ ([shift[0] + (piece.x + (lit - width) / 2) / 64, shift[1] + (piece.y + (piece.height - height) / 2) / 64]) };
    model.sheets[`console-${name}`] = makeSheet(screens.frame(0), meta, { glow: true });
  };
  cut("role", CONSOLE_LIGHTS.role);
  cut("incoming", CONSOLE_LIGHTS.incoming);
  for (let step = 1; step <= CHARGE_STEPS; step++) cut(`charge-${step}`, CONSOLE_LIGHTS.charge, step / CHARGE_STEPS);
}
const LAMP_LOOK = { blend: /** @type {const} */ ("add"), glow: true };
/** @typedef {"stargate-site" | `stargate-stage${1 | 2 | 3 | 4 | 5}` | "stargate" | "stargate-ruin"} ModelName */
/** @type {Record<Phase, ModelName>} */
const PHASE_MODEL = { site: "stargate-site", stage1: "stargate-stage1", stage2: "stargate-stage2", stage3: "stargate-stage3",
  stage4: "stargate-stage4", stage5: "stargate-stage5", finished: "stargate", ruin: "stargate-ruin" };
// Each model's export prefix and layers (tools/sprites/models/*.js `export`); frame counts,
// resolution, and blending come from the prototypes (game-data.json).
/** @type {Record<ModelName, [string, string[]]>} */
const GAME_SHEETS = {
  "stargate-site": ["construction-site/construction-site", ["main", "frozen", "shadow"]],
  "stargate-stage1": ["assembling/assembling-1", ["main", "frozen", "shadow"]],
  "stargate-stage2": ["assembling/assembling-2", ["main", "frozen", "shadow"]],
  "stargate-stage3": ["assembling/assembling-3", ["main", "frozen", "shadow"]],
  "stargate-stage4": ["assembling/assembling-4", ["main", "frozen", "shadow"]],
  "stargate-stage5": ["assembling/assembling-5", ["main", "frozen", "shadow"]],
  "stargate-ruin": ["remnants/remnants", ["main", "shadow"]],
  stargate: ["stargate/stargate", ["main", "glow-lights", "glow-lights-devices", "top", "glow-lights-high", "glow-locks", "glow-locks-high", "console",
    "chevrons-left", "chevrons-right", "track", "frost", "top-frozen", "shadow",
    "cover-veil-back", "glow-veil-back", "cover-veil-front", "glow-veil-front", "glow-splash"]]
};

// The view: the gate's own area, plus room below it for the opening burst (set once it loads).
// `?capture` alone keeps the gate centred for gif.mjs; `?capture&activate` adds the burst's room.
/** @type {Bounds} */
const BOUNDS = { left: -550 / TILE, right: 550 / TILE, top: -540 / TILE, bottom: 540 / TILE };
const BURST_ROOM = !params.has("capture") || params.has("activate");

const S = PROTOTYPES.sounds;
const sounds = new SoundBank("stargate/resources/audio", [PROTOTYPES.hum.file, ...S.open.files, ...S.close.files, ...S.person.files, ...S.wagon.files, ...S.traveller.files,
  ...S.vehicle.files, ...S["train-body"].files, ...S["train-body-loop"].files, ...S["charge-zap"].files], S["charge-zap"].files);
/** @type {SoundHandle | null} */
let hum = null;
/** @type {SoundHandle | null} */
let transition = null;

function playSounds() {
  if (params.has("capture")) { state.sounds.length = 0; return; }
  for (const { file, volume } of state.sounds.splice(0)) {
    if (S.open.files.includes(file) || S.close.files.includes(file)) {
      transition?.stop();
      transition = sounds.play(file, { volume });
    } else sounds.play(file, { volume });
  }
  if (isHumming(state)) {
    hum ??= sounds.play(PROTOTYPES.hum.file, { loop: true, volume: PROTOTYPES.hum.volume });
  } else if (hum) {
    hum.stop();
    hum = null;
  }
}
/** @type {Record<ModelName, Model>} */
const models = /** @type {Record<ModelName, Model>} */ ({});
/** @type {Awaited<ReturnType<typeof loadOpening>>} */
let opening;
/** @type {Sheet} */
let travellerFlash;
/** @type {ReturnType<typeof createModel>} */
let state;
/** @type {Awaited<ReturnType<typeof loadFloor>>} */
let grass;
const SPRITES = /** @type {const} */ (["locomotive-north", "locomotive-south", "cargo-wagon", "character-north", "character-south",
  "tank-north", "tank-south", "rail", ...BEAM_SPRITES]);
/** @type {Record<typeof SPRITES[number], Sheet>} */
let sprites;
/** @type {{ phase: Choice<Phase>, build: Action, gate: Choice<GateState>, direction: Choice<Direction>,
 *   travel: Record<"transfer" | "drive" | "trainIn" | "trainOut", Action>, rails: Choice<Rails>, trainSpeed: Slider, trainCars: Slider,
 *   night: Toggle, grass: Toggle, shadow: Toggle, lights: Toggle, red: Toggle }} */
let ui;

/** The resolved opening shifts include VEIL_DY. @param {typeof PROTOTYPES.opening.burst} layout */
async function openingSheet({ sheet, width, height, line_length, dx, dy }) {
  const data = SHEET_DATA[sheet];
  if (!data) throw new Error(`${sheet}: not in game-data.json`);
  const texture = await loadTexture(`${REPO}stargate/graphics/entity/stargate/${sheet}.png`);
  return makeSheet(texture, { width, height, line_length, shift: [dx, dy], frame_count: data.frame_count,
    pixelsPerTile: 32 / data.scale }, data);
}

/** @returns {Promise<{ burst: Sheet, back: Sheet[], front: Sheet[], preview?: Burst }>} */
async function loadOpening() {
  if (params.get("kawoosh") === "local") {
    // Before baking, the renderer supplies the opacity of the ordinary veil on each frame.
    const path = "../../sprites/out/stargate-kawoosh";
    const [json, texture] = await Promise.all([/** @type {Promise<BurstJson>} */ (request(`${path}.json`, "json")),
      loadTexture(`${path}-kawoosh.png`)]);
    const meta = json.sheets.kawoosh, veilAlpha = json.sheets["cover-veil-front"]?.preview?.opacity;
    if (!meta || !veilAlpha || veilAlpha.length !== meta.frame_count) throw new Error(`${path}.json has no burst sheet or veil handover`);
    const burst = makeSheet(texture, { ...meta, shift: [meta.shift[0], meta.shift[1] + VEIL_DY] }, { glow: true });
    return { burst, back: [], front: [], preview: { frameCount: meta.frame_count, fps: json.fps, veilAlpha } };
  }
  const layers = PROTOTYPES.opening;
  const [burst, back, front] = await Promise.all([openingSheet(layers.burst),
    Promise.all(layers.back.map(openingSheet)), Promise.all(layers.front.map(openingSheet))]);
  return { burst, back, front };
}

/**
 * A sheet of the gate where the game draws it, with the portal artwork offset.
 * @param {Painter} painter
 * @param {ModelName} model
 * @param {string} layer
 * @param {number} [frame]
 * @param {SheetOptions} [options]
 */
function sheet(painter, model, layer, frame = 0, options = {}) {
  painter.sheet(models[model].sheets[layer], frame, { ...options, y: (options.y ?? 0) + (VEIL_LAYERS.test(layer) ? VEIL_DY : 0) });
}

/**
 * The veil, as the game draws it: a back part under every entity and a front part over them all,
 * each its cover and its light. Shutting down fades both, still rippling (closingAlpha).
 * @param {Painter} painter
 * @param {"back" | "front"} part
 * @param {GateLook} look
 * @param {number} t veil loop time in seconds
 */
function veilPart(painter, part, look, t) {
  if (look.veilFrame !== undefined) {
    for (const layer of opening[part]) painter.sheet(layer, look.veilFrame);
    return;
  }
  if (look.alpha <= 0) return;
  const frame = look.burst ?? frameAt(t, VEIL_FPS);
  const alpha = look.alpha;
  sheet(painter, "stargate", `cover-veil-${part}`, 0, { alpha });
  sheet(painter, "stargate", `glow-veil-${part}`, frame, { alpha });
}

/** Straight rails are 2 tiles long. */
const RAIL_LENGTH = 2;
const CHARACTER_SCALE = 1.3;

/**
 * The traveller with the ground point at (x, y): the game's character, or a tank for a vehicle.
 * Both are single pictures (sprites/extract.mjs) facing the way they move.
 * @param {Painter} painter
 * @param {number} x
 * @param {number} y
 * @param {number} alpha
 * @param {boolean} south
 */
function traveller(painter, x, y, alpha, south) {
  const tank = state.traveller === "vehicle";
  const picture = south ? sprites[tank ? "tank-south" : "character-south"] : sprites[tank ? "tank-north" : "character-north"];
  // The character is drawn 30% larger than the game's sprite, which reads too small next to the gate.
  painter.sheet(picture, 0, { x, y, alpha, scale: tank ? 1 : CHARACTER_SCALE });
}

/**
 * A carriage from `front` to `rear` on lane x: the game's locomotive (sprites/), facing the way it drives
 * (north when leaving, south when arriving), or a cargo wagon.
 * @param {Painter} painter
 * @param {Carriage} c
 */
function carriage(painter, c) {
  const picture = c.loco ? sprites[c.out ? "locomotive-south" : "locomotive-north"] : sprites["cargo-wagon"];
  // An arriving carriage appears at the end of the hidden rails. Its picture starts there, so no
  // part of it shows north of the ring before it has come through.
  const y = c.out ? Math.min(c.front, c.rear) - (picture.meta.north ?? 0) : (c.front + c.rear) / 2;
  painter.sheet(picture, 0, { x: c.x, y });
}

/**
 * Straight north-south rails along each lane, from under the building (the hidden rails' end) to
 * the south edge of the view. Trains only use the south side, so no track shows behind the gate.
 * @param {Painter} painter
 * @param {number[]} lanes
 */
function railTracks(painter, lanes) {
  const first = SCRIPTS.railway.ARRIVAL_END + RAIL_LENGTH / 2;
  for (const x of lanes) {
    for (let y = first; y <= BOUNDS.bottom + RAIL_LENGTH; y += RAIL_LENGTH) painter.sheet(sprites.rail, 0, { x, y });
  }
}

/**
 * The construction progress bar (scripts/construction.lua): BAR_WIDTH wide, BAR_OFFSET south.
 * @param {Painter} painter
 * @param {number} fraction
 */
function progressBar(painter, fraction) {
  const { BAR_WIDTH: width, BAR_OFFSET: y } = SCRIPTS.construction, x = -width / 2;
  painter.shape()
    .rect(x - 0.12, y - 0.12, width + 0.24, 0.59).fill({ color: rgbNumber([0.06, 0.06, 0.06]), alpha: 0.85 })
    .rect(x, y, width * fraction, 0.35).fill(rgbNumber([0.12, 0.78, 0.94]));
}

/** @param {Painter} painter */
function drawScene(painter) {
  const { phase, progress } = buildView(state);
  const model = PHASE_MODEL[phase];
  const complete = isComplete(state);
  const frozen = complete && state.gate === "frozen";
  const rails = complete && state.rails !== "off" ? state.rails : null;
  const look = complete && !frozen ? gateLook(state) : { alpha: 0 };
  const t = veilTime(state);
  if (ui.night.value) painter.night = NIGHT;
  if (ui.grass.value) painter.image(grass.texture, grass.rect);
  else painter.fill([0.17, 0.17, 0.18]);
  if (rails) {
    const lanes = trainLanes(state);
    railTracks(painter, [...new Set([lanes.depart, lanes.arrive])]);
  }
  if (ui.shadow.value) sheet(painter, model, "shadow");
  sheet(painter, model, frozen ? "frost" : "main");
  // Every layout is the plain gate with the one track strip on each lane, frozen or not.
  if (rails) for (const x of rails === "double" ? [-2, 2] : [0]) sheet(painter, model, "track", 0, { x });
  if (rails === "double") sheet(painter, model, "chevrons-right");
  const lampTint = lampColor(state);
  /** @param {string[]} lights @param {string} locks */
  const lamps = (lights, locks) => {
    if (!complete || frozen || !ui.lights.value) return;
    for (const layer of lights) sheet(painter, model, layer, 0, { tint: lampTint });
    sheet(painter, model, locks);
  };
  // As the game: the lamps every layout shows, the pieces its tracks leave in view, and the locks,
  // the lower pair hidden under two tracks (loadLamps).
  // The corner devices' lamps have their own sheet in the game (stargate-devices-bake.mjs), not in a
  // render under ?out=. Nothing here passes behind the devices, so the base's picture of them is enough.
  const devices = models.stargate.sheets["glow-lights-devices"] ? ["glow-lights-devices"] : [];
  lamps(["glow-lights", ...devices, ...LANE_PIECES[rails || "off"].map((piece) => `lamps-${piece}`)], rails === "double" ? "locks-upper" : "glow-locks");
  // As the game: the console's large screen shows the gate's direction while linked, the small one
  // blinks for arrivals, and the strip shows the charge.
  const direction = consoleState(state);
  if (direction) sheet(painter, model, "console-role", 0, { tint: CONSOLE[direction] });
  if (showsIncoming(state)) sheet(painter, model, "console-incoming", 0, { tint: INCOMING });
  const charge = chargeLight(state);
  if (charge) sheet(painter, model, `console-charge-${charge.step}`, 0, { tint: charge.tint });
  if (complete) veilPart(painter, "back", look, t);
  const pose = transferPose(state);
  if (pose && pose.alpha > 0) traveller(painter, 0, pose.y, pose.alpha, pose.south ?? false);
  const train = rails && !frozen ? trainView(state) : null;
  if (train) for (const car of train.cars) carriage(painter, car);
  if (complete) sheet(painter, model, frozen ? "top-frozen" : "top");
  lamps(["glow-lights-high"], "glow-locks-high");
  if (complete) for (const arc of state.arcs) {
    painter.light(arcLight(arc));
    arcBeams(painter, arc, state.time);
  }
  if (look.burst !== undefined) {
    // The mist stores half its emitted colour. Add the light without covering the rails twice.
    painter.sheet(opening.burst, look.burst, { blend: "normal" });
    painter.sheet(opening.burst, look.burst, { blend: "add" });
  }
  // The upper arch stays between the two veil parts, even during the handover.
  if (complete) veilPart(painter, "front", look, t);
  if (pose?.splash) painter.sheet(travellerFlash, pose.splash.frame, pose.splash);
  if (pose?.glow) painter.light(pose.glow);
  if (train) {
    for (const splash of train.splashes) sheet(painter, "stargate", "glow-splash", splash.frame, { x: splash.x });
    for (const light of train.lights) painter.light(light);
  }
  const light = veilLight(state);
  if (light) painter.light(light);
  if (progress !== null) progressBar(painter, progress);
}

function refresh() {
  if (!ui) return;
  const finished = isComplete(state);
  ui.phase.value = state.phase;
  ui.phase.setCleared(state.building !== null);
  ui.build.setActive(state.building !== null);
  ui.gate.value = state.gate;
  ui.gate.setDisabled(!finished);
  ui.gate.setCleared(!finished);
  ui.travel.transfer.setDisabled(!finished || state.gate === "frozen");
  ui.travel.drive.setDisabled(!finished || state.gate === "frozen");
  ui.travel.trainIn.setDisabled(!finished || state.gate === "frozen" || state.rails === "off");
  ui.travel.trainOut.setDisabled(!finished || state.gate === "frozen" || state.rails === "off");
  ui.rails.setDisabled(!finished);
}

void startEmulator({
  title: "Stargate",
  bounds: BOUNDS,
  sounds,
  renderCommand: "node render.mjs stargate-site stargate-stage1 stargate-stage2 stargate-stage3 stargate-stage4 stargate-stage5 stargate stargate-ruin",

  async load() {
    // Every file is requested at once, so the loading count does not grow part way.
    const [loadedOpening, lanes, flash] = await Promise.all([
      loadOpening(),
      loadLanes("stargate/graphics/entity/stargate/stargate"),
      loadTexture(`${REPO}stargate/graphics/glow/traveller-splash.png`),
      loadFloor("grass").then((floor) => { grass = floor; }),
      loadSprites(SPRITES).then((loaded) => { sprites = loaded; }),
      ...(/** @type {[ModelName, [string, string[]]][]} */ (Object.entries(GAME_SHEETS))).map(async ([name, [prefix, layers]]) => {
        models[name] = await loadModel({ model: name, prefix: `stargate/graphics/entity/${prefix}`, layers, data: SHEET_DATA });
      })
    ]);
    // A single row of square frames (graphics/glow/generate.py).
    const sheet = SHEET_DATA["traveller-splash"];
    if (!sheet) throw new Error("traveller-splash: not in game-data.json");
    travellerFlash = makeSheet(flash, { width: flash.height, height: flash.height, shift: [0, 0],
      line_length: sheet.frame_count, frame_count: sheet.frame_count, halfRes: true }, sheet);
    addLamps(models.stargate, lanes);
    addConsole(models.stargate);
    opening = loadedOpening;
    const { meta, pixelsPerTile } = opening.burst;
    if (BURST_ROOM) BOUNDS.bottom = Math.ceil((meta.shift[1] + meta.height / (2 * pixelsPerTile)) * TILE + 40) / TILE;
    state = createModel(opening.preview);
  },

  controls(panel) {
    const construction = panel.section("Construction");
    const phase = construction.choice({
      label: "Phase",
      options: [{ value: "site", label: "Site" }, { value: "stage1", label: "2" }, { value: "stage2", label: "3" },
        { value: "stage3", label: "4" }, { value: "stage4", label: "5" }, { value: "stage5", label: "6" },
        { value: "finished", label: "Finished" }, { value: "ruin", label: "Destroyed" }],
      value: state.phase,
      onChange: (value) => { setPhase(state, value); refresh(); }
    });
    const gate = panel.quick().choice({
      options: [{ value: "closed", label: "Closed" }, { value: "frozen", label: "Frozen" }, { value: "activating", label: "Activate", title: "Plays the opening; press again to replay" },
        { value: "active", label: "Active" }, { value: "closing", label: "Shut down" }],
      value: state.gate,
      // Activate charges the bank with arcs, discharges, then plays the opening, as the game. A
      // receiving gate only plays the opening.
      onChange: (value) => {
        if (value === "activating") {
          transition?.stop();
          transition = null;
        }
        if (value === "activating") activate(state);
        else setGate(state, value);
        refresh();
      }
    });
    /** @param {Traveller} who */
    const walkThrough = (who) => { state.traveller = who; startTransfer(state); };
    const travel = panel.quick().actions({
      transfer: { label: "Walk", title: "The character walks through", onClick: () => walkThrough("person") },
      drive: { label: "Drive", title: "A tank drives through", onClick: () => walkThrough("vehicle") },
      trainIn: { label: "Train outgoing", onClick: () => startTrain(state, "in") },
      trainOut: { label: "Train incoming", onClick: () => startTrain(state, "out") }
    });
    const station = panel.section("Train station");
    const rails = panel.quick().choice({
      options: [{ value: "off", label: "None" }, { value: "single", label: "One track" }, { value: "double", label: "Two tracks" }],
      value: state.rails,
      onChange: (value) => { state.rails = value; refresh(); }
    });
    const { build } = panel.quick().actions({
      build: { label: "Build", title: "Plays the construction timeline", onClick: () => { startBuild(state); refresh(); } }
    });
    // Tiles a second, up to the game's MAX_SPEED; km/h is tiles a second times 3.6.
    const trainSpeed = station.slider({ label: "Train speed", min: 3, max: SCRIPTS.railway.MAX_SPEED * 60, step: 1, value: state.trainSpeed,
      format: (v) => `${v} tiles/s (${Math.round(v * 3.6)} km/h)`, onChange: (v) => { state.trainSpeed = v; } });
    const trainCars = station.slider({ label: "Carriages", min: 1, max: 12, step: 1, value: state.trainCars, onChange: (v) => { state.trainCars = v; } });
    const link = panel.section("Link");
    const direction = link.choice({
      label: "Direction",
      options: [{ value: "sending", label: "Sending" }, { value: "receiving", label: "Receiving" }, { value: "duplex", label: "Two-way" }],
      value: state.direction,
      onChange: (value) => { setDirection(state, value); refresh(); }
    });
    const scene = panel.section("Scene");
    ui = { phase, build, gate, direction, travel, rails, trainSpeed, trainCars,
      night: scene.toggle({ label: "Night", value: false }),
      grass: scene.toggle({ label: "Grass", value: true }),
      shadow: scene.toggle({ label: "Shadow", value: true }),
      lights: scene.toggle({ label: "Lights", value: true }),
      red: scene.toggle({ label: "Short of power", value: false, title: "Status lamps turn red" }) };
    refresh();
  },

  start() {
    if (params.has("activate")) activate(state);
    if (params.has("kawoosh")) setGate(state, "activating");
  },

  update(clock) {
    const before = `${state.gate}|${state.phase}|${state.building}`;
    state.short = ui.red.value;
    update(state, clock.time);
    if (`${state.gate}|${state.phase}|${state.building}` !== before) refresh();
    playSounds();
  },

  draw: drawScene,

  status: () => status(state),

  capture() {
    const meta = models.stargate.meta;
    return {
      meta,
      periods: { active: meta.sheets["glow-veil-front"]?.frame_count ?? 48, activating: state.burst.frameCount, closing: 18 },
      // Recordings sample exact game frames, with the same layers and tints as the live view. Flags
      // (`active@night,double`) set the scene; without them the panel's choices stay.
      show(variant, index) {
        const { name, flags } = parseVariant(variant);
        const rails = flags.has("double") ? "double" : flags.has("single") ? "single" : state.rails;
        state = Object.assign(createModel(state.burst), { random: seeded(1), rails, direction: state.direction, short: ui.red.value });
        if (flags.has("night")) ui.night.value = true;
        // `unlit` turns the lamps off, to compare the veil across a change of lamp colour.
        ui.lights.value = !flags.has("unlit");
        setGate(state, /** @type {GateState} */ (name), 0);
        settleLamps(state);
        state.sounds.length = 0;
        return index / (name === "activating" ? state.burst.fps : meta.fps);
      },
      extras: {
        // The burst alone on a transparent canvas, for alpha measurements (stargate/docs/kawoosh.md).
        showBurst(painter, frame = 0) {
          painter.sheet(opening.burst, frame, { blend: "normal" });
        }
      }
    };
  }
});
