# Demo Videos

Sources, scripts, and notes for the mods' YouTube demo videos. Large media (recordings, masters, audio, uploads, screenshots) lives in the git-ignored `../video-demo-output/` next to this folder (`media-posts/video-demo-output/` from the repository root), under the same per-video names; every script here reads and writes there.

| Video | Published | Folder |
| --- | --- | --- |
| Warp Drive (3:28) | <https://www.youtube.com/watch?v=FKd6wIzOH2k> | `warp-drive/` |
| Space Lab (1:42) | <https://www.youtube.com/watch?v=JVCqwXjkNm8> | `spacelab/` |
| Stargate opening (0:31, in progress) | not published | `stargate/` |

Each folder keeps the uploaded subtitles (`*.en.srt`), the YouTube title and description (`youtube-description.txt`), and the thumbnail (`thumbnail.jpg`).

## Tools

- `ffmpeg-full` (Homebrew, `/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg`) for every cut, encode, and mix.
- Kokoro TTS in `~/.cache/narrated-screen-demo/venv` (set up by the `narrated-screen-demo` skill). Both videos use the `af_bella` voice at speed 1.25; shorten a line rather than speed it up, because faster lines sound rushed.
- Factorio from Steam. Starting the Steam build with arguments needs `SteamAppId=427520`, and Steam asks once per launch to allow the custom arguments. Steam restarts the game from another directory, so every path passed to Factorio must be absolute.
- Space Lab only: Xcode command-line tools (`swiftc`) for the two helpers in `spacelab/tools/`, and Screen Recording permission for the terminal or app that runs the scripts.

## Warp Drive: hand-recorded, narrated afterwards

The game was played and recorded by hand with QuickTime (`Demo-recording.mov`, game sound only), then edited and narrated. The recording starts from the author's save `Continents - start recording.zip` (a platform on the Shattered Planet route with a Warp Drive and a circuit-controlled speed cap, plus the third-party mods listed in the Warp Drive README). Saves are not in the repository; to make a similar video, build a comparable platform in your own game first.

1. `narration-draft.txt` is the spoken commentary written before recording. It became the subtitle cues.
2. `./render.sh edit` cuts the recording (drops the first 7 s and slows the run-up to the first jump to 0.6x) into a picture-only and a game-sound-only file.
3. `subtitles.py` holds the cues as `(start, end, text)` in edited-video seconds, anchored to events checked frame by frame, and writes `warp-drive-demo.en.srt`.
4. `voiceover.py af_bella V2-bella` speaks each cue at its start time and mixes the voice over the game sound (`V2-bella.m4a`).
5. `./render.sh youtube` renders the 1440p upload. YouTube gives 1080p uploads only its lower-quality processing, which blurs dialog text, so even 1080p sources are upscaled.
6. `./render.sh thumbnail` rebuilds `thumbnail.jpg` from a frame of the first jump.

## Space Lab: scripted camera, recorded automatically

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

## Stargate: clips filmed in separate takes, joined in sync

The opening sequence follows one train from Nauvis to Vulcanus and back, as a split screen while it passes through the gates. Why it is made this way, and what comes next, is in the [Stargate media strategy](../stargate-media-strategy.md). There is no voice; captions will be added later.

Each clip is filmed in its own take from the author's save `Continents - Gates at night - record2.zip` (override with `SAVE=`), with the director mod in `stargate/director/`. Factorio is deterministic, so every take plays out the same, tick for tick. A clip on Nauvis and a clip on Vulcanus filmed in two takes can therefore run side by side in sync.

At the start of each take the director:

- sends the iron train (73717, 9 carriages) to the Nauvis gate, and later the copper train (73851), timed to come out on Vulcanus while the iron train goes back in;
- removes vehicles standing on the tracks (a tank outside the Vulcanus gate was run over in every take);
- sets daylight on both planets, empties the iron train's fluid wagons, and fills them again one second after it stops at its Vulcanus station (filling up takes over 20 s);
- hides the GUI, mod buttons, alt-mode icons, and chat.

It logs the trip's events (`sent`, `gone`, `arrived`, `stopped`, `loaded`, `back`, `back_gone`, `second_sent`) and every locomotive that goes into either gate. Clips start and stop at these events with an offset (`stargate/director/clips.lua`), and camera shots switch at them.

