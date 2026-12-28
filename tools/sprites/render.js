// Renders a models/<name>.js building into Factorio sprite sheets inside the browser.
//
// Projection: an orthographic camera looks down from the south at `elevation` degrees (60 by
// default), and the image is stretched vertically so the ground plane keeps exactly TILE pixels
// per tile on both axes. That keeps a building's footprint aligned with Factorio's square tile
// grid, while vertical parts rise by cot(elevation) tiles per tile of height (0.58 at 60°).
//
// Transparency: lit layers are rendered once over black and once over white. Over black a pixel
// is a·c, over white a·c + (1 − a), so their difference gives the alpha and the black render
// gives the colour. This keeps glass, antialiased edges, and soft shadows exact.
//
// Layers, matching how vanilla Space Age buildings are drawn:
// - main: the lit building, every frame.
// - mask-<name>: meshes whose material has `userData.mask = name`, lit and cut out by everything
//   in front of them. Rendered near-neutral so the game can tint them per recipe.
// - glow-<name>: meshes whose material has `userData.glow = {layer: name, color?, scale?}`, as
//   flat emitted light for `blend_mode = "additive"` and `draw_as_glow`. Stored with alpha equal to
//   the brightest channel, so dark pixels are transparent and Factorio crops them away; after
//   Factorio premultiplies on load, each pixel adds exactly the rendered light.
// - extra layers from the model's `layers`: {name, tag (or tags), variant, frames, span, preview}.
//   Each renders meshes whose material's `userData.tag` is one of its tags, cut out by every
//   opaque mesh in front of them, with `setVariant(root, variant)` active, over `span` animation
//   loops in `frames` frames, so a layer can animate slower than the building. Every other layer
//   is rendered with `setVariant(root, null)`. `preview` is passed through to the preview page, and
//   `mute` (0–1) reduces the layer's saturation and contrast by that fraction; a material's
//   `userData.mute` overrides it for that part. Parts with different amounts are rendered in
//   separate passes (the others hiding them by depth only), muted, and composited. `blur` (pixels
//   of the sheet), `alpha` (opacity factor), and `shade` (brightness factor) then soften the
//   result, for contents seen through a glowing liquid. `finish(image, frame, tile)` may adjust
//   the combined image in projected coordinates before cropping and downsampling.
//   Meshes whose material has `userData.cutsLayers` hide these layers wherever they are drawn,
//   regardless of depth, for parts such as lids that tagged contents must never overlap.
//   Transparent meshes normally hide nothing in these layers; `userData.occludesLayers` makes one
//   hide them by depth like an opaque part (not glow layers), for thick glass such as conduits.
//   With `glow: true` the layer instead captures the tagged meshes' emitted light like a glow-*
//   layer (emissive colour, intensity, and emissive and alpha maps), for an additive overlay;
//   `unoccluded: true` draws it whole, hidden by nothing, for light a script draws over everything.
//   With `webgl: true` the layer is always rendered by WebGL, also under --blender, for unlit
//   parts that Blender would only reproduce.
//   With `shadowOf: "main"` the layer also carries the shadow its parts cast on that layer: the
//   whole model is rendered lit with the layer's variant, and wherever it is at least 5 % darker
//   than the base layer from the same run (so with the same noise), a black pixel of that much
//   opacity is stored under the tagged parts. The game draws the layer over the base, once or several times.
//   `shadowOn: "<userData flag>"` keeps the shadow only on meshes with that flag, such as a floor,
//   so a copy drawn elsewhere does not carry the darkening of walls it is no longer next to.
// - `grade`: a finish for the lit sheets it names, after everything above: stronger detail and deeper
//   shadows, sparing the meshes flagged `userData.floor` (see grade()).
// options.only (render.mjs --only=a,b): render just `main` and these extra layers, for refreshing
// one layer without rewriting the others.
// - shadow: the sun shadow alone, from frame 0, for `draw_as_shadow`, with the model's
//   `shadowVariant` (default none) active. `externalShadow` removes pixels inside the main
//   silhouette for a ground-layer building that would otherwise receive its own cast shadow.
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { createBlenderBridge } from "./blender.js";

// Factorio draws high-resolution sprites at `scale = 0.5`, which is 64 image pixels per tile.
const TILE = 64;
const SUPERSAMPLE = 2;
// Vanilla art is lit from the west and slightly north, so shadows fall east and a little south.
const SUN = new THREE.Vector3(-1, 1, -0.25).normalize();
const SUN_INTENSITY = 2.3;
// A ring of soft shadowed sky lights is an inexpensive ambient occlusion: it darkens creases and
// the ground under overhangs the way Factorio's baked renders do. Each costs a texture unit
// (WebGL guarantees 16), so keep it small next to the sun and the material maps.
const SKY_LIGHTS = 6;
const SKY_INTENSITY = 1.2;
const SHADOW_OPACITY = 0.75;
const GLASS_SHADOW = 0.35;
const MAX_SHEET = 8192;
const MAX_LINE = 8;

