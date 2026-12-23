// Machine parts shared by the buildings: coils, insulators, tanks, hoses, wires, and cable trays, and the
// wear of their surfaces. Sizes follow vanilla's sprites at 64 px a tile: a wire is 1.5 to 3 px thick, a
// bolt 2 px, a hose's rib 3 px. How to use them is in docs/dev/sprite-modeling.md.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { worldUV } from "./geometry.js";

const TAU = Math.PI * 2, HALF_PI = Math.PI / 2;
// Upright round parts are squashed front to back to this fraction, as in models/warp-drive.js: the
// renderer keeps ground tiles square, which would draw a flat circle as a circle, and vanilla draws ovals.
export const ROUND_DEPTH = 0.78;
// The camera also draws a ball about 1.3 times as tall as it is wide. With ROUND_DEPTH front to back and
// this height, its outline is a circle again. A lying vessel's ends are dished by END_DEPTH for the same reason.
export const BALL_HEIGHT = 0.745;
export const END_DEPTH = 0.6;
const vec = (p) => (p.isVector3 ? p : new THREE.Vector3(...p));

/**
 * How each kind of surface has been used, for buildings that are maintained rather than derelict: oil and
 * dust in the gaps, edges handled bright, a few scuffs in the enamel, and next to no rust. blender.py's
 * weather() reads these; WebGL drafts show plain colours.
 */
export const WEAR = {
  steel: { rust: 0.05, grime: 0.45, edge: 0.6, dust: 0.1 },
  dark: { grime: 0.4, edge: 0.5, dust: 0.12, bare: [0.3, 0.27, 0.23] },
  kerb: { rust: 0.1, grime: 0.5, edge: 0.5, dust: 0.25 },
  paint: { chips: 0.12, grime: 0.5, edge: 0.5, dust: 0.08 },
  hose: { grime: 0.55, dust: 0.08 },
  pipe: { grime: 0.5 },
  floor: { grime: 0.4 }
};

/** The parts' materials; `m` gives the building's own glow, enamel, drum, and ceramic. */
function palette(m) {
  // Small parts take a small bevel: the hull's would round a bolt away.
  const paint = (color, metalness, roughness, wear = {}) => Object.assign(new THREE.MeshStandardMaterial({ color, metalness, roughness }),
    { userData: { wear: { grime: 0.55, edge: 0.45, bevel: 0.012, dust: 0.05, ...wear } } });
  const wire = (color, metalness = 0.1, roughness = 0.45) => paint(color, metalness, roughness, { edge: 0, grime: 0.5, bevel: 0.004 });
  return { glow: m.glow, blue: m.enamel, shell: m.drum, ceramic: m.ceramic,
    dark: paint(0x2b2b2c, 0.55, 0.5), pit: paint(0x101011, 0.3, 0.8, { edge: 0 }), steel: paint(0x6d6b67, 0.75, 0.36), bright: paint(0xa19c93, 0.85, 0.28),
    brass: paint(0x7a6236, 0.75, 0.35),
    hose: wire(0x5a3f31, 0.2, 0.42), copper: wire(0x774529, 0.8, 0.3), copperDark: wire(0x583724, 0.7, 0.38),
    yellow: wire(0x94712a), red: wire(0x742a22), cobalt: wire(0x33506f), black: wire(0x1b1a1a) };
}

