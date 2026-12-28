// Shared geometry for the Stargate models: the modern, human-built gate. A cast concrete platform
// sunk into a shallow basin, a segmented steel ring with a dark tungsten core, two steel support
// towers with ventilator fans and grilles, cable trays, hazard markings, and cyan status lights.
// Units are tiles; x east, y up, z south. The platform's border is level with the ground (y = 0).
//
// Layout across the 14 tiles (east-west): four tiles of platform, a rail lane (2), a two-tile gap, a
// second rail lane (2), and four more tiles; the lanes are centred two tiles either side of the centre.
// The floor slopes from the border down into a basin (DECK) so the ring can stand lower, and a trench
// across the platform under the ring (TRENCH) holds its lower arc, so the whole ring stays visible
// while its opening at deck level is wide enough for a train on either lane. The `tracks` option sets
// station-mode track into the floor along the lanes, ending at the trench's lip.
//
// One build covers every state of the gate (STATES below):
//   site      the finished floor, the control cabinet, the front east capacitor rack, and the bottom
//             of the ring (8 tiles wide), inside hazard tape round the perimeter
//   stage1-5  each adds to the last: more ring, the machinery housings, the clad towers,
//             the west and east capacitor banks, then the towers' fans and a whole ring
//   ruin      what a destroyed gate leaves: the floor and the ring's bottom, the rest wreckage on the deck
//   complete  the finished gate: clamps and lights on the ring, lights on, markings; the tape is gone
// Nothing but the finished gate lights up: before that its lamps are dark.
// Lit parts carry `userData.glow = {layer: "lights"}`, exported as `glow-lights`; the earlier states have none.
// The finished model isolates these lamps as neutral masks for the cyan and red status tints.
// The finished gate also holds the veil, the active portal's light (tag "veil", see veil() and drawVeil()).
import * as THREE from "three";
import { BALL_HEIGHT, ROUND_DEPTH, WEAR } from "./machines.js";
import { hasCapacitor, hasDrum, machinery, wreckage } from "./stargate-machines.js";
import { factorioTexture, textured } from "./textures.js";
import { beam, faceted, part, tube } from "./geometry.js";

const TAU = Math.PI * 2;
const DEG = Math.PI / 180;

export const HALF = 7;
// Floor heights: the border, the basin floor the lanes cross, and the bottom of the trench.
const GROUND = 0.08;
const DECK = -0.6;
const TRENCH = -2.9;
// The ring stands this far south of the platform's centre, so its height does not pile up over the
// back of the building on screen. The low bed under the ring rises to the north rim over the full
// rear apron; the shorter south slope keeps the ring's lowest point visible from the camera.
export const RING_Z = 2;
const TRENCH_Z = [RING_Z - 1.25, RING_Z + 2.5];
const TRENCH_X = 5.75;
// The ring's inner edge is 3.1 tiles from its axis at deck level, clearing both lanes (to x = +-3).
export const RING = { cy: 2.8, inner: 4.6, mid: 5.05, outer: 5.5 };
const RING_DEPTH = 1.0;
const TOWER = { x: 6.3, width: 1.3, depth: 2.6, top: 4.4 };
const CLAMPS = 9;
const CYAN = 0x2fd2ff;

// Ring arcs are lists of [from, to] in degrees, counter-clockwise from east (90 is the top, 270 the
// bottom); the site's [225, 315] spans the outer edge 8 tiles across. `towers` is 0 none, 1 bare
// frames, 2 clad, 3 finished; `housing` is 0 none, 2 bare casing, 3 finished. `banks` lists the
// capacitor groups in place: the front east rack, and the west and east banks along the back walls.
const STATES = {
  site: { towers: 0, housing: 0, ring: [[225, 315]], banks: ["front"] },
  stage1: { towers: 0, housing: 2, ring: [[205, 335]], banks: ["front"] },
  stage2: { towers: 2, housing: 2, ring: [[180, 360]], banks: ["front"] },
  stage3: { towers: 2, housing: 2, ring: [[150, 390]], banks: ["front", "west"] },
  stage4: { towers: 2, housing: 3, ring: [[115, 425]], banks: ["front", "west", "east"] },
  stage5: { towers: 3, housing: 3, ring: [[0, 360]], banks: ["front", "west", "east"] },
  complete: { towers: 3, housing: 3, ring: [[0, 360]], banks: ["front", "west", "east"] },
  // What a destroyed gate leaves (the remnants): the floor, the stub of the ring's bottom in its
  // trench, and the wreckage of the rest lying on the deck (ruin()).
  ruin: { towers: 0, housing: 0, ring: [], banks: [] }
};

// Vanilla refined concrete for the finished floor (plain concrete for the raw site), so it matches tiles laid around the gate: one 512 px variant of the
// sheet covers 9 tiles, which matches the brick size in game. The tint offsets the renderer's brighter lighting. The site's raw floor is the same concrete, darker and dustier.
const CONCRETE = "base/graphics/terrain/concrete/concrete.png";
const REFINED = "base/graphics/terrain/concrete/refined-concrete.png";

// Diffused amber glass: a warm centre behind the lens, a darker gasket at its
// edge and fine moulded ribs. Normalise over the actual lens outline so adding
// falloff doesn't quietly undo the requested increase in average emitted light.
function amberLens(bottomRatio) {
  const n = 128, canvas = document.createElement('canvas');
  canvas.width = canvas.height = n;
  const ctx = canvas.getContext('2d'), image = ctx.createImageData(n,n);
  const sum = [0,0,0]; let count = 0;
  for (let y=0;y<n;y++) for (let x=0;x<n;x++) {
    const v = 1-(y+.5)/n, halfWidth = bottomRatio+(1-bottomRatio)*v;
    const u = (2*(x+.5)/n-1)/halfWidth;
    const edge = Math.max(0, Math.min(1, (1-Math.abs(u))*5, v*11, (1-v)*11));
    const core = Math.exp(-1.6*u*u-4.8*(v-.58)**2);
    const rib = .96+.04*Math.cos(2*Math.PI*(9*v+.12*u*u));
    const glow = (.23+.77*edge*(.40+.60*core))*rib;
    const channels = [glow,glow*(.60+.40*core),glow*(.38+.62*core)];
    const p = 4*(y*n+x);
    for(let k=0;k<3;k++) { image.data[p+k] = Math.round(255*channels[k]); if(Math.abs(u)<=1) sum[k]+=image.data[p+k]/255; }
    image.data[p+3]=255; if(Math.abs(u)<=1) count++;
  }
  ctx.putImageData(image,0,0);
  const emissive = new THREE.Color(0xff9238).multiply(new THREE.Color(count/sum[0],count/sum[1],count/sum[2]));
  return new THREE.MeshStandardMaterial({color:0x472416, emissive, emissiveMap:new THREE.CanvasTexture(canvas), emissiveIntensity:0.7*1.25, roughness:0.36});
}

// Linear intensity across a neon lens: a bright filament inside a broader glow,
// rolling off toward the mounting lip. A neutral mask serves cyan and alarm red.
function neonProfile() {
  const n = 96, canvas = document.createElement('canvas');
  canvas.width = canvas.height = n;
  const ctx = canvas.getContext('2d'), pixels = ctx.createImageData(n,n);
  for (let y=0;y<n;y++) for (let x=0;x<n;x++) {
    const u = (2*x+1)/n-1, v = (2*y+1)/n-1;
    const glow = (0.08 + 0.48*Math.exp(-2.2*v*v) + 0.44*Math.exp(-12*v*v)) * (1-0.65*u**6);
    const i=4*(y*n+x);
    pixels.data[i]=pixels.data[i+1]=pixels.data[i+2]=Math.round(255*glow);
    pixels.data[i+3]=255;
  }
  ctx.putImageData(pixels,0,0);
  return new THREE.CanvasTexture(canvas);
}

const worn = (material, wear) => { material.userData.wear = wear; return material; };
const keepUV = (material) => { material.userData.keepUV = true; return material; };

export async function materials() {
  return {
    concrete: worn(await factorioTexture(REFINED, { crop: [0, 0, 512], scale: 9, tint: 0xb4b4b4 }), WEAR.floor),
    charred: await factorioTexture(REFINED, { crop: [0, 0, 512], scale: 9, tint: 0x6a645c }),
    raw: await factorioTexture(CONCRETE, { crop: [512, 0, 512], scale: 9, tint: 0x9a8f80 }),
    // Bare structural steel, and the enamel of the pylons and capacitors.
    steel: textured({ color: 0x70706e, panels: 1, offset: 0.5, seam: 4, grime: 0.2, scratches: 0.35, scale: 0.75, metalness: 0.7, roughness: 0.4, seed: 75, wear: WEAR.steel }),
    enamel: textured({ color: 0x545f66, panels: 1, offset: 0.5, seam: 4, studs: 3, grime: 0.2, scratches: 0.3, scale: 1.3, metalness: 0.15, roughness: 0.38, seed: 76, wear: WEAR.paint }),
    // ringSlab supplies polar UVs so the plate courses follow the machined rim.
    ringSteel: keepUV(textured({ offset: [0, 0.5], color: 0x727375, panels: 1, seam: 4, studs: 4, grime: 0.2, scratches: 0.35, metalness: 0.72, roughness: 0.38, seed: 75, wear: { ...WEAR.steel, segments: [RING.cy, 36, 0.12] } })),
    ringCore: textured({ color: 0x353638, grime: 0.3, scratches: 0.4, scale: 1, metalness: 0.7, roughness: 0.4, seed: 79, wear: WEAR.dark }),
    plate: textured({ color: 0x62615e, panels: 1, offset: 0.5, seam: 4, grime: 0.2, scratches: 0.3, scale: 1, metalness: 0.62, roughness: 0.45, seed: 77, wear: WEAR.steel }),
    kerb: textured({ color: 0x4a4a49, panels: 1, seam: 4, studs: 2, grime: 0.2, scratches: 0.3, scale: 1, metalness: 0.5, roughness: 0.55, seed: 77, wear: WEAR.kerb }),
    castDark: textured({ color: 0x373737, panels: 1, offset: 0.5, seam: 3, studs: 3, grime: 0.3, scratches: 0.4, scale: 1.1, metalness: 0.6, roughness: 0.48, seed: 5, wear: WEAR.dark }),
    silver: textured({ color: 0x908e89, grime: 0.25, scratches: 0.35, scale: 0.9, metalness: 0.7, roughness: 0.35, seed: 109, wear: WEAR.steel }),
    // Ribbed copper-brown hose, as on vanilla's silo and reactor.
    hose: worn(new THREE.MeshStandardMaterial({ color: 0x543c2f, metalness: 0.25, roughness: 0.38 }), WEAR.hose),
    coolant: worn(new THREE.MeshStandardMaterial({ color: 0x6e5a49, metalness: 0.65, roughness: 0.35 }), WEAR.pipe),
    drum: textured({ color: 0x9c9787, grime: 0.2, scratches: 0.2, scale: 1, metalness: 0.1, roughness: 0.36, seed: 91, wear: WEAR.paint }),
    panel: textured({ color: 0x4d4f3c, panels: 1, offset: 0.5, seam: 3, studs: 3, grime: 0.2, scratches: 0.3, scale: 1.5, metalness: 0.15, roughness: 0.4, seed: 78, wear: WEAR.paint }),
    chevronCap: textured({ color: 0x323233, grime: 0.20, scratches: 0.34, variation: 0.07, scale: 0.9, metalness: 0.50, roughness: 0.55, seed: 115, wear: WEAR.dark }),
    tread: textured({ color: 0x5f5d56, tread: 6, bump: 6, grime: 0.15, scratches: 0.4, variation: 0.03, scale: 0.8, metalness: 0.55, roughness: 0.6, seed: 57, wear: WEAR.kerb }),
    amber: amberLens(0.19/0.45), sideAmber: amberLens(1),
    tungsten: textured({ color: 0x34373d, panels: 1, grime: 0.3, scratches: 0.4, scale: 1, metalness: 0.75, roughness: 0.4, seed: 79 }),
    grating: textured({ color: 0x403b34, holes: 12, grime: 0.4, scale: 1.2, metalness: 0.6, seed: 81, wear: WEAR.dark }),
    hazard: textured({ color: 0xc9a227, stripes: true, grime: 0.4, scratches: 0.4, scale: 1, metalness: 0.2, seed: 83 }),
    rubber: textured({ color: 0x272420, grime: 0.2, scale: 1, metalness: 0.2, roughness: 0.8, seed: 85 }),
    ceramic: textured({ color: 0xcfc4a6, grime: 0.25, scratches: 0.15, scale: 1, metalness: 0.05, roughness: 0.35, seed: 89, wear: { grime: 0.5, bevel: 0.015 } }),
    // Station-mode track, after the game's rails: brown-grey ballast, dark wooden sleepers, bright rails.
    // Station-mode track (laneTrack()), coloured after the game's rail sheets (rail-stone-path, -inside,
    // -ties, -backplates, -metals), and red steel after its ramps.
    // The bed under the track: riveted dark steel deck plates, with grating between the rails.
    ballast: textured({ color: 0x2c2f34, panels: 3, rivets: true, grime: 0.3, scratches: 0.4, scale: 1, metalness: 0.65, roughness: 0.45, seed: 93 }),
    ballastInner: textured({ color: 0x383c42, holes: 10, grime: 0.3, scale: 1.2, metalness: 0.6, roughness: 0.5, seed: 94 }),
    sleeper: textured({ color: 0x55585c, grime: 0.45, scratches: 0.7, scale: 0.6, metalness: 0, roughness: 0.85, seed: 95 }),
    backplate: textured({ color: 0x77736e, grime: 0.4, rust: 0.2, scale: 1, metalness: 0.5, roughness: 0.6, seed: 96 }),
    // Matte enough that no rail catches a bright reflection where the light hits it.
    rail: Object.assign(textured({ color: 0x5f9cc0, grime: 0.15, scratches: 0.3, scale: 1, metalness: 0.4, roughness: 0.7, seed: 97 }), { envMapIntensity: 0.4 }),
    redSteel: textured({ color: 0x5e221c, panels: 1, grime: 0.4, rust: 0.1, scratches: 0.35, scale: 1, metalness: 0.45, roughness: 0.55, seed: 99 }),
    glow: Object.assign(new THREE.MeshStandardMaterial({ color: 0x0c2b33, emissive: CYAN, emissiveIntensity: 1.4, roughness: 0.4 }), {
      userData: { glow: { layer: "lights" }, tag: "light" }
    })
  };
}

