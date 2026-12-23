// Growth Facility: a 9x9 orbital greenhouse. Units are tiles; x east, y up, z south.
//
// A hexagonal hall on a plated plinth, with glass walls and a dirty glass roof over nineteen sci-fi
// cloning tanks in a honeycomb. The hex has flat north and south walls; pipe stubs carry the three
// fluid lanes (z = -2, 0, 2) from its slanted east and west walls to the footprint edge. Tanks and
// pumps fill the square footprint's corners.
//
// Variants: one per growth recipe, each a specimen that grows through its life stages: a Yumako
// tree, a Jellystem bearing Jellynuts, a Biter, or a Pentapod. Capsules are staggered so every stage
// is on show at once. Extra layers, drawn over the building in this order:
// - specimens-<variant>: one variant's specimens. Growth is slow, so these span SLOW building loops
//   in SPECIMEN_FRAMES frames; the game plays them slower than the building.
// - fluid: neutral cloudy fluid with bubbles, at building speed. The game tints it per recipe with
//   the matching VARIANT_COLORS entry.
// The game shows only the running recipe's layers (see spacelab/prototypes/entities.lua). Status
// lamps, consoles, grow lights, and the roof beacon form the untinted `glow-lights` layer.
import * as THREE from "three";
import { harvestFrame, harvestPose } from "../harvest-study.js";
import { clouds, noise, random, textured } from "../lib/textures.js";
import { beam, faceted, part, tube } from "../lib/geometry.js";
import { BALL_HEIGHT, Rig, ROUND_DEPTH, WEAR } from "../lib/machines.js";

const FRAMES = 16;
const FOG_LOOPS = 4;
// The hall is a hexagon with flat north and south walls and points east and west, so its bottom
// edge reads horizontal on screen. The three fluid lanes (x = ±4, z = -2, 0, 2) meet the slanted
// walls, and short pipe stubs carry them out to the footprint edge.
const R = 4.3; // east and west point distance
const FLAT = 4.05; // north and south wall distance
const Z_SCALE = FLAT / (R * Math.cos(Math.PI / 6));
const HEX_START = Math.PI / 6; // first corner at 30° from south, so faces 5 and 2 are south and north
const BASE = 0.1; // top of the ground plate / footing skirt
const DECK = 0.6; // top of the plinth, where the capsules stand
const EAVE = 2.40; // clears the overhead feed pipes at 2.30
const APEX = 2.86; // clears the vat hubs with a tapered industrial crown
// Outer glass walls incline inward by 11° from DECK to EAVE, giving a battered Factorio silhouette
// and a noticeably smaller roof while clearing every outer vat and overhead pipe drop.
const WALL_SLOPE = (11 * Math.PI) / 180;
const WALL_INSET = (EAVE - DECK) * Math.tan(WALL_SLOPE);
const LANES = [-2, 0, 2];
// Capsules: a honeycomb of rows with 3, 4, 5, 4, and 3 capsules, as large as the hall allows while
// the consoles and junction boxes still fit beside them. Capsule units: base radius 0.62.
const CAPSULE_SIZE = 1.02;
const SPACING = 1.49;
const ROWS = [3, 4, 5, 4, 3];
const GLASS_BOTTOM = 0.32;
const GLASS_TOP = 1.36;
const CAPSULE_TOP = 1.62; // capsule height above the deck at size 1, including the cap hub
const FLUID_BOTTOM = 0.34;
const FLUID_TOP = 1.3;
// Specimen groups are scaled by SPECIMEN_SCALE about the fluid's floor, so builders' y = -0.45
// always sits on the capsule floor whatever the scale.
const SPECIMEN_SCALE = 1.3;
const SPECIMEN_Y = FLUID_BOTTOM + 0.02 + 0.45 * SPECIMEN_SCALE;
// Each bubble rises this many times per building loop, plus 0–1 more, picked per bubble.
const BUBBLE_RISES = 2;
const BUBBLES_PER_CAPSULE = 4;
// A specimen's life cycle spans SLOW building loops, rendered in SPECIMEN_FRAMES frames.
const SLOW = 8;
const SPECIMEN_FRAMES = 32;
// Each tank is lit from a source in its base: `gradient` makes the tinted fluid glow brightest at the
// bottom and darken towards the surface and the glass, and `underlight` lights the specimens from
// below in the recipe's colour. Three additive glow layers, which the game tints per recipe, add
// light, each rendered at its VAT_GLOWS strength (tuned with the preview's sliders, which then
// start at 1):
// - glow-vat-bottom: the source, a disc on the tank floor, and a beam fading up the near glass.
// - glow-vat-top: the fluid surface around the lid, and a band fading down the near glass.
// A third glow, the far inside wall lit from below, was tried and dropped: it showed as a bright
// patch behind every specimen.
const LIGHTING = { gradient: true, underlight: true };
const VAT_GLOWS = { bottom: 1.4, top: 0.4 };
// Specimens are drawn after the fluid and the vat glows, so the light does not wash them out, as
// soft silhouettes: blurred by SILHOUETTE.blur sheet pixels, darkened to SILHOUETTE.shade, and at
// SILHOUETTE.alpha opacity, as if seen through the glowing liquid.
const SILHOUETTE = { blur: 1.5, shade: 0.55, alpha: 0.8 };
// Round parts (tanks, corner tanks, fans) are squashed front to back to ROUND_DEPTH. The
// renderer keeps ground tiles square so the footprint and pipes match the game's grid, which would
// otherwise draw every flat circle as a circle; vanilla art draws them as ovals about this tall.
// Offset each face from the outer vat centres by the projected radius of the oval base
// plus one inter-vat gap. Scaling the plinth hex would leave wider aisles on its diagonals.
const VAT_RADIUS = 0.625 * CAPSULE_SIZE;
const AISLE = SPACING - 2 * VAT_RADIUS;
const SIDE_X = Math.sqrt(3) / 2; // x component of the slanted wall's unit normal (z = 1/2)
const ROW_Z = SPACING * SIDE_X;
const HALL_Z = (ROWS.length - 1) / 2 * ROW_Z + VAT_RADIUS * ROUND_DEPTH + AISLE;
const HALL_X = (Math.max(...ROWS) - 1) / 2 * SPACING + (VAT_RADIUS * Math.hypot(SIDE_X, ROUND_DEPTH / 2) + AISLE) / SIDE_X;
// Bottom and top outlines of the 11°-inclined glass hall: slightly wider at the deck so the
// inward-leaning glass and corner ribs still clear every outer vat and overhead pipe drop.
const HALL_Z_BOT = HALL_Z + 0.15;
const HALL_X_BOT = HALL_X + 0.10;
const HALL_Z_TOP = HALL_Z_BOT - WALL_INSET;
const HALL_X_TOP = HALL_X_BOT - WALL_INSET / SIDE_X;
const hallWallXAt = (z, y = DECK) => {
  const f = Math.max(0, Math.min(1, (y - DECK) / (EAVE - DECK)));
  return (HALL_X_BOT + (HALL_X_TOP - HALL_X_BOT) * f) - Math.abs(z) / Math.sqrt(3);
};
const hallWallX = z => hallWallXAt(z, DECK);
const FLUID_GLOW_BOTTOM = 4.5;
const FLUID_GLOW_TOP = 0.2;
const FLUID_GLOW_EDGE = 0.45;
// Lit (non-glowing) fluid colour at the surface, relative to the floor.
const FLUID_SHADE_TOP = 0.3;
const UNDERLIGHT_INTENSITY = 1.6;

const VARIANTS = ["yumako", "jellynut", "biter-egg", "pentapod-egg"];
// Fluid tints, duplicated in spacelab/prototypes/entities.lua (recipe_channels).
const VARIANT_COLORS = {
  "yumako": [0.72, 0.38, 0.31],
  "jellynut": [0.78, 0.58, 0.79],
  "biter-egg": [0.86, 0.65, 0.37],
  "pentapod-egg": [0.54, 0.77, 0.45]
};

/** Hex corner `i` (0 = south-east, then counter-clockwise seen from above), `s` times the hall size. */
const corner = (i, s = 1, y = 0) => {
  const theta = HEX_START + (i * Math.PI) / 3;
  return new THREE.Vector3(s * R * Math.sin(theta), y, s * R * Math.cos(theta) * Z_SCALE);
};
/** A flat-sided hex frustum (or open shell) matching the hall outline, tapering from `sBottom` to `sTop`. */
const hexFrustum = (sBottom, sTop, height, open = false) =>
  faceted(new THREE.CylinderGeometry(sTop * R, sBottom * R, height, 6, 1, open, HEX_START).scale(1, 1, Z_SCALE));
/** A flat-sided hex prism (or open shell) matching the hall outline, `s` times its size. */
const hexPrism = (s, height, open = false) => hexFrustum(s, s, height, open);
/** Distance east or west from the centre to the slanted wall at row `z`, `s` times the hall size. */
const wallX = (z, s = 1) => s * R - (R * Math.abs(z)) / (2 * FLAT);
/** Midpoint, outward normal, and outward-facing Y rotation of hex face `i`, between corners i and i + 1. */
const face = (i, s = 1) => {
  const a = corner(i, s);
  const b = corner(i + 1, s);
  const mid = a.clone().add(b).multiplyScalar(0.5);
  const normal = new THREE.Vector3(b.z - a.z, 0, a.x - b.x);
  if (normal.dot(mid) < 0) normal.negate();
  normal.normalize();
  return { mid, normal, rotation: Math.atan2(normal.x, normal.z) };
};

const TAU = Math.PI * 2;
const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};
const mix = (a, b, t) => a + (b - a) * t;
/** Zero scale makes a singular matrix, so hidden growth stages shrink to a speck instead. */
const scaleTo = (object, value) => object.scale.setScalar(Math.max(0.001, value));
// Plants start with the same small seed on the vat floor. At harvest, the stage wraps
// directly from a full-size specimen to a fresh seed or egg; there is no empty frame.
const plantSeed = (g, color, seed, material) => part(g, blob(0.045, color, seed, 0.14, [1, 0.4, 1]), material, [0, -0.44, 0]);
const seedSize = stage => mix(0.40, 0.85, smoothstep(0, 0.18, stage));

/** Squashes a round part's geometry front to back (ROUND_DEPTH), so it reads as an oval. */
const oval = (geometry) => geometry.scale(1, 1, ROUND_DEPTH);

/** A canvas texture of `fn(u, v)` (0–1 each, v up) as grey brightness. */
function gradientTexture(fn, size = 128) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = size;
  const image = new ImageData(size, size);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const value = Math.round(Math.min(1, Math.max(0, fn((x + 0.5) / size, 1 - (y + 0.5) / size))) * 255);
      image.data.set([value, value, value, 255], (y * size + x) * 4);
    }
  }
  canvas.getContext("2d").putImageData(image, 0, 0);
  return new THREE.CanvasTexture(canvas);
}

/**
 * Makes a fluid column look lit from a source in the tank floor: its glow fades from
 * FLUID_GLOW_BOTTOM at the floor to FLUID_GLOW_TOP at the surface, and to FLUID_GLOW_EDGE of that
 * where the column turns away from the camera, as light scattered through more liquid would.
 * `height` is the column's geometry height, centred on its origin.
 */
