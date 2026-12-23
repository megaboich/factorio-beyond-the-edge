// Makes the Warp Drive's icons and the Growth Facility's technology icon from their rendered sprites, so
// they show the same building:
//   node tools/sprites/building-icons.mjs
// Run from the repository root after exporting both models. It reads the sheets from the mods, stacks
// them as the game does in a working state, fits the picture to the icon, and brightens it as vanilla
// icons are. The Growth Facility's item icon is a simplified model instead (growth-facility-icon.js):
// nineteen tanks turn to noise at 32 px. Draws in headless Chrome through playwright-core
// (tools/html-emulator's dependency; CHROME_CHANNEL=chromium for Chromium).
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(fileURLToPath(new URL(".", import.meta.url)), "../..");
const { chromium } = createRequire(join(ROOT, "tools/html-emulator/package.json"))("playwright-core");
const TECHNOLOGY = { sizes: [256], brightness: 1.22 }, ITEM = { sizes: [64, 32, 16, 8], brightness: 1.4 };
const PENTAPOD_FLUID = [0.54, 0.77, 0.45]; // recipe_channels in spacelab/prototypes/entities.lua

/** Back to front: the sheet, its frame, and for lights (`gain`) their strength. `half` sheets are drawn at scale 1. */
const BUILDINGS = [
  {
    prefix: "warp-drive/graphics/entity/warp-drive/warp-drive",
    layers: [{ name: "main" }, { name: "interior", frame: 3 }, { name: "glow-warp", frame: 4, gain: 1.3 }, { name: "lamps", gain: 1 }],
    icons: [{ file: "warp-drive/graphics/technology/warp-drive.png", ...TECHNOLOGY }, { file: "warp-drive/graphics/icons/warp-drive.png", ...ITEM }]
  },
  {
    prefix: "spacelab/graphics/entity/growth-facility/growth-facility",
    layers: [{ name: "main" }, { name: "fluid", frame: 3, tint: PENTAPOD_FLUID }, { name: "glow-vat", tint: PENTAPOD_FLUID, gain: 1.3 },
      { name: "specimens-pentapod-egg", frame: 9 }, { name: "glow-lights", gain: 1 }],
    icons: [{ file: "spacelab/graphics/technology/growth-facility.png", ...TECHNOLOGY }]
  }
];

const sheet = (prefix, layer) => {
  const lua = readFileSync(join(ROOT, `${prefix}-${layer.name}.lua`), "utf8");
  const number = (key) => Number(lua.match(new RegExp(`\\b${key} = (\\d+)`))[1]);
  return {
    ...layer, width: number("width"), height: number("height"), columns: number("line_length"),
    shift: lua.match(/shift = \{([^}]+)\}/)[1].split(",").map(Number),
    url: `data:image/png;base64,${readFileSync(join(ROOT, `${prefix}-${layer.name}.png`)).toString("base64")}`
  };
};

const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL ?? "chrome", headless: true });
try {
  const page = await browser.newPage();
  for (const { prefix, layers, icons } of BUILDINGS) {
    const urls = await page.evaluate(async ({ layers, icons }) => {
      const SIZE = 1024, TILE = 64;
      const canvas = (width, height = width) => Object.assign(document.createElement("canvas"), { width, height });
      const view = canvas(SIZE), g = view.getContext("2d", { willReadFrequently: true });
      for (const { url, width, height, columns, shift, frame = 0, tint, gain } of layers) {
        const image = new Image();
        image.src = url;
        await image.decode();
        const cell = canvas(width, height), c = cell.getContext("2d");
        c.drawImage(image, -(frame % columns) * width, -Math.floor(frame / columns) * height);
        const x = Math.round(SIZE / 2 + shift[0] * TILE - width / 2), y = Math.round(SIZE / 2 + shift[1] * TILE - height / 2);
        const own = c.getImageData(0, 0, width, height).data, under = g.getImageData(x, y, width, height), d = under.data;
        for (let i = 0; i < d.length; i += 4) {
          const a = own[i + 3] / 255;
          for (let k = 0; k < 3; k++) {
            const color = own[i + k] * (tint?.[k] ?? 1);
            // Lights add to the picture; everything else covers it. Light past the outline is left out.
            if (gain) d[i + k] = Math.min(255, d[i + k] + color * a * gain);
            else d[i + k] = (color * a + d[i + k] * (d[i + 3] / 255) * (1 - a)) / Math.max(1e-6, a + (d[i + 3] / 255) * (1 - a));
          }
          if (!gain) d[i + 3] = 255 * (a + (d[i + 3] / 255) * (1 - a));
        }
        g.putImageData(under, x, y);
      }
      // Crop to the building, in a square that keeps it on the bottom edge.
      const data = g.getImageData(0, 0, SIZE, SIZE).data;
      let x0 = SIZE, y0 = SIZE, x1 = 0, y1 = 0;
      for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) if (data[4 * (y * SIZE + x) + 3] > 40) {
        x0 = Math.min(x0, x); x1 = Math.max(x1, x + 1); y0 = Math.min(y0, y); y1 = Math.max(y1, y + 1);
      }
      const side = Math.max(x1 - x0, y1 - y0), left = Math.round((x0 + x1 - side) / 2), top = y1 - side;
      return icons.map(({ sizes, brightness }) => {
        // Each mipmap beside the last, as Factorio reads them, halved step by step for clean filtering.
        const strip = canvas(sizes.reduce((sum, size) => sum + size, 0), sizes[0]), s = strip.getContext("2d");
        let at = 0;
        for (const size of sizes) {
          let from = canvas(side);
          from.getContext("2d").drawImage(view, left, top, side, side, 0, 0, side, side);
          while (from.width > size) {
            const next = canvas(Math.max(size, Math.ceil(from.width / 2))), n = next.getContext("2d");
            n.imageSmoothingQuality = "high";
            n.drawImage(from, 0, 0, next.width, next.width);
            from = next;
          }
          s.filter = `brightness(${brightness}) saturate(1.15) contrast(1.06)`;
          s.drawImage(from, at, 0);
          at += size;
        }
        return strip.toDataURL("image/png");
      });
    }, { layers: layers.map((layer) => sheet(prefix, layer)), icons });
    icons.forEach(({ file }, k) => {
      writeFileSync(join(ROOT, file), Buffer.from(urls[k].split(",")[1], "base64"));
      console.log(`wrote ${file}`);
    });
  }
} finally {
  await browser.close();
}