const inArc = (degrees, [from, to]) => (((degrees - from) % 360) + 360) % 360 <= to - from;
const inAnyArc = (degrees, arcs) => arcs.some((arc) => inArc(degrees, arc));
const lerp = (a, b, t) => a + (b - a) * Math.min(1, Math.max(0, t));

/** The floor height at (x, z): level at the border, sloping into the basin, with the trench under the ring. */
function floorHeight(x, z, { trench = true } = {}) {
  const edge = HALF - Math.max(Math.abs(x), Math.abs(z));
  const y = lerp(GROUND, DECK, (edge - 0.75) / 1.5);
  if (!trench || Math.abs(x) >= TRENCH_X || z > TRENCH_Z[1]) return y;
  // Ease into both ends of the long rear slope: a sudden change in its normal reads as a
  // horizontal stripe through the portal. Blend back into the side decks outside the rail lanes.
  const bed = z < TRENCH_Z[0]
    ? lerp(GROUND, TRENCH, smooth((z + HALF) / (TRENCH_Z[0] + HALF)))
    : lerp(TRENCH, DECK, (z - (TRENCH_Z[1] - 1.5)) / 1.5);
  return lerp(y, bed, smooth((TRENCH_X - Math.abs(x)) / 2));
}

// The blast craters of a destroyed gate: [x, z, radius, depth], and the floor's height with them,
// roughened by a little deterministic noise so the slab reads broken rather than smooth.
const CRATERS = [[-0.6, -1.2, 3.6, 1.1], [3.8, -3.6, 1.9, 0.7], [-4.4, 3.4, 1.7, 0.6], [4.6, 4.2, 1.4, 0.5]];
function ruinHeight(x, z) {
  let y = floorHeight(x, z);
  for (const [cx, cz, r, depth] of CRATERS) {
    const d = Math.hypot(x - cx, z - cz) / r;
    // A bowl with a raised, broken lip.
    if (d < 1) y = Math.min(y, y - depth * (1 - d * d));
    else if (d < 1.35) y += 0.18 * Math.sin((d - 1) / 0.35 * Math.PI);
  }
  const n = Math.sin(x * 3.1 + z * 1.7) * Math.cos(z * 2.9 - x * 0.8) + 0.5 * Math.sin(x * 7.3 - z * 6.1);
  // Flat at the border, so the slab still meets the ground in a straight line.
  return y + 0.06 * n * Math.min(1, Math.max(0, (HALF - Math.max(Math.abs(x), Math.abs(z)) - 0.3) / 1));
}

// How far in from the border a ruin's slab is broken off at (x, z): up to about a tile, unevenly,
// so it no longer ends in a sharp square.
function edgeBite(x, z) {
  // Along the border's perimeter, straight lines between random depths at uneven knots: angular, like
  // broken concrete, rather than a smooth wave.
  const t = Math.abs(x) > Math.abs(z) ? z * Math.sign(x) + 20 * Math.sign(x) : x * Math.sign(z) + 40 * Math.sign(z);
  const hash = (k) => { const v = Math.sin(k * 127.1 + 311.7) * 43758.5453; return v - Math.floor(v); };
  const knots = (span, amount) => {
    const k = Math.floor(t / span), f = t / span - k;
    return amount * (hash(k * span) * (1 - f) + hash((k + 1) * span) * f);
  };
  return Math.max(0, knots(0.9, 1.0) + knots(0.37, 0.35) - 0.25);
}

/**
 * Breaks a ruin's slab off along edgeBite(): border vertices are pulled in onto the broken line, which
 * keeps the outline smooth (dropping whole triangles left a staircase), and dip a little at the break.
 */
function brokenEdge(geometry) {
  const position = geometry.attributes.position;
  for (let i = 0; i < position.count; i++) {
    const x = position.getX(i), z = position.getZ(i);
    const bite = edgeBite(x, z);
    const edge = HALF - Math.max(Math.abs(x), Math.abs(z));
    if (edge >= bite + 0.3) continue;
    // Spread the band from the border to bite + 0.3 over bite to bite + 0.3, so no vertex lies beyond.
    const target = bite + (edge / (bite + 0.3)) * 0.3;
    const pull = edge - target;
    if (Math.abs(x) > Math.abs(z)) position.setX(i, x + Math.sign(x) * pull);
    else position.setZ(i, z + Math.sign(z) * pull);
    position.setY(i, position.getY(i) - 0.12 * (1 - edge / (bite + 0.3)));
  }
  geometry.computeVertexNormals();
  return geometry;
}

/** The floor as one height-field mesh, sampled finely enough that the trench walls stay crisp. */
export function floor(root, material, options) {
  const step = 0.125;
  const n = Math.round((HALF * 2) / step);
  const geometry = new THREE.PlaneGeometry(HALF * 2, HALF * 2, n, n);
  geometry.rotateX(-Math.PI / 2);
  const position = geometry.attributes.position;
  const height = options?.ruin ? ruinHeight : (x, z) => floorHeight(x, z, options);
  const straight = HALF - 1;
  for (let i = 0; i < position.count; i++) {
    let x = position.getX(i), z = position.getZ(i);
    const u = Math.abs(x) - straight, v = Math.abs(z) - straight;
    if (u > 0 && v > 0) {
      const k = Math.max(u, v) / Math.hypot(u, v);
      x = Math.sign(x) * (straight + k * u);
      z = Math.sign(z) * (straight + k * v);
    }
    position.setXYZ(i, x, height(x, z), z);
  }
  geometry.computeVertexNormals();
  part(root, options?.ruin ? brokenEdge(geometry) : geometry, material).userData.floor = true;
  // A kerb along the border, so the slab has an edge rather than a paper-thin rim. A ruin's is broken.
  if (options?.ruin) return;
  const radius = 1;
  for (const [w, d, x, z] of [
    [HALF * 2, 0.28, 0, -HALF + 0.14],
    [HALF * 2, 0.28, 0, HALF - 0.14],
    [0.28, HALF * 2, -HALF + 0.14, 0],
    [0.28, HALF * 2, HALF - 0.14, 0]
  ]) {
    part(root, new THREE.BoxGeometry(w > 1 ? 2 * straight : w, 0.32, d > 1 ? 2 * straight : d), options.rim, [x, GROUND - 0.12, z]);
  }
  for (let q = 0; q < 4; q++) {
    const a = q * Math.PI / 2, mid = a + Math.PI / 4;
    const fillet = sector(radius - 0.28, radius, a, a + Math.PI / 2, 0.32, 24);
    part(root, fillet.rotateX(-Math.PI / 2), options.rim, [Math.sign(Math.cos(mid)) * straight, GROUND - 0.12, -Math.sign(Math.sin(mid)) * straight]);
  }
}

/** An annular sector standing in the x-y plane, `depth` thick along z, centred on z = 0. */
export function sector(r0, r1, a0, a1, depth, curveSegments = 4) {
  const shape = new THREE.Shape();
  shape.absarc(0, 0, r1, a0, a1, false);
  shape.absarc(0, 0, r0, a1, a0, true);
  const geometry = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: false, curveSegments });
  geometry.translate(0, 0, -depth / 2);
  return geometry;
}

function ringPoint(degrees, radius, z = 0) {
  const a = degrees * DEG;
  return new THREE.Vector3(Math.cos(a) * radius, RING.cy + Math.sin(a) * radius, RING_Z + z);
}

function trapezoid(wBot, wTop, h, depth, yOffset = 0) {
  const shape = new THREE.Shape();
  shape.moveTo(-wBot / 2, yOffset);
  shape.lineTo(wBot / 2, yOffset);
  shape.lineTo(wTop / 2, yOffset + h);
  shape.lineTo(-wTop / 2, yOffset + h);
  shape.closePath();
  const g = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: false });
  g.translate(0, 0, -depth / 2);
  return g;
}

export function batteredBox(wBot, dBot, wTop, dTop, height) {
  const g = new THREE.BoxGeometry(1, 1, 1);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const top = p.getY(i) > 0;
    p.setXYZ(
      i,
      Math.sign(p.getX(i)) * (top ? wTop : wBot) / 2,
      top ? height / 2 : -height / 2,
      Math.sign(p.getZ(i)) * (top ? dTop : dBot) / 2
    );
  }
  g.computeVertexNormals();
  return faceted(g);
}

// Two tile columns per ten-degree casting. Across its face the rows are arcs
// of constant radius; around the shoulder the rows follow the axial depth.
function ringSlab(r0, r1, a0, a1, depth) {
  const g = sector(r0, r1, a0, a1, depth);
  const {position: p, normal: n, uv} = g.attributes;
  const mid = (a0 + a1) / 2;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i), radius = Math.hypot(x, y);
    const rel = Math.atan2(y, x) - mid;
    const angle = mid + Math.atan2(Math.sin(rel), Math.cos(rel));
    const face = Math.abs(n.getZ(i)) > 0.5;
    const end = !face && Math.abs(x * n.getX(i) + y * n.getY(i)) < radius / 2;
    uv.setXY(i, end ? (radius - r0) / 0.9 : angle / (10 * DEG),
      face ? (radius - 5.03) / 0.78 : z / 1.04);
  }
  return g;
}

const LOCK_SCALE_Y = 0.78 * 0.85;
const LOCK_RADIUS = RING.mid + 0.15 * 0.64 * LOCK_SCALE_Y;

