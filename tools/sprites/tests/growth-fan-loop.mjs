import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';

// After 1/4 of a turn a different blade occupies each starting position. Its lighting
// must match too: comparing just the blade centres would miss a flipped surface normal.
const browser = await chromium.launch({channel: 'chrome', args: ['--allow-file-access-from-files']});
try {
  const page = await browser.newPage();
  await page.goto(new URL('../render.html', import.meta.url).href);
  const [first, next] = await page.evaluate(async () => {
    const {default: model} = await import('./models/growth-facility.js');
    const root = model.build();
    return [0, model.mainPatches.span].map(t => {
      model.animate(root, t);
      root.updateMatrixWorld(true);
      return root.userData.fans.map(({fan}) => fan.children.filter(m => m.geometry.type === 'BoxGeometry')
        .map(m => m.matrixWorld.elements.map(x => Math.round(x * 1e5) || 0).join(',')).sort());
    });
  });
  assert.deepEqual(first.map(b => b.length), [4, 4]);
  assert.deepEqual(next, first, 'Fan blade pose and facing must repeat across the sprite loop');
} finally { await browser.close(); }
