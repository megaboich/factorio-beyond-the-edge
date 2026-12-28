// Unit tests for the Stargate model: node --test (from tools/html-emulator, `npm run test:unit`).
import assert from "node:assert/strict";
import { test } from "node:test";
import { seeded } from "../common/math.js";
import { ARRIVE_AT, CHARGE_SECONDS, CLOSING_SECONDS, DISCHARGE_SECONDS, LAMP, LAMP_FADE_SECONDS, PROTOTYPES, RING_Z, SCRIPTS, TRIP_SECONDS, activate, buildView, chargeLight, closingAlpha, consoleState, createModel, gateLook, setGate,
  isHumming, lampColor, showsIncoming, setDirection, setPhase, startBuild, startTrain, startTransfer, trainView, transferPose, update, veilLight, veilTime } from "./model.js";

const model = () => Object.assign(createModel(), { random: seeded(3) });
/** @param {ReturnType<typeof model>} state @param {number} to @param {number} [step] */
const run = (state, to, step = 1 / 60) => { for (let t = state.time + step; t <= to + 1e-9; t += step) update(state, t); };
/** @param {ReturnType<typeof model>} state */
const drain = (state) => state.sounds.splice(0).map((s) => s.file);

test("opening: the open sound once, the burst's 48 frames, then the active veil", () => {
  const state = model();
  setGate(state, "activating");
  run(state, 47 / 15);
  assert.equal(state.gate, "activating");
  assert.equal(gateLook(state).burst, 47);
  run(state, 48 / 15 + 0.02);
  assert.equal(state.gate, "active");
  assert.equal(state.gateSince, 48 / 15, "active from the burst's end, so the veil loop continues");
  assert.deepEqual(drain(state), ["stargate-open.ogg"]);
});

test("activation: strikes while charging, faster through the discharge, none once the veil forms", () => {
  const state = model();
  setGate(state, "charging");
  let early = 0, late = 0, forming = 0;
  for (let t = 1 / 60; t <= CHARGE_SECONDS + DISCHARGE_SECONDS + 1; t += 1 / 60) {
    update(state, t);
    const struck = state.sounds.splice(0).filter((e) => e.file === "electric-large-close.ogg").length;
    if (t < 1) early += struck;
    else if (state.gate === "discharging" && t < CHARGE_SECONDS + 1) late += struck;
    else if (state.gate === "activating") forming += struck + state.arcs.length;
  }
  assert.equal(DISCHARGE_SECONDS, PROTOTYPES.discharge_ticks / 60);
  assert.equal(state.gate, "activating");
  assert.ok(late > early, `${late} strikes in the discharge's first second, ${early} in the charge's`);
  assert.ok(late >= 5, "about eight strikes a second at full charge");
  assert.equal(forming, 0, "no arcs while the veil forms");
});

test("the hum runs from the start of charging through the open veil until shutdown", () => {
  const state = model();
  assert.equal(isHumming(state), false);
  setGate(state, "charging");
  const open = CHARGE_SECONDS + DISCHARGE_SECONDS + SCRIPTS.gate.VEIL_FORM_TICKS / 60;
  for (let tick = 0; tick <= (open + 1) * 60; tick++) {
    update(state, tick / 60);
    assert.ok(isHumming(state), `hum stopped during ${state.gate} at tick ${tick}`);
  }
  assert.equal(state.gate, "active");
  setGate(state, "closing");
  assert.equal(isHumming(state), false);
});

test("replaying activation from an open gate does not mix in the shutdown sound", () => {
  const state = model();
  setGate(state, "active");
  run(state, 2);
  drain(state);
  setGate(state, "charging");
  run(state, 2.1);
  assert.ok(isHumming(state));
  assert.equal(drain(state).includes("stargate-close.ogg"), false);
});

test("the console shows the direction from activation until the link ends", () => {
  for (const direction of /** @type {const} */ (["sending", "receiving", "duplex"])) {
    const state = model();
    setDirection(state, direction);
    assert.equal(consoleState(state), null, "closed");
    activate(state);
    assert.equal(consoleState(state), direction);
    setGate(state, "active");
    assert.equal(consoleState(state), direction);
    setGate(state, "closing");
    assert.equal(consoleState(state), direction === "receiving" ? "receiving" : null, "only a receiving veil outlasts its link");
    setGate(state, "frozen");
    assert.equal(consoleState(state), null, "frozen");
  }
});

