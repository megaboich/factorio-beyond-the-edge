# Stargate: Railway mechanics

Technical reference for **Train station** mode. `scripts/railway.lua` owns admission and motion. `scripts/rail_station.lua` owns the tracks, station, signals, and barrier. `scripts/rail_parking.lua` manages parking capacity and rails. `scripts/rail_riders.lua` manages drivers and cameras. `scripts/rail_cut.lua` divides and stops [cut trains](#cut-trains), `scripts/rail_guards.lua` keeps gates from taking stopped or just arrived carriages back in, and `scripts/rail_wrecks.lua` places explosions, remnants, and fires. Prototypes live in `prototypes/rails.lua`, with station integration in `scripts/gate.lua` and `scripts/gui.lua`. Gameplay rules are in the [Stargate manual](../README.md). Automated dispatchers (**LTN** and **Cybersyn 2**) are covered in [logistic-trains.md](logistic-trains.md).

Design principle: **a train behaves like a standard Factorio train approaching a standard rail signal until its front crosses the gate's south threshold. Once the gate accepts it, the gate completes the transfer of the whole consist.**

## Track geometry, recessed stop, and signaling

`Railway.layout_locked` disables the station selector while the pair is reserved, while crossings are in progress, and until the local receiving veil clears. `Railway.set_mode` repeats this check on submission because an activation can occur while the list is open. It also rejects changes under parked stock. Cooldown alone allows layout changes.

Stargates never rotate, so internal rail lanes always run north to south. Departing trains enter heading **north** and emerge from the partner gate heading **south**. A station layout (`single`, `right`, or `left`) requires `bte-stargate-rail-transit` and builds three rail elements across the `14×14` footprint:

![Station gate layout: visible and hidden rails, the hidden train stop, entry and exit signals, portal zone, and capture edge](station-layout.svg)

1. **Internal rails and ramped deck:**
   - Each lane has three `bte-stargate-rail` pieces from the south edge to one tile behind the ring, then four `bte-stargate-rail-hidden` pieces ending flush with the north edge.
   - They use only the `rail` collision layer and render on layer `zero` beneath terrain, so player rails snap flush to the south edge.
   - The ground picture (`bte-stargate-body`, `floor-mechanics`) draws the riveted steel ramp and ties, plus small directional chevrons on each double-track layout.
2. **Recessed train stop (`bte-stargate-station`):**
   - The stop is named after the gate and stands beside the northernmost departure rail.
   - Its center is `6` tiles north of `CENTER`, one tile inside the footprint. The rail ends `7` tiles north.
   - Automatic trains therefore get the full building length as braking distance beyond the entrance. In the 370-tile approach test, the train crosses the south edge at `0.314` tiles/tick.
   - The arrival pocket stays behind the veil. Its northernmost rail also provides clearance for an arrival facing an obstruction.
   - The station's train stop window is never shown. Trains never stop at the station, so its limits and signals have no use. `Gui.on_opened` answers an opened `bte-stargate-station` (from the gate, the map, or a schedule) by opening the Stargate window instead.
3. **Entry and exit block signals:**
   - `bte-stargate-entry-signal` sits on the east side of the departure lane at the south edge, facing south, with visible standard signal sprites. It is wired through `defines.wire_origin.script` to a hidden `bte-stargate-entry-control` constant combinator. The combinator outputs `signal-red = 1` whenever the gate cannot accept a train. On `single` bidirectional layouts, both signals at the edge also keep the lane two-way for Factorio's pathfinder.
   - `bte-stargate-exit-signal` sits invisibly on the west side of the arrival lane at the south edge, facing north. It reports whether the rail block just beyond the partner's exit is clear and unreserved.
   - `bte-stargate-train-block` sits invisibly on the departure lane at `BARRIER_Y = 2.5` (spanning `2.0..3.0` relative to center, flush with the veil plane) whenever the gate cannot accept a train. It uses the `bte-stargate-train-barrier` collision layer, added only to rolling stock in `data-final-fixes.lua` (excluding `bte-stargate-tug`). Manual and remotely driven trains stop in front of the veil with no damage, while automatic pathfinding, rail signals, characters, vehicles, and units are unaffected.

On a single track, an incoming reservation closes departures. The barrier stays in place throughout the first carriage's wait in limbo. `release()` removes it just before cloning the carriage. The barrier stays down while carriages pass, including during shutdown. It cannot return while stock overlaps its position or stands north of it.

`index_transfers()` indexes occupied lanes and the train IDs at both ends of every transfer once per `Railway.check`. `admit()` records each accepted train immediately and replaces the arrival ID when removing a tug. A train can still be arriving while it enters another gate. Coupling changes IDs, so the indexes expire at the end of the check.

A locomotive stopped at the barrier can couple to a clone even when the spawn box is clear. If the single track is occupied, `release()` places the first carriage one rail (2 tiles) farther north on the same tick. `move_out()` drives it forward without a tug, which could couple the two trains. The trains meet at speed and the normal collision rules apply.

`Railway.check` runs every `3` ticks. This catches even a nuclear-fueled train crossing `EDGE` well before it reaches the ring plane. It opens a gate's entry signal when all of these hold:

- the gate is open and its departure track is free of inbound reservations;
- its partner is in station mode with no active incoming transfer;
- the partner's `exit_signal` state is `open`;
- enough places are free for the last rejected train, or at least one place if none has been rejected;
- with the travel energy cost on, no train is waiting for more energy ([admission by energy](travel-cost.md#trains)).

Waiting trains stay targeted at the departure gate's own `train-stop` behind the red entry signal. Accepted trains are captured at `EDGE` before they reach that stop. Factorio therefore never pathfinds across surfaces early and never raises false "No path" alerts.

An accepted train holds the [receiving veil](architecture.md#receiving-veil) for the entire transfer, from its acceptance at `EDGE` until its tail clears the partner's ring. A shutdown while its first carriage is still driving to the ring does not close the receiver. No further train is accepted after the shutdown. A one-way receiver cannot take a departure or a handover. An automatic train already past a red signal waits for a new activation.

## Carriage-by-carriage cross-surface cloning

![A train through a gate pair, step by step](train-transit.svg)

A train is accepted when its front crosses `EDGE` into an eligible gate:

- automatic trains bound for the open departure station, including [dispatcher deliveries](logistic-trains.md#dispatch-and-entry);
- manual trains whenever the gate is open.

`Railway.update` then steps the transfer every tick. The departure side and the arrival side run separately, joined by a queue of carriages parked in limbo:

1. **Departure speed and acceleration:** The departing remainder keeps the speed it came in with and gains speed as the whole train would. Locomotive fuel acceleration eases in after the first carriage clears the veil (`EASE_LENGTH`), so trains braking for the stop do not lurch forward. Consists without an active locomotive move at least `0.3` tiles/tick (`65 km/h`).
2. **Parking across the ring plane (`park()`):** When a carriage's rear crosses the ring plane (`RING_PLANE = 2`), the gate:
   - disconnects it from its train;
   - rotates it `180°` (`rotate()` keeps front-to-back orientation when switching from northbound entry to southbound exit);
   - `clone`s it onto its own parking rail on the hidden `bte-stargate-limbo` surface;
   - destroys it on the origin surface.

   The queue entry records the parked carriage, its slot, due tick, camera cut, departure speed, seated driver, and players who had its window open. `next_out` and `sent` bound the live entries. Removing the head clears one slot without shifting the queue.
3. **Waiting in limbo (`LIMBO_TICKS = 204`):** Each carriage has its own deadline. See [Parking in limbo](#parking-in-limbo).
4. **Release at the partner (`release()`):** Once a carriage is due and the arrival pocket has room, it is cloned onto the partner's hidden northern rail, one coupling pitch `(joint_distance + connection_distance) / 2` behind the preceding carriage (`7` tiles for vanilla rolling stock), and the parked copy is destroyed. Its driver is seated again and its window reopens for the players who had it open. The arrival splash starts `SPLASH_PEAK_TICKS` before the carriage is due.
5. **Arrival pace:** `arrival_speed()` divides the distance still needed for the next coupling by the ticks left until that carriage is due. It corrects for actual movement each tick. This keeps an accelerating train on time and a forced push inside the straight pocket. The speed recorded on release (`out_speed`) covers gaps without a future due tick. A clone that failed to couple is discarded before changing the delivery, moving the driver, or destroying the parked original.
6. **Supersonic coupling guard:**
   - Transit speed is capped at `MAX_SPEED = 1.5` tiles/tick (`324 km/h`) while carriages step through the ring. Vanilla nuclear fuel tops out at `1.383` tiles/tick.
   - Modded locomotives that gain more than `0.5` tiles/tick in one engine tick are held at the arrival pace until the final carriage couples.
   - Without this guard, modded supersonic consists outran the straight internal arrival rail before the next wagon spawned, and decoupled. Tests used up to `9.0` tiles/tick top speed and `6.5` tiles/tick manual entry into immediate `180°` curves outside the partner gate.
   - Once the last carriage couples, the train accelerates freely to its modded top speed.

Transfers saved before the wait have no `delay` field. They park and release each carriage in the same tick, and their departure side still waits for room at the partner, as before.

### Parking in limbo

Rolling stock cannot exist off a rail: a headless probe found that `clone` onto a lab-tile surface without rails returns `nil`, while a clone onto a straight rail keeps its cargo and orientation. Each parked carriage therefore gets its own slot of `bte-stargate-rail-hidden` on `bte-stargate-limbo`:

- Slots lie east of the spots that vehicles and units wait on. The grid starts at `x = 113` and fills the east part of the `2048`-tile limbo surface, `8` tiles in from its edges: `226` lanes `4` tiles apart and `56` rows `36` tiles apart, `12,656` slots in all. Rails sit on odd coordinates (measured: a rail placed on an even one moves by a tile).
- Each slot holds `32` tiles of rail, enough for carriages up to `30` tiles long, with a gap to the next slot so parked carriages never couple.
- Reservation requests the chunks under new slots while the train approaches. A slot spans at most two chunks. Rails are laid on first use and kept. Only a cold miss forces synchronous generation. The central parking area is generated separately when a non-rail traveler needs it.
- A manual clone can coast to the end of its track. Parking sets its speed to zero. `Transfer.limbo_surface()` enlarges older surfaces from `32` or `512` tiles and hides the surface for every force. Newly created forces get the same visibility setting.

### Slot reservation

A train is only taken if every one of its carriages has a slot waiting for it.

- `storage.rail_slots` holds the next unused rail number, a stack of returned slots, and the number of reserved places. Free capacity is `12,656 - next + #free - reserved`.
- `start()` reserves a count (`transfer.reserved`) before accepting a train. A downstream transfer adds the upstream queue length and remaining reservation to the physical carriage count. This includes wagons still several gates upstream. The arrival tug is removed first.
- If the pool is short, the train is not taken. An automatic train is held at the edge. The gate records the count (`record.slots_needed`) and keeps its entry signal red until that many slots are free.
- A chained train that cannot reserve enough parking places jams.
- Each parked carriage converts one reservation into a physical rail (`entry.slot`). A failed clone restores the reservation before retrying. A carriage coupled on after acceptance may take an unreserved place.
- Every slot goes back to the pool as its carriage comes out, is wrecked, or is lost. Unused reservations go back once nothing more goes in: when the departure side is done, when the departure gate is destroyed, or when the transfer finishes or aborts.
- A configuration change counts the pool again from the transfers, so a slot lost to an error comes back.

A parked carriage is a whole entity, not a serialized copy. Inventories, item data, fluids, burner progress, equipment grids, quality, and other mods' data survive in the same way as with a direct clone. A configuration change destroys any parked carriage that belongs to no transfer.

### Measured railway cost

A Factorio 2.1.25 headless probe compared two versions of `Railway.check()` at the same simulation tick. The first scanned every transfer at each unready station. The second indexed moving carriages once per check and kept the receiving barrier up during transit. With `48` single-track stations and `24` locomotives in limbo, the mean fell from `0.090 ms` to `0.047 ms` per check over two runs of `1,000` checks. With `192` stations and `96` locomotives in limbo, it fell from `0.86 ms` to `0.19 ms` over two runs of `300` checks. These figures exclude movement and rendering.

A 2.1.28 headless probe measured the former guard cleanup at every transfer completion. With 1,000 stationary carriages in 50 trains, checking all their entities took a median of 1.46 ms per completion across three runs of 100 calls. In the same size test with one train at each of 50 gates, `Guards.stopped` kept 50 positions on the gates and added no entries to the timed table. Completing another transfer no longer scans those carriages.

A Factorio 2.1.25 headless probe timed `Railway.check` and `Railway.update` with `helpers.create_profiler()`. Manual trains entered parallel gates at `0.70` tiles per tick. The figures average three warm runs of `480` ticks each. They measure railway script time, excluding other simulation and rendering costs.

| Workload | Initial limbo implementation | After optimization |
| --- | ---: | ---: |
| One train with five carriages | 0.0054 ms per tick | 0.0045 ms per tick |
| 24 simultaneous trains with 12 carriages each | 0.2051 ms per tick | 0.1439 ms per tick |

On a fresh surface, synchronous generation originally took `33.45 ms` on the first parking tick. With chunk requests at admission, the first check took `5.86 ms` including surface creation. Parking the first carriage twelve ticks later took `0.23 ms`. A train that reaches the veil before generation finishes can still force a synchronous request.

### Drivers in transit

A seated character waits beside the parked carriage. The camera cuts to the partner gate at `entry.switch`, using the [same timing as for travelers](portal-transit.md#character-cutscene-choreography). When the carriage is released, the character is seated in the clone and the cutscene ends.

- **Skipping:** `Riders.reshow` shows the arrival gate until release. `storage.rail_riders` indexes characters, including those already in remote view on entry. `storage.rail_viewers` indexes active viewers. Returning to the character can therefore start a cutscene without taking over an active remote view. `storage.rail_showing` suppresses synchronous controller events from the surface hop.
- **Leaving the game:** `Riders.disconnect` ends the camera before logout. The character keeps its place in the queue. Rejoining before release restores the arrival view. Otherwise the character is seated when its carriage emerges.
- **Lost carriages:** A wreck at the partner throws its driver onto the apron. If the parking clone alone disappears, `Riders.recover` marks its driver as arrived at the receiver to prevent an immediate return trip. Loss of the whole receiver follows the emergency landing rule below.

### Crossing sounds

Each gate plays a random `bte-stargate-wagon` whoosh as it starts `bte-stargate-splash` for a carriage. The six [carriage whooshes](architecture.md#gate-sounds) play at a base gain of 0.49. The splash animation peaks 16 ticks after the sound starts.

Above `WHOOSH_SPEED` (0.5 tiles per tick, or 30 tiles/s), more whooshes overlap. Each plays at `sqrt(30 / speed)` of its normal gain, with speed in tiles per second. At 60 tiles/s, twice as many carriages pass per second. The gain drops to 0.346, so each contributes half the sound energy.

The first carriage starts `bte-stargate-train-body` at normal volume. After 60 ticks, the first loop fades in over the last 0.4 s of the initial sound. The loop repeats every 60 ticks until the last carriage passes. Its own fade ends the bubbling.

## Arrival steering, push-out, and multi-gate chaining

While rolling stock still emerges from the partner gate, `move_out()` drives the arrival consist in one of three states:

- **Script-driven:** Manual trains roll straight south at transfer speed until complete. Manual mode is restored once clear.
- **Self-steering automatic (`steer()`):**
  - An automatic train whose first carriage out is not a south-facing locomotive (a pushed train, or wagons first) gets a tug at its front (see [The tug](#the-tug)). From the first carriage on, it then counts as led by a south-facing locomotive.
  - When the arrived part has a south-facing locomotive, the gate restores its full schedule, train group, interrupts, and temporary stops. It drops surface-specific `rail` targets from the old planet and skips or removes the departure gate's own stop.
  - The train switches to `automatic` at transfer speed, so Factorio's native pathfinder steers it onto switches right outside the gate.
   - Coupling each trailing wagon resets the train to `manual` at schedule index `1`. `drive_itself()` therefore reapplies the active stop index and the `saved.removed` schedule changes after every coupling.
- **Forced push-out (`transfer.pushing`):** An emerging automatic train may start braking before its tail clears the portal (for a red signal, nearby station, or broken rail). Stopping inside the ring would cause a portal pile-up. Instead, `move_out()` switches it to `manual` and pushes it straight on until the final carriage clears the veil or hits an obstruction. It then hands the train back to `automatic`, which re-paths from where it stopped.

### The tug

The tug, `bte-stargate-tug`, is an invisible locomotive. It is copied from Space Exploration's space elevator tug: a blank picture, a zero-width collision box, `connection_distance = 0`, `joint_distance = 0.1`, and a `void` energy source. It takes almost no rail and needs no fuel. It cannot be selected, mined, or blueprinted. It is used in two places:

- **Arrival (`transfer.tug`):** coupled in front of an automatic arriving part with no south-facing locomotive. The part follows its schedule from its first carriage, so it takes the right branch at a junction just outside the gate. The tug is removed when the transfer ends, or when the part is taken into another gate (`hand_over()`).
- **Departure (`transfer.rear_tug`):** coupled behind the rear carriage on the tick the departing train's last north-facing locomotive goes in. The wagons left behind get a locomotive facing in before the tick is drawn. It is not coupled earlier, because coupling gives the train a new id. LTN and Cybersyn 2 lost every delivery whose train changed id before its first carriage was through (their test suites). See [Curved-approach rendering quirk](#curved-approach-rendering-quirk). It is skipped while the train still comes out of another gate, because the next carriage must couple at its rear. It is removed when it reaches the ring.

The departure tug is placed along the line from the rear carriage's neighbour. On a curve that is close enough: the game puts it on the nearest rail and couples it (measured with a headless probe). If it cannot be placed, the transfer goes on without it. A configuration change removes any tug that belongs to no transfer.

### Chained transfers across tight loops

A long train may reach a second station gate while its rear wagons still emerge from the first. `hand_over()` then chains the two transfers:

- The second gate takes speed and steering control.
- The first gate stores the downstream transfer in `forward` and becomes a passive feeder. It checks that the two ends still share a train and appends the remaining carriages to the tail at the downstream pace.
- If the entrance is closed, busy with another train, or not the train's scheduled stop, the first transfer marks `jammed`. Nothing waits in transit for a gate: the first carriage that has no room to come out is wrecked, with every carriage behind it. This is the same for automatic trains and those driven by hand. What is out gets its schedule and mode back, so an automatic train goes on once the way is free.

Tests cover a `31`-carriage train across `4` gate pairs, `8`-carriage logistic trains on tight loops, and a `61`-carriage train spanning three transfers at once. The last case consumes all unreserved capacity after the third gate accepts the train.

### Partner without tracks

The entry signal stays red while the partner has no station, so automatic trains wait. `Station.interlock` gets the signal and the barrier separately: the barrier opens, and a train driven by hand can enter. The signal is the only thing that stops automatic trains. `admit()` takes one that is already past it, such as a long train still emerging from another gate. `start()` sets `trackless` on the transfer. Carriages park in limbo as usual. As each falls due, `derail()` wrecks it in front of the partner instead of calling `release()`:

- The first carriage lands straight ahead of the gate. The others land up to `SLIDE_WIDTH` tiles to either side, and further out the faster the train was (`SLIDE_MIN`, `SLIDE_PER_SPEED`).
- `run_over` hits whoever stands where the carriage lands. The gate takes no damage.
- The carriage and its cargo are destroyed. It leaves an explosion, remnants, and a harmless fire.
- A driver lands on foot beside the wreckage with full control.

The flag is set at admission. The partner is receiving from then on, so its station cannot change during the transfer. LTN and Cybersyn routes still use only station gates of the same force.

### Messages

`scripts/notices.lua` prints chat messages with a map link. `Notices.gate` puts the `bte-stargate-active` signal (`prototypes/signals.lua`) before each gate's name and colors the name cyan, as in the gate window. `report()` sends at most one per train to the train's force and the gate's force: `train-derailed` for a partner without tracks and `train-blocked` for a blocked exit. `Cut.report` sends one message per [cut](#cut-trains) to the train's force and the forces of both gates: `train-cut` with links to both halves, `train-cut-end` if only one is left, `train-cut-lost` if none is, and `train-stopped` if nothing had gone in yet. `collapse()` sends `train-lost` to the train's force when the receiver is destroyed. `advance_link` in `gate.lua` sends `incoming` when a gate of another force starts to open a connection. `shutdown` in `gate.lua` sends `gate-out-of-energy` to the forces of both gates when an open connection closes for the reason `power` or `travel-energy`. `Gate.removed` sends `gate-destroyed` when a finished gate dies, to its owner and to every force that was connected to it or had selected it. Mining a gate or deleting its surface sends nothing.

### Cut trains

`Gate.fail` closes both veils and calls `Gate.cut_train` for a gate that runs out of energy for upkeep or a [travel cost](travel-cost.md#payment), or freezes. `storage.rail_receiving` indexes each transfer by its receiving gate. The transfer keeps both gate IDs and the two-way setting after a planned shutdown. If either required gate fails before the trains are through (`Gate.exhausted`), the same two lookups find both departures.

- **The cut:** compare the leading carriage's bounding box to `RING_PLANE`. Park a carriage whose rear just cleared the plane. Wreck one spanning it, or one that could not be paid for, and kill its driver. Leave a gap intact. `end_departure` releases the remaining reservations and removes the rear tug.
- **Remnants on a gate:** ordinary remnants lie under the gate's floor and disappear when the gate places a hidden part. `data-final-fixes.lua` makes copies called `bte-stargate-<carriage>-remnants` on the `lower-object` layer, with `remove_on_entity_placement = false`. Every carriage wrecked on a gate leaves one of these. The next opening burst clears them, and every other `corpse` in its reach, also with **Deadly opening burst** off (`strike` in `scripts/hazards.lua`). Otherwise they decay after 15 minutes.
- **Rear half:** stops at once, in manual mode.
- **In transit:** `lose_transit` sets `transfer.lost`. `step_out` then calls `lose` for each carriage when it is due: a splash 1.35 times as large, an explosion, a wreck on the gate (`Cut.pile`), and the death of its rider. The dispatchers' `hooks.cut` runs for the first carriage if it is among them, as it carries the delivery.
- **`transfer.cut`** is set if a carriage was lost or some stayed behind. If the whole train is already out, it drives on. The record is plain data, so it survives saves and rebuilds.
- **Front half:** only what is already out. `move_out` sets the speed with `Cut.speed` in `scripts/rail_cut.lua`: steady at first, then braking evenly over at least 4 tiles, or 8 tiles for each tile per tick of speed. The rear stops at `CUT_STOP`, 7 tiles south of the gate's center. That is within reach of the next opening burst. The train stays in automatic mode while it brakes, so that it takes the right branch at a junction. If it has to be pushed (`transfer.pushing`), it stops at `CUT_STOP_PUSHED`, as soon as it is clear of the ring, because a pushed train ignores red signals. `Cut.hold` then keeps it in manual mode until the last wreck is out. In automatic mode, it crept on by about 0.04 tiles a tick, although its speed was set to 0 on every tick (headless test).
- **Standing:** `finish_arrived` removes the tug, restores the schedule with its current stop, and only then sets manual mode, because `go_to_station` switches a train to automatic. Then it calls `hooks.cut` and sends the message.
- **Guard:** a gate can take in a stationary manual train. `scripts/rail_guards.lua` records the unit numbers and positions of cut carriages on that gate's departure lane. Admission checks them only there. A transfer that finishes elsewhere does no work for them. Ordinary arrivals have a separate 300-tick guard.
- **Wrecks:** `Wrecks.blow_up` in `scripts/rail_wrecks.lua` leaves remnants, explosions, and a harmless fire for 10 to 15 s. `Cut.release_wreck` repeats this at the partner when the carriage would have come out (`cut.wreck_at`), once the ring is clear. Reporting a second cut leaves the first wreck's deadline intact.
- **Chains:** if the front half is already going into another gate, `Cut.hand_on` copies the cut to that transfer at once, and the train stops behind the last gate. The wrecks stay with the first transfer. If the second gate fails while the train still comes out of the first, its rear half stops there (`transfer.halted`). Carriages behind it come out only if there is room. The rest are crushed, as at any blocked exit. The first transfer restores `halt_schedule` after the last coupling. Only the last transfer raises the crossing event.

`bte-stargate-cut-test` covers these cases ([testing.md](testing.md#cut-trains)).

### Collisions and gate destruction

Once accepted at `EDGE`, a train cannot back out.

- A carriage cannot be cloned onto a character, vehicle, or unit, so `run_over` clears its place behind the ring first. Both sides hit with `impact` damage equal to their health, as at a [blocked exit](portal-transit.md#blocked-exits). In a headless probe, characters, small biters, and cars died and every wagon arrived. A tank or behemoth biter won, and the wagon was wrecked. Legs of a Spidertron do not block the clone.
- If the emerged front consist is fully blocked for `STUCK_TICKS` with no room for the next clone, `crash()` destroys every carriage still inside the ring (`EMERGED_SLACK`), then each remaining incoming carriage as it falls due (`transfer.crashed`), even if the part ahead has moved on by then. Otherwise a carriage would come out with nothing to couple to and block the track. It spawns explosions and remnants at the partner gate. `wreck()` ejects seated drivers safely onto the central apron.
- Destroying the partner wrecks stock on its internal rails. `collapse()` selects one emergency landing for the entire pending queue, excluding a surface being deleted. Surviving drivers land within three tiles of the same point. The carriages and cargo are destroyed. Each wreck gets an explosion, remnants, and a temporary flame animation and light for `300` to `540` ticks. These effects deal no damage. Connected consists outside both gates keep their schedules.
- Destroying the departure gate wrecks the carriages on its internal rails and restores the schedule of the carriages left outside it. `end_departure()` releases unused capacity. Parked carriages still come out at the partner. The transfer finishes only after the queue empties and the last carriage clears the ring, is handed on, or is wrecked.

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
| **Game scope** | Standalone mod for Factorio 2.1 | Part of the Space Exploration overhaul (0.7.x for Factorio 2.0) | Standalone mod for Factorio 2.1, with or without Space Age |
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
- **Space Exploration:** [Space Exploration](https://mods.factorio.com/mod/space-exploration) by Earendel ([wiki](https://spaceexploration.miraheze.org)), Limited Distribution Only Licence. `scripts/space-elevator.lua` was read at version `0.7.64` for the comparison above. The tug copies the idea and prototype values of its `se-space-elevator-tug`. No code is copied: its license does not allow redistribution.
