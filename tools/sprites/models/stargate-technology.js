// Stargate technology icon: the full building (lib/stargate-parts.js), seen nearly face-on with its
// portal open, rendered as one 256 px image, the size Factorio expects for technologies. At that
// size the real model's detail reads, so it is used instead of the item icon's simplified stand-in.
import * as THREE from "three";
import { build, RING } from "../lib/stargate-parts.js";
import icon, { veilTexture } from "./stargate-icon.js";

export default {
  ...icon,
  elevation: 22,
  tileProjection: false,
  sizes: [256],
  export: "stargate/graphics/technology/stargate.png",
  references: [
    "space-age/graphics/technology/lightning-collector.png",
    "space-age/graphics/technology/electromagnetic-plant.png",
    "space-age/graphics/technology/quantum-processor.png"
  ],

  async build() {
    const root = await build({ state: "complete" });
    // One still of the in-game veil, drawn self-lit, brighter and opaque, as an icon has no
    // background for an additive glow to light.
    const veil = root.userData.veil;
    root.traverse((mesh) => {
      if (mesh.isMesh && mesh.material === veil.material) {
        mesh.material = new THREE.MeshBasicMaterial({
          map: veilTexture(), transparent: true,
          depthWrite: false, side: THREE.DoubleSide, toneMapped: false
        });
        mesh.visible = true;
      }
    });
    root.userData.lights.emissiveIntensity = 2.2;
    // The veil's light on the ring and floor.
    const glow = new THREE.PointLight(0x2fd2ff, 14, 14, 1.4);
    glow.position.set(0, RING.cy, 4.2);
    root.add(glow);
    return root;
  }
};
