# Stargate: Portal transit and emergency landings

This reference covers two runtime modules:

- `scripts/transfer.lua`: how characters, crewed vehicles, and autonomous units cross between Stargates.
- `scripts/destinations.lua`: how interrupted trains find emergency landing sites on visited surfaces.

Train carriages wait on the same limbo surface for at least `204` ticks. Their drivers watch both gates. Destroying the receiver sends all riders still in transit to one emergency landing site. See [Drivers in transit](railway.md#drivers-in-transit) and the [Stargate manual](../README.md).

## Entity transfer classes

Factorio handles players, vehicles, and AI units differently when they move between surfaces. `Transfer` scans open gate portals every `3` ticks and uses one of three paths:

- **Characters (`character`):**
  - The character waits on the hidden `bte-stargate-limbo` surface during a two-stage camera cutscene.
  - It then walks `6.5` tiles south from where it appears, inside the destination portal.
- **Vehicles (`car`, `spider-vehicle`):**
  - The whole vehicle is teleported across surfaces. `LuaControl.teleport` keeps seated drivers, passengers, fuel, inventories, and equipment grids.
  - The vehicle waits in limbo with `disabled_by_script` while seated players watch the same gate cutscenes.
  - On arrival it drives or walks `6.5` tiles south. A car or tank without a driver then slows down by `COAST_BRAKE` each tick and stops about `30` tiles from the ring. Factorio's friction alone let it roll about 75 tiles (headless probe). Spidertron autopilot queues are cleared.
- **Units (`unit`, `spider-unit`):**
  - Factorio's `teleport` rejects cross-surface moves for AI unit types, so biters, spitters, and pentapods are cloned instead.
  - The clone goes into limbo (`disabled_by_script`) and the original is destroyed at the origin.
  - After the transit delay, the unit is cloned to the partner gate and given a southbound `go_to_location` command.

`parking()` cycles through 400 positions in a 20 by 20 grid, 10 tiles apart. All gates share this grid for units and vehicles. Characters on foot wait at the center. The transfer ID selects a position without reserving it. A headless test sent 1,000 small biters through a single gate in one scan. They shared 400 positions, `I` reached 1,000, and all arrived. The [train parking pool](railway.md#parking-in-limbo) still had all 12,656 slots free. This measures simultaneous occupancy. Each unit still needs two clones and its own effects, so large groups can increase the time spent on one tick.

Before any transfer, `Transfer` checks that the traveler's prototype meets the destination surface's `surface_conditions`. For example, it refuses a combustion car into zero pressure.

Travelers appear inside an already open portal or just south of a [receiving veil](architecture.md#receiving-veil), as far from its center [to the side](architecture.md#collision-barriers-and-portal-trigger-zone) as they entered. `Transfer.mark_arrived` records the gate and traveler in `storage.arrived` to prevent an immediate return. Each scan that finds the traveler in that portal renews the hold for `60` ticks (`1 s`). This also covers a Spidertron whose body settles back inside the ring. The hold applies only to that traveler at that gate.

### Safety in limbo

Everything in limbo is indestructible. `Transfer.shield` sets `destructible = false` on the traveler and returns the earlier value, which the transfer or the parked carriage keeps in `shielded`. Every way out restores it: `finish()` in `transfer.lua` (before `crush`), `release()` in `railway.lua`, `Riders.land`, and the recovery of orphaned characters. A traveler that another mod made indestructible stays so. Trips started in an older version have no saved value and are left alone. Clones copy `destructible`, so the clone is restored, not the original. `run_over` works out the damage of a parked carriage itself, so tanks can still wreck one.

This is needed because characters stay active, and all characters on foot share one spot. Personal lasers fire by themselves at hostile characters and vehicles. In a headless test of the earlier version, a hostile character died during the wait. A pentapod killed in limbo also released active wrigglers. With everything indestructible, lasers do not fire at all ([probe](../../docs/dev/factorio-runtime.md)). `Transfer.rebuild` removes units in limbo that belong to no transfer.

### Blocked exits

`Gate.arrival` looks for a free spot up to `ARRIVAL_SHIFT` (3 tiles) from where the traveler should come out, and never behind a receiving veil. If there is none, the traveler is placed there anyway and `crush` in `scripts/transfer.lua` decides who survives. The traveler and each obstacle it touches hit each other with `impact` damage equal to their own health, until one of them is gone. Resistances, armor, and shields apply as usual. In a headless probe, characters and cars died against a locomotive, while tanks and Spidertrons won. Something indestructible always wins.

Nothing can be built in front of the ring, so only characters, vehicles, units, and rolling stock count as obstacles. Biters do not collide with each other, so a pack never crushes itself. A driver rescued from a wrecked carriage still gets a free spot up to 8 tiles away.

### Remote-controlled vehicles

Under Space Age remote driving, `vehicle.get_driver()` returns a `LuaPlayer` instead of a `LuaEntity`. If the remote link stayed active when a tank or Spidertron entered a portal, the player's camera would follow it onto the black `bte-stargate-limbo` surface.

- `Transfer` ejects the remote driver on entry.
- It resets the player's view to the departure surface.
- Remote view does not accept `cutscene` controllers, so held movement keys keep panning normally from the origin gate.

## Character cutscene choreography

![A 204-tick trip with two camera shots, then the walk out](portal-transit.svg)

`Gate.TRAVEL_TICKS` is `204` ticks (`3.4 s`). The camera cuts to the receiver halfway, at tick `102` (`Gate.CUT_TICKS`), for every traveler and carriage. The receiver is [always open](architecture.md#receiving-veil) by then, even if the connection is switched off during the trip. If a gate [fails](architecture.md#a-gate-that-fails), the ring is dark and the traveler dies at tick `204`.

1. **Departure (`102` ticks):**
   - The character moves to `bte-stargate-limbo`.
   - A `cutscene` controller holds the camera on the origin gate and blocks `WASD` camera drift.
   - A fading cyan halo marks the [entry point](architecture.md#collision-barriers-and-portal-trigger-zone). It forms a tall oval on foot and a circle around a vehicle.
2. **Arrival (`102` ticks):**
   - A cutscene camera cannot move to another surface directly. The character is briefly teleported to the destination surface, and a second `cutscene` controller starts on the arrival gate (or the raw landing coordinates).
   - The character returns to limbo in the same tick.
   - The same glow shines on the exit spot, then fades on the traveler as it steps out.
   - The landing glow starts at tick `144`. The [crossing sounds](#crossing-sounds) play when the traveler appears at tick `204`.
3. **Run-out (`6.5` tiles south):**
   - The character appears on the south side of the veil. That gate does not send it back until it has been out of the portal for `60` ticks.
   - It walks south through per-tick `walking_state` updates under a tracking cutscene, so held movement keys cannot cut the walk short.

### Crossing halo

The entry trigger is straight across the gate. The lower edge of the veil curves up at the sides. On foot, `Gate.entry_glow_y` lifts the departure flash and light to follow that edge. The projected veil measures `588` by `499` pixels at `64` pixels per tile. At `2.7` tiles from center the lower edge is about `0.75` tiles higher. A character already farther inside the ring casts the halo at its own position.

`graphics/glow/generate.py` draws the light masks and a separate radial flash. The flash adds light over the veil even in daylight. It starts at full strength and fades over `12` frames of `6` ticks each. The square frames have no offset, so scaling only the width produces a centered oval. The train splash has its own sheet shaped to the ring.

`glow_shape` sizes both effects from the traveler's selection box. The character's `bte-stargate-traveller-tall` light spans about `3.2` by `6.4` tiles. Its flash is `25%` wider and taller to allow for the soft border. Vehicles use `bte-stargate-traveller-round` and scale both axes equally. The flash stays at the crossing point while the light follows the traveler out.

Both `transfer.lua` and `railway.lua` start their animations [half a tick early](../../docs/dev/factorio-runtime.md#tick-order-and-rendering). Factorio advances the animation before it draws the first frame. The offset keeps the last draw on the dim final frame. Without it, the first frame flashes again after `72` ticks for travelers or `64` ticks for train carriages.

### Crossing sounds

`play_crossing` in `scripts/transfer.lua` selects two layers from the traveler's type at each end of the trip. Characters use a random `bte-stargate-person` splash. Vehicles and units use `bte-stargate-vehicle`. Both add a random `bte-stargate-traveller` whoosh. It is softer and quieter than the whoosh of a [train carriage](railway.md#crossing-sounds). Factorio picks a fresh variation at each end. See [gate sounds](architecture.md#gate-sounds) for the mix.

Departure plays at the sending gate. On arrival, `sound_arrival` plays both layers directly to the travelers so camera distance does not reduce their volume. Other players on the destination surface hear them at the landing point. A trip already in progress in an older save uses the same mix. Only the pending arrival's surface and position need to be saved for playback.

### Cutscene safety invariants

- **Skipping cutscenes:** `on_cutscene_cancelled` and `on_cutscene_finished` move a viewer to the arrival shot or end the walk out. Only the saved deadline releases the traveler from limbo.
- **Cross-surface controller restoration:** Calling `exit_cutscene()` right after a cross-surface jump would leave a bodiless camera on the old surface. Every cutscene exit first teleports the bodiless `LuaPlayer` to the character's target surface, then calls `set_controller({type = defines.controllers.character, character = ...})`.
- **Re-entrancy guard:** `exit_cutscene()` fires `on_cutscene_cancelled` synchronously inside the call. Scripted transitions set `storage.leaving_cutscene` so the cancellation handler ignores internal phase switches.
- **Blocked or deleted surfaces:**
  - If a paired gate's exit apron has no valid placement position within `24` tiles, the traveler lands at the sending gate.
  - If either surface is deleted while a traveler is in limbo, the traveler lands on another valid surface.

## Emergency landings

An unpaired gate cannot open. When a receiving station is destroyed, `scripts/destinations.lua` picks one target for its train's riders. A non-train traveler instead tries the sender, the original entry point, and finally a surviving spawn.

1. **Visited surfaces:**
   - Any surface qualifies, not only planets, so worlds made by other mods without planet prototypes work without integration. Space platforms (`surface.platform`) and the transit limbo are excluded.
   - A surface qualifies once the force has charted the chunk at its spawn position or owns a Stargate on that surface. The engine has no "visited" flag of its own.
   - The departure surface is included in the random shuffle.
2. **Uncharted chunk search:**
   - `Destinations` picks a visited surface at random. It moves on to another only when the first has no ground to land on at all, such as open space.
   - On the chosen surface, it scans outward from spawn for the nearest **uncharted** chunk with collision-free solid ground.
   - It inspects up to `32` candidate chunks, out to a `256`-chunk radius. On a bounded surface (`map_gen_settings` width and height), it skips chunks past the edge, which are never charted.
   - When no uncharted chunk is left, it lands on the **charted** chunk farthest from spawn instead, again inspecting up to `32` chunks. This walks the surface's generated chunks, so it only runs in this rare case (a small bounded surface a radar has fully charted).
   - Ground is tested with `find_non_colliding_position` within `radius = 15` of the chunk center. A `spider-vehicle` also needs `"character"` walkability so its legs land on dry ground.
   - Chunks of pure water, ammoniacal ocean, or lava are skipped.

Repeated landing searches cache exhausted surfaces:

| Cached result | Lifetime |
| --- | --- |
| Surfaces with no uncharted chunk left | `600` ticks (the farthest charted chunk is still used) |
| Surfaces with nowhere to land for that traveler | `60` ticks |
