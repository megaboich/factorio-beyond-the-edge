// Records README GIFs from a rendered preview: one full animation cycle per variant (the longest
// span among that variant's own layers), on the preview's real space platform floor, cropped to
// the building, its shadow, and its overlays.
//
//   node render.mjs growth-facility           (the preview must exist first)
//   node gif.mjs growth-facility --out=../../spacelab/docs
//   node gif.mjs stargate --showcase=blender --variants=active --step=1 --scale=0.4 --palette=full --out=../../stargate/docs
//     --showcase records tools/html-emulator/<name>/ instead, with ?out=<value>; its --server must be
//     rooted at the repository, not at tools/sprites. --showcase=mod shows the exported sheets.
//     [--scale=0.5] (of the high-resolution sprite size) [--step=2] (building frames per GIF
//     frame; the GIF still plays at game speed) [--variants=a,b]
//     [--area=left,top,right,bottom] (in tiles from the building's center, instead of everything
//     that is drawn)
//     [--still=N] (write only frame N, as <out>/<name>-<variant>.png in full color; with --scale=1
//     it has the sprites' own resolution)
//     [--palette=full] (choose the colors from the whole picture, not only its moving parts, for a
//     building whose still parts have colors of their own) [--palette=vivid] (also keep small vivid
//     parts, lib/vivid-palette.js)
//
// Writes <out>/<name>-<variant>.gif. Needs ffmpeg (palette and encoding) and gifsicle
// (optimisation) on PATH.
import { chromium } from "playwright-core";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { vividPalette } from "./lib/vivid-palette.js";

const HERE = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const opt = Object.fromEntries(args.filter((a) => a.startsWith("--")).map((a) => {
  const [key, value = "true"] = a.slice(2).split("=");
  return [key, value];
}));
const name = args.find((a) => !a.startsWith("--"));
if (!name || !opt.out) {
  console.error("usage: node gif.mjs <model> --out=<dir> [--scale=0.5] [--step=2] [--variants=a,b] [--server=<url>]");
  process.exit(2);
}
const out = resolve(opt.out);
const scale = Number(opt.scale ?? 0.5);
const step = Number(opt.step ?? 2);
const palette = opt.palette === "full" ? "max_colors=256:stats_mode=full" : "max_colors=192:stats_mode=diff";

