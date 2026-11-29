# Stargate: Portal transit and random destinations

Technical reference for how characters, crewed vehicles, and autonomous units cross between Stargates (`scripts/transfer.lua`) and how unpaired experimental gates select uncharted landing coordinates (`scripts/destinations.lua`). Train transit is covered separately in [railway.md](railway.md); gameplay rules are in the [Stargate manual](../README.md).

## Entity transfer classes

Factorio's runtime treats players, vehicles, and AI units differently during cross-surface movement, so `Transfer` (`3`-tick portal scan on open gates) dispatches three specialized paths:

- **Characters (`character`):** Placed onto a hidden `bte-stargate-limbo` surface during a two-stage camera cutscene (`128` departure ticks + `64` arrival ticks) before walking `5` tiles south of the destination ring.
- **Vehicles (`car`, `spider-vehicle`):** Teleported whole across surfaces (`LuaControl.teleport` preserves seated drivers, passengers, fuel, inventories, and equipment grids). Unmanned vehicles wait `disabled_by_script` in limbo while any seated players watch the same gate cutscenes, then drive or walk `5` tiles south on arrival (clearing Spidertron autopilot queues).
- **Units (`unit`, `spider-unit`):** Because Factorio's `teleport` API rejects cross-surface movement on AI unit types, biters, spitters, and pentapods are cloned into limbo (`disabled_by_script`), destroyed at the origin, cloned to the partner gate after the transit delay, and issued a southbound `go_to_location` command.

Before initiating any transfer, `Transfer` verifies that the traveller's prototype satisfies the destination surface's `surface_conditions` (refusing, for example, a combustion car into zero-pressure conditions). Every emerging entity is recorded in `storage.arrived` for `300` ticks (`5 s`) so wide bodies—such as a Spidertron settling its legs inside an open partner gate—never bounce immediately back through the portal.

### Remote-controlled vehicles

When a tank or Spidertron enters a portal under Space Age remote driving (`vehicle.get_driver()` returning a `LuaPlayer` rather than a `LuaEntity`), keeping the remote link active would drag the player's camera onto the black `bte-stargate-limbo` surface. `Transfer` therefore ejects the remote driver on entry and resets their view to the departure surface; because remote view does not accept `cutscene` controllers, held movement keys continue panning normally from the origin gate.

## Character cutscene choreography

A player character's trip spans three synchronized steps:

1. **Departure (`128` ticks, `~2.1 s`):** The character moves to `bte-stargate-limbo` while a `cutscene` controller holds the player's camera on the origin gate (blocking `WASD` camera drift) as the `32`-frame additive `bte-stargate-passage` ripple and cyan flash play over the veil.
2. **Arrival (`64` ticks, `~1.1 s`):** To move a cutscene camera onto another surface, the character is briefly teleported to the destination surface, a second `cutscene` controller is started on the arrival gate (or raw landing coordinates), and the character returns to limbo within the same tick while the reversed `bte-stargate-arrival` shimmer converges on the exit spot. Arrival audio (`bte-stargate-arrive`) waits a few ticks after the camera switch so Factorio's audio listener has settled on the new surface.
3. **Run-out (`5` tiles south):** The character emerges in front of the arrival gate and walks south via per-tick `walking_state` updates under a tracking cutscene so held movement keys cannot cut the clearance walk short.

### Cutscene safety invariants

- **Skipping cutscenes:** `on_cutscene_cancelled` and `on_cutscene_finished` complete the remaining transit or run-out immediately so pressing the skip shortcut never strands a character.
- **Cross-surface controller restoration:** Calling `exit_cutscene()` directly after a cross-surface jump would leave a bodiless camera without a character on its old surface. Every cutscene exit explicitly teleports the bodiless `LuaPlayer` to the character's target surface first and binds `set_controller({type = defines.controllers.character, character = ...})`.
- **Re-entrancy guard:** Because `exit_cutscene()` fires `on_cutscene_cancelled` synchronously inside the call stack, scripted transitions set `storage.leaving_cutscene` so the cancellation handler ignores internal phase switches.
- **Blocked or deleted surfaces:** If a paired gate's exit apron has zero valid placement positions within `24` tiles, landing falls back safely to the sending gate; if either surface is deleted while a traveller is in limbo, landing falls back to a valid planet surface.

## Unpaired random destinations and progression unlock

When an open gate has no partner, `scripts/destinations.lua` selects an uncharted expedition target across planets the force has already visited:

1. **Visited planets:** A planet qualifies once the force has charted the chunk containing its spawn coordinate `(0, 0)` or already owns a Stargate on that surface (the departure planet itself is included in the random shuffle).
2. **Solid-ground uncharted chunk search:** For each candidate planet in random order, `Destinations` scans outward from spawn for the nearest **uncharted** chunk (inspecting up to `32` candidate chunks out to a `256`-chunk radius) containing collision-free solid ground (`find_non_colliding_position` within `radius = 15` of chunk center; `spider-vehicle` additionally requires `"character"` walkability so legs have dry land), automatically skipping pure water, ammoniacal ocean, or lava chunks.
3. **Unlocking Controllable Stargate Jumps:** Completing a jump through an unpaired gate with a player character (on foot or seated inside a vehicle—never triggered by wandering enemy units) calls `Gate.record_jump(force)`, enabling the `bte-stargate-controlled-jumps` technology (`enabled = false, visible_when_disabled = true` at start) for that force. Force merges propagate jump completion automatically.

Availability checks cache whether any destination exists (`60` ticks), fully charted planets (`600` ticks), and exhausted water-only scans (`60` ticks) so idle open unpaired gates incur negligible runtime cost.
