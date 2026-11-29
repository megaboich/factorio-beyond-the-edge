# Stargate: Railway mechanics

Technical reference for **Train station** mode (`scripts/railway.lua`, `prototypes/rails.lua`, and station integration in `scripts/gate.lua` and `scripts/gui.lua`). Gameplay rules are documented in the [Stargate manual](../README.md); automated cross-planetary dispatchers (**LTN** and **Cybersyn 2**) are covered in [logistic-trains.md](logistic-trains.md).

Throughout station mode, one design principle governs train handling: **trains behave like standard Factorio trains approaching a standard rail signal until their front crosses the gate's south threshold, and once accepted, the gate completes the entire consist's transfer.**

## Track geometry, recessed stop, and signaling

Stargates never rotate, so internal rail lanes always run north–south: departing trains enter heading **north** and emerge from the partner gate heading **south**. Selecting a station layout (`single`, `right`, or `left`, requiring `bte-stargate-rail-transit`) constructs three coordinated rail elements across the `14×14` footprint:

1. **Internal rails and ramped deck:** Each lane has three `bte-stargate-rail` pieces from the south edge to one tile behind the ring, then four `bte-stargate-rail-hidden` pieces ending flush with the north edge. They sit on the `rail` collision layer alone and render on layer `zero` beneath terrain so player rails snap flush to the south edge while the ground picture (`bte-stargate-body`, `floor-mechanics`) includes the riveted steel ramp and ties, with small directional chevrons for each double-track layout.
2. **Recessed train stop (`bte-stargate-station`):** The stop, named after the gate, stands beside the northernmost departure rail. Its centre is `6` tiles north of `CENTER`, one tile inside the footprint; the rail itself ends `7` tiles north. This gives automatic trains the full length of the building as braking distance beyond the entrance. In the 370-tile approach test the train crosses the south edge at `0.314` tiles/tick. Extending the braking target does not move the arrival pocket, which stays behind the veil. Opening a station gate sets `player.opened = station` and docks the Stargate panel beside Factorio's native train stop GUI via `relative` anchoring (`train_stop_gui`).
3. **Entry and exit block signals:**
   - `bte-stargate-entry-signal` sits on the east side of the departure lane at the south edge (facing south, visible standard signal sprites), wired via `defines.wire_origin.script` to a hidden `bte-stargate-entry-control` constant combinator that outputs `signal-red = 1` whenever the gate cannot accept a train. On `single` bidirectional layouts, placing both signals at the edge also keeps the lane two-way for Factorio's pathfinder.
   - `bte-stargate-exit-signal` sits invisibly on the west side of the arrival lane at the south edge (facing north), reporting whether the rail block immediately beyond the partner's exit is clear and unreserved.

Every `3` ticks—fast enough that even a nuclear-fueled train crossing `EDGE` is always caught well before reaching the ring plane—`Railway.check` opens a gate's entry signal when the gate is open, its partner is in station mode with no active incoming transfer, and the partner's `exit_signal` state is `open` (`~1.2 µs` per gate check across `60` station gates).

Because waiting trains remain targeted at the departure gate's own `train-stop` behind the red entry signal—and accepted trains are captured at `EDGE` before ever reaching that stop—Factorio never attempts to pathfind across surfaces prematurely and never raises spurious "No path" alerts.

## Carriage-by-carriage cross-surface cloning

Once a train's front crosses `EDGE` into an eligible gate (automatic trains whenever the partner is linked—honoring yellow signal reservations even if the gate closes mid-approach—or manual trains whenever the gate is open), `Railway.update` steps the transfer every tick:

