# Space Lab: Growth Facility architecture

Technical reference for the <img src="../../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility** (`bte-growth-facility`) entity, visual layering, and sprite geometry. Gameplay mechanics, yields, and recipe tables are documented in the [Space Lab manual](../README.md).

## Single-machine multi-specimen rendering

In Factorio, an `assembling-machine` displays one shared `graphics_set` regardless of which recipe is selected. The Growth Facility still shows a different species in its nineteen vats for each of its four recipes, with its own fluid color, vat light, and `32`-frame growth cycle.

This needs no runtime Lua (Space Lab has no `control.lua`). Each recipe uses one of Factorio's four `crafting_machine_tint` channels (`primary`, `secondary`, `tertiary`, and `quaternary`), setting its own channel to opaque white (`alpha = 1`) and the other three channels to fully transparent (`alpha = 0`):

| Recipe | Tint channel | Fluid tint `(R, G, B)` | Ambient light `(R, G, B)` | Specimen sheet |
| --- | --- | --- | --- | --- |
| **Yumako Cultivation** | `primary` | `(0.72, 0.38, 0.31)` | `(0.85, 0.25, 0.15)` | `specimens-yumako.png` |
| **Jellynut Cultivation** | `secondary` | `(0.78, 0.58, 0.79)` | `(0.90, 0.45, 0.90)` | `specimens-jellynut.png` |
| **Biter Egg Incubation** | `tertiary` | `(0.86, 0.65, 0.37)` | `(1.00, 0.60, 0.20)` | `specimens-biter-egg.png` |
| **Pentapod Egg Incubation** | `quaternary` | `(0.54, 0.77, 0.45)` | `(0.45, 0.95, 0.30)` | `specimens-pentapod-egg.png` |

Both `default_recipe_tint` and `recipe_not_set_tint` set all four channels to zero alpha so unconfigured facilities display empty glass tanks.

`tools/sprites/growth-specimens.html?harvest=1` shows one isolated silhouette from each of the four specimen builders. Its scrubber follows the same 64 sampled poses as the sheets, with all four specimens in phase for comparison. In the building the vat phases are staggered. The animals grow inside a closed shell first: the two shell pieces hinge apart around an already formed hatchling, the limbs unfold, and the juvenile continues to grow after leaving the shell. Yumako leaves open at successive branch tips before their fruit swells; Jellynut pods hang from stalks that grow before the pods gain weight.

## Layer stack and silhouette lighting

Both plants begin with the same seed profile. Yumako sends out seven fine rootlets in sequence before the trunk grows. The `32`-frame specimen cycle reserves `24` poses for growth and `8` for harvest. Fruit and pods detach before the stems withdraw; carapace plates or folded limbs separate before the animal is collected. The remaining seed or egg matches the first pose.

`working_visualisations` in `spacelab/prototypes/entities.lua` adds layers over the hull. From back to front, the order is as follows. The vat light is drawn behind the specimens, so they appear as clear silhouettes:

1. **Base hull, shadow and fans:** The hull and shadow each store one frame, repeated for the `16`-frame machine clock. The clock runs at `7.5` frames per second, so one mechanical loop takes `2.1 s` ([how the engine scales animation speed](../../docs/dev/factorio-prototypes.md#animation-speed)). Two small opaque overlays show the fans against their grilles, cropped from the lit scene to retain local shadows and reflections. Each fan has four identical blades: ten evenly spaced poses cover 90°, and playback repeats the sheet six times per mechanical loop, so a fan turns once in `1.4 s`. Lamp highlights animate separately over the unlit lamp housings.
2. **Nutrient fluid (`fluid.png` × 4 channels):** `16`-frame liquid surface animation tinted by each recipe's broth color (`always_draw = true` so idle vats retain their contents, paused when not crafting).
3. **Subsurface and surface vat glow (`glow-vat.png` × 4 channels):** Static additive glow pass combining floor and surface illumination, tinted by broth color and rendered **behind** the specimens.
4. **Growing specimens (`specimens-<recipe>.png` × 4 channels):** `32`-frame biological growth cycle running at `0.25×` the hull's frame rate, completing one full growth cycle over `8` mechanical loops (`17 s`, close to the `15 s` of a fruit craft).
5. **Greenhouse fog (`glow-mist.png`):** A thin layer above the lids and below the roof ribs covers all five rows. Its density rises and falls at different times across the hall, so haze gathers and clears over individual vats without blowing from one wall to the other. One `16`-frame fog cycle spans four building loops; the fog fades when production stops.
6. **Status lamps and scene light (`glow-lights.png` + `flicker` light):** `16`-frame additive console, grow-lamp, and roof-beacon highlights plus a radius-`18` colored ground light that fades smoothly when power or ingredients stop.

Because all four `crafting_machine_tint` slots are occupied, adding a fifth distinct visual growth recipe would require either sharing a tint channel or introducing scripted `LuaRendering` overlays.

## Fluid pass-throughs and prototype conventions

- **Three pass-through fluid lanes:** Three `1,000`-unit `input` fluid boxes span west to east in the default orientation (the building can be rotated) at tile offsets `y = -2`, `0`, and `+2` (`x = ±4`) with `input-output` flow connections, allowing rows of Growth Facilities to share continuous Water, Steam, and Ammonia manifolds without external underground pipe weaving.
- **Spoilage preservation:** Every `bte-spacelab-growth` recipe sets `preserve_products_in_machine_output = true`, pausing freshness decay on harvested Yumako, Jellynut, Biter Eggs, and Pentapod Eggs until an inserter extracts them.
- **Vanilla subgroup integration:** Space Lab defines no custom crafting tab; items and recipes slot directly into Space Age's `agriculture`, `agriculture-processes`, `space-material`, and `space-crushing` subgroups, and planetary science overrides mutate `data.raw.recipe[...].surface_conditions = nil` in `data-final-fixes.lua` after all other mods load.

## 3D model and isometric projection

Blender Cycles renders the hull, glazing and ground shadow. The roof and walls have low opacity because the view into a vat also crosses its cylindrical glass. The fluid and specimen passes stay in WebGL: the fluid uses a bottom-lit shader with scrolling cloud maps, and the specimens use recipe-colored underlights and animated shell opacity. Both renderers use the same parent transforms to place the vats in five staggered rows (3–4–5–4–3).

The six glass walls lean inward by 11° from the deck to the eaves, so the roof is smaller than the floor of the hall. At the deck, each wall stands one inter-vat gap plus a small margin (0.15 tiles on the flat walls) from the nearest outer vat flange, measured perpendicular to the pane. This margin keeps the leaning glass and corner ribs clear of the outer vats and overhead pipe drops. The outline follows the five vat rows rather than a scaled copy of the plinth. The plinth is a sloped hexagonal footing with six corner buttresses, not a square plate, and it keeps its full depth for the fluid connections. The roof peak clears the vat hubs by 0.6 tiles. The ceiling fog is clipped to the smaller outline at the eaves. The controller stands on the exposed south ledge; its red (east) and green (west) terminals are part of the hull. The assembling machine's four `circuit_connector` entries in `prototypes/entities.lua` use the same wire and shadow points because rotating the machine does not rotate its artwork. Reproject those points if the controller moves: at the 50° camera elevation, a tip at `(x, height, z)` draws at `(x, z − height × cot(50°))` in tile units.

All Growth Facility sheets (`spacelab/graphics/entity/growth-facility/`), item mipmaps, and technology artwork are rendered deterministically from Three.js models in `tools/sprites/models/growth-facility*.js` (export commands are listed in [`docs/dev/generated-assets.md`](../../docs/dev/generated-assets.md), modeling rules in [`docs/dev/sprite-modeling.md`](../../docs/dev/sprite-modeling.md)). Cylindrical tanks and caps are foreshortened front-to-back by `ROUND_DEPTH = 0.78` so circular geometry matches Factorio's orthographic grid and vanilla building proportions; fluid colors in `prototypes/entities.lua` mirror `VARIANT_COLORS` in `growth-facility.js`.
