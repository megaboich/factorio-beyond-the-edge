// Growth Facility emulator (Space Lab): the view over model.js. The hull and shadow, then every
// working visualisation the prototypes define, in their order, with their own tints, blend modes,
// and glow flags (game-data.json). It stands on space platforms, where it is always day, so its game
// lights never show and the page has no night.
// No sound: the building only uses vanilla sounds, which this repository does not ship.
/** @import { Model } from "../common/types.ts" */
/** @import { Choice, Toggle } from "../common/ui.js" */
/** @import { Texture } from "pixi.js" */
/** @import { Mode } from "./model.js" */
import { loadFloor, loadModel } from "../common/assets.js";
import { parseVariant } from "../common/math.js";
import { startEmulator } from "../common/shell.js";
import { ANIMATION_RATE, PROTOTYPES, SHEET_DATA, createModel, sheetLayers, status, update } from "./model.js";

const MODEL = "growth-facility";
const PREFIX = "growth-facility";
const BOUNDS = { left: -7, top: -6.75, right: 7, bottom: 6.75 };
// Every sheet of the building: the hull, then each visualisation's.
const LAYERS = ["main", "shadow", ...new Set(PROTOTYPES.visualisations.flatMap((v) => v.sheet ? [v.sheet.slice(PREFIX.length + 1)] : []))];

const state = createModel();
/** @type {Model} */
let model;
/** @type {Awaited<ReturnType<typeof loadFloor>>} */
let floor;
/** @type {{ recipe: Choice<string>, mode: Choice<Mode | "none">, floor: Toggle, shadow: Toggle, lights: Toggle }} */
let ui;

/** "bte-biter-egg-incubation" to "Biter", so the four recipes fit one row on a phone. @param {typeof PROTOTYPES.recipes[number]} recipe */
const shortLabel = (recipe) => recipe.label.replace(/( egg)? (cultivation|incubation)$/, "");
/** The recipe picked last, restored when a state is chosen while no recipe is set. */
let lastRecipe = PROTOTYPES.recipes[0]?.name ?? null;

void startEmulator({
  title: "Growth Facility",
  bounds: BOUNDS,
  renderCommand: `node render.mjs ${MODEL}`,

  async load() {
    [model, floor] = await Promise.all([
      loadModel({ model: MODEL, prefix: `spacelab/graphics/entity/growth-facility/${PREFIX}`, layers: LAYERS, data: SHEET_DATA }),
      loadFloor("platform")
    ]);
  },

  controls(panel) {
    // Two rows: the recipes, then the state, where "No recipe" clears the recipe.
    const recipe = panel.quick().choice({
      options: PROTOTYPES.recipes.map((r) => ({ value: r.name, label: shortLabel(r), title: r.label })),
      value: state.recipe ?? "",
      onChange: (value) => { state.recipe = lastRecipe = value; state.progress = 0; refresh(); }
    });
    const mode = panel.quick().choice({
      options: [{ value: /** @type {const} */ ("none"), label: "No recipe" }, { value: /** @type {const} */ ("working"), label: "Working" },
        { value: /** @type {const} */ ("idle"), label: "No ingredients" }, { value: /** @type {const} */ ("nopower"), label: "No power" }],
      value: state.mode,
      onChange: (value) => {
        if (value === "none") state.recipe = null;
        else state.mode = value;
        if (state.recipe === null && value !== "none") {
          state.recipe = lastRecipe;
          state.progress = 0;
        }
        refresh();
      }
    });
    const scene = panel.section("Scene");
    ui = {
      recipe, mode,
      floor: scene.toggle({ label: "Platform floor", value: true }),
      shadow: scene.toggle({ label: "Shadow", value: true }),
      lights: scene.toggle({ label: "Lights", value: true })
    };
    refresh();
  },

  update(clock) {
    update(state, clock.dt);
  },

  draw(painter) {
    const s = model.sheets;
    if (ui.floor.value) painter.image(floor.texture, floor.rect);
    else painter.fill([0.17, 0.17, 0.18]);
    if (ui.shadow.value) painter.sheet(s.shadow, 0);
    painter.sheet(s.main, 0);
    for (const layer of sheetLayers(state)) {
      const name = layer.sheet.slice(PREFIX.length + 1);
      if (!ui.lights.value && /^glow-(lights|mist)$/.test(name)) continue;
      painter.sheet(s[name], layer.frame, { alpha: layer.alpha, ...(layer.tint ? { tint: layer.tint } : {}) });
    }
  },

  status: () => status(state),

  capture() {
    return {
      meta: model.meta,
      // Variants are recipes; frames step the 16-frame building loop.
      periods: Object.fromEntries(PROTOTYPES.recipes.map((r) => [r.name, 16])),
      show(variant, index) {
        const { name } = parseVariant(variant);
        Object.assign(state, createModel(), { recipe: name, mode: "working" });
        state.ticks = index / ((PROTOTYPES.visualisations.find((v) => v.sheet?.endsWith("fluid"))?.animation_speed ?? 1) * ANIMATION_RATE);
        state.time = state.ticks / 60;
        return state.time;
      }
    };
  }
});

function refresh() {
  if (!ui) return;
  ui.recipe.setCleared(state.recipe === null);
  ui.mode.value = state.recipe === null ? "none" : state.mode;
}