function litFromBelow(material, height) {
  material.onBeforeCompile = (shader) => {
    shader.vertexShader = shader.vertexShader
      .replace("#include <common>", "#include <common>\nvarying float vRise;")
      .replace("#include <begin_vertex>", `#include <begin_vertex>\nvRise = position.y / ${height.toFixed(4)} + 0.5;`);
    shader.fragmentShader = shader.fragmentShader
      .replace("#include <common>", "#include <common>\nvarying float vRise;")
      .replace("#include <emissivemap_fragment>", `#include <emissivemap_fragment>
        float rise = clamp(vRise, 0.0, 1.0);
        float facing = abs(dot(normalize(normal), normalize(vViewPosition)));
        totalEmissiveRadiance *= mix(${FLUID_GLOW_BOTTOM.toFixed(3)}, ${FLUID_GLOW_TOP.toFixed(3)}, pow(rise, 0.7))
          * mix(${FLUID_GLOW_EDGE.toFixed(3)}, 1.0, facing);
        diffuseColor.rgb *= mix(1.0, ${FLUID_SHADE_TOP.toFixed(3)}, smoothstep(0.0, 1.0, rise));
        // Denser near the light, thinner near the surface.
        diffuseColor.a = clamp(diffuseColor.a * mix(1.6, 0.75, rise), 0.0, 1.0);`);
  };
  material.customProgramCacheKey = () => "lit-from-below";
}

