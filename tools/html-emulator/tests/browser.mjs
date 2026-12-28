// Browser tests for the emulator pages, in headless Chrome. The script serves the repository itself.
//   node tests/browser.mjs             smoke, click-through, and visual comparison
//   node tests/browser.mjs --update    rewrite the visual references in tests/reference/
// CHROME_CHANNEL=chromium selects Chromium instead of Google Chrome.
//
// Smoke: every page and development option loads with no page error or failed request.
// Click-through: every button and switch on each page is pressed once, with no page error.
// Layout: at 1440 x 860 the panel fits without scrolling; at 390 x 844 (a phone) the quick actions show and the menu opens.
// Visual: recorded frames (the gif.mjs capture hooks) match tests/reference/ within a tolerance,
// at half size, as JPEG (the new frame is encoded the same way before comparing). On a mismatch the frame and the reference are written to tests/output/.
import { mkdirSync, readFileSync, writeFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright-core";
import { serve } from "../serve.mjs";

const HERE = fileURLToPath(new URL(".", import.meta.url));
const REFERENCES = join(HERE, "reference");
const OUTPUT = join(HERE, "output");
const UPDATE = process.argv.includes("--update");
/** Mean difference per channel (0 to 255), and the share of pixels allowed to differ by more than 24. */
const TOLERANCE = { mean: 1.5, over: 0.005 };

const SMOKE = ["", "spacelab/", "warp-drive/", "stargate/", "stargate/?activate", "stargate/?kawoosh"];
const CLICK_THROUGH = ["spacelab/", "warp-drive/", "stargate/"];
/** Page address, then the recorded frames: [variant, frame]. */
/** @type {[string, [string, number][]][]} */
const VISUAL = [
  ["stargate/?capture", [["active", 5], ["active@double,night", 12], ["closing", 6]]],
  ["stargate/?capture&activate", [["activating", 3], ["activating", 20], ["activating@double", 41]]],
  ["spacelab/?capture", [["bte-biter-egg-incubation", 4], ["bte-yumako-cultivation", 9]]],
  ["warp-drive/?capture", [["idle", 10], ["charging", 20], ["warp", 90]]]
];

const { server, base: root } = await serve(0);
const base = root.replace(/\/$/, "");
const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL ?? "chrome", headless: true });

/**
 * Opens a page and collects its problems.
 * @param {string} path
 * @param {{ width: number, height: number }} [viewport]
 */
async function open(path, viewport = { width: 1600, height: 1200 }) {
  const tab = await browser.newPage({ viewport });
  /** @type {string[]} */
  const problems = [];
  tab.on("pageerror", (error) => problems.push(error.message));
  tab.on("requestfailed", (request) => problems.push(`request failed: ${request.url()}`));
  tab.on("response", (response) => { if (response.status() >= 400 && !response.url().endsWith("favicon.ico")) problems.push(`${response.status()} ${response.url()}`); });
  await tab.goto(`${base}/${path}`);
  if (path && !path.startsWith("?")) {
    await tab.waitForFunction(() => window.previewReady === true || !document.getElementById("error")?.hidden, null, { timeout: 30000 })
      .catch(() => problems.push("never became ready"));
    const error = await tab.evaluate(() => document.getElementById("error")?.textContent ?? "");
    if (error) problems.push(error.split("\n")[0] ?? error);
  }
  return { tab, problems };
}

let failed = 0;
/** @param {string} name @param {string[]} problems */
function report(name, problems) {
  console.log(`${problems.length ? "FAIL" : "ok  "} ${name}${problems.map((p) => `\n     ${p}`).join("")}`);
  if (problems.length) failed++;
}