function ring(root, m, arcs, whole) {
  const count = 36;
  const step = TAU / count;
  for (let i = 0; i < count; i++) {
    const a0 = i * step;
    const aMid = a0 + step / 2;
    if (!inAnyArc(aMid / DEG, arcs)) continue;
    const gap = 0.007;

    // Narrow steel rim around the recessed tungsten channel.
    part(root, ringSlab(5.28, RING.outer + 0.04, a0 + gap, a0 + step - gap, RING_DEPTH + 0.04), m.ringSteel, [0, RING.cy, RING_Z]);
    part(root, sector(4.78, 5.28, a0 + gap * 0.5, a0 + step - gap * 0.5, RING_DEPTH * 0.84), m.ringCore, [0, RING.cy, RING_Z]);

    // Plain steel panels with a mechanical seam on both faces of the engineer's ring.
    for (const face of [-1, 1]) {
      const fz = RING_Z + face * (RING_DEPTH * 0.42 + 0.015);
      // Recessed brushed-steel dial plates, with a thin tungsten reveal along both edges.
      part(root, ringSlab(4.84, 5.22, a0 + 0.012, a0 + step - 0.012, 0.035), m.ringSteel,
        [0, RING.cy, fz]);
      // Chamber frame rib at segment boundary
      const rib = new THREE.Group();
      rib.position.set(Math.cos(a0) * 5.03, RING.cy + Math.sin(a0) * 5.03, fz);
      rib.rotation.z = a0 - Math.PI / 2;
      root.add(rib);
      part(rib, new THREE.BoxGeometry(0.045, 0.46, 0.04), m.plate);

    }

    // The inner collar frames the veil.
    part(root, sector(RING.inner - 0.02, 4.78, a0 + gap, a0 + step - gap, RING_DEPTH * 0.94), m.ringCore, [0, RING.cy, RING_Z]);
  }

  if (whole) {
    // Continuous inner horizon emitter glow ring on front and back faces
    for (const face of [-1, 1]) {
      const inner = RING.inner + 0.02, width = 0.07;
      const lens = sector(inner, inner + width, 0, TAU, 0.03, 96);
      const {position, uv} = lens.attributes;
      for (let i=0;i<position.count;i++) uv.setXY(i, 0.5,
        (Math.hypot(position.getX(i), position.getY(i)) - inner) / width);
      part(root, lens, m.glow,
        [0, RING.cy, RING_Z + face * (RING_DEPTH * 0.47 + 0.015)]);
    }
  }
  for (let i = 0; i < CLAMPS; i++) {
    const a = 90 + i * 360 / CLAMPS;
    if (!inAnyArc(a, arcs)) continue;
    const g = new THREE.Group();
    g.position.copy(ringPoint(a, LOCK_RADIUS));
    g.rotation.z = (a - 90) * DEG;
    root.add(g);
    fieldLock(g, m, i === 0);
  }
}

// Local Y points radially outwards. A detached lock uses the same casting in the wreck.
function fieldLock(g, m, apex) {
  // Keep the saddle wrapped around the ring's full depth, but leave more of the
  // panel visible between the locks. The arc tip projection uses this Y scale.
  g.scale.set(0.72 * 0.85, LOCK_SCALE_Y, 1);
  // Seat the bottom of the dark cap on the outer steel skin, independently of
  // the smaller face lights. The saddle overlaps the cap by 0.02 local units.
  const topOut = (RING.outer + 0.04 - LOCK_RADIUS) / LOCK_SCALE_Y + 0.02;
  const scaleW = apex ? 1.1 : 1;
  part(g, trapezoid(0.68 * scaleW, 1.08 * scaleW, topOut - 0.15, RING_DEPTH + 0.22, 0.15), m.castDark);
  // Crown brow cap above the outer rim
  part(g, trapezoid(0.96 * scaleW, 0.76 * scaleW, 0.16, RING_DEPTH + 0.26, topOut - 0.02),
    m.chevronCap);
  // Tapered V-hood extending down across both front and back faces toward RING.inner
  for (const face of [-1, 1]) {
    const fz = face * (RING_DEPTH / 2 + 0.08);
    // Halve relief measured from the ring's steel face, not from its centreline.
    const relief = new THREE.Group();
    relief.scale.z = 0.5;
    relief.position.z = face * (RING_DEPTH + 0.04) / 2 * (1 - relief.scale.z);
    g.add(relief);
    // Main V-frame plate tapering from wide outer shoulders down to inner V-point
    part(relief, trapezoid(0.32 * scaleW, 1.04 * scaleW, 0.88, 0.12, -0.36), m.castDark, [0, 0, fz]);
    // Clip the meeting point into a short cast nose with eased corners. The
    // inner reveal follows it, so the two arms don't converge into a spike.
    const dx = 0.39 * scaleW, dy = 0.76, len = Math.hypot(dx, dy);
    const sin = dx / len, cos = dy / len, half = 0.135 / 2;
    const lightLen = len * 0.46, lightY = len * (0.25 - 0.30 * 0.46);
    const top = lightY + lightLen / 2, x = 0.208 * scaleW + top * sin, y = 0.06 + top * cos;
    const join = 0.06 - 0.208 * scaleW * cos / sin;
    const xo = x + half * cos, yo = y - half * sin, xi = x - half * cos, yi = y + half * sin;
    const outline = new THREE.Shape();
    const nose = 0.085 * scaleW, ease = 0.025 * scaleW, slope = cos / sin;
    const bottom = join - half / sin + nose * slope;
    const inner = 0.045 * scaleW, notch = join + half / sin + inner * slope;
    outline.moveTo(-nose + ease, bottom);
    outline.lineTo(nose - ease, bottom);
    outline.quadraticCurveTo(nose, bottom, nose + ease, bottom + ease * slope);
    for (const [px, py] of [[xo, yo], [xi, yi], [inner, notch], [-inner, notch], [-xi, yi], [-xo, yo], [-nose - ease, bottom + ease * slope]]) outline.lineTo(px, py);
    outline.quadraticCurveTo(-nose, bottom, -nose + ease, bottom);
    outline.closePath();
    const sideOffset = -0.05 * (yi - bottom);
    const wall = new THREE.ExtrudeGeometry(outline, {depth: 0.105, bevelEnabled: false});
    part(relief, wall.translate(0, 0, -0.105 / 2), m.plate, [0, sideOffset, fz + face * 0.09]);
    for (const sx of [-1, 1]) {
      const arm = new THREE.Group();
      arm.position.set(sx * 0.208 * scaleW, 0.06 + sideOffset, fz + face * 0.09);
      arm.rotation.z = -sx * Math.atan2(0.39 * scaleW, 0.76);
      relief.add(arm);
      part(arm, new THREE.BoxGeometry(0.074, lightLen, 0.045), m.sideAmber ?? m.amber,
        [sx * 0.04, lightY, face * 0.065]);
    }
    // A solid amber keystone in a raised dark bezel, separate from the shoulder lights.
    const blockLift = 0.30 * 0.30;
    part(relief, trapezoid(0.25 * scaleW, 0.54 * scaleW, 0.38, 0.095, 0.055 + blockLift), m.chevronCap,
      [0, 0, fz + face * 0.10]);
    const glass = trapezoid(0.19 * scaleW, 0.45 * scaleW, 0.30, 0.045, 0.10 + blockLift);
    const {position, uv} = glass.attributes;
    for (let i=0;i<position.count;i++) uv.setXY(i, .5+position.getX(i)/(.45*scaleW), (position.getY(i)-.10-blockLift)/.30);
    part(relief, glass, m.amber,
      [0, 0, fz + face * 0.165]);
  }
}

/** A ventilator: a round steel frame with a dark hub and swept blades, facing along `normal`. */
function fan(root, m, position, normal, radius) {
  const group = new THREE.Group();
  group.position.set(...position);
  group.lookAt(new THREE.Vector3(...position).add(new THREE.Vector3(...normal)));
  root.add(group);
  const frame = new THREE.TorusGeometry(radius, radius * 0.12, 6, 24);
  part(group, frame, m.plate);
  part(group, new THREE.CircleGeometry(radius, 24), m.rubber, [0, 0, -0.02]);
  part(group, new THREE.CylinderGeometry(radius * 0.22, radius * 0.22, 0.08, 12), m.steel, [0, 0, 0.02], [Math.PI / 2, 0, 0]);
  for (let i = 0; i < 5; i++) {
    const blade = part(group, new THREE.BoxGeometry(radius * 0.75, radius * 0.26, 0.02), m.plate, [0, 0, 0.01]);
    const a = (i / 5) * TAU;
    blade.position.set(Math.cos(a) * radius * 0.5, Math.sin(a) * radius * 0.5, 0.01);
    blade.rotation.set(0.5, 0, a);
  }
  for (let i = -2; i <= 2; i++) {
    part(group, new THREE.BoxGeometry(radius * 2, 0.025, 0.025), m.steel, [0, i * radius * 0.38, 0.06]);
  }
}

function flanks(root, m, spec) {
  if (!spec.housing) return;
  const depth = 2.7;
  for (const side of [-1, 1]) {
    // The lower cradle follows the ring into its trench.
    const inner = 5.72;
    const bottom = DECK - 0.5;
    const R = RING.outer + 0.04;
    const low = Math.asin((bottom - RING.cy) / R);
    const high = Math.asin((2.65 - RING.cy) / R);
    const shape = new THREE.Shape();
    shape.moveTo(side * inner, 2.65);
    shape.lineTo(side * inner, bottom);
    for (let i = 0; i <= 18; i++) {
      const a = low + (high - low) * (i / 18);
      shape.lineTo(side * Math.cos(a) * R, RING.cy + Math.sin(a) * R);
    }
    const geo = new THREE.ExtrudeGeometry(shape, { depth: depth + 0.16, bevelEnabled: false });
    geo.translate(0, 0, -(depth + 0.16) / 2);
    part(root, geo, m.plate, [0, 0, RING_Z]);

    const front = RING_Z + depth / 2 + 0.08;
    if (spec.towers === 3) {
      // Plug each hose into the pylon face and turn back into a socket on the ring.
      // The short straight entries set the bend direction through the strain reliefs.
      const z = front - 0.05;
      part(root, batteredBox(0.65, 0.28, 0.60, 0.28, 0.40), m.plate, [side * 6.18, 2.45, z]);
      for (let k = 0; k < 2; k++) {
        const x = side * (6.05 + 0.26 * k);
        // Anchor on the ring plate halfway along each gap, clear of the lit V faces.
        const deg = k === 0 ? (50 + 10) / 2 : (-30 - 70) / 2;
        const end = ringPoint(side > 0 ? deg : 180 - deg, 5.34, 0.52);
        const at = (dx, y, depth) => [side * dx, y, depth];
        // Fan out in front of the cradle first. Only turn back toward the ring
        // once inside the casing's curved edge, above the sloping concrete bed.
        const bend = k === 0 ? [at(6.11,3.23,z+0.46), at(6.10,4.67,z+0.31), at(5.87,5.32,z+0.09), at(5.30,5.52,z-0.18)]
          : [at(6.12,2.00,z+0.56), at(5.75,1.22,z+0.57), at(5.22,0.55,z+0.48),
             at(4.59,-0.20,z+0.39), at(3.96,-0.87,z+0.18)];
        const points = [[x,2.45,z+0.07],[x,2.45,z+0.37],...bend,
          [end.x+side*0.13,end.y+0.10,end.z+0.57],[end.x,end.y,end.z+0.26],end.toArray()];
        // A shallow helical groove in the steel jacket catches the light on bends.
        // TubeGeometry samples by arc length, so the winding pitch stays constant.
        const path = new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p)));
        const turns = Math.round(path.getLength() / 0.13);
        const segments = turns * 10, sides = 16;
        const jacket = new THREE.TubeGeometry(path, segments, 0.089, sides, false);
        const pos = jacket.attributes.position, normal = jacket.attributes.normal;
        for (let j = 0; j <= segments; j++) for (let s = 0; s <= sides; s++) {
          const i = j * (sides + 1) + s;
          const groove = -0.011 * (0.5 + 0.5 * Math.cos(TAU * (turns*j/segments - s/sides))) ** 2;
          pos.setXYZ(i, pos.getX(i)+groove*normal.getX(i), pos.getY(i)+groove*normal.getY(i), pos.getZ(i)+groove*normal.getZ(i));
        }
        jacket.computeVertexNormals();
        const cable = part(root, jacket, m.hose);
        for (const t of [0.20, 0.76]) {
          const sleeve = part(root, new THREE.CylinderGeometry(0.103,0.103,0.14,16), m.silver, path.getPointAt(t).toArray());
          sleeve.quaternion.setFromUnitVectors(new THREE.Vector3(0,1,0),path.getTangentAt(t));
        }
        const verts = cable.geometry.attributes.position;
        for (let i = 0; i < verts.count; i++) {
          if (verts.getY(i) - floorHeight(verts.getX(i), verts.getZ(i)) < 0.14)
            throw new Error('Chevron lead too close to the concrete');
        }
        for (const [px,py,pz] of [[x,2.45,z+0.14],end.toArray()]) {
          for (const [dz,r,len,mat,n] of [[0.035,0.154,0.10,m.plate,6],[0.12,0.117,0.09,m.silver,12],[0.20,0.096,0.09,m.castDark,16]]) {
            part(root,new THREE.CylinderGeometry(r,r,len,n),mat,[px,py,pz+dz],[Math.PI/2,0,0]);
          }
        }
      }
    }
    if (!spec.towers) continue;
    const cx = side * 6.28;
    const baseH = 2.74 - TRENCH;
    part(root, batteredBox(1.44, depth + 0.14, 1.24, depth - 0.06, baseH), m.castDark, [cx, TRENCH + baseH / 2, RING_Z]);
    part(root, batteredBox(1.10, 0.14, 0.98, 0.14, 1.7), m.enamel, [cx, 1.45, RING_Z + depth / 2 + 0.02]);
    part(root, new THREE.BoxGeometry(0.76, 0.62, 0.06), m.grating, [cx, 1.25, RING_Z + depth / 2 + 0.08]);
    part(root, new THREE.BoxGeometry(0.66, 0.08, 0.05), m.glow, [cx, 1.85, RING_Z + depth / 2 + 0.08]);
    part(root, batteredBox(0.72, 0.44, 0.62, 0.36, 0.52), m.plate, [cx, GROUND + 0.26, RING_Z + depth / 2 + 0.28]);
    // Machined equator flange right below y = 2.8
    part(root, new THREE.BoxGeometry(1.38, 0.16, depth + 0.08), m.castDark, [cx, 2.70, RING_Z]);

    // The head starts just above the render split, with the heat sink and cryostat on its roof.
    part(root, batteredBox(1.22, depth - 0.14, 1.02, depth - 0.36, 1.35), m.enamel, [cx, 2.84 + 0.675, RING_Z]);
    part(root, new THREE.BoxGeometry(1.10, 0.12, depth - 0.28), m.castDark, [cx, 4.25, RING_Z]);
    if (spec.towers < 3) continue;
    // Finned radiator stack on the south half of the roof
    for (let k = 0; k < 7; k++) {
      part(root, new THREE.BoxGeometry(0.84, 0.42, 0.045), m.silver, [cx, 4.52, RING_Z + 0.15 + k * 0.15]);
    }
    fan(root, m, [cx, 3.49, RING_Z + 1.26], [0, 0.081, 1], 0.4);
    if (!hasDrum(side)) continue;
    // Frosted cryo expansion drum on the north half of the roof
    part(root, round(new THREE.CylinderGeometry(0.28, 0.28, 0.62, 32)), m.drum, [cx - side * 0.08, 4.62, RING_Z - 0.55]);
    part(root, ball(new THREE.SphereGeometry(0.28, 32, 12, 0, TAU, 0, Math.PI / 2)), m.drum, [cx - side * 0.08, 4.93, RING_Z - 0.55]);
    for (const h of [4.43, 4.82]) part(root, round(new THREE.CylinderGeometry(0.30, 0.30, 0.065, 32)), m.plate, [cx - side * 0.08, h, RING_Z - 0.55]);
  }
}

