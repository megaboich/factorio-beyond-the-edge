# Mod emulators

Browser pages that show each mod's building as the game draws it, with the game's sprites and sounds. They are for quick feedback on visuals, sounds, and effects without starting Factorio.

| Page | Shows |
| --- | --- |
| [`stargate/`](stargate/index.html) | Construction stages, opening and closing, the open veil, a walk through, a train passing, freezing, and the ruin. |
| [`warp-drive/`](warp-drive/index.html) | The drive's states, the warp field effects, and its sounds. |
| [`spacelab/`](spacelab/index.html) | The Growth Facility with each specimen, idle and working. No sound, because it only uses vanilla sounds. |

## Running locally

The pages read the mod's files from the repository, so they need a web server rooted at the repository. Opening the HTML file directly does not work, because browsers block reading local files.

```sh
python3 -m http.server 8791 --bind 127.0.0.1
```

Then open `http://127.0.0.1:8791/tools/html-emulator/`.

## Principles

- **The game's files, unchanged.** By default each page loads the same PNG sheets the mod ships (`<mod>/graphics/`) and reads each sheet's size, offset, and frame layout from the `.lua` file next to it, as the prototypes do with `util.sprite_load`. Sounds come from `<mod>/resources/audio/`. Nothing is copied, so a page always matches the last export.
- **The game's rules, copied.** What the files do not hold is copied from the prototypes and scripts by hand: draw order, blend modes, frame counts, animation speeds, tints, state timings, and when each sound plays. Each copied value names its source in a comment. When a prototype or script changes, the page needs the same change.
- **Game time.** Animations run at 60 ticks a second, and frame timing follows the prototype's `animation_speed`. The Speed slider scales game time.
- **One shared helper.** `common/emulator.js` loads sheets, plays sounds, and draws the ground. Each page is a single HTML file with its own state machine.
- **Ground.** `common/ground.webp` (Nauvis grass) and `common/platform.webp` (space platform floor) are cropped, half-size copies of the game's terrain, so each building stands on the ground it is built on: the Stargate on grass, and the Warp Drive and Growth Facility on a platform.

## Development options

Add these to a page's address:

| Option | Effect |
| --- | --- |
| `?out=<dir>` | Loads `render.mjs` output from `tools/sprites/out/<dir>/` instead of the mod, to preview renders before exporting. `?out=.` reads `tools/sprites/out/` itself. |
| `?sounds=<dir>` | Plays sounds from `<dir>` (relative to the page), under the mod's file names, to audition new sounds before replacing the mod's files. |
| `?capture` | Stargate only: exposes `showFrame` for `tools/sprites/gif.mjs --showcase`. |

`tools/sprites/out/` is a local cache that can lag behind the mod. An old render there once drew the Stargate's veil at twice its size, so check the default mode before judging a render.

## Publishing

The pages only use relative paths inside the repository, so they work on GitHub Pages when the site is served from the repository root. The emulators are then at `/tools/html-emulator/`.