test("the lamps turn from red over yellow to cyan, each over a second", () => {
  const state = model();
  assert.deepEqual(lampColor(state), LAMP.cyan);
  /** @param {number} seconds */
  const pass = (seconds) => run(state, state.time + seconds);
  activate(state);
  pass(CHARGE_SECONDS - 0.5);
  assert.deepEqual(lampColor(state), LAMP.red);
  pass(0.5 + DISCHARGE_SECONDS / 2);
  assert.ok(lampColor(state)[1] > LAMP.red[1] && lampColor(state)[1] < LAMP.yellow[1], "halfway to yellow");
  pass(1);
  assert.deepEqual(lampColor(state), LAMP.yellow);
  while (state.gate === "activating") pass(1 / 60);
  pass(LAMP_FADE_SECONDS / 2);
  assert.ok(lampColor(state)[0] < LAMP.yellow[0] && lampColor(state)[0] > LAMP.cyan[0], "halfway to cyan");
  pass(LAMP_FADE_SECONDS);
  assert.deepEqual(lampColor(state), LAMP.cyan);
});

test("the console blinks at the gate that something is on its way to", () => {
  for (const direction of /** @type {const} */ (["sending", "receiving", "duplex"])) {
    const state = model();
    setDirection(state, direction);
    setGate(state, "active");
    assert.equal(showsIncoming(state), false, "nothing is on its way");
    startTransfer(state);
    const seen = new Set();
    while (state.transfer && !state.transfer.arrived) {
      update(state, state.time + 1 / 60);
      if (consoleState(state) !== "sending") seen.add(showsIncoming(state));
      else assert.equal(showsIncoming(state), false, "the sending gate expects nothing");
    }
    assert.equal(showsIncoming(state), false, "it has arrived");
    assert.deepEqual([...seen].sort(), [false, true], direction);
  }
});

test("the console's strip follows the charge of the bank", () => {
  const state = model(), steps = SCRIPTS.entities.CHARGE_STEPS;
  assert.equal(chargeLight(state), null, "empty");
  activate(state);
  run(state, CHARGE_SECONDS / 2 + 0.05);
  assert.equal(chargeLight(state)?.step, steps / 2);
  run(state, CHARGE_SECONDS - 0.01);
  const full = chargeLight(state);
  assert.ok(full && full.step >= steps - 1 && full.tint[1] > 0.9 && full.tint[0] < 0.5, "green when full");
  while (state.gate !== "active") update(state, state.time + 1 / 60);
  run(state, state.time + 1);
  assert.equal(chargeLight(state)?.step, steps / 5, "opening spends 80 %");
  setGate(state, "frozen");
  assert.equal(chargeLight(state), null, "frozen");
  setDirection(state, "receiving");
  setGate(state, "active");
  assert.equal(chargeLight(state), null, "a receiving gate never charged");
});

test("a receiving gate opens without charging or strikes", () => {
  const state = model();
  setDirection(state, "receiving");
  activate(state);
  assert.equal(state.gate, "activating");
  run(state, 1);
  assert.deepEqual(drain(state), ["stargate-open.ogg"]);
  setDirection(state, "sending");
  activate(state);
  assert.equal(state.gate, "charging");
  setDirection(state, "receiving");
  assert.equal(state.gate, "activating", "switching while charging opens at once");
});

test("a one-way crossing shows the sending gate, then the receiving gate", () => {
  /** @param {import("./types.ts").Direction} direction */
  const seen = (direction) => {
    const state = model();
    setDirection(state, direction);
    setGate(state, "active");
    startTransfer(state);
    const shown = new Set();
    while (state.transfer) { shown.add(consoleState(state)); update(state, state.time + 1 / 60); }
    return [...shown];
  };
  assert.deepEqual(seen("sending"), ["sending", "receiving"]);
  assert.deepEqual(seen("duplex"), ["duplex"]);
});

test("the baked veil holds its blank frame through frame 37, then advances once per mist frame", () => {
  const state = model();
  setGate(state, "activating");
  for (let frame = 0; frame < 48; frame++) {
    update(state, frame / 15);
    assert.deepEqual(gateLook(state), { burst: frame, veilFrame: Math.max(0, frame - 37), alpha: 1 });
  }
  update(state, 48 / 15);
  assert.deepEqual(gateLook(state), { alpha: 1 }, "the held slot is already the active loop");
  assert.equal(veilTime(state), 0);
});

