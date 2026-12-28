// The active gate as a signal and chat icon: only the ring and its open veil, from the front. Chat draws
// it about 28 px tall, where one pixel covers 0.43 units of this model. Every part of the ring is therefore
// at least about that wide and stands next to a much darker or lighter one. Thinner seams and locks blur
// into gray.
import * as THREE from "three";
import { sector } from "../lib/stargate-parts.js";
import { veilTexture } from "./stargate-icon.js";

const VEIL = 3.9, INNER = 4.15, LIP = 4.6, OUTER = 5.65, EDGE = 6;
const LOCKS = 9;

function buildRing() {
  const root = new THREE.Group();
  const dark = new THREE.MeshBasicMaterial({color: 0x0b1016});
  const metal = color => new THREE.MeshStandardMaterial({color, metalness: 0.25, roughness: 0.5});
  const steel = metal(0x7f919e), bright = metal(0xe6f0f5);
  const amber = new THREE.MeshBasicMaterial({color: 0xffa020, toneMapped: false});
  const flat = (shape, material, z) => {
    const mesh = new THREE.Mesh(new THREE.ShapeGeometry(shape, 64), material);
    mesh.position.z = z;
    mesh.userData.unshadowed = true;
    root.add(mesh);
    return mesh;
  };
  const disc = new THREE.Shape();
  disc.absarc(0, 0, EDGE, 0, 2 * Math.PI);
  flat(disc, dark, 0);

  // A darker outer band and a bright inner lip, so the ring stays one closed shape at any size.
  for (const [r0, r1, material, z] of [[LIP, OUTER, steel, 0.4], [INNER, LIP, bright, 0.5]]) {
    const band = new THREE.Mesh(sector(r0, r1, 0, 2 * Math.PI, 0.6, 96), material);
    band.position.z = z;
    root.add(band);
  }

  // Wedges that point inward, each on a wider dark one. They end at the lip.
  const wedge = (outer, inner, top, bottom) => {
    const shape = new THREE.Shape();
    shape.moveTo(-outer, top); shape.lineTo(-inner, bottom); shape.lineTo(inner, bottom); shape.lineTo(outer, top);
    shape.closePath();
    return shape;
  };
  for (let i = 0; i < LOCKS; i++) {
    const turn = i * 2 * Math.PI / LOCKS;
    flat(wedge(1.12, 0.5, OUTER + 0.1, LIP - 0.1), dark, 0.85).rotation.z = turn;
    flat(wedge(0.82, 0.24, OUTER + 0.1, LIP + 0.12), amber, 0.9).rotation.z = turn;
  }

  const veil = new THREE.Mesh(new THREE.CircleGeometry(VEIL, 64),
    new THREE.MeshBasicMaterial({map: veilTexture(), toneMapped: false}));
  veil.position.z = 0.55;
  root.add(veil);
  return root;
}

export default {
  type: "icon",
  elevation: 0,
  export: "stargate/graphics/icons/stargate-active.png",
  references: [
    "base/graphics/icons/signal/signal-skull.png",
    "base/graphics/icons/signal/signal-hourglass.png"
  ],
  build: buildRing
};