window.renderSprite = async function (name, options = {}) {
  const model = (await import(`./models/${name}.js`)).default;
  const elevation = THREE.MathUtils.degToRad(options.elevation ?? model.elevation ?? 60);
  const frameCount = options.frames ?? model.frames ?? 1;
  const sin = Math.sin(elevation);
  const cos = Math.cos(elevation);
  const [tilesX, tilesZ] = model.tiles;

  // Canvas centred on the entity origin, wide enough for the model and its shadow.
  const shadowReach = model.height * Math.max(Math.abs(SUN.x), Math.abs(SUN.z)) / SUN.y;
  const halfW = Math.ceil(tilesX / 2 + Math.max(shadowReach, model.height) + 1);
  const halfH = Math.ceil(tilesZ / 2 + Math.max(shadowReach, model.height * cos / sin) + 1);
  const W = halfW * 2 * TILE;
  const H = halfH * 2 * TILE;

  const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true, stencil: true });
  renderer.setPixelRatio(1);
  renderer.setSize(W * SUPERSAMPLE, H * SUPERSAMPLE, false);
  renderer.shadowMap.enabled = true;
  // Models may clip parts with material.clippingPlanes, such as specimens kept inside their tanks.
  renderer.localClippingEnabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  // Shadow maps are refreshed once per pose rather than on every one of a frame's renders.
  renderer.shadowMap.autoUpdate = false;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;

  const camera = new THREE.OrthographicCamera(-halfW, halfW, halfH * sin, -halfH * sin, 1, 500);
  camera.position.set(0, 100 * sin, 100 * cos);
  camera.lookAt(0, 0, 0);

  const scene = new THREE.Scene();
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  scene.environmentIntensity = 0.35;
  scene.add(new THREE.HemisphereLight(0xdfe8ff, 0x3a3630, 0.25));
  const reach = Math.max(halfW, halfH) + 4;
  const shadowed = (light, size, radius) => {
    light.castShadow = true;
    Object.assign(light.shadow.camera, { left: -reach, right: reach, top: reach, bottom: -reach, near: 1, far: 200 });
    light.shadow.mapSize.set(size, size);
    light.shadow.bias = -0.0004;
    light.shadow.normalBias = 0.02;
    light.shadow.radius = radius;
    scene.add(light, light.target);
    return light;
  };
  const sun = shadowed(new THREE.DirectionalLight(0xfff2dc, SUN_INTENSITY), 4096, 3);
  sun.position.copy(SUN).multiplyScalar(60);
  const sky = [];
  for (let i = 0; i < SKY_LIGHTS; i++) {
    const azimuth = (i / SKY_LIGHTS) * Math.PI * 2 + 0.4;
    const light = shadowed(new THREE.DirectionalLight(0xd4e0ff, SKY_INTENSITY / SKY_LIGHTS), 2048, 10);
    light.position.set(Math.cos(azimuth) * 0.9, 1, Math.sin(azimuth) * 0.9).multiplyScalar(60);
    sky.push(light);
  }

  const ground = new THREE.Mesh(new THREE.PlaneGeometry(reach * 4, reach * 4),
    new THREE.ShadowMaterial({ opacity: SHADOW_OPACITY }));
  ground.rotation.x = -Math.PI / 2;
  ground.receiveShadow = true;
  ground.visible = false;
  scene.add(ground);

  const root = await model.build(THREE);
  scene.add(root);
  // Extra-layer cutting: `cutsLayers` meshes become stencil masks drawn first, ignoring depth, and
  // tagged materials only draw where the mask is unset. Outside extra-layer passes the stencil is
  // never written, so the test always passes.
  const stencilMask = new THREE.MeshBasicMaterial({
    colorWrite: false, depthWrite: false, depthTest: false, stencilWrite: true, stencilRef: 1,
    stencilFunc: THREE.AlwaysStencilFunc, stencilZPass: THREE.ReplaceStencilOp
  });
  root.traverse((object) => {
    if (object.isMesh && object.material.userData.cutsLayers) object.renderOrder = -10;
  });
  // Applied when a layer is rendered, since models may swap tagged materials in setVariant().
  const cutByMask = (material) => Object.assign(material, {
    stencilWrite: true, stencilRef: 1, stencilFunc: THREE.NotEqualStencilFunc,
    stencilFail: THREE.KeepStencilOp, stencilZFail: THREE.KeepStencilOp, stencilZPass: THREE.KeepStencilOp
  });
  const meshes = [];
  const masks = new Set();
  const glows = new Set();
  root.traverse((object) => {
    if (!object.isMesh) return;
    meshes.push(object);
    object.castShadow = !object.userData.noCastShadow && !object.material.transparent;
    // `userData.unshadowed` meshes take no sun shadow, for parts the game shades with the shadow layer.
    object.receiveShadow = !object.userData.unshadowed;
    const data = object.material.userData;
    if (data.mask) masks.add(data.mask);
    if (data.glow) glows.add(data.glow.layer);
  });

  const work = document.createElement("canvas");
  work.width = W;
  work.height = H;
  const ctx = work.getContext("2d", { willReadFrequently: true });
  ctx.imageSmoothingQuality = "high";

  // Blender backend (render.mjs --blender, blender.js): lit passes are recorded as scene
  // snapshots in "collect" mode, then replayed with Blender's images in their place.
  const blender = options.blender ? createBlenderBridge({ THREE, scene, root, meshes, sun, sky, ground, W, H, sin, cos, halfW, halfH, elevation, renderer, camera, mode: options.blender }) : null;
  if (blender?.ready) await blender.ready;
  const lit = (kind, capture) => (blender ? blender.capture(kind) : capture());

  function read(color) {
    renderer.setClearColor(color, 1);
    renderer.render(scene, camera);
    ctx.clearRect(0, 0, W, H);
    ctx.drawImage(renderer.domElement, 0, 0, W, H);
    return ctx.getImageData(0, 0, W, H).data;
  }

  function captureAlpha() {
    const black = read(0x000000);
    const white = read(0xffffff);
    const image = new ImageData(W, H);
    for (let i = 0; i < black.length; i += 4) {
      const d = white[i] - black[i] + white[i + 1] - black[i + 1] + white[i + 2] - black[i + 2];
      const a = Math.min(1, Math.max(0, 1 - d / 765));
      if (a < 1 / 255) continue;
      for (let k = 0; k < 3; k++) image.data[i + k] = Math.min(255, Math.round(black[i + k] / a));
      image.data[i + 3] = Math.round(a * 255);
    }
    return image;
  }

  // Emitted light only, stored as (colour / alpha, alpha) with alpha = the brightest channel.
  function captureGlow() {
    const data = read(0x000000);
    const image = new ImageData(W, H);
    for (let i = 0; i < data.length; i += 4) {
      const peak = Math.max(data[i], data[i + 1], data[i + 2]);
      if (peak < 2) continue;
      for (let k = 0; k < 3; k++) image.data[i + k] = Math.round((data[i + k] * 255) / peak);
      image.data[i + 3] = peak;
    }
    return image;
  }

  /** Temporarily replaces each mesh's material: `choose` returns a material, null to hide, or undefined to keep. */
  function swap(choose, capture) {
    const saved = meshes.map((mesh) => [mesh, mesh.material, mesh.visible, mesh.renderOrder]);
    for (const mesh of meshes) {
      const source = mesh.material;
      const replacement = choose(source);
      if (replacement === null) mesh.visible = false;
      else if (replacement) mesh.material = replacement === occluder ? occluderFor(source) : replacement;
      // Occluders write no colour, so they must fill the depth buffer before anything they hide
      // is drawn; otherwise parts drawn earlier stay visible in front of them.
      if (replacement === occluder) mesh.renderOrder = -20;
    }
    try {
      return capture();
    } finally {
      for (const [mesh, material, visible, renderOrder] of saved) {
        mesh.material = material;
        mesh.visible = visible;
        mesh.renderOrder = renderOrder;
      }
    }
  }

  // Writes depth but no colour, so it hides what is behind it and leaves the pixel transparent.
  const occluder = new THREE.MeshBasicMaterial({ colorWrite: false });
  // Clipped parts hide only what is left of them, so their occluder keeps their clipping planes.
  const clippedOccluders = new Map();
  function occluderFor(source) {
    if (!source.clippingPlanes?.length) return occluder;
    if (!clippedOccluders.has(source)) {
      clippedOccluders.set(source, new THREE.MeshBasicMaterial({ colorWrite: false, clippingPlanes: source.clippingPlanes }));
    }
    return clippedOccluders.get(source);
  }
  const black = new THREE.MeshBasicMaterial({ color: 0x000000 });
  const glowMaterials = new Map();
  function glowMaterial(source) {
    let material = glowMaterials.get(source);
    if (!material) {
      material = new THREE.MeshBasicMaterial({ toneMapped: false });
      glowMaterials.set(source, material);
    }
    // Extra glow layers also capture tagged materials without `userData.glow`, by their emissive.
    const glow = source.userData.glow ?? {};
    const color = glow.color !== undefined ? new THREE.Color(glow.color) : source.emissive?.clone() ?? new THREE.Color(0);
    material.color.copy(color).multiplyScalar((source.emissiveIntensity ?? 1) * (glow.scale ?? 1));
    // A reflected highlight can have a moving pattern without making the lit surface emissive.
    material.map = glow.map ?? source.emissiveMap ?? null;
    material.alphaMap = source.alphaMap ?? null;
    material.transparent = source.transparent;
    material.opacity = source.transparent ? source.opacity : 1;
    material.depthWrite = source.depthWrite;
    material.side = source.side;
    material.clippingPlanes = source.clippingPlanes ?? null;
    return material;
  }

  const pose = (t) => {
    model.animate?.(root, t);
    renderer.shadowMap.needsUpdate = true;
  };

  const setVariant = (name) => model.setVariant?.(root, name);
  const layers = { main: [] };
  if (options.layer) {
    const glowName = options.layer.startsWith("glow-") ? options.layer.slice(5) : null;
    const layer = model.layers?.find(l => l.name === options.layer);
    if (!layer && glowName && glows.has(glowName)) {
      const frames = [];
      setVariant(null);
      for (let f = 0; f < frameCount; f++) {
        pose(f / frameCount);
        frames.push(crop(swap((m) => (m.userData.glow?.layer === glowName ? glowMaterial(m) : m.transparent ? null : black), captureGlow), W, H));
      }
      const result = sheet(frames, W, H, model.glowHalfRes);
      if (!result) throw new Error(`Empty layer: ${options.layer}`);
      renderer.dispose();
      return { sheets: { [options.layer]: result }, model: { exportPath: model.export } };
    }
    if (!layer || !(layer.glow || layer.webgl)) throw new Error(`Not a WebGL extra layer: ${options.layer}`);
    renderExtra(layer);
    const result = sheet(layers[layer.name], W, H, layer.halfRes);
    if (!result) throw new Error(`Empty layer: ${layer.name}`);
    renderer.dispose();
    return { sheets: { [layer.name]: describeExtra(result, layer) }, model: { exportPath: model.export } };
  }
  if (options.only) {
    masks.clear();
    glows.clear();
  }
  for (const mask of masks) layers[`mask-${mask}`] = [];
  for (const glow of glows) layers[`glow-${glow}`] = [];
  // A mostly stationary hull can store one full frame plus small opaque patches.
  // Crop the fully lit scene so the rotor, grille and their mutual shadows match.
  const patches = model.mainPatches;
  if (patches) {
    setVariant(patches.variant);
    for (const region of patches.regions) layers[region.name] = [];
    for (let f = 0; f < patches.frames; f++) {
      pose(f * patches.span / patches.frames);
      const image = lit("alpha", captureAlpha);
      if (!f) layers.main.push(crop(image, W, H));
      for (const {name, x, y, width, height} of patches.regions) {
        const x0 = Math.round(W / 2 + x * TILE - width / 2), y0 = Math.round(H / 2 + y * TILE - height / 2);
        const part = new ImageData(width, height);
        for (let j = 0; j < height; j++) {
          const start = 4 * ((y0 + j) * W + x0);
          part.data.set(image.data.subarray(start, start + width * 4), j * width * 4);
        }
        layers[name].push({x0, y0, image: part});
      }
    }
  }
  setVariant(null);
  for (let f = 0; f < frameCount; f++) {
    pose(f / frameCount);
    if (!patches) layers.main.push(crop(lit("alpha", captureAlpha), W, H));
    for (const mask of masks) {
      layers[`mask-${mask}`].push(crop(swap((m) => (m.userData.mask === mask ? undefined : m.transparent ? null : occluder), captureAlpha), W, H));
    }
    for (const glow of glows) {
      layers[`glow-${glow}`].push(crop(swap((m) => (m.userData.glow?.layer === glow ? glowMaterial(m) : m.transparent ? null : black), captureGlow), W, H));
    }
  }

  for (const layer of model.layers ?? []) {
    if (options.only ? options.only.includes(layer.name) : !options.reuse?.includes(layer.name)) renderExtra(layer);
  }
  function renderExtra(layer) {
    setVariant(layer.variant ?? null);
    layers[layer.name] = [];
    const tags = layer.tags ?? [layer.tag];
    const tagged = (m) => tags.includes(m.userData.tag);
    const muteOf = (m) => m.userData.mute ?? layer.mute ?? 0;
    for (let f = 0; f < layer.frames; f++) {
      pose((f / layer.frames) * (layer.span ?? 1));
      if (layer.glow) {
        const hide = layer.unoccluded ? null : black;
        layers[layer.name].push(crop(swap((m) => (tagged(m) ? glowMaterial(m) : m.transparent ? null : hide), captureGlow), W, H));
        continue;
      }
      const amounts = new Set();
      root.traverseVisible((o) => o.isMesh && tagged(o.material) && amounts.add(muteOf(o.material)));
      let image = null;
      for (const amount of amounts) {
        const pass = mute(amount, swap((m) => (tagged(m)
          ? (muteOf(m) === amount ? void cutByMask(m) : m.transparent ? null : occluder)
          : m.userData.cutsLayers ? stencilMask : m.transparent && !m.userData.occludesLayers ? null : occluder),
        () => (layer.webgl ? captureAlpha() : lit("alpha", captureAlpha))));
        image = image ? over(pass, image) : pass;
      }
      if (layer.shadowOf) {
        const cast = castShadow(layers[layer.shadowOf][f] ?? layers[layer.shadowOf][0], layer.shadowOn, tagged);
        image = image ? over(image, cast) : cast;
      }
      if (image && (layer.blur || layer.alpha !== undefined || layer.shade !== undefined)) image = soften(image, layer);
      if (image && layer.finish) layer.finish(image, f, TILE);
      layers[layer.name].push(image ? crop(image, W, H) : null);
    }
  }
  /**
   * Where the meshes flagged `on` are the visible surface: they white and unlit, every other part an
   * occluder, those whose material is `hidden` left out. Geometry only, so WebGL also under --blender.
   */
  function surfaceOf(on, hidden) {
    const white = new THREE.MeshBasicMaterial({ color: 0xffffff });
    const saved = meshes.map((mesh) => [mesh, mesh.material, mesh.visible, mesh.renderOrder]);
    for (const mesh of meshes) {
      if (mesh.userData[on]) mesh.material = white;
      else if (hidden(mesh.material) || mesh.material.transparent) mesh.visible = false;
      else { mesh.material = occluderFor(mesh.material); mesh.renderOrder = -20; }
    }
    try { return read(0x000000); } finally {
      for (const [mesh, material, visible, renderOrder] of saved) Object.assign(mesh, { material, visible, renderOrder });
    }
  }
  /** The shadow the active variant's parts cast on `base`, as black of matching opacity (see shadowOf). */
  function castShadow(base, on, own) {
    const lit_ = lit("alpha", captureAlpha);
    const out = new ImageData(W, H);
    if (!base) return out;
    const surface = on ? surfaceOf(on, own) : null;
    const { x0, y0, image } = base;
    const luminance = (d, i) => 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2];
    const dark = new Float32Array(W * H);
    for (let y = 0; y < image.height; y++) {
      for (let x = 0; x < image.width; x++) {
        const j = 4 * (y * image.width + x), i = 4 * ((y0 + y) * W + x0 + x);
        if (image.data[j + 3] < 255 || lit_.data[i + 3] < 255 || (surface && surface[i] < 128)) continue;
        dark[(y0 + y) * W + x0 + x] = 1 - luminance(lit_.data, i) / Math.max(1, luminance(image.data, j));
      }
    }
    // Below 5 % the parts only change the light bounced around the whole model a little (a Stargate
    // track: the whole gate, faintly); keep the shadow itself, where at least 13 of the 25 pixels
    // around a pixel are darkened that much, which also drops lone specks of render noise.
    const MIN = 0.05;
    for (let y = 2; y < H - 2; y++) {
      for (let x = 2; x < W - 2; x++) {
        const a = dark[y * W + x];
        if (a < MIN) continue;
        let near = 0;
        for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) if (dark[(y + dy) * W + x + dx] >= MIN) near++;
        if (near >= 13) out.data[4 * (y * W + x) + 3] = Math.round(Math.min(1, a) * 255);
      }
    }
    return out;
  }
  if (options.only) return finish();
  setVariant(model.shadowVariant ?? null);

  // Shadow pass: only the sun, and the model stays in the shadow map but writes no colour, so
  // only the shadow it casts onto the ground plane remains. Glass casts nothing in the lit
  // passes; here it is added as a lighter shadow, GLASS_SHADOW of a solid one.
  pose(0);
  for (const light of sky) light.visible = false;
  ground.visible = true;
  const caster = new THREE.MeshBasicMaterial({ colorWrite: false, depthWrite: false });
  const solid = swap((m) => (m.transparent ? null : caster), () => lit("shadow", captureAlpha));
  for (const mesh of meshes) mesh.castShadow = !mesh.userData.noCastShadow;
  renderer.shadowMap.needsUpdate = true;
  const withGlass = blender ? solid : swap(() => caster, captureAlpha);
  for (const mesh of meshes) mesh.castShadow = !mesh.userData.noCastShadow && !mesh.material.transparent;
  for (let i = 3; i < solid.data.length; i += 4) {
    solid.data[i] = Math.max(solid.data[i], Math.round(withGlass.data[i] * GLASS_SHADOW));
  }
  // A floor-layer building receives ground shadows in game; its own self-shadow is already
  // baked into the lit render. Keep only the cast shadow outside its silhouette.
  const body = model.externalShadow && layers.main[0];
  if (body) {
    const { x0, y0, image } = body;
    for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
      const a = 4 * ((y0 + y) * W + x0 + x) + 3;
      solid.data[a] *= 1 - image.data[4 * (y * image.width + x) + 3] / 255;
    }
  }
  layers.shadow = [crop(solid, W, H)];
  return finish();

  function finish() {
    setVariant(null);
    if (model.grade && !blender?.collecting) {
      pose(0);
      const floor = surfaceOf("floor", () => false);
      // A patch is graded with the hull around it (its first frame, not yet graded), or its edge would show.
      const PAD = 12, hull = patches && layers.main[0];
      for (const { name } of patches?.regions ?? []) {
        if (!model.grade.layers.includes(name)) continue;
        for (const patch of layers[name]) {
          const { width, height } = patch.image, w = width + 2 * PAD, h = height + 2 * PAD;
          const around = { x0: patch.x0 - PAD, y0: patch.y0 - PAD, image: new ImageData(w, h) };
          for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
            const inside = x >= PAD && y >= PAD && x < PAD + width && y < PAD + height;
            const from = inside ? patch : hull, sx = around.x0 + x - from.x0, sy = around.y0 + y - from.y0;
            if (sx < 0 || sy < 0 || sx >= from.image.width || sy >= from.image.height) continue;
            const i = 4 * (sy * from.image.width + sx);
            around.image.data.set(from.image.data.subarray(i, i + 4), 4 * (y * w + x));
          }
          grade(around, floor, W, model.grade);
          for (let y = 0; y < height; y++) {
            const i = 4 * ((y + PAD) * w + PAD);
            patch.image.data.set(around.image.data.subarray(i, i + 4 * width), 4 * y * width);
          }
        }
      }
      const isPatch = (name) => patches?.regions.some((region) => region.name === name);
      for (const name of model.grade.layers) if (!isPatch(name)) for (const part of layers[name] ?? []) if (part) grade(part, floor, W, model.grade);
    }
    const sheets = {};
    for (const [layer, crops] of Object.entries(layers)) {
      const extra = (model.layers ?? []).find((l) => l.name === layer);
      const result = sheet(crops, W, H, extra ? extra.halfRes : layer.startsWith("glow-") && model.glowHalfRes);
      if (result && extra) describeExtra(result, extra);
      if (result && patches?.regions.some(r => r.name === layer)) describeExtra(result, {span: patches.span, preview: {building: true, order: 0}});
      if (result) sheets[layer] = result;
    }
    renderer.dispose();
    if (blender?.collecting) return { blenderJobs: blender.result() };
    const { tiles, ground: groundTexture = null, references = [], export: exportPath = null, fps = 12, variants = [], variantColors = {}, loop = frameCount, labels = {}, night = true, sounds = null } = model;
    return { sheets, model: { tiles, ground: groundTexture, references, variants, variantColors, exportPath, fps, loop, labels, night, sounds } };
  }
};