test("a local render uses its own timing and veil opacity until it is baked", () => {
  const state = createModel({ frameCount: 3, fps: 10, veilAlpha: [0, 0.4, 1] });
  setGate(state, "activating");
  assert.deepEqual(gateLook(state), { burst: 0, alpha: 0 });
  update(state, 0.1);
  assert.deepEqual(gateLook(state), { burst: 1, alpha: 0.4 });
  update(state, 0.3);
  assert.equal(state.gate, "active");
});

test("shutdown: the close sound, the rippling veil and its light fading over 60 ticks, then closed", () => {
  const state = model();
  setGate(state, "active");
  drain(state);
  run(state, 1);
  const loop = veilTime(state);
  setGate(state, "closing");
  assert.equal(CLOSING_SECONDS, 1);
  assert.equal(veilTime(state), loop, "the veil keeps its loop as it fades");
  assert.equal(gateLook(state).alpha, 1);
  run(state, 1.5);
  assert.ok(Math.abs(gateLook(state).alpha - 0.5) < 0.05, "half faded halfway");
  assert.ok((veilLight(state)?.intensity ?? 0) > 0, "the light fades with it");
  assert.equal(closingAlpha(CLOSING_SECONDS), 0);
  run(state, 1.98);
  assert.equal(state.gate, "closing");
  run(state, 2.02);
  assert.equal(state.gate, "closed");
  assert.deepEqual(drain(state), ["stargate-open.ogg".replace("open", "close")]);
});

test("the veil light crests at 0.7 and settles at VEIL_LIGHT.intensity, 1.6 tiles above the ring plane", () => {
  const state = model();
  assert.equal(veilLight(state), null);
  setGate(state, "activating");
  run(state, SCRIPTS.gate.VEIL_FORM_TICKS * 0.8 / 60);
  assert.ok(Math.abs((veilLight(state)?.intensity ?? 0) - 0.7) < 0.01);
  run(state, SCRIPTS.gate.VEIL_FORM_TICKS / 60);
  assert.ok(Math.abs((veilLight(state)?.intensity ?? 0) - SCRIPTS.gate.VEIL_LIGHT.intensity) < 1e-9);
  assert.equal(veilLight(state)?.y, RING_Z - SCRIPTS.gate.VEIL_LIGHT_UP);
  assert.equal(veilLight(state)?.size, 9.375 * SCRIPTS.gate.VEIL_LIGHT.scale);
});

test("a walk through: entry and exit sounds allow a second before and after the receiving burst", () => {
  const state = model();
  setGate(state, "active");
  drain(state);
  startTransfer(state);
  /** @type {[number, string][]} */
  const heard = [];
  for (let t = state.time; t < 10; t += 1 / 60) {
    update(state, t);
    for (const file of drain(state)) heard.push([t, file]);
  }
  assert.equal(heard.length, 4);
  assert.equal(heard.filter(([, f]) => /^stargate-person-[1-6]\.ogg$/.test(f)).length, 2);
  assert.equal(heard.filter(([, f]) => /^stargate-traveller-[1-6]\.ogg$/.test(f)).length, 2);
  const gap = (heard[2]?.[0] ?? 0) - (heard[0]?.[0] ?? 0);
  assert.equal(TRIP_SECONDS, 3.4);
  assert.ok(Math.abs(gap - TRIP_SECONDS) < 1 / 30, `gap ${gap}`);
  assert.equal(state.transfer, null, "finished");
});

for (const who of /** @type {const} */ (["person", "vehicle"])) {
  test(`${who}: the flash and sound start together at entry and again at the arrival line`, () => {
    const state = model();
    state.traveller = who;
    setGate(state, "active");
    drain(state);
    startTransfer(state);
    const flashes = [];
    for (let t = 0; t < 8; t += 1 / 60) {
      update(state, t);
      if (drain(state).length) flashes.push(transferPose(state));
    }
    assert.equal(flashes.length, 2);
    const [entry, exit] = flashes;
    assert.equal(entry?.y, RING_Z + (who === "person" ? 1.5 : 0.5));
    assert.ok(exit && Math.abs(exit.y - (RING_Z + ARRIVE_AT)) < 0.2);
    for (const pose of flashes) {
      const flash = pose?.splash;
      assert.ok(flash && flash.frame === 0);
      assert.equal(flash.scaleX / flash.scaleY, who === "person" ? 0.5 : 1);
    }
  });
}

