# Emulator architecture

This document describes how the mod emulators in `tools/html-emulator/` are built and checked. See [`README.md`](README.md) for how to run them and their options.

## Goals

- **The game's rules, read from the game.** Constants come from the mods' Lua scripts, and prototype values come from Factorio's own resolved prototypes. Pages do not copy numbers by hand where the mod defines them.
- **The game's look.** Each page draws a mod's building from the sheets the mod ships, with the game's layer order, blend modes, tints, glow flags, and timings. Night follows Factorio's lightmap.
- **Steady frame rate.** Drawing runs on the GPU through WebGL (Pixi), so effects with hundreds of sprites stay at the display's frame rate.
- **No build step.** The browser runs the source files directly as JavaScript modules. A plain static server, or GitHub Pages, is enough.
- **Checked.** All code is type-checked by TypeScript 7 in strict mode through JSDoc. The state machines have unit tests, and the pages have browser tests with visual references.

## Files

| Path | Role |
| --- | --- |
| `index.html` | Landing page that links to each emulator. |
| `<mod>/index.html` | Loads the shared stylesheet, the import map, and `main.js`. Holds no logic. |
| `<mod>/game-data.json` | Generated: the mod's script constants, prototype values, and sheet data. Never edited by hand. |
| `<mod>/model.js` | The page's state machine. Pure: no DOM or Pixi, so Node runs it in tests. |
| `<mod>/model.test.js` | Unit tests for the model. |
| `<mod>/main.js` | The view: loads sheets, builds the controls, drains the model's sounds, and draws its state. |
| `stargate/types.ts` | Types used only by the Stargate page. |
| `common/types.ts` | Types shared by all pages. |
| `common/shell.js` | Page layout, renderer, game clock, zoom, playback, volume, frame loop, and capture hooks. |
| `common/painter.js` | Drawing interface over Pixi, in tiles, with the night lightmap. |
| `common/assets.js` | Loads sheets from the mod, from `render.mjs` output, or from `sprites/`. Limits concurrent requests and counts them for the loading message. |
| `common/audio.js` | Sound through the Web Audio API, following the game clock. |
| `common/beam.js` | The Tesla chain beam as the engine draws it, for the Stargate's and the Warp Drive's arcs. |
| `common/game-data.js` | Checks and types the values read from `game-data.json`. |
| `common/math.js` | Seeded randomness, frame timing, and recording variants. |
| `sprites/` | Base game objects and floors prepared as one picture each by `sprites/extract.mjs`, with their sizes in `sheets.json`. |
| `common/ground.js` | Pre-renders the grass, platform floor, and starfield into textures. |
| `common/ui.js` | Control panel parts: sections, choices, action buttons, switches, and sliders. |
| `game-data/` | The generator for `game-data.json`: `spec.js` (what each page reads), `lua.js` (the Lua constant reader), `generate.mjs`. |
| `tests/` | Unit tests for the Lua reader and the game data, and the browser tests with their references. |
| `vendor/pixi.min.mjs` | Pixi's browser build, copied from `node_modules` by `vendor.mjs`. |

## Game data

`npm run game-data` writes `<mod>/game-data.json` for each page. It has three parts:

- **`scripts`:** constants from the mod's runtime scripts, such as `CHARGE_SOUND_TICKS` in `warp-drive/scripts/warp.lua` or `SPLASH_TICKS` in `stargate/scripts/railway.lua`. `game-data/lua.js` reads top-level `local NAME = <expression>` statements without a Lua interpreter. It accepts literals, tables, arithmetic, string joins, references to earlier constants, and `math.*` calls. It skips anything else, and it ignores locals inside functions and blocks.
- **`prototypes`:** values from Factorio's resolved prototypes (`--dump-data`), so inherited values and defaults are the game's own. Examples are recipe times, sound variations and volumes, the Growth Facility's `working_visualisations`, the warp streak pictures, and the lightning's `effect_duration`.
- **`sheets`:** every PNG the mod's prototypes use, by file name, with its largest frame count, scale, blend mode, `draw_as_glow` and `draw_as_shadow` flags, tints, and animation speeds. `loadModel` takes each layer's resolution, blending, and glow flag from here. A layer missing from this list is an error.