/** Collects parts in a local frame and merges them into one mesh per material, so thousands stay cheap. */
export class Rig {
  constructor(m) {
    this.m = palette(m);
    this.parts = new Map();
    this.matrix = new THREE.Matrix4();
    let state = 77;
    this.random = () => (state = (state * 16807) % 2147483647) / 2147483647;
  }
  at(x, y, z, turn = 0) {
    const rig = Object.create(this);
    rig.matrix = this.matrix.clone().multiply(new THREE.Matrix4().makeRotationY(turn).setPosition(x, y, z));
    return rig;
  }
  /** A frame at (x, y, z) for upright round parts, squashed by ROUND_DEPTH. */
  round(x, y, z, turn = 0) {
    const rig = Object.create(this);
    rig.matrix = this.matrix.clone().multiply(new THREE.Matrix4().makeTranslation(x, y, z)).scale(new THREE.Vector3(1, 1, ROUND_DEPTH)).multiply(new THREE.Matrix4().makeRotationY(turn));
    return rig;
  }
  /** The same frame, for parts that cast no shadow. */
  unshadowed() { return Object.assign(this.at(0, 0, 0), { quiet: true }); }
  /** The same frame, for the corner devices the game sorts with other entities (stargate-devices-bake.mjs). */
  devices() { return Object.assign(this.at(0, 0, 0), { device: true }); }
  add(material, geometry, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) {
    if (material.map) worldUV(geometry, material.userData.uvScale ?? 1);
    const flat = geometry.index ? geometry.toNonIndexed() : geometry;
    for (const name of Object.keys(flat.attributes)) if (!["position", "normal", "uv"].includes(name)) flat.deleteAttribute(name);
    flat.applyMatrix4(this.matrix.clone().multiply(new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(rx, ry, rz)).setPosition(x, y, z)));
    flat.computeBoundingBox();
    // Parts above and below the arch's cut stay apart, so the arch's layer can leave the lower ones out.
    const key = (this.quiet ? 2 : flat.boundingBox.max.y < 2.75 ? 0 : 1) + (this.device ? 3 : 0);
    if (!this.parts.has(material)) this.parts.set(material, [[], [], [], [], [], []]);
    this.parts.get(material)[key].push(flat);
  }
  flush(root) {
    for (const [material, groups] of this.parts) groups.forEach((group, i) => {
      if (!group.length) return;
      const mesh = new THREE.Mesh(mergeGeometries(group), material);
      if (i % 3 === 2) mesh.userData.noCastShadow = true;
      if (i >= 3) mesh.userData.device = true;
      root.add(mesh);
    });
  }

  box(mat, w, h, d, x, y, z, rx, ry, rz) { this.add(mat, new THREE.BoxGeometry(w, h, d), x, y, z, rx, ry, rz); }
  cyl(mat, r0, r1, h, x, y, z, rx, ry, rz, n = 18) {
    const g = new THREE.CylinderGeometry(r0, r1, h, n);
    if (mat === this.m.glow) for (let i = 0; i < g.attributes.uv.count; i++) g.attributes.uv.setX(i, 0.5);
    this.add(mat, g, x, y, z, rx, ry, rz);
  }
  torus(mat, R, r, x, y, z, rx = HALF_PI, ry = 0, rz = 0) { this.add(mat, new THREE.TorusGeometry(R, r, 8, 32), x, y, z, rx, ry, rz); }
  /** A casting with cut corners and eased edges, standing on y; `taper` narrows its top. */
  block(mat, w, h, d, x, y, z, { cut = 0.06, ease = 0.018, taper = 1, turn = 0 } = {}) {
    const a = w / 2, b = d / 2, shape = new THREE.Shape();
    shape.setFromPoints([[-a + cut, -b], [a - cut, -b], [a, -b + cut], [a, b - cut], [a - cut, b], [-a + cut, b], [-a, b - cut], [-a, -b + cut]].map((p) => new THREE.Vector2(...p)));
    const g = new THREE.ExtrudeGeometry(shape, { depth: h - 2 * ease, bevelThickness: ease, bevelSize: ease, bevelOffset: -ease, bevelSegments: 1 });
    g.rotateX(-HALF_PI).translate(0, ease, 0);
    const p = g.attributes.position;
    for (let i = 0; i < p.count; i++) { const k = 1 + (taper - 1) * p.getY(i) / h; p.setX(i, p.getX(i) * k); p.setZ(i, p.getZ(i) * k); }
    g.computeVertexNormals();
    this.add(mat, g, x, y, z, 0, turn);
  }
  rod(mat, a, b, r, n = 8) {
    a = vec(a); b = vec(b);
    const g = new THREE.CylinderGeometry(r, r, a.distanceTo(b), n);
    g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), b.clone().sub(a).normalize()));
    const c = a.clone().add(b).multiplyScalar(0.5);
    this.add(mat, g, c.x, c.y, c.z);
  }
  bolt(x, y, z, rx = 0, rz = 0) { this.cyl(this.m.bright, 0.017, 0.02, 0.022, x, y, z, rx, 0, rz, 6); }
  wire(mat, points, r = 0.014, segments = 22) {
    this.add(mat, new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points.map(vec)), segments, r, 5));
  }
  /** `n` separate strands along one route, each a little off it, as a laced loom. */
  loom(mats, points, n, spread, r = 0.013, segments = 26) {
    for (let i = 0; i < n; i++) {
      const a = (i / n) * TAU + this.random(), d = spread * Math.sqrt((i + 0.5) / n);
      const ox = Math.cos(a) * d, oy = Math.sin(a) * d;
      this.wire(mats[i % mats.length], points.map((p, k) => { const v = vec(p).clone(), j = (this.random() - 0.5) * spread * 0.5; return v.add(new THREE.Vector3(ox + j, Math.abs(oy), k % 2 ? oy + j : ox)); }), r, segments);
    }
  }
  /** Ribbed hose. */
  hose(mat, points, r = 0.06, pitch = 0.05) {
    const path = new THREE.CatmullRomCurve3(points.map(vec)), turns = Math.max(4, Math.round(path.getLength() / pitch)), segments = turns * 6, sides = 12;
    const g = new THREE.TubeGeometry(path, segments, r, sides), p = g.attributes.position, n = g.attributes.normal;
    for (let j = 0; j <= segments; j++) for (let s = 0; s <= sides; s++) {
      const i = j * (sides + 1) + s, k = -0.24 * r * (0.5 + 0.5 * Math.cos(TAU * j / 6)) ** 2;
      p.setXYZ(i, p.getX(i) + k * n.getX(i), p.getY(i) + k * n.getY(i), p.getZ(i) + k * n.getZ(i));
    }
    g.computeVertexNormals();
    this.add(mat, g);
    for (const t of [0, 1]) { const at = path.getPointAt(t), dir = path.getTangentAt(t).multiplyScalar(0.05); this.rod(this.m.steel, at.clone().sub(dir), at.clone().add(dir), r * 1.2, 12); }
  }
  pipe(mat, points, r = 0.035) {
    const path = new THREE.CurvePath();
    for (let i = 1; i < points.length; i++) { this.rod(mat, points[i - 1], points[i], r, 10); if (i < points.length - 1) this.add(mat, new THREE.SphereGeometry(r * 1.12, 10, 8), ...points[i]); }
    for (let i = 1; i < points.length; i++) {
      const a = vec(points[i - 1]), b = vec(points[i]), d = b.clone().sub(a), l = d.length(); d.normalize();
      for (const t of l > 0.9 ? [0.15, l / 2, l - 0.15] : l > 0.35 ? [l / 2] : []) { const c = a.clone().addScaledVector(d, t); this.rod(this.m.steel, c.clone().addScaledVector(d, -0.018), c.clone().addScaledVector(d, 0.018), r * 1.5, 8); }
    }
    return path;
  }
  led(x, y, z, w = 0.05, h = 0.03) { this.box(this.m.glow, w, h, 0.02, x, y, z); }
  /** A toroidal winding: one wire wound round a ring, over a dark core. */
  toroid(mat, R, r, turns, x, y, z, rx = 0, rz = 0) {
    this.torus(this.m.dark, R, r * 0.86, x, y, z, HALF_PI + rx, 0, rz);
    const curve = new THREE.Curve();
    curve.getPoint = (t, v = new THREE.Vector3()) => { const a = t * TAU, b = a * turns, q = R + r * Math.cos(b); return v.set(q * Math.cos(a), r * Math.sin(b), q * Math.sin(a)); };
    this.add(mat, new THREE.TubeGeometry(curve, turns * 9, Math.min(0.019, Math.PI * (R - r) / turns * 0.8), 4, true), x, y, z, rx, 0, rz);
  }
  /** A solenoid between flanges held by tie rods. */
  solenoid(mat, r, h, turns, x, y, z) {
    const { dark, steel } = this.m;
    this.cyl(dark, r * 0.9, r * 0.9, h, x, y + h / 2, z);
    const curve = new THREE.Curve();
    curve.getPoint = (t, v = new THREE.Vector3()) => v.set(r * Math.cos(t * TAU * turns), 0.05 + t * (h - 0.1), r * Math.sin(t * TAU * turns));
    this.add(mat, new THREE.TubeGeometry(curve, turns * 16, (h - 0.1) / turns * 0.46, 5), x, y, z);
    for (const e of [0.02, h - 0.02]) this.cyl(steel, r * 1.32, r * 1.32, 0.05, x, y + e, z, 0, 0, 0, 8);
    for (let i = 0; i < 4; i++) { const a = i * HALF_PI + 0.785, dx = Math.cos(a) * r * 1.2, dz = Math.sin(a) * r * 1.2; this.rod(this.m.bright, [x + dx, y, z + dz], [x + dx, y + h + 0.03, z + dz], 0.014, 6); }
  }
  // --- Machines, each standing on y = 0 of its frame ---------------------------------------------

  /** An open field coil: strands run from an octagonal frame into a wound toroid. */
  fieldCoil(R = 0.85) {
    const { m } = this, rim = [];
    this.cyl(m.dark, R * 0.99, R * 1.03, 0.1, 0, 0.05, 0, 0, TAU / 16, 0, 8); this.cyl(m.pit, R * 0.86, R * 0.86, 0.02, 0, 0.105, 0, 0, TAU / 16, 0, 8);
    for (let i = 0; i < 8; i++) { const a = i * TAU / 8 + TAU / 16; rim.push([Math.cos(a) * R * 0.95, 0.27, Math.sin(a) * R * 0.95]); }
    rim.forEach((p, i) => {
      const q = rim[(i + 1) % 8], mid = [(p[0] + q[0]) / 2, 0.27, (p[2] + q[2]) / 2], a = Math.atan2(mid[2], mid[0]);
      this.rod(i % 4 === 1 ? m.shell : m.steel, p, q, 0.058, 12);
      const d = new THREE.Vector3(q[0] - p[0], 0, q[2] - p[2]).normalize();
      for (const t of [-0.13, 0.13]) this.rod(m.bright, vec(mid).clone().addScaledVector(d, t - 0.02), vec(mid).clone().addScaledVector(d, t + 0.02), 0.07, 12);
      const node = this.at(p[0], 0, p[2], -Math.atan2(p[2], p[0]));
      node.block(i % 2 ? m.dark : m.blue, 0.2, 0.36, 0.17, 0, 0, 0, { cut: 0.03 }); for (const t of [-0.05, 0.05]) node.bolt(0.04, 0.37, t);
      // Feeds fan in from this side of the frame and dive under the winding.
      for (let k = 0; k < 7; k++) {
        const b = a + (k - 3) * 0.075, c = a + (k - 3) * 0.05 + 0.12, j = this.random() * 0.03;
        this.wire(k % 3 ? m.copper : m.copperDark, [[Math.cos(b) * R * 0.9, 0.27, Math.sin(b) * R * 0.9], [Math.cos(b) * R * 0.78, 0.33 + j, Math.sin(b) * R * 0.78], [Math.cos(c) * R * 0.66, 0.24 + j, Math.sin(c) * R * 0.66], [Math.cos(c) * R * 0.55, 0.13, Math.sin(c) * R * 0.55]], 0.0145, 14);
      }
      if (i % 2) this.rod(m.shell, [Math.cos(a) * R * 0.92, 0.33, Math.sin(a) * R * 0.92], [Math.cos(a) * R * 0.3, 0.46, Math.sin(a) * R * 0.3], 0.024, 6);
    });
    this.toroid(m.copper, R * 0.42, R * 0.15, 46, 0, 0.27, 0);
    this.cyl(m.dark, R * 0.2, R * 0.24, 0.42, 0, 0.21, 0); this.torus(m.bright, R * 0.19, 0.022, 0, 0.43, 0); this.cyl(m.glow, R * 0.13, R * 0.13, 0.02, 0, 0.43, 0);
    for (let i = 0; i < 8; i++) this.bolt(Math.cos(i * TAU / 8) * R * 0.19, 0.45, Math.sin(i * TAU / 8) * R * 0.19);
    this.hose(m.hose, [[-R * 0.8, 0.3, R * 0.45], [-R * 0.62, 0.52, R * 0.5], [-R * 0.3, 0.5, R * 0.62], [-R * 0.05, 0.22, R * 0.72]], 0.05, 0.042);
    this.hose(m.hose, [[R * 0.78, 0.3, -R * 0.4], [R * 0.6, 0.5, -R * 0.5], [R * 0.3, 0.5, -R * 0.66], [R * 0.05, 0.2, -R * 0.74]], 0.05, 0.042);
    this.wire(m.red, [[R * 0.86, 0.3, R * 0.3], [R * 0.7, 0.5, R * 0.42], [R * 0.6, 0.42, R * 0.6], [R * 0.35, 0.34, R * 0.88]], 0.022); this.wire(m.red, [[R * 0.88, 0.3, R * 0.2], [R * 0.66, 0.46, R * 0.32], [R * 0.52, 0.4, R * 0.6], [R * 0.25, 0.34, R * 0.88]], 0.016);
  }

  /** A slim cryostat on saddles, with its pump. */
  cryostat(length = 1.6, r = 0.17) {
    const { m } = this, y = 0.14 + r;
    this.block(m.dark, r * 2.2, 0.06, length, 0, 0, 0);
    this.cyl(m.shell, r, r, length - 2 * r * END_DEPTH, 0, y, 0, HALF_PI, 0, 0, 32);
    for (const e of [-1, 1]) { this.add(m.shell, new THREE.SphereGeometry(r, 32, 20).scale(1, 1, END_DEPTH), 0, y, e * (length / 2 - r * END_DEPTH)); this.cyl(m.steel, r + 0.02, r + 0.02, 0.035, 0, y, e * length * 0.33, HALF_PI, 0, 0, 24); this.box(m.dark, r * 1.5, 0.2, 0.06, 0, 0.13, e * length * 0.33); }
    for (let i = 0; i < 9; i++) this.bolt(0, y + r + 0.004, -length * 0.26 + i * length * 0.065);
    // The valve's handwheel spans 80% of the vessel's width.
    const rim = 0.028, wheel = 0.8 * r - rim, high = 0.15, valve = this.round(0, y + r, 0.02);
    valve.block(m.shell, 0.2, 0.05, 0.22, 0, -0.02, 0); valve.cyl(m.shell, 0.06, 0.08, 0.07, 0, 0.05, 0); valve.cyl(m.brass, 0.026, 0.026, 0.14, 0, 0.11, 0);
    valve.torus(m.red, wheel, rim, 0, high, 0); valve.cyl(m.red, 0.05, 0.055, 0.05, 0, high, 0); valve.cyl(m.bright, 0.022, 0.022, 0.03, 0, high + 0.035, 0, 0, 0, 0, 6);
    for (let i = 0; i < 5; i++) { const a = i * TAU / 5 + 0.3; valve.rod(m.red, [0, high, 0], [Math.cos(a) * wheel, high, Math.sin(a) * wheel], 0.018); }
    this.pipe(m.copper, [[r * 0.7, y + r * 0.8, -length * 0.4], [r * 1.25, y + r * 0.8, -length * 0.4], [r * 1.25, y + r * 0.3, -length * 0.4], [r * 1.25, y + r * 0.3, length * 0.42], [r * 1.25, 0.06, length * 0.42]], 0.02);
    this.led(0, y + r * 0.2, length / 2 + 0.002, 0.07, 0.03);
  }

  /** A ball or a lying ring whose outline stays round; call in a round() frame. */
  ball(mat, r, x, y, z) { this.add(mat, new THREE.SphereGeometry(r, 32, 20).scale(1, BALL_HEIGHT, 1), x, y, z); }
  ring(mat, R, r, x, y, z) { this.add(mat, new THREE.TorusGeometry(R, r, 18, 48).rotateX(HALF_PI).scale(1, BALL_HEIGHT, 1), x, y, z); }
  /** A stack of ceramic sheds. */
  insulator(r, h, n, x, y, z) {
    this.cyl(this.m.ceramic, r * 0.55, r * 0.6, h, x, y + h / 2, z);
    for (let i = 0; i < n; i++) { const k = 1 - 0.25 * i / n; this.cyl(this.m.ceramic, r * 0.62 * k, r * k, h / n * 0.62, x, y + (i + 0.45) * h / n, z, 0, 0, 0, 32); }
  }
  /** A finned transformer with three high-voltage bushings. */
  transformer() {
    const { m } = this;
    this.block(m.dark, 1.85, 0.08, 1.05, 0, 0, 0, { cut: 0.1 }); this.block(m.shell, 1.45, 0.46, 0.62, 0, 0.08, 0, { cut: 0.08 });
    for (let i = 0; i < 15; i++) this.box(m.steel, 0.03, 0.34, 0.14, -0.63 + i * 0.09, 0.28, 0.37);
    for (const y of [0.15, 0.42]) this.rod(m.dark, [-0.7, y, 0.43], [0.7, y, 0.43], 0.025, 8);
    this.block(m.steel, 1.52, 0.05, 0.7, 0, 0.54, 0, { cut: 0.08 });
    for (const x of [-0.48, 0, 0.48]) {
      this.cyl(m.copper, 0.17, 0.19, 0.06, x, 0.61, 0, 0, 0, 0, 32); this.insulator(0.17, 0.58, 6, x, 0.63, 0);
      this.cyl(m.bright, 0.05, 0.07, 0.1, x, 1.25, 0); this.ball(m.bright, 0.09, x, 1.33, 0); this.torus(m.glow, 0.11, 0.02, x, 1.2, 0);
    }
    this.wire(m.copper, [[-0.48, 1.33, 0], [-0.24, 1.25, 0.05], [0, 1.33, 0], [0.24, 1.25, 0.05], [0.48, 1.33, 0]], 0.022, 40);
  }
  /** An arc chamber: a glowing column inside copper field rings. */
  arcChamber() {
    const { m } = this, h = 0.86;
    this.cyl(m.dark, 0.62, 0.68, 0.1, 0, 0.05, 0, 0, TAU / 16, 0, 8); this.cyl(m.shell, 0.36, 0.48, 0.14, 0, 0.17, 0, 0, 0, 0, 32); this.torus(m.steel, 0.42, 0.025, 0, 0.21, 0);
    this.cyl(m.glow, 0.2, 0.2, h, 0, 0.2 + h / 2, 0, 0, 0, 0, 32);
    for (let i = 0; i < 4; i++) { this.ring(m.copper, 0.31, 0.05, 0, 0.33 + i * 0.2, 0); }
    for (let i = 0; i < 4; i++) { const a = i * HALF_PI + 0.785, c = Math.cos(a) * 0.4, d = Math.sin(a) * 0.4; this.rod(m.bright, [c, 0.15, d], [c, 0.24 + h, d], 0.03, 10); this.block(m.blue, 0.16, 0.3, 0.16, c * 1.35, 0.08, d * 1.35, { cut: 0.03 }); }
    this.cyl(m.shell, 0.4, 0.46, 0.12, 0, h + 0.24, 0, 0, 0, 0, 32); this.cyl(m.dark, 0.26, 0.3, 0.05, 0, h + 0.32, 0, 0, 0, 0, 32); this.torus(m.bright, 0.27, 0.025, 0, h + 0.35, 0); this.cyl(m.glow, 0.14, 0.14, 0.03, 0, h + 0.35, 0, 0, 0, 0, 24);
    for (let i = 0; i < 8; i++) this.bolt(0.37 * Math.cos(i * TAU / 8), h + 0.31, 0.37 * Math.sin(i * TAU / 8));
  }

  /** A cable tray holding a dozen separate strands, tied down every half tile. */
  tray(a, b, w = 0.26, n = 11) {
    const { m } = this, A = vec(a), B = vec(b), length = A.distanceTo(B), c = A.clone().add(B).multiplyScalar(0.5), g = this.at(c.x, c.y, c.z, Math.atan2(B.x - A.x, B.z - A.z));
    g.box(m.pit, w, 0.02, length, 0, 0.01, 0); for (const s of [-1, 1]) g.box(m.steel, 0.018, 0.08, length, s * w / 2, 0.04, 0);
    const mats = [m.black, m.copper, m.black, m.yellow, m.black, m.red, m.copperDark, m.black, m.cobalt, m.black, m.green];
    for (let i = 0; i < n; i++) {
      const x = (i / (n - 1) - 0.5) * (w - 0.06), steps = Math.max(4, Math.round(length / 0.35)), y = 0.035 + 0.02 * (i % 3);
      g.wire(mats[i % mats.length], Array.from({ length: steps + 1 }, (_, k) => [x + (this.random() - 0.5) * 0.022, y + this.random() * 0.012, -length / 2 + k * length / steps]), 0.013, steps * 3);
    }
    for (let t = -length / 2 + 0.25; t < length / 2; t += 0.55) { g.box(m.steel, w + 0.05, 0.022, 0.05, 0, 0.095, t); for (const s of [-1, 1]) g.bolt(s * w * 0.52, 0.11, t); }
  }
}
