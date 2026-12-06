# Demo Videos

Sources, scripts, and notes for the mods' YouTube demo videos. Large media (recordings, masters, audio, uploads, screenshots) lives in the git-ignored `../video-demo-output/` next to this folder (`media-posts/video-demo-output/` from the repository root), under the same per-video names; every script here reads and writes there.

| Video | Published | Folder |
| --- | --- | --- |
| Warp Drive (3:28) | <https://www.youtube.com/watch?v=FKd6wIzOH2k> | `warp-drive/` |
| Space Lab (1:42) | <https://www.youtube.com/watch?v=JVCqwXjkNm8> | `spacelab/` |
| Stargate (4:39) | <https://www.youtube.com/watch?v=GeVcboYy4k0> | `stargate/` |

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

### Clips 2 and 3: scripted scenes from a save chain

Clips with a `scene` in `clips.lua` play a list of steps instead of the train trip (`build.lua`, `journey.lua`). Each step waits for its own condition, such as the character reaching a point or a gate opening, so no ticks are planned by hand. Each step logs `DIRECTOR event <name> <tick>`, and the recording is cut from those. `PLAN_CLIP=<clip> ./record.sh plan` runs a scene headless; `PLAN_CLIP=survey` logs a save's gates, their partners, nearby vehicles, and trains.

The camera keeps one zoom (1.1). There is no in-game highlight; points of interest are marked in the video edit, timed by the events. The quickbar and controller GUI are hidden, but windows the player opens still show.

**Clip 2, building a gate** (`SAVE=".../Continents-gates-video-build.zip" LENGTH=80 ./record.sh 2`, kept in `v1-build/`, `build.mp4` 72.7 s). The director switches off the other Nauvis gates (the base supplies about 905 MW, and an open gate needs 1 GW), gives the character a rare big electric pole, and plays the 60 s assembly at 3× speed. It writes the save `_autosave-stargate-video-3-start.zip` the moment the character stands 5 tiles south of the open gate; copied as `Continents-gates-video-3-start.zip`, it starts clip 3.

| Time (s) | Event | What is seen |
| --- | --- | --- |
| 0 | | The character by the roboport and buffer chest. |
| 4.0 | `placed` | The character walks up, right of the roboport, and places the kit outside the base's power. |
| 5.0 | `inventory` | The site's window: empty filtered slots. |
| 6.0 | `requested` | Material requests appear in the slots; robots deliver from the buffer chest. |
| 10.4 | `assembling` | The site is full; assembly at 3× speed. |
| 30.5 | `finished` | The gate stands, dark. |
| 33.4 to 38.4 | `unpowered` | The gate window: "Charging", 0 %, no power. |
| 40.1 | `powered` | The rare big pole placed left of the gate, wired to the rail line's pole. |
| 40 to 53 | `charged` | Charge arcs, discharge, and the veil opens. |
| 55.2 | `settings` | The gate window opens. |
| 56.7 to 58.3 | `highlight` | Partner list on "None: random destination". Overlay: x 846 to 1106, y 740 to 768. |
| 58.3 to 62.3 | `paired` | It shows Gleba gate 2. |
| 62.3 to 65.9 | `closed`, `saved` | The character walks to 5 tiles south of the ring, in line with its middle. |
| 65.9 | `jumped` | Straight north into the gate; the cutscene. |
| 69.7 to 72.7 | `arrived`, `end` | Out on Gleba. |

