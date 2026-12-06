# Warp Drive: hand-recorded, narrated afterwards

Published: <https://www.youtube.com/watch?v=FKd6wIzOH2k>. The uploaded subtitles (`*.en.srt`), YouTube title and description (`youtube-description.txt`), and thumbnail (`thumbnail.jpg`) are in this folder. Large media lives in the git-ignored `../../video-demo-output/warp-drive/`; shared tools and lessons are in the [video workflow](../../video-workflow.md).

The game was played and recorded by hand with QuickTime (`Demo-recording.mov`, game sound only), then edited and narrated. The recording starts from the author's save `Continents - start recording.zip` (a platform on the Shattered Planet route with a Warp Drive and a circuit-controlled speed cap, plus the third-party mods listed in the Warp Drive README). Saves are not in the repository; to make a similar video, build a comparable platform in your own game first.

1. `narration-draft.txt` is the spoken commentary written before recording. It became the subtitle cues.
2. `./render.sh edit` cuts the recording (drops the first 7 s and slows the run-up to the first jump to 0.6x) into a picture-only and a game-sound-only file.
3. `subtitles.py` holds the cues as `(start, end, text)` in edited-video seconds, anchored to events checked frame by frame, and writes `warp-drive-demo.en.srt`.
4. `voiceover.py af_bella V2-bella` speaks each cue at its start time and mixes the voice over the game sound (`V2-bella.m4a`).
5. `./render.sh youtube` renders the 1440p upload. YouTube gives 1080p uploads only its lower-quality processing, which blurs dialog text, so even 1080p sources are upscaled.
6. `./render.sh thumbnail` rebuilds `thumbnail.jpg` from a frame of the first jump.
