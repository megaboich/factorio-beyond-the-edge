# Trailer: draft and filming

How the [trailer](../trailer-plan.md) is put together. Story, transitions, and open points are in the plan.

| File | What it is |
| --- | --- |
| `shots.txt` | The shots in order, with their length and where the picture comes from. |
| `overlays.txt` | Every caption, place name, card, and title. Times count from the start of a shot, so they stay right when an earlier shot changes. |
| `draft.py` | Checks both lists and builds a rough draft. |
| `tree.py` | Draws the technology trees between the stories, and sets when each research ends. |
| `take.json` | The timeline for the second story. |
| `take-ending.json` | The timeline for the closing joke. |

## Draft

`./draft.py --check` prints the time map and checks the captions: at most 40 characters a line and 15 a second, at least 2 s, one at a time, and never across a cut. Aim for 12 characters a second. `./draft.py` also builds `video-demo-output/stargate/trailer-draft/draft.mp4`, which git ignores.

`./draft.py --part 2` builds only the second story, as `part-2.mp4`. The individual stories leave out the transitions between them. To preview the opening, the research, and the first trains together, build the full draft and run `ffmpeg -y -i draft.mp4 -t 48 -c copy intro.mp4` in its output directory.

The `rail` and `more` transitions hold the last frame of a story and dissolve to the first shot of the next one. Nothing follows `more` yet, so it fades to black. To continue it, add a shot after it in `shots.txt`, and end its `tree` line about 1 s before the shot ends, as for `rail`.

The `tree` line in `overlays.txt` names the tree and sets its heading, its descriptions, and when the window closes. `tree.py` draws the window from the game's interface graphics (`core/graphics/gui-new.png`), so its slots look as in the game. `TREES` lists the technologies, their places, and the second each research ends. The names come from the mod's English locale. `PACKS` repeats the tiers of science packs in `stargate/prototypes/technologies.lua`. The research sound comes from the game's `core/sound/research-completed.ogg`.

**Music** is not in the recordings. `music.txt` sets the track of the game that plays under each story, and `draft.py` makes its volume even. `./draft.py --part 2 --music are-we-alone@34` tries another track from its second 34, and writes `part-2-are-we-alone.mp4`. If the game is not in `/Applications`, set `FACTORIO_DATA`.

**Edits are fast.** Each shot is rendered with its own texts and kept until something in it changes. The shots are then joined without encoding them again. A new caption renders one shot, and only a new recording renders them all. The draft is 1080p from the Mac's hardware encoder. It is not the version to publish.

The second story is cut from a recording and has sound. The third story and the closing joke are not in the draft yet.

## Events

The ticks belong to `take.json`, which starts from the save `Continents - trains demo 10`. In a run without the character and the camera, but with the same clock, the same gates open and the same trains cross on the same ticks.

| Tick | Event |
| --- | --- |
| 1 | The gate on Nauvis is open from Fulgora. Nothing comes through. |
| 1079 | It closes. |
| 1199 | The signal arrives, and the gate starts to Vulcanus. It is open at 1451. |
| 1611 | The orange train goes in. |
| 2188 | The copper train goes in. Its last locomotive follows at 2349. |
| 2951 | The gate is open from Gleba, until 3479. Nothing comes through. |
| 3599 | The gate starts to Fulgora. It is open at 3851. |
| 4041 | The blue train goes in with the character, and comes out at 4245. |
| 4485 | The purple train goes in, and comes out at 4689. |
| 5099 | The gate on Fulgora starts to Aquilo, and the one on Vulcanus to Nauvis. Both are open at 5351. |
| 5536 | The blue train goes into the Fulgora gate with the character, and comes out on Aquilo at 5740. |
| 5541 | A long train with copper goes into the Vulcanus gate. |
| 6096 | The orange train goes into the Vulcanus gate with science packs. |
| 6106 | The blue train stops at `Aquilo Export`. |
| 6472 | The purple train is loaded, and leaves for the gate signal. |
| 7499 | The gate on Fulgora starts to Nauvis. It is open at 7751. |
| 7885 | The purple train goes in, and comes out at 8089. |
| 8876 | The purple train stops at `Fulgora-import`. The orange one has left `Vulcan-import` at 8582. |
| 11564 | The green train stops at `Gleba-import`. |
| 16375 | The blue train stops at `Aquilo-import`. The purple one follows at 16760. |

