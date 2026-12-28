// Fixed ground artwork per station layout. Only the upper arch and the two veil parts cross
// the traveller layer; opening and closing never change the building or its inner walls.
import * as THREE from "three";
import { frostMaterial, FLOOR, MACHINE } from "../lib/frost.js";
import { build, drawPassage, drawSplash, drawVeil, RING, TRACK_LANES } from "../lib/stargate-parts.js";

const topClip = [new THREE.Plane(new THREE.Vector3(0, 1, 0), -RING.cy)];
const lowClip = [new THREE.Plane(new THREE.Vector3(0, -1, 0), RING.cy)];
const VEIL_FRAMES = 48, PASSAGE_FRAMES = 32, SPLASH_FRAMES = 16;
const VEILS = ["back", "front"];
const materials = new WeakMap();
function tagged(source, tag, clip = null) {
  if (!materials.has(source)) materials.set(source, new Map());
  const cache = materials.get(source);
  // Three's clone does not copy shader hooks. Both the WebGL frost shader and the Cycles
  // material exporter identify frost through these hooks.
  if (!cache.has(tag)) cache.set(tag, Object.assign(source.clone(), {
    userData: {tag, ...(source.userData.wear && {wear: source.userData.wear})}, clippingPlanes: clip,
    onBeforeCompile: source.onBeforeCompile, customProgramCacheKey: source.customProgramCacheKey
  }));
  return cache.get(tag);
}
function setBase(root, name) {
  root.userData.variant = name;
  const [, pass, mode] = /^(base|lamps|locks|ramp)-(single|double)$/.exec(name) ?? [];
  const ramp = pass === "ramp";
  const top = name === "top" || name === "top-frozen";
  const frozen = name === "frost" || name === "top-frozen";
  const lamps = name === "lamps" || name === "lamps-high" || pass === "lamps";
  root.traverse(mesh => {
    if (!mesh.isMesh) return;
    const source = mesh.userData.original ??= mesh.material;
    mesh.visible = true;
    mesh.material = source;
    const {track, chevrons, floor} = mesh.userData;
    if (chevrons !== undefined) {
      mesh.visible = name === `chevrons-${chevrons}`;
      if (mesh.visible) mesh.material = tagged(source, "chevrons");
    } else if (track !== undefined) {
      mesh.visible = (TRACK_LANES[mode] ?? []).includes(track);
      if (pass === "base" || ramp) mesh.material = tagged(source, pass);
    } else if (source.userData.tag === "veil") {
      mesh.visible = VEILS.includes(name) || name === "passage" || name === "splash";
      mesh.material = source;
    } else if (source.userData.tag?.startsWith("veil-")) {
      // The cover and forming wave have their own visibility below.
    } else {
      const lock = source === root.userData.amber || source === root.userData.sideAmber;
      let material = lock || source === root.userData.lights ? root.userData.darkLamp : source;
      if (frozen) material = frostMaterial(material, floor ? FLOOR : MACHINE);
      if ((name === "console" && mesh.userData.console) || (name === "devices-mask" && mesh.userData.device)) {
        mesh.material = tagged(root.userData.unlitWhite, name);
      }
      else if (top) mesh.material = tagged(material, name, topClip);
      else if (name === "frost" || pass === "base") mesh.material = tagged(material, frozen ? "frost" : "base");
      // The console's screens and strip are lit by the console layer alone, so they can go dark.
      else if (lamps && source === root.userData.lights && !mesh.userData.console) mesh.material = tagged(root.userData.whiteLamp, name, name === "lamps-high" ? topClip : lowClip);
      else if (lock && (pass === "locks" || name === "locks" || name === "locks-high")) mesh.material = tagged(source, name, name === "locks-high" ? topClip : lowClip);
      else mesh.material = material;
    }
  });
  root.userData.veil.part = VEILS.includes(name) ? name : null;
  root.userData.veil.depth.visible = VEILS.includes(name);
}