function describeExtra(result, extra) {
  return Object.assign(result, { span: extra.span ?? 1, preview: { ...(extra.glow ? { blend: "additive" } : {}), ...extra.preview } });
}

/**
 * Mutes an image in place: each channel moves `amount` of the way to the pixel's luminance
 * (less saturation), then `amount` of the way to mid-grey (less contrast). Alpha is unchanged.
 */
function mute(amount, image) {
  if (!amount) return image;
  const d = image.data;
  for (let i = 0; i < d.length; i += 4) {
    if (d[i + 3] === 0) continue;
    const l = 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2];
    for (let k = 0; k < 3; k++) {
      const c = d[i + k] + (l - d[i + k]) * amount;
      d[i + k] = Math.round(c + (128 - c) * amount);
    }
  }
  return image;
}

/**
 * Finishes a cropped lit picture in place, towards the crisp, deep-shadowed look of vanilla's sprites
 * (the model's `grade`): `fine` and `mid` strengthen the detail finer than about 1 and 4 pixels,
 * `shadows` darkens what is already darker than about `toe` (0-255). `floor` marks the pixels showing
 * the floor, which get only `floorShare` of it all, so a floor drawn like vanilla's tiles still matches them.
 * Works on luminance, so colours keep their hue; alpha is unchanged.
 */
