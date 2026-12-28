# Mod emulators

Browser pages that show each mod's building as the game draws it, with the game's sprites and sounds. They are for quick feedback on visuals, sounds, and effects without starting Factorio. See [`ARCHITECTURE.md`](ARCHITECTURE.md) for how they are built.

| Page | Shows |
| --- | --- |
| [`stargate/`](stargate/index.html) | Construction stages, activation with the Kawoosh burst, the open veil, shutdown, a walk through, a train passing, freezing, and the ruin. |
| [`warp-drive/`](warp-drive/index.html) | The drive's states, the warp field effects, and its sounds. |
| [`spacelab/`](spacelab/index.html) | The Growth Facility with each specimen, idle and working. No sound, because it only uses vanilla sounds. |

## Running locally

The pages read the mod's files from the repository, so they need a web server rooted at the repository. Opening the HTML file directly does not work, because browsers block reading local files.

```sh
cd tools/html-emulator && npm run serve
```

Then open `http://127.0.0.1:8791/tools/html-emulator/`. The server (`serve.mjs`) turns caching off, so a reload always shows the current files. With a plain server such as `python3 -m http.server`, the browser can keep an old `game-data.json` next to new code and the page fails until a hard reload. The pages need no build step. Pixi, the WebGL renderer, is committed in `vendor/`.

## Using a page

The building is shown in the middle of the page at a fixed size. The panel on the right holds the controls. It is 450 pixels wide and fits a laptop screen without scrolling.

- **Quick actions** at the top of the panel, the controls used most:
  - Stargate: the gate state, **Walk** (the character), **Drive** (a tank), **Train outgoing**, **Train incoming**, the tracks, and **Build**, which plays the construction timeline.
  - Warp Drive: the drive state, **Charge and engage**, **Interrupt charge**, and **Disengage**. Detector power starts at 100%.
  - Growth Facility: the recipe, then the state, where **No recipe** clears the recipe.
  - On every page, icon buttons to zoom out, zoom in, and pause. Pause stops game time and sound. The space bar does the same.
- The page's own sections, such as the Stargate's **Construction**, **Train station**, and **Scene**.
- **View and playback**, shared by all pages:
  - **Zoom:** 100% is the closest zoom in the game, 96 pixels per tile, at the same size as the game window on the same screen. The view scrolls when it is larger than the window. A two-finger pinch on a touch screen or a trackpad also zooms. Each page remembers its zoom. Until a zoom is saved, a small window starts zoomed out so the whole view fits it.
  - **Speed:** scales game time, from 0.1 to 2 times. Sounds follow it, so their pitch changes too.
  - **Volume:** sound is on by default. Browsers start it after the first click or key press on the page. Move the slider to 0 to mute. The level is shared by all pages.

The frame rate shows in the top right corner of the view, as `FPS: 60`. While a page loads, the view shows how many of its files have arrived.

On a phone (a window up to 760 pixels wide), the view fills the screen and the quick actions sit below it. The menu button at the top right opens every other control. Escape closes it.

The Stargate page draws trains, rails, the character, and the tank from the base game's sprites. `sprites/extract.mjs` flattens each object into a single still picture, with lighter shadows than the game's. It also takes the Tesla chain beam from Space Age for the charge arcs (`sprites/tesla-chain.webp`, with the sparks at its two ends in `tesla-start.webp` and `tesla-end.webp`), and copies the arcs' zap sound (`sprites/electric-large-close.ogg`). **Activate** plays the game's sequence: the bank charges with strikes (shortened to 4 s), discharges for 1 s with strikes at their fastest and yellow lamps, then the arcs stop and the kawoosh forms.

The Warp Drive's arcs are the same beam, drawn by the same code (`common/beam.js`). The game draws a lightning bolt with a shader, so the page draws a stand-in in its colours and timing, over the game's own ground streamers (`sprites/lightning-streamers.webp`).

Only the Stargate has a **Night** switch. The Warp Drive and the Growth Facility stand on space platforms, where it is always day. As in the game, game lights such as the Warp Drive's charge flashes therefore do not show there.

### Stargate activation

**Direction** in the **Link** section sets the gate's role. As in the game, the large screen of the control panel at the front left lights from activation until the connection closes: green while sending, red while receiving, and cyan on a two-way connection. Its small screen blinks orange while something is on its way to the gate shown. Its bar shows the charge, from red to green. The page's receiving gate has an empty bank, so its bar stays dark. A receiving gate opens without charging. On a one-way connection the page shows the sending gate while a traveler or train leaves, and the receiving gate while it arrives.

The gate starts humming as it charges. The same loop plays at a fixed volume through discharge, the kawoosh, and the open veil. **Shut down** stops the hum and plays the closing rush. The hiss ends as the veil disappears, followed by a soft echo.

