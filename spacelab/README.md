# Beyond the Edge: Space Lab

**Beyond the Edge: Space Lab** is a standalone post-game mod for **Factorio: Space Age**. With it, a space platform can produce all 12 science packs without supplies from planets.

The mod adds:

- **Asteroid recipes** for the <img src="../docs/icons/crusher.png" width="24" height="24" alt=""> Crusher and the <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant. They produce <img src="../docs/icons/tungsten-ore.png" width="24" height="24" alt=""> Tungsten Ore, <img src="../docs/icons/holmium-ore.png" width="24" height="24" alt=""> Holmium Ore, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> Uranium Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> Ammonia, <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> Lithium Brine, and <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> Fluorine.
- <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> **Flurolite**, a rare mineral from asteroids that contains lithium and fluorine.
- The <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility**, a building that grows <img src="../docs/icons/yumako.png" width="24" height="24" alt=""> Yumako and <img src="../docs/icons/jellynut.png" width="24" height="24" alt=""> Jellynut and multiplies <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> Biter Eggs and <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> Pentapod Eggs.
- **Science packs in orbit:** The <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, and <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic Science Packs can be crafted on space platforms.

[![Watch the Space Lab demo on YouTube](../media-posts/spacelab/video/thumbnail-small.jpg)](https://www.youtube.com/watch?v=uR_VQmMyfWI)

## Technologies

Each technology costs all 12 science packs and requires <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium Science Pack research.

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-asteroid-stone-processing.png" width="48" height="48" alt=""><br>**Asteroid Stone Processing** | 1,200 × 120 s | Stone-focused crushing and both ammonia recipes. |
| <img src="../docs/icons/technology/bte-flurolite-processing.png" width="48" height="48" alt=""><br>**Flurolite Processing** | 1,200 × 120 s | Flurolite-focused crushing, Shattered Synthesis, and both condensation recipes. |
| <img src="../docs/icons/technology/bte-growth-facility.png" width="48" height="48" alt=""><br>**Growth Facility** | 1,200 × 120 s | The <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> Growth Facility and its four recipes. |

## Asteroid processing

All recipes in this section accept productivity modules.

### Crusher recipes

Each common asteroid chunk has two new recipes. Stone-focused crushing is faster and produces twice as much stone. Flurolite-focused crushing has a chance to produce <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> Flurolite and <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> Uranium Ore.

| Recipe | Time | Input | Output |
| --- | --- | --- | --- |
| **Metallic Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/metallic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Metallic Asteroid Chunk | <img src="../docs/icons/iron-ore.png" width="24" height="24" alt=""> 1 Iron Ore, <img src="../docs/icons/copper-ore.png" width="24" height="24" alt=""> 1 Copper Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone |
| **Carbonic Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/carbonic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Carbonic Asteroid Chunk | <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 2 Carbon, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone |
| **Oxide Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/oxide-asteroid-chunk.png" width="24" height="24" alt=""> 1 Oxide Asteroid Chunk | <img src="../docs/icons/ice.png" width="24" height="24" alt=""> 2 Ice, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone |
| **Metallic Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/metallic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Metallic Asteroid Chunk | <img src="../docs/icons/iron-ore.png" width="24" height="24" alt=""> 1 Iron Ore, <img src="../docs/icons/copper-ore.png" width="24" height="24" alt=""> 1 Copper Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore |
| **Carbonic Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/carbonic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Carbonic Asteroid Chunk | <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 2 Carbon, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore |
| **Oxide Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/oxide-asteroid-chunk.png" width="24" height="24" alt=""> 1 Oxide Asteroid Chunk | <img src="../docs/icons/ice.png" width="24" height="24" alt=""> 2 Ice, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore |
| **Shattered Synthesis** | 4 s | <img src="../docs/icons/promethium-asteroid-chunk.png" width="24" height="24" alt=""> 1 Promethium Asteroid Chunk | <img src="../docs/icons/tungsten-ore.png" width="24" height="24" alt=""> 1 Tungsten Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/holmium-ore.png" width="24" height="24" alt=""> 20% Holmium Ore, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 3% Uranium Ore |

### Cryogenic Plant recipes

| Recipe | Time | Input | Output |
| --- | --- | --- | --- |
| **Ammonia Extraction** | 5 s | <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 5 Stone, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 100 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 50 Steam | <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 8 Ammonia |
| **Coal Ammonia Extraction** | 10 s | <img src="../docs/icons/coal.png" width="24" height="24" alt=""> 5 Coal, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 1 Calcite, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 100 Steam | <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 50 Ammonia |
| **Lithium-Focused Condensation** | 10 s | <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 1 Flurolite, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 100 Steam | <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> 40 Lithium Brine, <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> 10 Fluorine |
| **Fluorine-Focused Condensation** | 10 s | <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 1 Flurolite, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 100 Steam | <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> 40 Fluorine, <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> 10 Lithium Brine |

On space platforms, the Coal Synthesis recipe from Space Age makes coal from carbon, sulfur, and water.

**Tip:** Both condensation recipes stop when either fluid has no room left. Run one plant with each recipe and use tank levels to decide which one works.

## Growth Facility

| Property | Value |
| --- | --- |
| **Dimensions** | 9×9 |
| **Health** | 1,500 |
| **Crafting speed** | 4 |
| **Energy consumption** | 100 MW |
| **Module slots** | 8, efficiency modules only |
| **Rocket capacity** | 1 |

![Growth Facility incubating Biter Eggs](docs/growth-facility-biter-egg.gif)

The building has three fluid inputs, each with a pipe connection on two opposite sides. Fluids pass through it, so a row of connected facilities needs only one water, steam, and ammonia supply. The building can be rotated to run the row in either direction.

Finished products do not spoil until they are removed from the building.

Crafting one **Growth Facility** takes **10 s**:

- <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> 1 Cryogenic Plant
- <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> 40 Low Density Structures
- <img src="../docs/icons/pump.png" width="24" height="24" alt=""> 4 Pumps
- <img src="../docs/icons/heat-exchanger.png" width="24" height="24" alt=""> 1 Heat Exchanger
- <img src="../docs/icons/small-lamp.png" width="24" height="24" alt=""> 100 Small Lamps
- <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete
- <img src="../docs/icons/overgrowth-yumako-soil.png" width="24" height="24" alt=""> 50 Overgrowth Yumako Soil
- <img src="../docs/icons/overgrowth-jellynut-soil.png" width="24" height="24" alt=""> 50 Overgrowth Jellynut Soil

### Growth recipes

Every recipe uses <img src="../docs/icons/water.png" width="24" height="24" alt=""> 500 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 250 Steam, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 125 Ammonia, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 5 Calcite, and <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 10 Carbon, plus the ingredients below. The times include the building's crafting speed.

| Recipe | Time | Other ingredients | Output |
| --- | --- | --- | --- |
| **Yumako Cultivation** | 15 s | <img src="../docs/icons/yumako-seed.png" width="24" height="24" alt=""> 1 Yumako Seed, <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 25 Nutrients | <img src="../docs/icons/yumako.png" width="24" height="24" alt=""> 57 Yumako |
| **Jellynut Cultivation** | 15 s | <img src="../docs/icons/jellynut-seed.png" width="24" height="24" alt=""> 1 Jellynut Seed, <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 25 Nutrients | <img src="../docs/icons/jellynut.png" width="24" height="24" alt=""> 57 Jellynut |
| **Biter Egg Incubation** | 30 s | <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> 1 Biter Egg, <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 50 Nutrients, <img src="../docs/icons/bioflux.png" width="24" height="24" alt=""> 5 Bioflux | <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> 19 Biter Eggs |
| **Pentapod Egg Incubation** | 30 s | <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> 1 Pentapod Egg, <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 50 Nutrients, <img src="../docs/icons/bioflux.png" width="24" height="24" alt=""> 5 Bioflux | <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> 19 Pentapod Eggs |

Processing 57 fruits in a <img src="../docs/icons/biochamber.png" width="24" height="24" alt=""> Biochamber returns 1.7 seeds on average, so the crops supply their own seeds.

## Science packs in orbit

The <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, and <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic Science Packs can be crafted anywhere, including on space platforms. Their recipes and machines do not change.

With [Beyond the Edge: Warp Drive](../warp-drive/README.md), laboratories on the drive's own platform receive a research bonus 10 times higher than laboratories on planets. Space Lab can supply them with science packs on the same platform.

## Scientific background

- **Stone:** Asteroids consist largely of silicate rock, which remains as rubble after crushing.
- **Ammonia:** Some asteroids have ammonia bound in their minerals. Hot water and steam can release it from the crushed rock. Coal also contains nitrogen, and heating it with steam turns part of that nitrogen into ammonia. Calcite provides lime, which frees ammonia bound in salts.
- **Flurolite:** The name stands for fluoro-spodumene, a fictional mineral. In real rocks called pegmatites, lithium and fluorine also occur together.
- **Growth Facility:** Each of its 19 vats grows three fruits or one egg per cycle. Ammonia supplies nitrogen, and calcite keeps the acidity stable.

## Compatibility and technical details

- **Dependencies:** `base >= 2.1.0` and `space-age >= 2.1.0`.
- **Existing saves:** The mod can be added to an existing save. The only change to the base game is that the four science packs above can be crafted in more places.
- **Technical reference:** [Growth Facility architecture](docs/growth-facility.md): rendering, fluid connections, and the 3D model.
- **Asset attribution:** Scripts in this repository generate the Growth Facility sprites and icons. The Flurolite icon and the small technology icons reuse Space Age icons.
