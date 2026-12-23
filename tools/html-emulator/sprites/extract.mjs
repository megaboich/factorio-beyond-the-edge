// Draws the few base game pictures and sounds the pages use from the local Factorio install into sprites/:
// a locomotive (north and south), a cargo wagon, the tank and the character (north and south), a
// straight rail, and two floors. Each object is flattened into one picture, as a screenshot would
// show it: the shadow (at half strength), the body, and the mask in its runtime colour. The rail is
// one seamless 2-tile length of all its layers. Each floor is laid out once over a fixed area, as
// one picture the page places without tiling. sprites/sheets.json gives each picture's size, its
// shift, and how far it reaches north of the entity's centre; floors give their area in tiles.
//   node sprites/extract.mjs
// FACTORIO_DATA overrides the game's data directory (the folder holding base/ and core/).
// Sizes and shifts are copied from base/prototypes/entity/{trains,entities,character-animations,rail-pictures}.lua.
import { copyFileSync, existsSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";

const HERE = fileURLToPath(new URL(".", import.meta.url));
const DATA = [process.env.FACTORIO_DATA, "/Applications/factorio.app/Contents/data",
  join(homedir(), "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data")]
  .find((dir) => dir && existsSync(join(dir, "base")));
if (!DATA) throw new Error("Factorio data not found; set FACTORIO_DATA");
const ENTITY = join(DATA, "base/graphics/entity");
const TERRAIN = join(DATA, "base/graphics/terrain"), SPACE_TERRAIN = join(DATA, "space-age/graphics/terrain");
/** The game's sheets hold 64 px a tile; the pictures are stored at 21, about a third, which keeps a 2-tile rail a whole 42 px. */
const PIXELS_PER_TILE = 64, OUTPUT_PIXELS_PER_TILE = 21;
/** Shadows are drawn at this opacity, lighter than the game's, so they do not overpower the emulator's floor. */
const SHADOW_ALPHA = 0.5;
/** Mask colours: the default player colour (utility-constants.lua) and the prototypes' default train colours. */
const PLAYER = [0.869, 0.5, 0.13], LOCOMOTIVE = [0.92, 0.07, 0], WAGON = [0.43, 0.23, 0];
/** The locomotive's red mask at half strength, toned down from the game's default so it does not glare. */
const LOCOMOTIVE_MASK_ALPHA = 0.5;

/**
 * One layer: a crop of a game file, its shift in game pixels (util.by_pixel), and how it is drawn.
 * @typedef {{ file: string, x: number, y: number, w: number, h: number, shift: [number, number], kind: "main" | "mask" | "shadow", tint?: number[], maskAlpha?: number }} Layer
 */

/**
 * A frame of a rotated sheet split over files (`filenames`, `line_length`, `lines_per_file`).
 * @param {string} base without "-<n>.png" @param {number} w @param {number} h @param {number} index
 */
function rotated(base, w, h, index, lineLength = 4, linesPerFile = 8) {
  const perFile = lineLength * linesPerFile, local = index % perFile;
  return { file: `${base}-${Math.floor(index / perFile) + 1}.png`, x: (local % lineLength) * w, y: Math.floor(local / lineLength) * h, w, h };
}

/** @type {Record<string, Layer[]>} */
const OBJECTS = {};

// Rolling stock: 256 directions for the locomotive (0 is north, 128 south); the wagon's 128 cover a half turn.
for (const [facing, index] of /** @type {const} */ ([["north", 0], ["south", 128]])) {
  OBJECTS[`locomotive-${facing}`] = [
    { ...rotated("locomotive/locomotive-shadow", 490, 420, index), shift: [6, 0], kind: "shadow" },
    { ...rotated("locomotive/locomotive", 474, 458, index), shift: [0, -16], kind: "main" },
    { ...rotated("locomotive/locomotive-mask", 472, 454, index), shift: [0, -15], kind: "mask", tint: LOCOMOTIVE, maskAlpha: LOCOMOTIVE_MASK_ALPHA }
  ];
}
OBJECTS["cargo-wagon"] = [
  { ...rotated("cargo-wagon/cargo-wagon-shadow", 462, 400, 0), shift: [10.5, 0], kind: "shadow" },
  { ...rotated("cargo-wagon/cargo-wagon", 442, 408, 0), shift: [0, -25], kind: "main" },
  { ...rotated("cargo-wagon/cargo-wagon-mask", 400, 372, 0), shift: [1, -30], kind: "mask", tint: WAGON }
];

// The character in mid-stride: running rows are directions (0 north, 4 south), columns the 22 frames.
for (const [facing, row] of /** @type {const} */ ([["north", 0], ["south", 4]])) {
  OBJECTS[`character-${facing}`] = [
    { file: "character/level1_running_shadow-1.png", x: 0, y: row * 68, w: 190, h: 68, shift: [30, 2.5], kind: "shadow" },
    { file: "character/level1_running.png", x: 0, y: row * 132, w: 88, h: 132, shift: [0, -18], kind: "main" },
    { file: "character/level1_running_mask.png", x: 0, y: row * 110, w: 78, h: 110, shift: [0, -22], kind: "mask", tint: PLAYER }
  ];
}

// The tank: 64 directions (0 north, 32 south); the hull in stripes of 16 directions (the mask 22, 22, 20), the turret 8 a row.
const TANK_Y = 6;
for (const [facing, d] of /** @type {const} */ ([["north", 0], ["south", 32]])) {
  const stripe = (/** @type {string} */ base, /** @type {number} */ w, /** @type {number} */ h, /** @type {number[]} */ heights) => {
    let file = 0, row = d;
    while (row >= (heights[file] ?? Infinity)) row -= heights[file++] ?? 0;
    return { file: `tank/${base}-${file + 1}.png`, x: 0, y: row * h, w, h };
  };
  const turret = (/** @type {string} */ file, /** @type {number} */ w, /** @type {number} */ h) => ({ file: `tank/${file}`, x: (d % 8) * w, y: Math.floor(d / 8) * h, w, h });
  OBJECTS[`tank-${facing}`] = [
    { ...stripe("tank-base-shadow", 302, 194, [16, 16, 16, 16]), shift: [22.5, 1 + TANK_Y], kind: "shadow" },
    { ...turret("tank-turret-shadow.png", 193, 134), shift: [56.25, 0.5 + TANK_Y], kind: "shadow" },
    { ...stripe("tank-base", 270, 212, [16, 16, 16, 16]), shift: [0, -16 + TANK_Y], kind: "main" },
    { ...stripe("tank-base-mask", 208, 166, [22, 22, 20]), shift: [0, -16 + TANK_Y], kind: "mask", tint: PLAYER },
    { ...turret("tank-turret.png", 179, 132), shift: [0.25, -40.5 + TANK_Y], kind: "main" },
    { ...turret("tank-turret-mask.png", 72, 66), shift: [0, -41.5 + TANK_Y], kind: "mask", tint: PLAYER }
  ];
}

/** The rail layers bottom first; rail-pictures.lua key "north" is 256 by 256 at {0, 256}, first variation. */
const RAIL_LAYERS = ["stone-path", "stone-path-inside", "ties", "backplates", "metals"].map((layer) => `rails/rail/rail-${layer}.png`);
const RAIL = { w: 256, h: 256, y: 256, length: 2 * PIXELS_PER_TILE };

/** The platform's fine clutter blurs at a third of the game's resolution, next to a sharp building. */
const PLATFORM_PIXELS_PER_TILE = 64;
/**
 * Floors, laid out at `scale` pixels per tile in cells of one variation each, chosen by a
 * fixed hash of the cell. Grass is Nauvis grass-1's 4-tile variations (the row of 256 px cells at
 * y 320 in grass-1.png); the platform is the 2-tile space platform cells of space-platform-2x2.png.
 * The grass covers the Stargate view with the opening burst's room below; the platform is the Warp
 * Drive's 20 by 16 tile platform, and the Growth Facility shows the middle of the same picture.
 */
const FLOORS = {
  grass: { file: join(TERRAIN, "grass-1.png"), y: 320, pixels: 256, tiles: 4, rect: { left: -9, top: -9, right: 9, bottom: 19 }, origin: [-1, -1], scale: OUTPUT_PIXELS_PER_TILE },
  platform: { file: join(SPACE_TERRAIN, "space-platform/space-platform-2x2.png"), y: 0, pixels: 128, tiles: 2, rect: { left: -10, top: -8, right: 10, bottom: 8 }, origin: [-10, -8], scale: PLATFORM_PIXELS_PER_TILE }
};
// The Tesla chain beam's body (space-age/prototypes/entity/beams.lua, get_chain_sprite), which the
// Stargate's and the Warp Drive's arcs draw: chain-body-1 to -6, 40 frames at animation_speed 0.5, each
// over the thin chain-body-0 core. Each body has its own frame size and shift (from its .lua file), and
// is placed by them in a common cell, so that the segments of a beam join, at the game's 64 px a tile:
// one row per body, one frame per two ticks.
const BEAM = join(DATA, "space-age/graphics/entity/beam");
const CHAIN = { bodies: 6, frames: 40, w: 124, h: 108 };
/** A sheet's frame size, shift in sheet pixels, and frames per row, from the .lua file beside it. @param {string} name */
function beamSheet(name) {
  const lua = readFileSync(join(BEAM, `${name}.lua`), "utf8");
  const number = (/** @type {string} */ key) => Number(lua.match(new RegExp(`\\b${key} = (\\d+)`))?.[1]);
  const [x = 0, y = 0] = (lua.match(/by_pixel\(([^)]+)\)/)?.[1] ?? "").split(",").map((v) => Number(v) * 2);
  return { w: number("width"), h: number("height"), x, y, line_length: number("line_length") };
}
// The sparks at the beam's two ends, which both draw too: 20 frames each, in the game's sheets as they are.
const CHAIN_ENDS = { "tesla-start": { file: join(BEAM, "chain-beam-START.png"), w: 92, h: 96 }, "tesla-end": { file: join(BEAM, "chain-beam-END.png"), w: 70, h: 74 } };
// The eight ground streamers round a lightning strike (space-age/prototypes/entity/explosions.lua): 36 frames,
// every third kept, at half the game's resolution, one row per streamer. Sizes are from their .lua files.
const STREAMERS = { frames: 12, step: 3, line_length: 6, w: 136, h: 128, pixels_per_tile: 32,
  sizes: [[166, 256], [244, 204], [270, 166], [196, 218], [140, 256], [234, 218], [264, 168], [214, 236]],
  file: (/** @type {number} */ n) => join(DATA, `space-age/graphics/entity/lightning/lightning-streamer-${n}.png`) };
