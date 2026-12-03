# Stargate: Runtime Tests

```sh
./stargate/tests/run-runtime-tests.sh
```

The runner packages the mod, checks the ZIP excludes `tests/`, smoke-tests a fresh save with the package alone, then runs `stargate/tests/mods/bte-stargate-runtime-test` in a headless save. The helper's `data-final-fixes.lua` shortens the build to 240 ticks, gives the site one spare unfiltered slot, and shrinks the gate's power figures ([architecture.md](architecture.md)). The pass marker is `STARGATE_TEST_PASS`; failures use `error("STARGATE_TEST_FAIL: ...")`.

## What it verifies

**Construction**
- the slot filters, and that each material takes exactly its amount and no more;
- that an incomplete delivery waits, and a complete one is consumed and replaced in place (position, health fraction) by the assembling gate;
- that a stray stack in the spare slot is spilled;
- that the assembling gate shows its six phase pictures in turn and has a progress bar, and that the finished gate replaces it;
- that mining a half-filled site returns the kit and the delivery, and that neither gate can be mined;
- that a gate snaps to even coordinates while a rail snaps to odd ones.

**Gates and power**
- that gates unlock in three steps (`bte-stargate-experimental-gates` -> a character's uncontrolled jump enabling `bte-stargate-controlled-jumps` for research, while an enemy unit's jump does not -> `bte-stargate-controlled-jumps` unlocking pairing -> `bte-stargate-rail-transit` unlocking station mode), and that pre-existing `0.1.0` paired/station gates unlock their technologies automatically on rebuild;
- that gates pair both ways, refuse pairing changes while a train transfer runs through them, unpair when the partner dies or changes force, and carry first-jump completion over when forces merge;
- that they open when on, powered, and allowed by their circuit condition (paired or unpaired);
- that an unpaired gate's landing spot is the nearest uncharted chunk to the spawn with solid non-water ground for the traveller's prototype (`character`, `tank`, `spidertron`), skipping all-water chunks;
- power sharing (`SHARE`: three gates beside a 300 MW load with 100 MW spare) and the steady-draw mode (both on poles and on a poleless global electric network), including the window's power figures and that direct and empty switched-off gates leave `storage.active_gates` and rejoin it when power falls short.

- that on Aquilo an unheated gate freezes, stays closed, does not charge, and shows its shared base frost and frozen upper arch, that a cold site gets a thermometer and its frozen picture while still taking materials, that heat pipes thaw both, and that removing a site removes its thermometer;

**Travel** ([portal-transit.md](portal-transit.md))
- that a character in the portal is sent to the front of the partner, through the limbo surface, and runs out of the ring (with a bare character entity, since headless runs have no player; the spectator view is untested), preserving partial health, armor equipment shield and battery charge, rare quality items, spoilage, item tags, partial ammo magazines, and tool durability;
- that deleting an origin surface while a traveller is in limbo recovers cleanly onto a valid surface, and that a completely blocked partner arrival falls back to the sending gate rather than forcing placement onto water or obstacles;
- that a car (triggered by its centre even when hugging the side barrier, while one whose centre sits just outside stays), a biter, and a pentapod strafer travel A to B, inactive in limbo, a car arriving facing south with its fuel and driving out;
- that a crewed tank and a piloted spidertron cross to another surface with everyone seated and the spidertron walking out;
- that characters and vehicles still travel through station-mode gates, stepping out beside the rail on a single-track gate and down the clear centre strip between the two rails on a double-track gate even when wagons stand on them;
- that construction sites cannot be manually placed on a zero-gravity surface, and that a scripted zero-gravity gate refuses a car.