export default {
  tiles: [14, 14],
  height: 10,
  externalShadow: true,
  elevation: 50,
  // Measured against vanilla's rocket silo, reactors, and beacon: without it the darkest areas and
  // the finest detail are both weaker than theirs.
  grade: { layers: ["main", "top", "frost", "top-frozen", "frozen"], fine: 0.5, mid: 0.35, shadows: 0.65, toe: 22, floorShare: 0.2 },
  frames: 1,
  loop: VEIL_FRAMES,
  fps: 15,
  variants: ["active", "opening", "closing", "passage", "alarm", "frozen"],
  variantColors: Object.fromEntries(["active", "opening", "closing", "passage", "alarm", "frozen"].map(state =>
    [state, state === "frozen" ? [0, 0, 0] : state === "alarm" ? [1, 0.165, 0.102] : [0.184, 0.824, 1]])),
  labels: { variant: "State", idle: "Idle" },
  layers: [
    { name: "top", tag: "top", variant: "top", frames: 1, preview: { building: true } },
    { name: "glow-lights", tag: "lamps", variant: "lamps", glow: true, frames: 1, preview: {tint: "variant"} },
    // The ramps hide different sections of the lower lamp circle. Each mask still serves
    // both power colours; the arch is identical across all layouts.
    ...["single", "double"].map(mode => ({name: `glow-lights-${mode}`, tag: `lamps-${mode}`,
      variant: `lamps-${mode}`, glow: true, frames: 1, preview: {variant: mode, tint: "variant"}})),
    { name: "glow-lights-high", tag: "lamps-high", variant: "lamps-high", glow: true, frames: 1, preview: {tint: "variant"} },
    // Field locks are amber independently of power status. Ramp geometry occludes the
    // lower locks on the track layouts; the upper locks are common to all three.
    ...["", "-single", "-double", "-high"].map(suffix => ({name: `glow-locks${suffix}`, tag: `locks${suffix}`,
      variant: `locks${suffix}`, frames: 1, glow: true, preview: {variant: ["-single", "-double"].includes(suffix)
        ? suffix.slice(1) : ["active", "opening", "closing", "passage", "alarm"]}})),
    // The console's screens and status strip, plain white: the game cuts out each light and tints it
    // by what it shows (CONSOLE_LIGHTS in prototypes/entities.lua).
    { name: "console", tag: "console", variant: "console", frames: 1, webgl: true, preview: {variant: "active"} },
    // Where the corner devices show, plain white: stargate-devices-bake.mjs cuts them out of the
    // finished pictures with it, for the layer the game sorts with other entities, then deletes it.
    { name: "devices-mask", tag: "devices-mask", variant: "devices-mask", frames: 1, webgl: true, preview: {variant: "none"} },
    { name: "chevrons-left", tag: "chevrons", variant: "chevrons-left", frames: 1, preview: {variant: "left"} },
    { name: "chevrons-right", tag: "chevrons", variant: "chevrons-right", frames: 1, preview: {variant: "right"} },
    // One track strip for every layout, frozen or not: the game draws it over `main` or `frost` on
    // each lane (the centre one, or 2 tiles either side for two tracks). Rails do not freeze.
    // It carries the shadow the track throws on the floor (render.js shadowOf, shadowOn); not on the
    // ring, whose darkening would land in the wrong place on a lane 2 tiles off centre.
    { name: "track", tag: "ramp", variant: "ramp-single", frames: 1, shadowOf: "main", shadowOn: "floor", preview: {variant: "frozen-single"} },
    { name: "frost", tag: "frost", variant: "frost", frames: 1, preview: {variant: "frozen", building: true} },
    { name: "top-frozen", tag: "top-frozen", variant: "top-frozen", frames: 1, preview: {variant: "frozen", building: true} },
    // The veil, open, forming, and collapsing, each drawn twice in game: a back veil under every
    // entity and a front one over them all, each its cover (normal blending; unlit, so WebGL in both
    // renderers) and its light (lib/stargate-parts.js veilFront).
    { name: "cover-veil-back", tag: "veil-depth", variant: "back", frames: 1, webgl: true, preview: { variant: "active", order: 998 } },
    { name: "glow-veil-back", tag: "veil", glow: true, variant: "back", frames: VEIL_FRAMES, halfRes: true, preview: { variant: "active", order: 999 } },
    { name: "cover-veil-front", tag: "veil-depth", variant: "front", frames: 1, webgl: true, preview: { variant: "active", order: 1001 } },
    { name: "glow-veil-front", tag: "veil", glow: true, variant: "front", frames: VEIL_FRAMES, halfRes: true, preview: { variant: "active", order: 1002 } },
    // One train carriage passing the veil, drawn by scripts/railway.lua at its lane, 16 frames at 4 ticks (half-res).
    { name: "glow-splash", tag: "veil", glow: true, variant: "splash", frames: SPLASH_FRAMES, span: 0.5, halfRes: true },
  ],
  export: "stargate/graphics/entity/stargate/stargate",
  // The portal surface is a separate asset. Hull-only renders retain its shipped
  // crop and alignment.
  reuseEffects: ["cover-veil-back", "glow-veil-back", "cover-veil-front", "glow-veil-front", "glow-splash"],
  // The passage preview uses a fixed character splash and whoosh at each end of the trip.
  sounds: {
    states: [{ variants: ["active", "opening", "passage"], enter: "repo:stargate/resources/audio/stargate-open.ogg", leave: "repo:stargate/resources/audio/stargate-close.ogg" }],
    cues: [
      { variant: "passage", at: 0, file: "repo:stargate/resources/audio/stargate-person-1.ogg" },
      { variant: "passage", at: 0, file: "repo:stargate/resources/audio/stargate-wagon-1.ogg" },
      { variant: "passage", at: 0.5, file: "repo:stargate/resources/audio/stargate-person-2.ogg" },
      { variant: "passage", at: 0.5, file: "repo:stargate/resources/audio/stargate-wagon-2.ogg" }
    ]
  },
  // Nauvis grass around the gate in the preview, with the construction stages beside it; render
  // stargate-site and stargate-stage1 to stargate-stage5 before this model.
  // grass-1.png holds sixteen 4x4-tile variants in the row at y = 320.
  ground: { file: "factorio:base/graphics/terrain/grass-1.png", y: 320, size: 256, count: 16 },
  references: [
    { model: "stargate-site", label: "Construction site (first phase)" },
    { model: "stargate-stage1", label: "Phase 2" },
    { model: "stargate-stage2", label: "Phase 3" },
    { model: "stargate-stage3", label: "Phase 4" },
    { model: "stargate-stage4", label: "Phase 5" },
    { model: "stargate-stage5", label: "Phase 6" },
    {
      label: "Vanilla Fusion Reactor (6x6), for scale",
      tiles: [6, 6],
      layers: [
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-shadow.png", width: 542, height: 346, shift: [40 / 32, 9.5 / 32], blend: "shadow" },
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-main.png", width: 444, height: 456, shift: [1 / 32, -5.5 / 32], blend: "normal" },
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-glow.png", width: 396, height: 428, shift: [1.5 / 32, -11 / 32], blend: "additive" }
      ]
    }
  ],

  async build() {
    const root = await build({ state: "complete", tracks: [...TRACK_LANES.single, ...TRACK_LANES.double] });
    const lamp = root.userData.lights;
    root.userData.darkLamp = new THREE.MeshStandardMaterial({color: 0x15191c, roughness: 1, metalness: 0, envMapIntensity: 0});
    root.userData.unlitWhite = new THREE.MeshBasicMaterial({color: 0xffffff, toneMapped: false});
    root.userData.whiteLamp = new THREE.MeshStandardMaterial({emissive: 0xffffff, emissiveIntensity: lamp.emissiveIntensity, emissiveMap: lamp.emissiveMap});
    setBase(root, null);
    return root;
  },
  setVariant: setBase,

  animate(root, t) {
    const variant = String(root.userData.variant);
    if (variant === "passage") drawPassage(root, t / 2);
    else if (variant === "splash") drawSplash(root, t * 2);
    else drawVeil(root, t % 1);
  }
};
