# Warp Drive video

Published: <https://www.youtube.com/watch?v=i347-PD4jQw>. The YouTube title and description (`youtube-description.txt`) and the thumbnails (`thumbnail.jpg`, `thumbnail-small.jpg`, made by `../../tools/mod-thumbnails.py warp`) are in this folder.

The video follows the style of the Stargate and Space Lab videos: no voice, game sound, burned-in captions and highlight rings, 1440p. Aqua marks everything about warp and subspace, orange the rest. It replaces an earlier narrated version, played by hand.

The whole film is one real-time take of Starhopper, from the author's save `Continents - warp drive - video demo.zip`, flying from the Solar System Edge toward the Shattered Planet:

1. Starhopper at the Solar System Edge under the title, then the drive up close.
2. **Engaging warp:** the drive window and its entry requirements, the course set in the hub's schedule, the clearance at 100 km/s, Engage, charging, and the jump filmed wide.
3. In subspace: time to look around. The drive window at Warp-2, the speed limit combinator raised to 250 km/s, Warp-5, then the space map, where the surface list shows the WARP level beside the engine speed.
4. **Back to normal space:** the speed limit lowered to 70 km/s, the warp level falling with engine speed, Disengage, and the asteroids returning.
5. **Tachyon detector science boost:** the drive switched to the detector, the boost started, and its power, tachyon density, signal multipliers, and research bonus.
6. Warp engaged again from a wide shot, and the jump under the credits.

Large media lives in the git-ignored `../../video-demo-output/warp-drive/v2/`. The recordings were deleted in December 2026, so film the video again before running `edit.py`.

## Steps

1. **Scenario** (`director/scenario.lua`): a list of steps. Each waits a number of seconds or for a game condition (speed, clearance, warp), then acts: camera moves, opening windows, setting the speed limit, or asking for real input. Every step logs a mark (`DIRECTOR mark <name> <s>`).
2. **Record** (`./record.sh take`): loads the save with the director mod and films the game window. The director asks for clicks, wheel steps, and drags (`DIRECTOR input ...`), and `record.sh` plays them with `../../tools/input.swift`, so the hub's schedule, the drive's buttons, the mode switch, and the space map are used as a player would. Before filming, the director removes Hopper 3 and Hopper 4 (so the surface list fits), puts the drive in warp mode through Warp Drive's test interface, and holds the ship to 100 km/s, since the save's thrust control overshoots a low speed limit. The window is larger than the film: the remote view's title bar and frame stay outside the filmed 1920x1080 (`HIDE_TOP`, `BORDER`). The marks go to `<take>.marks.txt` with the log's wall-clock time, which the edit uses, since the game can run slightly slower than real time while filming.
3. **Probe** (`SCENE=probe ./record.sh probe`): runs `director/probe.lua` and saves the screenshots it asks for, to measure window positions.
4. **Edit** (`edit.py`, run with the shared Pillow venv): cuts the take from the end of the opening black, upscales to 1440p, and burns in [`overlays.txt`](overlays.txt), timed by marks. It writes `warp-drive-demo-1440p.mp4`; `edit.py take 30 60` writes a fast preview.

The closing titles are in [`credits.txt`](credits.txt).

## Notes

- Click positions are measured at UI scale 1.25 in a plain 1920x1080 window and moved into the film in `scenario.lua`. A different UI scale or window size moves every button.
- The space map opens from the first row of the surface list, centred on Nauvis each time. One wheel step out and one drag frame the route. A wheel step over the surface list zooms the space map when the list has nothing to scroll.
- Values in a signal's text field could not be typed reliably, so the speed limit changes by script while the combinator's window is open.
