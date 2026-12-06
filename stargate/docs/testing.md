# Stargate: Runtime Tests

```sh
./stargate/tests/run-runtime-tests.sh
```

The runner:

1. Packages the mod and checks that the ZIP excludes `tests/`.
2. Smoke-tests a fresh save with the package alone.
3. Runs `stargate/tests/mods/bte-stargate-runtime-test` in a headless save.
4. Repeats steps 2 and 3 in the base game alone, without Space Age, Quality, and Elevated Rails (`BTE_VANILLA=1`).

In the base game the suite uses the base game bill, and the Space Age-only checks do nothing but keep their steps, so the timing stays the same: Aquilo frost, the pentapod strafer, zero gravity, spoilage, and rare quality (`SPACE_AGE`, `STRAFER`, and `RARE` in the helper's `control.lua`).

The prototype tests (`tests/run-prototype-tests.sh`) also check Stargate in the base game, and with `tests/mods/bte-stargate-bill-test`, which replaces the construction bill the way an overhaul mod would.

The helper's `data-final-fixes.lua` shortens the build to 240 ticks, gives the site one spare unfiltered slot, and shrinks the gate's power figures ([architecture.md](architecture.md)). The pass marker is `STARGATE_TEST_PASS`. Failures use `error("STARGATE_TEST_FAIL: ...")`.

### Keeping steps independent of timing

Each step is `{ticks, function}`: it runs that many ticks after the previous one. Gates scan every 3 ticks and check power every 60, so a fixed wait can land a tick or two either side of an event depending on the tick the step starts on. Rules:

- A step that checks something happening (an arrival, a train stopping at a signal) adds `ready = function() ... end`. It runs once its ticks have passed and `ready()` holds, or `STEP_GRACE_TICKS` (900) later, when its own checks report what is wrong.
- Measure things that keep moving (a car driving out) on the tick they happen, not after a fixed wait.
- Judge a dip by when it ends and how much it cost, not by an average over a window whose length depends on timing.
- Clean up a case over the whole gate, ring included, so a leftover carriage cannot hold the next train.

To check, insert an empty step (`{N, function() end},`) at the start of `steps` and run the suite for several `N` (such as 1, 7, 29, and 59). Every run must pass.

## What it verifies

**Construction**
- Slot filters, and each material takes exactly its amount and no more.
- An incomplete delivery waits. A complete one is consumed, and the assembling gate replaces the site in place (position, health fraction).
- A stray stack in the spare slot is spilled.
- The assembling gate shows its six phase pictures in turn and has a progress bar. The finished gate replaces it.
- Mining a half-filled site returns the kit and the delivery. Neither gate can be mined.
- A gate snaps to even coordinates, a rail to odd ones.

**Gates and power**
- Gates unlock in three steps:
  1. `bte-stargate-experimental-gates`.
  2. A character's uncontrolled jump enables `bte-stargate-controlled-jumps` for research. An enemy unit's jump does not.
  3. `bte-stargate-controlled-jumps` unlocks pairing, and `bte-stargate-rail-transit` unlocks station mode.
- Paired and station gates from `0.1.0` unlock their technologies automatically on rebuild.
- Gates pair both ways and refuse pairing changes while a train transfer runs through them. They unpair when the partner dies or changes force. First-jump completion carries over when forces merge.
- Gates open when on, powered, and allowed by their circuit condition, paired or unpaired.
- An unpaired gate's landing spot is the nearest uncharted chunk to the spawn with solid ground (not water) for the traveller's prototype (`character`, `tank`, `spidertron`). Chunks that are all water are skipped.
- Power sharing (`SHARE`: three gates beside a 300 MW load with 100 MW spare).
- Steady-draw mode, on poles and on a global electric network without poles, including the window's power figures. Direct gates and empty switched-off gates leave `storage.active_gates` and rejoin it when power falls short.
- On Aquilo an unheated gate freezes, stays closed, and does not charge. It shows its shared base frost and frozen upper arch.
- A cold site gets a thermometer and its frozen picture but still takes materials. Heat pipes thaw both. Removing a site removes its thermometer.

**Travel** ([portal-transit.md](portal-transit.md))
- A character in the portal goes through the limbo surface to the front of the partner and runs out of the ring. The test uses a bare character entity, since headless runs have no player. The spectator view is untested.
- The character keeps partial health, armor equipment shield and battery charge, rare quality items, spoilage, item tags, partial ammo magazines, and tool durability.
- Deleting an origin surface while a traveller is in limbo recovers cleanly onto a valid surface.
- A completely blocked partner arrival falls back to the sending gate. It never forces placement onto water or obstacles.
- A car, a biter, and a pentapod strafer travel A to B and are inactive in limbo. The car triggers by its centre, even when hugging the side barrier. A car whose centre sits just outside stays. The car arrives facing south with its fuel and drives out.
- A crewed tank and a piloted spidertron cross to another surface with everyone seated. The spidertron walks out.
- An arriving spidertron cannot re-enter the gate it came out of for 60 ticks. It may enter other gates, another spidertron may enter that gate, and a tank is never held. The hold's end is checked in the last step.
- Direct-mode gates cut short of power return to the adaptive request. The once-a-second check finds the shortage within 60 ticks, at a moment that depends on the tick the case starts on. From then, the factory dips for about five ticks (seen: 0.91, 0.59, 0.73, 0.89, 0.94). It must be fully fed again within 10 ticks and lose under 1.5 ticks of its draw. An average over the whole step depended on that start tick and failed when earlier steps moved it.
- Gates off the grid, or on a network with no generation, stand unlit (body variations 13 to 16). Once power arrives the gate charges with red lights. Lamps are yellow while the gate discharges and while the veil forms, and aqua once it settles. The discharge takes 60 ticks: about half the ignition cost is spent after 30 ticks.
- New gates are named after their planet with distinct numbers (`Nauvis gate N`). The GUI, including the station's train stop window being replaced by the Stargate window, is untested because headless runs have no player.
- Characters and vehicles still travel through station-mode gates, even with wagons on the rails. On a single-track gate they step out beside the rail. On a double-track gate they walk down the clear centre strip between the rails.
- Construction sites cannot be placed by hand on a zero-gravity surface. A scripted zero-gravity gate refuses a car.

**Trains** ([railway.md](railway.md))
- Station mode lays rails, a named station, and its signals.
- A crewed train with cargo, fluid, a group schedule, and its next stop crosses surfaces through two-track gates. A train pushed by hand crosses through single-track gates.
- A mode change is refused with a train on the rails.
- New and upgraded gates connect their stop to the last rail inside the north edge. An upgrade keeps the existing stop's unit number.
- A train in automatic mode waits at the closed entry signal while the gate is off or the partner's exit block is occupied. Each entry signal has its wired switch.
- Carriages that do not fit at a partner are smashed, including the last one sent when it stops still in the ring.
- An automatic train inside a gate whose partner cannot receive stops at the edge instead of driving into the ring. It is sent once the gate is paired and arrives in automatic mode.
- A train driven by hand into a closed gate is not taken.
- A long automatic train comes round a U-turn into a gate, its tail further north than its head (chain case 6). It goes in at speed and gains speed as the whole train would, never standing still for a tick. It does not move like its locomotive alone once that is out.
- An automatic train heading for the gate's station crosses the edge at speed, gathers speed through the ring, and arrives coupled at least as fast.
- A train that has reserved its way through the green entry signal is still sent when the gate closes.
- A train of up to nine carriages, automatic or driven by hand at top speed, arrives whole and coupled when the sending gate, the receiving gate, or both switch off as it starts through or partway. Every carriage appears behind the partner's veil. This failed when the part already out drove away faster than the rest was fed in (a seven-carriage train from a save, whose last two wagons came out loose).
- An arriving train drives itself while still arriving and stops at a red signal beyond the partner.
- It takes a branch right after the partner when its path needs one.
- A train pushed by its rear locomotive, coming out six wagons first, takes that branch too, led by a tug. No tug is left afterwards.
- The wagons still going in after their locomotive keep a locomotive facing in (the departure tug).
- A red signal and a standing wagon just beyond the partner, too close for the train: the locomotive comes out and survives, and the rear is wrecked.
- Track broken beyond the partner (no path): the train is pushed out to the rails' end.
- A train with a locomotive at each end, scheduled back through a single-track partner, turns there. It is taken again at once as it reaches the ring instead of standing there with no path.
- Chained gates (each case on fresh surfaces, the train released once every gate is open):
  - A 31-carriage train goes through four gate pairs in a row. On each surface the track loops round from one gate's exit into the next (laid with the rail planner's extensions). The train enters each next gate while its tail still comes out of the one before, with three transfers running at once. It arrives whole, coupled, and heading for its stop.
  - Through two pairs, a train pushed by a locomotive at its rear and a train driven by hand go on the same way.
  - A train whose next stop is not the gate its track leads into, or one driven by hand into a closed gate, jams there and its rest is wrecked. No transfer is left running and nothing is left at the first gate.