// Station-mode track (stargate/scripts/railway.lua): one lane on the centre line, or two either side.
export const TRACK_LANES = { single: [0], double: [-2, 2] };
// Where the track stops: an eighth of a tile into the ring's front face. It runs over the ring's
// lower arc, which lies in the trench below it.
const TRACK_END = RING_Z + RING_DEPTH / 2 - 0.125;
// Half the rail gauge: the game's rail heads are 38 px from the centre at 64 px a tile (measured
// against vanilla rails in game; 36 px left ours two pixels inside theirs at the gate's edge).
const GAUGE = 0.59375;

// The track's height on its ramp: level with the ground at the gate's edge, rising gently to
// RAMP_TOP at the ring, so it crosses the basin and the ring's lower arc above them.
const RAMP_TOP = DECK + 0.05;
const trackHeight = (z) => lerp(GROUND, RAMP_TOP, Math.min(1, (HALF - z) / (HALF - TRACK_END)));
// Where the track ends behind the ring: level at RAMP_TOP through the ring and on behind it, far
// enough that the ring's upper part hides its end on screen.
const TRACK_FAR = RING_Z - 5.406;

/**
 * Track along lane `x` after the game's rail ramps, tagged `userData.track = x`: a riveted steel deck
 * with grating between the rails, edge lips and cyan marker studs, ties,
 * backplates, and rails sized and coloured after the game's rail sheets, carried by red steel trusses along both sides over a
 * dark recessed core, from the gate's south edge, where red foot blocks anchor the ramp and the game's
 * rails join it, over the basin and the ring's lower arc into the ring.
 */
function laneTrack(root, m, x) {
  // Keep the lane identity on each part: the base includes this lane in station mode, and
  // the shared frozen base draws only its visible rail pixels as a cropped overlay.
  const add = (mesh) => { mesh.userData.track = x; return mesh; };
  const step = 0.25;
  // Over the last EASE tiles before the gate's edge every layer above the ramp sinks to nothing, so
  // the track meets the game's rails flush: a raised end there showed its front face as a dark band.
  const EASE = 0.8;
  // Only the rail heads run on OVER past the edge, flat on the ground, to meet the game's rail metal,
  // which starts a little inside its tile; the deck stops at the edge so it never covers the game's
  // ties (seen in game). Sunk to ground level there, the deck's end is drawn where the edge is.
  const OVER = 0.25;
  const k = (z) => Math.min(1, Math.max(0, (HALF - z) / EASE));
  const base = (z) => Math.min(floorHeight(x, z), trackHeight(z)) - 0.05 * k(z);
  for (let z = TRACK_FAR; z < HALF - 0.001; z += step) {
    const zc = z + step / 2;
    const top = trackHeight(zc);
    // The core under the track, set back between the trusses so it reads as shadowed structure.
    add(part(root, new THREE.BoxGeometry(1.7, top - base(zc), step + 0.01), m.tungsten, [x, (top + base(zc)) / 2, zc]));
  }
  // The track, measured from the game's straight rail sheets at 64 px a tile: ballast 2.06 tiles
  // wide with a raised inner bed 1.15 wide, ties 1.5 long and 0.16 thick every 0.406, backplates and
  // rail heads 0.5625 either side of the centre.
  const along = (top, w, h, material) => {
    for (let z = TRACK_FAR; z < HALF - 0.001; z += step) {
      const zc = z + step / 2;
      const e = Math.max(k(zc), 0.02);
      add(part(root, new THREE.BoxGeometry(w, h * e, step + 0.01), material, [x, trackHeight(zc) + (top - h / 2) * e, zc]));
    }
  };
  along(0.05, 2.06, 0.05, m.ballast);
  along(0.08, 1.15, 0.05, m.ballastInner);
  // Steel lips along the deck's edges, with a cyan marker stud every tile.
  for (const side of [-1, 1]) {
    const lip = [];
    for (let z = TRACK_FAR; z <= HALF + 0.001; z += 0.25) lip.push([x + side * 0.98, trackHeight(z) + 0.07 * k(z), z]);
    add(tube(root, lip, 0.04, m.plate, 48));
    for (let z = HALF - 0.5; z > TRACK_FAR + 0.3; z -= 1) {
      add(part(root, new THREE.BoxGeometry(0.08, 0.03, 0.14), m.glow, [x + side * 0.86, trackHeight(z) + 0.065, z]));
    }
  }
  // From the gate's edge inwards, the first tie flush with it; tall enough to read as blocks with
  // shaded sides.
  for (let z = HALF - 0.08; z > TRACK_FAR + 0.08; z -= 0.406) {
    const e = Math.max(k(z), 0.3);
    add(part(root, new THREE.BoxGeometry(1.5, 0.1 * e, 0.16), m.sleeper, [x, trackHeight(z) + 0.1 * e, z]));
  }
  for (const dx of [-GAUGE, GAUGE]) {
    const plates = [], heads = [];
    // Every 0.25 tiles from the back, then the edge and OVER past it, so they reach the game's rails
    // without a dark break (the steps alone stopped short of it).
    const zs = [];
    for (let z = TRACK_FAR; z < HALF - 0.05; z += 0.25) zs.push(z);
    zs.push(HALF, HALF + OVER);
    for (const z of zs) {
      // Flat past the edge, lying on the game's rail heads rather than standing above them.
      const e = z > HALF ? 0.15 : 0.35 + 0.65 * k(z);
      plates.push([x + dx, trackHeight(z) + 0.13 * e, z]);
      heads.push([x + dx, trackHeight(z) + 0.17 * e, z]);
    }
    add(tube(root, plates, 0.07, m.backplate, 64));
    add(tube(root, heads, 0.035, m.rail, 64));
  }
  // The side trusses: a top chord level with the ballast, a bottom chord on the floor, posts every
  // tile, and a diagonal in each bay. Off while trying the track without them.
  const TRUSSES = false;
  for (const dx of TRUSSES ? [-1, 1] : []) {
    const sx = x + dx;
    const chord = (y) => {
      const points = [];
      for (let z = TRACK_FAR; z <= HALF - 0.6 + 0.001; z += 0.25) points.push([sx, y(z), z]);
      add(tube(root, points, 0.07, m.redSteel, 48));
    };
    chord((z) => trackHeight(z) + 0.06);
    chord((z) => base(z) + 0.12);
    for (let z = HALF - 0.6; z > TRACK_END + 0.2; z -= 1) {
      add(part(root, new THREE.BoxGeometry(0.12, trackHeight(z) - base(z), 0.12), m.redSteel, [sx, (trackHeight(z) + base(z)) / 2, z]));
      const z2 = Math.max(TRACK_END, z - 1);
      add(beam(root, new THREE.Vector3(sx, base(z) + 0.12, z), new THREE.Vector3(sx, trackHeight(z2) + 0.06, z2), 0.04, m.redSteel, 6));
    }
    // The foot block anchoring the ramp at the gate's edge.
    const z = HALF - 0.45;
    add(part(root, new THREE.BoxGeometry(0.34, 0.42, 0.7), m.redSteel, [sx + dx * 0.05, GROUND + 0.21, z]));
    add(part(root, new THREE.BoxGeometry(0.44, 0.08, 0.8), m.plate, [sx + dx * 0.05, GROUND + 0.04, z]));
    add(part(root, new THREE.BoxGeometry(0.2, 0.12, 0.2), m.tungsten, [sx + dx * 0.05, GROUND + 0.48, z + 0.1]));
  }
}

// Direction chevrons for a two-track station: low steel plates on the concrete either side of each
// lane, pointing the way its trains run. Tagged `userData.chevrons` with the layout they belong to:
// "right" has trains leave on the east lane (x = +2) and arrive on the west, "left" the reverse
// (stargate/scripts/railway.lua LAYOUTS).
const CHEVRON = { offset: 1.32, arm: 0.3, width: 0.08, height: 0.07, rows: [6.45, 5.45, 4.6] };
function chevrons(root, m) {
  for (const layout of ["right", "left"]) {
    for (const lane of TRACK_LANES.double) {
      const departs = (lane > 0) === (layout === "right");
      // North (-z, into the ring) on the departure lane, south on the arrival lane.
      const dir = departs ? -1 : 1;
      for (const side of [-1, 1]) for (const z of CHEVRON.rows) {
        const x = lane + side * CHEVRON.offset;
        const y = floorHeight(x, z) + CHEVRON.height / 2;
        for (const s of [-1, 1]) {
          // Each arm runs from the tip back and out to one side at 45 degrees, centred on the row so
          // chevrons pointing either way line up.
          const h = CHEVRON.arm / Math.SQRT2 / 2;
          const mesh = part(root, new THREE.BoxGeometry(CHEVRON.arm, CHEVRON.height, CHEVRON.width), m.plate,
            [x + s * h, y, z], [0, s * dir * Math.PI / 4, 0]);
          mesh.userData.chevrons = layout;
        }
      }
    }
  }
}

function tracks(root, m, lanes) {
  for (const x of lanes) laneTrack(root, m, x);
  if (lanes.some((x) => TRACK_LANES.double.includes(x))) chevrons(root, m);
}

function finishDeck(root, m) {
  // Perimeter tie-down cleats along north and south edges
  for (const sz of [-1, 1]) {
    for (const x of [-4.2, -1.5, 1.5, 4.2]) {
      part(root, new THREE.BoxGeometry(0.42, 0.06, 0.22), m.castDark, [x, GROUND + 0.03, sz * (HALF - 0.22)]);
    }
  }
  // Corner bollards with status beacons
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) {
    const inset = 0.66;
    const x = sx * (HALF - inset), z = sz * (HALF - inset);
    part(root, batteredBox(0.66, 0.66, 0.48, 0.48, 0.26), m.castDark, [x, GROUND + 0.13, z]);
    part(root, new THREE.BoxGeometry(0.50, 0.04, 0.50), m.steel, [x, GROUND + 0.27, z]);
    part(root, new THREE.BoxGeometry(0.30, 0.06, 0.30), m.glow, [x, GROUND + 0.31, z]);
  }
}