`game-data/spec.js` lists what each page reads. The generator packages the mods with `make.sh` and dumps them through `tests/factorio.sh`, which takes about 10 seconds.

Two checks keep the files current:

- `tests/game-data.test.js` re-reads the Lua constants on every `npm test`. It needs no Factorio.
- `tests/run-prototype-tests.sh` runs `generate.mjs --check` against its own dump of all mods together, so a prototype change that affects a page fails that suite.

Values the mod does not define stay in the page code as named stand-ins, each with a comment. Examples are the shortened construction timeline, the charge time of the Warp Drive, and the night ambient colour.

## Modules and types

Pages are ES modules. Each `index.html` maps the bare `pixi.js` import to the vendored file:

```html
<script type="importmap">{ "imports": { "pixi.js": "../vendor/pixi.min.mjs" } }</script>
```

TypeScript resolves the same import to the types in `node_modules`. Models import their data with `import data from "./game-data.json" with { type: "json" }`, which browsers and Node both support, and TypeScript types it from the file.

Types live in `.ts` files that hold only type declarations. JavaScript files import them with the JSDoc `@import` tag, which TypeScript removes, so browsers never request the `.ts` files. JSON strings and arrays are narrowed to their real types by the runtime checks in `common/game-data.js`, not by casts.

## Base game sprites

The pages draw a few base game pictures: the locomotive, cargo wagon, character, tank, and straight rail on the Stargate page, the Nauvis grass under the Stargate, and the space platform floor under the Warp Drive and the Growth Facility. `sprites/extract.mjs` reads them from the local Factorio install and prepares them in `sprites/` as WebP pictures at 21 pixels per tile, about a third of the game's 64. The platform floor keeps the full 64, because its fine clutter blurs next to a sharp building:

- Each object is flattened into one still picture, as a screenshot would show it. The picture holds the shadow at half strength, the body, and the mask in its runtime colour. The character and tank take the default player colour. The wagon takes its prototype's default colour, and the locomotive its default red at half strength. The locomotive, character, and tank have two pictures, facing north and south. The single wagon picture serves both ways.
- The rail is one seamless 2-tile length of all its layers. The page repeats it along each lane.
- Each floor is laid out once over a fixed area, from the game's grass-1 4-tile cells or the space platform's 2-tile cells. The page places it without tiling. The grass covers the Stargate view with the opening burst's room below. The platform covers 20 by 16 tiles. The Warp Drive shows all of it, and the Growth Facility shows its middle.
- The Tesla beam's six bodies are animations. Each is placed by its own shift in a common cell, so that the segments of a beam join. The sparks at its ends and the lightning's ground streamers are animations too.

`sprites/sheets.json` gives each picture's size, its shift from the entity's centre, and where its body starts north of the centre. It also gives each floor's area in tiles. Sizes and shifts come from the base game's prototypes. An arriving carriage is placed by where its body starts, so it appears at the end of the hidden rails and no part of it shows north of the ring. `loadSprites` and `loadFloor` in `common/assets.js` load the pictures. Run `node sprites/extract.mjs` again after a game update. `FACTORIO_DATA` points it at another install.

## Model and view

Each page is split in two:

- **`model.js`** holds the state and advances it: `update(state, time)` moves the gate, the drive, or the facility to a new game time. It queues the sounds the game would play in `state.sounds` and never draws. Randomness comes from a seeded generator, so tests and recordings repeat exactly.
- **`main.js`** is the view. Each frame the shell calls the page's `update`, which advances the model and plays the queued sounds. It then calls `draw`, which reads the state and changes nothing.

The shell's `PageSpec` (in `common/types.ts`) has `load`, `controls`, `update`, `draw`, `status`, and optional `start` and `capture`.

## The view

The canvas shows the area around the building given by the page's `bounds`, in tiles, with the building's centre at (0, 0). Its size follows only the Zoom slider. It never stretches to fit the window. When it is larger than the window, the view scrolls.