test("a vehicle uses the vehicle splash and the soft whoosh", () => {
  const state = model();
  state.traveller = "vehicle";
  setGate(state, "active");
  drain(state);
  startTransfer(state);
  run(state, 8);
  const heard = drain(state);
  assert.equal(heard.filter((f) => f === "stargate-vehicle.ogg").length, 2);
  assert.equal(heard.filter((f) => /^stargate-traveller-[1-6]\.ogg$/.test(f)).length, 2);
});

test("a train: one wagon sound per carriage on each side and the train body once per side", () => {
  const state = model();
  state.rails = "double";
  state.trainCars = 3;
  setGate(state, "active");
  drain(state);
  startTrain(state, "in");
  run(state, 8);
  const leaving = drain(state);
  assert.equal(leaving.filter((f) => f.startsWith("stargate-wagon-")).length, 3);
  assert.equal(leaving.filter((f) => f === "stargate-train-body.ogg").length, 1);
  assert.equal(state.train, null);
});

test("fast trains keep the same whoosh power per second on both sides of the gate", () => {
  const { wagon, "train-body": body } = PROTOTYPES.sounds;
  for (const side of /** @type {const} */ (["in", "out"])) {
    for (const speed of [18, 30, 60, 90]) {
      const state = model();
      state.rails = "single";
      state.trainSpeed = speed;
      setGate(state, "active");
      startTrain(state, side);
      run(state, 5);
      const hits = state.sounds.filter((s) => wagon.files.includes(s.file));
      assert.equal(hits.length, state.trainCars);
      assert.equal(state.sounds.find((s) => body.files.includes(s.file))?.volume, body.volume);
      for (const { volume } of hits) {
        if (speed <= 30) assert.equal(volume, wagon.volume);
        else assert.ok(Math.abs(volume ** 2 * speed - wagon.volume ** 2 * 30) < 1e-9);
      }
    }
  }
});

test("a long train keeps its body going until the last carriage has gone, then stops", () => {
  const state = model();
  state.rails = "double";
  state.trainCars = 10;
  setGate(state, "active");
  drain(state);
  startTrain(state, "in");
  /** @type {[number, string][]} */
  const heard = [];
  for (let t = state.time; t < 30 && state.train; t += 1 / 60) {
    update(state, t);
    for (const file of drain(state)) heard.push([t, file]);
  }
  const loops = heard.filter(([, f]) => f === "stargate-train-body-loop.ogg").map(([t]) => t);
  const wagons = heard.filter(([, f]) => f.startsWith("stargate-wagon-")).map(([t]) => t);
  assert.ok(loops.length >= 2, `loops ${loops.length}`);
  assert.ok(Math.max(...loops) <= Math.max(...wagons) + 1.1, "no loop long after the last carriage");
});

test("splashes play SPLASH_FRAMES at SPLASH_FRAMES / SPLASH_TICKS a tick, with a 48-tick light", () => {
  const { SPLASH_FRAMES, SPLASH_TICKS } = SCRIPTS.railway;
  const state = model();
  state.rails = "single";
  state.trainCars = 1;
  setGate(state, "active");
  startTrain(state, "in");
  let started = null;
  for (let t = 0; t < 5 && started === null; t += 1 / 60) {
    update(state, t);
    if (trainView(state).splashes.length) started = t;
  }
  assert.ok(started !== null);
  run(state, started + 32 / 60);
  const view = trainView(state);
  assert.equal(view.splashes[0]?.frame, Math.floor(32 * SPLASH_FRAMES / SPLASH_TICKS));
  assert.equal(view.lights.length, 1);
  run(state, started + 50 / 60);
  assert.equal(trainView(state).lights.length, 0, "the light ends after 48 ticks");
});

test("a train waits at the station while the gate is closed", () => {
  const state = model();
  state.rails = "single";
  startTrain(state, "in");
  run(state, 3);
  assert.match(trainView(state).label, /waits/);
  assert.equal(state.sounds.length, 0);
});

test("the build timeline steps through the six phases and finishes closed", () => {
  const state = model();
  setPhase(state, "site");
  startBuild(state);
  /** @type {string[]} */
  const phases = [];
  for (let t = 0; t < 10; t += 0.1) {
    update(state, t);
    const { phase } = buildView(state);
    if (phases.at(-1) !== phase) phases.push(phase);
  }
  assert.deepEqual(phases, ["site", "stage1", "stage2", "stage3", "stage4", "stage5", "finished"]);
  assert.equal(state.gate, "closed");
  assert.equal(PROTOTYPES.build_ticks, 3600);
});
