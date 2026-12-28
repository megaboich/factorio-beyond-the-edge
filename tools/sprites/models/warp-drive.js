// Warp Drive: an 8x8 platform-only drive core, the size of the space platform hub. Units are tiles;
// x east, y up, z south.
//
// A tall core column on a battered octagonal plinth: a quartz tube between two heavy injector caps,
// caged by six dark ribs. Inside, five segmented magnetic rings turn around a needle-thin core
// of electric charge. Four corner discharge spikes are fed by armoured conduits, and liquid-helium
// pumps, capacitor banks, and heat sinks fill the deck. Every glow layer is full resolution.
//
// The hull (`main`, one static frame) never moves. Everything that changes with the drive's state
// is an overlay the game swaps at runtime (warp-drive/scripts/visuals.lua):
// - interior: the glass tube, rings, nozzles, and core thread, one shared loop (frame 0 for
//   standby; warp plays it at 2x speed). glow-<state>: core plasma, ring nodes, spike tips, deck
//   glow, and the warp shock ring. lamps: status lamps, always on.
// States (variants):
// - standby: rings still, a black core thread in a faint icy halo.
// - charge: alternate rings counter-rotate and injectors fire into a pulsing plasma column, in
//   neutral light the game tints pink-electric while charging and green while detecting tachyons, and
//   speeds up and brightens with level.
// - warp: starts on warp entry. Waves cascade down the column around flickering filaments, and
//   once per loop a shock ring leaves the core, reaching the building's edge just as the game's
//   ship-wide shockwave starts there. The game adds electric arcs from the spikes to the column
//   (scripts/arcs.lua).
import * as THREE from "three";
import { random, textured } from "../lib/textures.js";
import { beam, faceted, part, tube } from "../lib/geometry.js";
import { BALL_HEIGHT, Rig, ROUND_DEPTH, WEAR } from "../lib/machines.js";

const TAU = Math.PI * 2;
const ELEVATION = 50;
// One building loop is LOOP frames; game speeds are in warp-drive/scripts/visuals.lua.
const LOOP = 16;
const LAMPS_FRAMES = 8;
// A loop of LOOP frames lasts 64 ticks at 0.25 frames per tick.
// Preview states. The game draws charging and tachyon detection from one neutral "charge"
// render, tinted with these colours (warp-drive/scripts/visuals.lua).
const STATES = ["standby", "detecting", "charging", "warp"];
const CHARGE_TINTS = { detecting: [0.35, 1, 0.5], charging: [1, 0.4, 0.95] };
// Warp's shock ring leaves the core at the start of each loop and eases out to the building's
// edge by tick 46 of 64, when the game sends its ship-wide shockwave from that edge
// (warp-drive/scripts/shockwaves.lua), so on warp entry the first ring hands straight off to it.
const SHOCK_LAUNCH = 0;
const SHOCK_ARRIVE = 46 / 64;
// Ring turn per loop, in segments: charging at its base speed (the game plays it from half to double
// speed), and warp, which matches a full charge.
const CHARGING_TURN = 2;
const WARP_TURN = 4;

const HALF = 3.9; // half the deck's width, the collision box's edge
const BASE = 0.32; // top of the deck plate
const DAIS = 0.64; // top of the plinth's upper tier
const SEGMENTS = 16;
const SEGMENT = TAU / SEGMENTS;
const PROJECTOR = 2.45; // corner discharge spike offset on each axis
// The warp shock ring fades at the building's 4-tile edge, where the game's rings take over
// (warp-drive/scripts/shockwaves.lua).
const SHOCK_REACH = 3.91;
const DIAGONALS = [[-1, -1], [1, -1], [-1, 1], [1, 1]];
// The round core (caps, column, rings, cooling ring, and their light) is squashed front to
// back to this fraction. The renderer keeps ground tiles square so the footprint matches the
// game's grid, which would otherwise draw every flat circle as a circle; vanilla art draws them as
// ovals about this tall. Duplicated in warp-field.js (the shockwave ring).
// The core column, from the earlier design, raised onto the taller plinth (old dais top 0.43).
const LIFT = DAIS - 0.43;
const CAP_BOTTOM = 0.89 + LIFT; // top of the lower injector cap
const TUBE_BOTTOM = 1.07 + LIFT;
const TUBE_TOP = 4.89 + LIFT;
const TUBE_RADIUS = 1.07;
const RIB_RADIUS = 1.18;
const RIBS = 6;
const CAP_RADIUS = 1.38;
const RINGS = 5;
const RING_Y = 1.58 + LIFT - 0.69 / 2; // half a ring step lower than the earlier design
const RING_STEP = 0.69;
const RING_RADIUS = 0.73;
const CORE_BOTTOM = 1.42 + LIFT;
const CORE_TOP = 4.53 + LIFT;
const CORE_MID = (CORE_BOTTOM + CORE_TOP) / 2;
const SPIKE_TOP = BASE + 1.95;

// Near-white shades for the shared charge sheet, which the game tints pink-electric or green.
const CHARGE_PALETTE = { core: 0xffffff, mid: 0xb8c0cc, deep: 0x6c7480, tunnel: 0x9aa0aa, accent: 0xd8dde4 };
const COLORS = {
  icy: 0x9fe8ff,
  white: 0xe4ecff,
  cobalt: 0x5b84ff,
  deep: 0x2b4cff,
  azure: 0x39b8ff,
  electric: 0x3d7dff,
  violet: 0x8a5cff
};

const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};
const mix = (a, b, t) => a + (b - a) * t;
/** A bump that rises over [a, b] and falls over [c, d]. */
const pulse = (a, b, c, d, x) => smoothstep(a, b, x) * (1 - smoothstep(c, d, x));

/** A canvas texture from `fn(u, v)` returning [r, g, b] in 0–1 (u and v run 0–1). */
function canvasTexture(width, height, fn, repeat = false) {
  const image = new ImageData(width, height);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const [r, g, b] = fn((x + 0.5) / width, 1 - (y + 0.5) / height);
      image.data.set([r * 255, g * 255, b * 255, 255], (y * width + x) * 4);
    }
  }
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  canvas.getContext("2d").putImageData(image, 0, 0);
  const texture = new THREE.CanvasTexture(canvas);
  if (repeat) texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
  return texture;
}

