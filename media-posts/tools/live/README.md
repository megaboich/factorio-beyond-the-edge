# Live director

`live.py` opens a save in a game window and takes commands while the game runs. A command can wait for an event in the game, and the next command can respond to it. The game does not restart in between.

The commands go over UDP to the mod in `director/`. An answer takes about 35 ms. The mod also adds the equipment `bte-video-brake`, which halves the speed of a Spidertron so that a camera can follow it. The engine limits behind this design are in [Controlling a Running Game](../../../docs/dev/testing-and-probes.md#controlling-a-running-game).

## Recommended way to work

1. **Close Factorio and start the save.** The game uses your installed mods and their settings. It has its own write directory, so your saves and settings do not change.
2. **Look around** with `state`, `gates`, and `trains`. They print the names, unit numbers, and positions that the other commands need.
3. **Wait for an event** with `until`. Do not guess a time, and do not poll from outside. Add `--hold` if you need time to decide, `--speed 4` to get there faster, and `--limit` so that a wrong condition ends.
4. **Respond** with `camera`, `follow`, or `lua`, then `play`.
5. **Check the result** with `state` and `shot`. A command that returns without an error has run, but that does not prove that the picture is right.
6. **Stop** with `./live.py stop`.

```sh
cd media-posts/tools/live
./live.py start "Continents - trains demo 5"     # a save's name, or a path
./live.py gates
./live.py until 'gate(34905126).open' --name nauvis_open --hold --speed 4 --limit 30000
./live.py camera nauvis -24 -178 --zoom 0.8
./live.py shot terminal                          # prints the path of the screenshot
./live.py play
./live.py stop
```

For several events in a row, use Python. `send` returns when the game has answered, and `until` answers when the event happens:

```python
import live

live.start("Continents - trains demo 5")
try:
    for _ in range(3):
        live.send("until", timeout=None, code="gate(34905126).open", speed=4, limit=30000)
        live.send("camera", surface="nauvis", x=-24, y=-178, zoom=0.8)
        live.send("play")
        live.send("until", timeout=None, code="not gate(34905126).open", limit=30000)
        live.send("camera", zoom=0.5, ticks=60)
finally:
    live.stop()
```

## Commands

| Command | What it does |
| --- | --- |
| `state`, `gates`, `trains [--surface S]` | Print what the game shows and holds. |
| `until CODE` | Runs the game until a Lua expression is true. |
| `hold`, `play [--speed S]`, `step N` | Slow the game down almost to a stop, run it, or run it for N ticks. |
| `camera [SURFACE X Y] [--zoom Z] [--ticks N]` | Moves the camera. What is left out stays as it is. Without `--ticks`, and to another surface, it cuts. |
| `follow [TRAIN]` | Follows a train, or the character. |
| `watch`, `events` | `watch` logs what gates, trains, and the character do from now on. `events` prints that log. |
| `walk X,Y ...` | Walks the character through points, in the eight walking directions. It stops when the character enters a vehicle or another surface. |
| `free` | Gives the camera back to the player. |
| `lua CODE` or `lua @FILE` | Runs Lua code in the game, and prints what it returns. |
| `mark NAME`, `marks` | Log a moment, and list the moments so far. |
| `gui show\|hide`, `black on\|off` | Set the picture. |
| `shot NAME`, `save NAME` | Take a screenshot, or save the game. `start NAME` opens that save again. |

`lua` and `until` code can use the Factorio API, and also `n` (the tick of the session), `player`, `gates()`, `gate(unit)`, `train(id)`, and `mark(name)`. Use `lua` for everything that has no command of its own.

**To frame a shot by hand,** open remote view in the game, move and zoom, and run `./live.py camera` without arguments. It keeps that view.

## Limits

- **`hold` is not a full stop.** The game runs at about 1.2 ticks a second, and an answer takes about 1.7 s. A game that is really paused, for example by a menu, receives nothing.
- **Only one wait at a time.** A new `until` or `step` replaces the last one.
- **A command can have 4,000 bytes,** and an answer 9,000. Use `trains --surface` if the list is too long.
- **A train gets a new ID in a Stargate.** `follow` is written to stop there and to log `LIVE lost`. No test has covered this yet.
- **Remote view hides the vehicle.** While a camera command is active, `player.vehicle` is nil and `player.driving` is false, even if the character sits in a locomotive. Use `get_driver` and `set_driver` of the vehicle.
- **If the character dies, the session stops.** The death screen pauses the game, and commands get no answer. Give `send` a timeout, and end the session with `./live.py stop`.
- **The game needs a window.** A headless run plays a timeline, but takes no commands.

## Planning a scene

1. Play the save without a window, with `watch` at the start, and find the ticks of the arrivals and departures in the events.
2. Write a timeline with the camera, the character, and the vehicles.
3. Play it again, and compare the gate and train events with the first run. If they differ, the scene changed the trains.
4. Add `shot` commands and check the pictures.

The [Stargate trailer](../../stargate/video/video2/README.md) was planned this way.

## Playing a session again

Each command runs at the start of a tick and is logged with that tick. `./live.py timeline FILE` saves them. The file leaves out questions, screenshots, and the pace, has one command on each line, and can be edited by hand. It belongs to the save it was made from.

- `./live.py plan SAVE FILE --ticks 3000` plays it without a window, and prints the marks.
- `./live.py start SAVE --timeline FILE` plays it in a window, and then takes new commands.
- `./live.py take NAME SAVE FILE --from 600 --to 960` records those ticks with the game's sound, and black around them. The game's music is off, so that the recording can be cut. `--music` records it too. The Mac needs a display. The recording has a fixed length, because stopping it early loses the file. If the timeline changes `game.speed`, set that length in seconds with `--length`.

**Another camera:** `timeline FILE --skip view` leaves the camera commands out, so that other ones can be added. A camera at another place on the same surface gives the same run. A camera on another planet can change the run: robots first, then trains. Compare the marks of both takes before joining them.

`./test.py SAVE` checks the commands, their errors, and that a session plays out the same again. It opens the game.
