# Testing, Probes, and Local References

Workflows for running Factorio headlessly, taking automated screenshots, replaying player saves, and inspecting local Factorio installations.

## `tests/factorio.sh`

`tests/factorio.sh` is the single entry point used by test runners and ad-hoc probes to start Factorio. Its command lines stay fixed so the Steam build asks to allow them only once.

- Mods are copied into a fixed cache directory (`~/Library/Caches/bte-factorio`) with its own config and write-data directory. Run one invocation at a time.
- Runtime runs (`./tests/factorio.sh run TICKS MOD...`) load a base save created once, so test mods run `on_init` instead of creating a new map every time. A generated helper mod stops each run after the tick limit (`"non-recoverable error ... Run stop"` at the end of the log is the normal stop).
- Prototype dumps use `./tests/factorio.sh dump ...`.
- `BTE_VANILLA=1` runs without the built-in Space Age, Quality, and Elevated Rails mods. It writes a `mod-list.json` that switches them off, and loads a base save of its own (`base-vanilla.zip`), made without them.
- Graphics runs (`./tests/factorio.sh graphics TICKS MOD...`) launch the base save (or a player save copied over it) in a game window so a probe mod can take screenshots with nobody at the keyboard ([`stargate/docs/testing.md`](../../stargate/docs/testing.md#seeing-what-is-drawn)).
- Every argument after the tick count is treated as a mod. A stray ZIP (such as a backup of `base.zip`) fails to load as a mod, and any mod directory must be named after its `info.json` name.

## Screenshots and Steam Build Behaviour

- `game.take_screenshot` from `on_tick` captures that tick's rendered frame. Headless runs cannot take screenshots.
- When started outside Steam with a window, the Steam build asks Steam to restart it and exits, leaving a second copy running on its own, unless the working directory contains a `steam_appid.txt`. `tests/factorio.sh graphics` writes `steam_appid.txt` automatically.
- Closing the game window manually ends the run with `"Closed during loading"`.
- **Crop cache (`crop-cache.dat`):** Factorio's crop cache in the write-data directory keeps a sprite file's old bounds when the file changes under the same mod version. A re-rendered sheet that grew is drawn cut off at its old size, making the change look missing in game (Stargate station track, screenshots). Delete `crop-cache.dat` with the game closed after re-exporting sprites without a version bump. `tests/factorio.sh graphics` deletes it automatically before each run.

## Filming the Game

Found while filming the Stargate demo (`media-posts/video-demo/stargate/`), checked frame by frame in the recordings:

- **Deterministic takes:** loading the same save with the same director mod plays out tick for tick the same, including other mods (LTN) and trains through Stargate gates. Headless `--benchmark` runs and windowed `--load-game` runs logged the same event ticks, so a headless run can plan a recording.
- **Debug FPS counter:** `show-fps` under `[debug]` in `config.ini` (`both`, `always`, `debug`, `never`) draws the counter in recordings. A second `[debug]` section makes Factorio reject the whole file ("Bad file format; ignoring").
- **GUI left in the picture:** `game_view_settings` hides the game's own GUI, but not mod buttons in `player.gui.top` and `player.gui.left` or chat messages. Set the children invisible and call `player.clear_console()` every tick.
- **Fluid wagons:** `LuaTrain.cargo_wagons` is empty for a train of fluid wagons, and emptying its cargo does nothing. Use `fluid_wagons` with `clear_fluid_inside()` and `insert_fluid()`.
- **Event ticks:** `defines.events.on_tick` `event.tick` counts from the start of the save's game, not from loading it. Count ticks in `storage` to time a script from load.

## Without `/Applications/factorio.app` (Steam-Only macOS)

When only the Steam build is installed, export:

```sh
export FACTORIO_BIN="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio"
export FACTORIO_DATA="$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data"
```

Use `FACTORIO_BIN` for every test runner and `FACTORIO_DATA` for `node render.mjs` and `tools/readme-icons.py`. `tools/readme-icons.py` rewrites some unchanged icons with different bytes; restore those with `git checkout` rather than committing them.

## Replaying a Player Save

1. Copy `~/Library/Caches/bte-factorio/base.zip` to a backup path outside the mod arguments.
2. Copy the player's save over `~/Library/Caches/bte-factorio/base.zip`.
3. Run `./tests/factorio.sh run TICKS` (or `graphics TICKS`) with the player's mod ZIPs, `mod-settings.dat`, and a probe mod directory (named after its `info.json` name) that logs or screenshots what is needed.
4. Restore the original `base.zip` afterwards, or every later test run will start from the player's save.

## Local Factorio and Mod References

- **Factorio data:** `/Applications/factorio.app/Contents/data`, or the Steam app under `~/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data`.
- **Factorio API docs:** `/Applications/factorio.app/Contents/doc-html`, matching the installed version. `doc-html/runtime-api.json` and `doc-html/prototype-api.json` provide the same documentation in searchable JSON form. Online: <https://lua-api.factorio.com/latest/>.
- **Vanilla prototype source:** `/Applications/factorio.app/Contents/data` locally, or <https://github.com/wube/factorio-data>. GUI styles live in `data/core/prototypes/style.lua` and utility sprites in `utility-sprites.lua`.
- **Space Exploration (design reference only):** Never add it as a runtime dependency. Local source root: `~/work/other/factorio-space-exploration`. The SE Growth Facility prototype is `space-exploration_0.7.57/prototypes/phase-1/entity/growth-facility.lua`, with related graphics under `space-exploration-graphics-3_0.7.3/graphics/entity/growth-facility/` and `space-exploration-graphics_0.7.6/graphics/icons/` and `graphics/technology/`.
- **Mature mods as design evidence:** Use them as evidence, not templates. Krastorio 2 supports a small composition root and paired feature and GUI modules. Space Exploration's custom dispatcher, globals, and migration framework are not justified at these mods' scale.