function grade({ x0, y0, image }, floor, W, { fine, mid, shadows, toe, floorShare }) {
  const { width: w, height: h, data: d } = image, n = w * h;
  const light = new Float32Array(n), alpha = new Float32Array(n), share = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const x = i % w, y = (i - x) / w;
    alpha[i] = d[4 * i + 3] / 255;
    light[i] = 0.2126 * d[4 * i] + 0.7152 * d[4 * i + 1] + 0.0722 * d[4 * i + 2];
    share[i] = 1 - (1 - floorShare) * floor[4 * ((y0 + y) * W + x0 + x)] / 255;
  }
  // Blurs weighted by alpha, so the empty surroundings do not darken the outline.
  const blur = (sigma) => {
    const reach = Math.ceil(sigma * 2.5), kernel = Array.from({ length: 2 * reach + 1 }, (_, k) => Math.exp(-((k - reach) ** 2) / (2 * sigma * sigma)));
    const pass = (source, step, along, across) => {
      const out = new Float32Array(n);
      for (let b = 0; b < across; b++) for (let a = 0; a < along; a++) {
        const at = step === 1 ? b * w + a : a * w + b;
        let sum = 0;
        for (let k = Math.max(-reach, -a); k <= Math.min(reach, along - 1 - a); k++) sum += kernel[k + reach] * source[at + k * step];
        out[at] = sum;
      }
      return out;
    };
    const both = (source) => pass(pass(source, 1, w, h), w, h, w);
    const total = both(alpha), value = both(light.map((v, i) => v * alpha[i]));
    return value.map((v, i) => (total[i] > 1e-4 ? v / total[i] : light[i]));
  };
  const small = blur(0.8), large = blur(4), LIMIT = 45;
  for (let i = 0; i < n; i++) {
    if (!alpha[i]) continue;
    const l = light[i], gain = fine * (l - small[i]) + mid * (small[i] - large[i]);
    // Eased off towards LIMIT, so strong edges get no halo.
    let to = Math.max(0, l + share[i] * LIMIT * Math.tanh(gain / LIMIT));
    to *= 1 - share[i] * shadows * Math.exp(-to / toe);
    const scale = to / Math.max(1, l);
    for (let k = 0; k < 3; k++) d[4 * i + k] = Math.min(255, Math.round(d[4 * i + k] * scale));
  }
}

