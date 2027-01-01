# Video Workflow

Shared tools and lessons for the mods' YouTube demo videos. Each video's own scripts and notes are in `<mod>/video/`. Stargate has two videos, in `video1/` and `video2/` there. Large media (recordings, masters, audio, uploads, screenshots) lives in the git-ignored `video-demo-output/<mod>/` (`media-posts/video-demo-output/` from the repository root); every video script reads and writes there.

| Video | Published | Folder |
| --- | --- | --- |
| Warp Drive (5:25) | <https://www.youtube.com/watch?v=i347-PD4jQw> | [`warp-drive/video/`](warp-drive/video/README.md) |
| Space Lab (2:54) | <https://www.youtube.com/watch?v=uR_VQmMyfWI> | [`spacelab/video/`](spacelab/video/README.md) |
| Stargate, first demo (4:39) | <https://www.youtube.com/watch?v=GeVcboYy4k0> | [`stargate/video/video1/`](stargate/video/video1/README.md) |
| Stargate 0.2.0 trailer (5:32) | <https://www.youtube.com/watch?v=Tc-ihxS6nJE> | [`stargate/video/video2/`](stargate/video/video2/README.md) |

Each folder keeps the YouTube title and description (`youtube-description.txt`) and the thumbnail (`thumbnail.jpg`). All text is burned into the picture, so there are no subtitle files.

## Tools

- `ffmpeg-full` (Homebrew, `/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg`) for every cut, encode, and mix.
- Factorio from Steam. Starting the Steam build with arguments needs `SteamAppId=427520`, and Steam asks once per launch to allow the custom arguments. Steam restarts the game from another directory, so every path passed to Factorio must be absolute.
- Space Lab only: Xcode command-line tools (`swiftc`) for the two helpers in `tools/` (`movemouse.swift`, `winbounds.swift`), shared with Stargate's `record.sh`, and Screen Recording permission for the terminal or app that runs the scripts.
- [`tools/live/`](tools/live/README.md): opens a save and takes commands while the game runs (camera, waiting for an event, Lua), then plays the session again for each take.
- [`tools/music/`](tools/music/README.md): a page to listen to the game's music and mark the part to use in a video.

## Lessons Learned

- Factorio ignores the cutscene controller on space platforms; the director moves the remote-view camera with `set_controller` every tick instead.
- Remote-view zoom below about 0.3 switches to the map view.
- The hovered-entity panel follows the real mouse pointer even with selection updates off, so a pointer left over the game freezes it on whatever it covers. The director sets `player.selected` itself and the pointer is moved away.
- Full-screen 2560x1440 capture with ffmpeg reached only about 11 fps on this ship; the 1920x1080 window with `screencapture` gives about 57 fps.
- `screencapture` records at about 23 Mbit/s with the hardware encoder, which softens fine detail; the 1440p lanczos upscale still improves the YouTube result.
- `game.take_screenshot` taller than 1080 px renders in tiles that repeat the same picture; take 1920x1080 shots and crop.
- Building windows cover 22-78% of a 1080p frame, so the director frames the chosen building 736 px left of center, which is also where the fake pointer clicks.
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
- In a split screen, center each panel on its subject (shift the source by half the divider position) rather than squeezing it. Factorio's top-down view crops well.
- This ffmpeg build has no `drawtext` or `subtitles` filter (no freetype or libass). Draw text as PNGs and place them with `overlay`, whose `x` and `y` are evaluated every frame (`eval=frame`), so the same filter slides captions in and scrolls credits.
- ffmpeg's `drawbox` works out its position once, so a moving divider line must be an overlay (overlay `x` is evaluated every frame). `crop` `x` is also evaluated every frame, but its width is fixed; pad the source so the crop never runs off it. `geq` masks work but are about seven times slower.
- A large working factory is hard to read in a demo. Explain each recipe first on a small isolated scene (infinity chests and pipes in, full output belts out), then show the real build in short glances (Space Lab v3, after feedback on v2).
- The director can build such scenes itself on a new paused platform (`force.create_space_platform` and `apply_starter_pack`), then run the game at `game.speed = 8` behind the black frame until every machine works.
- Small continuous camera drifts and zooms look restless. Hold the camera still, and change framing only in one eased move between two holds.
