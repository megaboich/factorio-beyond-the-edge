// The page shell: lays out the view and the control panel, owns the Pixi renderer, the game clock,
// zoom, playback speed, and volume, and runs the frame loop. Each page supplies a `PageSpec`: every
// frame the shell advances the page's model (`update`), then draws it (`draw`).
/** @import { Bounds, Clock, PageSpec } from "./types.ts" */
import { Container, autoDetectRenderer } from "pixi.js";
import { downloads, params, textures } from "./assets.js";
import { Painter } from "./painter.js";
import { Panel } from "./ui.js";

/**
 * Factorio draws 32 px per tile at zoom 1, and a player can zoom in to zoom 3. 100% on the Zoom
 * slider is that closest view: 96 px per tile, in the same pixels the game counts. On macOS those
 * are points (CSS pixels), not physical pixels: on a 2x display the game window measured
 * 1824 x 1002 points and the game reported display_resolution 1824 x 1002 (a graphics probe,
 * docs/dev/testing-and-probes.md). The canvas still renders at the display's full resolution.
 */
export const PIXELS_PER_TILE_AT_100 = 96;
/** Recordings use the sheets' own resolution. */
export const CAPTURE_PIXELS_PER_TILE = 64;
const ZOOM_DEFAULT = 0.4;

/**
 * @param {string} tag
 * @param {Record<string, string>} [attributes]
 * @param {(Node | string)[]} [children]
 */
function h(tag, attributes = {}, children = []) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  node.append(...children);
  return node;
}

/** @param {Bounds} b */
const widthOf = (b) => b.right - b.left;
/** @param {Bounds} b */
const heightOf = (b) => b.bottom - b.top;

/**
 * Zooms with two fingers on a touch screen, and with a trackpad pinch (a wheel event with Ctrl).
 * The view keeps the point between the fingers in place, like the game's zoom keeps the cursor.
 * @param {HTMLElement} view the scrolling element around the canvas
 * @param {() => number} get
 * @param {(zoom: number) => void} set
 */
function pinchZoom(view, get, set) {
  /** Scales the zoom by `factor`, keeping the point at (x, y) in the window under the same spot. */
  const scale = (/** @type {number} */ factor, /** @type {number} */ x, /** @type {number} */ y) => {
    const before = get();
    set(before * factor);
    const ratio = get() / before;
    const box = view.getBoundingClientRect();
    const px = x - box.left, py = y - box.top;
    view.scrollLeft = (view.scrollLeft + px) * ratio - px;
    view.scrollTop = (view.scrollTop + py) * ratio - py;
  };
  /** @type {{ distance: number } | null} */
  let pinch = null;
  /** @param {TouchList} t */
  const measure = (t) => {
    const a = /** @type {Touch} */ (t[0]), b = /** @type {Touch} */ (t[1]);
    return { distance: Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY), x: (a.clientX + b.clientX) / 2, y: (a.clientY + b.clientY) / 2 };
  };
  view.addEventListener("touchstart", (event) => {
    if (event.touches.length === 2) pinch = { distance: measure(event.touches).distance };
  }, { passive: true });
  view.addEventListener("touchmove", (event) => {
    if (!pinch || event.touches.length !== 2) return;
    event.preventDefault();
    const now = measure(event.touches);
    if (now.distance > 0 && pinch.distance > 0) scale(now.distance / pinch.distance, now.x, now.y);
    pinch.distance = now.distance;
  }, { passive: false });
  view.addEventListener("touchend", (event) => { if (event.touches.length < 2) pinch = null; });
  view.addEventListener("wheel", (event) => {
    if (!event.ctrlKey) return;
    event.preventDefault();
    scale(Math.exp(-event.deltaY / 100), event.clientX, event.clientY);
  }, { passive: false });
}

/**
 * Builds the page and runs it.
 * @param {PageSpec} spec
 */