- Supersonic modded 5-carriage trains (`max_speed = 9.0`, `braking_force = 200`, hyperfuel) enter cleanly and stay coupled across an immediate 180° curve right outside the partner gate's edge. This covers automatic trains with an empty gate wait condition across staggered 3-tick arrival phases, and trains driven by hand at 6.5 tiles/tick.
- Carriages are taken only once behind the veil. Arrivals land behind the partner's veil.
- The opening animation stops as the veil companions appear, so the two never draw together.
- A double-headed train pulls only with its forward locomotive.
- `trains_limit = 0` holds automatic trains in `destination_full` until raised.
- Cloning across surfaces keeps rolling-stock quality, burner progress, equipment shield and battery charge, cargo wagon bar and slot filters, quality items, spoilage, item tags, partial ammo, tool durability, `500 °C` fluid temperature, artillery shells, and temporary stops. It drops source-surface rail records.
- Destroying a station gate mid-transfer throws a driver on its rails clear. Surviving carriages on both sides return to automatic mode.
- Expired `rail_guard` entries are pruned.
- A removed gate leaves no rails behind.

## Logistic train layouts

The LTN and Cybersyn 2 suites build the same layouts on lab surfaces ([logistic-trains.md](logistic-trains.md)):

- **Multi-hop:** three surfaces linked by two gate pairs (A–B1, then B1's track looping round into B2, B2–C). A direct gate pair (I1–I2) sits on a disconnected rail island. The 8-carriage (`1-6-1`) train is longer than the intermediate surface's loop, so B2 takes its head while its tail still comes out of B1. `Routes.best` skips the unreachable island and routes via A → B2 and back via C → B1.
- **Depot elsewhere:** the depot and requester on one surface, the provider on another (D–E). The train leaves its depot through D to load and comes back through E to deliver.
- **Tie-break:** two surfaces joined by two gate pairs, each gate at one end of a loop, as with B1 and B2. T1–U1 sit on the straight track, and T2–U2 at the loops' other ends, where the stops are. T1's link is made first, so it comes first among the routes, but the pathfinder finds T2 and U2 far cheaper. The delivery must go through T2 and come back through U2.
- **Destroyed:** the depot-elsewhere layout. Every carriage is destroyed once the first has come out of the gate. The dispatcher fails that delivery, and a replacement train completes it.
- **Two-track RHD:** two-track `right`-mode gates, a single-headed (`1-1`) train on one-way right-hand loops, and a dead-end return island. S1 is cheaper than S2 on the away surface, but R1's arrival lane on the home surface cannot reach the depot. Verifies arrival-lane pathfinding, single-headed stop direction, and return-depot reachability (R2 outbound, S2 back).
- **Broken rail:** two parallel gates behind a missing rail piece, repaired at tick 2200. While all routes are blocked, `Routes.best` still schedules the gate route with the fewest hops. The train waits with "No path" and completes the delivery once repaired.

Both suites also check that:

- Each delivery's schedule lists its gates in order.
- Every train goes through its gates, completes its delivery, and returns to its depot.
- Removing B2 and I1 drops the affected connections. Renaming a player train stop to collide with gate D drops D's connection until the colliding stop is removed.

## LTN

```sh
./stargate/tests/run-ltn-tests.sh
```

Runs the packaged mod with LTN and `stargate/tests/mods/bte-stargate-ltn-test`, with the same test power and shrunk gate figures.

- LTN comes from `LTN_MOD` (a mod directory or ZIP named `LogisticTrainNetwork`). Otherwise it is cloned once from its GitHub repository into `~/Library/Caches/bte-factorio/ltn/`.
- The pass marker is `STARGATE_LTN_TEST_PASS`. Failures use `error("STARGATE_LTN_TEST_FAIL: ...")`.
- The test mod's `settings-updates.lua` turns on LTN's advanced cross-surface delivery and `ltn-dispatcher-requester-delivery-reset`. It slows the dispatcher to one cycle every 30 ticks, so trains have left their depots (or already reached a nearby provider) by the time LTN reports their deliveries.

Seven cases run at once, each on its own LTN network: multi-hop (network 1), depot elsewhere as **Advanced** (2), tie-break (4), destroyed (8), two-track RHD (16), broken rail (64), and one LTN-only case:

- **At-provider** (network 32): a high-priority request with a provider on the same surface right ahead of the depot. The train has already loaded at the provider before LTN's slow dispatch cycle raises `on_dispatcher_updated`, so `get_next_logistic_stop` returns `"requester"` instead of `"provider"`.

LTN-specific checks:

- Nine surface connections are registered with LTN: three for multi-hop and one for each other case.
- The multi-hop home depot survives the chained transfer and `requester_delivery_reset`.
- In the destroyed case, LTN fails the delivery itself, and a new train sent to the depot then makes it.
- The at-provider train had already reached its provider when `on_dispatcher_updated` ran.
- Each train's LTN records are cleared once it is home (`ltn_records == 0`).
- Gate D is named `LTN gate D` here (`CS gate D` in Cybersyn 2).

Found while writing it:

- This LTN's stops default to network 0 (none), so the test's stops join network 1.
- A train LTN saw arrive at its depot before reading the stops never counts as parked, so the train is sent after 300 ticks.
- LTN looks for a path from depot to provider only beyond the train's own block, so a signal pair stands between them.

## Cybersyn 2

```sh
./stargate/tests/run-cybersyn-tests.sh
```

Runs the packaged mod with Cybersyn 2, Things (required by Cybersyn 2), and `stargate/tests/mods/bte-stargate-cybersyn-test`, with the same test power and shrunk gate figures.

- The mods come from `CYBERSYN_MOD` and `THINGS_MOD` (mod directories or ZIPs named `cybersyn2` and `0-things`). Otherwise they are cloned once, with their library submodules, from GitHub into `~/Library/Caches/bte-factorio/cybersyn/`.
- The pass marker is `STARGATE_CYBERSYN_TEST_PASS`. Failures use `error("STARGATE_CYBERSYN_TEST_FAIL: ...")`.

Seven cases run: multi-hop, depot elsewhere, tie-break, destroyed, two-track RHD, broken rail, and one Cybersyn 2-only case. They use Cybersyn 2 stations: a station combinator lets every train in, and constant combinators give its true inventory and orders. Each train has its own Cybersyn 2 group.

- **Moving:** the depot-elsewhere layout. The train is launched northwards, and its depot bay is switched behind it right before take-over, so a premature pathfind to the depot inside `renew()` would reverse its path. Verifies that take-over keeps speed along the gate route.

Cybersyn 2-specific checks:

- The gate networks given to Cybersyn 2 join the three multi-hop surfaces into one, and each other case's two surfaces into another.
- Cybersyn 2 takes each train back into its group after the gates.
- In the destroyed case, `Cybersyn.check` hands off `nil`, which cleans up the dead volatile `Cybersyn.Train` in Cybersyn 2.
- In the two-track RHD case, depot reachability is checked through `complete`.
- In the broken-rail case, `Routes.best` must not return `false`, which would crash Cybersyn 2 on cross-surface `add_record`.
- The moving train still has speed after take-over.
- No taken-over record (`cybersyn_records == 0`) and no leaked volatile vehicle in Cybersyn 2 remain at the end.

The provider's stock and the requester's order are cleared once each train has loaded and unloaded. Each case is therefore one delivery, after which the train goes home. LTN's slow-dispatcher case has no counterpart, because Cybersyn 2 calls its route callback immediately before dispatching a train ([logistic-trains.md](logistic-trains.md)).

## Seeing what is drawn

Positions logged by script can be right while the picture is wrong (the drawing glitch in [railway.md](railway.md#curved-approach-rendering-quirk)). To check what a player sees with nobody at the keyboard:

1. Write a probe mod, its directory named after its `info.json` name. It builds the scene in `on_init` on a lab-tile surface, as `tests/mods/bte-stargate-runtime-test` does. To use the gate's test remote interface, name the probe `bte-stargate-runtime-test` and copy that mod's `info.json` and `data-final-fixes.lua` (the test power source). In `on_tick`, around the moment of interest, call `game.take_screenshot({surface = s, position = p, resolution = {w, h}, zoom = 0.5, path = "dir/<tick>.png", show_entity_info = false, daytime = 0})`. Use `helpers.write_file` for the positions it should match. Take one screenshot of the empty track before anything moves, as a reference.
2. Run `./tests/factorio.sh graphics TICKS <stargate directory or ZIP> <probe directory>`. A window opens and closes by itself; leave it alone. Output goes to `~/Library/Caches/bte-factorio/write-data/script-output`, which is cleared at each graphics run. For a player's save, copy it over `base.zip` as in [Replaying a Player Save](../../docs/dev/testing-and-probes.md#replaying-a-player-save), and restore it afterwards.
3. Measure rather than eyeball. At zoom 0.5 a tile is 16 px: `px = resolution / 2 + (world - position) * 16`.
   - Convert frames to raw grey (`ffmpeg -i f.png -vf format=gray -f rawvideo -`).
   - Subtract the reference frame, since static rails otherwise dominate.
   - Sum a narrow column along the track into a profile per frame.
   - Find the shift that best matches consecutive profiles. A train at 0.34 tiles a tick moves 5 to 6 px, so any other value marks a glitch.
   - To compare one frame with logged positions, draw lines at the logged edges (`ffmpeg ... drawbox`) and look.
4. To try a change, copy the mod to a temporary directory and edit and run the copy. The repository and the installed mod stay untouched. A vanilla version of the scene, without this mod, separates the engine's behaviour from the mod's.

## Not covered

Like the other suites, it does not exercise GUI, visuals, or real inserter and belt feeding in a visible game. A visible game runs unattended as in [Seeing what is drawn](#seeing-what-is-drawn). For GUI, a probe there can open a window and call `game.take_screenshot{show_gui = true}`. `player.opened` needs the character within reach.
