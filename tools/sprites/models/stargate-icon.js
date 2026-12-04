// Stargate inventory icon: a simplified stand-in for the building, like the Growth Facility and Warp
// Drive icons, since the full model's capacitor cans, fans, and grilles turn to noise at 32-64 px.
// A chunky segmented ring with bright clamp lights and an open, glowing veil, between two plain
// towers on a concrete deck with a steel rim. Units are tiles; x east, y up, z south.
import * as THREE from "three";
import { veilValue } from "../lib/stargate-parts.js";

const TAU = Math.PI * 2;
const DECK = 0.5;
const CY = 4.4; // ring centre height
const INNER = 3.3;
const OUTER = 4.5;
const DEPTH = 1.1;
const CLAMPS = 9;

/** One still of the building's open veil, coloured for an icon's self-lit, opaque surface. */
export function veilTexture() {
  const size = 256;
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(size, size);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      const x = (px + 0.5) / size * 2 - 1, y = (py + 0.5) / size * 2 - 1;
      const r = Math.hypot(x, y);
      if (r > 1) continue;
      const v = Math.min(1.3, veilValue(x, y, 0.15));
      const hot = Math.max(0, (v - 0.75) / 0.55);
      const cyan = Math.max(0, (v - 0.3) / 0.7);
      const pool = Math.max(0, 1 - cyan);
      const i = (py * size + px) * 4;
      // Keep the troughs electric blue and carry aqua through the crests, even at inventory size.
      image.data[i] = 9 + 25 * cyan + 108 * hot + 9 * pool;
      image.data[i + 1] = 78 + 182 * cyan + 35 * hot + 15 * pool;
      image.data[i + 2] = 172 + 85 * Math.min(1, v) + 13 * pool;
      image.data[i + 3] = 255 * Math.min(1, (1 - r) * 40);
    }
  }
  ctx.putImageData(image, 0, 0);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}