1. **Synchronized speed and acceleration:** Both the departing remainder and the emerging arrival consist run at a shared transfer velocity, easing locomotive fuel acceleration in smoothly after the first carriage clears the veil (`EASE_LENGTH`) so trains braking for the stop do not lurch forward. Consists without an active locomotive move at a minimum `0.3` tiles/tick (`65 km/h`).
2. **Cloning across the ring plane:** As each carriage's rear crosses the ring plane (`RING_PLANE = 2`), it is disconnected from its train, rotated `180°` (`rotate()` preserves front-to-back orientation when switching from northbound entry to southbound exit), `clone`d onto the partner's hidden northern rail one exact coupling pitch `(joint_distance + connection_distance) / 2` (`7` tiles for vanilla rolling stock) behind the preceding carriage, and destroyed on the origin surface—firing `bte-stargate-splash` and `stargate-car-in` / `-out` audio on both gates. Seated drivers and open carriage GUIs are transferred to the clone manually.
3. **Supersonic coupling guard:** Portal transit velocity is capped at `MAX_SPEED = 1.5` tiles/tick (`324 km/h`, above vanilla nuclear fuel's `1.383` tiles/tick) while carriages step through the ring, and hyper-accelerating modded locomotives gaining more than `0.5` tiles/tick in a single engine tick are held at transfer speed until the final carriage couples. Without this guard, modded supersonic consists (tested up to `9.0` tiles/tick max speed and `6.5` tiles/tick manual entry into immediate `180°` curves outside the partner gate) outran the straight internal arrival rail before the next wagon spawned and decoupled. Once the last carriage couples, the train accelerates freely to its modded top speed.

## Arrival steering, push-out, and multi-gate chaining

While rolling stock is still emerging from the partner gate, `move_out()` governs the arrival consist across three states:

- **Script-driven:** Manual trains and consists whose leading carriages are unpowered wagons (or rear-facing locomotives) roll straight south at the transfer speed until complete, restoring manual/schedule state once clear.
- **Self-steering automatic (`steer()`):** As soon as the first southbound-facing locomotive emerges, its full schedule, train group, interrupts, and temporary stops are restored (dropping surface-specific `rail` targets from the old planet and skipping or removing the departure gate's own stop), and the train switches to `automatic` at transfer speed so Factorio's native pathfinder steers it cleanly onto track switches right outside the gate. Because coupling each trailing wagon resets Factorio's train to `manual` at schedule index `1`, `drive_itself()` re-applies the active stop index and `saved.removed` schedule adjustments after every coupling while matching departing feed speed to the accelerating head.
- **Forced push-out (`transfer.pushing`):** If an emerging automatic train begins braking before its tail has cleared the portal (for a red signal, nearby station, or broken rail), letting it stop inside the ring would trigger a portal pile-up. Instead, `move_out()` switches it to `manual` and pushes it straight forward until the final carriage clears the veil (or hits a physical obstruction), then hands it back to `automatic` so it re-paths from where it came to rest.

### Chained transfers across tight loops

If a long train (tested with `31`-carriage consists across `4` consecutive gate pairs and `8`-carriage logistic trains on tight loops) reaches the entrance of a second station gate while its rear wagons are still emerging from the first, `hand_over()` chains the two transfers: the second gate assumes speed and steering authority while the first gate becomes a passive feeder (`handed`), appending remaining carriages onto the tail at the second transfer's pace. If the second gate rejects the train (closed manual entry or wrong automatic destination), the first transfer marks `jammed` and wrecks the unemerged remainder cleanly.

### Collisions and gate destruction

Once accepted at `EDGE`, a train cannot back out. If the emerged front consist stands completely blocked for `STUCK_TICKS` with no room for the next clone, `crash()` destroys every carriage still protruding into the ring (`EMERGED_SLACK`) followed by each remaining incoming carriage, spawning explosions and remnants at the partner gate and ejecting seated drivers safely onto the central apron (`wreck()`). Destroying either gate mid-transfer wrecks only the carriages physically occupying the destroyed gate's internal rails while leaving connected consists outside both gates intact with their schedules restored.

## Curved-approach rendering quirk

When a single-headed train (locomotive at the front, wagons behind) approaches a gate southbound and curves **eastward (a left-hand U-turn)** into the northbound entrance, uncoupling the leading locomotive causes Factorio's engine to assign `front_stock` of the wagon-only remainder to its **rear** wagon (flipping its signed `speed` negative). On that tick, Factorio's renderer visually shifts the remaining wagons along the curve by up to two tiles even though every carriage's physical `LuaEntity.position` advances smoothly and the consist arrives whole.

Headless screenshot-profile testing (`testing.md`) confirmed that vanilla Factorio exhibits the exact same sprite jump when splitting a moving wagon string without Stargate installed, and Factorio exposes no API to choose `front_stock`. Bringing the approach track in straight, curving from the right (westward turn), or placing a rear locomotive on the train avoids the visual jump.

## Comparison with RiftRail

Cross-surface carriage transfer in Factorio 2.1 necessarily uses the engine's `disconnect_rolling_stock` → `rotate` → `clone` → `destroy` sequence (also used by Space Exploration's space elevator and RiftRail). While both mods rely on those four engine calls, Stargate builds everything else around standard Factorio block-signal semantics:

| Aspect | RiftRail | Beyond the Edge: Stargate |
| --- | --- | --- |
| **Entry trigger** | Train destroys a `1 HP` collider entity on the portal rail | `3`-tick block check detects front stock crossing `EDGE`; zero damage/death events |
| **Waiting behavior** | Train parks at portal stop; dispatcher scripts inject circuit wait conditions | Train waits in `automatic` mode before a script-wired vanilla `rail-signal` |
| **Exit blockage** | Transfer stalls indefinitely across both surfaces | Partner exit block verified before green signal; mid-transit physical blockages wreck unemerged cars |
| **Arrival steering** | Spawns temporary invisible helper locomotive when wagons lead | Script-driven until first forward locomotive emerges, then native self-steering `automatic` mode |
| **Portal topology** | Directional one-way portals; circuit-selected multi-exit routing | Reciprocal two-way station gates (`Single`, `Double RHD`, `Double LHD`) shared with foot and vehicle travel |

## Provenance

- **Upstream reference:** [RiftRail](https://github.com/VariousTrick/RiftRail) ([Mod Portal](https://mods.factorio.com/mod/RiftRail)), MIT License, copyright 2026 VariousTrick. Studied at version `0.14.3` for Factorio 2.1 (commits `f9cc5effbf14d426baeff45a741019c36721690c` and `6f8279fada47eba8bf5f9b33d9749f24d753726a` across `teleport.lua`, `teleport_factory.lua`, `teleport_math.lua`, `schedule.lua`, and `compat/`).
- **Code ownership:** Studied for the cross-surface carriage-cloning sequence and engine edge cases only; no RiftRail code is copied. Any future borrowed code must retain its MIT notice here.
