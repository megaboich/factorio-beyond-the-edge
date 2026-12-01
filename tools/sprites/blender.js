// Blender backend for render.js (render.mjs --blender): the lit passes (main, mask and extra
// layers, shadow) are rendered by Blender Cycles instead of WebGL, while glow layers stay WebGL.
//
// renderSprite runs twice. In "collect" mode every lit capture records a snapshot of what the pass
// would draw (each visible mesh with its material, or as a holdout where the pass uses an occluder)
// and returns a blank image; the geometry, materials, and textures go to blender.py with the
// snapshots. In replay mode ({images}), the same captures, made in the same order, return Blender's
// images instead, so sheets, crops, and shifts come out of render.js exactly as before.
// Parts that cut layers regardless of depth (render.js `cutsLayers`) are applied here, from a WebGL
// mask of those parts, since Blender has no stencil.

export function createBlenderBridge({ THREE, scene, meshes, sun, sky, W, H, halfW, halfH, elevation, renderer, camera, mode }) {
  const collecting = mode === "collect";
  const jobs = [];
  const geometries = new Map();
  const materials = new Map();
  const textures = new Map();
  const images = new Map();
  let next = 0;
  let replay = [];
  const b64 = (array) => {
    const bytes = new Uint8Array(array.buffer, array.byteOffset, array.byteLength);
    let s = "";
    for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    return btoa(s);
  };

  function imageId(image) {
    if (images.has(image)) return images.get(image).id;
    const canvas = document.createElement("canvas");
    canvas.width = image.width;
    canvas.height = image.height;
    const ctx = canvas.getContext("2d");
    if (image instanceof ImageData) ctx.putImageData(image, 0, 0);
    else ctx.drawImage(image, 0, 0);
    const id = `i${images.size}`;
    images.set(image, { id, png: canvas.toDataURL("image/png").split(",")[1] });
    return id;
  }

  function textureId(texture) {
    if (!texture?.image) return null;
    if (!textures.has(texture.uuid)) {
      textures.set(texture.uuid, {
        id: `t${textures.size}`,
        image: imageId(texture.image),
        repeat: [texture.repeat.x, texture.repeat.y],
        offset: [texture.offset.x, texture.offset.y],
        wrap: texture.wrapS === THREE.RepeatWrapping ? "REPEAT" : "EXTEND",
        srgb: texture.colorSpace === THREE.SRGBColorSpace,
        flipY: texture.flipY
      });
    }
    return textures.get(texture.uuid).id;
  }

  // Three.js world (y up, camera to the south at +z) to Blender (z up): (x, y, z) -> (x, -z, y).
  const toBlender = (v) => [v.x, -v.z, v.y];
  const planes = (material) => (material.clippingPlanes ?? []).map((p) => [...toBlender(p.normal), p.constant]);

  function materialId(material) {
    if (!materials.has(material.uuid)) {
      const frost = /^bte-frost-([\d.]+)$/.exec(material.customProgramCacheKey?.() ?? "");
      materials.set(material.uuid, {
        id: `m${materials.size}`,
        type: material.type,
        color: material.color ? material.color.toArray() : [1, 1, 1],
        opacity: material.opacity,
        transparent: material.transparent,
        roughness: material.roughness ?? 1,
        metalness: material.metalness ?? 0,
        emissive: material.emissive ? material.emissive.toArray() : [0, 0, 0],
        emissiveIntensity: material.emissiveIntensity ?? 1,
        bumpScale: material.bumpScale ?? 1,
        side: material.side === THREE.DoubleSide ? "double" : material.side === THREE.BackSide ? "back" : "front",
        map: textureId(material.map),
        roughnessMap: textureId(material.roughnessMap),
        metalnessMap: textureId(material.metalnessMap),
        bumpMap: textureId(material.bumpMap),
        emissiveMap: textureId(material.emissiveMap),
        alphaMap: textureId(material.alphaMap),
        frost: frost ? Number(frost[1]) : null,
        clip: planes(material)
      });
    }
    return materials.get(material.uuid).id;
  }

  function geometryId(mesh) {
    const key = `${mesh.geometry.uuid}:${mesh.matrixWorld.elements.map((e) => e.toFixed(5)).join(",")}`;
    if (!geometries.has(key)) {
      const geometry = mesh.geometry.clone().applyMatrix4(mesh.matrixWorld);
      const position = geometry.attributes.position;
      if (!geometry.attributes.normal) geometry.computeVertexNormals();
      const normal = geometry.attributes.normal;
      const uv = geometry.attributes.uv;
      const n = position.count;
      const p = new Float32Array(n * 3);
      const q = new Float32Array(n * 3);
      for (let i = 0; i < n; i++) {
        p.set([position.getX(i), -position.getZ(i), position.getY(i)], i * 3);
        q.set([normal.getX(i), -normal.getZ(i), normal.getY(i)], i * 3);
      }
      const u = uv ? new Float32Array(n * 2) : null;
      if (u) for (let i = 0; i < n; i++) u.set([uv.getX(i), uv.getY(i)], i * 2);
      const index = geometry.index ? Uint32Array.from(geometry.index.array) : Uint32Array.from({ length: n }, (_, i) => i);
      geometries.set(key, { id: `g${geometries.size}`, positions: b64(p), normals: b64(q), uvs: u && b64(u), index: b64(index) });
      geometry.dispose();
    }
    return geometries.get(key).id;
  }

  function visibleMeshes() {
    const visible = new Set();
    scene.traverseVisible((o) => o.isMesh && visible.add(o));
    return meshes.filter((m) => visible.has(m));
  }

  // A stencil-writing part (render.js `stencilMask`): colourless and drawn regardless of depth.
  const cuts = (material) => material.colorWrite === false && material.depthTest === false;

  function snapshot(kind) {
    // Collection replaces renderer.render(): propagate this pose through parents before
    // baking world-space vertices (scaled core, pump mounts and animated ring holders).
    scene.updateMatrixWorld(true);
    const items = [];
    for (const mesh of visibleMeshes()) {
      const material = mesh.material;
      if (cuts(material)) continue;
      const as = kind === "shadow" ? "caster" : material.colorWrite === false ? "holdout" : "lit";
      items.push({ geometry: geometryId(mesh), material: materialId(material), as, clip: planes(material),
        ...(mesh.userData.noCastShadow && { noCastShadow: true }) });
    }
    return { kind, items };
  }

  const cutMaterial = new THREE.MeshBasicMaterial({ color: 0xffffff, depthTest: false, depthWrite: false, toneMapped: false });
  function cutMask() {
    const visible = visibleMeshes();
    const cutting = visible.filter((m) => cuts(m.material));
    if (!cutting.length) return null;
    const saved = visible.map((m) => [m, m.visible, m.material]);
    for (const m of visible) m.visible = cutting.includes(m);
    for (const m of cutting) m.material = cutMaterial;
    const lights = scene.background;
    renderer.setClearColor(0x000000, 1);
    renderer.render(scene, camera);
    for (const [m, v, mat] of saved) Object.assign(m, { visible: v, material: mat });
    scene.background = lights;
    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const ctx = canvas.getContext("2d", { willReadFrequently: true });
    ctx.drawImage(renderer.domElement, 0, 0, W, H);
    return ctx.getImageData(0, 0, W, H).data;
  }

  const ready = collecting ? null : Promise.all(mode.images.map(async (url) => {
    const bitmap = await createImageBitmap(await (await fetch(url)).blob());
    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const ctx = canvas.getContext("2d", { willReadFrequently: true });
    ctx.drawImage(bitmap, 0, 0, W, H);
    return ctx.getImageData(0, 0, W, H);
  })).then((list) => { replay = list; });

  return {
    collecting,
    ready,
    capture(kind) {
      if (collecting) {
        jobs.push(snapshot(kind));
        return new ImageData(W, H);
      }
      const source = replay[next++];
      if (!source) throw new Error("blender replay ran out of images: the passes differ from the collect run");
      const image = new ImageData(new Uint8ClampedArray(source.data), W, H);
      // The shadow catcher leaves faint noise across the whole ground plane, which would keep the
      // shadow sheet from being cropped; anything under 2% opacity is no shadow.
      if (kind === "shadow") for (let i = 3; i < image.data.length; i += 4) if (image.data[i] < 6) image.data[i] = 0;
      const mask = kind === "alpha" ? cutMask() : null;
      if (mask) for (let i = 3; i < image.data.length; i += 4) image.data[i] = Math.round(image.data[i] * (1 - mask[i - 3] / 255));
      return image;
    },
    result() {
      const extra = [];
      scene.traverseVisible((o) => {
        if (o.isDirectionalLight && o !== sun && !sky.includes(o)) {
          o.updateMatrixWorld(true);
          const d = new THREE.Vector3().setFromMatrixPosition(o.matrixWorld).sub(new THREE.Vector3().setFromMatrixPosition(o.target.matrixWorld)).normalize();
          extra.push({ direction: toBlender(d), color: o.color.toArray(), intensity: o.intensity });
        }
      });
      const sunDirection = sun.position.clone().normalize();
      return {
        frame: { W, H, halfW, halfH, elevation },
        sun: { direction: toBlender(sunDirection), color: sun.color.toArray(), intensity: sun.intensity },
        lights: extra,
        jobs,
        geometries: [...geometries.values()],
        materials: [...materials.values()],
        textures: [...textures.values()],
        images: [...images.values()]
      };
    }
  };
}
