# Stargate: Railway mechanics

Technical reference for **Train station** mode. Code lives in `scripts/railway.lua` and `prototypes/rails.lua`, with station integration in `scripts/gate.lua` and `scripts/gui.lua`. Gameplay rules are in the [Stargate manual](../README.md). Automated cross-planetary dispatchers (**LTN** and **Cybersyn 2**) are covered in [logistic-trains.md](logistic-trains.md).

Design principle: **a train behaves like a standard Factorio train approaching a standard rail signal until its front crosses the gate's south threshold. Once the gate accepts it, the gate completes the transfer of the whole consist.**

## Track geometry, recessed stop, and signaling

Stargates never rotate, so internal rail lanes always run north to south. Departing trains enter heading **north** and emerge from the partner gate heading **south**. A station layout (`single`, `right`, or `left`) requires `bte-stargate-rail-transit` and builds three rail elements across the `14×14` footprint:

![Station gate layout: visible and hidden rails, the hidden train stop, entry and exit signals, portal zone, and capture edge](station-layout.svg)

1. **Internal rails and ramped deck:**
   - Each lane has three `bte-stargate-rail` pieces from the south edge to one tile behind the ring, then four `bte-stargate-rail-hidden` pieces ending flush with the north edge.
   - They use only the `rail` collision layer and render on layer `zero` beneath terrain, so player rails snap flush to the south edge.
   - The ground picture (`bte-stargate-body`, `floor-mechanics`) draws the riveted steel ramp and ties, plus small directional chevrons on each double-track layout.
2. **Recessed train stop (`bte-stargate-station`):**
   - The stop is named after the gate and stands beside the northernmost departure rail.
   - Its centre is `6` tiles north of `CENTER`, one tile inside the footprint. The rail ends `7` tiles north.
   - Automatic trains therefore get the full building length as braking distance beyond the entrance. In the 370-tile approach test, the train crosses the south edge at `0.314` tiles/tick.
   - The extended braking target does not move the arrival pocket, which stays behind the veil.
   - The station's train stop window is never shown. Trains never stop at the station, so its limits and signals have no use. `Gui.on_opened` answers an opened `bte-stargate-station` (from the gate, the map, or a schedule) by opening the Stargate window instead.
3. **Entry and exit block signals:**
   - `bte-stargate-entry-signal` sits on the east side of the departure lane at the south edge, facing south, with visible standard signal sprites. It is wired through `defines.wire_origin.script` to a hidden `bte-stargate-entry-control` constant combinator. The combinator outputs `signal-red = 1` whenever the gate cannot accept a train. On `single` bidirectional layouts, both signals at the edge also keep the lane two-way for Factorio's pathfinder.
   - `bte-stargate-exit-signal` sits invisibly on the west side of the arrival lane at the south edge, facing north. It reports whether the rail block just beyond the partner's exit is clear and unreserved.

`Railway.check` runs every `3` ticks. This catches even a nuclear-fueled train crossing `EDGE` well before it reaches the ring plane. It opens a gate's entry signal when all of these hold:

- the gate is open;
- its partner is in station mode with no active incoming transfer;
- the partner's `exit_signal` state is `open`.

Cost is about `1.2 µs` per gate check across `60` station gates.

Waiting trains stay targeted at the departure gate's own `train-stop` behind the red entry signal. Accepted trains are captured at `EDGE` before they reach that stop. Factorio therefore never pathfinds across surfaces early and never raises false "No path" alerts.

## Carriage-by-carriage cross-surface cloning

![A train through a gate pair, step by step](train-transit.svg)

A train is accepted when its front crosses `EDGE` into an eligible gate:

- automatic trains whenever the partner is linked, honoring yellow signal reservations even if the gate closes during the approach;
- manual trains whenever the gate is open.

`Railway.update` then steps the transfer every tick:

1. **Shared speed and acceleration:** The departing remainder and the emerging arrival consist run at one shared transfer speed. Locomotive fuel acceleration eases in after the first carriage clears the veil (`EASE_LENGTH`), so trains braking for the stop do not lurch forward. Consists without an active locomotive move at least `0.3` tiles/tick (`65 km/h`).
2. **Cloning across the ring plane:** When a carriage's rear crosses the ring plane (`RING_PLANE = 2`), the gate:
   - disconnects it from its train;
   - rotates it `180°` (`rotate()` keeps front-to-back orientation when switching from northbound entry to southbound exit);
   - `clone`s it onto the partner's hidden northern rail, one coupling pitch `(joint_distance + connection_distance) / 2` behind the preceding carriage (`7` tiles for vanilla rolling stock);
   - destroys it on the origin surface, firing `bte-stargate-splash` and `stargate-car-in` and `-out` audio on both gates.

   Seated drivers and open carriage GUIs move to the clone by script.