function trench(root, m) {
  // Deep pit floor grating & stabilizer cradle under the ring's bottom arc
  part(root, new THREE.BoxGeometry(7.6, 0.12, 2.2), m.castDark, [0, TRENCH + 0.04, RING_Z]);
  part(root, new THREE.BoxGeometry(7.2, 0.05, 1.9), m.grating, [0, TRENCH + 0.12, RING_Z]);
  for (const x of [-2.8, -1.0, 1.0, 2.8]) {
    part(root, new THREE.BoxGeometry(0.22, 0.28, 2.3), m.castDark, [x, TRENCH + 0.14, RING_Z]);
  }
  const lipZ = 4.42;
  part(root, batteredBox(9.2, 0.48, 9.0, 0.32, 0.28), m.castDark, [0, DECK - 0.08, lipZ]);
  // Grated cable channels run beside the tread plates.
  for (const sx of [-1, 1]) {
    part(root, new THREE.BoxGeometry(1.35, 0.05, 2.4), m.tread, [sx * 3.85, DECK + 0.04, 5.2]);
    // Recessed glowing bus trench from front/side gear into the ring pit
    part(root, new THREE.BoxGeometry(0.34, 0.06, 2.2), m.castDark, [sx * 3.35, DECK + 0.03, 5.2]);
    part(root, new THREE.BoxGeometry(0.12, 0.04, 2.05), m.glow, [sx * 3.35, DECK + 0.06, 5.2]);
    part(root, new THREE.BoxGeometry(0.28, 0.05, 2.08), m.grating, [sx * 3.35, DECK + 0.07, 5.2]);
  }
  // Separate bolted plates give the sill visible joints at normal game zoom.
  for (let i = 0; i < 6; i++) {
    const x = (i - 2.5) * 1.06;
    part(root, new THREE.BoxGeometry(1.045, 0.08, 0.43), m.tread, [x, DECK + 0.06, lipZ + 0.08]);
    for (const dx of [-0.42, 0.42]) part(root, new THREE.CylinderGeometry(0.037, 0.043, 0.026, 6), m.silver, [x + dx, DECK + 0.113, lipZ + 0.22]);
  }
  // Flush steel deck hatches in the center embarkation apron
  for (const x of [-1.6, 1.6]) {
    const y = floorHeight(x, 5.4);
    part(root, new THREE.BoxGeometry(0.95, 0.04, 0.75), m.plate, [x, y + 0.02, 5.4]);
    part(root, new THREE.BoxGeometry(0.82, 0.05, 0.62), m.grating, [x, y + 0.03, 5.4]);
  }
}

/** Squashes an upright round part front to back, so it reads as an oval (ROUND_DEPTH). */
const round = (geometry) => geometry.scale(1, 1, ROUND_DEPTH);
/** Flattens a ball or an upright dome so its outline is a circle (BALL_HEIGHT). */
const ball = (geometry) => geometry.scale(1, BALL_HEIGHT, ROUND_DEPTH);

function capacitorCan(parent, m, x, z, base, height) {
  const r = 0.30;
  part(parent, round(new THREE.CylinderGeometry(r + 0.05, r + 0.09, 0.18, 16)), m.castDark, [x, base + 0.09, z]);
  part(parent, round(new THREE.CylinderGeometry(r, r, height, 16)), m.enamel, [x, base + height / 2, z]);
  for (const f of [0.3, 0.55]) {
    part(parent, round(new THREE.CylinderGeometry(r + 0.026, r + 0.026, 0.055, 16)), m.steel, [x, base + height * f, z]);
  }
  part(parent, round(new THREE.CylinderGeometry(r + 0.014, r + 0.014, 0.10, 16)),
    m.glow, [x, base + height * 0.8, z]);
  part(parent, round(new THREE.CylinderGeometry(r * 0.75, r, 0.08, 16)), m.steel, [x, base + height + 0.04, z]);
  for (let i = 0; i < 3; i++) {
    part(parent, round(new THREE.CylinderGeometry(0.15, 0.17, 0.06, 12)), m.ceramic, [x, base + height + 0.12 + i * 0.09, z]);
  }
  part(parent, round(new THREE.CylinderGeometry(0.08, 0.08, 0.12, 8)), m.silver, [x, base + height + 0.38, z]);
  return base + height + 0.42;
}

function banksAndConsole(root, m, spec) {
  const towerNorth = RING_Z - 1.35;
  const busMat = m.castDark;
  // Rear West & East Supercapacitor Banks
  for (const side of [-1, 1]) {
    if (!spec.banks.includes(side < 0 ? "west" : "east")) continue;
    const bank = new THREE.Group();
    root.add(bank);
    const rows = [4.75, 6.05];
    const zs = [-5.0, -3.7, -2.4, -1.1];
    const plinthX = (rows[0] + rows[1]) / 2;
    part(bank, batteredBox(2.42, 5.75, 2.26, 5.55, 0.24), m.castDark, [side * plinthX, GROUND + 0.12, -3.3]);
    part(bank, new THREE.BoxGeometry(0.56, 0.05, 5.35), m.grating, [side * plinthX, GROUND + 0.25, -3.3]);
    let first = zs[0];
    for (const x of rows) {
      let top = 0;
      const cans = zs.filter((z) => hasCapacitor(side * x, z));
      first = Math.max(first, cans[0]);
      for (const z of cans) top = capacitorCan(bank, m, side * x, z, GROUND + 0.24, 1.18);
      part(bank, new THREE.BoxGeometry(0.12, 0.08, cans[cans.length - 1] - cans[0] + 0.32), busMat,
        [side * x, top + 0.01, (cans[0] + cans[cans.length - 1]) / 2]);
      const tx = side * (x === rows[0] ? 6.03 : 6.39);
      tube(bank, [[side*x,top,-1.05],[side*x,top,-0.87],[(side*x+tx)/2,top-0.18,-0.52],[tx,1.94,0.12],[tx,1.94,towerNorth+0.13]], 0.068, m.rubber, 32);
      part(bank,new THREE.CylinderGeometry(0.13,0.13,0.26,8),m.steel,[tx,1.94,towerNorth],[Math.PI/2,0,0]);
    }
    part(bank, new THREE.BoxGeometry(rows[1] - rows[0] + 0.14, 0.08, 0.12), busMat, [side * plinthX, GROUND + 1.86, first - 0.05]);

    // Frosted coolant lines run from the north manifold to the tower.
    const cooler = [side * plinthX, -6.12];
    part(bank, batteredBox(2.2, 0.82, 1.98, 0.68, 0.62), m.enamel, [cooler[0], GROUND + 0.31, cooler[1]]).userData.device = true;
    for (const x of rows) {
      const lx = side * (x + (x === rows[0] ? 0.38 : -0.38));
      tube(bank, [[lx, GROUND + 0.46, cooler[1] + 0.35], [lx, GROUND + 0.46, zs[0]], [lx, GROUND + 0.46, zs[zs.length - 1]], [lx, GROUND + 0.9, towerNorth]], 0.07, m.coolant, 24);
    }
    part(bank, new THREE.BoxGeometry(0.55, 0.07, 0.04), m.glow, [cooler[0], GROUND + 0.46, cooler[1] + 0.38]);

    if (side < 0) {
      const bounds = new THREE.Box3();
      bank.traverse((mesh) => {
        if (mesh.isMesh && bounds.setFromObject(mesh).max.y > GROUND + 0.9) mesh.userData.noCastShadow = true;
      });
    }
  }

  // Front east buffer rack, opposite the console.
  const x0 = 5.4, z0 = 5.0;
  part(root, batteredBox(1.68, 2.75, 1.52, 2.58, 0.24), m.castDark, [x0, GROUND + 0.12, z0 + 0.65]);
  for (const dx of [-0.38, 0.38]) for (const dz of [0, 1.3]) capacitorCan(root, m, x0 + dx, z0 + dz, GROUND + 0.24, 0.88);
  part(root, new THREE.BoxGeometry(0.92, 0.08, 0.11), busMat, [x0, GROUND + 1.54, z0]);
  part(root, new THREE.BoxGeometry(0.92, 0.08, 0.11), busMat, [x0, GROUND + 1.54, z0 + 1.3]);
  part(root, new THREE.BoxGeometry(0.10, 0.08, 1.4), busMat, [x0, GROUND + 1.54, z0 + 0.65]);
  if (spec.towers) tube(root, [[x0, GROUND + 1.54, z0 - 0.05], [x0 + 0.48, GROUND + 1.25, RING_Z + 1.55], [6.25, 1.55, RING_Z + 1.35]], 0.06, busMat, 16);
  // Front west dialing console.
  const cx = -5.4, cz = 5.95;
  part(root, batteredBox(1.66, 1.24, 1.50, 1.08, 0.22), m.castDark, [cx, GROUND + 0.11, cz]);
  part(root, batteredBox(1.48, 0.98, 1.34, 0.82, 0.92), m.panel, [cx, GROUND + 0.68, cz - 0.06]);
  part(root, new THREE.BoxGeometry(1.38, 0.10, 0.86), m.castDark, [cx, GROUND + 1.16, cz - 0.04], [0.30, 0, 0]);
  // Screens follow the slope of the desk.
  // The screens and the front status strip make the console layer (models/stargate.js) instead of
  // lighting with the lamps: the large screen shows the gate's role, the small one blinks for
  // arrivals, and the strip shows the charge.
  const screens = [
    part(root, new THREE.BoxGeometry(0.52, 0.04, 0.42), m.glow, [cx - 0.22, GROUND + 1.22, cz - 0.04], [0.30, 0, 0]),
    part(root, new THREE.BoxGeometry(0.24, 0.04, 0.28), m.glow, [cx + 0.22, GROUND + 1.22, cz - 0.08], [0.30, 0, 0])];
  // Two breaker levers stand beside the screens.
  for (const [lx, mat] of [[0.46, m.plate], [0.58, m.glow]]) {
    part(root, new THREE.CylinderGeometry(0.022, 0.022, 0.22, 8), m.castDark, [cx + lx, GROUND + 1.28, cz + 0.08], [0.45, 0, 0]);
    part(root, ball(new THREE.SphereGeometry(0.042, 10, 8)), mat, [cx + lx, GROUND + 1.38, cz + 0.13]);
  }
  // Front grille + status strip + compact subspace antenna mast on back corner
  part(root, new THREE.BoxGeometry(0.96, 0.42, 0.05), m.grating, [cx, GROUND + 0.64, cz + 0.42]);
  screens.push(part(root, new THREE.BoxGeometry(0.68, 0.06, 0.05), m.glow, [cx, GROUND + 0.96, cz + 0.40]));
  for (const screen of screens) screen.userData.console = true;
  part(root, new THREE.CylinderGeometry(0.035, 0.05, 0.75, 8), m.steel, [cx - 0.56, GROUND + 1.48, cz - 0.34]);
  part(root, ball(new THREE.SphereGeometry(0.065, 12, 8)), m.glow, [cx - 0.56, GROUND + 1.88, cz - 0.34]);
  // Heavy cable tray + twin power hoses into the west flank cradle
  const trayLen = (cz - 0.5) - (RING_Z + 1.38);
  part(root, new THREE.BoxGeometry(0.46, 0.12, trayLen), m.castDark, [cx, GROUND + 0.06, (cz - 0.5 + RING_Z + 1.38) / 2]);
  part(root, new THREE.BoxGeometry(0.38, 0.04, trayLen - 0.06), m.grating, [cx, GROUND + 0.13, (cz - 0.5 + RING_Z + 1.38) / 2]);
  if (!spec.towers) return;
  for (const dx of [-0.12, 0.12]) {
    tube(root, [[cx + dx, GROUND + 0.35, cz - 0.48], [cx + dx - 0.25, GROUND + 0.22, RING_Z + 2.1], [-6.15, 0.95, RING_Z + 1.38]], 0.05, m.rubber, 16);
  }
}

