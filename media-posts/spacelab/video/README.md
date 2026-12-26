# Space Lab video, version 3: isolated demo scenes

Published: <https://www.youtube.com/watch?v=uR_VQmMyfWI> (2:54). The YouTube title and description (`youtube-description.txt`) and thumbnail (`thumbnail.jpg`) are in this folder.

The third Space Lab video. It keeps version 2's style (no voice, game sound, burned-in captions, recipe cards, 1440p), but changes the format. Version 2 opened on Stargazer, a large and busy ship, where viewers had to guess what each part does. Version 3 explains the mod first, on small isolated scenes, and only then shows the real ship:

1. The Growth Facility up close, under the title.
2. One Growth Facility hatching biter eggs. Infinity chests and pipes feed it, and a full belt carries the eggs away. Then three more facilities side by side show its other recipes: pentapod eggs, Yumako, and Jellynut.
3. Shattered Synthesis: a belt of red Promethium chunks feeds one crusher. Filter inserters sort its products onto three full belts: tungsten, stone, and the rare minerals (holmium, Flurolite, uranium). Then six crushers show Stone-Focused and Flurolite-Focused crushing of the three common chunks on one screen.
4. Flurolite condensation in one cryogenic plant, then Fluorine-Focused condensation and Ammonia Extraction side by side.
5. Short glances at Stargazer: red asteroid processing, the Growth Facilities, Flurolite processing, and the labs.

The camera holds still on each scene. It moves or zooms only in single smooth moves, never in a slow drift.

Large media lives in the git-ignored `../../video-demo-output/spacelab/v3/`. The recordings were deleted in December 2026, so film the video again before running `edit.py`.

## Steps

1. **Scenes** (`director/build.lua`): on the first tick, the director creates a new paused platform, "Space Lab demo", orbiting Nauvis, and builds each scene on its own island of foundation. Infinity chests and pipes supply the inputs; electric energy interfaces power the substations. Output belts start full, and their end inserter runs only while the machine's output inserter waits with an item. So each belt stays full and moves one step whenever something is made. The game then runs at 8× speed for 60 game seconds, so every machine is working when filming starts.
2. **Shots** (`director/shots.lua`): one entry per shot, with its surface (`demo` or Stargazer's `platform-8`), a held camera, and optional single moves between two seconds of the shot. Recipe cards sit at the top of the frame, so each scene sits centred a little low.
3. **Record** (`./record.sh take`): one take of the whole video from `Continents - SpaceLab - Demo.zip` (override with `SAVE=`), with black between shots. `./record.sh plan` runs headless and logs the plumbing and each demo machine's status (set `PLAN_TICKS=3700` to reach the end of the warm-up).
4. **Edit** (`edit.py`, run with a Pillow venv): finds the shots between the black frames, joins them with 0.4 s cross-fades, upscales to 1440p, and burns in [`overlays.txt`](overlays.txt). It writes `spacelab-demo-1440p.mp4` (all text is burned in, so there is no subtitle file); `edit.py take 30 60` writes a fast preview of 30 to 60 s.

The YouTube title, description, and chapters are in [`youtube-description.txt`](youtube-description.txt); the closing titles in [`credits.txt`](credits.txt).

## Notes

- Factorio 2.1 moved fluid box access onto `LuaEntity` (`fluids_count`, `get_fluid_filter`, `get_fluid_box_pipe_connections`); there is no `entity.fluidbox`.
- A Cryogenic Plant lists several pipe connections for each fluid in use. The director pipes the westmost one and decides input or output from the connection's `flow_direction`.
- An inserter's direction points at its pickup side: one that drops east faces west.
- Disabling the end inserters with `disabled_by_script` shows no alt-mode icon. An empty whitelist filter, tried first, shows a red "no" sign on every inserter.
- The platform panel in the top right cannot be hidden in game. On the demo scenes, the edit cuts it away with a centred 90% crop (top 108 px); Stargazer's shots keep it, since its route and speed belong to the ship.
- Each demo scene has its own paused platform over a different planet, with clouds off (Aquilo's clouds made the deck look see-through). Power comes from one invisible pole and energy interface per scene (`director/data.lua`).
- Tiles set in a chunk that is not generated yet turn back into empty space when it generates. The director generates each scene's chunks before laying its foundation.
- `ONLY="cond cryo2" ./record.sh test` films just those shots.
