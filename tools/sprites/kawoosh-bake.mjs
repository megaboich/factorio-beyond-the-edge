// Bake the Stargate opening for Factorio and the emulator from render.mjs output:
//   (in tools/sprites) node render.mjs stargate-kawoosh
//   node tools/sprites/kawoosh-bake.mjs
// Keep the two covers and two additive lights separate. Canvas 'lighter' also adds alpha:
// flattening onto transparency hides the rails and changes the colour at the loop boundary.
// The game draws two synchronized animations. The four veil sheets only store the end of the loop
// plus one shared blank frame for the time before the handover. The burst and the two covers are
// soft mist with little detail, so they are stored at half the source resolution (REDUCE) and drawn
// twice as large; the lights keep theirs to match the live veil exactly.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";

const HERE = fileURLToPath(new URL(".", import.meta.url));
const GATE = resolve(HERE, "../../stargate/graphics/entity/stargate");
const render = join(HERE, "out/stargate-kawoosh");

/** The game reuses the original shifts; the bake needs only the source frame rectangles. */
function sheetLua(name) {
  const text = readFileSync(join(GATE, `${name}.lua`), "utf8");
  const number = (key) => Number(text.match(new RegExp(`${key}\\s*=\\s*(-?[\\d.]+)`))[1]);
  return { width: number("width"), height: number("height"), line_length: number("line_length") };
}

if (!existsSync(`${render}.json`) || !existsSync(`${render}-kawoosh.png`)) {
  throw new Error("Missing opening render. Run node render.mjs stargate-kawoosh in tools/sprites first.");
}
const { sheets, fps } = JSON.parse(readFileSync(`${render}.json`, "utf8"));
const b = sheets.kawoosh;
const veilAlpha = sheets["cover-veil-front"]?.preview?.opacity;
if (fps !== 15 || b?.frame_count !== 48 || !b.halfRes || veilAlpha?.length !== b.frame_count || veilAlpha[0] !== 0 || veilAlpha.at(-1) !== 1) {
  throw new Error("Expected 48 half-resolution frames at 15 fps with a handover to the live veil");
}
// X was selected after this color encoding. Keep the same pixels before downsampling,
// including lossless alpha, without saving or publishing a second sprite sheet.
const mist = execFileSync("cwebp", ["-quiet", "-q", "91", "-alpha_q", "100", "-m", "5", "-mt", `${render}-kawoosh.png`, "-o", "-"],
  { maxBuffer: 32 * 1024 * 1024 });
const start = veilAlpha.findIndex(a => a > 0) - 1;
const frames = b.frame_count - start;
const columns = Math.ceil(Math.sqrt(frames));
const layers = ["cover-veil-back", "glow-veil-back", "cover-veil-front", "glow-veil-front"];
const REDUCE = 2;
const reduce = (name) => name.startsWith("glow") ? 1 : REDUCE;
const cells = {};

const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL ?? "chrome", headless: true });
try {
  const page = await browser.newPage();
  for (const name of ["kawoosh", ...layers]) {
    const moving = name === "kawoosh";
    const url = moving ? `data:image/webp;base64,${mist.toString("base64")}`
      : `data:image/png;base64,${readFileSync(join(GATE, `stargate-${name}.png`)).toString("base64")}`;
    const source = moving ? b : sheetLua(`stargate-${name}`);
    const cell = { width: Math.ceil(source.width / reduce(name)), height: Math.ceil(source.height / reduce(name)) };
    cells[name] = cell;
    const png = await page.evaluate(async ({ url, source, cell, scale, name, start, columns, alpha }) => {
      const image = new Image();
      image.src = url;
      await image.decode();
      const canvas = document.createElement("canvas");
      const { width, height, line_length } = source;
      const moving = name === "kawoosh";
      const first = moving ? 0 : start, count = alpha.length - first, cols = moving ? line_length : columns;
      canvas.width = cols * cell.width;
      canvas.height = Math.ceil(count / cols) * cell.height;
      const ctx = canvas.getContext("2d");
      ctx.imageSmoothingQuality = "high";
      // Each frame keeps its centre: an odd source size leaves a quarter pixel of slack, not a shift.
      const w = width * scale, h = height * scale, ox = (cell.width - w) / 2, oy = (cell.height - h) / 2;
      for (let f = first; f < alpha.length; f++) {
        const i = f - first, frame = moving || name.startsWith("glow") ? f : 0;
        ctx.globalAlpha = moving ? 1 : alpha[f];
        ctx.drawImage(image, frame % line_length * width, Math.floor(frame / line_length) * height, width, height,
          i % cols * cell.width + ox, Math.floor(i / cols) * cell.height + oy, w, h);
      }
      return canvas.toDataURL("image/png").split(",")[1];
    }, { url, source, cell, scale: 1 / reduce(name), name, start, columns, alpha: veilAlpha });
    const file = moving ? "stargate-kawoosh.png" : `stargate-kawoosh-${name}.png`;
    writeFileSync(join(GATE, file), Buffer.from(png, "base64"));
  }
} finally {
  await browser.close();
}

writeFileSync(join(GATE, "stargate-kawoosh.lua"), `-- Generated by tools/sprites/kawoosh-bake.mjs from the opening render. Run it again to update the sheets.
---@type BteOpeningSheet
local sheet = {
  width = ${cells.kawoosh.width},
  height = ${cells.kawoosh.height},
  scale = ${REDUCE},
  shift = {${b.shift[0]}, ${b.shift[1]}},
  line_length = ${b.line_length},
  veil_frames = ${frames},
  veil_columns = ${columns},
  cover_veil_back = {${cells["cover-veil-back"].width}, ${cells["cover-veil-back"].height}},
  cover_veil_front = {${cells["cover-veil-front"].width}, ${cells["cover-veil-front"].height}},
  cover_scale = ${0.5 * REDUCE},
}
return sheet
`);
console.log(`wrote ${b.frame_count} burst frames and ${frames} frames per veil layer`);