/** Yellow and black hazard tape on short posts round the platform's edge while the gate is built. */
function tape(root, m) {
  const edge = HALF - 0.15;
  const posts = [];
  for (let i = -HALF; i <= HALF; i += 2) {
    const t = Math.max(-edge, Math.min(edge, i));
    posts.push([t, -edge], [t, edge], [-edge, t], [edge, t]);
  }
  for (const [x, z] of posts) part(root, new THREE.BoxGeometry(0.08, 0.6, 0.08), m.rubber, [x, GROUND + 0.3, z]);
  for (const sz of [-1, 1]) part(root, new THREE.BoxGeometry(edge * 2, 0.12, 0.02), m.hazard, [0, GROUND + 0.48, sz * edge]);
  for (const sx of [-1, 1]) part(root, new THREE.BoxGeometry(0.02, 0.12, edge * 2), m.hazard, [sx * edge, GROUND + 0.48, 0]);
}

const VEIL_SIZE = 256;
// The veil's plane: at the front of the ring's tungsten core, just behind the lamp circle on its
// front face (RING_DEPTH * 0.4 + 0.015), so the two line up on screen; seen from 50°, a veil in the
// ring's middle plane showed a third of a tile above the lamps. The core's face still hides the
// disc's rim, 0.05 past its inner edge.
const VEIL_Z = RING_Z + RING_DEPTH * 0.4 - 0.05;

/**
 * The active portal: a disc filling the ring's opening, lit by a canvas texture that drawVeil()
 * repaints per frame. Hidden until the model shows its active variant; an additive light only.
 */
function veil(root) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = VEIL_SIZE;
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const material = new THREE.MeshStandardMaterial({
    color: 0x000000, emissive: 0xffffff, emissiveIntensity: 1.6, emissiveMap: texture,
    transparent: true, depthWrite: false, side: THREE.DoubleSide, roughness: 1, metalness: 0
  });
  material.userData.tag = "veil";
  const bakedMaterial = new THREE.MeshBasicMaterial({
    map: texture, transparent: true, depthWrite: false, side: THREE.DoubleSide
  });
  bakedMaterial.userData.tag = "veil";
  const mesh = part(root, new THREE.CircleGeometry(RING.inner + 0.05, 96), material, [0, RING.cy, VEIL_Z + 0.02]);
  mesh.visible = false;
  root.userData.veil = { canvas, texture, material, bakedMaterial, mesh, depth: veilDepth(root) };
}

// The veil's cover colour, its deep pool, and the back veil's opacity.
const VEIL_COVER_COLOR = 0x06283c;
export const VEIL_BACK = 0.5;

/**
 * The front veil's share at height `u` of the unit disc (-1 bottom, 1 top): none over the bottom 10%,
 * rising smoothly to all of it at 90% of the way up. The veil is drawn twice in game: a back veil under every
 * entity, its cover at VEIL_BACK, and a front veil over every entity, its cover at this share; the
 * light is split between them by the same share, so where nothing stands between them they add up
 * to one veil. Seen from the game's 50° camera, a point at height h on the veil lies on the line
 * of sight to the ground h / tan(50°) behind it, so what is behind the ring shows higher up and
 * fades into the portal, while anything up to about two tiles tall in front of it only ever
 * overlaps the clear bottom; neither needs sorting or a split.
 */
export function veilFront(u) {
  return smooth((u + 0.8) / 1.6);
}

// The light's weight for the part being drawn ("back", "front", or the whole veil).
function veilShare(part, u) {
  return part === "front" ? veilFront(u) : part === "back" ? 1 - veilFront(u) : 1;
}

/**
 * The veil's cover: a disc on the veil's plane in its deep colour, drawn with normal blending under
 * its additive light (tag "veil-depth", shown only by its own layers), at VEIL_BACK in the back
 * veil and at veilFront() in the front one.
 */
function veilDepth(root) {
  const R = RING.inner + 0.05;
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = VEIL_SIZE;
  const alphaMap = new THREE.CanvasTexture(canvas);
  const material = new THREE.MeshBasicMaterial({
    color: VEIL_COVER_COLOR, alphaMap, transparent: true, depthWrite: false, side: THREE.DoubleSide, toneMapped: false
  });
  material.userData.tag = "veil-depth";
  const mesh = part(root, new THREE.CircleGeometry(R, 96), material, [0, RING.cy, VEIL_Z + 0.01]);
  mesh.visible = false;
  mesh.userData.canvas = canvas;
  return mesh;
}

// Paints the cover for the part being drawn, within the veil's shape as it forms or fades (look).
function paintVeilCover(root, look) {
  const mesh = root.userData.veil.depth;
  const part = root.userData.veil.part;
  const canvas = mesh.userData.canvas;
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(VEIL_SIZE, VEIL_SIZE);
  for (let py = 0; py < VEIL_SIZE; py++) {
    for (let px = 0; px < VEIL_SIZE; px++) {
      const x = (px + 0.5) / VEIL_SIZE * 2 - 1;
      const y = 1 - (py + 0.5) / VEIL_SIZE * 2;
      const r = Math.hypot(x, y);
      const rim = Math.max(0, Math.min(1, (1 - r) * 40));
      const share = part === "front" ? veilFront(y) : VEIL_BACK;
      const a = 255 * share * rim * look.alpha * veilCover(x, -y, look);
      const i = (py * VEIL_SIZE + px) * 4;
      image.data[i] = image.data[i + 1] = image.data[i + 2] = a;
      image.data[i + 3] = 255;
    }
  }
  ctx.putImageData(image, 0, 0);
  mesh.material.alphaMap.needsUpdate = true;
}

/**
 * Paints the veil at `t` (0 to 1 over one loop): a deep blue pool brightening towards the rim, with
 * rings rippling out from the centre and a slow swirl. Every term repeats a whole number of times
 * per loop, so the animation loops seamlessly.
 */
export function drawVeil(root, t) {
  drawVeilShape(root, t, { fill: 1, spin: 0, alpha: 1, pulse: 0, time: t });
}

// The veil's surface, after the film: fine ripples from every direction at once, lit from a bright
// core in the middle. 28 wave trains, their directions spread by the golden angle so none
// dominates (a few broad trains always read as a grid), with sizes and speeds that share no
// pattern; `n` crests a loop are whole numbers, so the loop is seamless.
const VEIL_RIPPLES = Array.from({ length: 28 }, (_, i) => {
  const k = 4.5 + ((i * 7) % 13) * 0.45;
  return {
    angle: i * 2.39996 + 0.3 * Math.sin(i * 1.7),
    k,
    n: (i % 2 ? 1 : -1) * (2 + ((i * 5) % 4)),
    a: 1 / k,
    phase: (i * 0.618) % 1
  };
});
// Surges: a slightly bigger swell rising somewhere on the surface and running out, one after another
// at scattered points (unit-disc coordinates), each over `life` of the loop from `at`. Each begins
// as a broad swell already some way out and grows and fades smoothly, so it never shows the point
// it came from.
const VEIL_SURGES = [
  { x: -0.35, y: 0.25, at: 0.0, life: 0.4 },
  { x: 0.4, y: -0.1, at: 0.2, life: 0.35 },
  { x: 0.05, y: -0.45, at: 0.38, life: 0.4 },
  { x: -0.2, y: -0.15, at: 0.57, life: 0.35 },
  { x: 0.3, y: 0.45, at: 0.72, life: 0.4 },
  { x: -0.5, y: -0.4, at: 0.88, life: 0.35 }
];

// The surface's slope at (x, y) of the unit disc, `t` (0 to 1) into its loop, facing the core of
// light at the middle (a broad core, so no single point shows): the ripples' derivatives summed directly, drawn through a slow drifting
// warp so their crests bend, plus the surges' broader rings.
function veilSlope(x, y, t) {
  const wx = x + 0.06 * Math.sin((1.1 * y + 0.4 * x + t) * TAU);
  const wy = y + 0.06 * Math.sin((0.9 * x - 0.5 * y - t) * TAU);
  let sx = 0, sy = 0;
  for (const w of VEIL_RIPPLES) {
    const c = Math.cos(w.angle), s = Math.sin(w.angle);
    const g = w.a * w.k * Math.cos((w.k * (wx * c + wy * s) - w.n * t + w.phase) * TAU);
    sx += g * c;
    sy += g * s;
  }
  for (const s of VEIL_SURGES) {
    const age = (((t - s.at) % 1) + 1) % 1 / s.life;
    if (age >= 1) continue;
    const dx = wx - s.x, dy = wy - s.y;
    const dist = Math.hypot(dx, dy) + 1e-6;
    const d = dist - (0.15 + 0.9 * age);
    const g = 2.2 * Math.sin(Math.PI * age) ** 2 * Math.exp(-((d / 0.14) ** 2)) * Math.sin(d * 9 * TAU);
    sx += g * dx / dist;
    sy += g * dy / dist;
  }
  const r = Math.hypot(x, y) + 0.25;
  return -(sx * x + sy * y) / r / 4;
}

// The veil's brightness at (x, y) of the unit disc, `t` (0 to 1) into its loop: dark navy at the
// rim, lighter towards the middle, and the ripples' slopes catching the core's light as sharp
// glints, brightest near the middle and sparse towards the rim. The core shows only through them.
export function veilValue(x, y, t) {
  const r = Math.hypot(x, y);
  const slope = veilSlope(x, y, t);
  const light = Math.exp(-r * r * 3);
  // A lower threshold near the middle, so the glints there are denser as well as brighter.
  const glint = Math.max(0, slope - 0.2 + 0.12 * light) ** 2 * 2.6;
  let v = 0.26 + 0.1 * r ** 4 + 0.3 * light;
  v += glint * (0.1 + 3.2 * light) + 0.05 * slope;
  return v;
}

/**
 * The portal forming or collapsing, played once by scripts/gate.lua: `t` runs 0 to 1. Opening
 * (2.2 s) gathers the veil in from the ring's rim in a whirl that closes over the middle, a soft
 * pulse where it meets, and the spin settling into the open veil; closing (1.2 s) fades the whole
 * veil out in three swells, each weaker than the last. Same timings as
 * tools/html-emulator/stargate/.
 */
export function drawVeilTransition(root, t, closing) {
  drawVeilShape(root, t, veilTransitionLook(t, closing));
}

// The open veil's and the opening's frame counts (models/stargate.js VEIL_FRAMES, OPENING_FRAMES).
const VEIL_LOOP_FRAMES = 48;
const OPENING_FRAMES = 30;

const smooth = (v) => {
  const c = Math.max(0, Math.min(1, v));
  return c * c * (3 - 2 * c);
};

// The veil's state `t` (0 to 1) into its opening or closing: `fill` how far in from the rim it has
// gathered (1 the whole disc), `spin` its whirl in radians, `alpha` its strength, `pulse` the light
// where the whirl closes, and `time` the surface's place in its loop (three seconds).
function veilTransitionLook(t, closing) {
  if (closing) {
    // Three swells, each weaker, as the whole veil fades out.
    const since = t * 1.2;
    const fade = (1 - t) ** 1.4;
    const beat = 0.5 + 0.5 * Math.cos(t * 3 * TAU);
    return { fill: 1, spin: 0, alpha: fade * (0.65 + 0.35 * beat), pulse: 0.35 * fade * beat * (1 - t), time: since / 3 };
  }
  const since = t * 2.2;
  const fill = smooth((since - 0.1) / 1.4);
  const pulse = since > 1.3 ? Math.sin(Math.min(1, (since - 1.3) / 0.9) * Math.PI) * 0.6 : 0;
  // The surface runs at the open veil's pace (one of its 48 frames a frame) and its last frame is
  // the one before the open veil's first, so the loop takes over without a jump.
  return { fill, spin: 3 * (1 - fill) ** 2, alpha: 0.5 + 0.5 * fill, pulse, time: (t * (OPENING_FRAMES - 1) - OPENING_FRAMES) / VEIL_LOOP_FRAMES };
}

// How much of the veil covers (x, y) of the unit disc as it gathers in from the rim: a hole in the
// middle of radius set by `fill`, behind one broad, soft wave front made uneven by a few weak
// ripples of unrelated sizes that sweep round with the whirl and smooth out as the veil closes
// (and near the middle, where they would crowd). 1 everywhere once `fill` reaches 1.
function veilCover(x, y, { fill, spin }) {
  if (fill >= 1) return 1;
  const r = Math.hypot(x, y);
  const hole = (1 - fill) * 1.3 - 0.3;
  const a = Math.atan2(y, x);
  const ripple = 0.06 * Math.sin(5 * a + 6 * r + spin * 2) + 0.04 * Math.sin(9 * a - 4 * r + spin * 3 + 1)
    + 0.025 * Math.sin(17 * a + 10 * r + spin * 2 + 2);
  const edge = (1 - fill) * Math.min(1, r / 0.35) * ripple;
  return smooth((r + edge - hole) / 0.35);
}