export default {
  tiles: [9, 9],
  height: 3.7,
  elevation: 50,
  // See docs/dev/sprite-modeling.md, Contrast. The fans' patches must match the hull around them.
  grade: { layers: ["main", "fan-left", "fan-right"], fine: 0.5, mid: 0.35, shadows: 0.65, toe: 22, floorShare: 0.2 },
  frames: FRAMES,
  // Capture the fans against their actual grilles, including blade shadows/reflections.
  // Centres are in projected tiles from the entity origin, extents in sheet pixels.
  mainPatches: {frames: 10, span: 1/3, variant: "hull", regions: [-1, 1].map(side => ({
    name: side < 0 ? "fan-left" : "fan-right", x: side * 3.5,
    y: 3.5 - (BASE + 0.6) / Math.tan(50 * Math.PI / 180), width: 52, height: 46
  }))},
  // Matches the game: animation_speed (0.5 / 4) / 4 frames per tick at crafting speed 4, 60 ticks a second.
  fps: 7.5,
  export: "spacelab/graphics/entity/growth-facility/growth-facility",
  variants: VARIANTS,
  variantColors: VARIANT_COLORS,
  layers: [
    { name: "glow-mist", tag: "mist", glow: true, variant: "mist", frames: FRAMES, span: FOG_LOOPS, halfRes: true, preview: { order: 1510 } },
    // Specimens are muted (30% less saturation and contrast) so they sit calmly in the fluid.
    ...VARIANTS.map((v) => ({
      // The recipe underlights and animated shell opacity are evaluated per pose by WebGL.
      name: `specimens-${v}`, tag: "specimen", variant: v, webgl: true, frames: SPECIMEN_FRAMES, span: SLOW, mute: 0.3, ...SILHOUETTE,
      preview: { variant: v, order: 1500 }
    })),
    // litFromBelow is a custom GLSL shader; keep it at full resolution so beam/lid cutouts stay sharp.
    { name: "fluid", tag: "fluid", variant: "fluid", webgl: true, frames: FRAMES, span: 1, preview: { tint: "variant" } },
    { name: "glow-vat", tag: "vatglow", glow: true, variant: "vat", frames: 1, preview: { blend: "additive", tint: "variant" } }
  ],
  // Space platforms are always in daylight.
  night: false,
  references: [
    {
      label: "Vanilla Biolab (5x5), for style",
      tiles: [5, 5],
      layers: [
        { file: "factorio:space-age/graphics/entity/biolab/biolab-shadow.png", width: 476, height: 262, shift: [39.5 / 32, 21 / 32], blend: "shadow", frame_count: 32, line_length: 8 },
        { file: "factorio:space-age/graphics/entity/biolab/biolab-anim.png", width: 366, height: 404, shift: [2 / 32, -5 / 32], blend: "normal", frame_count: 32, line_length: 8 },
        { file: "factorio:space-age/graphics/entity/biolab/biolab-lights.png", width: 326, height: 362, shift: [1 / 32, -6.5 / 32], blend: "additive", frame_count: 32, line_length: 8 }
      ]
    }
  ],

  build() {
    const root = new THREE.Group();
    const state = { variant: null, lamps: [], bubbles: [], capsules: [], fluidMeshes: [], fluids: {}, clouds: [], fans: [], underlights: [], vatGlows: [] };
    root.userData = state;
    const rand = random(42);

    // Paints, metals, and wear follow docs/dev/sprite-modeling.md, so the hall matches vanilla and the Stargate.
    const worn = (material, wear) => { material.userData.wear = wear; return material; };
    const m = {
      base: textured({ color: 0x3f3f3e, panels: 1, offset: 0.5, seam: 4, studs: 2, grime: 0.3, scratches: 0.4, scale: 1.1, metalness: 0.55, roughness: 0.52, seed: 13, wear: WEAR.kerb }),
      // Sage enamel in riveted panels: the plinth and the side benches.
      plating: textured({ color: 0x54655b, panels: 1, offset: 0.5, seam: 4, studs: 3, grime: 0.2, scratches: 0.3, scale: 1.2, metalness: 0.15, roughness: 0.38, seed: 3, wear: WEAR.paint }),
      dark: textured({ color: 0x373737, panels: 1, offset: 0.5, seam: 3, studs: 3, grime: 0.3, scratches: 0.4, scale: 1.1, metalness: 0.6, roughness: 0.48, seed: 5, wear: WEAR.dark }),
      frame: textured({ color: 0x70706e, grime: 0.2, scratches: 0.35, scale: 0.9, metalness: 0.7, roughness: 0.4, seed: 7, wear: WEAR.steel }),
      stainless: textured({ color: 0x908e89, grime: 0.22, scratches: 0.35, variation: 0.05, scale: 0.85, metalness: 0.7, roughness: 0.35, seed: 9, wear: WEAR.steel }),
      grating: textured({ color: 0x403b34, holes: 12, grime: 0.4, scale: 1.2, metalness: 0.6, roughness: 0.5, seed: 11, wear: WEAR.dark }),
      light: textured({ color: 0x9c9787, panels: 1, offset: [0, 0.2], seam: 3, studs: 4, studRadius: 9, grime: 0.2, scratches: 0.2, scale: 1.2, metalness: 0.1, roughness: 0.36, seed: 15, wear: WEAR.paint }),
      pipe: textured({ color: 0x86837c, grime: 0.25, scratches: 0.35, scale: 0.8, metalness: 0.75, roughness: 0.34, seed: 17, wear: WEAR.steel }),
      brass: worn(new THREE.MeshStandardMaterial({ color: 0x7a6236, metalness: 0.75, roughness: 0.35 }), { grime: 0.5, edge: 0.4, bevel: 0.012 }),
      olive: textured({ color: 0x4d4f3c, grime: 0.2, scratches: 0.3, scale: 1.1, metalness: 0.15, roughness: 0.4, seed: 31, wear: WEAR.paint }),
      ceramic: textured({ color: 0xcfc4a6, grime: 0.25, scratches: 0.15, scale: 1, metalness: 0.05, roughness: 0.35, seed: 89, wear: { grime: 0.5, bevel: 0.015 } }),
      valveRed: worn(new THREE.MeshStandardMaterial({ color: 0x8a2c20, roughness: 0.45, metalness: 0.2 }), { grime: 0.45, edge: 0.45, bevel: 0.01 }),
      cable: worn(new THREE.MeshStandardMaterial({ color: 0x1b1a1a, roughness: 0.45, metalness: 0.1 }), { grime: 0.5, bevel: 0.004 })
    };
    /** Glass with grimy smudges and faint pane seams; `order` keeps nested glass drawing back to front. */
    const glass = (color, opacity, order, panels = 0, seed = 21) => {
      const material = textured({ color, panels, grime: 0.4, scratches: 0.2, variation: 0.05, scale: 2.2, metalness: 0, roughness: 0.08, seed });
      material.roughnessMap = null;
      material.bumpMap = null;
      material.roughness = 0.08;
      Object.assign(material, { transparent: true, opacity, depthWrite: false, envMapIntensity: 1.8 });
      material.userData.renderOrder = order;
      return material;
    };
    // Looking into a front-row vat crosses the hall glazing as well as the cylinder;
    // let the frame and tank glare mark the surfaces instead of piling up pale veils.
    const roofGlass = glass(0xb4d2ca, 0.06, 4, 2);
    const wallGlass = glass(0xb8d2cc, 0.055, 3, 1, 23);
    const capsuleGlass = glass(0xd4e4e6, 0.075, 2, 0, 25);

    // Let haze form and lift locally across the whole hex, including the outer lids.
    // Smooth noise offsets the phase of each pocket: there is no shared wind direction.
    // Clipped to the narrower eave-height hex so fog never leaks outside the inclined roof.
    const material = new THREE.MeshStandardMaterial({ emissive: 0xd5e9e9, transparent: true, depthWrite: false, opacity: 0.35 });
    material.userData.tag = "mist";
    state.mist = part(root, new THREE.PlaneGeometry(2 * HALL_X_TOP, 2 * HALL_Z_TOP), material, [0, EAVE - 0.06, 0], [-Math.PI / 2, 0, 0]);
    const phaseNoise = noise(128, 307, 5, 2);
    state.fogTexture = a => gradientTexture((u, v) => {
      const x = (2 * u - 1) * HALL_X_TOP, z = (2 * v - 1) * HALL_Z_TOP;
      const edge = Math.min(1, Math.max(0, Math.min(HALL_Z_TOP - Math.abs(z), hallWallXAt(z, EAVE - 0.06) - Math.abs(x)) / 0.42));
      const n = phaseNoise[Math.floor(v * 128) * 128 + Math.floor(u * 128)];
      const curl = TAU * n + 0.95 * Math.sin(z * 1.8 + x * 0.7);
      const eddy = 0.5 + 0.32 * Math.sin(a + curl) + 0.18 * Math.sin(x * 2.5 - z * 1.3 - a + 2 * n);
      return edge * edge * (3 - 2 * edge) * (0.04 + 0.94 * eddy ** 1.5);
    });

    // Capsule contents: cloudy fluid whose two noise layers drift in opposite directions, and bubbles.
    const cloudColor = clouds(101, 0.4, 1);
    const cloudDensity = clouds(202, 0.3, 1);
    cloudColor.repeat.set(2, 1);
    cloudDensity.repeat.set(3, 1.5);
    state.clouds = [cloudColor, cloudDensity];
    const fluidMaterial = (color, opacity, glow, tag) => {
      const material = new THREE.MeshStandardMaterial({
        color, map: cloudColor, alphaMap: cloudDensity, emissive: color, emissiveMap: cloudColor, emissiveIntensity: glow,
        roughness: 0.2, metalness: 0, transparent: true, opacity, depthWrite: false, side: THREE.DoubleSide
      });
      material.userData = { tag, renderOrder: 1 };
      return material;
    };
    // Murky water in idle capsules, part of the building itself; the tinted fluid layer covers it.
    state.fluids.idle = fluidMaterial(0x3f4d45, 0.4, 0.02, null);
    // With the lit-from-below gradient the fluid starts mid-grey, so its bright floor has room to
    // glow without clipping to white.
    state.fluids.fluid = LIGHTING.gradient ? fluidMaterial(0x8c8c8c, 0.5, 0.45, "fluid") : fluidMaterial(0xf2f2f2, 0.45, 0.4, "fluid");
    if (LIGHTING.gradient) litFromBelow(state.fluids.fluid, FLUID_TOP - FLUID_BOTTOM);
    // The vat glow layers, all drawn at full strength in neutral white. `rising` fades out upwards,
    // `falling` downwards; `ring` is brightest at the rim, around the lid.
    const glowMaterial = (map, strength) => {
      const material = new THREE.MeshStandardMaterial({
        color: 0x000000, emissive: 0xffffff, emissiveIntensity: strength, emissiveMap: map, alphaMap: map,
        transparent: true, depthWrite: false
      });
      material.userData.tag = "vatglow";
      return material;
    };
    const rising = gradientTexture((u, v) => (1 - v) ** 2.2);
    const falling = gradientTexture((u, v) => v ** 3);
    const vatGlow = {
      bottom: {
        disc: glowMaterial(gradientTexture((u, v) => Math.max(0, 1 - Math.hypot(u - 0.5, v - 0.5) * 2) ** 1.5), VAT_GLOWS.bottom),
        wall: glowMaterial(rising, VAT_GLOWS.bottom)
      },
      top: {
        disc: glowMaterial(gradientTexture((u, v) => smoothstep(0.2, 0.48, Math.hypot(u - 0.5, v - 0.5)) * (1 - smoothstep(0.48, 0.5, Math.hypot(u - 0.5, v - 0.5)))), VAT_GLOWS.top),
        wall: glowMaterial(falling, VAT_GLOWS.top)
      }
    };
    const bubble = new THREE.MeshStandardMaterial({ color: 0xffffff, emissive: 0xffffff, emissiveIntensity: 0.4, roughness: 0.1 });
    bubble.userData.tag = "fluid";
    const glare = new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.22, depthWrite: false, side: THREE.DoubleSide });
    glare.userData.renderOrder = 3;
    const s = specimenMaterials();
    // Tank lids always hide the specimen and fluid layers where they are drawn (render.js
    // `cutsLayers`), so specimens seen through the glass never appear over a lid.
    const cutting = (material) => {
      const copy = material.clone();
      copy.userData.cutsLayers = true;
      return copy;
    };
    const lid = { dome: cutting(m.dark), hub: cutting(m.frame), stub: cutting(m.pipe) };

    /** A small light that blinks `cycles` times per loop, lit for `duty` of each cycle. */
    const lamp = (parent, geometry, color, position, { cycles = 1, phase = 0, duty = 0.5, on = 3, off = 0.08, scale = 0.9 } = {}) => {
      const material = new THREE.MeshStandardMaterial({ color: 0x1c1c1c, emissive: color, emissiveIntensity: off, roughness: 0.3 });
      material.userData.glow = { layer: "lights", scale };
      state.lamps.push({ material, cycles, phase, duty, on, off });
      return part(parent, geometry, material, position);
    };

    // Steady light of the shared machine parts (lib/machines.js), in the lamps' layer.
    const steady = new THREE.MeshStandardMaterial({ color: 0x0c2b33, emissive: 0x60e0ff, emissiveIntensity: 1.2, roughness: 0.4 });
    steady.userData.glow = { layer: "lights", scale: 0.8 };
    state.lamps.push({ material: steady, cycles: 1, phase: 0, duty: 1, on: 1.2, off: 0.08 });
    const rig = new Rig({ glow: steady, enamel: m.plating, drum: m.light, ceramic: m.ceramic });
    const { hose, copper, copperDark, red, yellow, cobalt, black } = rig.m;
    /** A small industrial red valve handwheel on a brass stem, oriented around Y. */
    const valveWheel = (pos, rotY = 0, radius = 0.12) => {
      const vg = new THREE.Group();
      vg.position.set(...pos);
      vg.rotation.y = rotY;
      root.add(vg);
      part(vg, new THREE.CylinderGeometry(0.025, 0.03, 0.12, 8), m.brass, [0, 0, -0.04], [Math.PI / 2, 0, 0]);
      part(vg, new THREE.TorusGeometry(radius, 0.02, 8, 18), m.valveRed, [0, 0, 0.03]);
      part(vg, new THREE.BoxGeometry(radius * 1.9, 0.022, 0.022), m.valveRed, [0, 0, 0.03]);
      part(vg, new THREE.BoxGeometry(0.022, radius * 1.9, 0.022), m.valveRed, [0, 0, 0.03]);
      part(vg, new THREE.CylinderGeometry(0.032, 0.032, 0.035, 10), m.brass, [0, 0, 0.03], [Math.PI / 2, 0, 0]);
    };

    // Sculpted battered hexagonal foundation & plinth (no bare flat square slab).
    // Heavy cast-iron footing tapers inward into weathered plating and a dark beveled deck curb.
    part(root, hexFrustum(1.055, 1.022, 0.14), m.base, [0, 0.07, 0]);
    part(root, hexFrustum(1.025, 1.012, 0.045), m.dark, [0, 0.16, 0]);
    part(root, hexFrustum(1.012, 0.968, DECK - 0.18), m.plating, [0, (0.18 + DECK) / 2, 0]);
    part(root, hexFrustum(0.985, 0.962, 0.08), m.dark, [0, DECK - 0.03, 0]);
    part(root, hexPrism(0.955, 0.02), m.grating, [0, DECK + 0.01, 0]);

    // Six battered cast-iron corner buttresses bracing the plinth at each hex vertex.
    for (let i = 0; i < 6; i++) {
      const foot = corner(i, 1.045, 0.04);
      const top = corner(i, 0.965, DECK + 0.01);
      const dir = Math.atan2(foot.x, foot.z);
      // Compact foot anchor pad tucked tightly against the footing ring.
      const pad = part(root, new THREE.BoxGeometry(0.38, 0.11, 0.38), m.base, [foot.x * 0.99, 0.055, foot.z * 0.99]);
      pad.rotation.y = dir;
      // Sloped structural buttress rib climbing the battered plinth.
      beam(root, foot.clone().setY(0.08), top, 0.12, m.dark, 6);
      const cheek = part(root, new THREE.BoxGeometry(0.22, 0.34, 0.24), m.olive, [(foot.x + top.x) / 2, 0.27, (foot.z + top.z) / 2]);
      cheek.rotation.set(0.2, dir, 0, "YXZ");
    }

    // Plinth faces: battered vent grilles and status lamps on the flat south (5) and north (2)
    // walls; smaller recessed grilles on the slanted walls clear of fluid manifolds.
    const PLINTH_TILT = Math.atan2((1.012 - 0.968) * FLAT, DECK - 0.18);
    for (const [i, offsets, lamps] of [[5, [-1.1, 0.0], true], [2, [-1.1, 0.0], true], [0, [1.25], false], [1, [1.25], false], [3, [1.25], false], [4, [1.25], false]]) {
      const { mid, rotation, normal } = face(i, 0.99);
      const out = (d) => mid.clone().addScaledVector(normal, d);
      const along = new THREE.Vector3(Math.cos(rotation), 0, -Math.sin(rotation));
      for (const offset of offsets) {
        const p = out(0.03).addScaledVector(along, offset);
        const grille = part(root, new THREE.BoxGeometry(0.8, 0.2, 0.05), m.grating, [p.x, 0.37, p.z]);
        grille.rotation.set(-PLINTH_TILT, rotation, 0, "YXZ");
        const frameP = out(0.02).addScaledVector(along, offset);
        const frameBox = part(root, new THREE.BoxGeometry(0.88, 0.27, 0.04), m.dark, [frameP.x, 0.37, frameP.z]);
        frameBox.rotation.set(-PLINTH_TILT, rotation, 0, "YXZ");
      }
      if (!lamps) continue;
      for (let k = 0; k < 3; k++) {
        const p = out(0.04).addScaledVector(along, 0.75 + k * 0.14);
        lamp(root, new THREE.BoxGeometry(0.08, 0.06, 0.04), [0x7dff6a, 0xffb020, 0xff4030][k], [p.x, 0.38, p.z],
          { cycles: 2, phase: (k / 3 + i * 0.17) % 1, duty: 0.3 }).rotation.y = rotation;
      }
    }

    // Fluid connections: battered manifold housings, flanged pipe stubs out to the footprint edge,
    // a hugging brass equalizer line linking the lanes, and a raised red shutoff valve on the center lane.
    // Each side carries a battered manifold bench: a sloped extension of the plinth out to the
    // footprint edge, so all three pipes leave one solid face level with the game's connection
    // stubs instead of crossing open ground.
    const BENCH_H = 0.56, BENCH_IN = 2.9, BENCH_OUT_BOT = 4.3, BENCH_OUT_TOP = 4.14;
    const BENCH_Z_BOT = 2.5, BENCH_Z_TOP = 2.34;
    const benchGeometry = (side, inset = 0) => {
      const g = new THREE.BoxGeometry(1, 1, 1);
      const p = g.attributes.position;
      for (let k = 0; k < p.count; k++) {
        const top = p.getY(k) > 0;
        const outer = p.getX(k) * side > 0;
        const x = outer ? (top ? BENCH_OUT_TOP : BENCH_OUT_BOT) - inset : BENCH_IN;
        p.setXYZ(k, side * x, top ? BENCH_H : 0, Math.sign(p.getZ(k)) * ((top ? BENCH_Z_TOP : BENCH_Z_BOT) - inset));
      }
      g.computeVertexNormals();
      return g;
    };
    for (const side of [-1, 1]) {
      part(root, benchGeometry(side), m.plating, [0, 0, 0]);
      part(root, new THREE.BoxGeometry(BENCH_OUT_TOP - BENCH_IN - 0.06, 0.05, BENCH_Z_TOP * 2 - 0.06), m.dark,
        [side * (BENCH_IN + BENCH_OUT_TOP - 0.06) / 2, BENCH_H + 0.02, 0]);
      // Footing lip continuing the plinth's cast-iron base ring.
      part(root, new THREE.BoxGeometry(0.2, 0.12, BENCH_Z_BOT * 2 + 0.1), m.base, [side * (BENCH_OUT_BOT - 0.04), 0.06, 0]);
      for (const z of LANES) {
        // No pipe stubs on the bench face: the game draws its own connection stubs there.
        // A bolted flange on the bench top above each pipe.
        part(root, oval(new THREE.CylinderGeometry(0.13, 0.15, 0.09, 32)), m.pipe, [side * (BENCH_OUT_TOP - 0.2), BENCH_H + 0.08, z]);
      }
      // Brass equalizer along the bench top linking the three lanes.
      const eqX = side * (BENCH_OUT_TOP - 0.2);
      beam(root, new THREE.Vector3(eqX, BENCH_H + 0.08, -2), new THREE.Vector3(eqX, BENCH_H + 0.08, 2), 0.046, m.brass, 10);
      for (const z of LANES) part(root, new THREE.SphereGeometry(0.068, 12, 8), m.brass, [eqX, BENCH_H + 0.08, z]);
      // Raised red shutoff valve between the centre and north lanes, clear of the connection tiles.
      const vz = -0.95;
      part(root, new THREE.CylinderGeometry(0.05, 0.07, 0.2, 16), m.brass, [eqX, BENCH_H + 0.18, vz]);
      part(root, oval(new THREE.TorusGeometry(0.13, 0.024, 10, 36).rotateX(Math.PI / 2)), m.valveRed, [eqX, BENCH_H + 0.3, vz]);
      for (const turn of [0.4, 0.4 + Math.PI / 2]) part(root, new THREE.BoxGeometry(0.25, 0.022, 0.022), m.valveRed, [eqX, BENCH_H + 0.3, vz]).rotation.y = turn;
      // A nutrient tank in the bench's north triangle, and a circulation pump with its field coil in the south one.
      const top = BENCH_H + 0.045, at = (x, y, z) => [side * x, y, z];
      rig.at(side * 3.46, top, -1.72).cryostat(1.12, 0.2);
      const pump = rig.round(side * 3.44, top, 1.62);
      pump.block(rig.m.dark, 0.62, 0.1, 0.62, 0, 0, 0, { cut: 0.12 });
      pump.solenoid(copper, 0.17, 0.42, 9, 0, 0.08, 0);
      pump.cyl(rig.m.shell, 0.13, 0.2, 0.09, 0, 0.56, 0, 0, 0, 0, 32); pump.torus(rig.m.bright, 0.13, 0.022, 0, 0.61, 0); pump.cyl(rig.m.glow, 0.085, 0.085, 0.02, 0, 0.615, 0, 0, 0, 0, 24);
      rig.block(m.olive, 0.4, 0.2, 0.26, side * 3.36, top, 2.16, { cut: 0.04 });
      rig.led(side * 3.36 - 0.06, top + 0.12, 2.295, 0.1, 0.035);
      rig.hose(hose, [at(3.6, top + 0.24, 1.7), at(3.8, top + 0.34, 1.5), at(3.86, top + 0.24, 1.15), at(3.8, top + 0.1, 0.8)], 0.052, 0.042);
      rig.hose(hose, [at(3.3, top + 0.14, 1.42), at(3.2, top + 0.22, 1.2), at(3.3, top + 0.2, 0.98), at(3.42, top + 0.16, 0.86)], 0.045, 0.04);
      rig.hose(hose, [at(3.46, top + 0.3, -1.14), at(3.5, top + 0.36, -0.98), at(3.56, top + 0.24, -0.8), at(3.62, top + 0.12, -0.62)], 0.045, 0.04);
      rig.wire(side < 0 ? red : yellow, [at(3.5, top + 0.62, 1.6), at(3.62, top + 0.6, 1.8), at(3.6, top + 0.34, 2.0), at(3.46, top + 0.2, 2.12)], 0.02);
      rig.loom([black, red, yellow, copperDark, cobalt], [at(3.16, top + 0.1, 2.16), at(3.04, top + 0.16, 2.06), at(3.02, top + 0.04, 1.84), at(3.1, top + 0.04, 1.5)], 5, 0.035, 0.013);
    }

    // 11°-inclined hexagonal glass hall: battered outer walls taper inward to a smaller roof,
    // framed by chunky inclined cast-iron corner ribs, riveted knee gussets, a lower armored sill,
    // mid-height transoms, and a stepped industrial apex cupola.
    const endBot = HALL_X_BOT - HALL_Z_BOT / Math.sqrt(3);
    const endTop = HALL_X_TOP - HALL_Z_TOP / Math.sqrt(3);
    const rimBot = [[endBot, HALL_Z_BOT], [HALL_X_BOT, 0], [endBot, -HALL_Z_BOT], [-endBot, -HALL_Z_BOT], [-HALL_X_BOT, 0], [-endBot, HALL_Z_BOT]];
    const rimTop = [[endTop, HALL_Z_TOP], [HALL_X_TOP, 0], [endTop, -HALL_Z_TOP], [-endTop, -HALL_Z_TOP], [-HALL_X_TOP, 0], [-endTop, HALL_Z_TOP]];
    const hallCornerBot = (i, y = DECK) => new THREE.Vector3(rimBot[i % 6][0], y, rimBot[i % 6][1]);
    const hallCornerTop = (i, y = EAVE) => new THREE.Vector3(rimTop[i % 6][0], y, rimTop[i % 6][1]);
    const hallCornerAt = (i, f) => hallCornerBot(i, DECK).lerp(hallCornerTop(i, EAVE), f);
    const apex = new THREE.Vector3(0, APEX, 0);
    const walls = [], roof = [], kickWall = [];
    const KICK_F = 0.16; // lower armored sill (~0.29 tiles tall) at the base of the inclined glass
    const TRANSOM_F = 0.42; // horizontal structural tie-bar across the inclined panes
    for (let i = 0; i < 6; i++) {
      const c = hallCornerBot(i, DECK), d = hallCornerBot(i + 1, DECK);
      const ck = hallCornerAt(i, KICK_F), dk = hallCornerAt(i + 1, KICK_F);
      const ct = hallCornerAt(i, TRANSOM_F), dt = hallCornerAt(i + 1, TRANSOM_F);
      const e = hallCornerTop(i, EAVE), f = hallCornerTop(i + 1, EAVE);
      kickWall.push(c, d, dk, c, dk, ck);
      walls.push(ck, dk, f, ck, f, e);
      roof.push(e, f, apex);

      // Heavy inclined corner rib + inner steel spine, anchored by a cast-iron base shoe and eave knee gusset.
      beam(root, c, e, 0.09, m.dark, 6);
      beam(root, c.clone().multiplyScalar(0.985).setY(DECK), e.clone().multiplyScalar(0.985).setY(EAVE), 0.048, m.frame, 6);
      part(root, new THREE.CylinderGeometry(0.13, 0.19, 0.22, 6), m.dark, [c.x, DECK + 0.11, c.z]);
      part(root, new THREE.CylinderGeometry(0.15, 0.17, 0.07, 6), m.olive, [c.x, DECK + 0.22, c.z]);
      part(root, new THREE.CylinderGeometry(0.13, 0.15, 0.15, 6), m.dark, [e.x, EAVE - 0.01, e.z]);
      // Knee gusset strut bracing the inclined wall rib to the roof rafter.
      beam(root, hallCornerAt(i, 0.84), e.clone().lerp(apex, 0.13), 0.042, m.dark, 6);

      // Base sill bar, mid-height transom, heavy eave ring beam, and roof rafter.
      beam(root, ck, dk, 0.045, m.frame, 8);
      beam(root, ct, dt, 0.032, m.frame, 8);
      beam(root, e, f, 0.068, m.frame, 8);
      beam(root, e, apex, 0.055, m.frame, 8);

      // Intermediate inclined mullions on each face for Factorio greenhouse framing.
      const mullions = (i === 2 || i === 5) ? [0.33, 0.67] : [0.5];
      for (const u of mullions) {
        const mb = ck.clone().lerp(dk, u);
        const mt = e.clone().lerp(f, u);
        beam(root, mb, mt, 0.03, m.dark, 6);
      }

      // Grow-light strip just under each roof rib.
      const along = (t) => e.clone().lerp(apex, t).add(new THREE.Vector3(0, -0.08, 0));
      const strip = new THREE.MeshStandardMaterial({ color: 0x302028, emissive: 0xff9ad6, emissiveIntensity: 0.75, roughness: 0.4 });
      strip.userData.glow = { layer: "lights", scale: 0.5 };
      beam(root, along(0.12), along(0.68), 0.02, strip, 6);
    }
    for (const [points, material] of [[kickWall, m.dark], [walls, wallGlass], [roof, roofGlass]]) {
      const geometry = new THREE.BufferGeometry().setFromPoints(points);
      geometry.computeVertexNormals();
      part(root, geometry, material);
    }
    // Stepped industrial apex cupola with olive collar, brass bezel, and blinking beacon.
    part(root, new THREE.CylinderGeometry(0.42, 0.54, 0.11, 6), m.dark, [0, APEX - 0.02, 0]);
    part(root, new THREE.CylinderGeometry(0.32, 0.40, 0.11, 6), m.olive, [0, APEX + 0.07, 0]);
    part(root, new THREE.CylinderGeometry(0.22, 0.26, 0.07, 6), m.brass, [0, APEX + 0.14, 0]);
    lamp(root, new THREE.SphereGeometry(0.07, 16, 8), 0xff3020, [0, APEX + 0.22, 0], { cycles: 2, duty: 0.2, on: 4, scale: 0.7 });

    // Growth capsules in honeycomb rows. Each row's cap hubs feed an overhead pipe that drops to the
    // deck in the gap between the row's last capsule and the inclined wall.
    const pipeY = DECK + CAPSULE_TOP * CAPSULE_SIZE + 0.05;
    let index = 0;
    ROWS.forEach((count, row) => {
      const z = (row - (ROWS.length - 1) / 2) * ROW_Z;
      const half = ((count - 1) / 2) * SPACING;
      for (let k = 0; k < count; k++) {
        const x = -half + k * SPACING;
        // Golden-ratio phases spread the capsules evenly over the growth cycle.
        capsule(x, z, (index++ * 0.618034) % 1);
      }
      const wallAtPipe = hallWallXAt(z, pipeY);
      const drop = Math.min((half + VAT_RADIUS + wallAtPipe) / 2, wallAtPipe - 0.12);
      beam(root, new THREE.Vector3(-half, pipeY, z), new THREE.Vector3(half, pipeY, z), 0.045, m.pipe, 10);
      for (const side of [-1, 1]) {
        tube(root, [[side * half, pipeY, z], [side * (drop - 0.05), pipeY - 0.05, z], [side * drop, pipeY - 0.3, z], [side * drop, DECK + 0.05, z]], 0.045, m.pipe, 16);
        part(root, new THREE.CylinderGeometry(0.08, 0.08, 0.1, 12), m.dark, [side * drop, DECK + 0.05, z]);
      }
    });

    // One front-facing field controller. Its insulator tips are the red/green attachment
    // points in spacelab/prototypes/entities.lua, independent of the machine's direction.
    {
      const g = new THREE.Group();
      g.position.set(-1.05, DECK, 3.82);
      root.add(g);
      part(g, new THREE.BoxGeometry(1.02, 0.40, 0.37), m.dark, [0, 0.20, 0]);
      part(g, new THREE.BoxGeometry(1.06, 0.05, 0.40), m.frame, [0, 0.425, 0]);
      for (const [x, color] of [[0.28, 0xb54235], [-0.28, 0x42945b]]) {
        part(g, new THREE.CylinderGeometry(0.055, 0.075, 0.20, 10), m.pipe, [x, 0.55, 0.13]);
        part(g, new THREE.SphereGeometry(0.056, 12, 8), new THREE.MeshStandardMaterial({color}), [x, 0.68, 0.13]);
      }
      for (let k = 0; k < 3; k++) {
        lamp(g, new THREE.BoxGeometry(0.18, 0.012, 0.13), [0x60e0ff, 0x7dff9a, 0x60e0ff][k], [-0.24 + k * 0.24, 0.46, -0.07],
          { cycles: 4, phase: k * 0.37, duty: 0.7, on: 1.4, off: 0.6, scale: 0.5 });
      }
    }

    // A tray of control wires along the ledge, from the controller to the pump manifold.
    rig.tray([-0.5, DECK + 0.025, 3.72], [0.66, DECK + 0.025, 3.72], 0.2, 8);

    // Asymmetrical industrial coolant/pump manifold on the east half of the south ledge, balancing
    // the west circuit controller with Factorio pipework and a red shutoff valve.
    {
      const x = 1.12, z = 3.78;
      part(root, new THREE.BoxGeometry(0.86, 0.26, 0.38), m.olive, [x, DECK + 0.13, z]);
      part(root, new THREE.BoxGeometry(0.92, 0.06, 0.42), m.dark, [x, DECK + 0.28, z]);
      part(root, oval(new THREE.CylinderGeometry(0.13, 0.14, 0.22, 16)), m.brass, [x - 0.2, DECK + 0.38, z - 0.02]);
      part(root, oval(new THREE.CylinderGeometry(0.11, 0.12, 0.18, 16)), m.dark, [x + 0.2, DECK + 0.36, z - 0.02]);
      tube(root, [[x - 0.2, DECK + 0.47, z - 0.02], [x - 0.2, DECK + 0.55, z - 0.24], [x - 0.2, DECK + 0.2, z - 0.36]], 0.045, m.brass, 12);
      rig.hose(hose, [[x + 0.2, DECK + 0.44, z - 0.02], [x + 0.36, DECK + 0.56, z - 0.06], [x + 0.62, DECK + 0.36, z - 0.04], [x + 0.72, DECK + 0.06, z - 0.08]], 0.05, 0.042);
      valveWheel([x + 0.02, DECK + 0.2, z + 0.23], 0, 0.13);
    }

    // Corner equipment: pressurized bio-nutrient tanks + auxiliary filter drums in the north corners,
    // and the existing ventilated fan housings (upgraded with battered skids & hoses) in the south corners.
    for (const side of [-1, 1]) {
      const x = side * 3.5;
      const z = -3.5;
      // Battered octagonal cast-iron pedestal skid + structural tie bridge into the main plinth.
      part(root, oval(new THREE.CylinderGeometry(0.72, 0.84, 0.14, 8)), m.base, [x, 0.07, z]);
      beam(root, new THREE.Vector3(x * 0.85, 0.08, z * 0.85), new THREE.Vector3(side * 2.55, 0.08, -2.55), 0.16, m.base, 6);
      part(root, oval(new THREE.CylinderGeometry(0.60, 0.68, 0.14, 24)), m.dark, [x, BASE + 0.07, z]);
      // Four stubby angled anchor feet around the tank base.
      for (let f = 0; f < 4; f++) {
        const a = Math.PI / 4 + (f * Math.PI) / 2;
        const fx = x + Math.cos(a) * 0.56, fz = z + Math.sin(a) * 0.56 * ROUND_DEPTH;
        part(root, new THREE.BoxGeometry(0.18, 0.20, 0.18), m.dark, [fx, BASE + 0.08, fz]).rotation.y = -a;
      }
      part(root, oval(new THREE.CylinderGeometry(0.5, 0.5, 1.2, 32)), m.light, [x, BASE + 0.6, z]);
      part(root, oval(new THREE.SphereGeometry(0.5, 32, 16, 0, Math.PI * 2, 0, Math.PI / 2).scale(1, BALL_HEIGHT, 1)), m.light, [x, BASE + 1.2, z]);
      // Dark retaining straps + machined steel buckle + warm brass top collar.
      part(root, oval(new THREE.CylinderGeometry(0.52, 0.52, 0.13, 32)), m.dark, [x, BASE + 0.3, z]);
      part(root, new THREE.BoxGeometry(0.14, 0.17, 0.05), m.stainless, [x, BASE + 0.3, z + 0.52 * ROUND_DEPTH]);
      part(root, oval(new THREE.CylinderGeometry(0.525, 0.525, 0.08, 32)), m.olive, [x, BASE + 1.14, z]);
      part(root, oval(new THREE.CylinderGeometry(0.16, 0.19, 0.10, 16)), m.brass, [x, BASE + 1.57, z]);
      part(root, oval(new THREE.CylinderGeometry(0.1, 0.1, 0.16, 12)), m.pipe, [x, BASE + 1.66, z]);
      lamp(root, new THREE.BoxGeometry(0.1, 0.55, 0.04), 0x7dff9a, [x - side * 0.12, BASE + 0.75, z + 0.48 * ROUND_DEPTH],
        { cycles: 1, phase: side > 0 ? 0.5 : 0, duty: 0.85, on: 1.6, off: 0.8, scale: 0.6 });
      // Main flanged feed pipe, overhead arched brass pressure pipe, and draped dark rubber hose.
      beam(root, new THREE.Vector3(x * 0.9, 0.45, z * 0.9), new THREE.Vector3(side * 2.75, 0.45, -2.75), 0.09, m.pipe, 12);
      part(root, new THREE.CylinderGeometry(0.13, 0.13, 0.08, 12), m.brass, [side * 2.95, 0.45, -2.95], [0, Math.PI / 4 * side, Math.PI / 2]);
      tube(root, [[x, BASE + 1.72, z], [x * 0.88, BASE + 1.88, z * 0.88], [side * 2.84, 0.52, -2.84]], 0.055, m.brass, 20);
      rig.hose(hose, [[x - side * 0.35, BASE + 0.65, z + 0.25], [x - side * 0.6, BASE + 0.42, z + 0.5], [side * 2.75, 0.4, -2.65]], 0.055, 0.045);
      // A second strap, a lead to the level gauge, and the drain valve's handwheel on the wall.
      part(root, oval(new THREE.CylinderGeometry(0.515, 0.515, 0.06, 48)), m.frame, [x, BASE + 0.82, z]);
      rig.wire(side < 0 ? yellow : red, [[x - side * 0.12, BASE + 1.04, z + 0.41], [x + side * 0.06, BASE + 1.0, z + 0.44], [x + side * 0.3, BASE + 0.6, z + 0.38], [x + side * 0.34, BASE + 0.14, z + 0.42]], 0.02);
      valveWheel([x + side * 0.3, BASE + 0.5, z + 0.38], side * 0.5, 0.15);

      // Auxiliary olive filter canister tucked beside each north tank to fill out the corner cluster.
      const ax = side * 2.48, az = -3.72;
      part(root, oval(new THREE.CylinderGeometry(0.28, 0.34, 0.12, 12)), m.base, [ax, 0.06, az]);
      part(root, oval(new THREE.CylinderGeometry(0.24, 0.25, 0.68, 20)), m.olive, [ax, BASE + 0.34, az]);
      part(root, oval(new THREE.CylinderGeometry(0.26, 0.26, 0.08, 20)), m.dark, [ax, BASE + 0.68, az]);
      tube(root, [[ax, BASE + 0.72, az], [ax, BASE + 0.86, az + 0.18], [ax + side * 0.18, 0.42, -3.28]], 0.04, m.brass, 14);
      beam(root, new THREE.Vector3(ax, BASE + 0.38, az), new THREE.Vector3(x - side * 0.42, BASE + 0.38, z), 0.045, m.pipe, 10);
    }

    // South corners: keep the existing ventilators intact (fan-left / fan-right mainPatches stay exact),
    // with battered/sloped housings instead of vertical cubes, plus sloped junction boxes and flex hoses.
    for (const side of [-1, 1]) {
      const x = side * 3.5;
      const z = 3.5;
      // Battered cast-iron base skirt & structural bridge tying the fan unit into the hex plinth.
      part(root, faceted(new THREE.CylinderGeometry(0.73, 0.82, 0.12, 4, 1, false, Math.PI / 4)), m.base, [x, 0.06, z]);
      beam(root, new THREE.Vector3(x * 0.86, 0.08, z * 0.86), new THREE.Vector3(side * 2.55, 0.08, 2.55), 0.16, m.base, 6);
      // Sloped (~11° battered) ventilator housing tapering from 1.03 at base to 0.85 at the fan rim.
      part(root, faceted(new THREE.CylinderGeometry(0.60, 0.73, 0.50, 4, 1, false, Math.PI / 4)), m.dark, [x, BASE + 0.25, z]);
      part(root, faceted(new THREE.CylinderGeometry(0.62, 0.65, 0.06, 4, 1, false, Math.PI / 4)), m.frame, [x, BASE + 0.52, z]);
      part(root, oval(new THREE.CylinderGeometry(0.36, 0.36, 0.03, 24)), m.grating, [x, BASE + 0.56, z]);
      // The fan turns inside a squashed holder, so its blades sweep an oval like the ring.
      const holder = new THREE.Group();
      holder.position.set(x, BASE + 0.6, z);
      holder.scale.z = ROUND_DEPTH;
      root.add(holder);
      const fan = new THREE.Group();
      holder.add(fan);
      part(fan, new THREE.CylinderGeometry(0.07, 0.07, 0.05, 12), m.pipe);
      for (let b = 0; b < 4; b++) {
        const blade = part(fan, new THREE.BoxGeometry(0.3, 0.015, 0.09), m.frame, [Math.cos((b * Math.PI) / 2) * 0.17, 0, Math.sin((b * Math.PI) / 2) * 0.17]);
        // Pitch about each blade's own long axis before turning it around the hub.
        // The loop turns 270°, so neighbouring blades must be identical under a quarter turn.
        blade.rotation.set(0.35, -(b * Math.PI) / 2, 0, "YXZ");
      }
      state.fans.push({ fan, base: side * 0.4 });
      part(root, oval(new THREE.TorusGeometry(0.38, 0.025, 6, 32).rotateX(Math.PI / 2)), m.frame, [x, BASE + 0.6, z]);
      const fanLamp = lamp(root, new THREE.BoxGeometry(0.1, 0.06, 0.03), 0xffb020, [x, BASE + 0.30, z + 0.47], { cycles: 4, phase: side > 0 ? 0.25 : 0, duty: 0.5 });
      fanLamp.rotation.x = -0.18;
      // Flanged coolant duct + curved dark flex hose + sloped olive junction box tucked beside each fan.
      beam(root, new THREE.Vector3(x * 0.88, 0.32, z * 0.88), new THREE.Vector3(side * 2.75, 0.32, 2.75), 0.09, m.pipe, 12);
      part(root, new THREE.CylinderGeometry(0.13, 0.13, 0.07, 12), m.brass, [side * 2.98, 0.32, 2.98], [0, -Math.PI / 4 * side, Math.PI / 2]);
      rig.hose(hose, [[x - side * 0.42, 0.36, z + 0.15], [side * 2.78, 0.5, 3.65], [side * 2.48, 0.34, 3.35]], 0.06, 0.045);
      rig.wire(side < 0 ? red : yellow, [[side * 2.66, 0.43, 3.74], [side * 2.8, 0.56, 3.84], [side * 2.98, 0.4, 3.9], [side * 3.08, 0.3, 3.86]], 0.02);
      part(root, faceted(new THREE.CylinderGeometry(0.28, 0.34, 0.34, 4, 1, false, Math.PI / 4)), m.olive, [side * 2.66, 0.21, 3.74]);
      part(root, faceted(new THREE.CylinderGeometry(0.30, 0.32, 0.05, 4, 1, false, Math.PI / 4)), m.dark, [side * 2.66, 0.40, 3.74]);
    }

    rig.flush(root);
    // Specimens never rise above the fluid surface, so nothing pokes out of a tank or over its lid
    // (render.js enables local clipping). Three.js discards fragments on the plane's negative side.
    const surface = new THREE.Plane(new THREE.Vector3(0, -1, 0), DECK + CAPSULE_SIZE * (FLUID_TOP - 0.02));
    root.traverse((object) => {
      if (!object.isMesh) return;
      if (object.material.userData.renderOrder) object.renderOrder = object.material.userData.renderOrder;
      if (object.material.userData.tag === "specimen") object.material.clippingPlanes = [surface];
    });
    return root;

    /**
     * Builds a sci-fi cloning tank at (x, z) whose specimens run `phase` ahead in their growth cycle:
     * a heavy flanged base, a glass cylinder with glare streaks, illuminator rings that make
     * the fluid glow, three struts, side cables, and a machinery cap feeding the row's overhead pipe.
     */
    function capsule(x, z, phase) {
      const g = new THREE.Group();
      g.position.set(x, DECK, z);
      g.scale.set(CAPSULE_SIZE, CAPSULE_SIZE, CAPSULE_SIZE * ROUND_DEPTH);
      root.add(g);
      const glassHeight = GLASS_TOP - GLASS_BOTTOM;
      const glassMid = (GLASS_TOP + GLASS_BOTTOM) / 2;

      // Base: cast plinth with a machined lip; status lamps face the camera.
      part(g, new THREE.CylinderGeometry(0.58, 0.62, 0.24, 32), m.dark, [0, 0.12, 0]);
      part(g, new THREE.CylinderGeometry(0.613, 0.625, 0.055, 32), m.stainless, [0, 0.08, 0]);
      part(g, new THREE.CylinderGeometry(0.56, 0.58, 0.08, 32), m.frame, [0, 0.28, 0]);
      lamp(g, new THREE.BoxGeometry(0.12, 0.06, 0.04), 0x7dff6a, [-0.08, 0.17, 0.6], { cycles: 1, phase, duty: 0.6 });
      lamp(g, new THREE.BoxGeometry(0.06, 0.06, 0.04), 0xffb020, [0.08, 0.17, 0.6], { cycles: 3, phase: (phase * 2) % 1, duty: 0.4 });

      // Fluid, glass, glare streaks on the camera-facing side, and the two illuminator rings.
      const fluid = new THREE.Mesh(new THREE.CylinderGeometry(0.47, 0.47, FLUID_TOP - FLUID_BOTTOM, 32), state.fluids.idle);
      fluid.position.y = (FLUID_TOP + FLUID_BOTTOM) / 2;
      fluid.rotation.y = rand() * TAU;
      g.add(fluid);
      state.fluidMeshes.push(fluid);
      part(g, new THREE.CylinderGeometry(0.5, 0.5, glassHeight, 32, 1, true), capsuleGlass, [0, glassMid, 0]);
      for (const [start, width] of [[-0.75, 0.22], [-0.42, 0.07], [0.55, 0.05]]) {
        part(g, new THREE.CylinderGeometry(0.505, 0.505, glassHeight * 0.88, 6, 1, true, start, width), glare, [0, glassMid, 0]);
      }
      for (const y of [GLASS_BOTTOM + 0.03, GLASS_TOP - 0.03]) {
        part(g, new THREE.TorusGeometry(0.48, 0.022, 8, 32), m.frame, [0, y, 0], [Math.PI / 2, 0, 0]);
      }
      const column = () => new THREE.CylinderGeometry(0.46, 0.46, FLUID_TOP - FLUID_BOTTOM, 32, 1, true);
      const columnY = (FLUID_TOP + FLUID_BOTTOM) / 2;
      const flat = [-Math.PI / 2, 0, 0];
      state.vatGlows.push(
        { part: "bottom", mesh: part(g, new THREE.CircleGeometry(0.46, 32), vatGlow.bottom.disc, [0, FLUID_BOTTOM + 0.005, 0], flat) },
        { part: "bottom", mesh: part(g, column(), vatGlow.bottom.wall, [0, columnY, 0]) },
        { part: "top", mesh: part(g, new THREE.CircleGeometry(0.46, 32), vatGlow.top.disc, [0, FLUID_TOP - 0.005, 0], flat) },
        { part: "top", mesh: part(g, column(), vatGlow.top.wall, [0, columnY, 0]) }
      );
      if (LIGHTING.underlight) {
        const light = new THREE.PointLight(0xffffff, UNDERLIGHT_INTENSITY, 1.4, 2);
        light.position.set(0, FLUID_BOTTOM + 0.06, 0);
        light.visible = false;
        g.add(light);
        state.underlights.push(light);
      }

      // Struts and side cables between base and cap.
      for (const a of [Math.PI / 3, Math.PI, (5 * Math.PI) / 3]) {
        part(g, new THREE.CylinderGeometry(0.028, 0.028, glassHeight + 0.04, 8), m.frame, [Math.sin(a) * 0.52, glassMid, Math.cos(a) * 0.52]);
      }
      for (const a of [Math.PI * 0.62, Math.PI * 1.38]) {
        const at = (r, y) => [Math.sin(a) * r, y, Math.cos(a) * r];
        tube(g, [at(0.56, GLASS_TOP + 0.04), at(0.62, glassMid + 0.2), at(0.6, glassMid - 0.25), at(0.58, GLASS_BOTTOM - 0.02)], 0.022, m.cable, 16);
      }

      // Top: a glass disc in a thin dark rim, so the glowing fluid shows from above, with a small
      // domed lid (half the tank's width) and a hub with a stub up to the overhead pipe.
      part(g, new THREE.CircleGeometry(0.5, 32), capsuleGlass, [0, GLASS_TOP, 0], [-Math.PI / 2, 0, 0]);
      part(g, new THREE.TorusGeometry(0.5, 0.03, 8, 32), m.frame, [0, GLASS_TOP, 0], [Math.PI / 2, 0, 0]);
      part(g, new THREE.SphereGeometry(0.25, 24, 8, 0, TAU, 0, Math.PI / 2).scale(1, 0.4, 1), lid.dome, [0, GLASS_TOP, 0]);
      part(g, new THREE.CylinderGeometry(0.06, 0.075, 0.06, 12), lid.hub, [0, GLASS_TOP + 0.11, 0]);
      part(g, new THREE.CylinderGeometry(0.035, 0.035, CAPSULE_TOP - GLASS_TOP - 0.13, 10), lid.stub, [0, (CAPSULE_TOP + GLASS_TOP + 0.13) / 2, 0]);
      lamp(g, new THREE.SphereGeometry(0.03, 10, 6), 0x60e0ff, [0, GLASS_TOP + 0.02, 0.5], { cycles: 2, phase: (phase * 3) % 1, duty: 0.5, on: 2 });

      const specimens = {};
      const seed = Math.floor(rand() * 1000);
      for (const name of VARIANTS) {
        const group = new THREE.Group();
        group.position.y = SPECIMEN_Y;
        group.scale.setScalar(SPECIMEN_SCALE);
        group.rotation.y = rand() * TAU;
        group.visible = false;
        g.add(group);
        const grow = SPECIMENS[name](group, seed, s);
        grow(0, 0, phase);
        const harvest = harvestPose(name, group, s);
        let restore;
        specimens[name] = { group, update(cycle) {
          restore?.();
          const {stage, collect} = harvestFrame(Math.floor(cycle * SPECIMEN_FRAMES));
          grow(stage, stage, phase);
          restore = collect ? harvest.draw(collect) : null;
        } };
      }
      state.capsules.push({ specimens, phase });

      for (let b = 0; b < BUBBLES_PER_CAPSULE; b++) {
        const radius = 0.016 + rand() * 0.018;
        const mesh = part(g, new THREE.SphereGeometry(radius, 8, 6), bubble);
        mesh.visible = false;
        const r = Math.sqrt(rand()) * 0.36;
        const a = rand() * TAU;
        state.bubbles.push({ mesh, x: Math.sin(a) * r, z: Math.cos(a) * r, cycles: BUBBLE_RISES + Math.floor(rand() * 2), phase: rand() });
      }
    }
  },

  /** Shows one recipe's specimens, the neutral fluid layer (`"fluid"`), or the idle building (`null`). */
  setVariant(root, name) {
    const state = root.userData;
    state.variant = name;
    state.mist.visible = name === "mist";
    for (const fluid of state.fluidMeshes) fluid.material = state.fluids[name === "fluid" ? "fluid" : "idle"];
    for (const capsule of state.capsules) {
      for (const [variant, specimen] of Object.entries(capsule.specimens)) specimen.group.visible = variant === name;
    }
    for (const bubble of state.bubbles) bubble.mesh.visible = name === "fluid";
    for (const { mesh } of state.vatGlows) mesh.visible = name === "vat";
    // Specimens are lit from the tank floor in a pale version of their recipe's fluid colour.
    const color = VARIANT_COLORS[name];
    for (const light of state.underlights) {
      light.visible = Boolean(color);
      if (color) light.color.setRGB(...color.map((c) => mix(1, c, 0.6)));
    }
  },

  // `t` counts building loops (0 to 1 for the building, up to SLOW for specimen layers). Every
  // motion uses whole cycles per loop so the last frame leads seamlessly into the first; each
  // capsule's specimen grows once per SLOW loops from its own phase.
  animate(root, t) {
    const { variant, lamps, bubbles, capsules, clouds: [cloudColor, cloudDensity], fans } = root.userData;
    for (const lamp of lamps) {
      lamp.material.emissiveIntensity = variant !== "hull" && (t * lamp.cycles + lamp.phase) % 1 < lamp.duty ? lamp.on : lamp.off;
    }
    cloudColor.offset.set(t, -t);
    cloudDensity.offset.set(-t, -2 * t);
    if (variant === "mist") {
      const fog = root.userData.mist.material;
      fog.alphaMap?.dispose();
      fog.alphaMap = root.userData.fogTexture(TAU * t / FOG_LOOPS);
    }
    for (const bubble of bubbles) {
      const rise = (t * bubble.cycles + bubble.phase) % 1;
      const wobble = 0.02 * Math.sin(TAU * (t * bubble.cycles * 3 + bubble.phase));
      bubble.mesh.position.set(bubble.x + wobble, FLUID_BOTTOM + 0.05 + rise * (FLUID_TOP - FLUID_BOTTOM - 0.08), bubble.z);
      bubble.mesh.scale.setScalar(rise > 0.92 ? Math.max(0.001, 1 - (rise - 0.92) / 0.08) : 1);
    }
    if (VARIANTS.includes(variant)) {
      const slow = t / SLOW;
      for (const capsule of capsules) capsule.specimens[variant].update((slow + capsule.phase) % 1);
    }
    for (const { fan, base } of fans) fan.rotation.y = base + t * (Math.PI / 2) * 3;
  }
};

