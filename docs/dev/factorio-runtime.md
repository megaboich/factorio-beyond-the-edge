# Factorio 2.1 Runtime Behaviour and Engine Quirks

Runtime facts found the hard way in this repository. Most are absent from the Factorio API documentation. Each item notes how it was established.

## Tick Order and Rendering

- **`on_tick` runs before entity updates:** `on_tick` executes at the start of a tick, before entity updates, and the frame is drawn afterwards. Anything the engine spawns during a tick is drawn for that frame before a script can remove it. A 10-tick handler leaves it on screen for up to ten frames (Warp Drive asteroid clearing).
- **Off-screen smoke culling:** `LuaSurface.create_trivial_smoke` creates nothing when no player can see the target position at that moment. Smoke started off screen never appears even after it would expand into view (Warp Drive activation rings, seen in game). Effects that must appear wherever the player looks use `LuaRendering` objects updated by script instead (`warp-drive/scripts/shockwaves.lua`). Particles may be culled the same way, though that is untested.
- **`LuaRendering` persistence, scaling, and blending:** `LuaRendering` objects can be stored directly in `storage`. `x_scale` and `y_scale` multiply the animation prototype's own `scale`. Colours are premultiplied by alpha, and any colour channel above `1` is read as `0` to `255`. Both `animation` and `render_layer` are writable in place on an existing `LuaRenderObject`, so a drifting sprite can change prototype and layer without recreating the object (verified against `doc-html/runtime-api.json` and Warp Drive runtime tests). Sprites with `blend_mode = "additive"` cannot occlude entities beneath them regardless of `render_layer`; veiling an entity requires `blend_mode = "normal"` on a higher layer (for example `"explosion"`, which draws above `object` and `higher-object-above` while staying below `"projectile"` and `"smoke"`).

## Positional sound

Factorio's local runtime API reference limits `PlaySoundSpecification.volume_modifier` to 0 through 1. To play a louder version of an entity sound, copy its sound definition into a named sound prototype, raise the prototype volume, and play it at the desired position.

## Space Platforms and Surfaces

- **Platform asteroid spawning and clearing cost:** There is no runtime API or `defines.events` event for space platform asteroid spawning (verified against `doc-html/runtime-api.json`). During travel, asteroids spawn on a line about 72 tiles ahead of the foundation's leading edge (`platform_top - 72`, spanning roughly `platform_left - 46` to `platform_right + 47`; headless profiler on an 80×80 platform). Unfiltered `surface.count_entities_filtered({type = "asteroid", limit = 1})` and `find_entities_filtered({type = "asteroid"})` scan every chunk of the platform (about `0.08 ms/tick`), whereas restricting `find_entities_filtered` to the empty north spawn strip is about 10× faster (`0.008 ms/tick`); `platform.destroy_asteroid_chunks({})` costs about `0.5 µs/tick` unfiltered (measured with `helpers.create_profiler()`). The space background also draws faint decorative asteroids that are not entities and cannot be removed by script; do not mistake them for survivors in screenshots.
- **Lightning on space platforms:** `LuaSurface.execute_lightning` rejects space platform surfaces. Create the lightning entity directly instead (`warp-drive/scripts/warp.lua`).

## Entities, Inventories, and Trains

- **`LuaEntity.minable` reads `true` by default:** `LuaEntity.minable` is a script-level toggle that reads `true` even for a prototype with no `minable` table. Check `entity.prototype.mineable_properties.minable` to learn whether an entity can actually be mined.
- **`LuaInventory.set_filter` on occupied slots:** Setting a filter on a slot that already holds a different item leaves the existing stack in place and makes inserters stop adding to that slot (headless test with a burner inserter).
- **Hidden train stops still show map labels:** A train stop with `hidden = true` still receives the game's own station name on the map, so a script-drawn label beside it doubles up (seen in game, Stargate). Verify a label is missing on the entity that should carry it before drawing one.
- **Curved-approach train carriage removal shift:** When a moving train loses a carriage and Factorio makes the far end of the remaining consist its new `front_stock`, the train is drawn shifted along the track from that tick onward by up to two tiles, while `LuaEntity.position` moves smoothly. A train with a locomotive keeps one as its front; a wagon-only remainder gets the far end after a left U-turn (turning east from south), and keeps the near end after a west turn or on straight track. Speed, manual or automatic mode, uncoupling first, and cloning make no difference, and plain vanilla reproduces it (graphics-mode screenshots, Stargate; see [`stargate/docs/railway.md`](../../stargate/docs/railway.md#curved-approach-rendering-quirk)).
- **A locomotive keeps a train's front:** Uncoupling the only locomotive from moving wagons on a left-hand curve made the rear wagon `front_stock` and flipped `speed` from `0.161` to `-0.160`; on a straight track it did not flip. With a locomotive coupled at the rear (even an invisible one with `connection_distance = 0`, `joint_distance = 0.1`, and a zero-width collision box), the sign held, also when it was coupled on the same tick as the split. Headless probe, Stargate tug work.
- **Coupling changes a train's id:** LTN and Cybersyn 2 track deliveries by train id. Coupling extra stock to a train mid-delivery, before a script has handed the delivery on, made both lose it (Stargate dispatcher test suites).
- **Rolling stock created next to a train couples by itself:** `create_entity` of a locomotive one coupling length from a train's end, even on a curve (placed along the line from the end carriage's neighbour), lands on the nearest rail and joins the train without `connect_rolling_stock` (headless probe).
- **`vertical_selection_shift` is required on locomotives:** A locomotive prototype built from scratch fails to load without it, even when it is not selectable (seen at load).

## Mod Lifecycle, Isolation, and Math

- **Same-version reinstalls skip `on_configuration_changed`:** Reinstalling a mod with the same version does not fire `on_configuration_changed`. State upgrades that must reach existing saves during development run from a periodic check instead (`stargate/scripts/railway.lua`, `Railway.maintain`).
- **Cross-mod isolation and event order:** Each mod has its own `storage`, so another mod reads a mod's state only through its remote interface. Event handlers of a mod that depends on another run after the dependency's handlers for the same event.
- **Fixed-increment floating-point ratios:** Ratios built from fixed increments can land just below a step edge (`0.45 * 20 = 8.999...`). Add a small epsilon before `math.floor` when picking a step from them.