function drawVeilShape(root, t, look) {
  const { canvas, texture, part, baked } = root.userData.veil;
  if (!baked) paintVeilCover(root, look);
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(VEIL_SIZE, VEIL_SIZE);
  const { fill, spin, alpha, pulse, time } = look;
  for (let py = 0; py < VEIL_SIZE; py++) {
    for (let px = 0; px < VEIL_SIZE; px++) {
      const x = (px + 0.5) / VEIL_SIZE * 2 - 1;
      const y = (py + 0.5) / VEIL_SIZE * 2 - 1;
      const r = Math.hypot(x, y);
      const cover = veilCover(x, y, look);
      let v = 0;
      if (cover > 0) {
        // The surface turned with the whirl, the middle further than the rim.
        const turn = spin * (1 - 0.6 * r);
        const c = Math.cos(turn), s = Math.sin(turn);
        v = veilValue(x * c - y * s, x * s + y * c, time) * alpha * cover;
        // The whirl's leading edge, brightest at the front.
        if (fill < 1) v += 0.45 * cover * (1 - cover) * 4 * (1 - fill);
      }
      // The light where the whirl closes over the middle.
      v += pulse * Math.exp(-r * r * 6);
      v = Math.max(0, Math.min(1.2, v)) * (baked ? 1 : veilShare(part, -y));
      const rim = Math.max(0, Math.min(1, (1 - r) * 40));
      const i = (py * VEIL_SIZE + px) * 4;
      if (baked) {
        // Composite the additive glow (scaled by 1.6 to match emissiveIntensity) over the dark
        // teal cover (#06283c) into one normal-blended straight-alpha RGBA sprite.
        const ac = rim * alpha * cover;
        const gr = Math.min(255, 255 * 1.6 * (0.12 * v + 0.7 * Math.max(0, v - 0.7))) * rim;
        const gg = Math.min(255, 255 * 1.6 * (0.62 * v + 0.45 * Math.max(0, v - 0.65))) * rim;
        const gb = Math.min(255, 255 * 1.6 * (0.95 * v)) * rim;
        const aOut = Math.min(1, ac + Math.max(gr, gg, gb) / 255);
        if (aOut > 0) {
          image.data[i] = Math.min(255, (6 * ac + gr) / aOut);
          image.data[i + 1] = Math.min(255, (40 * ac + gg) / aOut);
          image.data[i + 2] = Math.min(255, (60 * ac + gb) / aOut);
          image.data[i + 3] = 255 * aOut;
        }
      } else {
        // Electric blue to aqua, the bright glints running to white.
        image.data[i] = Math.min(255, 255 * (0.12 * v + 0.7 * Math.max(0, v - 0.7)));
        image.data[i + 1] = Math.min(255, 255 * (0.62 * v + 0.45 * Math.max(0, v - 0.65)));
        image.data[i + 2] = Math.min(255, 255 * (0.95 * v));
        image.data[i + 3] = 255 * rim;
      }
    }
  }
  ctx.putImageData(image, 0, 0);
  texture.needsUpdate = true;
}

/**
 * The veil's reaction to someone passing through, drawn over it as extra light: a flash where the
 * traveller entered (low and central, at body height), then waves running out across the whole veil
 * and fading, with the veil swelling brighter as they pass. `t` runs 0 to 1 once; nothing loops.
 */
export function drawPassage(root, t) {
  const { canvas, texture } = root.userData.veil;
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(VEIL_SIZE, VEIL_SIZE);
  // The entry point in canvas coordinates (y down): about 0.8 tiles above the ground, 2.8 below the axis.
  const oy = 0.43;
  const fade = Math.min(1, t * 12) * (1 - t) ** 1.5;
  for (let py = 0; py < VEIL_SIZE; py++) {
    for (let px = 0; px < VEIL_SIZE; px++) {
      const x = (px + 0.5) / VEIL_SIZE * 2 - 1;
      const y = (py + 0.5) / VEIL_SIZE * 2 - 1;
      const r = Math.hypot(x, y);
      if (r > 1) continue;
      const d = Math.hypot(x, (y - oy) * 1.1);
      const front = t * 2.4;
      // Wave crests behind the expanding front, strongest just behind it.
      const behind = front - d;
      let v = 0;
      if (behind > 0) {
        // Broad, rounded crests, and a front that fades in rather than starting at full strength:
        // a hard step there read as a pixelated ring.
        const crest = (0.5 + 0.5 * Math.cos((behind * 7) * TAU / 2.2)) ** 2;
        const lead = Math.min(1, behind / 0.2);
        v += crest * lead * lead * (3 - 2 * lead) * Math.exp(-behind * 1.6) * 1.1;
      }
      // The flash at the entry point, and a general swell of the whole veil.
      v += Math.exp(-d * d * 30) * Math.max(0, 1 - t * 3) * 2.2;
      v += 0.18 * Math.sin(Math.min(1, t * 1.5) * Math.PI);
      v *= fade + Math.exp(-d * d * 30) * Math.max(0, 1 - t * 3);
      const rim = Math.max(0, Math.min(1, (1 - r) * 40));
      // A soft ceiling instead of a clamp, so the brightest parts do not flatten into hard patches.
      v = 1.4 * Math.tanh(v / 1.4) * rim;
      const i = (py * VEIL_SIZE + px) * 4;
      image.data[i] = Math.min(255, 255 * (0.35 * v + 0.6 * Math.max(0, v - 0.6)));
      image.data[i + 1] = Math.min(255, 255 * (0.75 * v));
      image.data[i + 2] = Math.min(255, 255 * v);
      image.data[i + 3] = 255;
    }
  }
  ctx.putImageData(image, 0, 0);
  texture.needsUpdate = true;
}

/**
 * One train carriage passing the veil, drawn over it as extra light: a carriage-sized glow low on the
 * centre line (the gate draws it at each lane, scripts/railway.lua) that flares as the carriage
 * meets the veil and spreads into one ring as it fades, hiding the moment the carriage vanishes or
 * appears. `t` runs 0 to 1 once; everything outside the splash stays dark.
 */
export function drawSplash(root, t) {
  const { canvas, texture } = root.userData.veil;
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(VEIL_SIZE, VEIL_SIZE);
  // A carriage behind the veil, about to vanish or just appeared, fills its lane's column of the
  // veil on screen from the deck nearly to the ring's top (5.2 tiles long, 1.6 high, seen at 50
  // degrees), so the glow covers that column, wider than the carriage (unit disc, y down),
  // centred a quarter of a carriage below the veil's centre, where the change shows most.
  const oy = 0.39;
  const flare = Math.exp(-(((t - 0.25) / 0.16) ** 2));
  const ring = t * 0.32;
  const fade = (1 - t) ** 1.4;
  for (let py = 0; py < VEIL_SIZE; py++) {
    for (let px = 0; px < VEIL_SIZE; px++) {
      const x = (px + 0.5) / VEIL_SIZE * 2 - 1;
      const y = (py + 0.5) / VEIL_SIZE * 2 - 1;
      // A tall soft column whose light thins out gradually instead of ending at a visible edge.
      const d = Math.hypot(x / 0.5, (y - oy) / 1.8);
      const body = Math.exp(-d * d * 1.5);
      let v = body * (0.15 + 0.5 * flare);
      v += Math.exp(-(((d * 0.2 - ring) / 0.08) ** 2)) * 0.45 * fade * Math.min(1, t * 6) * Math.min(1, body * 4);
      v *= fade;
      // Inside the veil only, as the carriage vanishes and appears only there, fading out over the
      // veil's outer quarter rather than cut at its rim.
      const edge = Math.max(0, Math.min(1, (1 - Math.hypot(x, y)) / 0.25));
      v = 1.4 * Math.tanh(v / 1.4) * edge * edge * (3 - 2 * edge);
      const i = (py * VEIL_SIZE + px) * 4;
      image.data[i] = Math.min(255, 255 * (0.35 * v + 0.6 * Math.max(0, v - 0.6)));
      image.data[i + 1] = Math.min(255, 255 * (0.75 * v));
      image.data[i + 2] = Math.min(255, 255 * v);
      image.data[i + 3] = 255;
    }
  }
  ctx.putImageData(image, 0, 0);
  texture.needsUpdate = true;
}

/** A small deterministic random sequence, so the wreckage is the same on every render. */
function random(seed) {
  return () => {
    seed = (seed * 1664525 + 1013904223) % 4294967296;
    return seed / 4294967296;
  };
}

/**
 * The destroyed gate's wreckage, kept low as remnants are, after an explosion: a cratered floor
 * (ruinHeight()), heavy soot spreading from the blast, ring segments thrown out and tipped steeply
 * with their ends buried, burnt-out tower stumps with twisted posts, concrete chunks and rebar, a
 * blackened capacitor can, and plates scattered to the edges. Every piece is charred.
 */
