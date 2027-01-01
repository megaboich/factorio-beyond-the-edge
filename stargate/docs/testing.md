# Stargate: Runtime Tests

```sh
./stargate/tests/run-runtime-tests.sh
```

The runner:

1. Packages the mod and checks that the ZIP excludes `tests/`.
2. Smoke-tests a fresh save with the package alone.
3. Runs `stargate/tests/mods/bte-stargate-runtime-test` in a headless save.
4. Runs `stargate/tests/mods/bte-stargate-cost-test`, the [travel energy cost](#travel-energy-cost) suite.
5. Runs `stargate/tests/mods/bte-stargate-cut-test`, the [cut train](#cut-trains) suite.
6. Runs `stargate/tests/mods/bte-stargate-swap-test`, the [building replacement](#replaced-buildings) suite.
7. Repeats steps 2 to 6 in the base game alone, without Space Age, Quality, and Elevated Rails (`BTE_VANILLA=1`).

In the base game the suite uses the base game bill, and the Space Age-only checks do nothing but keep their steps, so the timing stays the same: Aquilo frost, the pentapod strafer, zero gravity, spoilage, and rare quality (`SPACE_AGE`, `STRAFER`, and `RARE` in the helper's `control.lua`).

The prototype tests (`tests/run-prototype-tests.sh`) also check Stargate in the base game, and with `tests/mods/bte-stargate-bill-test`, which replaces the construction bill the way an overhaul mod would.

The helper's `data-final-fixes.lua` shortens the build to 240 ticks, gives the site one spare unfiltered slot, and shrinks the gate's power figures ([architecture.md](architecture.md)). The pass marker is `STARGATE_TEST_PASS`. Failures use `error("STARGATE_TEST_FAIL: ...")`.

For changes to the opening, also run `node tools/sprites/tests/kawoosh-motion.mjs` and `npm --prefix tools/html-emulator test` from the repository root. The [motion test](kawoosh.md#how-the-foam-returns) follows the same spray patches through the turn. The browser suite compares the rendered frames, rail visibility, and the handover to the open gate. The headless game tests below cover the strike and its timing.

### Keeping steps independent of timing

Each step is `{ticks, function}`: it runs that many ticks after the previous one. Gates scan every 3 ticks and check power every 60, so a fixed wait can land a tick or two either side of an event depending on the tick the step starts on. Rules:

- A step that checks something happening (an arrival, a train stopping at a signal) adds `ready = function() ... end`. It runs once its ticks have passed and `ready()` holds, or `STEP_GRACE_TICKS` (900) later, when its own checks report what is wrong.
- Measure things that keep moving (a car driving out) on the tick they happen, not after a fixed wait.
- Judge a dip by when it ends and how much it cost, not by an average over a window whose length depends on timing.
- Clean up a case over the whole gate, ring included, so a leftover carriage cannot hold the next train.

To check, insert an empty step (`{N, function() end},`) at the start of `steps` and run the suite for several `N` (such as 1, 7, 29, and 59). Every run must pass.

## Replaced buildings

`bte-stargate-swap-test` replaces gate buildings with a copy of the prototype and back, in the way Winter is Coming does. It needs no other mod. The pass marker is `STARGATE_SWAP_TEST_PASS`. It covers:

- A gate that is replaced while it is created, by script and at the end of a construction site.
- The name, ID, destination, tracks, charge, circuit conditions, wires, and readings, with and without events, and with the new building announced before the old one.
- A replacement that fails, and a real removal by script, by death, and after an earlier replacement.
- New gates in the place of an old one: one of another force, with and without the event, and one cloned over another.
- Replacements while two gates open, while they are connected, while a car and a train cross, and while the opening burst holds a character.
- The placement limit, a rebuild after a change of mods, and a broken gate that an older version left behind.
- With Space Age: a gate on Aquilo that freezes in the same moment as it is replaced, thaws, and opens again. A site shows frost on Aquilo, but not on a Nauvis that another mod made cold.
- With a player, in the [rider test](#train-rider-controller-test) run: the open gate window stays open.

The LTN and Cybersyn 2 tests also replace every gate every 330 ticks while their deliveries run.

### Winter is Coming

```sh
WINTER_MOD=~/Downloads/winter-is-coming_1.10.1.zip ./stargate/tests/run-winter-tests.sh
```

The Mod Portal needs an account for downloads, so the runner takes the ZIP from `WINTER_MOD`. `tests/run-all-tests.sh` runs it only if `WINTER_MOD` is set. Last passed with version 1.10.1. Each case is a run of its own:

| Case | Checks |
| --- | --- |
| `seasons` | With the default settings, a connection between Nauvis and Vulcanus stays open through every season, and cars cross. The gate never freezes, and a site shows no frost. |
| `freezing` | With winter speed and consumption at 0, winter freezes a gate and closes its connection. A heated gate opens. Summer thaws the frozen one. |
| `added` | The mod is added to a save. The gates keep their names and destinations. |
| `broken` | A save in which Stargate 0.1.2 lost its gates to the mod. The gates work again as new ones. |
| `uninstalled` | `/wic-uninstall`, then a load without the mod. The gates keep their names and destinations. |
| `removed` | A load without the mod and without `/wic-uninstall`. The game deletes the copies, and nothing of the gates stays behind. |

## Static checks for gate state

The Stargate suites run [LuaLS](../../docs/dev/lua-static-checking.md) before starting Factorio. `./tests/check-lua.py stargate` runs the static checks alone. The runtime suite checks entity validity, event order, and save upgrades.

## What the runtime suite verifies

**Construction**
- Slot filters, and each material takes exactly its amount and no more.
- An incomplete delivery waits. A complete one is consumed, and the assembling gate replaces the site in place (position, health fraction).
- A stray stack in the spare slot is spilled.
- The assembling gate shows its six phase pictures in turn and has a progress bar. The finished gate replaces it.
- Mining a half-filled site returns the kit and the delivery. Neither gate can be mined.
- A gate snaps to even coordinates, a rail to odd ones.

**Gates and power**
- **Ancient Stargate artifacts** stays locked at a recorded total of 9,999 and completes at 10,000, counting scrap on Fulgora, or stone on all surfaces without Space Age. It does not unlock the construction kit, which needs **Stargate artifact decryption**. A force that already has the decryption gets the artifacts. A second site is blocked without Multiple gates per surface research. Construction sites block rivals. A gate ID is never reused.
- Paired and station gates from `0.1.0` unlock their technologies automatically on rebuild.
- Gates pair immediately. They reject changes during activation and outstanding transfers. Any number of gates can select the same destination; a busy one waits until it is free. Gates unpair when a partner dies or changes force. Research carries over on force merges.
- A real combinator selects a destination with `G`. The value 0, no signal, an unknown ID, and the gate's own ID clear it, but not during a connection. A pulse starts the connection. A stop wins over a held start. After cooldown the held start opens the newly addressed gate. Readbacks cover energy, the time since opening (1 from the first moment), the ID of the connected destination (kept while `G` changes, 0 before activation and after closing), time since the last crossing, and the cooldown.
- Both gates retain the last shutdown reason. Check circuit deactivation after re-pairing, manual deactivation after 90 seconds, a timeout across a rebuild, and power loss at either end.
- Headless runs have no audio. The opening probe checks that the machine stays in `working` status on every tick from charging through the open veil. A precharged gate must work during discharge. A disengaged gate must stay disabled while topping up.
- `receiving.lua` checks the one-way receiver from the shared opening to the end of its fade. Overlapping trips share one opening and veil. Without `keep_charged`, the receiver draws nothing even between trips. With `keep_charged`, it keeps its own buffer full with zero upkeep draw. The fade starts `180` ticks after the last arrival.
- Arcs hurt a character 1.7 tiles from the ring, but not one 2.4 tiles away or one at a gate whose burst is harmless. A biter, a character, and a car placed in the sending ring 10 and 120 ticks after ignition die at once. A biter behind the ring survives.
- Nothing outside the ring is destroyed at ignition. At tick 64, when the column reaches full length, the burst destroys a character, a car with its driver, and a wagon. The foam also kills a character just behind the ring. One at the back edge of the gate survives, and so does the station. The dead entities of the gate's own force are credited to no force, so the game raises its alert. The rider test (`BTE_RIDER_TEST=1`) checks the alert itself with a player. Then walkers approach both sides of the barrier. Neither can enter. A train already past the signal stays held through shutdown.
- Chests at the sending gate mark the edges of the four rows south of the gate. The first three are 6 tiles wide. The fourth is 4 tiles wide. A chest on the fifth row survives. At the receiving gate a chest in the last row dies, and only the ghost inside the burst disappears.
- A Spidertron on autopilot and a pentapod approach a second receiving gate from opposite sides. They cannot step across the veil. The Spidertron can cross after shutdown.
- Emergency landing searches skip chunks that are all water and respect the edges of bounded surfaces.
- Power sharing (`SHARE`: three gates beside a 300 MW load with 100 MW spare).
- Steady-draw mode, on poles and on a global electric network without poles, including the window's power figures. Direct gates and empty switched-off gates leave `storage.active_gates` and rejoin it when power falls short.
- On Aquilo an unheated gate freezes, stays closed, and does not charge. It shows its shared base frost and frozen upper arch.
- A cold site gets a thermometer and its frozen picture but still takes materials. Heat pipes thaw both. Removing a site removes its thermometer.

**Travel** ([portal-transit.md](portal-transit.md))
- A character at the front of the portal near the eastern tower enters limbo. A character just outside the portal stays on the apron. The first character casts a tall light at the partner and runs out of the ring. The test uses bare character entities, since headless runs have no player. The spectator view is untested.
- The character keeps partial health, armor equipment shield and battery charge, rare quality items, spoilage, item tags, partial ammo magazines, and tool durability.
- Deleting an origin surface while a traveler is in limbo recovers cleanly onto a valid surface.
- The first traveler expands an old `512 × 512` limbo to `2048 × 2048`. The surface stays hidden for existing forces and a force created during the trip.
- A tank comes out at a partner packed with tanks. If they are indestructible, it dies. If they are nearly broken, it survives with damage and breaks only those it lands on. It never returns to the sending gate. Losses between two of the same force are credited to the neutral force, so the game raises its alert.
- A car, a biter, and a pentapod strafer travel A to B and are inactive in limbo. The car triggers by its center, even when hugging the side barrier. A car whose center sits just outside stays. The car arrives facing south with its fuel and drives out.
- A crewed tank and a piloted Spidertron cross to another surface with everyone seated. Each vehicle casts one round flash on arrival. The Spidertron walks out.
- The character's flash and light line up inside the curved rim near a side tower. The last draw of each character, vehicle, and train splash lands on its final frame. See [render animation timing](../../docs/dev/factorio-runtime.md#tick-order-and-rendering).
- An arriving Spidertron and tank cannot immediately re-enter their arrival gate. The Spidertron can enter another gate, and another Spidertron can enter the arrival gate. A later step checks that the hold expires.
- Direct-mode gates cut short of power return to the adaptive request. The once-a-second check finds the shortage within 60 ticks, at a moment that depends on the tick the case starts on. From then, the factory dips for about five ticks (seen: 0.91, 0.59, 0.73, 0.89, 0.94). It must be fully fed again within 10 ticks and lose under 1.5 ticks of its draw. An average over the whole step depended on that start tick and failed when earlier steps moved it.
- Gates off the grid, or on a network with no generation, stand unlit (the third variation of each layout). Once power arrives the gate charges with red lights. Lamps are yellow while the gate discharges and while the veil forms, and cyan once it settles. Each change takes 60 ticks. An idle gate that starts to charge must turn red from cyan, without going dark first. The discharge takes 60 ticks: about half the ignition cost is spent after 30 ticks.
- New gates are named after their planet with distinct numbers (`Nauvis gate N`). The graphics test checks the gate ID label, the busy marker on other reserved pairs, and the disabled station selector on the receiver.
- Reject station changes at either active end and while the receiving veil lingers after shutdown. Allow changes when the veil clears, including during cooldown if the tracks are empty.
- At plain gates, a character entering 2.7 tiles east of the center comes out 2.7 tiles east of it. Three biters entering side by side come out as far apart as they went in.
- Characters and vehicles still travel through station-mode gates, even with wagons on the rails. They come out at the mirrored offset: on the rail of a single-track gate, 2 tiles beside it, or between the rails of a double-track gate. A wagon parked on the rail where they come out stops them. An empty tank rolls to a stop about 30 tiles from the ring.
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
- A reserved train waits if the gate closes before admission.
- All 11 carriages of a slow train emerge through the same receiving veil across a rebuild. An already open partner keeps two-way travel. Disengaging it with a train inbound preserves the same veil until arrival.
- A train of up to nine carriages, automatic or driven by hand at top speed, arrives whole and coupled when the sending gate, the receiving gate, or both switch off as it starts through or partway. Every carriage appears behind the partner's veil. This failed when the part already out drove away faster than the rest was fed in (a seven-carriage train from a save, whose last two wagons came out loose).
- An arriving train drives itself while still arriving and stops at a red signal beyond the partner.
- It takes a branch right after the partner when its path needs one.
- A train pushed by its rear locomotive, coming out six wagons first, takes that branch too, led by a tug. No tug is left afterwards.
- The wagons still going in after their locomotive keep a locomotive facing in (the departure tug).
- A red signal and a standing wagon just beyond the partner, too close for the train: the locomotive comes out and survives, and the rear is wrecked.
- Track broken beyond the partner (no path): the train is pushed out to the rails' end.
- A train with a locomotive at each end, scheduled back through a single-track partner, turns there. It is taken again at once as it reaches the ring instead of standing there with no path.
- Chained gates (each case on fresh surfaces, the train released once every gate is open):
  - A 31-carriage train goes through four gate pairs in a row. On each surface the track loops round from one gate's exit into the next (laid with the rail planner's extensions). The train enters each next gate while its tail still comes out of the one before. It arrives whole, coupled, and heading for its stop.
  - A 61-carriage train at 0.35 tiles per tick spans three transfers at once. After the third gate accepts it, competing traffic takes every unreserved slot. All 61 carriages must still arrive coupled.
  - Through two pairs, a train pushed by a locomotive at its rear and a train driven by hand go on the same way.
  - An automatic train whose scheduled second gate closes jams there as well. What is out stays coupled, the rest is wrecked, and one message is sent. When that gate opens again, the train goes through without help and drives to its stop.
  - A train whose next stop is not the gate its track leads into, or one driven by hand into a closed gate, jams there and its rest is wrecked. No transfer is left running and nothing is left at the first gate.
- Supersonic modded 5-carriage trains (`max_speed = 9.0`, `braking_force = 200`, hyperfuel) enter cleanly and stay coupled across an immediate 180° curve right outside the partner gate's edge. This covers automatic trains with an empty gate wait condition across staggered 3-tick arrival phases, and trains driven by hand at 6.5 tiles/tick.
- Carriages are taken only once behind the veil. Arrivals land behind the partner's veil.
- Both opening animations stop as the veil companions appear, so the two sets never draw together. The veil light reaches steady intensity before the last three frames.
- A double-headed train pulls only with its forward locomotive.
- `trains_limit = 0` holds automatic trains in `destination_full` until raised.
- Cloning across surfaces keeps rolling-stock quality, burner progress, equipment shield and battery charge, cargo wagon bar and slot filters, quality items, spoilage, item tags, partial ammo, tool durability, `500 °C` fluid temperature, artillery shells, and temporary stops. It drops source-surface rail records.
- Destroying a station gate mid-transfer throws a driver on its rails clear. Surviving carriages on both sides return to automatic mode.
- `limbo.lua` checks independent crossings. A slow train parks without moving and all 11 carriages arrive within one tick of the 204-tick delay. It runs over a character standing behind the ring, where the carriages appear. Each parked carriage contributes one to `I`. Removing a destination stop during transit keeps all three carriages coupled through a sharp turn. A locomotive with no path clears the ring after the sender dies.
- End the connection after a train is accepted but before its first carriage passes the ring. After a deactivation the receiver stays open, both carriages arrive, and it closes 3 s later. A second train waiting behind stays at the sender. After a power loss the train stays at the sender and the receiver closes at once.
- Interrupt an admitted train at timeout, with a carriage spanning the sending veil, and between wagons. Destroy both gates in either order. Verify riders, cargo loss, surviving stock, and free parking capacity.
- After the slow train releases its first carriage, the helper reconstructs the old dense queue and reservation arrays. Both the next tick's upgrade and a subsequent configuration rebuild must preserve free capacity. The rest of the train must still arrive intact.
- A lost parking clone releases its rider at the receiver. Destroying a receiver or deleting its surface lands the riders together on foot. Every carriage still in transit leaves a burning wreck at their landing site. All slots return to the pool.
- Expired `rail_guard` entries are pruned.
- A removed gate leaves no rails behind.

**Other forces, limbo safety, and gates without tracks** (`rivals.lua`)
- A character with personal lasers, a hostile character, a hostile car with an armed driver, and a unit at 5 health wait in limbo together. Nobody is hurt, no offspring appear, and all can be damaged again on arrival. A traveler that was indestructible before stays so. A stray unit in limbo is removed on rebuild. Characters have no player, so the armor fires as it would for a player.
- A gate selects a gate of another force by hand and by ID, and the pair survives the periodic checks. The other force gets one message when the wormhole starts to form.
- A train of one force arrives whole at a station of a hostile force. Dispatcher routes leave that gate out.
- An automatic train waits at the red signal of a gate whose partner has no tracks. Two manual trains enter. Every carriage is wrecked, the driver survives on foot, the gate is undamaged, and all parking slots return. Each force gets one message per train.
- A 15-carriage automatic train spans two gate pairs, and the last gate has no tracks. Every carriage is wrecked there, none is left on the way, and one message is sent.
- A carriage that runs over a car on arrival takes damage, although it cannot be damaged in limbo.
- Destroying the receiver with a train in transit sends one message about the train. The owner and the connected force each get one message about the gate. A gate removed without being destroyed sends none.
- The window test (`BTE_RIDER_TEST=1`) checks the owner in the destination list, the warning for a hostile gate, and the text for a force with a cease-fire.

### Audit regressions

`easy.lua` checks the easy research setting on a new force. Researching or reversing either version of an upgrade does the same to the other. Switching the setting shows the other version of every upgrade, moves the research queue to it, and keeps both the current and saved progress fractions. An easy upgrade grants the same feature.

`review.lua` checks station teardown with cleared circuit slots, upgrading mixed signal tables, remapping and summing readouts, disappearing mod prototypes, and 0.1 enable wires carrying a valid gate ID. It also covers a gate destroyed before the strike, direction changes against a warm route cache, and track downgrades. With different values on red and green, it switches the input and output colors one by one and checks the sums, the gate's own readings, the conditions, and the destination, also after a rebuild. The burst destroys an automatic locomotive that waits at the entry signal with only its front in the zone, but not the wagon behind it. A chain signal on the fourth tile in front of the gate keeps a train safe. A turned tank that touches the corner of the zone is destroyed, and one whose upright box alone would reach it survives. Three tanks on the gate, beside the foam, behind it, and at the front corner, survive too. A gate right beside the burst keeps its health and all its parts. The remains of the locomotive and of two tanks, one of them right at the front of the gate, are still there after the gate has opened and closed. The next burst clears them. A new game starts with **Deadly opening burst** on. The update of a save that has never reviewed the setting turns it off, canceling the review keeps it off, and a later update keeps the chosen value.

Ordinary trains with permanent and temporary gate stops take the open two-way connection and reach their next scheduled stop. One entrance has another destination selected. The other has no destination selected and a lower-ID caller in the dispatcher graph. The graphics run replaces a gate during settings review without changing the removal count.

`tests/mods/bte-stargate-runtime-test/audit.lua` runs after the main steps. Each check carries the number of the 0.2.0 code audit finding it reproduced (the audit list itself is retired; this file and the checks are its record). All checks run and log `AUDIT_FAIL` lines; the last step fails if any did, so one run shows every fault.

- A one-way connection closed while its veils form stops the receiver forming, cancels the burst's strike, and releases the people it held. A held passenger leaves its vehicle like a driver.
- Activate a second sender toward the same receiver immediately after cancellation. A character outside the ring regains its speed modifier on cancellation and survives until the second burst's own strike.
- A drained gate with no inputs releases its private combinator. Cooldown or a new charge wakes it. A disabled stop condition clears even while the bank is empty.
- Remove the upper arch of a double-track gate and rebuild. The arch returns once, the station and barrier keep their identities, and both lanes remain intact.
- With red and green wired, the gate reads its own published signals once. A reading keeps the quality chosen for its signal. A 0.1 condition on `signal-anything` is not migrated.
- A dialer that leaves a double-track destination returns to one-way, and pairing never turns on two-way travel that the map settings forbid.
- The review lists an unpaired two-way gate as a change, and one gate per planet removes extra construction sites. A single-world force without research cannot place a second gate.
- The charge strip shows one red step on a nearly empty bank, half its length in yellow at 54%, and its full length in green only on a full bank. It follows the leak of a sleeping gate that is off the grid, and disappears with the last charge. A frozen gate hides it. An unlinked gate lights neither screen.
- A cloned gate leaves no stray control panel lights, and a gate right beside the clone keeps its pictures. For an unselected station, the dispatcher graph picks the lowest-ID two-way station gate that selected it, ignoring foot gates and one-way stations. A construction site's ghost on an occupied planet is removed when placed.
- A manual locomotive stops before a closed gate without damage. At a single-track receiver another locomotive stops before the ring during transit. The barrier lifts at tick 204. The arriving locomotive emerges with its driver seated, hits the obstruction, and is wrecked in the ring. The collision leaves no transfer pending.
- An automatic train pushed by a rear locomotive also emerges on time. Its leading wagon stays separate from the obstructing train. No tug remains after impact.
- A disconnected sender needs every sending bank full. Two connected gates can wait for either grid to recover. A receiver with `keep_charged` sleeps without power and resumes charging when generation returns.
- A weak supply cannot cover the test bank's leakage at half charge. The window reports the entire leak. The same supply charges an empty bank without an estimate of time to full charge.

The graphics run (`BTE_RIDER_TEST=1`) checks the status and Activate button on a full disconnected sender. A double-track gate waiting for its downgrade opens without an error. A setting changed at once ticks its box in an open review.

## Travel energy cost

`bte-stargate-cost-test` has its own mod because the map setting applies to every gate. It uses the real 10 GJ capacitors and covers:

- **Costs:** characters, vehicles, creatures, locomotives, wagons, cargo, and fluids, distance between planets, and signal `M`. Costs are 0 while the setting is off.
- **Interface:** quotes, and a distance source with valid and invalid answers, including one that asks for a quote itself. `get_gates` lists the gates of one force or all of them, with the destination and both ends of a one-way and a two-way connection while it opens and once it is open, with the end of its operating time.
- **Events:** the test mod runs the example from [the interface reference](mod-interface.md#events), which keeps a list of gates from events alone. Every tick, it is compared with `get_gates`, so a missing gate or connection event fails the suite at any step. Single steps check a gate that is built, named, paired, removed, removed silently by a script, or deleted with its surface, also while it is connected. Others check the closing reasons `manual`, `timeout`, `lost`, and `travel-energy`, a connection that closes before it opens, and a two-way connection. A character, a biter, and a car with its driver raise one event each, and a traveler that dies in the ring raises none. A train that passes through two gates at once raises one event with the ID it had before the first. A handler that destroys a gate as soon as it is built gets its removal one tick later.
- **Travelers:** characters and biters pay once. A character, or a Spidertron with a driver and a passenger, that cannot pay dies, nobody arrives, and the connection closes with the reason `travel-energy`. The character also dies with the deadly opening burst off.
- **Entry signal:** green while no train is turned away. A train that approaches a gate with just enough energy arrives within 3 ticks of one at a full gate.
- **Stacker:** two lanes with chain signals and another one after their junction. With just enough energy, a train loses no time. Without it, two trains stop at their chain signals, and the second one is not slowed down when the first is turned away. The heavier one stays while there is only enough for the lighter one, and both cross in the end. A train is also turned away while another stands in the queue.
- **Uneven lanes:** a heavy train far back in a long lane reserves the way before a light one close to the gate, and the other way round. The gate has to know which one it is.
- **Alerts:** no train may be in the `no_path` state a tick after it entered it, as players would get an alert.
- **Waiting:** an automatic train waits at the signal under its own schedule. It leaves when there is enough energy, when the distance shrinks, or when the setting is turned off. A train that costs more than a full store never leaves.
- **Moving planets:** the cost of a waiting train follows the distance within a second. If the distance changes after the signal has let a train through, the train pays the rate at the start of the crossing. With just enough energy, it loses no wagon when the distance doubles before the ring or during the crossing.
- **Cut trains:** when the energy is used up after a train was let through, one wagon is lost, the locomotive is lost in transit, and the rest stays coupled at the gate in manual mode. A locomotive driven by hand into a gate without energy is lost with its driver. A train still coming out of another gate enters the next one without waiting, and is cut in the same way.
- **Sabotage:** five Spidertrons jump in with a train of 9 carriages that had just enough energy. The energy runs out, and all five are lost with the carriages in transit. The same happens to the carriages when the gate's power supply is cut during the crossing.
- **Too heavy:** a train that no gate can pay for keeps a light one waiting in the other lane of the stacker. The light one goes once the heavy one is removed.
- **Sent elsewhere:** a waiting train gets another destination. It leaves whole, and the entry signal opens.
- **Hidden locomotive:** the cost of a train during its crossing does not include the locomotive that the gate adds.
- **Opening:** a locomotive stands at the red signal when the gate opens with too little energy. It must not get past the signal. The opening burst is harmless here, as it would destroy the locomotive.
- **Packs:** six biters arrive in one scan with energy for two. The third dies, the first two are lost in transit, and the rest stay outside the closed gate.
- **Shutdown:** a started train crosses after the gate is switched off, or is cut if the store runs out.
- **Two-way:** a traveler is paid for by the gate it enters. When that gate runs out, a train going in at the other end is cut.

The pass marker is `STARGATE_COST_TEST_PASS`.

## Cut trains

`bte-stargate-cut-test` cuts trains by taking the power and the charge from a gate, or its heat. Every case has gates of its own, and all run at the same time. The pass marker is `STARGATE_CUT_TEST_PASS`. A case that fails ends with a line in the log, and the others go on. It covers:

- **Both halves:** trains of up to 30 carriages have some at both gates and some in transit. Each half is coupled, stands in manual mode, and has its schedule, current stop, and train group. A manual train starts with its second stop selected. Both halves must keep that selection. The rear of the front half is clear of the ring and at most 4 tiles past the gate's edge. It never gains speed after the failure, brakes for 5 to 45 ticks, and does not creep on afterwards.
- **In transit:** every carriage that is neither out nor left behind is wrecked at the receiving gate, and a driver in transit dies. Both rings are dark 62 ticks after the failure, and the gates stay locked.
- **Where the cut falls:** before anything has come out, in the first carriage, in the last one, in a single locomotive, before anything has gone in, with the whole train in transit, and with all of it out. In the last case and after a normal shutdown, the train drives on and no message about it is sent.
- **Characters, a biter, a car with its driver, and a Spidertron** in transit all die when the power fails, and all arrive after a normal shutdown.
- **Trains:** automatic ones, ones driven by hand at 0.2 to 1.45 tiles per tick, and one pushed by locomotives at its rear, so that a tug leads the front half.
- **Surroundings:** single and double tracks, trains cut in both directions at once, a red signal just past the gate, a freezing gate on Aquilo, and rebuilds between the cut and the stop.
- **Messages:** one per train, with links to where its halves stand, and one about the gate, but not if it froze or was switched off.
- **Planned shutdown:** a train that is going in finishes. If the gate runs out of energy or freezes before it is through, the train is cut. In two-way mode, a power failure at one end cuts both trains even after shutdown.
- **Wrecks:** the carriage in the ring leaves one at each gate, and one in transit leaves one at the receiving gate. They are still there after the gate has closed. When the gates open again, the opening burst clears the wrecks, whether it is deadly or not.
- **Afterwards:** a front half that is switched back to automatic reaches its next stop. When the gates open again, both halves stay where they are, and with the deadly opening burst they lose the carriages in its reach. All timed guards expire even while the halves stand.
- **Chains:** a train of 64 carriages spans two pairs of gates. The first gate fails, and the front half stops behind the last one. In another run the second gate fails, for an automatic train and one driven by hand. The rear half stands there, the carriages without room behind it are wrecked at the gate they come out of, and one message about them is sent. If the second gate is open but a locomotive has just gone in, the train jams as well. What is out arrives coupled, and no carriage is left on the track or in transit.
- **Overlapping failures:** the second gate fails 10 ticks after the first. Each cut gets a message. The first receiver closes at once. The middle part keeps the second gate selected. Only one crossing event carries the original train ID.

The LTN and Cybersyn 2 tests cut two trains on their way to a provider. The long one has its delivery in the front half. The short one loses it in transit. All halves must be free of delivery records before the test removes them. LTN loses all spare parking for 100 ticks during braking and must still fail the delivery. Both Cybersyn 2 halves must have the original depot schedule and group. A new train then makes the delivery.

`BTE_CUT_REPLAY=1 ./stargate/tests/run-runtime-tests.sh` opens the game for the single-track case. It saves while the wreck is pending and again while the front half brakes. Each save runs headlessly in a private test home through the stop and the return to automatic mode. The markers are `STARGATE_CUT_REPLAY_PASS: pending` and `STARGATE_CUT_REPLAY_PASS: braking`.

## Logistic train layouts

The LTN and Cybersyn 2 suites build the same layouts on lab surfaces ([logistic-trains.md](logistic-trains.md)):

- **Multi-hop:** three surfaces linked by two gate pairs (A–B1, then B1's track looping round into B2, B2–C). A direct gate pair (I1–I2) sits on a disconnected rail island. The 8-carriage (`1-6-1`) train is longer than the intermediate surface's loop, so B2 takes its head while its tail still comes out of B1. `Routes.best` skips the unreachable island and routes via A → B2 and back via C → B1.
- **Depot elsewhere:** the depot and requester on one surface, the provider on another (D–E). The train leaves its depot through D to load and comes back through E to deliver. The LTN test replaces E after dispatch. The new gate has the same station name and track but a different ID. The train must cross, deliver, and return home.
- **Tie-break:** two surfaces joined by two gate pairs, each gate at one end of a loop, as with B1 and B2. T1–U1 sit on the straight track, and T2–U2 at the loops' other ends, where the stops are. T1's link is made first, so it comes first among the routes, but the pathfinder finds T2 and U2 far cheaper. The delivery must go through T2 and come back through U2.
- **Destroyed:** the depot-elsewhere layout. Every carriage is destroyed once the first has entered limbo, including parked clones. The dispatcher fails that delivery, and a replacement train completes it.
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

## Checking the sound mix

The prototype suite checks the named sounds and all 24 clips in `resources/audio/`. The hum belongs to the gate's working sound. The charge zap uses a base game file. The sprite preview's **passage** uses the first character splash and whoosh on entry and the second pair on exit.

Run `npm --prefix tools/html-emulator test` for event timing, replay, and train speed checks. To listen, run `npm --prefix tools/html-emulator run serve` and open the [Stargate emulator](http://127.0.0.1:8791/tools/html-emulator/stargate/). Keep **Speed** at 1× and **Volume** fixed. Use **Train speed** to change carriage spacing in time without changing pitch.

1. Press **Activate**. Listen for a steady hum under the arcs, the blast, the rush, and the settling echo. Opening the gate for travel must not replay the blast. Press **Activate** again to check that replay adds neither a second hum nor a shutdown sound.
2. After the echo fades, try **Walk** and **Drive** separately. Each crossing has a splash and a soft whoosh. The second pair should coincide with the traveler's appearance, 3.4 s after departure in the emulator.
3. Select **One track** and 12 carriages. Try **Train outgoing** and **Train incoming** at 18 and 60 tiles/s. Listen for one whoosh per carriage, somewhat louder than **Drive** but not shrill, and continuous bubbling without a jump in volume after the first second. Check the [speed adjustment](railway.md#crossing-sounds) in both directions.
4. Press **Shut down**. The hum stops at once. The hiss ends with the veil after 1 s. The quiet echo lasts another second.

In Factorio, compare an activating gate charging from empty with an idle gate set to **Keep buffer charged**. Only the first should hum. Activate the second once it is full and listen for the hum at discharge. Keep the camera at the same distance from each gate when comparing [playback levels](architecture.md#gate-sounds).

## Seeing what is drawn

Positions logged by script can be right while the picture is wrong (the drawing glitch in [railway.md](railway.md#curved-approach-rendering-quirk)). To check what a player sees with nobody at the keyboard:

1. Write a probe mod, its directory named after its `info.json` name. It builds the scene in `on_init` on a lab-tile surface, as `tests/mods/bte-stargate-runtime-test` does. To use the gate's test remote interface, name the probe `bte-stargate-runtime-test` and copy that mod's `info.json` and `data-final-fixes.lua` (the test power source). In `on_tick`, around the moment of interest, call `game.take_screenshot({surface = s, position = p, resolution = {w, h}, zoom = 0.5, path = "dir/<tick>.png", show_entity_info = false, daytime = 0})`. Use `helpers.write_file` for the positions it should match. Take one screenshot of the empty track before anything moves, as a reference.
2. Run `./tests/factorio.sh graphics TICKS <stargate directory or ZIP> <probe directory>`. A window opens and closes by itself; leave it alone. Output goes to `~/Library/Caches/bte-factorio/write-data/script-output`, which is cleared at each graphics run. For a player's save, copy it over `base.zip` as in [Replaying a Player Save](../../docs/dev/testing-and-probes.md#replaying-a-player-save), and restore it afterwards.
3. Measure rather than eyeball. At zoom 0.5 a tile is 16 px: `px = resolution / 2 + (world - position) * 16`.
   - Convert frames to raw gray (`ffmpeg -i f.png -vf format=gray -f rawvideo -`).
   - Subtract the reference frame, since static rails otherwise dominate.
   - Sum a narrow column along the track into a profile per frame.
   - Find the shift that best matches consecutive profiles. A train at 0.34 tiles a tick moves 5 to 6 px, so any other value marks a glitch.
   - To compare one frame with logged positions, draw lines at the logged edges (`ffmpeg ... drawbox`) and look.
4. To try a change, copy the mod to a temporary directory and edit and run the copy. The repository and the installed mod stay untouched. A vanilla version of the scene, without this mod, separates the engine's behavior from the mod's.

### Train rider controller test

Run `BTE_RIDER_TEST=1 ./stargate/tests/run-runtime-tests.sh` to run only the graphics test. It uses the same packaged mod and lab layouts as the headless suite. It creates a character if the graphics benchmark starts without one. Let the window close on its own. The success marker is `STARGATE_RIDER_PASS`.

The headless suite has no player, so this is the only run that builds the settings review window. Before the crossings, the test turns off two-way travel as if under Mod settings. The review must open, scroll only the settings list, and offer **Cancel** beside **Apply**. **Cancel** must close it and keep the applied value. Run this test after any change to `scripts/settings_review.lua`.

The test also opens the window of a gate with a wired combinator (A = 7, B = 5). It checks the green condition row, a condition between two signals, the signal or constant dialog, and the color checkboxes. Before that it reverses research while a window is open: the direction switch, the train station section, and the circuit panel must disappear and return. The circuit panel must also need a wire, and the header must say when there is none. At the end it turns off two-way travel, which must hide only the direction switch. Screenshots are in `script-output/stargate-gui/`. Run this test after any change to `scripts/gui.lua`, `scripts/circuit_gui.lua`, or `scripts/circuit_picker.lua`.

1. Skip the departure cutscene 15 ticks into the wait. The player must watch the unpowered receiver without leaving limbo early. At tick 55 the test invokes the leave and join handlers. The camera must release the character on logout and resume the arrival shot on return. On arrival the gate window must show **Receiving only** and disable **Activate**. Check that the window shows the local gate's circuit ID, previews its surface, and reports the steady receiving veil.
2. Enter while in remote view. Switch back to the character during the wait. The camera must show the receiver and the original character must be seated after arrival.
3. Ride normally until the camera changes surface. Destroy the receiving gate. The player must regain control of the same character on foot, outside limbo.
4. Walk through the first gate again. Skip the arrival shot. The character must remain in limbo until tick 204. After deactivation, try to select a gate in the second pair. A busy gate can be selected and becomes the destination. The picker explains the competing connection. The notice clears when the second pair closes.

Run `BTE_RIDER_TEST=replay ./stargate/tests/run-runtime-tests.sh` to include save and reload checks. The graphics run takes three temporary autosaves during the first crossing. Each runs headlessly from a private cache. The runner checks for a separate `STARGATE_RIDER_REPLAY_PASS` marker for each snapshot.

| Ticks after the locomotive enters | Snapshot |
| ---: | --- |
| 6 | Only the locomotive has entered. |
| 115 | All four carriages are parked. |
| 214 | The locomotive has emerged. The three wagons are still parked. |

Each replay must restore the original character and seat, four coupled carriages on the destination surface, zero active transfers, and the original free capacity. The default headless suite and `BTE_RIDER_TEST=1` create no autosaves.

For a live check, keep a second player connected so the server keeps ticking. Disconnect the rider during the departure shot. Rejoin once during the wait and once after arrival on separate trips. An early return should show the receiving gate. A late return should give control of the original character in the arriving carriage.

## Not covered

The headless suite does not exercise GUI, visuals, or real inserter and belt feeding in a visible game. The rider test calls the disconnect handlers in single player. Network disconnections and multiplayer synchronization require a live session. A visible game runs unattended as in [Seeing what is drawn](#seeing-what-is-drawn). For GUI, a probe there can open a window and call `game.take_screenshot{show_gui = true}`. `player.opened` needs the character within reach.

Multiplayer is documented as experimental in the manual, the changelog, and the Mod Portal page, because no session with several connected players has been run. Check these before removing that label:

- Two players of hostile forces cross on foot at the same time, with personal lasers equipped. Neither is hurt in transit, and both can be hurt after arrival.
- A player disconnects while crossing on foot, in a vehicle, and as a train driver, then rejoins before and after the arrival time. The character must not stay in limbo or stay indestructible.
- Each player sees only their own crossing cutscene.
- Two players of different forces have windows open for the same pair of gates while one of them activates it.
- Chat messages reach every player of the right forces, and no others.
- No desync occurs during any of these.