**Clip 3, by car and Spidertron** (`SAVE=".../Continents-gates-video-3-start.zip" LENGTH=50 ./record.sh 3`, kept in `v3-journey/`, `journey.mp4` 38.4 s; earlier versions are in `v1-journey/` (train released on a timer) and `v2-journey/` (the Spidertron covering the signal)). The director switches the Nauvis-Fulgora gate back on (it stayed open from the previous take's charge). Train 76371 waits south of it at the gate's red entry signal, because the director parks a cargo wagon on the Fulgora gate's arrival track (x = 209, y = -302). The Spidertron stops back and to the right of the entry signal, so the signal stays in view, and the camera zooms back in to 1.1 for a caption. Then the director removes the wagon, the signal turns green, and the Spidertron walks in 75 ticks later, just as the locomotive reaches the ring. The zoom eases from 1.1 to 0.75 once the character boards the Spidertron, to show the whole train. The panel for the entity under the mouse is switched off on every tick, because a cutscene can bring it back. The car's route on Gleba hits no trees (logged).

| Time (s) | Event | What is seen |
| --- | --- | --- |
| 1.2 | `jumped` | The character walks into Nauvis gate 1. |
| 5.0 | `gleba` | Out of Gleba gate 2. |
| 9.5 | `in_car` | The character gets into the car parked nearby. |
| 9.5 to 13.5 | `car_jumped` | A tight turn to the south of the gate, then straight north into its middle. |
| 17.2 to 21.0 | `nauvis`, `parked`, `out_of_car` | The car comes out of Nauvis gate 1, drives towards the Spidertron, and the character gets out. |
| 22.7 | `in_spider` | The character boards the Spidertron; the camera zooms out. |
| 25.6 to 29.6 | `waiting` | The Spidertron stops near the train; the camera zooms in on the red signal. Caption: the train waits for the tracks beyond the far gate to clear. |
| 29.6 | `green` | The signal turns green and the train sets off. |
| 31.5 to 31.7 | `spider_jumped` | The Spidertron and the locomotive go into the gate together. |
| 35.2 to 38.2 | `fulgora`, `end` | Both come out on Fulgora. |

**Clip 4, by train to Aquilo** (`SAVE=".../Continents-gates-video-4-start.zip" LENGTH=36 ./record.sh 4`, kept in `v2-ride/`, `ride.mp4` 30.9 s; `v1-ride/` is an earlier version at midday). It continues clip 3: the save starts with the character in the Spidertron in front of the Nauvis-Fulgora gate. The director holds the yellow train 77866 at its Fulgora stop in manual mode until the character is aboard its middle wagon, then sends it to its schedule's record 4, the Fulgora -> Aquilo gate. The zoom eases from 1.1 to 0.75 on boarding, to show the whole train. The save's own time of day is kept, so night falls during the ride across Fulgora and the gate glows in the dark. Played by `ride.lua`.

| Time (s) | Event | What is seen |
| --- | --- | --- |
| 0.5 to 0.6 | `spider_off`, `jumped` | The Spidertron walks into the Nauvis-Fulgora gate. |
| 4.4 | `fulgora` | It comes out on Fulgora. |
| 5.4 to 8.4 | `to_train`, `at_train` | It walks to the yellow train waiting at its stop and stops beside the middle wagon. |
| 8.9 to 9.7 | `out`, `boarded` | The character gets out and boards the middle wagon; the camera zooms out. |
| 10.7 | `train_off` | The train sets off across Fulgora. |
| 27.8 | `aquilo_jump`, `aquilo` | The train goes through the Fulgora -> Aquilo gate and comes out on Aquilo. |
| 30.8 | `end` | End of the chapter. |

**Clip 5, an LTN delivery** (`SAVE=".../Continents-gates-video-5-start.zip" LENGTH=218 ./record.sh 5`, kept in `v1-ltn/`, `ltn.mp4` 204.6 s, uncut: the edit speeds up loading, unloading, and long drives). The save starts in the train from clip 4. LTN's console messages are switched off in the save's mod settings, because each one plays a sound (a script cannot change another mod's settings). The director mutes the player's alerts, places an indestructible radar and big pole on Fulgora at (228.5, -176.5), because remote view shows the map where no radar sees, and switches the requester off again once the train is dispatched, so LTN does not keep asking. Played by `ltn.lua`; `PLAN_TICKS=12500` lets a headless plan run to the end.

| Time (s) | Event | What is seen |
| --- | --- | --- |
| 0 to 10.5 | `arrived` | The train comes out on Aquilo and stops (zoom 0.75). |
| 11.3 to 12.2 | `out`, `at_combinator` | The character gets out and walks to the LTN combinator of the stone request stop (zoom 1.1). |
| 12.2 to 16.1 | | Caption pause. |
| 16.1 | `opened` | The LTN Combinator window opens. |
| 18.1 | `requester` | "Requester" is ticked. |
| 18.4 | `dispatched` | LTN dispatches a train from the Nauvis depot. |
| 20.4 | `follow` | The locomotive window: the schedule on the left, the train in remote view (zoom 0.75). |
| 20 to 202 | | Nauvis depot, stone loaded on Vulcanus, back through Nauvis and Fulgora, unloaded on Aquilo, then back to the Nauvis depot. |
| 202.4 to 204.4 | `depot`, `end` | The train waits at the depot; its lamp is green. |

**Clip 6, the end** (`SAVE=".../Continents-gates-video-6-start.zip" LENGTH=38 ./record.sh 6`, kept in `v1-end/`, `end.mp4` 32.8 s). The save starts where clip 5 left the character, in mech armor, with the Aquilo -> Fulgora gate charging. The character goes in two straight legs (north-east, then east), because steering between the eight walking directions shook the character and the camera. It stops 2 tiles in front of the gate, in the middle (83, 56), facing the camera, and the zoom eases from 1.1 to 0.81 to show the whole gate. Played by `home.lua`.

| Time (s) | Event | What is seen |
| --- | --- | --- |
| 0 to 0.2 | `off` | The character by the LTN stop. |
| 0.2 to 5.1 | `landed` | It hovers across Aquilo and lands in front of the gate, facing the camera. |
| 5.1 to 16.9 | `open` | The gate charges: arcs, discharge, and the veil opens. |
| 16.9 to 18.9 | `go` | Pause. |
| 19.2 | `jumped` | The character walks into the gate. |
| 22.6 | `fulgora` | It comes out on Fulgora. |
| 22.6 to 32.6 | `end` | Ten seconds on the Fulgora gate for closing captions. |

### Stage 1: one seamless journey

`./edit.py` builds `stage1/journey.mov` (4:39, 1920x1080 at 59.94 fps, H.264 from the Mac's hardware encoder at 80 Mb/s, PCM audio) from the cut list `edit.txt`. Each line renders to its own cached file in `stage1/segments/`, four at a time, and the files are joined without re-encoding. A full build takes about 1:40; a build that changes one line takes seconds.

- **Gate joins** cut at the frame where the take switches to the destination surface, found by scene detection and checked frame by frame. The next clip continues the same jump.
- **Cut times are measured timestamps.** Screen recordings have a variable frame rate, so a frame's number does not give its time, and rounding to a frame grid moved a cut past the switch frame.
- **Speeds:** `1.5` plays faster with the sound kept at its pitch (`atempo`). `ramp` eases up to 1.5x and back, a second each at 1.1x and 1.3x. Gate jumps play as recorded from 3 s before the switch to 4 s after it. `fit3` squeezes a stretch into 3 s, under the stretch's own first 2 s of sound fading out and its last 2 s fading in, overlapping for 1 s.
- **Clip 5's times** come from the train's logged ticks (`DIRECTOR state` in `ltn.lua`): recording time = tick / 60 - 1.468 s, checked against the locomotive window opening and the switch to Vulcanus.

Captions, overlays, and the 1440p upscale are [stage 2](#stage-2-captions-overlays-and-1440p).

| Time (s) | What is seen |
| --- | --- |
| 0 to 31.1 | Opening, faded in from black over 2 s (the sound over 3 s), and out to black over its last 1 s (the sound over 1.5 s). |
| 31.1 to 32.1 | Black. Nauvis is heard rising under its last 0.5 s (a J-cut). |
| 32.1 to 42.0 | Clip 2, faded in over 1 s: the kit placed, the site's window, robots delivering. |
| 42.0 to 45.0 | Assembly, squeezed into 3 s. |
| 47.9 to 52.9 | The gate window: no power. |
| 54.6 to 67.5 | The big pole placed; charging, and the veil opens. |
| 69.7 to 76.8 | The gate window; partner list overlay at 71.2 to 72.8; Gleba gate 2 chosen. |
| 80.4 | The character walks into Nauvis gate 1. |
| 82.3 | Join. Clip 3: Gleba gate 2. |
| 89.4 to 100.9 | The car through Gleba gate 2 back to Nauvis; the character gets out. |
| 102.6 | Into the Spidertron; the camera zooms out. |
| 105.5 to 109.5 | The train waits at the red signal: caption pause. |
| 109.5 to 111.4 | Green; the Spidertron and the train go in together. |
| 112.6 | Join. Clip 4: Fulgora, at night. |
| 116.5 to 120.8 | The Spidertron walks to the yellow train; the character boards it. |
| 121.8 to 137.7 | The train crosses Fulgora to the Fulgora -> Aquilo gate. |
| 137.7 | Join. Clip 5: the train comes out on Aquilo. |
| 146.6 to 151.4 | The character walks to the LTN combinator: caption pause. |
| 151.4 to 155.1 | The LTN window, "requester" ticked, the train dispatched, the locomotive window. |
| 156.3 to 161.3 | Eased up to 1.5x and back: the Nauvis depot to the Vulcanus gate. |
| 161.3 to 170.2 | As recorded: through to Vulcanus (164.3) and on to the stone stop. |
| 170.2 to 173.3 | Loading stone on Vulcanus, squeezed into 3 s. |
| 173.3 to 194.3 | As recorded: through Nauvis (180.1) and Fulgora (190.3); too little rolling between to speed up. |
| 194.3 to 198.5 | Eased: across Fulgora. |
| 198.5 to 208.9 | As recorded: through to Aquilo (201.6) and on to the request stop. |
| 208.9 to 211.9 | Unloading on Aquilo, squeezed into 3 s. |
| 211.9 to 217.7 | Eased: across Aquilo. |
| 217.7 to 224.7 | As recorded: through to Fulgora (220.7). |
| 224.7 to 228.5 | Eased: across Fulgora. |
| 228.5 to 235.5 | As recorded: through to Nauvis (231.5). |
| 235.5 to 243.0 | Eased: across Nauvis to the depot. |
| 243.0 to 245.9 | At the depot, lamp green. |
| 245.9 | Cut. Clip 6: the character on Aquilo. |
| 251.0 to 262.8 | In front of the Aquilo -> Fulgora gate while it charges and opens. |
| 265.1 to 268.5 | Through to Fulgora. |
| 268.5 to 278.7 | Ten seconds for closing captions. |

### Stage 2: captions, overlays, and 1440p

`./stage2.py` upscales `stage1/journey.mov` to 2560x1440 (lanczos), burns in every line of [`stargate/overlays.txt`](stargate/overlays.txt), and writes `stage2/journey-1440p.mp4` (x264 CRF 15, AAC 320 kb/s, about 1.1 GB) and `stage2/journey.srt` for YouTube. A full render takes about 18 minutes; `./stage2.py 0 90` writes a quick hardware-encoded preview of 0 to 90 s.

- **Overlays are images.** The installed ffmpeg has neither `drawtext` nor libass, so each overlay is drawn as a transparent PNG with Pillow, in Titillium Web, the font of Factorio's own interface (from the game's `data/core/fonts`). Pillow lives in a throwaway virtual environment: `python3 -m venv venv && venv/bin/pip install pillow`, then run the script with `venv/bin/python`.
- **Kinds:** `caption` (dark panel with an orange bar, an optional orange label above, `//` for a second line), `tag` (a place name in a top corner), `title` (the mod name, bottom left), `chapter` (centred), `arrow` (yellow, bobbing; `x,y` of its tip in 1080p pixels, `,right` to point right), `scrim` (a dark gradient on the right third), and `credits` (scrolls up the right third and holds its last line at the centre for 3.5 s).
- **Placement:** captions sit at the bottom centre, beside a window when one fills the middle (`right`), and never across a cut. Each fades in over 0.3 s while rising 14 px, and fades out over 0.3 s.
- **Captions** are listed with their times in [`stargate/captions.md`](stargate/captions.md); the closing titles are in [`stargate/credits.txt`](stargate/credits.txt).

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
- This ffmpeg build has no `drawtext` or `subtitles` filter (no freetype or libass). Draw text as PNGs and place them with `overlay`, whose `x` and `y` are evaluated every frame (`eval=frame`), so the same filter slides captions in and scrolls credits.
- ffmpeg's `drawbox` works out its position once, so a moving divider line must be an overlay (overlay `x` is evaluated every frame). `crop` `x` is also evaluated every frame, but its width is fixed; pad the source so the crop never runs off it. `geq` masks work but are about seven times slower.
