// Shared types for the emulator pages. This file holds types only: the pages import it with JSDoc
// `@import`, which TypeScript erases, so browsers never load it.

import type { Texture } from "pixi.js";
import type { SoundBank } from "./audio.js";
import type { Painter } from "./painter.js";
import type { Panel } from "./ui.js";

/** A point in screen tiles: x to the east, y to the south, (0, 0) at the building's centre. */
export type Point = readonly [x: number, y: number];

/** An RGB colour with components from 0 to 1, as Factorio writes tints. */
export type Rgb = readonly [r: number, g: number, b: number];

/** A rectangle in screen tiles, relative to the building's centre. */
export interface Bounds {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

/** Blend modes the pages use, named as Pixi names them. Factorio's additive blending is `add`. */
export type Blend = "normal" | "add" | "multiply";

/** What the game's prototypes say about one sheet (`sheets` in a page's game-data.json). */
export interface SheetData {
  /** The largest frame count any prototype gives the sheet. */
  frame_count: number;
  /** Factorio scale: 0.5 for sheets at 64 px per tile, 1 for 32 px per tile. */
  scale: number;
  blend: "normal" | "add";
  /** `draw_as_glow`: drawn at full brightness at night. */
  glow: boolean;
  /** `draw_as_shadow`. */
  shadow: boolean;
  tints: Rgb[];
  animation_speeds: number[];
}

/** One sprite sheet's layout, as the `.lua` next to each PNG gives it (`util.sprite_load`). */
export interface SheetMeta {
  /** Frame width in pixels. */
  width: number;
  /** Frame height in pixels. */
  height: number;
  /** Offset of the frame's centre from the entity's centre, in tiles. */
  shift: [number, number];
  /** Frames per row. */
  line_length: number;
  /** Frames in the sheet. */
  frame_count: number;
  /** Set on sheets stored at 32 px per tile (Factorio scale 1); the rest are 64 (scale 0.5). */
  halfRes?: boolean;
  /** Where frame 0 starts in its file, for a sheet cut out of a larger one (Factorio `x`, `y`); 0 by default. */
  x?: number;
  y?: number;
  /** Pixels per tile of a picture from sprites/, which overrides `halfRes`. */
  pixelsPerTile?: number;
  /** For a picture from sprites/: where its body starts north of the entity's centre, in tiles (negative). */
  north?: number;
}

/** `window.SPRITE_META` from a `render.mjs` `.meta.js` file, or the same shape built from the mod. */
export interface ModelMeta {
  name: string;
  fps: number;
  sheets: Record<string, SheetMeta>;
  variants?: string[];
}

/** One sheet ready to draw: its layout, how the game blends it, and one texture per frame. */
export interface Sheet {
  meta: SheetMeta;
  /** Pixels per tile at which the sheet is stored: 64, or 32 for half-resolution sheets. */
  pixelsPerTile: number;
  /** The blend mode the prototypes give it. */
  blend: "normal" | "add";
  /** Whether the prototypes draw it as glow (unaffected by night). */
  glow: boolean;
  /** The texture of frame `index`, wrapped into the sheet's frame count. */
  frame(index: number): Texture;
}

/** A loaded model: its metadata and one `Sheet` per layer. */
export interface Model {
  meta: ModelMeta;
  sheets: Record<string, Sheet>;
}

/** What `loadModel` needs to find a model's sheets. */
export interface ModelSource {
  /** Model name in `tools/sprites/models/`, used with `?out=`. */
  model: string;
  /** Path of the mod's sheets from the repository root, without `-<layer>.png`. */
  prefix: string;
  /** Layers to load from the mod. */
  layers: readonly string[];
  /** The page's `sheets` game data, looked up as `<file name>-<layer>`. */
  data: Readonly<Record<string, SheetData>>;
  /** Load from the mod when the `?out=` directory does not have this model. */
  fallback?: boolean;
}

/** How `Painter.sheet` places one frame. */
export interface SheetOptions {
  /** Offset of the entity's centre, in tiles. Not scaled. */
  x?: number;
  y?: number;
  /** Scale of the sprite and its shift together, as `LuaRendering`'s `x_scale`. */
  scale?: number;
  scaleX?: number;
  scaleY?: number;
  /** Rotation in turns (Factorio's `orientation`). */
  turn?: number;
  /** Overrides the sheet's own blend mode. */
  blend?: Blend;
  /** Overrides the sheet's own glow flag. */
  glow?: boolean;
  /** Opacity from 0 to 1. */
  alpha?: number;
  /** Multiplies the sheet's colour, keeping its alpha, as Factorio's `tint` does. */
  tint?: Rgb;
}

/** A soft additive glow, drawn into the world (not a game light). */
export interface GlowOptions {
  x: number;
  y: number;
  radius: number;
  alpha: number;
  color: Rgb;
}

/** A game light (`LightDefinition`): only visible at night, through the lightmap. */
export interface LightOptions {
  x: number;
  y: number;
  /** Diameter in tiles. */
  size: number;
  /** Height in tiles, for an oval light; the diameter if left out. */
  height?: number;
  intensity: number;
  color: Rgb;
}

/** The emulator's clock, in game seconds. */
export interface Clock {
  /** Game time since the page loaded, scaled by the Speed slider and stopped while paused. */
  time: number;
  /** Game time since the previous frame. */
  dt: number;
}

/** A sound that is playing, to change its volume or stop it. */
export interface SoundHandle {
  /** Volume from 0 to 1, before the master volume. */
  setVolume(volume: number): void;
  stop(): void;
}

/** A sound a model asks to play: a file in the mod's audio directory, at a volume from 0 to 1. */
export interface SoundEvent {
  file: string;
  volume: number;
}

/** Hooks that `tools/sprites/gif.mjs --showcase` and the visual tests use to record frames. */
export interface CaptureHooks {
  /** The model whose sheets bound the recorded area (`window.SPRITE_META`). */
  meta: ModelMeta;
  /** Frames in one loop of each recordable variant. */
  periods: Record<string, number>;
  /** Indices per second, when they are not the sheets' building frames. */
  fps?: number;
  /** Set the scene to `variant` at game frame `index` and return the game time to draw. */
  show(variant: string, index: number): number;
  /** Console helpers for manual inspection, published on `window`; each draws one frame. */
  extras?: Record<string, (painter: Painter, ...args: number[]) => void>;
}

/** One emulator page, as each `<mod>/main.js` describes it to `startEmulator`. */
export interface PageSpec {
  /** The page heading. */
  title: string;
  /** Area to show around the building, in tiles. The canvas is exactly this size at every zoom. */
  bounds: Bounds;
  /** The page's sounds, if it has any; the shell adds the volume slider for them. */
  sounds?: SoundBank;
  /** Load sheets and sounds. Runs before the panel is built. */
  load(): Promise<void>;
  /** Build the page's own controls into the right panel; `panel.quick()` holds the ones phones show below the view. */
  controls(panel: Panel): void;
  /** Advance the page's model to `clock.time` and play the sounds it asks for. Draws nothing. */
  update(clock: Clock): void;
  /** Draw the current state. Changes no state. */
  draw(painter: Painter, clock: Clock): void;
  /** The status line under the view. */
  status(): string;
  /** Called once after loading, before the first frame. */
  start?(): void;
  /** Present on pages that can be recorded. Only used with `?capture`. */
  capture?(): CaptureHooks;
  /** The command that renders this page's models, shown when loading fails with `?out=`. */
  renderCommand?: string;
}

declare global {
  interface Window {
    /** Set by `render.mjs` `.meta.js` files. */
    SPRITE_META?: ModelMeta;
    /** Set once the page has loaded, for `gif.mjs` and the tests. */
    previewReady?: boolean;
    /** Canvas size and scale, for `gif.mjs`. */
    previewInfo?: { W: number; H: number; TILE: number; periods: Record<string, number>; fps?: number };
    /** Renders one recorded frame, for `gif.mjs` and the visual tests. */
    showFrame?: (variant: string, index: number) => void;
  }
}
