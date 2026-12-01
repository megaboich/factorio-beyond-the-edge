import assert from 'node:assert/strict';
import * as THREE from 'three';
import { createBlenderBridge } from '../blender.js';

// Collection runs before WebGL has drawn the first frame; neither the scaled core nor the
// moving pump mount can rely on renderer.render() having propagated their transforms.
globalThis.ImageData = class {};
const scene = new THREE.Scene(), core = new THREE.Group(), mount = new THREE.Group();
scene.add(core); core.add(mount); core.scale.z = 0.78;
const pump = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshBasicMaterial());
mount.add(pump);
const bridge = createBlenderBridge({ THREE, scene, meshes: [pump], sky: [], sun: new THREE.DirectionalLight(), W: 1, H: 1, mode: 'collect' });
for (const z of [3, 4]) {
  mount.position.z = z;
  bridge.capture('alpha');
  const {jobs, geometries} = bridge.result();
  const id = jobs.at(-1).items[0].geometry;
  const bytes = Buffer.from(geometries.find(g => g.id === id).positions, 'base64');
  const north = [];
  for (let i = 4; i < bytes.length; i += 12) north.push(bytes.readFloatLE(i));
  assert.ok(Math.abs(Math.max(...north) + (z - 0.5) * 0.78) < 1e-5, `wrong pump position in pose ${z}`);
}
