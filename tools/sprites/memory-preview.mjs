// Repack an existing render for visual comparison: node memory-preview.mjs <model>.
import { chromium } from 'playwright-core';
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { relative, resolve } from 'node:path';

const name = process.argv[2] ?? 'growth-facility';
if (!['growth-facility','warp-drive','stargate'].includes(name)) throw new Error(`Unknown building: ${name}`);
const source = name==='stargate'?'out':'out/blender-revised', dest = name==='growth-facility'?'out/lab-memory-48':'out/memory-preview';
const original = relative(dest,source)+'/';
const meta = JSON.parse(readFileSync(`${source}/${name}.json`));
const prefix = 'window.SPRITE_META = ';
const preview = JSON.parse(readFileSync(`${source}/${name}.meta.js`, 'utf8').trim().slice(prefix.length, -1));
mkdirSync(dest, {recursive:true});
const browser = await chromium.launch({channel:'chrome', args:['--allow-file-access-from-files']});
try {
  const page = await browser.newPage();
  await page.goto(pathToFileURL(resolve(source, `${name}.json`)).href);
  for (const [layer, sheet] of Object.entries(meta.sheets)) {
    const file = `${name}-${layer}.png`, old = sheet.frame_count;
    const count = layer.startsWith('fan-') ? old : old === 64 && name==='growth-facility' ? 48 : Math.ceil(old/2);
    if (count === old) copyFileSync(`${source}/${file}`, `${dest}/${file}`);
    else {
      const oneShot = /activation|opening|closing|splash|glow-passage/.test(layer);
      const png = await page.evaluate(async ({file,sheet,count,oneShot}) => {
        const image = new Image(); image.src=file; await image.decode();
        const {width:w,height:h,line_length:l,frame_count:n} = sheet;
        const canvas = document.createElement('canvas'); canvas.width=w*l; canvas.height=h*Math.ceil(count/l);
        const ctx = canvas.getContext('2d');
        for(let i=0;i<count;i++) {
          const j=oneShot ? Math.round(i*(n-1)/(count-1)) : Math.floor(i*n/count);
          ctx.drawImage(image,j%l*w,Math.floor(j/l)*h,w,h,i%l*w,Math.floor(i/l)*h,w,h);
        }
        return canvas.toDataURL().split(',')[1];
      }, {file,sheet,count,oneShot});
      writeFileSync(`${dest}/${file}`, Buffer.from(png,'base64'));
    }
    sheet.frame_count=count;
  }
} finally { await browser.close(); }
// Keep the logical clock and spans: fewer poses, not shorter cycles.
preview.sheets=meta.sheets;
for (const ref of preview.references) for (const layer of ref.layers) layer.url=original+layer.url;
for (const key of ['small','large','texture']) if(preview.background[key]) preview.background[key]=original+preview.background[key];
for(const state of preview.sounds?.states??[]) for(const key of ['enter','leave']) if(state[key]) state[key]=original+state[key];
for(const cue of preview.sounds?.cues??[]) cue.file=original+cue.file;
writeFileSync(`${dest}/${name}.json`, JSON.stringify(meta,null,2)+'\n');
writeFileSync(`${dest}/${name}.meta.js`, prefix+JSON.stringify(preview,null,2)+';\n');
const html=readFileSync(`${source}/${name}-preview.html`, 'utf8').replace(/src="(?:\.\.\/)+preview\.js"/,`src="${relative(dest,'preview.js')}"`).replace('<body>',`<body><p style="margin:8px 16px">Lower-memory candidate · <a style="color:#acf" href="${original}${name}-preview.html?variant=${meta.variants[0]}">Original frame count</a></p>`);
writeFileSync(`${dest}/${name}-preview.html`,html);
