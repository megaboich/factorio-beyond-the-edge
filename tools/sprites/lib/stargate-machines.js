// The finer electrical machinery round the Stargate's ring: a field coil, a cryostat, a transformer,
// an arc chamber, windings, cable trays, and leads among the larger parts of stargate-parts.js, built
// from the shared parts in machines.js.
import * as THREE from "three";
import { END_DEPTH, Rig } from "./machines.js";

const HALF_PI = Math.PI / 2;

const TOWER_FACE = 1.35; // half the towers' depth, from the ring's plane to their faces
const replaced = (x, z) => Math.abs(x) > 6 && z < -3;

/** Whether a capacitor stands at (x, z): two of each bank's outer row give way to other machines. */
export const hasCapacitor = (x, z) => !replaced(x, z);
/** The east tower carries a solenoid where the west one has its cryogenic drum. */
export const hasDrum = (side) => side < 0;

/** Adds the finer machinery to whatever `spec` (STATES in stargate-parts.js) has built so far. */
export function machinery(root, m, spec, { ground, ringZ }) {
  const rig = new Rig(m), top = ground + 0.24;
  if (spec.banks.includes("front")) front(rig, ground, top);
  for (const s of [-1, 1]) {
    if (spec.banks.includes(s < 0 ? "west" : "east")) bank(rig, s, ground, top);
    if (spec.towers) tower(rig, s, ringZ);
    if (spec.towers === 3) towerRoof(rig, s, ringZ);
  }
  rig.flush(root);
}

function bank(rig, s, ground, top) {
  const p = rig.m, y = ground + 1.52, roof = ground + 0.62, zc = -6.12;
  const mirror = (points) => points.map(([x, a, b]) => [s * x, a, b]);
  // Each north corner carries a device of its own, on the cabinet of banksAndConsole().
  const devices = rig.devices(), corner = devices.round(s * 5.4, roof - 0.04, zc);
  if (s < 0) {
    corner.transformer();
    transformerLeads(devices, roof - 0.04);
    rig.round(-6.02, top, -4.5).block(p.dark, 0.62, 0.4, 0.62, 0, 0, 0, { cut: 0.12 });
    rig.round(-6.02, top + 0.36, -4.5).fieldCoil(0.6);
  } else {
    corner.arcChamber();
    chamberLeads(devices, roof - 0.04);
    rig.at(6.05, top, -4.45).cryostat(1.95, 0.27);
  }
  rig.tray([s * 6.78, 0.1, -5.5], [s * 6.78, 0.1, 0.45], 0.15, 6);
  // One slack lead across the aisle per row, and a drop from each terminal to the plinth. The west
  // bank's cast no shadow, like its busbars (banksAndConsole() in stargate-parts.js).
  const leads = s < 0 ? rig.unshadowed() : rig;
  [-5, -3.7, -2.4].forEach((z, i) => {
    const far = s < 0 && i === 1 ? [5.72, top + 0.62, -4.2] : replaced(6.05, z) ? [5.86, top + 0.62, z + 0.3] : [5.92, y, z + 0.12];
    leads.wire([p.yellow, p.red, p.copper][i], mirror([[4.9, y, z + 0.1], [5.12, y - 0.04, z + 0.14], [5.42, y - 0.46, z + 0.2], [5.7, (far[1] + y) / 2 - 0.2, (z + 0.2 + far[2]) / 2], far]), 0.02);
    leads.wire(p.black, mirror([[4.62, y, z + 0.1], [4.42, y - 0.12, z + 0.12], [4.36, 0.9, z + 0.12], [4.32, top + 0.02, z + 0.16]]), 0.02);
  });
}

/** Wires the transformer to its capacitors and field coil. High leads cast no shadow, like the busbars. */
function transformerLeads(rig, roof) {
  const p = rig.m, z = -6.12, high = rig.unshadowed(), top = roof + 1.29;
  high.wire(p.black, [[-4.92, top, z], [-4.76, top - 0.1, z + 0.3], [-4.7, top - 0.12, z + 0.65], [-4.75, roof + 1.27, -5.12]], 0.03);
  high.wire(p.yellow, [[-5.4, top, z + 0.03], [-5.2, top - 0.42, z + 0.42], [-4.92, top - 0.4, z + 0.75], [-4.78, roof + 1.24, -5.1]], 0.024);
  high.wire(p.red, [[-5.88, top, z], [-6.2, top - 0.2, z + 0.16], [-6.42, roof + 0.55, z + 0.5], [-6.46, roof + 0.3, -5.2], [-6.32, roof + 0.36, -4.86]], 0.028);
  high.wire(p.copper, [[-5.88, top - 0.05, z + 0.03], [-6.08, top - 0.45, z + 0.3], [-6.14, roof + 0.4, z + 0.72], [-6.05, roof + 0.36, -4.95]], 0.02);
  rig.hose(p.hose, [[-6.1, roof + 0.3, z + 0.1], [-6.34, roof + 0.36, z + 0.14], [-6.44, roof + 0.16, z + 0.3], [-6.4, roof - 0.02, z + 0.42]], 0.048, 0.042);
  rig.block(p.shell, 0.24, 0.2, 0.12, -5.62, roof + 0.02, z + 0.44, { cut: 0.03 }); rig.led(-5.62, roof + 0.13, z + 0.51, 0.12, 0.04);
  rig.loom([p.black, p.yellow, p.red, p.copper], [[-5.66, roof + 0.06, z + 0.5], [-5.64, roof - 0.08, z + 0.6], [-5.72, 0.42, z + 0.72], [-5.8, 0.34, z + 1.05]], 6, 0.05, 0.015);
}