export default {
  tiles: [8, 8],
  height: 7,
  elevation: ELEVATION,
  // See docs/dev/sprite-modeling.md, Contrast.
  grade: { layers: ["main", "interior"], fine: 0.5, mid: 0.35, shadows: 0.65, toe: 22, floorShare: 0.2 },
  frames: 1,
  loop: LOOP,
  // A LOOP-frame loop lasts 64 ticks in game: 15 frames per second.
  fps: 15,
  export: "warp-drive/graphics/entity/warp-drive/warp-drive",
  // Space platforms are always in daylight.
  night: false,
  variants: STATES,
  variantColors: CHARGE_TINTS,
  labels: { variant: "State", idle: "Placement preview" },
  shadowVariant: "shadow",
  layers: [
    { name: "lamps", tag: "lamp", glow: true, frames: LAMPS_FRAMES, span: 2, preview: {} },
    // One shared interior ring/rotor loop serves every state (frame 0 is stationary standby; warp plays it at 2x speed).
    { name: "interior", tag: "interior", variant: "charge", frames: LOOP, preview: {} },
    { name: "glow-standby", tags: ["interior", "energy"], glow: true, variant: "standby", frames: LOOP, span: 2, preview: { variant: "standby" } },
    // One neutral sheet for charging and tachyon detection; the game tints it pink-electric or green.
    { name: "glow-charge", tags: ["interior", "energy"], glow: true, variant: "charge", frames: LOOP, preview: { variant: ["detecting", "charging"], tint: "variant" } },
    { name: "glow-warp", tags: ["interior", "energy"], glow: true, variant: "warp", frames: LOOP, preview: { variant: "warp" } }
  ],
  references: [
    {
      label: "Vanilla Fusion Reactor (6x6), for style",
      tiles: [6, 6],
      layers: [
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-shadow.png", width: 542, height: 346, shift: [40 / 32, 9.5 / 32], blend: "shadow" },
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-main.png", width: 444, height: 456, shift: [1 / 32, -5.5 / 32], blend: "normal" },
        { file: "factorio:space-age/graphics/entity/fusion-reactor/fusion-reactor-glow.png", width: 396, height: 428, shift: [1.5 / 32, -11 / 32], blend: "additive" }
      ]
    }
  ],

  build() {
    const root = new THREE.Group();
    const state = {
      variant: null, lamps: [], rings: [], energy: [], interior: [], effects: {}, spikes: [], pools: []
    };
    root.userData = state;
    const rand = random(7);

    // Paints, metals, and wear follow docs/dev/sprite-modeling.md, so the drive matches vanilla and the Stargate.
    const worn = (material, wear) => { material.userData.wear = wear; return material; };
    const m = {
      // Tread plate (0.13-tile lozenges), and riveted plates let into the deck.
      plinth: textured({ color: 0x5f5d56, tread: 6, bump: 6, grime: 0.15, scratches: 0.4, variation: 0.03, scale: 0.8, metalness: 0.55, roughness: 0.6, seed: 57, wear: WEAR.kerb }),
      plinthTier: textured({ color: 0x69665e, tread: 6, bump: 6, grime: 0.15, scratches: 0.35, variation: 0.03, scale: 0.8, metalness: 0.5, roughness: 0.58, seed: 59, wear: WEAR.kerb }),
      inlay: textured({ color: 0x3d3d3c, panels: 1, offset: 0.5, seam: 4, studs: 3, grime: 0.3, scratches: 0.4, scale: 1.1, metalness: 0.6, roughness: 0.48, seed: 5, wear: WEAR.dark }),
      // The injector caps and pedestals: blue-gray enamel in riveted panels.
      cap: textured({ color: 0x4d6070, panels: 1, offset: [0, 0.5], seam: 4, studs: 3, grime: 0.2, scratches: 0.3, scale: 1.1, metalness: 0.15, roughness: 0.38, seed: 76, wear: WEAR.paint }),
      plate: textured({ color: 0x62615e, panels: 1, offset: 0.5, seam: 4, grime: 0.2, scratches: 0.3, scale: 1, metalness: 0.62, roughness: 0.45, seed: 77, wear: WEAR.steel }),
      olive: textured({ color: 0x4d4f3c, grime: 0.2, scratches: 0.3, scale: 1.1, metalness: 0.15, roughness: 0.4, seed: 78, wear: WEAR.paint }),
      brass: worn(new THREE.MeshStandardMaterial({ color: 0x7a6236, metalness: 0.75, roughness: 0.35 }), { grime: 0.5, edge: 0.4, bevel: 0.012 }),
      valveRed: worn(new THREE.MeshStandardMaterial({ color: 0x8a2c20, roughness: 0.45, metalness: 0.2 }), { grime: 0.45, edge: 0.45, bevel: 0.01 }),
      rib: textured({ color: 0x38393b, panels: 1, offset: 0.5, seam: 3, grime: 0.3, scratches: 0.4, scale: 0.9, metalness: 0.6, roughness: 0.46, seed: 37, wear: { ...WEAR.dark, edge: 0.6 } }),
      dark: textured({ color: 0x373737, grime: 0.3, scratches: 0.4, scale: 1.1, metalness: 0.6, roughness: 0.48, seed: 39, wear: WEAR.dark }),
      trim: textured({ color: 0x7c7a75, grime: 0.25, scratches: 0.35, scale: 0.9, metalness: 0.7, roughness: 0.36, seed: 41, wear: WEAR.steel }),
      grating: textured({ color: 0x403b34, holes: 12, grime: 0.4, scale: 1.2, metalness: 0.6, roughness: 0.5, seed: 45, wear: WEAR.dark }),
      // The liquid-helium tanks and lines: off-white insulated paint.
      frost: textured({ color: 0x9c9787, grime: 0.2, scratches: 0.2, scale: 1, metalness: 0.1, roughness: 0.36, seed: 91, wear: WEAR.paint }),
      pipe: textured({ color: 0x908e89, grime: 0.25, scratches: 0.35, scale: 0.8, metalness: 0.7, roughness: 0.35, seed: 49, wear: WEAR.steel }),
      enamel: textured({ color: 0x545f66, grime: 0.2, scratches: 0.3, scale: 1.3, metalness: 0.15, roughness: 0.38, seed: 79, wear: WEAR.paint }),
      ceramic: textured({ color: 0xcfc4a6, grime: 0.25, scratches: 0.15, scale: 1, metalness: 0.05, roughness: 0.35, seed: 89, wear: { grime: 0.5, bevel: 0.015 } }),
      spike: textured({ color: 0x968d74, grime: 0.3, scratches: 0.15, scale: 1, metalness: 0.05, roughness: 0.35, seed: 90, wear: { grime: 0.6, bevel: 0.015 } }),
      cable: worn(new THREE.MeshStandardMaterial({ color: 0x1b1a1a, roughness: 0.45, metalness: 0.1 }), { grime: 0.5, bevel: 0.004 })
    };
    const glass = (color, opacity, order) => {
      const material = new THREE.MeshStandardMaterial({ color, roughness: 0.3, metalness: 0, transparent: true, opacity, depthWrite: false, envMapIntensity: 1 });
      material.userData.renderOrder = order;
      return material;
    };
    const tagged = (material, tag) => {
      material.userData.tag = tag;
      return material;
    };

    // Soft-light textures. Shells around the axis fade towards their silhouette (cylinder u = 0
    // faces south, the camera), and towards their ends; discs fade from the centre.
    const shellAlpha = canvasTexture(128, 64, (u, v) => {
      const a = Math.pow(Math.max(0, Math.cos(u * TAU)), 0.9) * smoothstep(0, 0.12, v) * smoothstep(0, 0.12, 1 - v);
      return [a, a, a];
    });
    const radial = canvasTexture(64, 64, (u, v) => {
      const d = Math.min(1, Math.hypot(u - 0.5, v - 0.5) * 2);
      const a = Math.pow(1 - d, 2);
      return [a, a, a];
    });
    // Cascade bands: bright electric-blue fronts with violet wakes, repeating vertically.
    const bands = canvasTexture(8, 128, (u, v) => {
      const s = (v * 3) % 1;
      const front = Math.pow(1 - s, 6);
      const wake = Math.pow(1 - s, 1.6) * 0.45;
      const blue = new THREE.Color(COLORS.electric);
      const violet = new THREE.Color(COLORS.violet);
      return [blue.r * front + violet.r * wake + 0.08, blue.g * front + violet.g * wake + 0.06, blue.b * front + violet.b * wake + 0.18];
    }, true);
    // A pressure wave: a bright rim that fades towards the centre of a flat disc.
    const wave = canvasTexture(128, 128, (u, v) => {
      const d = Math.hypot(u - 0.5, v - 0.5) * 2;
      const a = smoothstep(0.7, 0.94, d) * (1 - smoothstep(0.94, 1, d));
      return [a, a, a];
    });

    /** An additive-only light material: glow layers capture it, every lit layer hides it. */
    const energy = ({ color = COLORS.icy, opacity = 1, map = null, alpha = null, side = THREE.FrontSide } = {}) => {
      const material = new THREE.MeshStandardMaterial({
        color: 0x000000, emissive: color, emissiveIntensity: 1, emissiveMap: map, alphaMap: alpha,
        transparent: true, opacity, depthWrite: false, side, roughness: 1, metalness: 0
      });
      return tagged(material, "energy");
    };
    /** A lit part of the overlays: drawn by the interior layers and, if emissive, the glow layers. */
    const interior = (material) => {
      state.interior.push(material);
      return tagged(material, "interior");
    };
    /** A small light that blinks `cycles` times per two loops (the lamp layer's span). */
    const lamp = (parent, geometry, color, position, { cycles = 1, phase = 0, duty = 0.5, on = 3, off = 0.1 } = {}) => {
      const material = tagged(new THREE.MeshStandardMaterial({ color: 0x1c1c1c, emissive: color, emissiveIntensity: off, roughness: 0.3 }), "lamp");
      state.lamps.push({ material, cycles, phase, duty, on, off });
      return part(parent, geometry, material, position);
    };
    // Steady light of the shared machine parts (lib/machines.js), in the lamps' layer.
    const steady = tagged(new THREE.MeshStandardMaterial({ color: 0x0c2b33, emissive: 0x60e0ff, emissiveIntensity: 1.4, roughness: 0.4 }), "lamp");
    state.lamps.push({ material: steady, cycles: 1, phase: 0, duty: 1, on: 1.4, off: 1.4 });
    const rig = new Rig({ glow: steady, enamel: m.enamel, drum: m.frost, ceramic: m.ceramic });
    const { hose, copper: winding, copperDark, red, yellow, cobalt, black, bright } = rig.m;
    /** A flat glowing disc on the deck, for light spilling from the core. */
    const pool = (radius, y) => {
      const mesh = part(root, new THREE.CircleGeometry(radius, 48), energy({ alpha: radial }), [0, y, 0], [-Math.PI / 2, 0, 0]);
      state.pools.push(mesh);
      return mesh;
    };
    /** A camera-facing soft glow disc (the camera looks down at the model's elevation). */
    const halo = (parent, radius, position) => part(parent, new THREE.CircleGeometry(radius, 32), energy({ alpha: radial }), position, [-THREE.MathUtils.degToRad(ELEVATION), 0, 0]);
    /** A soft vertical light shell around the core axis. */
    const shell = (parent, radius, bottom, top, options = {}) =>
      part(parent, new THREE.CylinderGeometry(radius, radius, top - bottom, 48, 1, true), energy({ alpha: shellAlpha, ...options }), [0, (bottom + top) / 2, 0]);

    // Battered steel foundation: the chamfered outline tapers inward from a heavy footing to the
    // deck plate, like the sloped skirts of vanilla Space Age buildings; fasteners mark its rim.
    const h = HALF;
    // A regular octagon (all eight sides equal), like the Growth Facility's regular hexagon, so the
    // plinth reads as one shape with the round core instead of a square slab with clipped corners.
    const c = h * 2 / (2 + Math.SQRT2);
    const outlineAt = (inset) => {
      const k = h - inset, ck = c * (1 - inset / h);
      return [[-k + ck, -k], [k - ck, -k], [k, -k + ck], [k, k - ck], [k - ck, k], [-k + ck, k], [-k, k - ck], [-k, -k + ck]];
    };
    /** A closed sloped band between two matching outlines (x, z rings) at heights y0 and y1. */
    const loft = (lower, upper, y0, y1) => {
      const points = [];
      for (let i = 0; i < lower.length; i++) {
        const j = (i + 1) % lower.length;
        const a = new THREE.Vector3(lower[i][0], y0, lower[i][1]), b = new THREE.Vector3(lower[j][0], y0, lower[j][1]);
        const d = new THREE.Vector3(upper[j][0], y1, upper[j][1]), e = new THREE.Vector3(upper[i][0], y1, upper[i][1]);
        points.push(a, e, d, a, d, b);
      }
      const top = upper.map(([x, z]) => new THREE.Vector3(x, y1, z));
      for (let i = 1; i < top.length - 1; i++) points.push(top[0], top[i + 1], top[i]);
      // Face every triangle outward (sides away from the axis, the top upward) whatever the
      // outline's winding, since the shared materials only draw front faces.
      for (let i = 0; i < points.length; i += 3) {
        const [p, q, r] = points.slice(i, i + 3);
        const n = q.clone().sub(p).cross(r.clone().sub(p));
        const mid = p.clone().add(q).add(r).divideScalar(3);
        const out = i < lower.length * 6 ? n.x * mid.x + n.z * mid.z : n.y;
        if (out < 0) [points[i + 1], points[i + 2]] = [r, q];
      }
      const geometry = new THREE.BufferGeometry().setFromPoints(points);
      geometry.computeVertexNormals();
      return geometry;
    };
    // Battered two-tier plinth: a heavy footing, a sloped skirt up to the deck, and a second sloped
    // tier carrying the core column, like the Growth Facility's hexagonal plinth.
    part(root, loft(outlineAt(0), outlineAt(0.04), 0, 0.08), m.dark);
    part(root, loft(outlineAt(0.04), outlineAt(0.26), 0.08, BASE - 0.05), m.plinth);
    part(root, loft(outlineAt(0.26), outlineAt(0.3), BASE - 0.05, BASE), m.plinth);
    part(root, loft(outlineAt(0.95), outlineAt(1.02), BASE, BASE + 0.05), m.dark);
    part(root, loft(outlineAt(1.02), outlineAt(1.24), BASE + 0.05, DAIS - 0.04), m.plinthTier);
    part(root, loft(outlineAt(1.24), outlineAt(1.28), DAIS - 0.04, DAIS), m.plinthTier);
    // Relief on the plinth, radiating from the core instead of a square grid: raised seam strips
    // across the deck on the sixteen radial lines, a ring seam halfway out, and raised ribs down
    // the upper tier's sloped skirt. The octagon's apothem at inset d is HALF - d.
    for (let k = 0; k < 16; k++) {
      const a = (k + 0.5) * TAU / 16;
      // Distance to the octagon's edge along this ray, from the nearer of its two facing sides.
      const reach = (inset) => (h - inset) / Math.cos(((a + Math.PI / 8) % (Math.PI / 4)) - Math.PI / 8);
      const from = reach(1.0) + 0.05, to = reach(0.3) - 0.06;
      const seam = part(root, new THREE.BoxGeometry(0.045, 0.02, to - from), m.trim,
        [Math.sin(a) * (from + to) / 2, BASE + 0.008, Math.cos(a) * (from + to) / 2]);
      seam.rotation.y = a;
      const r0 = reach(1.02), r1 = reach(1.24);
      const rib = part(root, new THREE.BoxGeometry(0.09, Math.hypot(r0 - r1, DAIS - BASE - 0.09), 0.05), m.cap,
        [Math.sin(a) * (r0 + r1) / 2, (BASE + 0.05 + DAIS - 0.04) / 2, Math.cos(a) * (r0 + r1) / 2]);
      rib.rotation.set(Math.atan2(r0 - r1, DAIS - BASE - 0.09), a, 0, "YXZ");
    }
    part(root, loft(outlineAt(0.62), outlineAt(0.64), BASE, BASE + 0.018), m.inlay);
    // Riveted edge plates on the sloped skirt, between the fasteners.
    for (const side of [-1, 1]) for (const offset of [-0.75, 0.75]) {
      for (const [x, z, ry] of [[offset, side * (h - 0.33), 0], [side * (h - 0.33), offset, Math.PI / 2]]) {
        const plate = part(root, new THREE.BoxGeometry(1.1, 0.05, 0.16), m.plate, [x, 0.12, z]);
        plate.rotation.set(0, ry, 0);
      }
    }
    for (const side of [-1, 1]) for (const offset of [-1.1, 0, 1.1])
      for (const [x, z] of [[offset, side * (h - 0.26)], [side * (h - 0.26), offset]])
        part(root, new THREE.CylinderGeometry(0.055, 0.065, 0.045, 6), m.trim, [x, BASE + 0.02, z]);

    // Children added between these marks form the round core; the deck, corner projectors,
    // conduits, and circuit terminal keep their grid positions.
    const round = [];
    let roundFrom = root.children.length;

    // Dais: two cast steps with a machined lip and a grating ring.
    part(root, new THREE.CylinderGeometry(2.3, 2.3, 0.02, 64), m.grating, [0, DAIS + 0.01, 0]);
    // Floor details between the rib buttresses: bolted access hatches with grab handles, alternating
    // with small junction boxes that feed short cable runs into the lower cap.
    for (let k = 0; k < 6; k++) {
      const a = k * TAU / 6;
      const at = (r, y) => [Math.sin(a) * r, y, Math.cos(a) * r];
      if (k % 2 === 0) {
        part(root, new THREE.BoxGeometry(0.46, 0.035, 0.34), m.plate, at(2.0, DAIS + 0.03)).rotation.y = a;
        part(root, new THREE.BoxGeometry(0.2, 0.03, 0.03), m.trim, at(2.12, DAIS + 0.06)).rotation.y = a;
      } else {
        const box = part(root, new THREE.BoxGeometry(0.3, 0.16, 0.22), m.olive, at(2.05, DAIS + 0.09));
        box.rotation.y = a;
        part(root, new THREE.BoxGeometry(0.32, 0.03, 0.24), m.dark, at(2.05, DAIS + 0.18)).rotation.y = a;
        tube(root, [at(1.95, DAIS + 0.06), at(1.82, DAIS + 0.03), at(CAP_RADIUS + 0.3, DAIS + 0.06)], 0.03, m.cable, 8);
      }
    }

    /**
     * A box strut from radius `r0` at height `y0` up to radius `r1` at `y1`, along the radial plane
     * at angle `a`, leaning in or out with the slope between them.
     */
    const strut = (parent, a, r0, y0, r1, y1, width, depth, material) => {
      const length = Math.hypot(r1 - r0, y1 - y0);
      const mesh = part(parent, new THREE.BoxGeometry(width, length, depth), material,
        [Math.sin(a) * (r0 + r1) / 2, (y0 + y1) / 2, Math.cos(a) * (r0 + r1) / 2]);
      mesh.rotation.set(Math.atan2(r1 - r0, y1 - y0), a, 0, "YXZ");
      return mesh;
    };

    // Lower injector cap: a battered cast collar flaring onto the plinth, and a lamp strip facing the camera.
    part(root, new THREE.CylinderGeometry(CAP_RADIUS + 0.07, CAP_RADIUS + 0.3, CAP_BOTTOM - DAIS, 64), m.cap, [0, (DAIS + CAP_BOTTOM) / 2, 0]);
    part(root, new THREE.TorusGeometry(CAP_RADIUS + 0.09, 0.05, 8, 64).rotateX(Math.PI / 2), m.trim, [0, CAP_BOTTOM, 0]);
    // Field winding round the collar, under the lip.
    for (let k = 0; k < 4; k++) part(root, new THREE.TorusGeometry(CAP_RADIUS + 0.115 + k * 0.028, 0.03, 8, 96).rotateX(Math.PI / 2), k % 2 ? copperDark : winding, [0, CAP_BOTTOM - 0.075 - k * 0.055, 0]);
    part(root, new THREE.CylinderGeometry(TUBE_RADIUS + 0.11, TUBE_RADIUS + 0.2, TUBE_BOTTOM - CAP_BOTTOM, 64), m.dark, [0, (CAP_BOTTOM + TUBE_BOTTOM) / 2, 0]);
    for (let k = 0; k < 5; k++) {
      const a = -0.36 + k * 0.18;
      lamp(root, new THREE.BoxGeometry(0.09, 0.06, 0.04), [0x60e0ff, 0x60e0ff, 0x7dff9a, 0x60e0ff, 0x60e0ff][k],
        [Math.sin(a) * (CAP_RADIUS + 0.26), DAIS + 0.17, Math.cos(a) * (CAP_RADIUS + 0.26)], { cycles: 4, phase: k * 0.13, duty: 0.7, on: 1.6, off: 0.5 }).rotation.set(-0.42, a, 0, "YXZ");
    }

    // Structural ribs, turned half a step so the camera looks into the core between two of them.
    // Each leans in about 6° from a sloped buttress up to the upper cap, so the cage tapers like
    // a cooling tower instead of standing as a straight cylinder.
    const RIB_FOOT = RIB_RADIUS + 0.45;
    for (let i = 0; i < RIBS; i++) {
      const a = Math.PI / RIBS + (i * TAU) / RIBS;
      strut(root, a, RIB_FOOT, DAIS + 0.1, RIB_RADIUS, TUBE_TOP + 0.18, 0.13, 0.21, m.rib);
      strut(root, a, RIB_FOOT + 0.12, DAIS + 0.4, RIB_RADIUS + 0.12, TUBE_TOP - 0.09, 0.17, 0.04, m.rib);
      // Sloped cast buttress under the rib's foot, with a bolted olive cheek plate and a brass anchor.
      strut(root, a, RIB_FOOT + 0.3, DAIS + 0.02, RIB_FOOT - 0.04, DAIS + 0.5, 0.24, 0.36, m.dark);
      strut(root, a, RIB_FOOT + 0.26, DAIS + 0.1, RIB_FOOT + 0.02, DAIS + 0.44, 0.27, 0.05, m.olive);
      part(root, new THREE.CylinderGeometry(0.06, 0.075, 0.05, 6), m.brass, [Math.sin(a) * (RIB_FOOT + 0.4), DAIS + 0.03, Math.cos(a) * (RIB_FOOT + 0.4)]);
      // Rib clamp at the top, where the cage meets the upper cap.
      part(root, new THREE.BoxGeometry(0.27, 0.14, 0.36), m.dark, [Math.sin(a) * (RIB_RADIUS + 0.05), TUBE_TOP + 0.04, Math.cos(a) * (RIB_RADIUS + 0.05)]).rotation.y = a;
      // Mid-height tension band clamp riding the leaning rib.
      const midY = (DAIS + TUBE_TOP) / 2 + 0.3, midR = mix(RIB_FOOT, RIB_RADIUS, (midY - DAIS - 0.1) / (TUBE_TOP + 0.08 - DAIS));
      part(root, new THREE.BoxGeometry(0.24, 0.1, 0.3), m.dark, [Math.sin(a) * (midR + 0.04), midY, Math.cos(a) * (midR + 0.04)]).rotation.y = a;
    }

    // Upper injector cap, crown, and beacon mast.
    const capTop = TUBE_TOP + 0.55;
    part(root, new THREE.CylinderGeometry(TUBE_RADIUS + 0.11, TUBE_RADIUS + 0.2, 0.18, 64), m.dark, [0, TUBE_TOP + 0.09, 0]);
    part(root, new THREE.CylinderGeometry(CAP_RADIUS - 0.06, CAP_RADIUS + 0.12, capTop - TUBE_TOP - 0.18, 64), m.cap, [0, (TUBE_TOP + 0.18 + capTop) / 2, 0]);
    part(root, new THREE.TorusGeometry(CAP_RADIUS + 0.05, 0.05, 8, 64).rotateX(Math.PI / 2), m.trim, [0, TUBE_TOP + 0.18, 0]);
    part(root, new THREE.CylinderGeometry(0.93, CAP_RADIUS, 0.27, 64), m.cap, [0, capTop + 0.13, 0]);
    // Low armoured crown: a squat faceted housing under a grated vent, instead of a dome.
    part(root, faceted(new THREE.CylinderGeometry(0.5, 0.6, 0.3, 8)), m.dark, [0, capTop + 0.42, 0]);
    part(root, faceted(new THREE.CylinderGeometry(0.52, 0.52, 0.04, 8)), m.trim, [0, capTop + 0.58, 0]);
    part(root, new THREE.CylinderGeometry(0.4, 0.4, 0.02, 32), m.grating, [0, capTop + 0.6, 0]);
    for (let i = 0; i < RIBS; i++) {
      const a = Math.PI / RIBS + (i * TAU) / RIBS;
      part(root, new THREE.BoxGeometry(0.18, capTop - TUBE_TOP - 0.09, 0.2), m.rib, [Math.sin(a) * (CAP_RADIUS + 0.05), (TUBE_TOP + 0.18 + capTop) / 2, Math.cos(a) * (CAP_RADIUS + 0.05)]).rotation.y = a;
    }
    // Crown machinery: cooling fins on the neck, a bolt ring on the crown plate, and six
    // field-coil housings (machined steel drums in dark cradles) between the cage ribs.
    for (const y of [capTop + 0.33, capTop + 0.42, capTop + 0.51]) {
      part(root, new THREE.CylinderGeometry(0.68, 0.68, 0.035, 32), m.trim, [0, y, 0]);
    }
    for (let k = 0; k < 16; k++) {
      const a = (k + 0.5) * TAU / 16;
      part(root, new THREE.CylinderGeometry(0.035, 0.045, 0.04, 6), m.trim, [Math.sin(a) * 1.12, capTop + 0.17, Math.cos(a) * 1.12]);
    }
    for (let i = 0; i < 6; i++) {
      const a = i * TAU / 6;
      const at = (r, y) => [Math.sin(a) * r, y, Math.cos(a) * r];
      part(root, new THREE.BoxGeometry(0.4, 0.1, 0.26), m.dark, at(0.98, capTop + 0.22)).rotation.y = a + Math.PI / 2;
      part(root, new THREE.CylinderGeometry(0.11, 0.11, 0.36, 16), m.pipe, at(0.98, capTop + 0.33)).rotation.set(0, a, Math.PI / 2, "YXZ");
      for (const s of [-1, 1]) {
        const band = part(root, new THREE.CylinderGeometry(0.12, 0.12, 0.035, 16), m.dark, [0, 0, 0]);
        band.position.set(Math.sin(a) * 0.98 + Math.cos(a) * s * 0.12, capTop + 0.33, Math.cos(a) * 0.98 - Math.sin(a) * s * 0.12);
        band.rotation.set(0, a, Math.PI / 2, "YXZ");
      }
      part(root, new THREE.CylinderGeometry(0.035, 0.045, 0.07, 8), m.brass, at(0.98, capTop + 0.47));
    }
    // Wiring: a pair of cables down each cage rib, one either side of it. Each leaves the crown,
    // follows the crown plate's slope just above its surface, rounds the cap's edge through a brass
    // clamp, runs down the cap's side, and joins the rib at its top clamp.
    const plateY = (r) => capTop + 0.27 - ((r - 0.93) / (CAP_RADIUS - 0.93)) * 0.27;
    for (let i = 0; i < RIBS; i++) {
      const rib = Math.PI / RIBS + (i * TAU) / RIBS;
      for (const side of [-1, 1]) {
        const a = rib + side * 0.11;
        const at = (r, y) => [Math.sin(a) * r, y, Math.cos(a) * r];
        tube(root, [at(0.6, capTop + 0.36), at(0.8, capTop + 0.31), at(0.95, plateY(0.95) + 0.05), at(1.15, plateY(1.15) + 0.05),
          at(1.33, plateY(1.33) + 0.05), at(1.44, capTop + 0.0), at(1.5, capTop - 0.12), at(CAP_RADIUS + 0.16, (TUBE_TOP + capTop) / 2),
          at(RIB_RADIUS + 0.2, TUBE_TOP + 0.12)], 0.026, side < 0 ? black : [red, winding, yellow][i % 3], 40);
      }
      part(root, new THREE.BoxGeometry(0.32, 0.07, 0.12), m.brass, [Math.sin(rib) * 1.45, capTop + 0.02, Math.cos(rib) * 1.45]).rotation.y = rib;
    }
    part(root, new THREE.TorusGeometry(0.66, 0.035, 6, 48).rotateX(Math.PI / 2), m.cable, [0, capTop + 0.3, 0]);

    round.push([roundFrom, root.children.length]);

    // Discharge spikes in the corners: insulated columns that bleed off static charge, with brass
    // ball terminals the glow layers light. In warp the game draws electric arcs from them to the column
    // (warp-drive/scripts/arcs.lua).
    const globeScale = Math.sin(THREE.MathUtils.degToRad(ELEVATION));
    const ball = (radius) => new THREE.SphereGeometry(radius, 32, 20).scale(1, globeScale, globeScale);
    for (const [sx, sz] of DIAGONALS) {
      const x = sx * PROJECTOR;
      const z = sz * PROJECTOR;
      // The spikes stand outside the squashed core group, so their round parts are squashed here.
      const round = (geometry) => geometry.scale(1, 1, ROUND_DEPTH);
      // Battered round pedestal: a cast footing ring, a sloped collar, and a bolt circle.
      part(root, round(new THREE.CylinderGeometry(0.62, 0.66, 0.08, 32)), m.dark, [x, BASE + 0.04, z]);
      part(root, round(new THREE.CylinderGeometry(0.4, 0.58, 0.26, 32)), m.cap, [x, BASE + 0.21, z]);
      part(root, round(new THREE.CylinderGeometry(0.4, 0.42, 0.05, 32)), m.trim, [x, BASE + 0.43, z]);
      for (let k = 0; k < 6; k++) {
        const a = (k + 0.5) * TAU / 6;
        part(root, new THREE.CylinderGeometry(0.045, 0.055, 0.05, 6), m.trim, [x + Math.sin(a) * 0.52, BASE + 0.1, z + Math.cos(a) * 0.52 * ROUND_DEPTH]);
      }
      part(root, round(new THREE.CylinderGeometry(0.11, 0.24, SPIKE_TOP - BASE - 0.3, 16)), m.dark, [x, (BASE + 0.3 + SPIKE_TOP) / 2, z]);
      for (let k = 0; k < 4; k++) {
        const y = BASE + 0.62 + k * 0.32;
        const r = mix(0.36, 0.24, k / 3);
        // A ceramic shed on a dark neck, in a steel grading ring.
        part(root, round(new THREE.CylinderGeometry(r * 0.72, r, 0.075, 32)), m.spike, [x, y + 0.02, z]);
        part(root, round(new THREE.CylinderGeometry(r * 0.99, r * 0.94, 0.03, 32)), m.trim, [x, y - 0.03, z]);
        part(root, round(new THREE.CylinderGeometry(r * 0.52, r * 0.62, 0.2, 32)), m.rib, [x, y + 0.13, z]);
      }
      // A steel cap and a copper corona ring under the ball, and the primary winding on the pedestal.
      part(root, round(new THREE.CylinderGeometry(0.13, 0.19, 0.1, 32)), m.pipe, [x, SPIKE_TOP - 0.1, z]);
      part(root, new THREE.TorusGeometry(0.17, 0.035, 12, 40).rotateX(Math.PI / 2).scale(1, BALL_HEIGHT, ROUND_DEPTH), winding, [x, SPIKE_TOP - 0.03, z]);
      for (let k = 0; k < 3; k++) part(root, new THREE.TorusGeometry(0.455 - k * 0.03, 0.03, 8, 48).rotateX(Math.PI / 2).scale(1, 1, ROUND_DEPTH), k % 2 ? copperDark : winding, [x, BASE + 0.27 + k * 0.05, z]);
      part(root, ball(0.19), m.brass, [x, SPIKE_TOP + 0.12, z]);
      // Drawn after the warp shock ring (renderOrder 9 over 8): the glow layers blend normally, so
      // the ring's rim passing in front of the rear tips would otherwise replace their light.
      const tipLight = energy();
      tipLight.userData.renderOrder = 9;
      const tip = part(root, ball(0.195), tipLight, [x, SPIKE_TOP + 0.12, z]);
      lamp(root, new THREE.BoxGeometry(0.08, 0.05, 0.03), 0x7dff9a, [x, BASE + 0.16, z + 0.48], { cycles: 1, phase: (sx + sz + 2) * 0.12, duty: 0.8, on: 1.6, off: 0.4 });
      state.spikes.push({ tip, position: new THREE.Vector3(x, SPIKE_TOP + 0.12, z) });
    }

    // Armoured feed conduits from the lower injector cap to each spike.
    for (const [sx, sz] of DIAGONALS) {
      const d = [sx / Math.SQRT2, sz / Math.SQRT2];
      const at = (r, y) => [d[0] * r, y, d[1] * r];
      const corner = PROJECTOR * Math.SQRT2;
      const ease = (points) => points.map(([x, y, z], i) => [x, y, z * (ROUND_DEPTH + (1 - ROUND_DEPTH) * (i / (points.length - 1)))]);
      const points = ease([at(CAP_RADIUS + 0.3, DAIS + 0.3), at(2.45, DAIS + 0.4), at(3.05, BASE + 0.5), at(corner - 0.38, BASE + 0.4)]);
      rig.hose(hose, points, 0.145, 0.1);
      const curve = new THREE.CatmullRomCurve3(points.map((p) => new THREE.Vector3(...p)));
      for (const t of [0.0, 0.5, 1.0]) {
        const collar = part(root, new THREE.CylinderGeometry(0.175, 0.175, 0.09, 24), m.trim, curve.getPoint(t).toArray());
        collar.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), curve.getTangent(t));
      }
    }

    roundFrom = root.children.length;
    // Liquid-helium cooling: a ring main around the dais, four manifold pumps, and feeds into the
    // lower cap.
    part(root, new THREE.TorusGeometry(2.95, 0.06, 8, 96).rotateX(Math.PI / 2), m.dark, [0, BASE + 0.27, 0]);
    for (let i = 0; i < 4; i++) {
      const a = (i * TAU) / 4;
      const g = new THREE.Group();
      g.position.set(Math.sin(a) * 3.29, BASE, Math.cos(a) * 3.29);
      g.rotation.y = a;
      root.add(g);
      // Sloped manifold housing on a wider footing, with a brass valve bonnet and red handwheel.
      part(g, faceted(new THREE.CylinderGeometry(0.42, 0.54, 0.37, 4, 1, false, Math.PI / 4)).scale(1.12, 1, 0.72), m.dark, [0, 0.19, 0]);
      part(g, faceted(new THREE.CylinderGeometry(0.44, 0.46, 0.04, 4, 1, false, Math.PI / 4)).scale(1.12, 1, 0.72), m.trim, [0, 0.39, 0]);
      // The pumps sit in the squashed core group, so their upright round parts are already ovals. The
      // front and back ones lie east to west, where the camera would draw them 1.3 times too thick.
      const lying = (r, length) => new THREE.CylinderGeometry(r, r, length, 32).scale(i % 2 ? 1 : BALL_HEIGHT, 1, 1);
      part(g, lying(0.19, 0.55), m.frost, [-0.16, 0.59, 0], [0, 0, Math.PI / 2]);
      for (const x of [-0.36, 0.04]) part(g, lying(0.205, 0.04), m.dark, [x, 0.59, 0], [0, 0, Math.PI / 2]);
      part(g, lying(0.21, 0.07), m.pipe, [0.13, 0.59, 0], [0, 0, Math.PI / 2]);
      part(g, new THREE.CylinderGeometry(0.16, 0.16, 0.44, 32), m.frost, [0.29, 0.63, 0]);
      part(g, new THREE.SphereGeometry(0.16, 32, 12, 0, TAU, 0, Math.PI / 2).scale(1, BALL_HEIGHT, 1), m.frost, [0.29, 0.85, 0]);
      for (const y of [0.56, 0.8]) part(g, new THREE.CylinderGeometry(0.17, 0.17, 0.035, 32), m.dark, [0.29, y, 0]);
      // Large red handwheel on a raised brass bonnet: rim, two crossed spokes, and a hub.
      part(g, new THREE.CylinderGeometry(0.045, 0.075, 0.2, 16), m.brass, [-0.16, 0.8, 0]);
      const wheel = part(g, new THREE.TorusGeometry(0.18, 0.03, 10, 40).rotateX(Math.PI / 2), m.valveRed, [-0.16, 0.92, 0]);
      for (const turn of [0, Math.PI / 2]) part(wheel, new THREE.BoxGeometry(0.34, 0.03, 0.03), m.valveRed).rotation.y = turn;
      part(wheel, new THREE.CylinderGeometry(0.05, 0.05, 0.06, 10), m.brass);
      lamp(g, new THREE.BoxGeometry(0.11, 0.05, 0.03), 0x60e0ff, [-0.22, 0.27, 0.28], { cycles: 6, phase: i * 0.21, duty: 0.5, on: 2 });
      tube(root, [
        [Math.sin(a) * 3.07, BASE + 0.55, Math.cos(a) * 3.07], [Math.sin(a) * 2.62, BASE + 0.62, Math.cos(a) * 2.62],
        [Math.sin(a) * 2.0, DAIS + 0.36, Math.cos(a) * 2.0], [Math.sin(a) * (CAP_RADIUS + 0.2), DAIS + 0.4, Math.cos(a) * (CAP_RADIUS + 0.2)]
      ], 0.06, m.frost, 24);
    }

    round.push([roundFrom, root.children.length]);

    // Circuit terminal south-west of the dais; its insulator tips carry the circuit wires
    // (red east, green west: warp-drive/prototypes/entities.lua).
    part(root, new THREE.BoxGeometry(0.44, 0.44, 0.3), m.dark, [-1.38, BASE + 0.22, 3.33]);
    part(root, new THREE.BoxGeometry(0.48, 0.04, 0.34), m.trim, [-1.38, BASE + 0.46, 3.33]);
    for (const [x, color] of [[-1.29, 0xc0392b], [-1.47, 0x2e9e4f]]) {
      part(root, new THREE.CylinderGeometry(0.03, 0.04, 0.27, 10), m.pipe, [x, BASE + 0.62, 3.33]);
      part(root, new THREE.SphereGeometry(0.04, 12, 8), new THREE.MeshStandardMaterial({ color, roughness: 0.4 }), [x, BASE + 0.76, 3.33]);
    }
    lamp(root, new THREE.BoxGeometry(0.07, 0.04, 0.03), 0xffb020, [-1.38, BASE + 0.27, 3.49], { cycles: 3, duty: 0.4 });

    // Deck machinery in the gaps between the pumps and projectors, so no bare plate shows:
    // capacitor banks (three olive cans with brass caps on a sloped skid) at the back and sides, and
    // heat-sink fin stacks at the front sides. Each feeds the dais through a dark cable bundle.
    const skid = (x, z, along, width) => {
      const g = new THREE.Group();
      g.position.set(x, BASE, z);
      g.rotation.y = along;
      root.add(g);
      part(g, faceted(new THREE.CylinderGeometry(0.42, 0.52, 0.1, 4, 1, false, Math.PI / 4)).scale(width, 1, 0.62), m.dark, [0, 0.05, 0]);
      return g;
    };
    const capacitorBank = (x, z, along, cableTo) => {
      const g = skid(x, z, along, 1.55);
      // Outside the squashed core group: squash the cans front to back in world space (ROUND_DEPTH).
      const can = (geometry) => (along ? geometry.scale(ROUND_DEPTH, 1, 1) : geometry.scale(1, 1, ROUND_DEPTH));
      // Superconducting capacitor cans in the Stargate's style: a steel body on a dark tungsten
      // foot collar, two cryostat ribs, a lit charge band, and a ceramic insulator stack with a
      // steel terminal, joined by a dark busbar.
      for (const dx of [-0.36, 0, 0.36]) {
        const r = 0.155, base = 0.1, height = 0.42;
        part(g, can(new THREE.CylinderGeometry(r + 0.025, r + 0.04, 0.07, 16)), m.dark, [dx, base + 0.035, 0]);
        part(g, can(new THREE.CylinderGeometry(r, r, height, 32)), m.enamel, [dx, base + height / 2, 0]);
        for (const f of [0.3, 0.55]) part(g, can(new THREE.CylinderGeometry(r + 0.012, r + 0.012, 0.025, 16)), m.plate, [dx, base + height * f, 0]);
        lamp(g, can(new THREE.CylinderGeometry(r + 0.006, r + 0.006, 0.04, 16)), 0x60e0ff, [dx, base + height * 0.8, 0], { cycles: 1, duty: 1, on: 1.4, off: 1.4 });
        part(g, can(new THREE.CylinderGeometry(r * 0.75, r, 0.04, 16)), m.plate, [dx, base + height + 0.02, 0]);
        for (let k = 0; k < 3; k++) part(g, can(new THREE.CylinderGeometry(0.065, 0.075, 0.03, 12)), m.ceramic, [dx, base + height + 0.06 + k * 0.045, 0]);
        part(g, new THREE.CylinderGeometry(0.035, 0.035, 0.06, 8), m.pipe, [dx, base + height + 0.19, 0]);
      }
      part(g, new THREE.BoxGeometry(0.8, 0.035, 0.05), m.dark, [0, 0.73, 0]);
      lamp(g, new THREE.BoxGeometry(0.07, 0.04, 0.03), 0x7dff9a, [0.55, 0.16, 0.2], { cycles: 2, phase: (x + z) * 0.07 % 1, duty: 0.7, on: 1.6, off: 0.4 });
      tube(root, [[x, BASE + 0.1, z], [mix(x, cableTo[0], 0.5), BASE + 0.05, mix(z, cableTo[1], 0.5)], [cableTo[0], BASE + 0.12, cableTo[1]]], 0.05, m.cable, 16);
    };
    const heatSink = (x, z, along, cableTo, fins = 7, finHeight = 0.26) => {
      const g = skid(x, z, along, 1.35);
      part(g, faceted(new THREE.CylinderGeometry(0.34, 0.42, 0.18, 4, 1, false, Math.PI / 4)).scale(1.4, 1, 0.6), m.cap, [0, 0.19, 0]);
      const pitch = 0.9 / (fins - 1);
      for (let k = 0; k < fins; k++) part(g, new THREE.BoxGeometry(0.035, finHeight, 0.4), m.trim, [-0.45 + k * pitch, 0.28 + finHeight / 2, 0]);
      beam(g, new THREE.Vector3(-0.5, 0.28 + finHeight * 0.9, 0), new THREE.Vector3(0.5, 0.28 + finHeight * 0.9, 0), 0.025, m.dark, 6);
      tube(root, [[x, BASE + 0.12, z], [mix(x, cableTo[0], 0.5), BASE + 0.06, mix(z, cableTo[1], 0.5)], [cableTo[0], BASE + 0.12, cableTo[1]]], 0.045, m.cable, 16);
    };
    for (const side of [-1, 1]) {
      capacitorBank(side * 1.6, -3.38, 0, [side * 0.9, -2.15]);
      capacitorBank(side * 3.38, -1.5, Math.PI / 2, [side * 2.6, -1.2]);
    }
    heatSink(-3.38, 1.5, Math.PI / 2, [-2.6, 1.2]);
    // A coolant tank faces the heat sink across the deck, and the transformer that feeds the
    // injectors stands at the front.
    rig.at(3.36, BASE, 1.5).cryostat(1.35, 0.23);
    const TRANSFORMER = [1.4, 3.3], TRANSFORMER_SIZE = 0.72;
    const feed = rig.round(TRANSFORMER[0], BASE, TRANSFORMER[1]);
    feed.matrix.scale(new THREE.Vector3(TRANSFORMER_SIZE, TRANSFORMER_SIZE, TRANSFORMER_SIZE));
    feed.transformer();
    // A breaker lamp on the transformer's skid.
    lamp(root, new THREE.BoxGeometry(0.07, 0.04, 0.03), 0xffb020, [1.98, BASE + 0.1, 3.62], { cycles: 3, phase: 0.4, duty: 0.5 });
    // Leads from the bushings to the lower cap and the nearest spike, and a tray of control wires to the circuit terminal.
    const bushing = (k) => [TRANSFORMER[0] + k * 0.48 * TRANSFORMER_SIZE, BASE + 1.33 * TRANSFORMER_SIZE, TRANSFORMER[1]];
    rig.wire(red, [bushing(-1), [0.92, BASE + 0.82, 2.9], [0.76, BASE + 0.66, 2.4], [0.72, DAIS + 0.3, 1.72], [0.68, DAIS + 0.34, 1.22]], 0.026);
    rig.wire(yellow, [bushing(0), [1.3, BASE + 0.7, 2.85], [1.14, BASE + 0.5, 2.4], [1.02, DAIS + 0.2, 1.68], [0.94, DAIS + 0.32, 1.1]], 0.024);
    rig.wire(black, [bushing(1), [1.98, BASE + 0.8, 3.1], [2.2, BASE + 0.66, 2.92], [2.32, BASE + 0.5, 2.72]], 0.026);
    rig.tray([-1.12, BASE + 0.03, 3.36], [0.7, BASE + 0.03, 3.36], 0.2, 8);
    for (const side of [-1, 1]) {
      // From each capacitor bank to the spike beside it, and along the deck to the conduit's foot.
      rig.wire(side < 0 ? yellow : red, [[side * 1.96, BASE + 0.76, -3.38], [side * 2.14, BASE + 0.74, -3.2], [side * 2.3, BASE + 0.5, -2.95], [side * 2.4, BASE + 0.46, -2.78]], 0.022);
      rig.wire(side < 0 ? red : winding, [[side * 3.38, BASE + 0.76, -1.86], [side * 3.3, BASE + 0.7, -2.1], [side * 3.0, BASE + 0.5, -2.3], [side * 2.84, BASE + 0.46, -2.4]], 0.022);
      rig.loom([black, red, yellow, cobalt], [[side * 3.1, BASE + 0.14, -1.1], [side * 2.78, BASE + 0.06, -0.9], [side * 2.6, BASE + 0.3, -0.72], [side * 2.3, DAIS + 0.05, -0.62], [side * 1.72, DAIS + 0.12, -0.5]], 6, 0.05, 0.016);
      rig.hose(hose, [[side * 3.2, BASE + 0.34, side > 0 ? 0.9 : 1.0], [side * 2.9, BASE + 0.42, 0.95], [side * 2.55, BASE + 0.46, 1.05], [side * 2.1, DAIS + 0.12, 1.0], [side * 1.6, DAIS + 0.2, 0.72]], 0.055, 0.045);
    }

    rig.flush(root);
    roundFrom = root.children.length;
    // Overlay contents. The quartz tube with glare streaks.
    const quartz = interior(glass(0xcfe8ff, 0.16, 4));
    part(root, new THREE.CylinderGeometry(TUBE_RADIUS, TUBE_RADIUS, TUBE_TOP - TUBE_BOTTOM, 64, 1, true), quartz, [0, (TUBE_BOTTOM + TUBE_TOP) / 2, 0]);
    const glare = interior(new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.22, depthWrite: false, side: THREE.DoubleSide }));
    glare.userData.renderOrder = 6;
    for (const [start, width] of [[-0.62, 0.16], [-0.38, 0.05], [0.5, 0.05]]) {
      part(root, new THREE.CylinderGeometry(TUBE_RADIUS + 0.01, TUBE_RADIUS + 0.01, (TUBE_TOP - TUBE_BOTTOM) * 0.9, 6, 1, true, start, width), glare, [0, (TUBE_BOTTOM + TUBE_TOP) / 2, 0]);
    }

    // Injector nozzles at both ends of the collision chamber, and the core thread between them.
    const nozzle = interior(m.trim.clone());
    part(root, new THREE.CylinderGeometry(0.06, 0.3, CORE_BOTTOM - TUBE_BOTTOM, 24), nozzle, [0, (TUBE_BOTTOM + CORE_BOTTOM) / 2, 0]);
    part(root, new THREE.CylinderGeometry(0.3, 0.06, TUBE_TOP - CORE_TOP, 24), nozzle, [0, (CORE_TOP + TUBE_TOP) / 2, 0]);
    const thread = part(root, new THREE.CylinderGeometry(0.03, 0.03, CORE_TOP - CORE_BOTTOM, 12), interior(new THREE.MeshStandardMaterial({ color: 0x030405, roughness: 0.15, metalness: 0.2 })), [0, CORE_MID, 0]);
    state.thread = thread;

    // Magnetic rings: SEGMENTS identical coil segments, each with a clamp and a node lamp at its
    // end, so turning a ring by whole segments repeats seamlessly.
    const copper = interior(new THREE.MeshStandardMaterial({ color: 0xa0623a, metalness: 0.9, roughness: 0.38 }));
    const clamp = interior(new THREE.MeshStandardMaterial({ color: 0x3a3f46, metalness: 0.7, roughness: 0.5 }));
    const node = interior(new THREE.MeshStandardMaterial({ color: 0x182030, emissive: COLORS.icy, emissiveIntensity: 0.4, roughness: 0.3 }));
    state.node = node;
    const segment = new THREE.TorusGeometry(RING_RADIUS, 0.08, 10, 8, SEGMENT * 0.86).rotateX(Math.PI / 2).scale(1, 0.85, 1);
    for (let k = 0; k < RINGS; k++) {
      const ring = new THREE.Group();
      ring.position.y = RING_Y + k * RING_STEP;
      root.add(ring);
      for (let s = 0; s < SEGMENTS; s++) {
        const holder = new THREE.Group();
        holder.rotation.y = s * SEGMENT;
        ring.add(holder);
        part(holder, segment.clone(), copper);
        const mid = SEGMENT * 0.43;
        part(holder, new THREE.BoxGeometry(0.07, 0.16, 0.22), clamp, [Math.cos(mid) * RING_RADIUS, 0, -Math.sin(mid) * RING_RADIUS]).rotation.y = mid;
        const end = SEGMENT * 0.93;
        part(holder, new THREE.BoxGeometry(0.04, 0.11, 0.18), node, [Math.cos(end) * RING_RADIUS, 0, -Math.sin(end) * RING_RADIUS]).rotation.y = end;
      }
      // Alternate rings counter-rotate while charging and in warp.
      state.rings.push({ ring, direction: k % 2 ? -1 : 1, y: ring.position.y });
    }

    // Energy effects, shown per state by setVariant().
    const fx = state.effects;
    fx.halo = [[0.06, 1.4], [0.13, 0.55], [0.23, 0.22]].map(([r, intensity]) => ({ mesh: shell(root, r, CORE_BOTTOM, CORE_TOP), intensity }));
    fx.plasma = [[0.1, COLORS.white], [0.18, COLORS.cobalt], [0.3, COLORS.deep], [0.46, COLORS.deep]].map(([r, color]) => ({ mesh: shell(root, r, CORE_BOTTOM - 0.09, CORE_TOP + 0.09, { color }), r }));
    fx.jets = [[TUBE_BOTTOM + 0.27, 1], [TUBE_TOP - 0.27, -1]].map(([y, dir]) => {
      const length = 0.89;
      const geometry = new THREE.ConeGeometry(0.14, length, 16, 1, true).translate(0, -length / 2, 0);
      if (dir > 0) geometry.rotateX(Math.PI);
      return { mesh: part(root, geometry, energy({ color: COLORS.white, opacity: 0.7, side: THREE.DoubleSide }), [0, y, 0]), dir };
    });
    fx.jetHalos = [CORE_BOTTOM, CORE_TOP].map((y) => halo(root, 0.49, [0, y, 0]));
    // The spatial lens: camera-facing rings that shrink towards a vanishing point at the core.
    fx.tunnel = Array.from({ length: 6 }, () => part(root, new THREE.TorusGeometry(1, 0.03, 6, 64), energy({ color: COLORS.violet }), [0, CORE_MID, 0], [-THREE.MathUtils.degToRad(50), 0, 0]));
    fx.column = shell(root, 0.11, CORE_BOTTOM - 0.04, CORE_TOP + 0.04, { color: COLORS.white });
    fx.cascade = [[0.23, 1.0], [0.43, 0.6], [0.66, 0.3]].map(([r, intensity], k) => {
      const map = bands.clone();
      map.repeat.set(1, 2 - (k % 2) * 0.5);
      return { mesh: shell(root, r, CORE_BOTTOM - 0.09, CORE_TOP + 0.09, { color: 0xffffff, map }), map, intensity };
    });
    // Filaments are posed per frame by replacing their geometry; the meshes exist from the start so
    // render.js sees them when it swaps materials for each layer.
    fx.lightningMaterial = energy({ color: 0xd8d0ff });
    fx.bolts = Array.from({ length: 3 }, () => {
      const bolt = part(root, new THREE.BufferGeometry(), fx.lightningMaterial);
      bolt.renderOrder = 7;
      return bolt;
    });
    fx.flash = halo(root, 1.96, [0, CORE_MID, 0]);
    fx.shock = part(root, new THREE.CircleGeometry(1, 64), energy({ color: COLORS.white, alpha: wave, side: THREE.DoubleSide }), [0, CORE_MID, 0], [-Math.PI / 2, 0, 0]);
    fx.shock.material.userData.renderOrder = 8;
    pool(3.82, BASE + 0.01);
    pool(2.31, DAIS + 0.025);
    pool(CAP_RADIUS, CAP_BOTTOM + 0.01);
    round.push([roundFrom, root.children.length]);

    // Move the round core into a squashed group; rings keep turning inside it, so they sweep ovals.
    const core = new THREE.Group();
    core.scale.z = ROUND_DEPTH;
    const children = [...root.children];
    for (const [from, to] of round) for (const child of children.slice(from, to)) core.add(child);
    root.add(core);

    root.traverse((object) => {
      if (!object.isMesh) return;
      if (object.material.userData.renderOrder) object.renderOrder = object.material.userData.renderOrder;
      if (object.material.userData.tag === "energy") state.energy.push(object);
    });
    return root;
  },

  /**
   * Shows one state's overlay contents, `"shadow"` (the solid interior, for the shadow pass), or
   * just the hull (`null`).
   */
  setVariant(root, name) {
    const state = root.userData;
    state.variant = name;
    const inside = name !== null;
    root.traverse((object) => {
      if (!object.isMesh) return;
      const tag = object.material.userData.tag;
      if (tag === "interior") object.visible = inside;
      if (tag === "energy") object.visible = inside && name !== "shadow";
    });
  },

  // `t` counts loops: 0 to 2 for standby and the lamps, 0 to 1 while charging and in warp.
  animate(root, t) {
    const state = root.userData;
    const { variant, lamps, rings, effects: fx, node, pools } = state;
    for (const lamp of lamps) {
      lamp.material.emissiveIntensity = ((t / 2) * lamp.cycles + lamp.phase) % 1 < lamp.duty ? lamp.on : lamp.off;
    }
    if (!variant || variant === "shadow") {
      for (const ring of rings) ring.ring.rotation.y = 0;
      return;
    }

    const set = (mesh, color, intensity, opacity = mesh.material.opacity) => {
      mesh.visible = intensity > 0.002;
      mesh.material.emissive.set(color);
      mesh.material.emissiveIntensity = intensity;
      mesh.material.opacity = opacity;
    };
    const hide = (...meshes) => meshes.forEach((mesh) => (mesh.visible = false));
    hide(...fx.halo.map((e) => e.mesh), ...fx.plasma.map((e) => e.mesh), ...fx.jets.map((e) => e.mesh), ...fx.jetHalos,
      ...fx.tunnel, ...fx.cascade.map((e) => e.mesh), fx.column, fx.flash, fx.shock, ...fx.bolts);
    state.thread.visible = true;

    let ringAngle = () => 0;
    let nodeColor = COLORS.icy;
    let nodeLevel = () => 0.4;
    let tip = { color: COLORS.icy, level: 0.15 };
    let poolLevel = { color: COLORS.icy, level: 0.12 };

    const plasma = (scale, intensity, palette) => fx.plasma.forEach(({ mesh }, k) => {
      mesh.scale.set(scale, 1, scale);
      set(mesh, [palette.core, palette.mid, palette.deep, palette.deep][k], intensity * [1.6, 0.9, 0.5, 0.25][k]);
    });
    const cascade = (level, speed = 2) => fx.cascade.forEach(({ mesh, map, intensity }) => {
      map.offset.y = (t * speed) % 1;
      set(mesh, 0xffffff, level * intensity * 3);
    });
    const lightning = (count, level, seed) => {
      const r = random(seed);
      for (const [n, bolt] of fx.bolts.entries()) {
        if (n >= count) break;
        const points = [];
        const angle = r() * TAU;
        for (let j = 0; j <= 12; j++) {
          const f = j / 12;
          const reach = 0.07 + 0.2 * Math.sin(f * Math.PI);
          const a = angle + (r() - 0.5) * 1.6;
          points.push(new THREE.Vector3(Math.sin(a) * reach * r(), mix(CORE_BOTTOM, CORE_TOP, f), Math.cos(a) * reach * r()));
        }
        bolt.geometry.dispose();
        bolt.geometry = new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points), 48, 0.016, 6);
        bolt.visible = true;
      }
      fx.lightningMaterial.emissiveIntensity = level;
    };

    if (variant === "standby") {
      // A stasis-locked thread in a faint icy halo that breathes once over the two-loop span.
      const breath = 0.85 + 0.15 * Math.sin(Math.PI * t);
      fx.halo.forEach(({ mesh, intensity }) => set(mesh, COLORS.icy, intensity * breath));
      nodeLevel = () => 0.35;
      tip = { color: COLORS.icy, level: 0.18 };
      poolLevel = { color: COLORS.icy, level: 0.18 * breath };
    } else if (variant === "charge") {
      // Neutral light: the game tints this sheet pink-electric while charging and green while detecting.
      const palette = CHARGE_PALETTE;
      ringAngle = (ring) => ring.direction * t * CHARGING_TURN * SEGMENT;
      const beat = 0.5 + 0.5 * Math.sin(TAU * 2 * t);
      plasma(1.1 + 0.2 * beat, 1.3 + 0.6 * beat, palette);
      fx.jets.forEach(({ mesh }, k) => {
        mesh.scale.set(1, 0.45 + 0.2 * Math.sin(TAU * (4 * t + k * 0.5)) ** 2, 1);
        set(mesh, palette.core, 2, 0.8);
      });
      fx.jetHalos.forEach((mesh) => set(mesh, palette.accent, 1.3 + 0.5 * beat, 0.9));
      // Infinite depth: each ring halves in size per loop and the next takes its place.
      fx.tunnel.forEach((mesh, k) => {
        const depth = k + t;
        const size = 0.89 * Math.pow(0.55, depth);
        mesh.scale.set(size, size * 1.45, size);
        set(mesh, palette.tunnel, 1.4 * smoothstep(0, 0.6, depth) * (1 - smoothstep(4, 5.5, depth)));
      });
      nodeColor = palette.accent;
      nodeLevel = (ring) => 1.6 + 0.8 * Math.max(0, Math.sin(TAU * (2 * t + ring.y * 0.39)));
      tip = { color: palette.accent, level: 0.55 };
      poolLevel = { color: palette.accent, level: 0.6 + 0.2 * beat };
    } else if (variant === "warp") {
      // The loop starts on warp entry. Alternate rings counter-rotate at the speed of a full charge,
      // waves cascade down the column around flickering filaments, and once per loop a shock ring
      // leaves the core, reaching the building's edge at SHOCK_ARRIVE, where the game's
      // ship-wide ring takes over.
      ringAngle = (ring) => ring.direction * t * WARP_TURN * SEGMENT;
      state.thread.visible = false;
      cascade(1);
      set(fx.column, COLORS.white, 1.6 + 0.3 * Math.sin(TAU * 4 * t));
      lightning(3, 2.2, 500 + Math.round(t * LOOP));
      const f = t % 1;
      if (f >= SHOCK_LAUNCH && f <= SHOCK_ARRIVE) {
        const spread = smoothstep(0, 1, (f - SHOCK_LAUNCH) / (SHOCK_ARRIVE - SHOCK_LAUNCH));
        fx.shock.scale.setScalar(mix(TUBE_RADIUS, SHOCK_REACH, spread));
        set(fx.shock, COLORS.azure, 0.9 * (1 - spread), 1);
      }
      nodeColor = COLORS.violet;
      nodeLevel = (ring) => 1.6 + 1.2 * Math.pow(0.5 + 0.5 * Math.cos(TAU * (2 * t + ring.y / 1.24)), 3);
      tip = { color: COLORS.azure, level: 1.2 };
      poolLevel = { color: COLORS.violet, level: 0.75 };
    }

    for (const ring of rings) ring.ring.rotation.y = ringAngle(ring);
    // Every ring shares the node material, so the brightest ring sets it; per-ring levels average.
    node.emissive.set(nodeColor);
    node.emissiveIntensity = rings.reduce((sum, ring) => sum + nodeLevel(ring), 0) / rings.length;
    // The spike tips hold a steady glow in every state.
    for (const spike of state.spikes) set(spike.tip, tip.color, tip.level, 1);
    for (const mesh of pools) set(mesh, poolLevel.color, poolLevel.level, 1);
  }
};
