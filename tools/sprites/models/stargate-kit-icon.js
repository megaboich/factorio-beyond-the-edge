// Stargate construction kit icon: the ring half built between the towers (models/stargate-stage2.js).
import * as THREE from "three";
import { build, HALF } from "../lib/stargate-parts.js";
import icon from "./stargate-icon.js";

export default {
  ...icon,
  // From the gate icon's low angle the sunken lower arc projects onto the front kerb.
  // Look down far enough to see the concrete apron between the steel and the tape.
  elevation: 46,
  tileProjection: false,
  export: "stargate/graphics/icons/construction-kit.png",

  async build() {
    const root = await build({ state: "stage2" });
    // Keep the building's fine refined-concrete paving. A cool midtone under the texture
    // lifts the brown shadows at icon scale without flattening the basin's lighting.
    const concrete = root.children.find(mesh => mesh.userData.floor).material;
    const paving = concrete.map.image;
    const paint = paving.getContext("2d");
    paint.fillStyle = "rgba(107, 122, 135, 0.34)";
    paint.fillRect(0, 0, paving.width, paving.height);
    concrete.color.set(0xedf2f7);
    concrete.map.needsUpdate = true;
    // Hang the warning strip below the front kerb, leaving its concrete edge visible.
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = 64;
    const ctx = canvas.getContext("2d");
    ctx.fillStyle = "#17191b";
    ctx.fillRect(0, 0, 64, 64);
    ctx.fillStyle = "#ffca28";
    for (const x of [-64, 0]) {
      ctx.beginPath();
      ctx.moveTo(x, 64);
      ctx.lineTo(x + 36, 64);
      ctx.lineTo(x + 68, 0);
      ctx.lineTo(x + 32, 0);
      ctx.fill();
    }
    const map = new THREE.CanvasTexture(canvas);
    map.colorSpace = THREE.SRGBColorSpace;
    map.wrapS = THREE.RepeatWrapping;
    map.repeat.x = 6;
    const height = 1.4;
    const tape = new THREE.Mesh(new THREE.PlaneGeometry(2 * HALF, height),
      new THREE.MeshBasicMaterial({ map, toneMapped: false }));
    tape.position.set(0, -0.21 - height / 2, HALF);
    // At the rear the strip stands above the kerb so the concrete doesn't hide it.
    const rearTape = tape.clone();
    rearTape.position.set(0, 0.09 + height / 2, -HALF);
    root.add(tape, rearTape);
    return root;
  }
};