/** Blurs an image by `blur` pixels, then scales its colour by `shade` and its opacity by `alpha`. */
function soften(image, { blur = 0, alpha = 1, shade = 1 }) {
  const source = document.createElement("canvas");
  source.width = image.width;
  source.height = image.height;
  source.getContext("2d").putImageData(image, 0, 0);
  const target = document.createElement("canvas");
  target.width = image.width;
  target.height = image.height;
  const ctx = target.getContext("2d", { willReadFrequently: true });
  ctx.filter = blur ? `blur(${blur}px)` : "none";
  ctx.drawImage(source, 0, 0);
  const out = ctx.getImageData(0, 0, image.width, image.height);
  const d = out.data;
  for (let i = 0; i < d.length; i += 4) {
    for (let k = 0; k < 3; k++) d[i + k] = Math.round(d[i + k] * shade);
    d[i + 3] = Math.round(d[i + 3] * alpha);
  }
  return out;
}

/** Composites `top` over `bottom` (straight alpha) into a new image. */
function over(top, bottom) {
  const out = new ImageData(top.width, top.height);
  const t = top.data, b = bottom.data, o = out.data;
  for (let i = 0; i < o.length; i += 4) {
    const at = t[i + 3] / 255, ab = b[i + 3] / 255;
    const a = at + ab * (1 - at);
    if (a <= 0) continue;
    for (let k = 0; k < 3; k++) o[i + k] = Math.round((t[i + k] * at + b[i + k] * ab * (1 - at)) / a);
    o[i + 3] = Math.round(a * 255);
  }
  return out;
}