/** Feeds the arc chamber: power from the capacitors, coolant from the tank, and its field windings. */
function chamberLeads(rig, roof) {
  const p = rig.m, z = -6.12, cap = roof + 1.08;
  rig.wire(p.red, [[5.02, cap, z + 0.1], [4.78, cap + 0.06, z + 0.3], [4.66, cap, z + 0.65], [4.72, roof + 1.27, -5.12]], 0.03);
  rig.wire(p.black, [[5.08, cap - 0.04, z + 0.2], [4.94, cap - 0.24, z + 0.45], [4.84, cap - 0.18, z + 0.75], [4.78, roof + 1.24, -5.1]], 0.026);
  rig.hose(p.hose, [[5.8, cap, z + 0.04], [6.1, cap + 0.08, z + 0.1], [6.34, cap - 0.3, z + 0.22], [6.38, roof + 0.3, z + 0.34], [6.32, roof, z + 0.4]], 0.055, 0.045);
  rig.hose(p.hose, [[5.76, roof + 0.2, z + 0.3], [5.92, roof + 0.34, z + 0.42], [6.05, roof + 0.36, z + 0.62], [6.05, roof + 0.3, -5.2]], 0.048, 0.042);
  for (const [i, mat] of [p.yellow, p.copper, p.cobalt].entries()) rig.wire(mat, [[5.02, roof + 0.3 - i * 0.05, z + 0.2 + i * 0.03], [4.76, roof + 0.32 - i * 0.05, z + 0.16 + i * 0.08], [4.56, roof + 0.1, z + 0.2 + i * 0.1], [4.5, roof - 0.02, z + 0.24 + i * 0.1]], 0.02);
  rig.block(p.dark, 0.16, 0.08, 0.42, 4.5, roof - 0.02, z + 0.34, { cut: 0.03 });
  rig.loom([p.black, p.red, p.yellow], [[5.3, roof + 0.04, z + 0.52], [5.26, roof - 0.08, z + 0.62], [5.2, 0.42, z + 0.74], [5.12, 0.34, z + 1.05]], 5, 0.045, 0.015);
}

/** Windings under the equator, risers on the outer corner, and a small loom to the junction box. */
function tower(rig, s, ringZ) {
  const p = rig.m, cx = s * 6.28, f = ringZ + TOWER_FACE;
  for (let i = 0; i < 3; i++) rig.block(i % 2 ? p.copper : p.copperDark, 1.33, 0.036, 2.8, cx, 2.44 + i * 0.045, ringZ, { cut: 0.08, ease: 0.012 });
  rig.pipe(p.steel, [[cx + s * 0.64, 0.05, f + 0.1], [cx + s * 0.585, 2.42, f + 0.05]], 0.028);
  rig.pipe(p.copper, [[cx + s * 0.55, 0.05, f + 0.13], [cx + s * 0.5, 2.42, f + 0.08]], 0.02);
  for (let i = 0; i < 3; i++) rig.cyl(p.brass, 0.03, 0.03, 0.06, cx - s * 0.24 + s * i * 0.12, 1.02, f + 0.13, HALF_PI, 0, 0, 8);
  rig.loom([p.yellow, p.red, p.black], [[cx - s * 0.12, 1.02, f + 0.17], [cx - s * 0.14, 0.85, f + 0.32], [cx - s * 0.12, 0.62, f + 0.36], [cx - s * 0.1, 0.5, f + 0.3]], 5, 0.05, 0.013);
  rig.led(cx + s * 0.4, 3.02, f - 0.05, 0.12, 0.04);
}