3. **Supersonic coupling guard:**
   - Transit speed is capped at `MAX_SPEED = 1.5` tiles/tick (`324 km/h`) while carriages step through the ring. Vanilla nuclear fuel tops out at `1.383` tiles/tick.
   - Modded locomotives that gain more than `0.5` tiles/tick in one engine tick are held at transfer speed until the final carriage couples.
   - Without this guard, modded supersonic consists outran the straight internal arrival rail before the next wagon spawned, and decoupled. Tests used up to `9.0` tiles/tick top speed and `6.5` tiles/tick manual entry into immediate `180°` curves outside the partner gate.
   - Once the last carriage couples, the train accelerates freely to its modded top speed.

## Arrival steering, push-out, and multi-gate chaining

While rolling stock still emerges from the partner gate, `move_out()` drives the arrival consist in one of three states:

- **Script-driven:** Manual trains roll straight south at transfer speed until complete. Manual mode is restored once clear.
- **Self-steering automatic (`steer()`):**
  - An automatic train whose first carriage out is not a south-facing locomotive (a pushed train, or wagons first) gets a tug at its front (see [The tug](#the-tug)). From the first carriage on, it then counts as led by a south-facing locomotive.
  - When the arrived part has a south-facing locomotive, the gate restores its full schedule, train group, interrupts, and temporary stops. It drops surface-specific `rail` targets from the old planet and skips or removes the departure gate's own stop.
  - The train switches to `automatic` at transfer speed, so Factorio's native pathfinder steers it onto switches right outside the gate.
  - Coupling each trailing wagon resets the train to `manual` at schedule index `1`. `drive_itself()` therefore re-applies the active stop index and the `saved.removed` schedule changes after every coupling. It also matches the departing feed speed to the accelerating head.
- **Forced push-out (`transfer.pushing`):** An emerging automatic train may start braking before its tail clears the portal (for a red signal, nearby station, or broken rail). Stopping inside the ring would cause a portal pile-up. Instead, `move_out()` switches it to `manual` and pushes it straight on until the final carriage clears the veil or hits an obstruction. It then hands the train back to `automatic`, which re-paths from where it stopped.

### The tug

The tug, `bte-stargate-tug`, is an invisible locomotive. It is copied from Space Exploration's space elevator tug: a blank picture, a zero-width collision box, `connection_distance = 0`, `joint_distance = 0.1`, and a `void` energy source. It takes almost no rail and needs no fuel. It cannot be selected, mined, or blueprinted. It is used in two places:

- **Arrival (`transfer.tug`):** coupled in front of an automatic arriving part with no south-facing locomotive. The part follows its schedule from its first carriage, so it takes the right branch at a junction just outside the gate. Before, it was driven straight on by hand until its locomotive came out. The tug is removed when the transfer ends, or when the part is taken into another gate (`hand_over()`).
- **Departure (`transfer.rear_tug`):** coupled behind the rear carriage on the tick the departing train's last north-facing locomotive goes in. The wagons left behind get a locomotive facing in before the tick is drawn. It is not coupled earlier, because coupling gives the train a new id. LTN and Cybersyn 2 lost every delivery whose train changed id before its first carriage was through (their test suites). See [Curved-approach rendering quirk](#curved-approach-rendering-quirk). It is skipped while the train still comes out of another gate, because the next carriage must couple at its rear. It is removed when it reaches the ring.

The departure tug is placed along the line from the rear carriage's neighbour. On a curve that is close enough: the game puts it on the nearest rail and couples it (measured with a headless probe). If it cannot be placed, the transfer goes on without it. A configuration change removes any tug that belongs to no transfer.

### Chained transfers across tight loops

A long train may reach a second station gate while its rear wagons still emerge from the first. `hand_over()` then chains the two transfers:

- The second gate takes speed and steering control.
- The first gate becomes a passive feeder (`handed`) and appends the remaining carriages to the tail at the second transfer's pace.
- If the second gate rejects the train (closed manual entry or wrong automatic destination), the first transfer marks `jammed` and wrecks the unemerged remainder cleanly.

Tests covered `31`-carriage consists across `4` consecutive gate pairs and `8`-carriage logistic trains on tight loops.

### Collisions and gate destruction

Once accepted at `EDGE`, a train cannot back out.

- If the emerged front consist is fully blocked for `STUCK_TICKS` with no room for the next clone, `crash()` destroys every carriage still inside the ring (`EMERGED_SLACK`), then each remaining incoming carriage. It spawns explosions and remnants at the partner gate. `wreck()` ejects seated drivers safely onto the central apron.
- Destroying either gate during a transfer wrecks only the carriages on the destroyed gate's internal rails. Connected consists outside both gates stay intact, with schedules restored.

## Curved-approach rendering quirk

Case: a single-headed train (locomotive in front, wagons behind) approaches southbound and curves **east (a left-hand U-turn)** into the northbound entrance. When the leading locomotive uncouples from a wagon-only remainder, the engine makes the **rear** wagon its `front_stock`, which flips its signed `speed` negative. On that tick the renderer draws the remaining wagons shifted along the curve by up to two tiles. Vanilla Factorio does the same when a moving wagon string splits.

Factorio has no API to choose `front_stock`, but it keeps the front of a train that still has a locomotive. The departure tug provides one, so the remainder's front and speed sign no longer change.

A headless probe established this on the left-hand curve. Three wagons were pulled north at `0.3` tiles a tick and their locomotive was uncoupled and destroyed. Without a tug the remainder's speed went from `0.161` to `-0.160`. With a tug coupled at the rear on the same tick, it stayed positive (`0.120`). On a straight track neither case flipped.

## Comparison with RiftRail and Space Exploration's space elevator

All three mods move a train between surfaces by cloning it carriage by carriage. Stargate and RiftRail use the sequence `disconnect_rolling_stock` → `rotate` → `clone` → `destroy`. The space elevator clones each carriage straight onto the other surface (`clone{surface = ...}`), then destroys the original. Stargate builds everything else on standard Factorio block-signal semantics.

Both other columns come from reading each mod's source (see [Provenance](#provenance)).

| Aspect | RiftRail | Space Exploration space elevator | Beyond the Edge: Stargate |
| --- | --- | --- | --- |
| **What it links** | Any two portals the player builds | A planet or moon surface and its own orbit | Any two paired gates, on the same or different planets |
| **Game scope** | Standalone mod for Factorio 2.1 | Part of the Space Exploration overhaul (0.7.x for Factorio 2.0) | Standalone mod for Factorio 2.1 with Space Age |
| **Entry trigger** | Train destroys a `1 HP` collider entity on the portal rail | Train destroys a collider entity (`se-space-elevator-train-collider`); `on_entity_died` starts the transfer | `3`-tick block check detects front stock crossing `EDGE`; no damage or death events |
| **Waiting behavior** | Train parks at the portal stop; dispatcher scripts inject circuit wait conditions | If the elevator is unbuilt, short of power, the exit area is occupied, or the train carries banned items, a temporary record with a 9,999,999 s wait holds the train at the elevator's rail. A retry runs every `4` ticks | Train waits in `automatic` mode before a script-wired vanilla `rail-signal` |
| **Exit blockage** | Transfer stalls indefinitely across both surfaces | The exit area must be clear before the first carriage. Mid-transfer, the rear is paused while the front waits at a signal. If a clone fails, or the elevator loses power or cable parts, the train is split and both halves go to manual mode | Partner exit block verified before the green signal; carriages not yet out are wrecked if the exit is blocked mid-transfer |
| **Arrival steering** | Spawns a temporary invisible helper locomotive when wagons lead | Places a small "tug" locomotive behind the arriving carriages until a forward-facing locomotive has come through. Speeds of both halves are matched, up to `1` tile a tick | Native `automatic` mode from the first carriage. A tug (copied from Space Exploration's) leads a part with no forward locomotive, and another keeps the wagons still going in from losing their front |
| **Schedules** | Handled in its `schedule.lua` (not compared in detail) | Saved at the start and restored at the end. Interrupts are removed during the transfer. Known issue in its source: a train in two elevators at once loses its interrupts | Saved at capture and restored on arrival, with interrupts and train group kept |
| **Running cost** | Not compared | `10 GJ` buffer, needs `25%` to start a train, and draws about `10 MW` while idle. Each cargo stack moved up costs `2 MJ` and wears cable parts. Moving down returns `1 MJ`. Costs scale from `25%` to `100%` with the planet's radius | `10 GJ` bank: `8 GJ` to open and `1 GW` while open, whatever passes through ([power.md](../../docs/power.md)) |
| **Portal topology** | Directional one-way portals; circuit-selected multi-exit routing | One elevator joins one surface to its orbit; trains go up and down | Two-way station gates (`Single`, `Double RHD`, `Double LHD`) shared with foot and vehicle travel |
| **Dispatcher support** | Through its own `compat/` scripts | Raises `on_train_teleport_started` and `on_train_teleport_finished` events. LTN routes through it with a separate add-on mod ([LTN Space Exploration](https://github.com/hgschmie/factorio-ltn-space-exploration)) | LTN and Cybersyn 2 built in, including routes through several gate pairs ([logistic-trains.md](logistic-trains.md)) |

## Provenance

- **Upstream reference:** [RiftRail](https://github.com/VariousTrick/RiftRail) ([Mod Portal](https://mods.factorio.com/mod/RiftRail)), MIT License, copyright 2026 VariousTrick. Studied at version `0.14.3` for Factorio 2.1, commits `f9cc5effbf14d426baeff45a741019c36721690c` and `6f8279fada47eba8bf5f9b33d9749f24d753726a`, across `teleport.lua`, `teleport_factory.lua`, `teleport_math.lua`, `schedule.lua`, and `compat/`.
- **Code ownership:** Studied only for the cross-surface carriage-cloning sequence and engine edge cases. No RiftRail code is copied. Any future borrowed code must keep its MIT notice here.
- **Space Exploration:** [Space Exploration](https://mods.factorio.com/mod/space-exploration) by Earendel ([wiki](https://spaceexploration.miraheze.org)), Limited Distribution Only Licence. `scripts/space-elevator.lua` was read at version `0.7.64` for the comparison above. The tug copies the idea and prototype values of its `se-space-elevator-tug`. No code is copied: its licence does not allow redistribution.