/** Trims an image to its visible pixels; frames are kept cropped so long animations fit in memory. */
function crop(image, W, H) {
  let x0 = W, y0 = H, x1 = -1, y1 = -1;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (image.data[(y * W + x) * 4 + 3] === 0) continue;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
  }
  if (x1 < 0) return null;
  const width = x1 - x0 + 1;
  const height = y1 - y0 + 1;
  const out = new ImageData(width, height);
  for (let row = 0; row < height; row++) {
    const start = ((y0 + row) * W + x0) * 4;
    out.data.set(image.data.subarray(start, start + width * 4), row * width * 4);
  }
  return { x0, y0, image: out };
}

/** Lays cropped frames out as a Factorio sheet over their common bounds. */
function sheet(crops, W, H, halfRes = false) {
  const present = crops.filter(Boolean);
  if (!present.length) return null;
  const pad = 2;
  let x0 = Math.max(0, Math.min(...present.map((c) => c.x0)) - pad);
  let y0 = Math.max(0, Math.min(...present.map((c) => c.y0)) - pad);
  let x1 = Math.min(W - 1, Math.max(...present.map((c) => c.x0 + c.image.width - 1)) + pad);
  let y1 = Math.min(H - 1, Math.max(...present.map((c) => c.y0 + c.image.height - 1)) + pad);
  if (halfRes) {
    x0 = x0 & ~1;
    y0 = y0 & ~1;
    if ((x1 - x0 + 1) % 2) x1 = Math.min(W - 1, x1 + 1);
    if ((y1 - y0 + 1) % 2) y1 = Math.min(H - 1, y1 + 1);
  }
  const width = x1 - x0 + 1;
  const height = y1 - y0 + 1;
  const outW = halfRes ? Math.floor(width / 2) : width;
  const outH = halfRes ? Math.floor(height / 2) : height;
  const lineLength = Math.max(1, Math.min(crops.length, MAX_LINE, Math.floor(MAX_SHEET / outW)));
  const rows = Math.ceil(crops.length / lineLength);
  const canvas = document.createElement("canvas");
  canvas.width = width * lineLength;
  canvas.height = height * rows;
  const ctx = canvas.getContext("2d");
  crops.forEach((c, i) => {
    if (!c) return;
    ctx.putImageData(c.image, (i % lineLength) * width + c.x0 - x0, Math.floor(i / lineLength) * height + c.y0 - y0);
  });
  let outCanvas = canvas;
  if (halfRes) {
    outCanvas = document.createElement("canvas");
    outCanvas.width = outW * lineLength;
    outCanvas.height = outH * rows;
    const octx = outCanvas.getContext("2d");
    octx.imageSmoothingEnabled = true;
    octx.imageSmoothingQuality = "high";
    octx.drawImage(canvas, 0, 0, outCanvas.width, outCanvas.height);
  }
  return {
    dataURL: outCanvas.toDataURL("image/png"),
    width: outW,
    height: outH,
    frame_count: crops.length,
    line_length: lineLength,
    // Half-resolution sheets are drawn at twice their pixel size (scale 1 in game, not 0.5).
    ...(halfRes ? { halfRes: true } : {}),
    // Factorio `shift` is in tiles: the offset from the entity centre to the frame centre.
    shift: [(x0 + width / 2 - W / 2) / TILE, (y0 + height / 2 - H / 2) / TILE]
  };
}

