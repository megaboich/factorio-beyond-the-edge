// Keep the placed gate's layout but draw its major shapes at inventory scale.
import * as THREE from "three";
import { batteredBox, floor, RING, RING_Z, sector, veilValue } from "../lib/stargate-parts.js";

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

export function buildIcon({ veil = true } = {}) {
  const root = new THREE.Group();
  const metal = color => new THREE.MeshStandardMaterial({color, metalness: 0.32, roughness: 0.55});
  const graphite = metal(0x252e38), steel = metal(0x8295a3), silver = metal(0xc2cdd1);
  const cyan = new THREE.MeshBasicMaterial({color: 0x5cdbef});
  const amber = new THREE.MeshBasicMaterial({color: 0xffa647});
  function add(geometry, material, x, y, z) {
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.set(x, y, z);
    root.add(mesh);
    return mesh;
  }
  const box = (x,y,z,w,h,d,m) => add(new THREE.BoxGeometry(w,h,d),m,x,y,z);
  const drum = (x,y,z,r,h,m) => add(new THREE.CylinderGeometry(r,r,h,12),m,x,y,z);
  floor(root, metal(0x697078), {rim: graphite});

  // Mass the capacitor rows into three large cells per bank. Keep the fan,
  // radiator and cryostat as the three identifying shapes on each pylon.
  for (const side of [-1, 1]) {
    const bank = side * 5.4, pylon = side * 6.2;
    box(bank,0.36,-3.35,2.45,0.66,6,graphite);
    for (const z of [-5.2,-3.4,-1.6]) {
      box(bank,1.02,z,2,1,1.45,steel);
      box(bank,1.56,z,1.5,0.13,0.3,cyan);
    }
    add(batteredBox(1.65,2.85,1.15,2.35,5.7),steel,pylon,1.35,RING_Z);
    box(pylon,2.65,RING_Z,1.62,0.32,2.85,graphite);
    drum(pylon,4.55,RING_Z-0.58,0.42,0.75,silver);
    for (const z of [0.1,0.55,1]) box(pylon,4.4,RING_Z+z,1.05,0.48,0.22,graphite);
    const fan = drum(pylon,3.48,RING_Z+1.28,0.48,0.18,graphite);
    fan.rotation.x = Math.PI/2;
  }
  box(-5.4,0.62,5.95,1.72,1.18,1.24,graphite);
  box(-5.4,1.23,5.95,1.24,0.14,0.7,cyan);
  box(5.4,0.28,5.65,1.8,0.5,2.8,graphite);
  for (const z of [5,6.3]) drum(5.4,0.98,z,0.6,1.1,steel);

  // Nine broad armor plates on one dark backing give each chevron a clear edge.
  const turn = 2 * Math.PI, step = turn / 9;
  const arc = (inner, outer, a, b, depth, front, mat, segments = 8) =>
    add(sector(inner,outer,a,b,depth,segments),mat,0,RING.cy,RING_Z+front);
  arc(RING.inner-0.12,RING.outer+0.12,0,turn,1.1,0,graphite,64);
  arc(RING.inner-0.10,RING.inner+0.04,0,turn,0.12,0.58,cyan,64);
  for (let i = 0; i < 9; i++) {
    const a = Math.PI/2 + i * step;
    arc(RING.inner+0.14,RING.outer,a-step/2+0.025,a+step/2-0.025,1.22,0,steel);
    const lock = box(RING.mid*Math.cos(a),RING.cy+RING.mid*Math.sin(a),RING_Z+0.64,0.88,0.83,0.28,graphite);
    lock.rotation.z = a - Math.PI/2;
    const face = new THREE.Shape();
    face.moveTo(-0.37,0.24); face.lineTo(0,-0.30); face.lineTo(0.37,0.24); face.closePath();
    const lens = new THREE.Mesh(new THREE.ShapeGeometry(face),amber);
    lens.position.z = 0.16;
    lock.add(lens);
  }
  if (veil) {
    add(new THREE.CircleGeometry(RING.inner,64), new THREE.MeshBasicMaterial({map: veilTexture(),
      toneMapped: false}), 0,RING.cy,RING_Z+0.37);
    const glow = new THREE.PointLight(0x2fd2ff, 14, 14, 1.4);
    glow.position.set(0, RING.cy, 4.2);
    root.add(glow);
  }
  return root;
}

export default {
  type: "icon",
  // Match the placed gate's view from the south, looking down onto the deck.
  elevation: 50,
  tileProjection: true,
  export: "stargate/graphics/icons/stargate.png",
  references: [
    "space-age/graphics/icons/fulgoran-ruin-attractor.png",
    "space-age/graphics/icons/lightning-collector.png",
    "space-age/graphics/icons/electromagnetic-plant.png"
  ],
  build: () => buildIcon()
};
