# Video 2: the 0.2.0 trailer

Published: <https://www.youtube.com/watch?v=Tc-ihxS6nJE>.

How the trailer is put together and filmed. Story, transitions, and open points are in the [plan](plan.md).

| File | What it is |
| --- | --- |
| `shots.txt` | The shots in order, with their length and where the picture comes from. |
| `overlays.txt` | Every caption, place name, card, and title. Times count from the start of a shot, so they stay right when an earlier shot changes. |
| `credits.md` | The closing titles, which scroll up the right third. They use a small part of Markdown: headings, lists, `**highlights**`, and links. A link to GitHub, Reddit, YouTube, or the Mod Portal gets the icon of the site (`*-white.png`, from [GitHub's logos](https://github.com/logos) and [Simple Icons](https://simpleicons.org), and the game's own icon). `credits.py` draws them, and stops at markup that it does not know. |
| `youtube-description.txt` | The YouTube title, description, and chapters. |
| `thumbnail.py` | Builds the YouTube thumbnail, `thumbnail.jpg`, from a screenshot of the first story's burst. `./record.sh photos` takes the screenshots. `../../../tools/mod-thumbnails.py small` then makes `thumbnail-small.jpg`, with a play button, for the manuals and posts. |
| `draft.py` | Checks both lists, and builds a rough draft or the final version. |
| `tree.py` | Draws the technology trees between the stories, and sets when each research ends. |
| `record.sh`, `director/` | Film the first story, in two takes. |
| `lure_split.py` | Joins both takes of the first story with a sliding split screen. |
| `take.json` | The timeline for the second story. |
| `take-split.json` | The second story again, with the camera on Vulcanus, for its split screen. |
| `take-gate.json` | The timeline for the third story. |
| `take-ending.json` | An old test of the burst. The draft does not use it. |

## Draft

`draft.py` draws its texts with [`../video1/stage2.py`](../video1/stage2.py), so they look as in the published video. Changes to that file change the trailer too.

`./draft.py --check` prints the time map and checks the captions: at most 40 characters a line and 15 a second, at least 2 s, one at a time, and never across a cut. Aim for 12 characters a second. `./draft.py` also builds `video-demo-output/stargate/trailer-draft/draft.mp4`, which git ignores.

`./draft.py --part 2` builds only the second story, as `part-2.mp4`. The individual stories leave out the transitions between them. To preview the opening, the research, and the first trains together, build the full draft and run `ffmpeg -y -i draft.mp4 -t 48 -c copy intro.mp4` in its output directory.

The `rail` and `more` transitions hold the last frame of a story and dissolve to the first shot of the next one. The next picture already moves as it fades in. End their `tree` line about 1 s before the shot ends. After a recording, the picture darkens slowly, the sounds of the game end within 2 s, and only the music and the research are heard.

The `tree` line in `overlays.txt` names the tree and sets its heading, its descriptions, and when the window closes. `tree.py` draws the window from the game's interface graphics (`core/graphics/gui-new.png`), so its slots look as in the game. `TREES` lists the technologies, their places, and the second each research ends. The names come from the mod's English locale. `PACKS` repeats the tiers of science packs in `stargate/prototypes/technologies.lua`. The research sound comes from the game's `core/sound/research-completed.ogg`.

**Music** is not in the recordings. Each story has its own track of the game, and each track fades out under the technology tree, before the next story starts. `music.txt` sets the tracks, their places, and their fades, and `draft.py` makes their volume even. `./draft.py --part 2 --music are-we-alone@34` tries another track from its second 34, and writes `part-2-are-we-alone.mp4`. If the game is not in `/Applications`, set `FACTORIO_DATA`.

**Edits are fast.** Each shot is rendered with its own texts and kept until something in it changes. The shots are then joined without encoding them again. A new caption renders one shot, and only a new recording renders them all. The draft is 1080p from the Mac's hardware encoder. It is not the version to publish.

**The version to publish** comes from `./draft.py --final`: `trailer-1440p.mp4`, encoded in software at 1440p, because YouTube keeps more detail at that size. The recordings are enlarged, and the texts are drawn at the full size. Run it under `caffeinate -i`.

All three stories are cut from recordings and have sound.

## The first story

Filmed from the save `Continents - stargate-trailer3` with its own director mod, in `director/` (see [To film](#to-film)). It is noon on Nauvis (`nauvis_daytime` in `clips.lua`) and night on Aquilo, as in the save, and **Deadly opening burst** is on. Played by `lure.lua`.

The same run is filmed twice, each time with a camera that moves on its own (`moves` in `clips.lua`): **7** on Nauvis and **7b** on Aquilo. `./lure_split.py` joins them into `lure-split.mp4` (29.0 s, 1440p) with a sliding split screen. `record.sh` saves each take's log next to its recording; move both into `v7-final/` before joining, and copy the result to `trailer-draft/`.

The first version, `v5-lure/`, was filmed on December 25 with night on both planets, before the last changes to the gate. A sound from another app is in its first second. `./lure_split.py v5-lure` joins it again. The second, `v6-noon/`, has the health bar of the Nauvis gate in the picture after the biters bite it, and the game's music.

At the start of each take the director changes the loaded game, not the save:

- It removes three of the armor's six exoskeletons, because the character looked too fast at 0.42 tiles per tick. It now runs at 0.285.
- It raises the constant 800 in the decider combinator that opens the gate to 980, which leaves 3 more seconds for subtitles before the lure. The timer restarts at 1,000, so there is no room for more. The tick count starts at -180 instead, so the gate still discharges at 427.
- It heals the gates in the same tick as each bite, so no health bar appears. The biters behave as before.
- It hides the window that reviews the Stargate settings, which opens because the save is older than the mod. Closing that window could turn the deadly burst off.
- `record.sh` starts the game without Steam and brings it to the front (`../../../tools/front.swift`). It records nothing if that fails, because a screen recording shows whatever window is on top.

| Tick | Time (s) | What is seen |
| --- | --- | --- |
| -108 to 226 | 0 to 5.7 | The character strolls behind the gate and back: room for subtitles. |
| 226 to 397 | 5.7 to 8.6 | It runs towards the biters, turns back when they give chase, and leads them to the gate. |
| 418 to 480 | 9.0 to 10.0 | Aquilo slides in to 40% while arcs run over the Nauvis gate and the character passes in front of the ring. |
| 487 to 679 | 10.1 to 13.4 | Both gates burst. The forming ring kills the biters that enter it, and the Nauvis burst kills about 10 more at 551. |
| 575 to 950 | 11.6 to 18.0 | The character loops back and jumps in, comes out on Aquilo, and the biters follow. |
| 950 to 1015 | 18.0 to 19.1 | Aquilo slides to the full frame as the first biters come through. |
| 1015 to 1600 | 19.1 to 29.0 | They chase the character over the island. It flies out to sea, and the camera pulls back to the whole island, short of the map view. |

- **Timing of the run:** the character must be east of x = 896 at tick 487, or the burst kills it. Turning back one tile deeper (x = 858) was too late. Reaching the gate before 679 leaves the character stuck in front of it, and the biters kill it.
- **Bigger kill:** the burst kills only what the foam touches. Running along y = -98 and further east before turning south leads the biters through it; turning south earlier let them cut the corner, and only 3 died.
- **Keeping the biters' interest:** biters more than about 40 tiles away stopped following, so the character waits 2 s on the island before it flies off.

## The second story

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

**What `take.json` changes in the loaded game,** not in the save:

- It empties the wagons of the orange and the blue train, and lifts the conditions of the nine inserters that unload science packs on Nauvis. Without this, both trains leave Nauvis with the science packs that they should bring home.
- It swaps two time slots of the clock: the outputs `fulgora = 2` and `aquilo = 1` of the first and the fourth combinator. The blue train then goes on to Aquilo at the next opening, and at the same moment as a train on Vulcanus.
- It puts the character into the blue train on Nauvis, and out of it when it is home again. All crossings of the gates are real.
- It runs the game at 8 times the speed between the arrivals at the science station, of which the Mac reaches about 4.5. Everything else plays at normal speed. From 300 to 8940, the video skips only the crossings at 4100 and 7895, and about a second at 6365, where the picture goes from Aquilo back to Fulgora.

## The third story

The ticks belong to `take-gate.json`, which starts from the save `Continents - trains demo 12`. It needs a build of the mod in which a power failure closes both gates at once and the burst follows the foam.

| Tick | Event |
| --- | --- |
| 100 | The take starts at the old station, with the camera of the first shot of the second story. The two `To Vulcanus` stops are gone in this save. |
| 630 | The camera moves out to the map, over to the new gate from 760, and in again from 960. |
| 1635 | The character walks to the Spidertron and boards it at 1747. It goes into the gate at about 1900. |
| 1985 | The camera cuts to Vulcanus, in the middle of the 204 ticks that a trip takes. The Spidertron comes out at about 2100. |
| 2500 | It walks back, and is in the gate at about 2690. The camera cuts to Nauvis at 2790, and the Spidertron comes out at about 2900. |
| 3130 | The character gets out, walks to the tank, waits, and boards it at 3441. |
| 3540 | The tank destroys the substation. The gate now uses its stored energy. The tank turns right and stops beside the left track, with its nose in the way of the burst. |
| 3666 | The character gets out and walks away. |
| 4166 | The energy runs out, and both gates close. The last wagon of a train going in explodes in the ring, and a stone train coming out is cut. The last wreck comes out at about 4380. |
| 4500 | The ghost of the substation is placed, and bots build it. |
| 4575 | The gate is activated again. It charges for 9.4 s, with arcs in the ring, and opens fully at 5394. |
| 5265 | The burst destroys the tank, a wagon of the cut train, and the front of a train that waits at the entry signal. |
| 5345 | The character walks up to the wrecks. |
| 5655 | Everything left of these trains is marked for deconstruction. It is gone within about 100 ticks. |
| 5785 | The camera moves the gate to the left for the closing titles. |
| 6255 | The first train crosses again. More follow at 6790 and 7835. |
| 6340 | The character turns to the camera, and takes two steps towards it. The titles start at 6150. |

**The trips through the gate are not cut.** A trip takes 3.4 s, and the video shows all of it, half on each planet.

**What `take-gate.json` changes in the loaded game,** not in the save:

- It sets noon on Nauvis and Vulcanus, and stops the time of day.
- It takes the exoskeletons out of the Spidertron and the character's armor, and slows both down: the Spidertron with the `bte-video-brake` equipment of the live director, the character with a speed modifier. The Spidertron gets one far target for each leg, so it walks evenly. It parks 9 tiles from the tank, because the tank cannot drive through its legs.
- The tank drives with the game's own controls (`riding_state`), so it accelerates and brakes as usual. The place where it stops has a tolerance of about 0.4 tiles: further left, the burst misses it, and further right, a train hits it.
- It turns off `create_ghost_on_entity_death` before the crash. Otherwise bots rebuild the substation within a second, and the gate never runs out of energy. The ghost at 4500 has epic quality like the original, because the cable of a normal one does not reach the big pole.
- It ends the cooldown of both gates at 4575, which would last a minute.
- It empties the wagons at 5655, except for 20 items each. Bots would need minutes to carry thousands of stone.

The energy of the gate runs out in steps: a crash a little earlier moves the failure to 4110, when no train is in the left track.

## To film

Connect a display, and leave the game's window alone.

The first story, in this folder:

```sh
LENGTH=33 ./record.sh 7
LENGTH=41 ./record.sh 7b
cd ../../../video-demo-output/stargate && mv 7.mov 7.log 7b.mov 7b.log v7-final/ && cd -
./lure_split.py
cp ../../../video-demo-output/stargate/v7-final/lure-split.mp4 ../../../video-demo-output/stargate/trailer-draft/
```

The second story, in `media-posts/tools/live/`:

```sh
./live.py take take "Continents - trains demo 10" ../../stargate/video/video2/take.json --from 240 --to 16795 --length 220
```

After any change to the save, play the timeline without a window first (`./live.py plan`), and compare the events with the table.

The third story, in the same folder, takes about two and a half minutes:

```sh
./live.py take take-gate "Continents - trains demo 12" ../../stargate/video/video2/take-gate.json --from 100 --to 8230 --length 158
```

**The split screen** needs a second recording. `take-split.json` is `take.json` with the camera on Vulcanus from 4950, and it runs the game fast until then. The game must run the same way in both, so make the file again after each change to `take.json`, and compare the `LIVE event` lines of both logs. It takes about a minute and a half to film, from `media-posts/tools/live/`:

```sh
./live.py take take-split "Continents - trains demo 10" ../../stargate/video/video2/take-split.json --from 240 --to 6340 --length 71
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
