# Space Lab: Growth Facility architecture

Technical reference for the <img src="../../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility** (`bte-growth-facility`) entity, visual layering, and sprite geometry. Gameplay mechanics, yields, and recipe tables are documented in the [Space Lab manual](../README.md).

## Single-machine multi-specimen rendering

In Factorio, an `assembling-machine` displays one shared `graphics_set` regardless of which recipe is selected, yet the Growth Facility visually grows four distinct biological species inside its nineteen transparent cloning vats—complete with recipe-specific nutrient broth colors, subsurface vat illumination, and `64`-frame organism growth cycles.

To achieve this natively in the C++ renderer with zero runtime Lua overhead (`Space Lab` has no `control.lua`), each recipe claims one of Factorio's four `crafting_machine_tint` channels (`primary`, `secondary`, `tertiary`, and `quaternary`), setting its own channel to opaque white (`alpha = 1`) and the other three channels to fully transparent (`alpha = 0`):

| Recipe | Tint channel | Fluid tint `(R, G, B)` | Ambient light `(R, G, B)` | Specimen sheet |
| --- | --- | --- | --- | --- |
| **Yumako Cultivation** | `primary` | `(0.72, 0.38, 0.31)` | `(0.85, 0.25, 0.15)` | `specimens-yumako.png` |
| **Jellynut Cultivation** | `secondary` | `(0.78, 0.58, 0.79)` | `(0.90, 0.45, 0.90)` | `specimens-jellynut.png` |
| **Biter Egg Incubation** | `tertiary` | `(0.86, 0.65, 0.37)` | `(1.00, 0.60, 0.20)` | `specimens-biter-egg.png` |
| **Pentapod Egg Incubation** | `quaternary` | `(0.54, 0.77, 0.45)` | `(0.45, 0.95, 0.30)` | `specimens-pentapod-egg.png` |

Both `default_recipe_tint` and `recipe_not_set_tint` set all four channels to zero alpha so unconfigured facilities display empty glass tanks.

## Layer stack and silhouette lighting

`working_visualisations` in `spacelab/prototypes/entities.lua` stacks four layer groups in strict back-to-front order so vat illumination backlights the growing organisms as crisp silhouettes rather than washing them out:

1. **Base hull and shadow (`animation`):** `32`-frame mechanical hull loop (`growth-facility-main.png`) paired with a static ground shadow (`growth-facility-shadow.png`).
2. **Nutrient fluid (`fluid.png` × 4 channels):** `32`-frame liquid surface animation tinted by each recipe's broth color (`always_draw = true` so idle vats retain their contents, paused when not crafting).
3. **Subsurface and surface vat glow (`glow-vat-bottom.png`, `glow-vat-top.png` × 4 channels):** Static additive glow passes tinted by broth color, rendered **behind** the specimens.
4. **Growing specimens (`specimens-<recipe>.png` × 4 channels):** `64`-frame biological growth cycle running at `0.25×` the hull's frame rate, completing one full growth cycle over `8` mechanical loops.
5. **Status lamps and scene light (`glow-lights.png` + `flicker` light):** Additive console, grow-lamp, and roof-beacon highlights plus a radius-`18` colored ground light that fades smoothly when power or ingredients stop.

Because all four `crafting_machine_tint` slots are occupied, adding a fifth distinct visual growth recipe would require either sharing a tint channel or introducing scripted `LuaRendering` overlays.

## Fluid pass-throughs and prototype conventions

- **Three pass-through fluid lanes:** Three `1,000`-unit `input` fluid boxes span west-to-east at tile offsets `y = -2`, `0`, and `+2` (`x = ±4`) with `input-output` flow connections, allowing rows of Growth Facilities to share continuous Water, Steam, and Ammonia manifolds without external underground pipe weaving.
- **Spoilage preservation:** Every `bte-spacelab-growth` recipe sets `preserve_products_in_machine_output = true`, pausing freshness decay on harvested Yumako, Jellynut, Biter Eggs, and Pentapod Eggs until an inserter extracts them.
- **Vanilla subgroup integration:** Space Lab defines no custom crafting tab; items and recipes slot directly into Space Age's `agriculture`, `agriculture-processes`, `space-material`, and `space-crushing` subgroups, and planetary science overrides mutate `data.raw.recipe[...].surface_conditions = nil` in `data-final-fixes.lua` after all other mods load.

## 3D model and isometric projection

All Growth Facility sheets (`spacelab/graphics/entity/growth-facility/`), item mipmaps, and technology artwork are rendered deterministically from Three.js models in `tools/sprites/models/growth-facility*.js` (export commands are listed in [`AGENTS.md`](../../AGENTS.md#generated-assets)). Cylindrical tanks and caps are foreshortened front-to-back by `ROUND_DEPTH = 0.78` so circular geometry matches Factorio's orthographic grid and vanilla building proportions; fluid colors in `prototypes/entities.lua` mirror `VARIANT_COLORS` in `growth-facility.js`.