function ruin(root, m) {
  const rnd = random(4242);
  const burnt = (material, color) => Object.assign(material.clone(), { color: new THREE.Color(color) });
  const steel = burnt(m.steel, 0x5a5652), tungsten = burnt(m.tungsten, 0x3a3734), plate = burnt(m.plate, 0x5a544e);
  const grating = burnt(m.grating, 0x2c2a28), ceramic = burnt(m.ceramic, 0x4a4540);
  const at = (x, z, lift = 0) => [x, ruinHeight(x, z) + lift, z];
  // Two locks torn from the ring, face-up in the rubble. The broken lenses reflect
  // light but never emit it. Bent radiator vanes lie beside the west pylon stump.
  for (const [x, z, yaw] of [[-3.1,-3.6,0.65],[3.3,4.7,-0.4]]) {
    const lock = new THREE.Group();
    fieldLock(lock, {castDark: tungsten, chevronCap: plate, plate: steel, amber: ceramic}, false);
    lock.rotation.set(-1.25, 0.18, yaw);
    lock.position.set(...at(x,z,0.38));
    root.add(lock);
  }
  for (let k = 0; k < 6; k++) part(root, new THREE.BoxGeometry(0.82,0.35,0.05), steel,
    at(-5.3,1.3+k*0.13,0.14), [0.2+k*0.08,-0.22,0.15]);
  // Soot: soft-edged blotches draped on the floor, darkest at the blast.
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 128;
  const ctx = canvas.getContext("2d");
  const gradient = ctx.createRadialGradient(64, 64, 0, 64, 64, 64);
  gradient.addColorStop(0, "rgba(0,0,0,0.7)");
  gradient.addColorStop(0.5, "rgba(0,0,0,0.35)");
  gradient.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, 128, 128);
  const scorch = new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(canvas), transparent: true, depthWrite: false });
  const blotches = [[-0.6, -1.2, 4.8], ...CRATERS.slice(1).map(([x, z, r]) => [x, z, r * 2.2])];
  for (let i = 0; i < 8; i++) {
    // Streaks thrown out from the blast.
    const a = i / 8 * TAU + rnd() * 0.5, d = 3.5 + rnd() * 2;
    blotches.push([-0.6 + Math.cos(a) * d, -1.2 + Math.sin(a) * d, 1.4 + rnd()]);
  }
  for (const [x, z, r] of blotches) {
    const geometry = new THREE.PlaneGeometry(r * 2, r * 2, 32, 32);
    geometry.rotateX(-Math.PI / 2);
    const position = geometry.attributes.position;
    for (let i = 0; i < position.count; i++) position.setY(i, ruinHeight(x + position.getX(i), z + position.getZ(i)) + 0.03);
    const mesh = new THREE.Mesh(geometry, scorch);
    mesh.position.set(x, 0, z);
    root.add(mesh);
  }
  // Ring segments, thrown out and tipped steeply, one end dug into the floor.
  const step = TAU / 36;
  const fallen = [[-4.2, -3.8, 0.3, 3, 0.35], [-0.8, -5.2, 1.4, 2, 0.25], [3.0, -1.0, -0.6, 2, 0.5], [5.2, -0.6, 2.2, 1, 0.3],
    [-5.2, 0.6, -1.1, 2, 0.3], [1.6, 3.4, 0.9, 2, 0.55], [-2.6, 5.4, 2.6, 1, 0.2], [3.2, 5.6, -2.0, 1, 0.4], [-2.8, 1.6, 1.9, 1, 0.6]];
  for (const [x, z, yaw, length, tip] of fallen) {
    const group = new THREE.Group();
    for (let i = 0; i < length; i++) {
      // Segments torn apart rather than neatly joined.
      const a0 = -length * step / 2 + i * step + 0.02 + rnd() * 0.03;
      part(group, sector(RING.mid, RING.outer, a0, a0 + step * (0.7 + rnd() * 0.25), RING_DEPTH * 0.55), steel, [-RING.mid, 0, 0]);
      part(group, sector(RING.inner, RING.mid, a0 + 0.03, a0 + step * (0.6 + rnd() * 0.3), RING_DEPTH * 0.45), tungsten, [-RING.mid, 0, 0]);
    }
    group.rotation.set(-Math.PI / 2 + tip * (rnd() < 0.5 ? -1 : 1), yaw, (rnd() - 0.5) * 0.9);
    group.position.set(...at(x, z, 0.3));
    root.add(group);
  }
  // Tower stumps, torn off low and burnt out, with twisted posts.
  const { x: cx, width, depth } = TOWER;
  for (const side of [-1, 1]) {
    const x = side * cx;
    const h = 0.5 + rnd() * 0.5;
    part(root, new THREE.BoxGeometry(width, h, depth * 0.8), steel, [x, DECK + h / 2, RING_Z], [0.15 * side, 0, 0.12 * side]);
    for (let k = 0; k < 4; k++) {
      let p = new THREE.Vector3(x + (rnd() - 0.5) * width, DECK + h, RING_Z + (rnd() - 0.5) * depth);
      for (let bend = 0; bend < 3; bend++) {
        const q = p.clone().add(new THREE.Vector3((rnd() - 0.5 - side * 0.4) * 0.9, 0.2 + rnd() * 0.4, (rnd() - 0.5) * 0.9));
        beam(root, p, q, 0.06, steel);
        p = q;
      }
    }
  }
  // Concrete chunks thrown from the craters.
  for (let i = 0; i < 34; i++) {
    const a = rnd() * TAU, d = 1.5 + rnd() * 5;
    const x = Math.max(-6.5, Math.min(6.5, -0.6 + Math.cos(a) * d)), z = Math.max(-6.5, Math.min(6.5, -1.2 + Math.sin(a) * d));
    const r = 0.08 + rnd() * 0.2;
    const chunk = part(root, new THREE.DodecahedronGeometry(r, 0), m.charred, at(x, z, r * 0.4), [rnd() * TAU, rnd() * TAU, rnd() * TAU]);
    chunk.scale.set(1 + rnd(), 0.5 + rnd() * 0.4, 1 + rnd() * 0.6);
  }
  // Ash and soot on the ground round the slab, fading out unevenly over FRINGE tiles. It fades in
  // under the slab's level border, so the sunken basin, which lies below it, shows no seam.
  const FRINGE = 1.8, size = HALF + FRINGE, res = 256;
  const ash = document.createElement("canvas");
  ash.width = ash.height = res;
  const actx = ash.getContext("2d");
  const image = actx.createImageData(res, res);
  const noise = (x, z) => 0.5 + 0.25 * Math.sin(x * 2.3 + Math.sin(z * 1.7) * 2) + 0.25 * Math.sin(z * 2.9 - Math.cos(x * 1.3) * 2);
  for (let py = 0; py < res; py++) for (let px = 0; px < res; px++) {
    const x = ((px + 0.5) / res * 2 - 1) * size, z = ((py + 0.5) / res * 2 - 1) * size;
    const d = Math.max(Math.abs(x), Math.abs(z)) - HALF;
    const rise = Math.max(0, Math.min(1, (d + 1.0) / 0.6));
    const fall = Math.max(0, Math.min(1, 1 - d / FRINGE + (noise(x, z) - 0.5) * 0.8));
    const i = (py * res + px) * 4;
    image.data[i] = 24; image.data[i + 1] = 21; image.data[i + 2] = 18;
    image.data[i + 3] = 255 * 0.85 * rise * fall * fall;
  }
  actx.putImageData(image, 0, 0);
  const ashTexture = new THREE.CanvasTexture(ash);
  // Without this the dark colour is read as linear and renders as a pale haze.
  ashTexture.colorSpace = THREE.SRGBColorSpace;
  const fringe = new THREE.Mesh(new THREE.PlaneGeometry(size * 2, size * 2),
    new THREE.MeshBasicMaterial({ map: ashTexture, transparent: true, depthWrite: false }));
  fringe.rotation.x = -Math.PI / 2;
  fringe.position.y = GROUND - 0.06;
  root.add(fringe);
  // Rubble thrown beyond the slab over FRINGE tiles, dense at the break and thinning and shrinking
  // outwards, in charred and dusty tones, so the wreck blends into the ground rather than ending in
  // a hard edge.
  const dust = [burnt(m.charred, 0x8a8075), burnt(m.charred, 0x6e665c), m.charred, steel, plate];
  for (let i = 0; i < 420; i++) {
    const a = rnd() * TAU;
    const out = FRINGE * rnd() ** 2.2;
    const sq = Math.max(Math.abs(Math.cos(a)), Math.abs(Math.sin(a)));
    const x0 = Math.cos(a) / sq * HALF, z0 = Math.sin(a) / sq * HALF;
    const back = edgeBite(x0, z0) + 0.2;
    const x = Math.cos(a) / sq * (HALF - back + out + back * rnd() * 0.5), z = Math.sin(a) / sq * (HALF - back + out + back * rnd() * 0.5);
    const r = (0.03 + rnd() * 0.11) * (1 - 0.7 * out / FRINGE);
    const material = dust[i % 11 === 0 ? 3 + (i % 2) : Math.floor(rnd() * 3)];
    const chunk = part(root, new THREE.DodecahedronGeometry(r, 0), material, [x, GROUND - r * 0.2, z], [rnd() * TAU, rnd() * TAU, rnd() * TAU]);
    chunk.scale.set(1 + rnd(), 0.4 + rnd() * 0.3, 1 + rnd() * 0.6);
  }
  // Loose chunks along the slab's broken edge.
  for (let i = 0; i < 40; i++) {
    const side = i % 4, t = (rnd() - 0.5) * 13;
    let x = [t, t, -HALF, HALF][side], z = [-HALF, HALF, t, -t][side];
    const inward = edgeBite(x, z) * rnd();
    if (side < 2) z -= Math.sign(z) * inward; else x -= Math.sign(x) * inward;
    const r = 0.06 + rnd() * 0.16;
    const chunk = part(root, new THREE.DodecahedronGeometry(r, 0), m.charred, [x, GROUND + r * 0.2, z], [rnd() * TAU, rnd() * TAU, rnd() * TAU]);
    chunk.scale.set(1 + rnd(), 0.5 + rnd() * 0.3, 1 + rnd() * 0.6);
  }
  // Rebar sticking out of the craters' broken lips.
  for (const [cx2, cz2, r] of CRATERS) {
    for (let k = 0; k < 6; k++) {
      const a = rnd() * TAU, d = r * (0.95 + rnd() * 0.2);
      const base = new THREE.Vector3(cx2 + Math.cos(a) * d, 0, cz2 + Math.sin(a) * d);
      base.y = ruinHeight(base.x, base.z);
      const tip = base.clone().add(new THREE.Vector3(Math.cos(a) * 0.4 * rnd(), 0.3 + rnd() * 0.5, Math.sin(a) * 0.4 * rnd()));
      beam(root, base, tip, 0.025, steel, 6);
    }
  }
  // The ring's bottom stub in its trench, broken off short.
  for (let i = 25; i < 29; i++) {
    const a0 = i * step + 0.01, a1 = a0 + step * (i === 25 || i === 28 ? 0.5 : 0.97);
    part(root, sector(RING.mid, RING.outer - (i % 2) * 0.15, a0, a1, RING_DEPTH), steel, [0, RING.cy, RING_Z]);
    part(root, sector(RING.inner, RING.mid, a0, a1, RING_DEPTH * 0.8), tungsten, [0, RING.cy, RING_Z]);
  }
  // Capacitor cans, blackened and rolled away.
  for (const [x, z, yaw] of [[5.0, -5.2, -0.7], [-5.6, -5.4, 0.6]]) {
    part(root, new THREE.CylinderGeometry(0.3, 0.32, 0.9, 14), ceramic, at(x, z, 0.3), [Math.PI / 2, yaw, 0.2]).rotation.order = "YXZ";
  }
  wreckage(root, m, at);
  // Plates and grating scattered to the edges, many on edge or bent up.
  for (let i = 0; i < 30; i++) {
    const a = rnd() * TAU, d = 2 + rnd() * 5;
    const x = Math.max(-6.6, Math.min(6.6, -0.6 + Math.cos(a) * d)), z = Math.max(-6.6, Math.min(6.6, -1.2 + Math.sin(a) * d));
    const material = [plate, grating, steel, tungsten][i % 4];
    const w = 0.3 + rnd() * 0.8, dd = 0.2 + rnd() * 0.5;
    part(root, new THREE.BoxGeometry(w, 0.05, dd), material, at(x, z, 0.08), [(rnd() - 0.5) * 1.6, rnd() * TAU, (rnd() - 0.5) * 1.6]);
  }
}

// How far parts lean in towards the centre line per tile of height, as a fraction of their distance from it.
const LEAN = 0.0055;

/**
 * Fakes the slight perspective of vanilla building renders, which an orthographic camera lacks:
 * every vertex moves towards the x = 0 plane in proportion to its height, so the towers' and ring's
 * vertical sides lean in and show a sliver of their outer faces instead of reading as flat cut-outs.
 * Transforms are baked into each geometry first, so the lean is in model space.
 */
function lean(root) {
  root.updateMatrixWorld(true);
  const meshes = [];
  root.traverse((object) => { if (object.isMesh) meshes.push(object); });
  for (const mesh of meshes) {
    const geometry = mesh.geometry.clone();
    geometry.applyMatrix4(mesh.matrixWorld);
    const position = geometry.attributes.position;
    for (let i = 0; i < position.count; i++) {
      const y = position.getY(i);
      if (y > 0) position.setX(i, position.getX(i) * (1 - LEAN * y));
    }
    geometry.computeBoundingSphere();
    mesh.geometry = geometry;
    mesh.removeFromParent();
    mesh.position.set(0, 0, 0);
    mesh.rotation.set(0, 0, 0);
    mesh.scale.set(1, 1, 1);
    root.add(mesh);
  }
}

/**
 * Builds the gate in `state` ("site", "stage1" to "stage5", or "complete"). `tracks` lists the lanes
 * (x offsets) to lay station-mode track along, each tagged with its lane (laneTrack()).
 */
export async function build({ state = "complete", tracks: lanes = null } = {}) {
  const spec = STATES[state];
  if (!spec) throw new Error(`unknown Stargate state ${state}`);
  const root = new THREE.Group();
  const finished = state === "complete";
  const ruined = state === "ruin";
  const lit = await materials();
  // Unfinished, the lamps are dark and export no glow layer.
  const m = finished ? lit : { ...lit, glow: lit.rubber, amber: lit.rubber, sideAmber: lit.rubber };
  floor(root, ruined ? m.charred : m.concrete, { ruin: ruined, rim: m.kerb });
  if (ruined) ruin(root, m);
  else {
    trench(root, m);
    ring(root, m, spec.ring, spec.towers === 3);
    flanks(root, m, spec);
    banksAndConsole(root, m, spec);
    machinery(root, m, spec, { ground: GROUND, ringZ: RING_Z });
    if (finished) finishDeck(root, m);
  }
  if (finished) {
    veil(root);
    // Keep baked track marker studs on their original material. Give periodic
    // capacitor bands the middle column of the lens so there's no end seam.
    const neon = m.glow.clone();
    neon.emissiveMap = neonProfile();
    root.traverse(mesh => {
      if (!mesh.isMesh || mesh.material !== m.glow) return;
      mesh.material = neon;
      if (mesh.geometry.type === 'CylinderGeometry') {
        const uv = mesh.geometry.attributes.uv;
        for (let i=0;i<uv.count;i++) uv.setX(i, 0.5);
      }
    });
    root.userData.lights = neon;
    root.userData.amber = m.amber;
    root.userData.sideAmber = m.sideAmber;
  }
  else if (!ruined) tape(root, m);
  if (lanes) tracks(root, m, lanes);
  lean(root);
  // The models are lit from the north-west like the rest of the game, which leaves the south face
  // the camera sees in shade; a gentle fill from the south-west keeps the faces readable.
  const fill = new THREE.DirectionalLight(0xffeedd, 0.7);
  fill.position.set(-4, 6, 10);
  root.add(fill);
  return root;
}