// The arcs' zap (prototypes/entities.lua bte-stargate-charge-zap, the accumulator's close sound).
const ZAP = join(DATA, "base/sound/open-close/electric-large-close.ogg");

const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL ?? "chrome", headless: true });
try {
  const page = await browser.newPage();
  const files = [...new Set([...Object.values(OBJECTS).flat().map((l) => l.file), ...RAIL_LAYERS])];
  const urls = Object.fromEntries(files.map((file) => [file, `data:image/png;base64,${readFileSync(join(ENTITY, file)).toString("base64")}`]));
  for (const floor of Object.values(FLOORS)) urls[floor.file] = `data:image/png;base64,${readFileSync(floor.file).toString("base64")}`;
  for (let n = 0; n <= CHAIN.bodies; n++) {
    const file = join(BEAM, `chain-body-${n}.png`);
    urls[file] = `data:image/png;base64,${readFileSync(file).toString("base64")}`;
  }
  for (const file of [...Object.values(CHAIN_ENDS).map((end) => end.file), ...STREAMERS.sizes.map((_, i) => STREAMERS.file(i + 1))]) {
    urls[file] = `data:image/png;base64,${readFileSync(file).toString("base64")}`;
  }
  await page.evaluate(async (urls) => {
    /** @type {Record<string, HTMLImageElement>} */
    const images = {};
    await Promise.all(Object.entries(urls).map(async ([file, url]) => {
      const image = new Image();
      image.src = url;
      await image.decode();
      images[file] = image;
    }));
    /** A canvas scaled to `width` by `height` in halving steps, so the result stays smooth. */
    const shrink = (/** @type {HTMLCanvasElement} */ source, /** @type {number} */ width, /** @type {number} */ height) => {
      let canvas = source;
      while (canvas.width / 2 >= width) {
        const half = document.createElement("canvas");
        half.width = Math.round(canvas.width / 2);
        half.height = Math.round(canvas.height / 2);
        const c = /** @type {CanvasRenderingContext2D} */ (half.getContext("2d"));
        c.imageSmoothingQuality = "high";
        c.drawImage(canvas, 0, 0, half.width, half.height);
        canvas = half;
      }
      const out = document.createElement("canvas");
      out.width = width;
      out.height = height;
      const c = /** @type {CanvasRenderingContext2D} */ (out.getContext("2d"));
      c.imageSmoothingQuality = "high";
      c.drawImage(canvas, 0, 0, width, height);
      return out;
    };
    Object.assign(window, { images, shrink });
  }, urls);
  const scale = OUTPUT_PIXELS_PER_TILE / PIXELS_PER_TILE;

  for (const name of readdirSync(HERE)) if (name.endsWith(".webp")) rmSync(join(HERE, name));
  /** @type {Record<string, { width: number, height: number, shift: number[], north: number, pixels_per_tile: number, line_length: number, frame_count: number }>} */
  const meta = {};
  /** @type {Record<string, { left: number, top: number, right: number, bottom: number }>} */
  const floors = {};
  /** @param {string} name @param {string} webp */
  const write = (name, webp) => writeFileSync(join(HERE, `${name}.webp`), Buffer.from(webp.split(",")[1] ?? "", "base64"));
  /** @param {string} name @param {{ webp: string, top: number }} picture @param {number} width @param {number} height @param {number[]} shift */
  const save = (name, picture, width, height, shift) => {
    write(name, picture.webp);
    // The first mostly opaque row, from the entity's centre, in tiles: where the picture starts to the north.
    const north = Math.round((shift[1] ?? 0) * PIXELS_PER_TILE - height / 2 + picture.top) / PIXELS_PER_TILE;
    const out = { width: Math.round(width * scale), height: Math.round(height * scale) };
    meta[name] = { ...out, shift, north, pixels_per_tile: OUTPUT_PIXELS_PER_TILE, line_length: 1, frame_count: 1 };
    console.log(`${name}: ${out.width} x ${out.height}`);
  };
  /** The first row with a pixel more than half opaque, run in the page on a finished canvas. */
  const firstRow = `(canvas) => {
    const data = canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height).data;
    for (let y = 0; y < canvas.height; y++) for (let x = 0; x < canvas.width; x++) if (data[(y * canvas.width + x) * 4 + 3] > 128) return y;
    return 0;
  }`;

  for (const [name, layers] of Object.entries(OBJECTS)) {
    // Each layer's rectangle in pixels around the entity's centre (shifts are in game pixels, half the sheet's).
    const rects = layers.map((l) => ({ left: l.shift[0] * 2 - l.w / 2, top: l.shift[1] * 2 - l.h / 2 }));
    const left = Math.floor(Math.min(...rects.map((r) => r.left))), top = Math.floor(Math.min(...rects.map((r) => r.top)));
    const width = Math.ceil(Math.max(...rects.map((r, i) => r.left + (layers[i]?.w ?? 0)))) - left;
    const height = Math.ceil(Math.max(...rects.map((r, i) => r.top + (layers[i]?.h ?? 0)))) - top;
    const picture = await page.evaluate(({ layers, rects, left, top, width, height, shadowAlpha, firstRow, scale }) => {
      const images = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images);
      const canvas = document.createElement("canvas");
      canvas.width = width;
      canvas.height = height;
      const context = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
      // Shadows gather on their own canvas, then go under the body at SHADOW_ALPHA.
      const shadows = document.createElement("canvas");
      shadows.width = width;
      shadows.height = height;
      const shadowContext = /** @type {CanvasRenderingContext2D} */ (shadows.getContext("2d"));
      layers.forEach((l, i) => {
        const image = images[l.file], r = rects[i];
        if (!image || !r) return;
        const x = r.left - left, y = r.top - top;
        if (l.kind === "shadow") {
          shadowContext.drawImage(image, l.x, l.y, l.w, l.h, x, y, l.w, l.h);
          shadowContext.globalCompositeOperation = "source-in";
          shadowContext.fillStyle = "#000";
          shadowContext.fillRect(0, 0, width, height);
          shadowContext.globalCompositeOperation = "source-over";
          return;
        }
        if (i === layers.findIndex((m) => m.kind !== "shadow")) {
          context.globalAlpha = shadowAlpha;
          context.drawImage(shadows, 0, 0);
          context.globalAlpha = 1;
        }
        if (l.kind === "main") {
          context.drawImage(image, l.x, l.y, l.w, l.h, x, y, l.w, l.h);
          return;
        }
        // A mask: its grey multiplied by the tint, keeping its own alpha.
        const mask = document.createElement("canvas");
        mask.width = l.w;
        mask.height = l.h;
        const m = /** @type {CanvasRenderingContext2D} */ (mask.getContext("2d"));
        m.drawImage(image, l.x, l.y, l.w, l.h, 0, 0, l.w, l.h);
        m.globalCompositeOperation = "multiply";
        const [red = 1, green = 1, blue = 1] = l.tint ?? [];
        m.fillStyle = `rgb(${red * 255} ${green * 255} ${blue * 255})`;
        m.fillRect(0, 0, l.w, l.h);
        m.globalCompositeOperation = "destination-in";
        m.drawImage(image, l.x, l.y, l.w, l.h, 0, 0, l.w, l.h);
        context.globalAlpha = l.maskAlpha ?? 1;
        context.drawImage(mask, x, y);
        context.globalAlpha = 1;
      });
      // Shadows are faint, so the body sets where the picture starts.
      const body = document.createElement("canvas");
      body.width = width;
      body.height = height;
      const bodyContext = /** @type {CanvasRenderingContext2D} */ (body.getContext("2d"));
      bodyContext.drawImage(canvas, 0, 0);
      bodyContext.globalCompositeOperation = "destination-out";
      bodyContext.globalAlpha = 1;
      bodyContext.drawImage(shadows, 0, 0);
      const small = /** @type {any} */ (window).shrink(canvas, Math.round(width * scale), Math.round(height * scale));
      return { webp: small.toDataURL("image/webp", 0.92), top: (0, eval)(firstRow)(body) };
    }, { layers, rects, left, top, width, height, shadowAlpha: SHADOW_ALPHA, firstRow, scale });
    // The picture's centre, from the entity's centre, in tiles.
    save(name, picture, width, height, [(left + width / 2) / PIXELS_PER_TILE, (top + height / 2) / PIXELS_PER_TILE]);
  }

  // The rail: pieces every 2 tiles, each layer over all pieces before the next layer, then the middle period.
  const rail = await page.evaluate(({ layers, w, h, y, length, scale }) => {
    const images = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images);
    const strip = document.createElement("canvas");
    strip.width = w;
    strip.height = length * 5;
    const context = /** @type {CanvasRenderingContext2D} */ (strip.getContext("2d"));
    for (const file of layers) {
      const image = images[file];
      if (!image) continue;
      for (let piece = -2; piece <= 7; piece++) context.drawImage(image, 0, y, w, h, 0, piece * length - (h - length) / 2, w, h);
    }
    const tile = document.createElement("canvas");
    tile.width = w;
    tile.height = length;
    /** @type {CanvasRenderingContext2D} */ (tile.getContext("2d")).drawImage(strip, 0, 2 * length, w, length, 0, 0, w, length);
    return /** @type {any} */ (window).shrink(tile, Math.round(w * scale), Math.round(length * scale)).toDataURL("image/webp", 0.92);
  }, { layers: RAIL_LAYERS, ...RAIL, scale });
  save("rail", { webp: rail, top: 0 }, RAIL.w, RAIL.length, [0, 0]);

  for (const [name, floor] of Object.entries(FLOORS)) {
    const webp = await page.evaluate(({ floor, scale }) => {
      const image = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images)[floor.file];
      const { rect, origin, tiles, pixels, y } = floor;
      const canvas = document.createElement("canvas");
      canvas.width = (rect.right - rect.left) * scale;
      canvas.height = (rect.bottom - rect.top) * scale;
      const context = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
      context.imageSmoothingQuality = "high";
      /** A stable pseudo-random variation for one cell. @param {number} cx @param {number} cy */
      const variation = (cx, cy) => {
        let h = Math.imul(cx | 0, 374761393) + Math.imul(cy | 0, 668265263);
        h = Math.imul(h ^ (h >>> 13), 1274126177);
        return ((h ^ (h >>> 16)) >>> 0) % 16;
      };
      const first = (/** @type {number} */ edge, /** @type {number} */ o) => Math.floor((edge - o) / tiles);
      for (let cy = first(rect.top, origin[1] ?? 0); (origin[1] ?? 0) + cy * tiles < rect.bottom; cy++) {
        for (let cx = first(rect.left, origin[0] ?? 0); (origin[0] ?? 0) + cx * tiles < rect.right; cx++) {
          const dx = ((origin[0] ?? 0) + cx * tiles - rect.left) * scale, dy = ((origin[1] ?? 0) + cy * tiles - rect.top) * scale;
          if (image) context.drawImage(image, variation(cx, cy) * pixels, y, pixels, pixels, dx, dy, tiles * scale, tiles * scale);
        }
      }
      return canvas.toDataURL("image/webp", 0.9);
    }, { floor: { ...floor, file: floor.file }, scale: floor.scale });
    write(name, webp);
    floors[name] = floor.rect;
    console.log(`${name}: floor over ${floor.rect.right - floor.rect.left} x ${floor.rect.bottom - floor.rect.top} tiles`);
  }

  const chain = await page.evaluate(({ chain, beam, sheets }) => {
    const images = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images);
    const core = images[`${beam}/chain-body-0.png`];
    const canvas = document.createElement("canvas");
    canvas.width = chain.w * chain.frames;
    canvas.height = chain.h * chain.bodies;
    const context = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
    for (let body = 0; body < chain.bodies; body++) {
      const image = images[`${beam}/chain-body-${body + 1}.png`], sheet = sheets[body];
      for (let f = 0; f < chain.frames; f++) {
        const x = f * chain.w, y = body * chain.h;
        // The core (64 x 4) sits on the frame's centre line; both are additive, so drawing them together is a sum.
        context.globalCompositeOperation = "lighter";
        if (core) context.drawImage(core, x + (chain.w - 64) / 2, y + (chain.h - 4) / 2);
        if (image && sheet) context.drawImage(image, (f % sheet.line_length) * sheet.w, Math.floor(f / sheet.line_length) * sheet.h, sheet.w, sheet.h,
          x + (chain.w - sheet.w) / 2 + sheet.x, y + (chain.h - sheet.h) / 2 + sheet.y, sheet.w, sheet.h);
      }
    }
    return canvas.toDataURL("image/webp", 0.95);
  }, { chain: CHAIN, beam: BEAM, sheets: Array.from({ length: CHAIN.bodies }, (_, i) => beamSheet(`chain-body-${i + 1}`)) });
  write("tesla-chain", chain);
  meta["tesla-chain"] = { width: CHAIN.w, height: CHAIN.h, shift: [0, 0], north: 0, pixels_per_tile: PIXELS_PER_TILE,
    line_length: CHAIN.frames, frame_count: CHAIN.frames * CHAIN.bodies };
  console.log(`tesla-chain: ${CHAIN.bodies} bodies of ${CHAIN.frames} frames`);
  for (const [name, { file, w, h }] of Object.entries(CHAIN_ENDS)) {
    write(name, await page.evaluate((file) => {
      const image = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images)[file];
      const canvas = document.createElement("canvas");
      canvas.width = image?.width ?? 0;
      canvas.height = image?.height ?? 0;
      if (image) canvas.getContext("2d")?.drawImage(image, 0, 0);
      return canvas.toDataURL("image/webp", 0.95);
    }, file));
    meta[name] = { width: w, height: h, shift: [0, 0], north: 0, pixels_per_tile: PIXELS_PER_TILE, line_length: 10, frame_count: 20 };
    console.log(`${name}: 20 frames`);
  }
  write("lightning-streamers", await page.evaluate(({ frames, step, line_length, w, h, sizes, files }) => {
    const images = /** @type {Record<string, HTMLImageElement>} */ (/** @type {any} */ (window).images);
    const canvas = document.createElement("canvas");
    canvas.width = w * frames;
    canvas.height = h * sizes.length;
    const context = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
    context.imageSmoothingQuality = "high";
    sizes.forEach(([sw = 0, sh = 0], row) => {
      const image = images[files[row] ?? ""];
      for (let f = 0; image && f < frames; f++) {
        const source = f * step;
        context.drawImage(image, (source % line_length) * sw, Math.floor(source / line_length) * sh, sw, sh,
          f * w + (w - sw / 2) / 2, row * h + (h - sh / 2) / 2, sw / 2, sh / 2);
      }
    });
    return canvas.toDataURL("image/webp", 0.9);
  }, { ...STREAMERS, file: null, files: STREAMERS.sizes.map((_, i) => STREAMERS.file(i + 1)) }));
  meta["lightning-streamers"] = { width: STREAMERS.w, height: STREAMERS.h, shift: [0, 0], north: 0, pixels_per_tile: STREAMERS.pixels_per_tile,
    line_length: STREAMERS.frames, frame_count: STREAMERS.frames * STREAMERS.sizes.length };
  console.log(`lightning-streamers: ${STREAMERS.sizes.length} of ${STREAMERS.frames} frames`);
  copyFileSync(ZAP, join(HERE, "electric-large-close.ogg"));

  writeFileSync(join(HERE, "sheets.json"), `${JSON.stringify({ sheets: meta, floors }, null, 1)}\n`);
} finally {
  await browser.close();
}