// Specimens. Each builder adds its meshes to a group centred in a capsule (capsule units: the
// floor is y -0.45; groups are then scaled by SPECIMEN_SCALE, so keep specimens within about 0.3
// of the axis and 0.65 above the floor) and returns update(stage, slow, phase). `stage` is
// the specimen's life stage from 0 (appearing) to 1 (harvested); `slow` runs 0 to 1 over the
// SLOW-loop specimen animation, so idle motion uses whole cycles of it.

function organic(geometry, seed, amount) {
  const p = geometry.attributes.position;
  const v = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i);
    const n = v.clone().normalize();
    const f = 1 + amount * (Math.sin(n.x * 5 + seed) * Math.sin(n.y * 4 + seed * 1.7) + 0.6 * Math.sin(n.z * 7 + seed * 2.3));
    p.setXYZ(i, v.x * f, v.y * f, v.z * f);
  }
  geometry.computeVertexNormals();
  return geometry;
}

/** Mottled vertex colours, so specimens read as living tissue rather than plastic. */
function mottled(geometry, color, seed, contrast = 0.3) {
  const p = geometry.attributes.position;
  const base = new THREE.Color(color);
  const colors = new Float32Array(p.count * 3);
  for (let i = 0; i < p.count; i++) {
    const k = 0.78 + contrast * Math.sin(p.getX(i) * 31 + seed) * Math.sin(p.getY(i) * 27 + seed * 0.7) * Math.sin(p.getZ(i) * 23);
    colors.set([base.r * k, base.g * k, base.b * k], i * 3);
  }
  geometry.setAttribute("color", new THREE.BufferAttribute(colors, 3));
  return geometry;
}