**Activate** plays the complete opening once. The rim lights up and the centre flares as the veil forms. The burst pulls back, rebounds, and settles into the active veil. Press **Activate** to replay it. The **Speed** slider slows the motion for inspection. A track makes the veil's transparency easier to judge.

The [activation demo](http://127.0.0.1:8791/tools/html-emulator/stargate/?activate) uses the five PNG sheets in the mod. The burst plays at 16 pixels per tile. Four shorter sheets bring back the veil as the mist returns through the ring. The [opening guide](../../stargate/docs/kawoosh.md) explains how to render a new version and check it in the game and the emulator.

### Stargate crossings

With the gate open, **Walk** and **Drive** play a splash and one of six whooshes on entry and exit. Select **One track** or **Two tracks** to enable **Train outgoing** and **Train incoming**. Each carriage plays a whoosh over the bubbling of the whole train.

Use **Train speed** to compare slow and fast crossings. Above 30 tiles/s, each whoosh gets quieter to compensate for the overlap. Keep **Speed** at 1× to hear the [game mix](../../stargate/docs/architecture.md#gate-sounds) at its original pitch.

## Principles

- **The game's files.** By default each page loads the PNG sheets the mod ships (`<mod>/graphics/`). It reads the layout from the `.lua` file next to each sheet. For the Stargate opening, several sheets share one layout file, so the page reads the final sizes, offsets, and frame sequences from Factorio's resolved prototypes in `game-data.json`. Sounds come from `<mod>/resources/audio/`.
- **The game's rules, read from the game.** Each page's `game-data.json` holds the constants of the mod's scripts and the values of its resolved prototypes: frame counts, blend modes, glow flags, tints, animation speeds, timings, and sounds. `npm run game-data` regenerates it with Factorio, and the tests fail when it is stale. Draw order and the few values the mod does not define stay in the page code, each with a comment.
- **Game time.** Animations run at 60 ticks a second, and frame timing follows the prototype's `animation_speed`, which the engine multiplies by half the crafting speed for the Growth Facility. The Speed slider scales game time.
- **Night as in the game.** At night the world is multiplied by a lightmap of the ambient colour, the game's lights, and every `draw_as_glow` layer, as Factorio does. Compared with a game screenshot at midnight, the Stargate's colours match to within two levels out of 255.
- **Shared parts.** `common/` holds the page shell, the drawing layer, asset loading, sound, floors, and controls. Each page has a model (`<mod>/model.js`, its state machine, tested in Node) and a view (`<mod>/main.js`).
- **Ground.** `sprites/grass.webp` (Nauvis grass) and `sprites/platform.webp` (space platform floor) are laid out once from the game's terrain, so each building stands on the ground it is built on: the Stargate on grass, and the Warp Drive and Growth Facility on a platform.

## Development options

Add these to a page's address:

| Option | Effect |
| --- | --- |
| `?out=<dir>` | Loads `render.mjs` output from `tools/sprites/out/<dir>/` instead of the mod, to preview renders before exporting. `?out=.` reads `tools/sprites/out/` itself. |
| `?sounds=<dir>` | Plays sounds from `<dir>` (relative to the page), under the mod's file names, to audition new sounds before replacing the mod's files. |
| `?activate` | Stargate only: plays the activation on page load. |
| `?kawoosh` | Stargate only: starts the game's opening at the first ripple, skipping the charge and discharge. |
| `?kawoosh=local` | Stargate only: previews the latest 32-pixel-per-tile render from `tools/sprites/out/` before baking it. `?out=` selects the gate artwork separately. |
| `?capture` | Waits for scripted frames instead of playing, and exposes `showFrame(variant, frame)` for `tools/sprites/gif.mjs --showcase` and the visual tests. Stargate variants take flags, such as `active@night,double`, and the Stargate also exposes `showBurst` for the burst alone. Use `?capture&activate` to inspect the full burst frame by frame. |

`tools/sprites/out/` is a local cache that can lag behind the mod. An old render there once drew the Stargate's veil at twice its size, so check the default mode before judging a render.

## Checking changes

From `tools/html-emulator/`, after `npm install`:

```sh
npm test            # type check, unit tests, and browser tests (smoke, every control, visual references)
npm run game-data   # after changing a mod's scripts or prototypes: regenerate <mod>/game-data.json
npm run references  # after an intended visual change: rewrite tests/reference/
```

See [`ARCHITECTURE.md`](ARCHITECTURE.md#tests) for what each test covers.

## Publishing

`./deploy.sh` publishes the pages to the `gh-pages` branch, which GitHub Pages serves at <http://olekboiko.com/factorio-beyond-the-edge/>. The branch keeps the repository's paths, so the pages read the same files as locally. It holds this folder (without `node_modules/` and `tests/`) and each mod's `graphics/` and `resources/`.

## Publishing

The pages only use relative paths inside the repository, so they work on GitHub Pages when the site is served from the repository root. The emulators are then at `/tools/html-emulator/`.
