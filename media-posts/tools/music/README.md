# Music player

A page to listen to the music of Factorio and find a track, or a part of one, for a video.

```sh
./player.py          # on this computer: http://localhost:8765/
./player.py --lan    # also for other devices in the local network, without a password
```

It needs Python, `ffmpeg`, and the game with Space Age. The first start measures the loudness of all tracks, and later ones take the result from `video-demo-output/music/`. Stop it with Ctrl+C.

- The graph shows how loud the track is over time. Click or drag in it to jump.
- **Start here** and **End here** mark a part, and **Save this part** adds it to the list. The list stays in the browser, for the address and the port of the page.
- `--all` also lists ambience, tracks shorter than a minute, and the pieces that the game joins into longer tracks.
- `--data` or `FACTORIO_DATA` sets the game's data directory. The default is the Steam version on a Mac.

To use a part in the Stargate trailer, write the track and its first second in [`music.txt`](../../stargate/video/trailer/music.txt), such as `fulgora-7@120`.

The page plays the files of the installed game. Do not copy them into the repository: the [terms of service](https://factorio.com/terms-of-service) allow the music in videos, but not as separate files.
