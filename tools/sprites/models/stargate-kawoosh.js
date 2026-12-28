// The opening burst ("kawoosh", lib/kawoosh.js) on the finished gate. The local preview and
// kawoosh-bake.mjs use this model's moving overlay and the veil's opacity on each frame.
//   node render.mjs stargate-kawoosh    then open out/stargate-kawoosh-preview.html
import { RING, RING_Z, VEIL_BACK, veilFront } from "../lib/stargate-parts.js";
import { FRAMES, FPS, PRESETS, createKawoosh, kawooshState, smooth } from "../lib/kawoosh.js";
import stargate from "./stargate.js";

// The dip is still visible at frame 39. Leave three frames of the actual pool before it loops.
const VEIL_ALPHA = Array.from({ length: FRAMES }, (_, f) => smooth(37, 45, f));
// The veil's plane (lib/stargate-parts.js VEIL_Z) and radius.
const VEIL_Z = RING_Z + 0.35, VEIL_R = RING.inner + 0.05;
const P = { ...PRESETS.vortex };
const cot = 1 / Math.tan(stargate.elevation * Math.PI / 180);

// The veil sets a minimum depth at the top of the opening. Keep the extra density of
// overlapping billows while the column is out, then ease back to the flat pool's depth.
function gateDepth({ data, width, height }, frame, tile) {
  const w = VEIL_ALPHA[frame];
  if (w === 1) {
    data.fill(0);
    return;
  }
  const { iris, flash, ext, settle } = kawooshState(P, frame / FPS);
  const mist = smooth(0, .58, ext);
  const radius = VEIL_R * tile, cy = height / 2 + (VEIL_Z - RING.cy * cot) * tile;
  const pool = smooth(.15, .52, settle);
  // One normal pass and one additive pass of the same sheet give the foam room to shine
  // brighter than its alpha, without storing a second copy of the whole moving column.
  for (let j = 0; j < height; j++) {
    const y = (cy - j - .5) / (radius * cot);
    const front = veilFront(y);
    const through = (1 - VEIL_BACK) * (1 - front);
    // Divide out the transmission of the two real covers as they take over on the return.
    const depth = 1 - through / ((1 - w * VEIL_BACK) * (1 - w * front));
    const column = smooth(.05, .4, ext) * smooth(0, -.55, y);
    // Attenuate the remaining view of the rails by 20% across the middle of the burst.
    // Follow the column out and back, leaving the ignition and flat veil at their own depth.
    const middle = .2 * mist * (1 - smooth(.36, .56, Math.abs(y)));
    // Ease the pale mist into the deeper blue of the pool, darkest near the upper rim.
    const shade = 1 - pool * (.07 + smooth(.15, .85, y) * .13);
    for (let i = 0; i < width; i++) {
      const k = (j * width + i) * 4;
      if (!data[k + 3]) continue;
      const x = (i + .5 - width / 2) / radius, r = Math.hypot(x, y);
      // Keep the white crest, its open centre and the flare. Feather the gradient down the
      // column below the ring so there is no circular cut across the extended mist.
      const mask = 1 - smooth(.965, 1 + .55 * column * (1 - smooth(.55, 1, Math.abs(x))), r);
      const crest = iris === null ? 0 : 1 - smooth(iris + .06, iris + .21, r);
      const flare = flash * (1 - smooth(.2, .76, Math.hypot(x, y + P.length * ext / cot)));
      const amount = mask * (1 - Math.max(crest, flare));
      // Outside the opening only thin existing spray. At the bevel the live covers feather
      // out, so clear the last mist there too, even where the upper cover is otherwise solid.
      const a = data[k + 3] / 255;
      const coverage = Math.min(depth, a + 1 - smooth(.97, 1, r));
      const veil = a + amount * (coverage - a);
      const density = veil + mist * Math.max(0, a - veil);
      const opacity = density + (1 - density) * middle * (1 - smooth(.68, .96, r));
      data[k + 3] = 255 * opacity * (1 - w * smooth(.94, .98, r));
      // Fade the pool's extra light in premultiplied space. The dense column already
      // carries its own highlights, so increasing its coverage must not bleach the foam.
      const light = 1 + (1 - mist) * amount * through * veil / opacity;
      for (let c = 0; c < 3; c++) data[k + c] *= .5 * light * shade;
    }
  }
}

export default {
  ...stargate,
  // Taller than the gate, so the canvas reaches the burst's tip about 16 tiles south of the ring.
  height: 12,
  frames: 1,
  loop: FRAMES,
  fps: FPS,
  variants: ["kawoosh"],
  variantColors: { kawoosh: [0.184, 0.824, 1] },
  labels: { variant: "State", idle: "Idle" },
  references: stargate.references.filter((ref) => !ref.model),
  layers: [
    { name: "main-single", tag: "base", variant: "base-single", frames: 1, preview: { building: true } },
    { name: "top", tag: "top", variant: "top", frames: 1, preview: { building: true, order: 1000 } },
    // Keep normal covers and additive lights separate until the very last frame.
    ...stargate.layers
      .filter((layer) => /^(cover|glow)-veil-(back|front)$/.test(layer.name))
      .map((layer) => ({ ...layer, preview: { ...layer.preview, variant: "kawoosh", opacity: VEIL_ALPHA } })),
    { name: "kawoosh", tag: "kawoosh", variant: "kawoosh", frames: FRAMES, webgl: true, halfRes: true,
      finish: gateDepth, preview: { variant: "kawoosh", order: 1000.5, gain: 2 } },
  ],
  export: null,
  reuseEffects: [],
  sounds: { states: [], cues: [{ variant: "kawoosh", at: 0, file: "repo:stargate/resources/audio/stargate-open.ogg" }] },

  async build() {
    const root = await stargate.build();
    const kawoosh = createKawoosh(P);
    // This is a normal-blended sprite. The renderer's unoccluded flag only skips occluders for
    // glow passes. Otherwise the deck cuts straight across the advancing flare.
    for (const m of [kawoosh.skin, kawoosh.cloud, kawoosh.flashMat, kawoosh.puffMat]) {
      m.userData.tag = "kawoosh";
      m.depthTest = false;
    }
    // An overlay of its own light: it takes and casts no building shadows.
    for (const mesh of [kawoosh.burst, kawoosh.core, kawoosh.lip, kawoosh.flash, kawoosh.puffMesh]) mesh.userData.unshadowed = mesh.userData.noCastShadow = true;
    kawoosh.group.scale.setScalar(VEIL_R);
    kawoosh.group.position.set(0, RING.cy, VEIL_Z);
    kawoosh.group.visible = false;
    root.add(kawoosh.group);
    root.userData.kawoosh = kawoosh;
    return root;
  },

  setVariant(root, name) {
    stargate.setVariant(root, name === "kawoosh" ? null : name);
    root.userData.kawoosh.group.visible = name === "kawoosh";
  },

  animate(root, t) {
    // The veil layers (variants "back" and "front") are drawn by the gate's own animation.
    if (!root.userData.kawoosh.group.visible) return stargate.animate(root, t);
    root.userData.kawoosh.update(kawooshState(P, t * FRAMES / FPS));
  },
};