/** A lumpy, mottled blob of `radius`, stretched by `stretch`. */
function blob(radius, color, seed, amount = 0.06, stretch = [1, 1, 1], detail = 3) {
  return mottled(organic(new THREE.IcosahedronGeometry(radius, detail), seed, amount).scale(...stretch), color, seed);
}

/**
 * Colours and bulges a sphere-like geometry from a function of its surface direction:
 * `pattern(lat, lon)` returns 0 (groove: `dark`) to 1 (raised: `light`), and raised areas push out by `relief`.
 */
function patterned(geometry, dark, light, relief, pattern) {
  const p = geometry.attributes.position;
  const v = new THREE.Vector3();
  const a = new THREE.Color(dark);
  const b = new THREE.Color(light);
  const colors = new Float32Array(p.count * 3);
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i);
    const n = v.clone().normalize();
    const k = Math.min(1, Math.max(0, pattern(Math.acos(Math.max(-1, Math.min(1, n.y))), Math.atan2(n.x, n.z))));
    v.multiplyScalar(1 + relief * (k - 0.5));
    p.setXYZ(i, v.x, v.y, v.z);
    colors.set([mix(a.r, b.r, k), mix(a.g, b.g, k), mix(a.b, b.b, k)], i * 3);
  }
  geometry.setAttribute("color", new THREE.BufferAttribute(colors, 3));
  geometry.computeVertexNormals();
  return geometry;
}