/** Two short aerials beside the west tower's drum; the solenoid on the east one. */
function towerRoof(rig, s, ringZ) {
  const p = rig.m, y = 4.31, z = ringZ - 0.55;
  if (s < 0) {
    for (const [x, h] of [[-6.66, 0.7], [-6.55, 0.45]]) {
      rig.rod(p.steel, [x, y, z - 0.3], [x, y + h, z - 0.3], 0.014, 6);
      rig.cyl(p.dark, 0.03, 0.035, 0.1, x, y + 0.05, z - 0.3);
    }
    return;
  }
  const coil = rig.round(6.2, y, z);
  coil.solenoid(p.copper, 0.22, 0.6, 14, 0, 0, 0);
  coil.cyl(p.shell, 0.17, 0.26, 0.1, 0, 0.68, 0);
  coil.torus(p.bright, 0.17, 0.032, 0, 0.74, 0);
  coil.cyl(p.glow, 0.11, 0.11, 0.02, 0, 0.75, 0);
  rig.wire(p.red, [[6.36, y + 0.62, z + 0.12], [6.62, y + 0.5, z + 0.3], [6.7, y + 0.12, z + 0.6], [6.68, y + 0.03, z + 1.4]], 0.02);
}

/** Leads and a breaker strip on the front rack; keys and a switch plate on the desk. */
function front(rig, ground, top) {
  const p = rig.m, y = ground + 1.22;
  for (const [i, z] of [5, 6.3].entries()) rig.wire(i ? p.red : p.yellow, [[5.17, y, z + 0.1], [5.3, y - 0.1, z + 0.2], [5.5, y - 0.1, z + 0.2], [5.63, y, z + 0.1]], 0.02);
  for (const [x, out] of [[4.86, -0.05], [5.94, 0.05]]) rig.wire(p.black, [[x, y - 0.02, 5.05], [x + out, y - 0.4, 5.5], [x + out, y - 0.4, 5.9], [x, y - 0.02, 6.25]], 0.02);
  rig.block(p.steel, 1.12, 0.16, 0.14, 5.4, top, 6.8, { cut: 0.03 });
  for (let i = 0; i < 6; i++) {
    const x = 4.97 + i * 0.17;
    if (i % 3) rig.cyl(i % 2 ? p.red : p.brass, 0.022, 0.022, 0.03, x, top + 0.09, 6.885, HALF_PI, 0, 0, 8);
    else rig.led(x, top + 0.09, 6.885, 0.07, 0.035);
  }
  for (let i = 0; i < 10; i++) for (const row of [0, 1]) rig.box([p.steel, p.shell, p.steel, p.brass][(i + row * 2) % 4], 0.042, 0.03, 0.04, -5.86 + i * 0.062, ground + 1.155, 6.2 + row * 0.07);
  rig.box(p.dark, 0.38, 0.38, 0.03, -5.13, ground + 0.64, 6.4);
  for (let i = 0; i < 3; i++) for (let k = 0; k < 3; k++) {
    const x = -5.24 + i * 0.11, h = ground + 0.53 + k * 0.11;
    if ((i + k) % 3) rig.cyl([p.steel, p.red, p.brass][k], 0.022, 0.024, 0.03, x, h, 6.42, HALF_PI, 0, 0, 8);
    else rig.led(x, h, 6.42, 0.04, 0.03);
  }
}

/** What is left of them in a destroyed gate: the west coil's winding and the east tank, burnt. */
export function wreckage(root, m, at) {
  const rig = new Rig(m), p = rig.m;
  for (const [name, color] of Object.entries({ copper: 0x3d2a20, copperDark: 0x2c211b, dark: 0x1c1b1a, shell: 0x4f4b44, steel: 0x45423e, bright: 0x55514b, black: 0x141313 })) {
    p[name] = Object.assign(p[name].clone(), { color: new THREE.Color(color) });
  }
  rig.round(...at(-5.75, -2.7, 0.2), 0.5).toroid(p.copper, 0.34, 0.12, 40, 0, 0, 0, 0.45);
  const tank = rig.at(...at(5.6, -3.3, 0.16), 0.55);
  tank.cyl(p.shell, 0.27, 0.27, 1.2, 0, 0, 0, HALF_PI, 0, 0, 24);
  tank.add(p.shell, new THREE.SphereGeometry(0.27, 20, 12).scale(1, 1, END_DEPTH), 0, 0, 0.6);
  tank.cyl(p.dark, 0.23, 0.23, 0.02, 0, 0, -0.605, HALF_PI, 0, 0, 24);
  for (const z of [-0.6, 0.35]) tank.cyl(p.steel, 0.29, 0.29, 0.04, 0, 0, z, HALF_PI, 0, 0, 24);
  for (const [x, z, a] of [[-5.3, -2.3, 0.3], [-5.9, -1.9, 1.4], [5.0, -2.6, 2.4], [5.7, 5.4, 0.9]]) {
    rig.wire(p.black, [0, 1, 2, 3].map((i) => at(x + Math.cos(a + i * 0.5) * i * 0.24, z + Math.sin(a + i * 0.5) * i * 0.24, i % 2 ? 0.12 : 0.04)), 0.022);
  }
  rig.flush(root);
}
