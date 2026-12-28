// The Growth Facility's state, as the engine runs an assembling machine: the crafting progress, the
// animation clock (which only runs while crafting), and the fade of `fadeout` visualisations. What it
// draws comes from graphics_set.working_visualisations in the resolved prototypes (game-data.json).
// No DOM or Pixi here, so tests run it in Node.
import { rgb, sheetData } from "../common/game-data.js";
import data from "./game-data.json" with { type: "json" };

/** @typedef {"working" | "idle" | "nopower"} Mode */
/** @typedef {typeof data.prototypes.recipes[number]} Recipe */
/** @typedef {typeof data.prototypes.visualisations[number]} Visualisation */
/** @import { Rgb } from "../common/types.ts" */
/** @typedef {{ sheet: string, frame: number, tint: Rgb | null, alpha: number }} SheetLayer */

export const PROTOTYPES = data.prototypes;
export const SHEET_DATA = sheetData(data.sheets);
/** The engine's fade time for `fadeout` visualisations; not in the prototypes, approximated. */
export const FADE_SECONDS = 0.5;

/** @param {string | null} name */
export function recipeByName(name) {
  return PROTOTYPES.recipes.find((r) => r.name === name) ?? null;
}

/** Seconds a craft takes: energy_required / crafting_speed. @param {Recipe} recipe */
export const craftSeconds = (recipe) => recipe.energy_required / PROTOTYPES.crafting_speed;

/** The engine plays a crafting machine's animations at half its crafting speed. */
export const ANIMATION_RATE = PROTOTYPES.crafting_speed * 0.5;

export function createModel() {
  return {
    /** @type {string | null} recipe prototype name */
    recipe: PROTOTYPES.recipes[2]?.name ?? null,
    /** @type {Mode} */
    mode: "working",
    /** Animation ticks: only advance while crafting. */
    ticks: 0,
    /** Crafting progress from 0 to 1. */
    progress: 0,
    /** Fade of `fadeout` visualisations from 0 to 1. */
    active: 1,
    /** Game seconds, for the lights' flicker. */
    time: 0
  };
}
/** @typedef {ReturnType<typeof createModel>} State */

/** @param {State} state */
export function isWorking(state) {
  return state.recipe !== null && state.mode === "working";
}

/**
 * Advances the model by `dt` game seconds.
 * @param {State} state
 * @param {number} dt
 */
export function update(state, dt) {
  const recipe = recipeByName(state.recipe);
  const working = isWorking(state);
  state.time += dt;
  if (recipe && working) {
    state.ticks += dt * 60;
    state.progress = (state.progress + dt / craftSeconds(recipe)) % 1;
  }
  state.active = Math.max(0, Math.min(1, state.active + (working ? 1 : -1) * dt / FADE_SECONDS));
}

/**
 * A visualisation is shown when its recipe channel matches (the recipe's crafting_machine_tint
 * zeroes the others), and while working, unless it is `always_draw` or still fading out.
 * @param {State} state
 * @param {Visualisation} v
 * @returns {number} its opacity
 */
function shown(state, v) {
  const recipe = recipeByName(state.recipe);
  if (v.channel && recipe?.channel !== v.channel) return 0;
  if (v.fadeout) return state.active;
  if (v.always_draw) return 1;
  return isWorking(state) ? 1 : 0;
}

/**
 * The sheets to draw over the hull, in the prototypes' order.
 * @param {State} state
 * @returns {SheetLayer[]}
 */
export function sheetLayers(state) {
  /** @type {SheetLayer[]} */
  const layers = [];
  for (const v of PROTOTYPES.visualisations) {
    if (!v.sheet) continue;
    const alpha = shown(state, v);
    if (alpha <= 0) continue;
    layers.push({ sheet: v.sheet, frame: state.ticks * (v.animation_speed ?? 1) * ANIMATION_RATE, tint: v.tint ? rgb(v.tint, v.sheet) : null, alpha });
  }
  return layers;
}

/**
 * The status line.
 * @param {State} state
 */
export function status(state) {
  const recipe = recipeByName(state.recipe);
  if (!recipe) return "No recipe set: empty vats, fans still";
  return state.mode === "working" ? `${recipe.label}: ${Math.round(state.progress * 100)}% (${craftSeconds(recipe)} s a craft), ${PROTOTYPES.energy_usage}`
    : state.mode === "idle" ? `${recipe.label}: waiting for ingredients, contents frozen`
    : `${recipe.label}: no power, contents frozen`;
}