`take-ending.json` still starts from an older save. In it, the signal arrives at 493. The locomotive was destroyed between 600 and 640, and the wagon and the character were unharmed.

**What `take.json` changes in the loaded game,** not in the save:

- It empties the wagons of the orange and the blue train, and lifts the conditions of the nine inserters that unload science packs on Nauvis. Without this, both trains leave Nauvis with the science packs that they should bring home.
- It swaps two time slots of the clock: the outputs `fulgora = 2` and `aquilo = 1` of the first and the fourth combinator. The blue train then goes on to Aquilo at the next opening, and at the same moment as a train on Vulcanus.
- It puts the character into the blue train on Nauvis, and out of it when it is home again. All crossings of the gates are real.
- It runs the game at 8 times the speed between the arrivals at the science station, of which the Mac reaches about 4.5. Everything else plays at normal speed. From 300 to 8940, the video skips only the crossings at 4100 and 7895, and about a second at 6365, where the picture goes from Aquilo back to Fulgora.

## To film

In `media-posts/tools/live/`, with a display connected and the game's window left alone:

```sh
./live.py take take "Continents - trains demo 10" ../../stargate/video/trailer/take.json --from 240 --to 16795 --length 220
```

After any change to the save, play the timeline without a window first (`./live.py plan`), and compare the events with the table.

- [ ] Build the save for the third story and the joke, then make their timelines.
- [ ] Film the final takes once the draft is approved.

**The split screen** needs a second recording. `take-split.json` is `take.json` with the camera on Vulcanus from 4950, and it runs the game fast until then. The game must run the same way in both, so make the file again after each change to `take.json`, and compare the `LIVE event` lines of both logs. It takes about a minute and a half to film, from `media-posts/tools/live/`:

```sh
./live.py take take-split "Continents - trains demo 10" ../../stargate/video/trailer/take-split.json --from 240 --to 6340 --length 71
```

Vulcanus is heard at half volume.

## The circuits

One clock on Nauvis controls the gates of all planets. It reaches the other planets through a radar beside each gate, in the mode that shares signals between planets. A round is 130 s (7,800 ticks), and tick 1199 is the first second of a round. The table shows the clock of the video. In the save, the two Aquilo connections are the other way around.

| Seconds | Connections |
| --- | --- |
| 1 to 20 | Nauvis to Vulcanus, and Aquilo to Fulgora |
| 26 to 35 | Gleba to Nauvis |
| 41 to 60 | Nauvis to Fulgora |
| 66 to 85 | Vulcanus to Nauvis, and Fulgora to Aquilo |
| 91 to 100 | Nauvis to Gleba |
| 106 to 125 | Fulgora to Nauvis |

The video shows two schedules: one for the gate on Nauvis, and one for the gate on Fulgora. The bars cover the time trains can cross. In `take.log`, each bar starts when the gate reports `open` or the receiving gate reports `steady`, 252 ticks (4.2 s) after the circuit signal. It ends when the gate starts closing. For example, the purple train waits through the signal at tick 7499. The yellow line reaches **To Nauvis** at tick 7751. `draft.py` uses the recording marks, so the line is at the start of each bar on the right tick. A `schedule` line in `overlays.txt` names the gate and the bar in orange. To change the orange bar, start another `schedule` line at the same place when the first one ends. Check `SCHEDULES` against the log if the clock changes.

Nauvis never connects to Aquilo. At each departure stop, a combinator keeps the rail signal red unless the gate leads to the right planet, the track to it is clear, and the connection is new enough: at most 5 s for `To Gleba` and `To Aquilo`, and 15 s for the others.