**Trains** ([railway.md](railway.md))
- that station mode lays rails, a named station, and its signals;
- that it sends a crewed train with cargo, fluid, a group schedule, and its next stop across surfaces through two-track gates, and a hand-pushed train through single-track ones;
- that it refuses a mode change with a train on the rails, and that both new and upgraded gates connect their stop to the last rail inside the north edge, preserving the existing stop's unit number on upgrade;
- that it keeps a train waiting at the gate's closed entry signal, in automatic mode, while the gate is off or the partner's exit block is occupied, and that each entry signal has its wired switch;
- that it smashes the carriages that do not fit at a partner, including the last one sent when it stops still in the ring;
- that an automatic train inside a gate whose partner cannot receive stops at the edge instead of driving into the ring, is sent once the gate is paired, and arrives in automatic mode; and that a train driven by hand into a closed gate is not taken;
- that a long automatic train coming round a U-turn into a gate, its tail further north than its head, goes in at speed, and gains speed going in as the whole train would, with no tick standing still, not as its locomotive alone once that is out (chain case 6);
- that an automatic train heading for the gate's station crosses the edge at speed, gathers speed through the ring, and arrives coupled at least as fast; that a train which has reserved its way through the green entry signal is still sent when the gate closes; that a train of up to nine carriages, automatic or driven by hand at top speed, arrives whole and coupled when the sending gate, the receiving one, or both are switched off as it starts through or partway, and that every carriage appears behind the partner's veil, which failed when the part already out drove itself away faster than the rest was fed in (a seven-carriage train from a save, whose last two wagons came out loose); that an arriving train drives itself while still arriving and stops at a red signal beyond the partner; that it takes a branch right after the partner that its path needs; and that with a red signal and a standing wagon just beyond the partner, too close for the train, its locomotive comes out and survives and its rear is wrecked; that with the track broken beyond the partner (no path) the train is pushed out to the rails' end; that a train with a locomotive at each end, scheduled back through a single-track partner, turns there and is taken again at once as it reaches the ring, rather than standing there with no path; that a 31-carriage train going through four gate pairs in a row, the track on each surface between looping round from one gate's exit into the next (laid with the rail planner's extensions), goes on into each next gate while its tail still comes out of the one before, with three transfers running at once, and arrives whole, coupled, and heading for its stop; that through two pairs a train pushed by a locomotive at its rear and one driven by hand go on the same way, and that one whose next stop is not the gate its track leads into, or driven by hand into a closed gate, jams there, its rest wrecked, with no transfer left running and nothing left at the first gate (each case on fresh surfaces, the train released once every gate is open);
- that supersonic modded 5-carriage trains (`max_speed = 9.0`, `braking_force = 200`, hyperfuel, both automatic with an empty gate wait condition across staggered 3-tick arrival phases and manually driven in at 6.5 tiles/tick) enter cleanly and stay coupled across an immediate 180° curve right outside the partner gate's edge;
- that it takes carriages only once they are behind the veil and lands arrivals behind the partner's;
- that the opening animation stops as the veil companions appear, so the two never draw together, that at most three waves of the opening run, and that a closing gate ends them;
- that a double-headed train pulls only with its forward locomotive, that `trains_limit = 0` holds automatic trains in `destination_full` until raised, that cloning across surfaces preserves rolling-stock quality, burner progress, equipment shield and battery charge, cargo wagon bar and slot filters, quality items, spoilage, item tags, partial ammo, tool durability, `500 °C` fluid temperature, artillery shells, and temporary stops while dropping source-surface rail records, that destroying a station gate mid-transfer throws a driver on its rails clear while restoring surviving carriages on both sides to automatic mode, that expired `rail_guard` entries are pruned, and that a removed gate leaves no rails behind.

## LTN

```sh
./stargate/tests/run-ltn-tests.sh
```

Runs the packaged mod with LTN and `stargate/tests/mods/bte-stargate-ltn-test` (the same test power and shrunk gate figures). LTN comes from `LTN_MOD` (a mod directory or ZIP named `LogisticTrainNetwork`), or is cloned once from its GitHub repository into `~/Library/Caches/bte-factorio/ltn/`. The pass marker is `STARGATE_LTN_TEST_PASS`; failures use `error("STARGATE_LTN_TEST_FAIL: ...")`. The test mod's `settings-updates.lua` turns on LTN's advanced cross-surface delivery, turns on `ltn-dispatcher-requester-delivery-reset`, and slows its dispatcher to a cycle every 30 ticks, so trains have left their depots (or already reached a nearby provider) by the time LTN reports their deliveries. Seven cases run at once, each on its own LTN network ([logistic-trains.md](logistic-trains.md)):

- **Multi-hop** (network 1): three lab surfaces linked by two gate pairs (A–B1, then B1's track looping round into B2, B2–C) plus a direct 1-hop gate pair (I1–I2) on a disconnected rail island, with an 8-carriage (`1-6-1`) train longer than the intermediate surface's loop so B2 takes its head while its tail is still coming out of B1. `Routes.best` skips the unreachable island I1–I2 and routes via A → B2 and back via C → B1, preserving the home depot across the chained transfer and `requester_delivery_reset`.
- **Advanced** (network 2): the depot and requester on one surface, the provider on another (D–E). The train leaves its depot through D before it loads (D, E).
- **Tie-break** (network 4): two surfaces joined by two gate pairs, each gate on one end of a loop as B1 and B2 are (T1–U1 on the straight track, T2–U2 at the loops' other ends, where the stops are). T1's link is made first, so it comes first of the routes, but the pathfinder finds T2 and U2 far cheaper: the delivery must go through T2 and come back through U2.
- **Destroyed** (network 8): the advanced layout again; every carriage of the train is destroyed once its first has come out of the gate. LTN fails that delivery itself, and a new train sent to the depot then makes it.
- **Two-track RHD** (network 16): two-track `right`-mode gates with a single-headed (`1-1`) train on one-way right-hand loops and a dead-end return island (S1 is cheaper than S2 on the away surface, but R1's arrival lane on the home surface cannot reach the depot). Verifies arrival-lane pathfinding, single-headed stop direction, and return-depot reachability (must pick R2 outbound and S2 back).
- **At-provider** (network 32): high-priority request with a same-surface provider right ahead of the depot, so the train has already reached and loaded at the provider before LTN's slow dispatch cycle raises `on_dispatcher_updated` (`get_next_logistic_stop` returns `"requester"` instead of `"provider"`).
- **Broken rail** (network 64): two parallel gates behind a missing rail piece repaired at tick 2200; verifies `Routes.best` still schedules the shortest-hop gate route when all routes are temporarily blocked so the train waits with "No path" and completes the delivery once repaired.

It verifies:

- that nine surface connections are registered with LTN (multi-hop's three, and one for each of the six other cases);
- that each delivery's schedule has its gates in order and the at-provider train had already reached its provider when `on_dispatcher_updated` ran;
- that every train goes through its gates, completes its delivery, and comes back to its depot (`ltn_records == 0` once home);
- that removing B2 and I1 and renaming a player train stop to collide with `LTN gate D` drops all three affected connections, and destroying the colliding stop restores `LTN gate D`'s connection.

Found writing it: this LTN's stops default to network 0 (none), so the test's stops join network 1; a train LTN saw arrive at its depot before it had read the stops never counts as parked, so the train is sent after 300 ticks; and LTN looks for a path from the depot to the provider only beyond the train's own block, so a signal pair stands between them.

## Cybersyn 2

```sh
./stargate/tests/run-cybersyn-tests.sh
```

Runs the packaged mod with Cybersyn 2, Things (which Cybersyn 2 needs), and `stargate/tests/mods/bte-stargate-cybersyn-test` (the same test power and shrunk gate figures). They come from `CYBERSYN_MOD` and `THINGS_MOD` (mod directories or ZIPs named `cybersyn2` and `0-things`), or are cloned once, with their library submodules, from their GitHub repositories into `~/Library/Caches/bte-factorio/cybersyn/`. The pass marker is `STARGATE_CYBERSYN_TEST_PASS`; failures use `error("STARGATE_CYBERSYN_TEST_FAIL: ...")`.

It runs seven aligned cases on the same layouts, with Cybersyn 2 stations (a station combinator letting every train in, its true inventory and orders from constant combinators), each train in its own Cybersyn 2 group ([logistic-trains.md](logistic-trains.md)):

- **Multi-hop:** three surfaces linked by two gate pairs (A–B1, B2–C) plus a disconnected 1-hop island pair (I1–I2), with an 8-carriage (`1-6-1`) train longer than the intermediate surface's loop so B2 takes its head while its tail is still emerging from B1.
- **Depot elsewhere:** the depot and requester on one surface, the provider on another (D–E). The train leaves its depot through D to load, and comes back through E to deliver.
- **Tie-break:** two surfaces joined by two gate pairs (T1–U1 vs T2–U2); verifies equal-hop pathfinder tie-breaking both ways.
- **Moving:** the depot-elsewhere layout, with the train launched northwards and its depot bay switched behind it right before take-over so a premature pathfind to the depot inside `renew()` would reverse its path; verifies the take-over preserves speed along the gate route.
- **Destroyed:** the depot-elsewhere layout; every carriage of the train is destroyed once its first has come out of the gate. `Cybersyn.check` hands off `nil` (cleaning up the dead volatile `Cybersyn.Train` in Cybersyn 2) and fails the delivery so a replacement train completes it.
- **Two-track RHD:** two-track `right`-mode gates with a single-headed (`1-1`) train on one-way right-hand loops and a dead-end return island; verifies arrival-lane pathfinding, single-headed stop direction, and `complete` depot reachability (R2 outbound, S2 back).
- **Broken rail:** two parallel gates behind a missing rail piece repaired at tick 2200; verifies `Routes.best` schedules the shortest-hop gate rather than returning `false` (which would crash Cybersyn 2 on cross-surface `add_record`) and completes once repaired.

It verifies:

- that the gate networks given to Cybersyn 2 join the three multi-hop surfaces into one, and each other case's two into another;
- that each leg through gates gets the gates, in order, and then its stop;
- that every train loads, unloads, and comes back to its depot in its group, Cybersyn 2 taking each back after the gates;
- that the moving train still has speed once taken over;
- that no taken-over record (`cybersyn_records == 0`) or leaked volatile vehicle in Cybersyn 2 remains at the end;
- that removing B2 and I1 drops the third surface, and renaming a player train stop to collide with `CS gate D` drops its network until the colliding stop is removed.

The provider's stock and the requester's order are cleared once each train has loaded and unloaded, so each case is one delivery and the train then goes home. LTN's slow-dispatcher case has no counterpart, as Cybersyn 2 invokes its route callback immediately before dispatching a train ([logistic-trains.md](logistic-trains.md)).

## Seeing what is drawn

Positions logged by script can be right while the picture is not (the drawing glitch in [railway.md](railway.md#curved-approach-rendering-quirk)). To check what a player sees with nobody at the keyboard:

1. Write a probe mod (its directory named after its `info.json` name) that builds the scene in `on_init` on a lab-tile surface, as `tests/mods/bte-stargate-runtime-test` does. To use the gate's test remote interface, name the probe `bte-stargate-runtime-test` and copy that mod's `info.json` and `data-final-fixes.lua` (the test power source). In `on_tick`, around the moment of interest, call `game.take_screenshot({surface = s, position = p, resolution = {w, h}, zoom = 0.5, path = "dir/<tick>.png", show_entity_info = false, daytime = 0})` and `helpers.write_file` the positions it should match. Take one screenshot before anything moves, as a reference of the empty track.
2. Run `./tests/factorio.sh graphics TICKS <stargate directory or ZIP> <probe directory>`. A window opens and closes by itself; leave it alone. The output is in `~/Library/Caches/bte-factorio/write-data/script-output`, cleared at each graphics run. For a player's save, copy it over `base.zip` as in [Replaying a Player Save](../../docs/dev/testing-and-probes.md#replaying-a-player-save), and restore it afterwards.
3. Measure rather than eyeball. At zoom 0.5 a tile is 16 px: `px = resolution / 2 + (world - position) * 16`. Convert frames to raw grey (`ffmpeg -i f.png -vf format=gray -f rawvideo -`), subtract the reference frame (static rails otherwise dominate), sum a narrow column along the track into a profile per frame, and find the shift that best matches consecutive profiles: a train at 0.34 tiles a tick moves 5–6 px, so any other value marks a glitch. To compare one frame with logged positions, draw lines at the logged edges (`ffmpeg ... drawbox`) and look.
4. To try a change, copy the mod to a temporary directory, edit the copy, and run that, so the repository and the installed mod stay untouched. A vanilla version of the scene, without this mod, separates the engine's behaviour from the mod's.

## Not covered

Like the other suites it does not exercise GUI, visuals, or real inserter and belt feeding in a visible game. A visible game runs unattended as in [Seeing what is drawn](#seeing-what-is-drawn); for GUI, a probe there can open a window and call `game.take_screenshot{show_gui = true}`, and `player.opened` needs the character within reach.
