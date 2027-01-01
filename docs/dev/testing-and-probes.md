# Testing, Probes, and Local References

Workflows for running Factorio headlessly, taking automated screenshots, replaying player saves, and inspecting local Factorio installations.

## `tests/factorio.sh`

`tests/factorio.sh` is the single entry point used by test runners and ad-hoc probes to start Factorio. Its command lines stay fixed so the Steam build asks to allow them only once.

- Mods are copied into a fixed cache directory (`~/Library/Caches/bte-factorio`) with its own config and write-data directory. Run one invocation at a time.
- Runtime runs (`./tests/factorio.sh run TICKS MOD...`) load a base save created once, so test mods run `on_init` instead of creating a new map every time. A generated helper mod stops each run after the tick limit (`"non-recoverable error ... Run stop"` at the end of the log is the normal stop).
- Prototype dumps use `./tests/factorio.sh dump ...`.
- `BTE_UI_SCALE=1.25` sets the UI scale of a graphics run, to check windows on a small screen. It writes `ui-scale-mode=manual-pixels` and `custom-ui-scale` to the `[interface]` section of the test's `config.ini`.
- **Small-screen tests:** Factorio can open a taller window at a higher UI scale. On the same 2560×1440 display, 2.1.28 graphics runs opened at 1920×1080 with automatic scale and 2484×1376 at 150%. The Warp Drive runner uses the first display's height from Factorio's video log as an upper bound, falling back to `player.display_resolution.height`. It rounds the scale up in steps of 25% to fit within 850 logical pixels.
- Achievement popups are off in every run (`hide-achievement-popups=true` in the `[other]` section of the test's `config.ini`), because they covered windows in screenshots. The player's own `config.ini` does not change.
- `BTE_VANILLA=1` runs without the built-in Space Age, Quality, and Elevated Rails mods. It writes a `mod-list.json` that switches them off, and loads a base save of its own (`base-vanilla.zip`), made without them.
- `BTE_NO_QUALITY=1` keeps Space Age and Elevated Rails but switches Quality off. It only changes `mod-list.json`; `run` and `graphics` still load the Space Age base save, so use it for `dump`.
- Graphics runs (`./tests/factorio.sh graphics TICKS MOD...`) launch the base save (or a player save copied over it) in a game window so a probe mod can take screenshots with nobody at the keyboard ([`stargate/docs/testing.md`](../../stargate/docs/testing.md#seeing-what-is-drawn)).
- Every argument after the tick count is treated as a mod. A stray ZIP (such as a backup of `base.zip`) fails to load as a mod, and any mod directory must be named after its `info.json` name.

## Screenshots and Steam Build Behavior

- `game.take_screenshot` from `on_tick` captures that tick's rendered frame. Headless runs cannot take screenshots.
- The frame renders at the end of the tick, after every later script change in that tick. A Stargate probe that took a screenshot and then shut the gate down in the same `on_tick` showed the gate already closed (its console companion was destroyed). Change the scene on a later tick than the screenshot.
- **Chat is not in screenshots:** `game.take_screenshot` with `show_gui = true` draws the toolbars and alerts but not the chat (graphics probe, 2.1.28). Capture the window with `screencapture -x -o -l<window id>` instead. End the opening cutscene first, since it hides the chat too: call `player.exit_cutscene()` each tick, as a call at tick 2 alone was too early.
- **Night comparisons:** compare a sprite to the same phase on the same building one loop later. In a graphics probe with two Stargates 16 tiles apart, the day images matched exactly. At night each gate lit the near side of its neighbour. The resulting difference persisted when both gates showed the same active animation.
- When started outside Steam with a window, the Steam build asks Steam to restart it and exits, leaving a second copy running on its own, unless the working directory contains a `steam_appid.txt`. `tests/factorio.sh graphics` writes `steam_appid.txt` automatically.
- Closing the game window manually ends the run with `"Closed during loading"`.
- **Ticks in probes:** `event.tick` and `game.tick` count from the base save's own tick, not from 0. A probe that waited for `event.tick == 900` never fired. Count ticks in `storage` instead. The run also ended after about 700 counted ticks of a requested 960 (Steam build, December 2026), so schedule shots well before the end and check a progress file.
- **The freeplay intro stops graphics runs:** a Stargate graphics probe (2.1.28) ran no `on_tick` after about 670 ticks, although the run lasted all 3,400 requested ticks. With `remote.call("freeplay", "set_skip_intro", true)` and `player.exit_cutscene()` on every tick, it ran to the end. Do both in probes longer than the opening cutscene.
- **Mod directories in graphics runs:** a mod given as a directory must carry its `info.json` name. Passing the repository's `stargate/` failed with `Directory name ... doesn't match the expected bte-stargate`, and left the window open on the error. Pass a ZIP from `FACTORIO_MODS_DIR=<dir> ./make.sh stargate` instead, and stop the leftover process and remove `~/Library/Caches/bte-factorio/lock` after such a failure.
- **Screen pixels on macOS:** Factorio counts points (CSS pixels), not physical pixels. On a 2x display ("looks like 1920 x 1080" on a 3840 x 2160 panel), a graphics probe logged `display_resolution` 1824 x 1002 and `display_scale` 0.75. `CGWindowListCopyWindowInfo` gave the window 1824 by 1030 points, which is the same size plus the title bar. So zoom 1 draws 32 points per tile, and the closest zoom (3) draws 96. The HTML emulators' 100% zoom uses this.
- **Crop cache (`crop-cache.dat`):** Factorio's crop cache in the write-data directory keeps a sprite file's old bounds when the file changes under the same mod version. A re-rendered sheet that grew is drawn cut off at its old size, making the change look missing in game (Stargate station track, screenshots). Delete `crop-cache.dat` with the game closed after re-exporting sprites without a version bump. `tests/factorio.sh graphics` deletes it automatically before each run.

## Filming the Game

Found while filming the Stargate demo (`media-posts/stargate/video/video1/`), checked frame by frame in the recordings:

- **Deterministic takes:** loading the same save with the same director mod plays out tick for tick the same, including other mods (LTN) and trains through Stargate gates. Headless `--benchmark` runs and windowed `--load-game` runs logged the same event ticks, so a headless run can plan a recording.
- **Debug FPS counter:** `show-fps` under `[debug]` in `config.ini` (`both`, `always`, `debug`, `never`) draws the counter in recordings. A second `[debug]` section makes Factorio reject the whole file ("Bad file format; ignoring").
- **GUI left in the picture:** `game_view_settings` hides the game's own GUI, but not mod buttons in `player.gui.top` and `player.gui.left` or chat messages. Set the children invisible and call `player.clear_console()` every tick.
- **Fluid wagons:** `LuaTrain.cargo_wagons` is empty for a train of fluid wagons, and emptying its cargo does nothing. Use `fluid_wagons` with `clear_fluid_inside()` and `insert_fluid()`.
- **Event ticks:** `defines.events.on_tick` `event.tick` counts from the start of the save's game, not from loading it. Count ticks in `storage` to time a script from load.
- **`require` only at load:** calling `require` inside an event handler stops the game ("Require can't be used outside of control.lua parsing"). Require every module at the top of the file.
- **One handler per event:** a second `script.on_event(defines.events.on_tick, ...)` in the same mod replaces the first without any warning. Only the last one runs.
- **Remote view frame:** a `remote` controller draws a "Remote view" title bar and border around the picture, and an opened container shows "Ghost cursor selection" in place of the character's inventory. `show_controller_gui = false` removes the bar. The camera can follow a point with `player.teleport(position)` while it stays in remote view, and opened windows stay open. Building from the cursor in remote view places only ghosts, so a director places entities with `create_entity{..., raise_built = true}`. A script-built electric pole still connects its copper wires by itself.
- **Entity tooltip panel:** the panel for the entity under the mouse came back in a recording after a Stargate cutscene, even with `show_entity_tooltip` off at the start. Set `show_entity_tooltip` and `update_entity_selection` to `false` and call `clear_selected_entity()` on every tick.
- **Overlays in GUI space:** a mod's screen element (a frame with a custom `graphical_set`) placed over another mod's window reported a valid location and `visible = true`, but never showed in a recording. Draw highlights in the video edit instead.
- **Getting out of a car:** after `car.set_driver(nil)`, the character can be left overlapping the car, and `walking_state` then does not move it. Teleport it to `find_non_colliding_position("character", ...)` beside the car first.
- **Research screen pauses probes:** `player.open_technology_gui()` in a single-player `tests/factorio.sh graphics` run paused the game, so no further `on_tick` ran (Factorio 2.1.25, Stargate update probe). Take its screenshot in the same tick, since `game.take_screenshot` renders at the end of the tick, and do it last.
- **Script output is per run:** each `graphics` run starts with an empty `write-data/script-output`, so copy screenshots out before the next run in the same `BTE_FACTORIO_HOME`.
- **Upgrading a released save:** build the old version with `git archive bte-<mod>-v<version>`, run it in a temporary `BTE_FACTORIO_HOME` with a setup mod that calls `game.auto_save`, then copy the autosave to that home's `base.zip` and run the new version. This loaded a real 0.1.2 Stargate save through `on_configuration_changed`.
- **Headless upgrades from tick zero:** If the setup fits in `on_init`, use Factorio's `--create` with the old package and a setup mod in a private mod directory. Use the resulting map as that test home's `base.zip`, then run `tests/factorio.sh run` with the new package and the same setup mod. In a 2.1.25 probe, `--create` saved three paired and unpaired Stargates and a wired condition under 0.1.2. The 0.2.0 run could inspect the original selection on tick 1 and the effect of the first circuit polls afterwards.
- **Saves for the next scene:** `game.auto_save(name)` in a windowed single-player run writes `_autosave-<name>.zip` to the user's saves folder on that tick. One take can therefore leave the starting save for the next scene. The save still holds the director's `storage`, so a director clears `storage` when it finds another clip's name there.
- **Replaying controller changes:** A 2.1.25 Stargate rider probe called `game.auto_save` at three stages of a train crossing. Headless `--benchmark` wrote no saves. `tests/factorio.sh graphics` wrote all three under `$BTE_FACTORIO_HOME/write-data/saves`. A headless replay of the first graphics save retained a connected `LuaPlayer` in the cutscene and reproduced the controller events on skip. A fresh graphics run on the standard base save needed `player.create_character()` when the player had no character. The [rider test](../../stargate/docs/testing.md#train-rider-controller-test) runs each snapshot as `base.zip` in a temporary `BTE_FACTORIO_HOME` so the shared cache stays intact.
- **Debugging graphics fixtures:** A 2.1.28 Steam graphics run of the Stargate cut test crashed in `AppManagerStates.cpp` during map loading. Moving the fixture from `on_init` to the first `on_tick` exposed a Lua error: the test looked up surfaces belonging to cases it had skipped. Building the list from the cases actually created let both the base game and Space Age save and replay the crossing. The crash log alone did not identify the cause.
- **Remote view without radar:** remote view, including the locomotive window following a train, draws the map instead of the game in chunks no radar sees. `LuaForce.is_chunk_visible` finds them in a headless run. A powered radar placed by script made them visible within 15 s. On Fulgora, lightning destroys it unless `destructible = false`.
- **Cutting screen recordings:** macOS screen recordings have a variable frame rate, so a frame's number does not give its time. Cutting by frame number made a 6.5-minute edit 14 s too long, and rounding cut times to a 59.94 fps grid moved a cut one frame past a gate's surface switch. Cut by the measured timestamps (scene detection gives them), with `-ss` before `-i` and `-t`, and let the `fps` filter make the output constant. A gate jump's surface switch is a hard change inside the take (scene score above 0.1), and two takes of the same jump match from that frame on.
- **Text in video:** the ffmpeg installed on this Mac has no `drawtext` or `subtitles` filter ("No such filter: 'drawtext'"; `ffmpeg -filters` lists neither). Burn text in as transparent PNGs drawn with Pillow and placed with `overlay=eval=frame`, whose `x` and `y` expressions animate per frame. A looped PNG input (`-loop 1 -t <s>`) shifted with `setpts=PTS-STARTPTS+<start>/TB` and faded with `fade=...:alpha=1` gives timed captions. Factorio's own fonts are in `data/core/fonts` (Titillium Web).
- **Hardware encoding on Apple Silicon:** `prores_videotoolbox` failed on this Mac ("Cannot create compression session: -12908"); `h264_videotoolbox -b:v 80M` works and is fast enough for an intermediate. `atempo` speeds up sound without changing its pitch.
- **Walking in a straight line:** steering a character each tick towards a point on a slant switches between two of the eight walking directions, and the character and camera visibly shake. Walk fixed legs in one direction each, then teleport the last fraction of a tile.
- **Sounds from other mods:** `player.mute_alert` silences alerts, but a mod's `player.print` still plays the print sound, even when `clear_console()` removes the text. Another mod's settings cannot be changed by script ("Settings can only be changed by the owning player or the mod that made the setting"); switch them off in the save.
- **Scripted runs behind a fixed camera:** with the player in remote view, `walking_state` still moves the character left behind, and it can walk through a Stargate. The same run filmed from three cameras kept the character on the same ticks until biters touched it, but the fights differed slightly (10 to 12 biters killed by the same burst), so cut between such takes at moments without a close view of the fight. Seen in headless runs and recordings of the biter trailer clip.
- **Lead time for a recording:** when the save's own circuits set the timing, run the first ticks at `game.speed = 0.15`. The recording then starts in time, and the tick count to every event stays the same.
- **Starting the Steam build without its prompt:** `record.sh` started from a directory with a `steam_appid.txt` (427520), as `tests/factorio.sh graphics` does, showed no custom-arguments prompt in four takes.
- **Holding a train at a red signal:** a cargo wagon created on the far gate's arrival track keeps a Stargate entry signal red, so an automatic train waits there as it normally would. Destroying the wagon turns the signal green.

Found while filming the Warp Drive demo (`media-posts/warp-drive/video/`), checked in graphics probes (`record.sh probe` screenshots) and the takes:

- **Surface list in remote view:** with every `game_view_settings` field left on, remote view shows the "Surfaces" list (planets and platforms) on the left. Hiding `show_controller_gui` removes it, with the whole remote view frame. Hiding the minimap, research info, side menu, alerts, quickbar, shortcut bar, toolbar, hotkey hints, entity tooltip, pins, map view options, and crafting queue leaves just the list, the "Remote view" bar, and the platform panel at the top right.
- **Space map:** no API opens it, and M or Tab in a platform's remote view returns to the player's own map. The list's first row, "Space map", opens it (scroll the list to the top first). It opens centered on Nauvis each time, and its view is not kept between openings. Mouse wheel zoom keeps the point under the pointer fixed, and a left-button drag pans. In the space map the list ends with "+ Add space platform", and a click there opens a dialog that then catches keyboard input. Calling `set_controller{type = remote, ...}` leaves the space map.
- **Real input:** the game takes mouse and keyboard events posted with `CGEvent` (`media-posts/tools/input.swift`) like a player's. That needs the Accessibility permission. Hover tooltips stay up until the pointer moves away. `screencapture -C` draws the pointer in the recording.
- **`player.opened` and screenshots:** setting `player.opened = entity` works for a constant combinator and for Warp Drive's own window. Its window reflects a script change to its signals (`set_slot`) while it is open. A screenshot taken from a log line lands a few frames late, so a probe that closes a window in the same step photographs it closed.
- **Clicking entities in remote view:** with `game_view_settings.update_entity_selection` off, a real click on an entity opens nothing. Turn it on, move the pointer over the entity, click, then turn it off and call `player.clear_selected_entity()`, or the selection brackets stay on the last entity. Real input can lag the game by a second, so check `player.opened` afterwards and open the window by script if the click missed.
- **Wheel over the surface list:** when the list has no scroll bar, a wheel step over it zooms the space map behind it instead.
- **Removing platforms for good:** `LuaSpacePlatform.destroy()` leaves an Undo button in the surface list. `platform.hub.die()` removes the platform with no Undo.
- **Holding a speed:** `LuaSpacePlatform.speed` is writable (tiles per tick). The demo save's thrust circuit overshoots a 55 km/s limit by over 100 km/s, so the director clamps the speed each tick. Clamping during a warp jump stopped the jump, so release it at Engage.
- **Game time against wall time:** while filming at 1920x1080 with `screencapture`, the game ran about 2% slower than real time, so marks in game seconds drifted about 6 s behind the recording over 5 minutes. The log's wall-clock prefix on each `log()` line keeps marks in step with the recording.
- **Text fields:** a click in a signal value field puts the cursor at the click, so backspaces do not clear it, and Cmd+A did not select it. Set such values by script.

## Testing with another mod's settings and commands

Found while testing Stargate with Winter is Coming (`stargate/tests/run-winter-tests.sh`):

- **Settings:** a script cannot change another mod's settings, but a test mod that loads after it can change `default_value` in `settings-updates.lua`. A fresh test home then uses the new default.
- **Commands:** a script cannot run a console command of another mod. The runner unpacks a copy of the mod and adds a remote interface to its `control.lua` that calls the command's handler.
- **`player.exit_cutscene()`** raises an error if no cutscene runs. Check `player.controller_type` first.

## Controlling a Running Game

Found with probe mods on 2.1.28 (Steam build, macOS) while building the [live director](../../media-posts/tools/live/README.md):

- **UDP into the game:** with `--enable-lua-udp=<port>`, a mod that calls `helpers.recv_udp()` every tick gets packets as `on_udp_packet_received`. It works with `--load-game` and `--benchmark-graphics`, with a round trip of about 35 ms, and 50 packets sent at once all arrived. In a headless `--benchmark` run `helpers.send_udp` works, but nothing is received.
- **Packet size:** a packet of 4,000 bytes arrived in the game and one of 8,000 did not. The game sent 9,000 bytes, but not 12,000.
- **`tick_paused` stops `on_tick`:** a mod that receives commands in `on_tick` cannot be told to resume. `game.speed = 0.02` (about 1.2 ticks a second) is close to a pause and still receives.
- **RCON needs a dedicated server:** `--rcon-bind` opened its port with `--start-server`, but not with `--load-game`, `--host`, or `--benchmark`. On a server, commands also run while `tick_paused` is true, `ticks_to_run` steps an exact number of ticks, and a command of 20,000 bytes arrived.
- **Spectators ignore remote view:** after `set_controller{type = defines.controllers.spectator}`, `set_controller{type = remote, ...}` did nothing and raised no error. `player.teleport` moved the view. Remote view works from the `god` controller. Read `player.surface` and `controller_type` back instead of trusting the call.
- **Remote view hides the character's vehicle:** with the character in a locomotive and the player in remote view, `player.vehicle` was nil and `player.driving` false (headless probe). `LuaEntity.get_driver` and `set_driver` of the vehicle work.
- **A dead player stops a windowed test:** after the character died in single player, the game stayed on the death screen and `on_tick` stopped. The same run without a window went on, but remote view then failed with "the player's controller does not allow remote view".
- **The camera's surface changes the game:** headless runs of one save with remote view on five planets, compared at four points over 6,000 ticks, differed in logistic robots after 600 to 1,500 ticks, and later in units and trains. Only Nauvis and Vulcanus matched. The cause is not known: the character was on Fulgora, and the spectator and `god` controllers gave differences too. Cameras at two places on Nauvis matched over 6,000 ticks. For a split screen of two planets, keep takes short, and compare their logs before joining them.
- **`screencapture -v` needs a fixed length:** it wrote its movie only when the time given with `-V` was up. After SIGINT it ended without a file, and a key on its standard input did nothing (macOS, tested on 6 s recordings). Give it a length that covers the take, and wait for it.
- **`screencapture` with the lid closed:** it recorded with an external display connected. Without one, `screencapture -v` hung, and only a still screenshot (`-x`) returned.
- **Train window in a video:** `player.opened = locomotive` opens the train's window at the left edge, also while the camera is in remote view. Stops that are not on the train's surface are red (graphics screenshot).
- **Radar signals between planets:** since 2.1, a radar can share circuit signals with other planets. `LuaRadarControlBehavior.mode` is then `defines.control_behavior.radar.mode.universe`. `LuaEntity.get_signals` on such radars returned the same signals on five planets in the same tick (headless probe).
- **Breaking something on purpose near roboports:** bots rebuilt a destroyed substation within 50 ticks (headless replay of a player save). `force.create_ghost_on_entity_death = false` prevents this. A ghost placed later with `create_entity` needs the `quality` of the original: a normal substation's ghost had no cable to a big pole 24 tiles away, and an epic one did.
- **Filming a Spidertron:** a script cannot write its speed. A target that is moved a little every few ticks makes it speed up and brake all the time. One `autopilot_destination` for each straight leg gives an even walk. A `movement-bonus-equipment` with a negative `movement_bonus` slows it down: without exoskeletons and with a bonus of -0.5, it walked about 0.11 tiles a tick (headless replay of a player save). The live director has such an item, `bte-video-brake`.
- **Text on the map:** `game.take_screenshot` always draws the world, never the map, so pictures of the map need `screencapture`. `rendering.draw_line` with `render_mode = "chart"` works for routes. Text drawn that way at scale 2 was too small to read in a 1080p video, as are the names of the train stops. Add names in the edit.
- **Which way to use:** the live director for a game with a window, `tests/factorio.sh` with a test mod for repeatable tests, and RCON on a dedicated server if a test has to pause and step without a window.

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

## LuaLS and Factorio types

The Factorio test runners start with [Lua static type checking](lua-static-checking.md). The generated types come from the installed game's API documentation. Run `./tests/run-all-tests.sh` to check Lua once before the game and browser suites.

## Local Factorio and Mod References

- **Factorio data:** `/Applications/factorio.app/Contents/data`, or the Steam app under `~/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data`.
- **Factorio API docs:** `/Applications/factorio.app/Contents/doc-html`, matching the installed version. `doc-html/runtime-api.json` and `doc-html/prototype-api.json` provide the same documentation in searchable JSON form. Online: <https://lua-api.factorio.com/latest/>.
- **Vanilla prototype source:** `/Applications/factorio.app/Contents/data` locally, or <https://github.com/wube/factorio-data>. GUI styles live in `data/core/prototypes/style.lua` and utility sprites in `utility-sprites.lua`.
- **Space Exploration (design reference only):** Never add it as a runtime dependency. Local source root: `~/work/other/factorio-space-exploration`. The SE Growth Facility prototype is `space-exploration_0.7.57/prototypes/phase-1/entity/growth-facility.lua`, with related graphics under `space-exploration-graphics-3_0.7.3/graphics/entity/growth-facility/` and `space-exploration-graphics_0.7.6/graphics/icons/` and `graphics/technology/`.
- **Mature mods as design evidence:** Use them as evidence, not templates. Krastorio 2 supports a small composition root and paired feature and GUI modules. Space Exploration's custom dispatcher, globals, and migration framework are not justified at these mods' scale.