// The preview loads its sheets over file://, which Chrome treats as cross-origin and would refuse to
// export from a canvas without this flag. Recent Chrome builds no longer honour it, and the preview
// never becomes ready; `--server=http://127.0.0.1:8765` loads it from a static server rooted at
// tools/sprites instead (python3 -m http.server 8765 --bind 127.0.0.1).
const browser = await chromium.launch({ channel: opt.channel ?? "chrome", headless: true, args: ["--allow-file-access-from-files"] });
const work = mkdtempSync(join(tmpdir(), "bte-gif-"));
try {
  const page = await browser.newPage({ viewport: { width: 2400, height: 1400 } });
  const url = opt.showcase
    ? `${opt.server ? `${opt.server.replace(/\/$/, "")}/tools/html-emulator/${name}/index.html` : pathToFileURL(join(HERE, "..", "html-emulator", name, "index.html")).href}?${opt.showcase === "mod" ? "" : `out=${encodeURIComponent(opt.showcase)}&`}capture`
    : opt.server
      ? `${opt.server.replace(/\/$/, "")}/out/${name}-preview.html?frame=0`
      : `${pathToFileURL(join(HERE, "out", `${name}-preview.html`)).href}?frame=0`;
  await page.goto(url);
  await page.waitForFunction(() => window.previewReady === true, null, { timeout: 60000 });
  const area = opt.area?.split(",").map(Number) ?? null;
  const { variants, fps, periods, rect } = await page.evaluate((area) => {
    const meta = window.SPRITE_META;
    const { W, H, TILE, periods } = window.previewInfo;
    const found = (rect) => ({ variants: meta.variants ?? [], fps: window.previewInfo.fps ?? meta.fps ?? 12, periods, rect });
    if (area) return found([W / 2 + area[0] * TILE, H / 2 + area[1] * TILE, (area[2] - area[0]) * TILE, (area[3] - area[1]) * TILE]);
    // The building, its shadow, and every overlay, plus a small margin of floor.
    let x0 = W, y0 = H, x1 = 0, y1 = 0;
    for (const s of Object.values(meta.sheets)) {
      const cx = W / 2 + s.shift[0] * TILE;
      const cy = H / 2 + s.shift[1] * TILE;
      x0 = Math.min(x0, cx - s.width / 2);
      x1 = Math.max(x1, cx + s.width / 2);
      y0 = Math.min(y0, cy - s.height / 2);
      y1 = Math.max(y1, cy + s.height / 2);
    }
    const margin = 12;
    x0 = Math.max(0, Math.floor(x0 - margin));
    y0 = Math.max(0, Math.floor(y0 - margin));
    x1 = Math.min(W, Math.ceil(x1 + margin));
    y1 = Math.min(H, Math.ceil(y1 + margin));
    return found([x0, y0, x1 - x0, y1 - y0]);
  }, area);
  const chosen = opt.variants ? opt.variants.split(",") : opt.showcase ? Object.keys(periods) : variants;
  mkdirSync(out, { recursive: true });

  for (const variant of chosen) {
    const frames = join(work, variant);
    mkdirSync(frames, { recursive: true });
    const count = Math.ceil(periods[variant] / step);
    const still = opt.still === undefined ? null : Number(opt.still);
    for (let i = still ?? 0; i < (still === null ? count : still + 1); i++) {
      const dataURL = await page.evaluate(([v, f, [x, y, w, h], s, vivid]) => {
        window.showFrame(v, f);
        const panel = document.getElementById("panel-0") ?? document.getElementById("view");
        const canvas = document.createElement("canvas");
        canvas.width = Math.round(w * s);
        canvas.height = Math.round(h * s);
        const ctx = canvas.getContext("2d");
        ctx.imageSmoothingQuality = "high";
        ctx.drawImage(panel, x, y, w, h, 0, 0, canvas.width, canvas.height);
        if (vivid) {
          if (f === 0) window.colorBins = new Map();
          const { data } = ctx.getImageData(0, 0, canvas.width, canvas.height);
          for (let p = 0; p < data.length; p += 4) {
            const key = (data[p] >> 2) << 12 | (data[p + 1] >> 2) << 6 | data[p + 2] >> 2;
            let bin = window.colorBins.get(key);
            if (!bin) window.colorBins.set(key, bin = [0, 0, 0, 0]);
            for (let c = 0; c < 3; c++) bin[c] += data[p + c];
            bin[3]++;
          }
        }
        return canvas.toDataURL("image/png");
      }, [variant, i * step, rect, scale, opt.palette === "vivid" && still === null]);
      writeFileSync(still === null ? join(frames, `f${String(i).padStart(4, "0")}.png`) : join(out, `${name}-${variant}.png`), Buffer.from(dataURL.split(",")[1], "base64"));
    }
    if (still !== null) continue;
    const gif = join(out, `${name}-${variant}.gif`);
    // One shared palette per GIF; only changed rectangles are re-encoded between frames.
    const input = ["-v", "error", "-y", "-framerate", `${fps}/${step}`, "-i", join(frames, "f%04d.png")];
    if (opt.palette === "vivid") {
      const colors = vividPalette(await page.evaluate(() => [...window.colorBins.values()]));
      execFileSync("ffmpeg", [...input, "-f", "rawvideo", "-pixel_format", "rgba", "-video_size", "16x16", "-i", "pipe:0",
        "-lavfi", "[0][1]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle", "-loop", "0", gif], { input: colors });
    } else {
      execFileSync("ffmpeg", [...input,
        "-vf", `split[a][b];[a]palettegen=${palette}[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle`,
        "-loop", "0", gif]);
    }
    execFileSync("gifsicle", ["-b", "-O3", opt.palette === "vivid" ? "--lossy=10" : "--lossy=30", gif]);
    console.log(`${gif}: ${count} frames, ${(statSync(gif).size / 1e6).toFixed(1)} MB`);
  }
} finally {
  await browser.close();
  rmSync(work, { recursive: true, force: true });
}