export async function startEmulator(spec) {
  const capture = params.has("capture");
  document.title = `${spec.title} emulator`;
  const canvas = /** @type {HTMLCanvasElement} */ (h("canvas", { id: "view" }));
  const status = h("div", { class: "status", "aria-live": "polite" });
  const controls = h("div", { class: "controls" });
  const footer = h("div", { class: "controls footer" });
  const quick = h("div", { class: "quick" });
  const menu = h("div", { class: "menu", id: "bte_menu" }, [controls, footer]);
  const menuButton = h("button", { type: "button", class: "menu-button", "aria-label": "Settings", "aria-controls": "bte_menu", "aria-expanded": "false" });
  const app = h("div", { class: "app" });
  /** @param {boolean} open */
  const setMenu = (open) => {
    app.classList.toggle("menu-open", open);
    menuButton.setAttribute("aria-expanded", String(open));
  };
  menuButton.onclick = () => setMenu(!app.classList.contains("menu-open"));
  addEventListener("keydown", (event) => { if (event.key === "Escape") setMenu(false); });
  const error = h("pre", { id: "error", hidden: "" });
  const view = h("main", { class: "stage" }, [h("div", { class: "frame" }, [canvas, status]), error]);
  app.append(
    view,
    h("aside", { class: "panel" }, [
      h("header", {}, [h("div", {}, [h("a", { href: "../", class: "back" }, ["All emulators"]), h("h1", {}, [spec.title])]), menuButton]),
      quick,
      menu
    ])
  );
  document.body.append(app);

  try {
    const renderer = await autoDetectRenderer({
      canvas, preference: "webgl", width: 1, height: 1, resolution: 1,
      antialias: true, backgroundAlpha: 0,
      // Recordings copy the canvas after `showFrame` returns; WebGL would otherwise clear it.
      preserveDrawingBuffer: capture
    });
    const stage = new Container();
    const painter = new Painter(renderer, stage);
    const showLoading = () => {
      const left = downloads.requested - downloads.finished;
      status.textContent = left > 0 ? `Loading… ${downloads.finished} of ${downloads.requested} files` : "Loading…";
    };
    downloads.onChange = showLoading;
    showLoading();
    await spec.load();
    downloads.onChange = null;
    painter.warm(textures);

    const panel = new Panel(controls, quick);
    spec.controls(panel);

    const zoomKey = `bte-emulator-zoom-2:${spec.title}`;
    // Without a saved zoom, a small window starts zoomed out until the whole view fits it.
    const fitZoom = Math.floor(Math.min((view.clientWidth - 16) / widthOf(spec.bounds), (view.clientHeight - 48) / heightOf(spec.bounds))
      / PIXELS_PER_TILE_AT_100 * 20) / 20;
    /** @type {Clock & { paused: boolean }} */
    const clock = { time: 0, dt: 0, paused: false };
    const playback = new Panel(footer).section("View and playback");
    const zoom = playback.slider({
      label: "Zoom", min: 0.1, max: 2, step: 0.01, title: "100% is the game's closest zoom.",
      value: Number(localStorage.getItem(zoomKey) ?? Math.max(0.1, Math.min(ZOOM_DEFAULT, fitZoom))),
      format: (v) => `${Math.round(v * 100)}%`, onChange: (v) => localStorage.setItem(zoomKey, String(v))
    });
    const speed = playback.slider({ label: "Speed", min: 0.1, max: 2, step: 0.05, value: 1, format: (v) => `${v.toFixed(2)}×` });
    /** @param {number} value */
    const setZoom = (value) => {
      zoom.value = Math.min(2, Math.max(0.1, Math.round(value * 100) / 100));
      localStorage.setItem(zoomKey, String(zoom.value));
      // Resize now, not on the next frame, so a pinch can scroll the larger canvas straight away.
      layout();
    };
    const { pause } = panel.quick().icons({
      zoomOut: { icon: "zoomOut", label: "Zoom out", onClick: () => setZoom(zoom.value / 1.25) },
      zoomIn: { icon: "zoomIn", label: "Zoom in", onClick: () => setZoom(zoom.value * 1.25) },
      pause: { icon: "pause", label: "Pause (Space)", onClick: () => togglePause() }
    });
    pinchZoom(view, () => zoom.value, setZoom);
    const togglePause = () => {
      clock.paused = !clock.paused;
      pause.set(clock.paused ? "play" : "pause", clock.paused ? "Resume (Space)" : "Pause (Space)");
      pause.setActive(clock.paused);
    };
    addEventListener("keydown", (event) => {
      if (event.code !== "Space" || event.target instanceof HTMLInputElement) return;
      event.preventDefault();
      togglePause();
    });
    const sounds = spec.sounds;
    if (sounds) {
      sounds.load();
      playback.slider({
        label: "Volume", min: 0, max: 1, step: 0.05, value: sounds.volume,
        format: (v) => v === 0 ? "Muted" : `${Math.round(v * 100)}%`, onChange: (v) => { sounds.volume = v; }
      });
      const hint = playback.note("Click anywhere on the page to start sound.");
      const showHint = () => { hint.hidden = sounds.unlocked; };
      sounds.onChange(showHint);
      showHint();
    }
    const fps = h("div", { class: "fps", "aria-hidden": "true" });
    document.body.append(fps);

    /** Resizes the canvas to the page's bounds at the current zoom; returns pixels per tile. */
    const layout = () => {
      const ratio = capture ? 1 : devicePixelRatio;
      // Device pixels per tile: the game's CSS-pixel size times the display's pixel ratio.
      const perTile = capture ? CAPTURE_PIXELS_PER_TILE : PIXELS_PER_TILE_AT_100 * zoom.value * ratio;
      const width = Math.round(widthOf(spec.bounds) * perTile), height = Math.round(heightOf(spec.bounds) * perTile);
      if (renderer.width !== width || renderer.height !== height) {
        renderer.resize(width, height);
        canvas.style.width = `${width / ratio}px`;
        canvas.style.height = `${height / ratio}px`;
      }
      return perTile;
    };

    let shownStatus = "";
    const draw = () => {
      painter.begin(spec.bounds, layout());
      spec.draw(painter, clock);
      painter.end();
      renderer.render(stage);
      const text = spec.status();
      if (text !== shownStatus) status.textContent = shownStatus = text;
    };

    spec.start?.();
    const hooks = capture ? spec.capture?.() : undefined;
    if (hooks) {
      layout();
      window.previewInfo = { W: renderer.width, H: renderer.height, TILE: CAPTURE_PIXELS_PER_TILE, periods: hooks.periods, fps: hooks.fps };
      window.SPRITE_META = hooks.meta;
      window.showFrame = (variant, index) => {
        clock.time = hooks.show(variant, index);
        clock.dt = 0;
        spec.update(clock);
        draw();
      };
      for (const [name, helper] of Object.entries(hooks.extras ?? {})) {
        Object.assign(window, { [name]: (/** @type {number[]} */ ...args) => {
          painter.begin(spec.bounds, layout());
          helper(painter, ...args);
          painter.end();
          renderer.render(stage);
        } });
      }
    } else {
      let last = performance.now(), frames = 0, fpsSince = last;
      /** @param {number} ms */
      const loop = (ms) => {
        // The first animation timestamp can predate texture warm-up. Keep the clock at
        // zero until the display catches up, or ?kawoosh starts on a negative frame.
        const now = Math.max(last, ms);
        const real = Math.min(0.1, (now - last) / 1000);
        last = now;
        clock.dt = clock.paused ? 0 : real * speed.value;
        clock.time += clock.dt;
        sounds?.follow({ paused: clock.paused, rate: speed.value });
        spec.update(clock);
        draw();
        frames++;
        if (ms - fpsSince >= 500) {
          fps.textContent = `FPS: ${Math.round(frames * 1000 / (ms - fpsSince))}`;
          frames = 0;
          fpsSince = ms;
        }
        requestAnimationFrame(loop);
      };
      requestAnimationFrame(loop);
    }
    window.previewReady = true;
  } catch (cause) {
    const message = cause instanceof Error ? cause.message : String(cause);
    error.hidden = false;
    error.textContent = params.get("out") && spec.renderCommand
      ? `${message}\n\nRender first, from tools/sprites/:\n  ${spec.renderCommand} --out=out/${params.get("out")}`
      : `${message}\n\nServe the repository root over HTTP, from the repository:\n  python3 -m http.server 8791 --bind 127.0.0.1\nthen open http://127.0.0.1:8791/tools/html-emulator/`;
    console.error(cause);
  }
}