/** A Jellynut: a ribbed, pale-pink pod of plump kernels, like the in-game fruit and Jellystem clusters. */
function jellynutPod(radius, seed) {
  const geometry = new THREE.SphereGeometry(radius, 28, 20).scale(0.9, 1.2, 0.85);
  return patterned(geometry, 0x7a1858, 0xffc8e6, 0.2, (lat, lon) =>
    Math.pow(Math.abs(Math.sin(lat * 5 + seed)), 0.6) * Math.pow(Math.abs(Math.sin(lon * 4 + seed * 0.3)), 0.35));
}

/** A Biter egg: amber with dark brown bands across its length, slightly ribbed, as in game. */
function biterEgg(radius) {
  const geometry = new THREE.SphereGeometry(radius, 32, 24).scale(1, 1.3, 1);
  return patterned(geometry, 0x4a2008, 0xf2b84a, 0.08, (lat) => Math.pow(Math.abs(Math.sin(lat * 4.5)), 1.2));
}

/**
 * One biter abdomen ring: an ochre armour band, darker where it tucks under its neighbours
 * (front and back edges) and on its belly, like the segmented vanilla biter carapace.
 */
function biterRing(radius, length, seed) {
  const geometry = new THREE.SphereGeometry(1, 24, 16);
  const p = geometry.attributes.position;
  const base = new THREE.Color(0x8e6a34);
  const groove = new THREE.Color(0x2e1e0c);
  const colors = new Float32Array(p.count * 3);
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    const edge = Math.pow(Math.abs(z), 3);
    const belly = 0.55 + 0.45 * smoothstep(-0.7, 0.3, y);
    const mottle = 0.85 + 0.15 * Math.sin(x * 23 + seed) * Math.sin(z * 19 + seed * 0.7);
    const k = (1 - edge) * belly * mottle;
    colors.set([mix(groove.r, base.r, k), mix(groove.g, base.g, k), mix(groove.b, base.b, k)], i * 3);
  }
  geometry.setAttribute("color", new THREE.BufferAttribute(colors, 3));
  return geometry.scale(radius, radius * 0.7, length);
}

