# Stargate: Architecture and grid geometry

Technical reference for the **Beyond the Edge: Stargate** entity lifecycle, `2×2` rail-grid alignment, depth-sorted rendering companions, collision barriers, Aquilo frost mechanics, and 3D sprite geometry. Gameplay mechanics, recipes, and power figures are documented in the [Stargate manual](../README.md).

## Rail-grid alignment and `(1, 1)` center offset

All three Stargate buildings (`bte-stargate-construction-site`, `bte-stargate-assembling`, and `bte-stargate`) share a `14×14` footprint configured with `build_grid_size = 2`, the same `2×2` placement grid used by Factorio rails.

In Factorio's placement engine, an even-width entity on a `2×2` grid always snaps its origin (`entity.position`) to **even** tile coordinates, whereas straight rails snap their centerlines to **odd** tile coordinates. Centering a `14`-tile-wide building symmetrically on `(0, 0)` would place its edges and internal lanes half a rail cell out of alignment.

To place the gate's outer edges on whole rail cell boundaries and align both internal rail beds onto odd coordinates (`4` tiles side apron | `2`-tile rail | `2`-tile center median | `2`-tile rail | `4` tiles side apron), all bounding boxes and sprite shifts are offset **one tile southeast** from `entity.position`:

- **Collision box:** `{{-5.9, -5.9}, {7.9, 7.9}}`
- **Selection box:** `{{-6.0, -6.0}, {8.0, 8.0}}`
- **True geometric center (`CENTER`):** `entity.position + (1, 1)`
- **Sprite shift:** Every exported layer shift adds `{1, 1}` (verified automatically in `stargate/tests/prototypes.py`).

## Three-stage construction lifecycle

Construction replaces three entities in place at identical coordinates while preserving force, quality, and health fraction (`scripts/construction.lua`, `prototypes/construction.lua`, `data-final-fixes.lua`):

1. **Construction Site (`bte-stargate-construction-site`):** A `container` whose slot count and item filters are computed in `data-final-fixes.lua` from resolved stack sizes and published via the `bte-stargate-construction` `mod-data` prototype (`11` slots total: `5` Tungsten Plate, `3` Holmium Plate, `1` Superconductor, `2` Supercapacitor; `quality_affects_inventory_size = false`). Because Factorio containers have no partial-stack insertion limit, requiring exact stack multiples prevents inserter or robot overfill without fragile slot-swapping scripts. (If another mod alters stack sizes unevenly, runtime completion consumes the bill and spills any surplus beside the pad.)
2. **Assembling Stargate (`bte-stargate-assembling`):** Once a `30`-tick check detects a complete bill, the site is replaced by a non-minable `simple-entity-with-owner` cycling `graphics_variation` (`1` through `6`) across `build_ticks` (`3,600` ticks / `60 s`). Stage `1` reuses the Construction Site sprite so the transition is visually seamless, while two `LuaRendering` rectangles draw a progress bar on `entity-info-icon-above` (clearing the tall ring).
3. **Finished Stargate (`bte-stargate`):** A permanent `assembling-machine` (`20,000` health, `gravity >= 0.1`, non-minable, non-deconstructable) locked to a hidden zero-ingredient `bte-stargate-portal` recipe on a `void` energy source. Using an `assembling-machine` provides native circuit-network `Engage when` control (`LuaGenericOnOffControlBehavior`) and native Aquilo freezing (`heating_energy = "1MW"`).

## Depth-sorted companions and elevated Spidertron clearance

Because characters, vehicles, and trains pass directly through the upright ring—standing behind the ring on the north apron and in front of it on the south apron—a single entity sprite anchored near the platform center would sort incorrectly against travellers. `scripts/gate.lua` therefore splits the gate's visuals across position-sorted companions (`models/stargate.js`):