/** The icon's model; `veil: false` leaves the ring empty, for the map's closed gate. */
export function buildIcon({ veil = true } = {}) {
  const root = new THREE.Group();
  const material = (color, roughness = 0.5, metalness = 0.5, extra = {}) =>
    new THREE.MeshStandardMaterial({ color, roughness, metalness, ...extra });
  const deck = material(0x55534f, 0.8, 0.1);
  const steel = material(0x8a929b, 0.4, 0.7);
  const dark = material(0x2a2d32, 0.55, 0.6);
  const panel = material(0x40454c, 0.6, 0.5);
  const trim = material(0xd0d5da, 0.3, 0.8);
  const amber = material(0x4a2716, 0.4, 0, { emissive: 0xff9238, emissiveIntensity: 1.25 });
  const lamp = material(0x0c2b33, 0.4, 0, { emissive: 0x2fd2ff, emissiveIntensity: 2.6 });
  const add = (geometry, mat, position = [0, 0, 0], rotation = [0, 0, 0]) => {
    const mesh = new THREE.Mesh(geometry, mat);
    mesh.position.set(...position);
    mesh.rotation.set(...rotation);
    root.add(mesh);
    return mesh;
  };
  const sector = (r0, r1, a0, a1, depth) => {
    const shape = new THREE.Shape();
    shape.absarc(0, 0, r1, a0, a1, false);
    shape.absarc(0, 0, r0, a1, a0, true);
    const geometry = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: false, curveSegments: 8 });
    geometry.translate(0, 0, -depth / 2);
    return geometry;
  };

  // The grey sill leaves the amber chevrons distinct at inventory scale.
  add(new THREE.BoxGeometry(11, DECK, 5), deck, [0, DECK / 2, 0]);
  add(new THREE.BoxGeometry(11.08, 0.1, 5.08), panel, [0, DECK - 0.12, 0]);

  // Towers either side: a dark body framed by light trim on every vertical edge and the cap, a
  // recessed front panel with grille slats, and light bars, so their outline reads at 32 px.
  for (const side of [-1, 1]) {
    const x = side * 4.9, h = 6.2, w = 1.6, d = 2.4;
    add(new THREE.BoxGeometry(w, h, d), dark, [x, DECK + h / 2, 0]);
    for (const dx of [-1, 1]) for (const dz of [-1, 1]) {
      add(new THREE.BoxGeometry(0.16, h, 0.16), trim, [x + dx * (w / 2 - 0.06), DECK + h / 2, dz * (d / 2 - 0.06)]);
    }
    add(new THREE.BoxGeometry(w + 0.2, 0.35, d + 0.2), steel, [x, DECK + h + 0.17, 0]);
    add(new THREE.BoxGeometry(w + 0.24, 0.06, d + 0.24), trim, [x, DECK + h + 0.36, 0]);
    add(new THREE.BoxGeometry(w - 0.4, h - 1.2, 0.05), panel, [x, DECK + h / 2, d / 2 + 0.01]);
    for (let y = DECK + 2.3; y < DECK + 4.6; y += 0.35) {
      add(new THREE.BoxGeometry(w - 0.6, 0.1, 0.05), steel, [x, y, d / 2 + 0.04]);
    }
    add(new THREE.BoxGeometry(1.0, 0.18, 0.05), lamp, [x, DECK + 5.3, d / 2 + 0.05]);
    add(new THREE.BoxGeometry(1.0, 0.18, 0.05), lamp, [x, DECK + 1.4, d / 2 + 0.05]);
  }

  // The ring: light steel segments over a dark core, with dark gaps, a bright bevel along the
  // outer edge, an inner emitter line, and lit clamps.
  const segments = 18, step = TAU / segments;
  for (let i = 0; i < segments; i++) {
    const a0 = i * step + 0.03, a1 = (i + 1) * step - 0.03;
    add(sector(INNER + 0.5, OUTER, a0, a1, DEPTH), steel, [0, CY, 0]);
    add(sector(INNER + 0.7, OUTER - 0.25, a0 + 0.03, a1 - 0.03, 0.05), panel, [0, CY, DEPTH / 2 + 0.01]);
    add(sector(INNER, INNER + 0.5, a0, a1, DEPTH * 0.85), dark, [0, CY, 0]);
  }
  add(sector(OUTER - 0.09, OUTER + 0.03, 0, TAU, DEPTH + 0.06), trim, [0, CY, 0]);
  add(sector(INNER + 0.46, INNER + 0.54, 0, TAU, DEPTH + 0.04), trim, [0, CY, 0]);
  add(sector(INNER + 0.02, INNER + 0.14, 0, TAU, DEPTH * 0.9 + 0.04), lamp, [0, CY, 0]);
  for (let i = 0; i < CLAMPS; i++) {
    const a = Math.PI / 2 + i * TAU / CLAMPS;
    const group = new THREE.Group();
    const mid = (INNER + OUTER) / 2;
    group.position.set(Math.cos(a) * mid, CY + Math.sin(a) * mid, 0);
    group.rotation.z = a - Math.PI / 2;
    group.scale.set(0.72 * 0.85, 0.78 * 0.85, 1);
    root.add(group);
    const clamp = new THREE.Mesh(new THREE.BoxGeometry(0.84, 0.52, DEPTH + 0.2), dark);
    clamp.position.y = (OUTER + 0.03 - mid) / group.scale.y - 0.10;
    group.add(clamp);
    const glass = new THREE.Mesh(new THREE.CylinderGeometry(0.24, 0.13, 0.32, 4, 1, false, Math.PI/4), amber);
    glass.scale.set(1.35, 1, 0.3);
    glass.position.set(0, 0.23, DEPTH / 2 + 0.13);
    group.add(glass);
    for (const side of [-1, 1]) {
      const light = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.30, 0.06), amber);
      light.position.set(side * 0.29, 0.04, DEPTH / 2 + 0.13);
      light.rotation.z = -side * 0.44;
      group.add(light);
    }
  }

  if (!veil) return root;
  // The open veil, self-lit and opaque, with its light on the ring and deck.
  add(new THREE.CircleGeometry(INNER + 0.02, 96),
    new THREE.MeshBasicMaterial({ map: veilTexture(), toneMapped: false }), [0, CY, 0.05]);
  const glow = new THREE.PointLight(0x2fd2ff, 18, 10, 1.4);
  glow.position.set(0, CY, 1.6);
  root.add(glow);
  return root;
}

export default {
  type: "icon",
  // Nearly face-on, so the ring reads as a circle.
  elevation: 26,
  export: "stargate/graphics/icons/stargate.png",
  references: [
    "space-age/graphics/icons/fulgoran-ruin-attractor.png",
    "space-age/graphics/icons/lightning-collector.png",
    "space-age/graphics/icons/electromagnetic-plant.png"
  ],
  build: () => buildIcon()
};