function tag(material) {
  material.userData.tag = "specimen";
  return material;
}

export function specimenMaterials() {
  const tissue = (glow = 0x000000, intensity = 0, roughness = 0.5) =>
    tag(new THREE.MeshStandardMaterial({ color: 0xffffff, vertexColors: true, roughness, emissive: glow, emissiveIntensity: intensity }));
  const plain = (color, roughness = 0.6, emissive = 0x000000, intensity = 0, metalness = 0) =>
    tag(new THREE.MeshStandardMaterial({ color, roughness, emissive, emissiveIntensity: intensity, metalness }));
  // `userData.mute` overrides the layer's mute for one part (render.js): plant stems recede
  // strongly, while Yumako fruit and Jellynut pods keep their full colour.
  const muted = (material, amount) => {
    material.userData.mute = amount;
    return material;
  };
  return {
    tissue: tissue(),
    fruit: muted(tissue(), 0),
    pod: muted(tissue(0xa0205c, 0.6, 0.35), 0),
    carapace: tissue(0x000000, 0, 0.55),
    bark: muted(plain(0x5a3d2c, 0.75), 0.7),
    root: muted(plain(0xc9b08a, 0.7), 0.7),
    frond: muted(plain(0x3f8f6a, 0.6), 0.7),
    jellystem: muted(tissue(0x000000, 0, 0.6), 0.7),
    biterLeg: plain(0xa86a4c, 0.5),
    eye: plain(0x120a08, 0.2),
    biterClaw: plain(0x5a2018, 0.4),
    pentaLeg: plain(0x46602a, 0.5)
  };
}

/** A per-capsule egg shell whose opacity follows the specimen's stage. */
function shell() {
  return tag(new THREE.MeshStandardMaterial({ color: 0xffffff, vertexColors: true, roughness: 0.4, transparent: true, depthWrite: false }));
}

// Split the actual shell triangles along a ragged seam. Both halves share the same rest
// pose and hinge near the floor, so opening the egg reveals a full-size, tucked hatchling.
function hatchingEgg(parent, geometry, radiusY) {
  const shellMat = shell();
  shellMat.side = THREE.DoubleSide;
  const base = new THREE.Group();
  base.position.y = -0.44;
  parent.add(base);
  const src = geometry.index ? geometry.toNonIndexed() : geometry;
  const pos = src.attributes.position, indices = [[], []];
  for (let i = 0; i < pos.count; i += 3) {
    const x = (pos.getX(i) + pos.getX(i+1) + pos.getX(i+2)) / 3;
    const y = (pos.getY(i) + pos.getY(i+1) + pos.getY(i+2)) / 3;
    indices[Number(x > 0.014 * Math.sin(53 * y))].push(i, i+1, i+2);
  }
  const halves = indices.map(idx => {
    const half = new THREE.BufferGeometry();
    for (const [k,v] of Object.entries(src.attributes)) half.setAttribute(k,v);
    half.setIndex(idx);
    const pivot = new THREE.Group(); base.add(pivot);
    part(pivot, half, shellMat, [0,radiusY,0]);
    return pivot;
  });
  return stage => {
    const open = smoothstep(0.42, 0.59, stage), spent = smoothstep(0.51, 0.63, stage);
    scaleTo(base, mix(0.28, 1, smoothstep(0.04, 0.40, stage)));
    shellMat.opacity = 1 - spent;
    base.visible = stage < 0.63;
    halves.forEach((pivot,i) => {
      pivot.rotation.z = (i ? -1 : 1) * open * 1.22;
      pivot.scale.setScalar(1 - 0.8 * spent);
    });
    return open;
  };
}

// An arched lance-shaped leaf, with its stem at the origin so it unfurls from the twig.
function leaf(length, width) {
  const g = new THREE.BufferGeometry();
  const points = [], indices = [];
  for (let j = 0; j <= 6; j++) {
    const t = j / 6, arch = Math.sin(Math.PI * t), w = width * arch * (1.3 - 0.6*t);
    const y = 0.055 * arch - 0.018*t;
    points.push(-w,y,t*length, 0,y+0.014*arch,t*length, w,y,t*length);
    if (j) for (let k=0; k<2; k++) { const i=(j-1)*3+k; indices.push(i,i+3,i+1,i+1,i+3,i+4); }
  }
  g.setAttribute('position', new THREE.Float32BufferAttribute(points,3));
  g.setIndex(indices); g.computeVertexNormals(); return g;
}

