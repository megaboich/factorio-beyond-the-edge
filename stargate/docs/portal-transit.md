# Stargate: Portal transit and random destinations

This reference covers two runtime modules:

- `scripts/transfer.lua`: how characters, crewed vehicles, and autonomous units cross between Stargates.
- `scripts/destinations.lua`: how unpaired experimental gates pick uncharted landing coordinates.

Train transit is covered in [railway.md](railway.md). Gameplay rules are in the [Stargate manual](../README.md).

## Entity transfer classes

Factorio handles players, vehicles, and AI units differently when they move between surfaces. `Transfer` scans open gate portals every `3` ticks and uses one of three paths:

- **Characters (`character`):**
  - The character waits on the hidden `bte-stargate-limbo` surface during a two-stage camera cutscene (`128` departure ticks, then `64` arrival ticks).
  - It then walks `5` tiles south of the destination ring.
- **Vehicles (`car`, `spider-vehicle`):**
  - The whole vehicle is teleported across surfaces. `LuaControl.teleport` keeps seated drivers, passengers, fuel, inventories, and equipment grids.
  - The vehicle waits in limbo with `disabled_by_script` while seated players watch the same gate cutscenes.
  - On arrival it drives or walks `5` tiles south. Spidertron autopilot queues are cleared.
- **Units (`unit`, `spider-unit`):**
  - Factorio's `teleport` rejects cross-surface moves for AI unit types, so biters, spitters, and pentapods are cloned instead.
  - The clone goes into limbo (`disabled_by_script`) and the original is destroyed at the origin.
  - After the transit delay, the unit is cloned to the partner gate and given a southbound `go_to_location` command.

Before any transfer, `Transfer` checks that the traveller's prototype meets the destination surface's `surface_conditions`. For example, it refuses a combustion car into zero pressure.

An arriving Spidertron is recorded in `storage.arrived` with the gate it came out of, for `60` ticks (`1 s`). Its body can come down inside the ring while its legs settle, which would send it straight back. Only that Spidertron at that gate is held. Other gates, other Spidertrons, characters, cars, tanks, and units are never held.

### Remote-controlled vehicles

Under Space Age remote driving, `vehicle.get_driver()` returns a `LuaPlayer` instead of a `LuaEntity`. If the remote link stayed active when a tank or Spidertron entered a portal, the player's camera would follow it onto the black `bte-stargate-limbo` surface.

- `Transfer` ejects the remote driver on entry.
- It resets the player's view to the departure surface.
- Remote view does not accept `cutscene` controllers, so held movement keys keep panning normally from the origin gate.

## Character cutscene choreography

![A character's jump as a timeline: 128 departure ticks, 64 arrival ticks, then the walk out](portal-transit.svg)

A character's trip has three steps:

1. **Departure (`128` ticks, about `2.1 s`):**
   - The character moves to `bte-stargate-limbo`.
   - A `cutscene` controller holds the camera on the origin gate and blocks `WASD` camera drift.
   - The `32`-frame additive `bte-stargate-passage` ripple and a cyan flash play over the veil.
2. **Arrival (`64` ticks, about `1.1 s`):**
   - A cutscene camera cannot move to another surface directly. The character is briefly teleported to the destination surface, and a second `cutscene` controller starts on the arrival gate (or the raw landing coordinates).
   - The character returns to limbo in the same tick.
   - The reversed `bte-stargate-arrival` shimmer converges on the exit spot.
   - Arrival audio (`bte-stargate-arrive`) plays a few ticks after the camera switch, once Factorio's audio listener has settled on the new surface.
3. **Run-out (`5` tiles south):**
   - The character appears in front of the arrival gate.
   - It walks south through per-tick `walking_state` updates under a tracking cutscene, so held movement keys cannot cut the walk short.

### Cutscene safety invariants

- **Skipping cutscenes:** `on_cutscene_cancelled` and `on_cutscene_finished` finish the remaining transit or run-out at once. The skip shortcut never strands a character.
- **Cross-surface controller restoration:** Calling `exit_cutscene()` right after a cross-surface jump would leave a bodiless camera on the old surface. Every cutscene exit first teleports the bodiless `LuaPlayer` to the character's target surface, then calls `set_controller({type = defines.controllers.character, character = ...})`.
- **Re-entrancy guard:** `exit_cutscene()` fires `on_cutscene_cancelled` synchronously inside the call. Scripted transitions set `storage.leaving_cutscene` so the cancellation handler ignores internal phase switches.
- **Blocked or deleted surfaces:**
  - If a paired gate's exit apron has no valid placement position within `24` tiles, the traveller lands at the sending gate.
  - If either surface is deleted while a traveller is in limbo, the traveller lands on a valid planet surface.

## Unpaired random destinations and progression unlock

When an open gate has no partner, `scripts/destinations.lua` picks an uncharted target on a planet the force has already visited:

1. **Visited planets:** A planet qualifies once the force has charted the chunk at its spawn coordinate `(0, 0)` or owns a Stargate on that surface. The departure planet is included in the random shuffle.
2. **Uncharted chunk search:**
   - `Destinations` visits candidate planets in random order.
   - On each, it scans outward from spawn for the nearest **uncharted** chunk with collision-free solid ground.
   - It inspects up to `32` candidate chunks, out to a `256`-chunk radius.
   - Ground is tested with `find_non_colliding_position` within `radius = 15` of the chunk center. A `spider-vehicle` also needs `"character"` walkability so its legs land on dry ground.
   - Chunks of pure water, ammoniacal ocean, or lava are skipped.
3. **Unlocking Controllable Stargate Jumps:**
   - A player character finishing a jump through an unpaired gate, on foot or seated in a vehicle, calls `Gate.record_jump(force)`. Wandering enemy units never trigger it.
   - This enables the `bte-stargate-controlled-jumps` technology for that force. It starts with `enabled = false, visible_when_disabled = true`.
   - Force merges carry over jump completion automatically.

Availability checks cache three results so idle unpaired gates cost almost nothing:

| Cached result | Lifetime |
| --- | --- |
| Whether any destination exists | `60` ticks |
| Fully charted planets | `600` ticks |
| Exhausted water-only scans | `60` ticks |