1. **Plan** (`./record.sh plan`): a headless run that logs the event ticks. Copy them into `ticks` in `clips.lua` after any change that affects the world (the second train's dispatch tick, the fill-up, removed vehicles).
2. **Record** (`./record.sh 1a`, `1b`, `1c`; set `LENGTH=65` for the long ones): runs the game windowed and records the clip to `../video-demo-output/stargate/<clip>.mov`, black outside the clip.
   - **1a:** Nauvis, the train approaches and goes into the gate, then 3 quiet seconds.
   - **1b:** Vulcanus, 3 quiet seconds, the train comes out, loads, and goes back in as the copper train comes out, then the third train.
   - **1c:** the Nauvis gate during the second transfer.
3. **Split screen** (`./split.py`, about 40 s): writes `opening.mp4`. It finds each clip in its recording from the black frames and lays all three on one timeline. A divider at x = D(t), eased over 1 s, slides Vulcanus in from the right as the train nears the gate, collapses Nauvis once the last carriage is through, and slides Nauvis back in for the second transfer. Each panel stays centred on its gate.
4. **Plain cut** (`./cut.py`): joins the clips one after the other instead, as `preview.mp4`.

Finished versions are kept with their recordings in `../video-demo-output/stargate/v1-opening/` (one split screen, with its director and `split.py`) and `v2-opening/` (both split screens).

## Reddit copies

`./reddit.sh` renders both videos for Reddit into `../reddit-post/` (only the generated MP4s are git-ignored): 1920x1080 at 30 fps, about 12 Mbit/s, with the narration and the subtitles burned in. Reddit accepts no subtitle files, re-encodes to at most about 1080p30, and its own scaling and frame-rate conversion are poor, so upscaled or 60 fps uploads gain nothing there. See the [post text, images, and posting notes](../reddit-post/post.md).

## Lessons Learned

- Factorio ignores the cutscene controller on space platforms; the director moves the remote-view camera with `set_controller` every tick instead.
- Remote-view zoom below about 0.3 switches to the map view.
- The hovered-entity panel follows the real mouse pointer even with selection updates off, so a pointer left over the game freezes it on whatever it covers. The director sets `player.selected` itself and the pointer is moved away.
- Full-screen 2560x1440 capture with ffmpeg reached only about 11 fps on this ship; the 1920x1080 window with `screencapture` gives about 57 fps.
- `screencapture` records at about 23 Mbit/s with the hardware encoder, which softens fine detail; the 1440p lanczos upscale still improves the YouTube result.
- `game.take_screenshot` taller than 1080 px renders in tiles that repeat the same picture; take 1920x1080 shots and crop.
- Building windows cover 22-78% of a 1080p frame, so the director frames the chosen building 736 px left of centre, which is also where the fake pointer clicks.
- YouTube drops all chapters if any chapter is shorter than 10 s.
- Separate takes from the same save stay in sync tick for tick, so a departure and an arrival filmed apart can be cut together or shown side by side. Anything the director changes (a vehicle removed, wagons emptied, another train sent) moves later events, so run `./record.sh plan` again after such changes.
- Time clips by logged game events, not by seconds of recording: the game loads at a different speed each time.
- Recording a clip with a black frame on either side lets the edit find it exactly with ffmpeg's `blackdetect`.
- `screencapture` records whatever is on top in its rectangle; the game window must be brought to the front first (`osascript`, System Events), or the recording shows the editor.
- A new take cannot start until the last game has quit, because it locks the write directory.
- A save's FPS counter (`show-fps=both` under `[debug]` in config.ini) shows in recordings; the director's copy of the config sets `show-fps=never`.
- Mod buttons (Helmod, LTN Manager) are in `player.gui.top` and `gui.left`, outside `game_view_settings`; hide their children. LTN delivery messages appear in chat; `player.clear_console()` every tick keeps them off.
- `show_entity_info` (alt mode) draws item icons over the wagons; leave it off for trains.
- Holding the camera on a gate for 3 s before and after a train passes gives the veil's animations time to settle and the viewer time to see where they are; then glide onto the train over 2 s rather than snapping.
- In a split screen, centre each panel on its subject (shift the source by half the divider position) rather than squeezing it. Factorio's top-down view crops well.
- ffmpeg's `drawbox` works out its position once, so a moving divider line must be an overlay (overlay `x` is evaluated every frame). `crop` `x` is also evaluated every frame, but its width is fixed; pad the source so the crop never runs off it. `geq` masks work but are about seven times slower.