Factorio draws 32 pixels per tile at zoom 1, and a player can zoom in to zoom 3. On the Zoom slider, 100% is that closest zoom: 96 pixels per tile in the units the game uses. On macOS those are points (CSS pixels), not physical pixels. A graphics probe found the game window was 1824 by 1002 points on a 2x display, and the game reported the same `display_resolution`. The canvas renders at the display's full resolution, so sprites stay sharp. Example: the Growth Facility's 14 by 13.5 tile area is 1,344 by 1,296 CSS pixels at 100%. The slider runs from 10% to 200%, and each page remembers its zoom.

## Drawing

`Painter` gives pages an immediate-mode interface. Each frame, a page lists what to draw in draw order:

- `sheet(sheet, frame, options)` places one frame centred on the entity's centre plus the sheet's shift. The sheet brings its own blend mode and glow flag from the game data. Options set an offset, scale, rotation, opacity, and tint, and can override the blend mode.
- `image(texture, rect)` draws a pre-rendered texture over a rectangle, such as the floor.
- `fill(color)` covers the view.
- `light(options)` adds a game light. It only shows at night.
- `glow(options)` adds a soft additive glow, for stand-ins of engine effects.
- `shape(blend)` returns a cleared Pixi `Graphics` in tile units, for stand-ins such as the Warp Drive's lightning bolt, which the game draws with a shader.
- `withHole(id, hole, draw)` draws with an elliptical hole cut out, through a Pixi inverse mask.

The painter reuses pooled sprites and shapes, so a frame allocates nothing once warm, and Pixi batches sprites that share a texture and blend mode. Textures have mipmaps, so a building zoomed out stays smooth.

### Night

Night follows Factorio's lightmap. The world is drawn normally, then multiplied by a lightmap made of three parts:

- the ambient night colour;
- every game light, using the radial falloff of `utility/light_medium` sampled from the game's image (9.375 tiles across at scale 1);
- the silhouette of every `draw_as_glow` sprite, so glow layers keep their full brightness.

The lightmap is rendered at half resolution. Only the Stargate has night: the Warp Drive and the Growth Facility stand on space platforms, where it is always day. Game lights there, such as the Warp Drive's charge flashes, never show, as in the game.

The ambient colour was fitted to a Factorio screenshot of an open gate at midnight. With the veil's light, the grass, deck, and hull then matched the game's colours to within two levels out of 255.

### Warm-up

Before the first frame, the shell uploads every texture and draws each blend mode, the glow silhouette filter, and an unbatched vector shape once. Without this, Pixi compiled its graphics shader the first time the Warp Drive's arcs appeared, which stalled one frame for 10 to 15 ms.

## Game time

The shell's clock counts game seconds. The Speed slider scales it, and Pause stops it. Models convert to ticks (60 a second) and to sheet frames from the prototypes' animation speeds.

## Sound

`SoundBank` plays the mod's `.ogg` files through one `AudioContext` and a master gain:

