// Shared helpers for the mod emulators. Each page is a plain script, so this file sets one global,
// `Emulator`, instead of using modules (modules would also work over HTTP, but this keeps file
// order obvious). Paths are relative to a mod page, tools/html-emulator/<mod>/index.html.
(function () {
  const params = new URLSearchParams(location.search);
  const REPO = "../../../";

  const loadImage = (src) => new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error(`missing ${src}`));
    img.src = src;
  });

  const loadScript = (src) => new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = src; s.onload = resolve; s.onerror = () => reject(new Error(`missing ${src}`));
    document.head.append(s);
  });

  // A generated sheet's .lua, as render.mjs exports it and the game loads it with util.sprite_load:
  // `return { width = 296, height = 218, shift = {0, -0.4375}, line_length = 8, }`.
  async function luaSheet(path) {
    const response = await fetch(`${path}.lua`, { cache: "no-cache" });
    if (!response.ok) throw new Error(`missing ${path}.lua`);
    const text = await response.text();
    const number = (key) => {
      const match = text.match(new RegExp(`\\b${key}\\s*=\\s*([-\\d.]+)`));
      return match ? +match[1] : undefined;
    };
    const shift = text.match(/shift\s*=\s*\{\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\}/);
    return { width: number("width"), height: number("height"), line_length: number("line_length") ?? 1,
      shift: shift ? [+shift[1], +shift[2]] : [0, 0] };
  }

  /**
   * Load one model's sheets. By default from the mod (`prefix`, such as "stargate/graphics/entity/
   * stargate/stargate", plus "-<layer>.png" and ".lua"), exactly as the game loads them. With
   * ?out=<dir>, from render.mjs output in tools/sprites/out/<dir> (?out=. for out/ itself) instead,
   * keyed by the model name. `frames` gives animated layers' frame counts as the prototypes set them.
   * With `fallback`, a model missing from the ?out= directory loads from the mod instead.
   * Returns { meta: { sheets: { layer: {width, height, shift, line_length, frame_count} } }, images }.
   */
  async function loadModel({ model, prefix, layers, frames = {}, fallback = false }) {
    const out = params.get("out");
    const images = {};
    if (out) {
      const dir = `${REPO}tools/sprites/${out === "." ? "out" : `out/${out}`}`;
      try {
        await loadScript(`${dir}/${model}.meta.js?${Date.now()}`);
      } catch (error) {
        if (!fallback) throw error;
        return gameModel({ model, prefix, layers, frames });
      }
      const meta = window.SPRITE_META;
      for (const layer of Object.keys(meta.sheets)) images[layer] = await loadImage(`${dir}/${model}-${layer}.png?${Date.now()}`);
      return { meta, images };
    }
    return gameModel({ model, prefix, layers, frames });
  }

  async function gameModel({ model, prefix, layers, frames }) {
    const images = {};
    const meta = { name: model, fps: 15, sheets: {} };
    for (const layer of layers) {
      const path = `${REPO}${prefix}-${layer}`;
      meta.sheets[layer] = { ...(await luaSheet(path)), frame_count: frames[layer] ?? 1 };
      images[layer] = await loadImage(`${path}.png?${Date.now()}`);
    }
    return { meta, images };
  }

  // The mod's sounds, or ?sounds=<dir> (relative to the page) to audition others under the same names.
  function soundPlayer(modAudioDir, enabled) {
    const dir = params.get("sounds") ?? `${REPO}${modAudioDir}`;
    return (file, volume = 1) => {
      if (!enabled()) return null;
      const audio = new Audio(`${dir}/${file}`);
      audio.volume = Math.max(0, Math.min(1, volume));
      audio.play().catch(() => {});
      return audio;
    };
  }

  // Space platform floor: the 2x2 space-platform tile (16 variations of 128 px, one per 2 tiles), a
  // half-size copy in common/platform.webp.
  let platform = null;
  const platformReady = loadImage("../common/platform.webp").then((img) => (platform = img)).catch(() => null);

  // Ground: Nauvis grass-1 (16 variations of 128 px, drawn at one tile per 64 px of 256 px), a
  // half-size copy in common/ground.webp. `px`, `py` map tiles to canvas pixels; `zoom` is canvas px
  // per 64 px tile.
  let ground = null;
  const groundReady = loadImage("../common/ground.webp").then((img) => (ground = img)).catch(() => null);
  // `kind` is true or "grass", "platform", or false for a plain dark floor.
  function drawGround(ctx, W, H, originX, originY, zoom, kind = true) {
    if (kind === "platform" && platform) {
      const size = 128 * zoom;
      let seed = 11;
      const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
      const ox = ((originX % size) + size) % size - size, oy = ((originY % size) + size) % size - size;
      for (let y = oy; y < H; y += size) for (let x = ox; x < W; x += size)
        ctx.drawImage(platform, Math.floor(rnd() * 16) * 64, 0, 64, 64, x, y, size + 1, size + 1);
      return;
    }
    if (!kind || kind === "platform" || !ground) {
      ctx.fillStyle = "#2b2c2e";
      ctx.fillRect(0, 0, W, H);
      return;
    }
    const size = 256 * zoom, count = 16;
    let seed = 7;
    const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    const ox = ((originX % size) + size) % size - size, oy = ((originY % size) + size) % size - size;
    for (let y = oy; y < H; y += size) for (let x = ox; x < W; x += size)
      ctx.drawImage(ground, Math.floor(rnd() * count) * 128, 0, 128, 128, x, y, size + 1, size + 1);
  }

  window.Emulator = { params, REPO, loadImage, loadScript, luaSheet, loadModel, soundPlayer, groundReady, platformReady, drawGround };
})();