| Companion / layer | Render layer | Anchor position | Visual role |
| --- | --- | --- | --- |
| `integration_patch` (`stargate-floor.png`) | `floor` | Gate origin (`+1, +1` shift) | Recessed concrete basin and central trench beneath rails and vehicles. |
| `bte-stargate` (`shadow.png`) | `object` | Gate origin | Cast ground shadow only. |
| `bte-stargate-body` | `object` | Ring plane (`CENTER + (0, 2)`) | Towers, capacitor racks, lower/mid ring, and cyan (`1`) or red (`2`) glow lamps (with `-single` / `-double` track cutouts in station mode). |
| `bte-stargate-top` | `elevated-object` | Ring plane (`CENTER + (0, 2)`) | Upper arc of the ring and high lamps (`glow-lights-high`), drawn above `under-elevated` Spidertron bodies just like Space Age elevated rails. |
| `bte-stargate-veil` / `-veil-top` | `object` / `elevated-object` | Ring plane (`CENTER + (0, 2)`) | Split `16`-frame (`64`-tick) additive event-horizon shimmer plus a steady `rendering.draw_light` while open; `30`-frame opening and `18`-frame closing animations bridge transitions. |
| `render_mode = "chart"` sprite | Map chart | `CENTER` | Displays `bte-stargate-map` (closed) or `bte-stargate-map-open` (active) in map view, where hidden companions are omitted. |

Lamps are baked dark and matte into the base diffuse sheets so illumination color comes strictly from additive glow layers—preventing red alarm glow over cyan diffuse pixels from washing out to white—and clipping planes ensure no lamp appears in both `body` and `top`.

## Collision barriers and portal trigger zone

To let characters walk freely across the concrete basin while blocking movement through heavy side hardware:

- `bte-stargate` omits `player` and `is_object` from its `collision_mask` (retaining `object` so external buildings and player rails still collide with the footprint).
- `scripts/gate.lua` places hidden indestructible barrier entities (`bte-stargate-side-block` along the east and west capacitor/tower strips beyond `|x| = 3`, plus `bte-stargate-cabinet-block` and `bte-stargate-rack-block` on the front corners) colliding exclusively on a custom `bte-stargate-barrier` layer.
- `data-final-fixes.lua` adds `bte-stargate-barrier` to every ground `character`, `car`, `spider-leg`, and `unit` that already collides with `player`, leaving flying modded entities unobstructed.
- The active **portal zone** spans `|dx| <= 3.0` (wall-to-wall between the side barriers so vehicles hugging a tower cannot slip past) and from `1.0` tile north to `1.5` tiles south of the ring plane (`2.5` tiles deep, exceeding the distance a high-speed car on refined concrete covers between `3`-tick checks). Arrivals emerge `1.9` tiles south of the ring (`dx = 0` on foot/double-track gates, `dx = -2.5` beside the center rail on single-track gates).

## Power bank and Aquilo frost

- **Capacitor companion (`bte-stargate-capacitor`):** A footprint-wide, zero-collision `electric-energy-interface` (`secondary-input`, up to `1.25 GW` input, `0 W` output) driven by `scripts/power_bank.lua` using parameters from `bte-stargate-power` (`10 GJ` capacity, `1 GW` upkeep, `1 GW` charge rate, `200 MW` running refill; see [Power bank mechanics](../../docs/power.md)). Settled full gates enter C++ direct-draw mode after `5 s` and leave `storage.active_gates`, while disengaged gates without `keep_charged` zero their interface and compute exponential decay analytically from `decay_from`.
- **Aquilo freezing (`heating_energy = "1MW"`):** Finished gates freeze natively when unheated on Aquilo (`entity.frozen`), halting charging, keeping the portal closed, switching `body` and `top` to iced variations (`7–9` and `3`) with dark lamps, and adding `bte-stargate-floor-frost` (`floor-mechanics-under-corpse`, above concrete and below station rails). Because Factorio never freezes `container` or `simple-entity-with-owner` prototypes, Construction Sites and Assembling Stargates spawn a hidden zero-collision `assembling-machine` (`bte-stargate-thermometer`, `1 MW` heating) over their footprint (`storage.cold`) to drive visual frost overlays (`bte-stargate-site-frost` and assembling variations `7–12`) while still accepting deliveries and completing assembly.

## 3D model notes

All Stargate sprites (`construction-site`, `assembling-1..5`, `stargate`, `remnants`, icons, and map markers) are rendered from `tools/sprites/lib/stargate-parts.js` and `models/stargate*.js` (commands in [`AGENTS.md`](../../AGENTS.md#generated-assets); interactive layer/audio preview in `tools/sprites/stargate-showcase.html`). Vertical structures apply a subtle inward `lean()` above `y = 0` so side faces remain readable under orthographic projection, and concrete basin tiles sample vanilla `refined-concrete.png` via `FACTORIO_DATA`.