- Sound is on by default. Browsers keep audio suspended until the first click or key press, and the panel shows a hint until then.
- The Volume slider sets the master gain, shared by all pages and kept between visits.
- Sounds follow the game clock. Pause suspends them, and the Speed slider changes their playback rate, and so their pitch, to keep them in step with the picture.
- Files are decoded once, after the sprites have loaded.
- Models pick a variation at random and queue the file with its prototype volume and any runtime gain applied. For example, the Stargate model converts `WHOOSH_SPEED` from tiles per tick to tiles per second for the [carriage mix](../../stargate/docs/railway.md#crossing-sounds).

The Stargate view keeps two sound handles. `isHumming` controls one loop across charging, discharge, formation, and operation. The other handle plays the opening or closing cue. **Activate** stops the old cue and replays charging without queuing shutdown or restarting a running hum. Capture mode discards queued sounds.

## Recording

`tools/sprites/gif.mjs --showcase` and the visual tests record pages frame by frame. With `?capture`, the shell does not start the frame loop. It draws at 64 pixels per tile, keeps the WebGL drawing buffer so the canvas can be copied, and publishes `previewReady`, `previewInfo`, `SPRITE_META`, and `showFrame(variant, index)`.

Each page's `capture()` defines its variants. A variant is a state name with optional flags after `@`, such as `active@night,double` on the Stargate. `show` rebuilds the model with a fixed seed, so a frame always looks the same. An index is one building frame, unless `capture()` gives its own `fps`: the Warp Drive counts game ticks. Its `cruise` variant is the README GIF's loop, 64 ticks of steady warp.

For the [Stargate opening](../../stargate/docs/kawoosh.md#how-the-five-layers-fit-together), use `?capture&activate` to fit the whole column. `showFrame("activating@double", 20)` draws the composite. `showBurst(20)` draws just the normal pass on transparency for measuring alpha. It has half the emitted color. In the complete scene the same sheet draws a second time additively. Both passes draw above the arch and below the front veil.

`loadOpening` loads the five game PNGs. The two animation prototypes supply the final frame rectangles and shifts after `entities.lua` adjusts the covers. `game-data/spec.js` subtracts the gate's center from the shifts, leaving the six-pixel veil correction in place. It converts the two shared `frame_sequence` arrays to zero-based indices. `gateLook` advances both at `KAWOOSH.frames / KAWOOSH.ticks` frames per tick. The four veil sheets hold a blank frame through frame 37. The active loop starts at `VEIL_FORM_TICKS` (192 ticks), before the extra hold in the prototypes.

Only `?kawoosh=local` reads the unbaked render and applies `veilAlpha` to the active veil at runtime. Compare frame 16 for reach, 20 to 32 for the [motion of the spray](../../stargate/docs/kawoosh.md#how-the-foam-returns), and 45 to 48 for the change to the ordinary loop.

## Tests

From `tools/html-emulator/`, after `npm install`:

| Command | Checks |
| --- | --- |
| `npm run check` | TypeScript in strict mode over all code, including tests and tools. |
| `npm run test:unit` | The models (Node test runner), the Lua reader, and that each `game-data.json` matches the mod's scripts. |
| `npm run test:browser` | In headless Chrome: every page and option loads without errors, every control can be pressed, the panel fits a 1440 by 860 window without scrolling, the phone layout shows the quick actions and opens the menu, and recorded frames match `tests/reference/`. |
| `npm test` | All three. |
| `npm run references` | Rewrites the visual references after an intended change. |

The browser tests serve the repository themselves. Visual references are half-size JPEG frames. Each new frame is encoded the same way before comparing, so an unchanged render compares as identical. A frame fails at a mean difference above 1.5 out of 255, or with more than 0.5% of pixels off by more than 24. The opening references cover ignition, full extension, and the handover on two tracks. On a failure the frame and its reference are written to `tests/output/`.

The Stargate checks verify that activation requests each of the five game PNGs once. They also read full-resolution pixels. Switching between one and two tracks at a fixed frame measures [rail visibility](../../stargate/docs/kawoosh.md#rail-visibility-at-full-extension) independently of the moving mist. On two tracks, by day and at night, frames 45 to 47 must match the settled veil within 0.25 levels of mean absolute RGB difference. This allows for the change in cover resolution. Frame 48 must match active frame 0 exactly.

The unit tests found a bug in the original emulator: it played a 21st charge buzz on the tick the charge completed. In `warp.lua` the drive enters warp first on that tick, so no buzz plays.

## Adding a page

1. Add the page to `game-data/spec.js` and run `npm run game-data`.
2. Write `<mod>/model.js` with the state, `update`, and the values the view needs, and test it in `<mod>/model.test.js`.
3. Create `<mod>/index.html` from an existing one, and `<mod>/main.js` with the bounds, `loadModel` calls, controls, and drawing.
4. Add a `capture()` with a few variants, and add the page to `SMOKE`, `CLICK_THROUGH`, and `VISUAL` in `tests/browser.mjs`.
5. Add the page to `index.html` and to the table in `README.md`.
6. Run `npm test`, then `npm run references` once the frames look right.