window.modelType = async (name) => (await import(`./models/${name}.js`)).default.type ?? "sprite";
window.rendererReady = true;

// Icons: models with `type: "icon"`. Each mipmap size (`model.sizes`, by default 64, 32, 16, 8 px)
// is rendered on its own with a plain orthographic camera fitted to the model, then laid side by
// side in one strip, the layout Factorio reads as an icon with custom mipmaps.
const ICON_SIZES = [64, 32, 16, 8];
const ICON_SUPERSAMPLE = 8;

window.renderIcon = async function (name, options = {}) {
  const model = (await import(`./models/${name}.js`)).default;
  const elevation = THREE.MathUtils.degToRad(options.elevation ?? model.elevation ?? 50);
  const root = await model.build(THREE);
  const scene = new THREE.Scene();
  scene.add(root);
  const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
  renderer.setPixelRatio(1);
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  scene.environmentIntensity = 0.35;
  scene.add(new THREE.HemisphereLight(0xdfe8ff, 0x3a3630, 0.4));
  // Stronger, warmer key light than the building gets, for the contrast vanilla icons have.
  const sun = new THREE.DirectionalLight(0xfff0d8, SUN_INTENSITY * 1.4);
  sun.position.copy(SUN).multiplyScalar(60);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, { left: -10, right: 10, top: 10, bottom: -10, near: 1, far: 200 });
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.bias = -0.0004;
  sun.shadow.normalBias = 0.02;
  scene.add(sun, sun.target);
  root.traverse((o) => {
    if (o.isMesh) {
      o.castShadow = !o.material.transparent;
      o.receiveShadow = !o.userData.unshadowed;
    }
  });

  // Fit a square frustum around the model's corners as the camera sees them.
  const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 1, 500);
  camera.position.set(0, 100 * Math.sin(elevation), 100 * Math.cos(elevation));
  camera.lookAt(0, 0, 0);
  camera.updateMatrixWorld();
  // Fitted to the actual vertices: a bounding box's corners stick out past rounded or hexagonal
  // shapes and would leave the icon smaller than its slot.
  root.updateMatrixWorld(true);
  let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity;
  const p = new THREE.Vector3();
  root.traverse((o) => {
    if (!o.isMesh) return;
    const position = o.geometry.attributes.position;
    for (let i = 0; i < position.count; i++) {
      p.fromBufferAttribute(position, i).applyMatrix4(o.matrixWorld).applyMatrix4(camera.matrixWorldInverse);
      x0 = Math.min(x0, p.x); x1 = Math.max(x1, p.x); y0 = Math.min(y0, p.y); y1 = Math.max(y1, p.y);
    }
  });
  // Placed sprites compensate for ground foreshortening so a tile stays square.
  // Apply that same vertical framing when the icon should match the world sprite.
  const yFactor = model.tileProjection ? Math.sin(elevation) : 1;
  const half = (Math.max(x1 - x0, (y1 - y0) / yFactor) / 2) * 1.02;
  const cx = (x0 + x1) / 2;
  const cy = (y0 + y1) / 2;
  Object.assign(camera, { left: cx - half, right: cx + half, top: cy + half * yFactor, bottom: cy - half * yFactor });
  camera.updateProjectionMatrix();

  const strip = document.createElement("canvas");
  const sizes = model.sizes ?? ICON_SIZES;
  strip.width = sizes.reduce((a, b) => a + b, 0);
  strip.height = sizes[0];
  let offset = 0;
  for (const size of sizes) {
    const big = size * ICON_SUPERSAMPLE;
    renderer.setSize(big, big, false);
    const read = (color) => {
      renderer.setClearColor(color, 1);
      renderer.render(scene, camera);
      const c = document.createElement("canvas");
      c.width = c.height = big;
      const ctx = c.getContext("2d", { willReadFrequently: true });
      ctx.drawImage(renderer.domElement, 0, 0);
      return ctx.getImageData(0, 0, big, big).data;
    };
    const black = read(0x000000);
    const white = read(0xffffff);
    const image = new ImageData(big, big);
    for (let i = 0; i < black.length; i += 4) {
      const d = white[i] - black[i] + white[i + 1] - black[i + 1] + white[i + 2] - black[i + 2];
      const a = Math.min(1, Math.max(0, 1 - d / 765));
      if (a < 1 / 255) continue;
      for (let k = 0; k < 3; k++) image.data[i + k] = Math.min(255, Math.round(black[i + k] / a));
      image.data[i + 3] = Math.round(a * 255);
    }
    // Halve repeatedly for a clean box-filtered downsample.
    let level = document.createElement("canvas");
    level.width = level.height = big;
    level.getContext("2d").putImageData(image, 0, 0);
    while (level.width > size) {
      const next = document.createElement("canvas");
      next.width = next.height = level.width / 2;
      const ctx = next.getContext("2d");
      ctx.imageSmoothingQuality = "high";
      ctx.drawImage(level, 0, 0, next.width, next.height);
      level = next;
    }
    strip.getContext("2d").drawImage(level, offset, 0);
    offset += size;
  }
  renderer.dispose();
  return { icon: strip.toDataURL("image/png"), sizes, references: model.references ?? [], exportPath: model.export ?? null };
};
