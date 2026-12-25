// Unit tests for the Growth Facility model: node --test (from tools/html-emulator, `npm run test:unit`).
import assert from "node:assert/strict";
import { test } from "node:test";
import { PROTOTYPES, craftSeconds, createModel, recipeByName, sheetLayers, update } from "./model.js";

test("each recipe takes energy_required / crafting_speed seconds", () => {
  for (const recipe of PROTOTYPES.recipes) {
    const state = createModel();
    state.recipe = recipe.name;
    const seconds = craftSeconds(recipe);
    update(state, seconds / 2);
    assert.ok(Math.abs(state.progress - 0.5) < 1e-9, `${recipe.name} at half time`);
  }
  assert.equal(craftSeconds(/** @type {any} */ (recipeByName("bte-biter-egg-incubation"))), 30);
});

test("contents freeze without ingredients or power, and fadeout layers fade over the engine's fade time", () => {
  const state = createModel();
  update(state, 1);
  const ticks = state.ticks;
  state.mode = "idle";
  update(state, 0.25);
  assert.equal(state.ticks, ticks, "animation clock stops");
  assert.equal(state.active, 0.5, "half faded after 0.25 s");
  update(state, 1);
  assert.equal(state.active, 0);
  assert.ok(!sheetLayers(state).some((l) => l.sheet.endsWith("glow-lights")), "lamps gone once faded");
  assert.ok(sheetLayers(state).some((l) => l.sheet.endsWith("fan-left")), "fans are always drawn");
});

test("the fluid plays at 7.5 frames a second, with the engine's crafting speed scaling", () => {
  const state = createModel();
  update(state, 2);
  assert.equal(sheetLayers(state).find((l) => l.sheet.endsWith("fluid"))?.frame, 15);
});

test("only the recipe's own channel is drawn", () => {
  const state = createModel();
  state.recipe = "bte-yumako-cultivation";
  const specimens = sheetLayers(state).filter((l) => l.sheet.includes("specimens"));
  assert.deepEqual(specimens.map((l) => l.sheet), ["growth-facility-specimens-yumako"]);
  const fluid = sheetLayers(state).filter((l) => l.sheet.endsWith("fluid"));
  assert.equal(fluid.length, 1);
  assert.deepEqual(fluid[0]?.tint, [0.72, 0.38, 0.31]);
  state.recipe = null;
  assert.ok(!sheetLayers(state).some((l) => l.sheet.includes("specimens") || l.sheet.endsWith("fluid")));
});