try {
  for (const path of SMOKE) {
    const { tab, problems } = await open(path);
    if (path === "stargate/?kawoosh") {
      // This shortcut draws the opening on the very first animation frame.
      await tab.waitForFunction(() => document.querySelector(".status")?.textContent?.includes("forming the veil"), null, { timeout: 4000 })
        .catch(() => problems.push("did not start at the first ripple"));
    } else if (path) await tab.waitForTimeout(800);
    if (path === "stargate/?activate") {
      // Both mist passes must share one download. The four short veil sheets have
      // their own baked opacity, so a preview over the active veil is not equivalent.
      const files = await tab.evaluate(() => performance.getEntriesByType("resource")
        .map(entry => new URL(entry.name).pathname).filter(file => /kawoosh.*\.(png|webp|json)$/.test(file)).sort());
      const expected = ["", "-cover-veil-back", "-cover-veil-front", "-glow-veil-back", "-glow-veil-front"]
        .map(suffix => `/stargate/graphics/entity/stargate/stargate-kawoosh${suffix}.png`).sort();
      if (files.join() !== expected.join()) problems.push(`expected the five game opening sheets, got ${files.join(", ")}`);
    }
    report(`smoke ${path || "index"}`, problems);
    await tab.close();
  }

  for (const path of CLICK_THROUGH) {
    const { tab, problems } = await open(path);
    const count = await tab.evaluate(async () => {
      const wait = () => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(() => done(undefined))));
      const controls = [...document.querySelectorAll(".panel button, .panel .switch input")];
      for (const control of controls) {
        if (control instanceof HTMLButtonElement && control.disabled) continue;
        /** @type {HTMLElement} */ (control).click();
        await wait();
      }
      return controls.length;
    });
    await tab.waitForTimeout(500);
    report(`click-through ${path} (${count} controls)`, problems);
    await tab.close();
  }

  // Layout: on a laptop screen the panel fits without scrolling; on a phone the quick actions show
  // below the view, the rest stays in the menu, and nothing scrolls sideways.
  for (const path of CLICK_THROUGH) {
    for (const [name, viewport] of /** @type {const} */ ([["laptop", { width: 1440, height: 860 }], ["phone", { width: 390, height: 844 }]])) {
      const { tab, problems } = await open(path, viewport);
      const layout = await tab.evaluate(() => {
        const panel = /** @type {HTMLElement} */ (document.querySelector(".panel"));
        const menu = /** @type {HTMLElement} */ (document.querySelector(".menu"));
        const shown = () => menu.getBoundingClientRect().height > 0;
        const closed = shown();
        /** @type {HTMLElement} */ (document.querySelector(".menu-button")).click();
        return { panelScroll: panel.scrollHeight - panel.clientHeight, sideways: document.documentElement.scrollWidth - innerWidth,
          quick: (document.querySelector(".quick")?.getBoundingClientRect().height ?? 0) > 0, closed, opened: shown() };
      });
      if (!layout.quick) problems.push("quick actions hidden");
      if (layout.sideways > 0) problems.push(`scrolls sideways by ${layout.sideways} px`);
      if (name === "laptop" && layout.panelScroll > 0) problems.push(`panel scrolls by ${layout.panelScroll} px`);
      if (name === "phone" && (layout.closed || !layout.opened)) problems.push("menu does not start closed and open on demand");
      report(`layout ${path} ${name}`, problems);
      await tab.close();
    }
  }

  mkdirSync(REFERENCES, { recursive: true });
  for (const [path, frames] of VISUAL) {
    const { tab, problems } = await open(path);
    for (const [variant, index] of frames) {
      const name = `${path.split("/")[0]}${path.includes("activate") ? "-activate" : ""}-${variant.replace(/[@,]/g, "-")}-${index}.jpg`;
      const reference = join(REFERENCES, name);
      const frame = await tab.evaluate(([v, i]) => {
        window.showFrame?.(String(v), Number(i));
        const view = /** @type {HTMLCanvasElement} */ (document.getElementById("view"));
        const half = document.createElement("canvas");
        half.width = Math.round(view.width / 2);
        half.height = Math.round(view.height / 2);
        const context = /** @type {CanvasRenderingContext2D} */ (half.getContext("2d"));
        context.imageSmoothingQuality = "high";
        context.drawImage(view, 0, 0, half.width, half.height);
        return half.toDataURL("image/jpeg", 0.9);
      }, [variant, index]);
      const jpeg = Buffer.from(frame.split(",")[1] ?? "", "base64");
      if (UPDATE || !existsSync(reference)) {
        writeFileSync(reference, jpeg);
        report(`visual ${name} (reference written)`, problems.splice(0));
        continue;
      }
      const diff = await tab.evaluate(async ([a, b]) => {
        /** @param {string} src @returns {Promise<HTMLImageElement>} */
        const load = (src) => new Promise((done) => { const image = new Image(); image.onload = () => done(image); image.src = src; });
        const [A, B] = await Promise.all([load(String(a)), load(String(b))]);
        if (A.width !== B.width || A.height !== B.height) return { size: `${A.width}x${A.height} vs ${B.width}x${B.height}`, mean: 255, over: 1 };
        /** @param {HTMLImageElement} image */
        const pixels = (image) => {
          const canvas = document.createElement("canvas");
          canvas.width = image.width; canvas.height = image.height;
          const context = /** @type {CanvasRenderingContext2D} */ (canvas.getContext("2d"));
          context.drawImage(image, 0, 0);
          return context.getImageData(0, 0, image.width, image.height).data;
        };
        const p = pixels(A), q = pixels(B);
        let sum = 0, over = 0;
        for (let i = 0; i < p.length; i += 4) {
          const e = (Math.abs((p[i] ?? 0) - (q[i] ?? 0)) + Math.abs((p[i + 1] ?? 0) - (q[i + 1] ?? 0)) + Math.abs((p[i + 2] ?? 0) - (q[i + 2] ?? 0))) / 3;
          sum += e;
          if (e > 24) over++;
        }
        const n = p.length / 4;
        return { size: "", mean: sum / n, over: over / n };
      }, [frame, `data:image/jpeg;base64,${readFileSync(reference).toString("base64")}`]);
      if (diff.size || diff.mean > TOLERANCE.mean || diff.over > TOLERANCE.over) {
        mkdirSync(OUTPUT, { recursive: true });
        writeFileSync(join(OUTPUT, name), jpeg);
        writeFileSync(join(OUTPUT, name.replace(".jpg", ".reference.jpg")), readFileSync(reference));
        problems.push(diff.size ? `size ${diff.size}` : `mean ${diff.mean.toFixed(2)}, ${(diff.over * 100).toFixed(2)}% of pixels differ; see tests/output/`);
      }
      report(`visual ${name} (mean ${diff.mean.toFixed(2)})`, problems.splice(0));
    }
    if (path === "stargate/?capture&activate") {
      // Changing the track layout isolates how much background the water transmits, even
      // through moving foam. The upper rails should stay hidden, and the extended column
      // should obscure more of the middle and lower track than the flat veil does.
      const errors = await tab.evaluate(() => {
        const view = /** @type {HTMLCanvasElement} */ (document.getElementById("view"));
        const copy = Object.assign(document.createElement("canvas"), { width: 600, height: 510 });
        const ctx = /** @type {CanvasRenderingContext2D} */ (copy.getContext("2d", { willReadFrequently: true }));
        /** @param {string} variant @param {number} f */
        function pixels(variant, f) {
          window.showFrame?.(variant, f);
          ctx.drawImage(view, -250, -291);
          return ctx.getImageData(0, 0, copy.width, copy.height).data;
        }
        /** @param {string} state @param {number} f */
        function contrast(state, f) {
          const a = pixels(`${state}@single`, f), b = pixels(`${state}@double`, f);
          return [70, 230, 390].map(y => {
            let sum = 0;
            for (let j = y; j < y + 50; j++) for (let x = 150; x < 450; x++) {
              const i = 4 * (j * copy.width + x);
              sum += Math.abs((a[i] ?? 0) - (b[i] ?? 0));
            }
            return sum / 15000;
          });
        }
        const errors = [];
        for (const f of [11, 20, 32, 38, 41, 43]) {
          const reference = contrast("active", f);
          contrast("activating", f).forEach((value, i) => {
            const settled = reference[i] ?? 0;
            const dense = f <= 32 && i > 0;
            const limit = i === 1 ? 0.42 : 0.65;
            const mismatch = dense ? value > settled * limit : Math.abs(value - settled) > 1;
            if (mismatch) errors.push(`frame ${f}, ${["upper", "middle", "lower"][i]} rail contrast ${value.toFixed(2)} vs ${settled.toFixed(2)} settled`);
          });
        }
        // Unlit: the lamps turn from yellow to cyan as the veil settles, as in the game.
        for (const layout of ["double,unlit", "double,night,unlit"]) for (const f of [45, 46, 47, 48]) {
          const a = pixels(`activating@${layout}`, f), b = pixels(`active@${layout}`, f % 48);
          // The game's covers switch from 32 to 64 px per tile. This costs 0.15 levels
          // on frames 45 to 47. A one-frame wave error costs over 8. Frame 48 is exact.
          let sum = 0;
          for (let i = 0; i < a.length; i++) if (i % 4 !== 3) sum += Math.abs((a[i] ?? 0) - (b[i] ?? 0));
          const mean = sum / (copy.width * copy.height * 3);
          if (mean > (f === 48 ? 0 : 0.25)) errors.push(`frame ${f} (${layout}) differs from the open veil by ${mean.toFixed(3)} levels`);
        }
        return errors;
      });
      report("Stargate rail transparency and handover", errors);
    }
    await tab.close();
  }
} finally {
  await browser.close();
  server.close();
}
process.exit(failed ? 1 : 0);
