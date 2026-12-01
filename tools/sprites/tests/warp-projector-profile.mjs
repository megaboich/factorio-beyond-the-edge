import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';

// Measure the actual camera-plane silhouette, including the renderer's square-ground stretch.
const browser = await chromium.launch({channel: 'chrome', args: ['--allow-file-access-from-files']});
try {
  const page = await browser.newPage();
  await page.goto(new URL('../render.html', import.meta.url).href);
  const ratios = await page.evaluate(async () => {
    const {default: model} = await import('./models/warp-drive.js');
    const root = model.build(); root.updateMatrixWorld(true);
    const cot = 1 / Math.tan(model.elevation * Math.PI / 180);
    return root.userData.projectors.flatMap(({shell, halo}) => [shell, halo].map(mesh => {
      const p = mesh.geometry.attributes.position, xs = [], ys = [];
      for (let i=0; i<p.count; i++) {
        const v = mesh.position.clone().fromBufferAttribute(p,i).applyMatrix4(mesh.matrixWorld);
        xs.push(v.x); ys.push(v.z - cot * v.y);
      }
      return (Math.max(...ys)-Math.min(...ys)) / (Math.max(...xs)-Math.min(...xs));
    }));
  });
  console.log('Projected globe and halo height/width:', ratios.slice(0,2));
  assert.ok(ratios.length === 8 && ratios.every(ratio => Math.abs(ratio - 1) < 0.005));
} finally { await browser.close(); }
