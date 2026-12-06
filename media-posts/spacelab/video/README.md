# Space Lab: scripted camera, recorded automatically

Published: <https://www.youtube.com/watch?v=JVCqwXjkNm8>. The uploaded subtitles (`*.en.srt`), YouTube title and description (`youtube-description.txt`), and thumbnail (`thumbnail.jpg`) are in this folder. Large media lives in the git-ignored `../../video-demo-output/spacelab/`; shared tools and lessons are in the [video workflow](../../video-workflow.md).

The camera, building windows, and timing are driven by a temporary helper mod (`director/`), so a take can be repeated exactly. Machines in the save must actually run: the director prefers a building that is crafting with room in its output, and logs `DIRECTOR no working ...` when none qualifies. Fix the save's bottlenecks and record again rather than working around it.

The save is not in the repository. Both `record.sh` and `thumbnail.sh` load the author's `Continents - SpaceLab - Demo.zip` from the Factorio saves folder by default; set `SAVE=/path/to/save.zip` to use another one. To reproduce the video, first build a similar save:

- A space platform with every building and recipe the scenes show: asteroid collectors and crushers (including the Space Lab stone-focused and Shattered Synthesis recipes), cryogenic plants for ammonia extraction and Flurolite condensation, Growth Facilities for biter eggs and Yumako, a biochamber making agricultural science, the four planetary science packs, and labs.
- The platform on surface `platform-8`, or `SURFACE` in `scenes.py` changed to match. The save used here runs the platform `Stargazer` on the route to the Shattered Planet.
- Camera targets in `scenes.py` updated to the new building positions. The director picks the nearest suitable building within 40 tiles of each target, so rough positions are enough.
- Every machine shown running without shortages or full outputs, and the third-party mods from your mod folder that the save needs (`record.sh` copies all installed mods and their settings).

1. **Scenes** (`scenes.py`): one entry per shot with the camera target `(x, y, zoom)` on surface `platform-8`, an optional building window to open (`(entity, recipe)`), and narration lines. Each line is one complete sentence that belongs to its own shot.
2. **Plan** (`plan.py`, Kokoro venv python): speaks every line, lays the shots out on a timeline sized to the speech, and writes `director/scenes.lua` (camera keyframes and window ticks), the voice track, and the subtitles. Run it only before a new recording; it moves the shot timings.
3. **Record** (`./record.sh`): copies your installed mods and `mod-settings.dat` beside the director, runs the game windowed at 1920x1080 with a private copy of your config, moves the mouse pointer off the window, and records the game area with picture and system sound (`screencapture -v -A`) until the scene list ends. Keep the game's sound on and turn on Do Not Disturb.
4. **Master** (`master.py`): finds the director's dark frames at both ends, cuts there, stretches the take to the planned length (the game runs slightly below 60 UPS), and writes a 1440p picture-only master and the game sound as WAV. Run once per recording; it is the only slow step.
5. **Narration** (`voice.py`, Kokoro venv python): fits the narration from `scenes.py` into the recorded shot times and writes the voice track and `spacelab-demo.en.srt`. It speeds a shot's lines up only when they do not fit and reports it.
6. **Mux** (`mux.py`): mixes voice and game sound under the master without re-encoding the picture, in a few seconds. `mux.py pointer` uses the pointer master instead.
7. **Pointer** (`pointer.py`, optional): draws Factorio's own mouse pointer onto a copy of the master, gliding to each building as its window opens. The published video uses this version.
8. **Thumbnail** (`./thumbnail.sh`): takes in-game screenshots with `shots-mod/` and composes `thumbnail.jpg`. `SKIP_SHOTS=1` reuses the last screenshots. With another save, update the surface name and shot positions in `shots-mod/control.lua` and the crop offsets in `thumbnail.sh`.

After a narration change, run `voice.py` then `mux.py pointer`; after a new recording, run `master.py`, `pointer.py`, `voice.py`, then `mux.py pointer`.