export const SPECIMENS = {
  // Yumako: a seed puts down roots, a twisted trunk rises, frond-tipped branches spread, and red
  // fruit swells at their tips.
  "yumako"(g, seed, s) {
    const r = random(seed + 1);
    const seedling = plantSeed(g, 0x7a5232, seed, s.tissue);
    const plant = new THREE.Group();
    plant.position.y = -0.42;
    g.add(plant);
    const roots = [];
    for (let k = 0; k < 7; k++) {
      const a = (k + r() * 0.35) * TAU / 7, reach = 0.12 + r() * 0.07;
      const rootlet = new THREE.Group();
      rootlet.rotation.y = a;
      rootlet.position.y = -0.437;
      g.add(rootlet);
      tube(rootlet, [[0,0,0],[0.014,0.008,reach*0.4],[-0.009,0.002,reach*0.75],[0,0,reach]], 0.0055, s.root, 8);
      roots.push(rootlet);
    }
    const trunk = new THREE.Group();
    plant.add(trunk);
    tube(trunk, [[0, 0, 0], [0.04, 0.2, 0.01], [-0.03, 0.42, -0.02], [0.01, 0.6, 0.01]], 0.035, s.bark, 16);
    const crown = new THREE.Group();
    plant.add(crown);
    const shoots = [];
    s.frond.side = THREE.DoubleSide;
    for (let k = 0; k < 5; k++) {
      const a = (k * TAU) / 5 + r() * 0.4;
      const length = 0.17 + r() * 0.06;
      const end = [Math.sin(a) * length, 0.1 + r() * 0.08, Math.cos(a) * length];
      const twig = new THREE.Group(); crown.add(twig);
      twig.position.y = 0.032 * k;
      tube(twig, [[0, 0, 0], [end[0] * 0.5, end[1] * 0.9, end[2] * 0.5], end], 0.015, s.bark, 8);
      const leaves = [-1,1].map(side => {
        const blade = part(twig, leaf(0.13,0.034), s.frond, end);
        blade.rotation.set(0, a + side * 1.03, 0, 'YXZ');
        return blade;
      });
      const fruit = part(twig, blob(0.057, 0xe8442a, seed + k, 0.08), s.fruit);
      shoots.push({twig,leaves,fruit,end});
    }
    return (stage, slow, phase) => {
      const grow = smoothstep(0.08, 0.6, stage);
      scaleTo(seedling, seedSize(stage) * (1 - smoothstep(0.12, 0.32, stage)));
      scaleTo(plant, smoothstep(0.04, 0.12, stage));
      roots.forEach((rootlet, k) => scaleTo(rootlet, smoothstep(0.013 + k*0.018, 0.19 + k*0.018, stage)));
      // The trunk reaches 0.75 of its modelled 0.6 height, keeping the tree low in its tank.
      trunk.scale.set(0.4 + 0.6 * grow, Math.max(0.001, 0.75 * grow), 0.4 + 0.6 * grow);
      crown.position.y = 0.26 * grow;
      scaleTo(crown, smoothstep(0.3, 0.65, stage));
      shoots.forEach(({twig,leaves,fruit,end}, k) => {
        const bud = 0.19 + k * 0.055, ripe = smoothstep(bud + 0.32, bud + 0.49, stage);
        scaleTo(twig, smoothstep(bud, bud + 0.22, stage));
        leaves.forEach(l => l.rotation.x = mix(-1.05,0.05,smoothstep(bud + 0.1,bud + 0.30,stage)));
        scaleTo(fruit,ripe);
        fruit.position.set(end[0],end[1]-0.053*ripe,end[2]);
      });
      plant.rotation.set(0.05 * Math.cos(TAU * (6 * slow + phase)), 0, 0.07 * Math.sin(TAU * (6 * slow + phase)));
    };
  },

  // Jellystem: from a mound, three mauve strands twist upwards into a thick trunk, and clusters
  // of ribbed Jellynut pods swell along it from the bottom up, crowned by a cluster at the top.
  "jellynut"(g, seed, s) {
    const r = random(seed + 2);
    const HEIGHT = 0.62;
    const mound = plantSeed(g, 0x6e3f5c, seed, s.jellystem);
    const plant = new THREE.Group();
    plant.position.y = -0.43;
    g.add(plant);
    const lean = (f) => [0.05 * f * f, 0.03 * f];
    const trunk = new THREE.Group();
    plant.add(trunk);
    for (let k = 0; k < 3; k++) {
      const points = [];
      for (let j = 0; j <= 10; j++) {
        const f = j / 10;
        const angle = (k * TAU) / 3 + f * TAU * 0.85;
        const radius = 0.05 * (1 - 0.45 * f);
        const [lx, lz] = lean(f);
        points.push([Math.sin(angle) * radius + lx, f * HEIGHT, Math.cos(angle) * radius + lz]);
      }
      const strand = tube(trunk, points, 0.03 * (1 - 0.1 * k), s.jellystem, 24);
      mottled(strand.geometry, [0x7a4068, 0x8c5078, 0x6a3460][k], seed + k, 0.25);
    }
    // Alternate pendants along the stalk; a paired terminal cluster leaves the fork visible.
    const spots = [[0.26, 1.4, 0.85], [0.43, 4.6, 0.95], [0.61, 2.0, 0.94], [0.76, 5.2, 0.9], [0.97, 0.6, 0.85], [1, 3.7, 0.9]];
    const pods = spots.map(([f, angle, size], k) => {
      const pod = new THREE.Group();
      plant.add(pod);
      // The lower limbs spread widest; the crown forks upward inside the narrower vat lid.
      const out = f > 0.95 ? 0.155 : mix(0.235, 0.20, f);
      const rise = f > 0.95 ? 0.065 : 0.045;
      const dir = [Math.sin(angle),Math.cos(angle)];
      tube(pod, [[0,0,0],[dir[0]*out*0.40,0.055,dir[1]*out*0.40],
        [dir[0]*out*0.78,rise+0.026,dir[1]*out*0.78],[dir[0]*out,rise,dir[1]*out]],0.022,s.bark,12);
      const nut = part(pod, jellynutPod(0.072 * size, seed + k), s.pod, [dir[0]*out,0,dir[1]*out]);
      // A curled mauve leaf cupping each pod from below.
      part(pod, blob(0.04 * size, 0x9a6888, seed + k + 7, 0.12, [1.3, 0.35, 1]), s.jellystem, [Math.sin(angle) * out * 0.7, -0.06 * size, Math.cos(angle) * out * 0.7]).rotation.y = angle;
      return { pod, nut, rise, f: Math.min(1, f), appear: 0.12 + 0.36 * Math.min(1, f) + r() * 0.04 };
    });
    return (stage, slow, phase) => {
      const grow = smoothstep(0.06, 0.62, stage);
      scaleTo(mound, seedSize(stage));
      scaleTo(plant, smoothstep(0, 0.06, stage));
      const width = 0.25 + 0.75 * grow;
      trunk.scale.set(width, Math.max(0.001, grow), width);
      for (const { pod, nut, rise, f, appear } of pods) {
        const [lx, lz] = lean(f);
        pod.position.set(lx * width, f * HEIGHT * grow, lz * width);
        scaleTo(pod, smoothstep(appear, appear + 0.20, stage));
        const weight = smoothstep(appear+0.15, appear+0.39,stage);
        scaleTo(nut,weight);
        nut.position.y = rise - 0.075 * weight;
      }
      plant.rotation.set(0.04 * Math.cos(TAU * (4 * slow + phase)), 0, 0.05 * Math.sin(TAU * (4 * slow + phase)));
    };
  },

  // Biter, after the vanilla small biter: a banded amber egg swells and turns translucent to show
  // the curled embryo, then breaks away to free a hatchling. It has a hunched abdomen of
  // overlapping ochre armour rings tapering to the rear, a small pale head held low with a dark
  // eye ring on each side and downturned mandibles, and six thin pale legs with high knees. Once
  // free it stands mostly side-on, like the in-game sprites, and steps in place.
  "biter-egg"(g, seed, s) {
    const hatch = hatchingEgg(g, biterEgg(0.15), 0.195);
    const bug = new THREE.Group();
    g.add(bug);
    const body = new THREE.Group();
    bug.add(body);
    // Abdomen rings from the rear (-z) to the thorax: [z, y, radius, length].
    const rings = [[-0.165, 0.105, 0.046, 0.034], [-0.13, 0.115, 0.062, 0.038], [-0.09, 0.115, 0.074, 0.04], [-0.047, 0.106, 0.08, 0.042],
      [-0.003, 0.09, 0.078, 0.042], [0.04, 0.07, 0.068, 0.04], [0.077, 0.05, 0.056, 0.034]];
    rings.forEach(([z, y, radius, length], k) => {
      const ring = part(body, biterRing(radius, length, seed + k), s.carapace, [0, y, z]);
      // Tilt each ring along the hunched arc: rear raised, sloping down to the head.
      ring.rotation.x = -0.35 + k * 0.13;
    });
    const head = new THREE.Group();
    head.position.set(0, 0.03, 0.125);
    head.rotation.x = 0.4;
    body.add(head);
    part(head, blob(0.05, 0xa8705a, seed + 9, 0.05, [1, 0.88, 1.2]), s.tissue);
    for (const side of [-1, 1]) {
      // The large dark eye socket rimmed by a pale ridge, the vanilla biter's most visible feature.
      part(head, new THREE.SphereGeometry(0.021, 12, 8), s.eye, [side * 0.04, 0.008, 0.01]);
      part(head, new THREE.TorusGeometry(0.024, 0.008, 6, 16), s.biterLeg, [side * 0.042, 0.008, 0.01], [0, side * Math.PI / 2, 0]);
      tube(head, [[side * 0.018, -0.012, 0.045], [side * 0.026, -0.04, 0.07], [side * 0.01, -0.066, 0.074]], 0.008, s.biterClaw, 8);
    }
    const legs = [];
    for (const side of [-1, 1]) {
      for (const [k, z] of [0.07, 0.035, 0.0].entries()) {
        const leg = new THREE.Group();
        leg.position.set(side * 0.04, 0.035, z);
        body.add(leg);
        const reach = (1 - k) * 0.06;
        // A short thigh out to a knee at mid-body height, then a shin down to the floor.
        tube(leg, [[0, 0, 0], [side * 0.045, 0.03, reach * 0.4], [side * 0.085, 0.035, reach * 0.8]], 0.01, s.biterLeg, 8);
        tube(leg, [[side * 0.085, 0.035, reach * 0.8], [side * 0.11, -0.03, reach * 1.1], [side * 0.12, -0.1, reach * 1.3]], 0.008, s.biterLeg, 8);
        part(leg, new THREE.ConeGeometry(0.008, 0.026, 5), s.biterClaw, [side * 0.121, -0.112, reach * 1.31], [0, 0, Math.PI]);
        legs.push({ leg, side, gait: (k + (side > 0 ? 1 : 0)) % 2 });
      }
    }
    // Side-on, facing either way, as biters are usually seen.
    const facing = (seed % 2 ? 1 : -1) * Math.PI / 2;
    return (stage, slow, phase) => {
      const hatched = hatch(stage);
      bug.visible = stage >= 0.42;
      const size = mix(0.81,1.28,smoothstep(0.62,0.90,stage));
      scaleTo(bug, size);
      bug.position.y = mix(-0.245,-0.44 + 0.12*size,hatched) + hatched * 0.008 * Math.sin(TAU * (16 * slow + phase));
      // Curled up in the egg, then upright and turning slowly between its two profiles.
      bug.rotation.set(mix(1.3, 0, hatched), facing - g.rotation.y + 0.22 * Math.sin(TAU * (2 * slow + phase)), 0, 'YXZ');
      head.rotation.x = 0.35 + 0.15 * hatched * Math.sin(TAU * (8 * slow + phase));
      for (const { leg, side, gait } of legs) {
        // Tripod gait: alternate legs step together once they are free.
        const step = Math.sin(TAU * (16 * slow + gait * 0.5));
        leg.rotation.z = side * mix(-1.2, 0.06 * Math.max(0, step), hatched);
        leg.rotation.y = 0.25 * hatched * step * side;
      }
    };
  },

  // Pentapod: a ridged green egg hatches a five-legged hatchling that paddles slowly upwards.
  "pentapod-egg"(g, seed, s) {
    const hatch = hatchingEgg(g, blob(0.14, 0x4f8f6a, seed, 0.1, [1, 1.15, 1], 4), 0.161);
    const pod = new THREE.Group();
    g.add(pod);
    part(pod, blob(0.07, 0x9cbf3c, seed + 1, 0.07, [1, 0.75, 1]), s.tissue);
    for (let n = 0; n < 3; n++) {
      part(pod, new THREE.SphereGeometry(0.014, 8, 6), tag(new THREE.MeshStandardMaterial({ color: 0x202010, emissive: 0xfff060, emissiveIntensity: 0.6 })),
        [Math.sin(n * 0.5 - 0.5) * 0.06, 0.035, Math.cos(n * 0.5 - 0.5) * 0.06]);
    }
    const legs = [];
    for (let k = 0; k < 5; k++) {
      const leg = new THREE.Group();
      leg.rotation.y = (k * TAU) / 5;
      pod.add(leg);
      const joint = new THREE.Group();
      leg.add(joint);
      tube(joint, [[0.05, 0, 0], [0.11, 0.06, 0], [0.17, 0.055, 0], [0.216, -0.045, 0]], 0.011, s.pentaLeg, 10);
      part(joint, new THREE.ConeGeometry(0.012, 0.068, 7), s.pentaLeg, [0.226, -0.076, 0], [0, 0, Math.PI + 0.31]);
      legs.push({ joint, k });
    }
    return (stage, slow, phase) => {
      const hatched = hatch(stage);
      pod.visible = stage >= 0.42;
      scaleTo(pod, mix(0.72,1.26,smoothstep(0.62,0.90,stage)));
      pod.position.y = -0.29 + 0.13 * hatched + 0.1 * smoothstep(0.62,0.9,stage) + hatched*0.018*Math.sin(TAU*(8*slow+phase));
      pod.rotation.y = -TAU * slow + phase * 6;
      for (const { joint, k } of legs) {
        joint.rotation.z = mix(0.9, 0, hatched) + 0.3 * hatched * Math.sin(TAU * (12 * slow + k / 5));
      }
    };
  }
};
