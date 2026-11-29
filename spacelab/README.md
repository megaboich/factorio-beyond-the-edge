# Beyond the Edge: Space Lab

**Beyond the Edge: Space Lab** is a standalone post-game mod for **Factorio: Space Age** that enables self-sufficient orbital manufacturing and science production. It introduces an orbital biotechnology building (<img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility**), a trace asteroid mineral (<img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> **Flurolite**), three post-game technologies, and surface-condition unlocks allowing space platforms to craft all four planetary science packs in orbit.

[![Watch the Space Lab demo on YouTube](https://img.youtube.com/vi/JVCqwXjkNm8/maxresdefault.jpg)](https://www.youtube.com/watch?v=JVCqwXjkNm8)

## Overview

In standard Space Age, science production and laboratory research are designed to happen on planets rather than in space: stone, ammonia, lithium, fluorine, Gleba fruit, biological eggs, and the four regional science packs cannot be obtained or crafted in orbit. Space Lab provides orbital production paths for every remaining late-game input:

- **Asteroid mineral and chemical recovery:** New <img src="../docs/icons/crusher.png" width="24" height="24" alt=""> Crusher and <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant recipes extract bulk <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> Ammonia, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> Flurolite, <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> Lithium Brine, <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> Fluorine, <img src="../docs/icons/holmium-ore.png" width="24" height="24" alt=""> Holmium Ore, <img src="../docs/icons/tungsten-ore.png" width="24" height="24" alt=""> Tungsten Ore, and trace <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> Uranium Ore directly from asteroid chunks.
- **Orbital biotechnology:** The <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility** cultivates <img src="../docs/icons/yumako.png" width="24" height="24" alt=""> Yumako and <img src="../docs/icons/jellynut.png" width="24" height="24" alt=""> Jellynut from seeds and incubates <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> Biter Eggs and <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> Pentapod Eggs while keeping finished products preserved inside its output slots.
- **Orbital science packs:** Planetary surface restrictions are lifted from the <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, and <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic Science Pack recipes so standard production machines can assemble all 12 science packs aboard a platform.

## Growth Facility and Flurolite

### Growth Facility

The <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility** is a pressurized life-support bioreactor housing nineteen cloning vats that display the active biological growth cycle. Spoilable harvests remain preserved (freshness decay paused) while held in the machine's output inventory, spoiling normally only once removed by an inserter.

| Property | Value |
| --- | --- |
| **Dimensions** | 9×9 |
| **Health** | 1,500 (10% impact resistance) |
| **Crafting speed** | 4 |
| **Energy consumption** | 100 MW electric (4 pollution/min on planetary surfaces) |
| **Module slots** | 8 (restricted to efficiency / consumption effects) |
| **Fluid connections** | 3 west-to-east pass-through input lanes (1,000 capacity each) |
| **Stack size / Rocket capacity** | 10 per stack / 1 per rocket (1,000 kg) |

| Yumako cultivation | Jellynut cultivation |
| --- | --- |
| ![Growth Facility growing Yumako trees](docs/growth-facility-yumako.gif) | ![Growth Facility growing Jellystems](docs/growth-facility-jellynut.gif) |
| **Biter egg incubation** | **Pentapod egg incubation** |
| ![Growth Facility hatching Biters](docs/growth-facility-biter-egg.gif) | ![Growth Facility hatching Pentapods](docs/growth-facility-pentapod-egg.gif) |

Crafting one **Growth Facility** takes **10 s** in a standard assembling machine or by hand:

- <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> 1 Cryogenic Plant
- <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> 40 Low Density Structures
- <img src="../docs/icons/pump.png" width="24" height="24" alt=""> 4 Pumps
- <img src="../docs/icons/heat-exchanger.png" width="24" height="24" alt=""> 1 Heat Exchanger
- <img src="../docs/icons/small-lamp.png" width="24" height="24" alt=""> 100 Small Lamps
- <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete
- <img src="../docs/icons/overgrowth-yumako-soil.png" width="24" height="24" alt=""> 50 Overgrowth Yumako Soil
- <img src="../docs/icons/overgrowth-jellynut-soil.png" width="24" height="24" alt=""> 50 Overgrowth Jellynut Soil

### Flurolite

<img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> **Flurolite** (fluoro-spodumene, stack size 50) is a trace lithium-fluorine mineral recovered exclusively from advanced asteroid crushing; it never generates as a planetary ore patch. Steam condensation in a <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant splits Flurolite into <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> Lithium Brine and <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> Fluorine.

## Technologies

All three Space Lab technologies require <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> **Promethium Science Pack** and consume all 12 late-game science packs (<img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/military-science-pack.png" width="24" height="24" alt=""> Military, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space, <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic, and <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium).

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-asteroid-stone-processing.png" width="48" height="48" alt=""><br>**Asteroid Stone Processing** | 1,200 × 120 s | **Metallic Crushing (Stone-Focused)**, **Carbonic Crushing (Stone-Focused)**, and **Oxide Crushing (Stone-Focused)** in the <img src="../docs/icons/crusher.png" width="24" height="24" alt=""> Crusher, plus **Ammonia Extraction** in the <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant. |
| <img src="../docs/icons/technology/bte-flurolite-processing.png" width="48" height="48" alt=""><br>**Flurolite Processing** | 1,200 × 120 s | **Metallic Crushing (Flurolite-Focused)**, **Carbonic Crushing (Flurolite-Focused)**, **Oxide Crushing (Flurolite-Focused)**, and **Shattered Synthesis** in the <img src="../docs/icons/crusher.png" width="24" height="24" alt=""> Crusher, plus **Lithium-Focused Condensation** and **Fluorine-Focused Condensation** in the <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant. |
| <img src="../docs/icons/technology/bte-growth-facility.png" width="48" height="48" alt=""><br>**Growth Facility** | 1,200 × 120 s | The <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility** building and all four biological recipes: **Yumako Cultivation**, **Jellynut Cultivation**, **Biter Egg Incubation**, and **Pentapod Egg Incubation**. |

## Asteroid extraction and cryogenic chemistry

Standard asteroid processing yields no <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone. Space Lab introduces two crushing tiers for the three common asteroid chunks (<img src="../docs/icons/metallic-asteroid-chunk.png" width="24" height="24" alt=""> Metallic, <img src="../docs/icons/carbonic-asteroid-chunk.png" width="24" height="24" alt=""> Carbonic, and <img src="../docs/icons/oxide-asteroid-chunk.png" width="24" height="24" alt=""> Oxide) and a dedicated recipe for <img src="../docs/icons/promethium-asteroid-chunk.png" width="24" height="24" alt=""> Promethium Asteroid Chunks:

- **Stone-Focused crushing:** Fast **2 s** cycles producing **4** <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone alongside the chunk's primary resource (<img src="../docs/icons/iron-ore.png" width="24" height="24" alt=""> Iron Ore and <img src="../docs/icons/copper-ore.png" width="24" height="24" alt=""> Copper Ore, <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> Carbon, or <img src="../docs/icons/ice.png" width="24" height="24" alt=""> Ice).
- **Flurolite-Focused crushing:** Finer **3 s** separation trading half the stone yield (**2** <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone) for independent **5%** <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> Flurolite and **1%** <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> Uranium Ore outputs. (<img src="../docs/icons/calcite.png" width="24" height="24" alt=""> Calcite remains on standard advanced Oxide crushing.)
- **Shattered Synthesis:** Processes <img src="../docs/icons/promethium-asteroid-chunk.png" width="24" height="24" alt=""> Promethium Asteroid Chunks in **4 s** into guaranteed <img src="../docs/icons/tungsten-ore.png" width="24" height="24" alt=""> Tungsten Ore and <img src="../docs/icons/stone.png" width="24" height="24" alt=""> Stone alongside **20%** <img src="../docs/icons/holmium-ore.png" width="24" height="24" alt=""> Holmium Ore, **5%** <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> Flurolite, and **3%** <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> Uranium Ore.

### Crusher recipes

All seven crushing recipes run in the standard <img src="../docs/icons/crusher.png" width="24" height="24" alt=""> **Crusher** and support productivity:

| Recipe | Time | Ingredients | Outputs | Notes |
| --- | --- | --- | --- | --- |
| **Metallic Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/metallic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Metallic Asteroid Chunk | <img src="../docs/icons/iron-ore.png" width="24" height="24" alt=""> 1 Iron Ore, <img src="../docs/icons/copper-ore.png" width="24" height="24" alt=""> 1 Copper Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone | Bulk stone recovery alongside metallic ores. |
| **Carbonic Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/carbonic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Carbonic Asteroid Chunk | <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 2 Carbon, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone | Primary carbon and stone feedstock for Ammonia Extraction. |
| **Oxide Crushing (Stone-Focused)** | 2 s | <img src="../docs/icons/oxide-asteroid-chunk.png" width="24" height="24" alt=""> 1 Oxide Asteroid Chunk | <img src="../docs/icons/ice.png" width="24" height="24" alt=""> 2 Ice, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 4 Stone | Supplies ice for platform water and steam alongside stone. |
| **Metallic Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/metallic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Metallic Asteroid Chunk | <img src="../docs/icons/iron-ore.png" width="24" height="24" alt=""> 1 Iron Ore, <img src="../docs/icons/copper-ore.png" width="24" height="24" alt=""> 1 Copper Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore | Trades half the stone yield for Flurolite and Uranium Ore rolls. |
| **Carbonic Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/carbonic-asteroid-chunk.png" width="24" height="24" alt=""> 1 Carbonic Asteroid Chunk | <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 2 Carbon, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore | Retains full carbon output while recovering trace minerals. |
| **Oxide Crushing (Flurolite-Focused)** | 3 s | <img src="../docs/icons/oxide-asteroid-chunk.png" width="24" height="24" alt=""> 1 Oxide Asteroid Chunk | <img src="../docs/icons/ice.png" width="24" height="24" alt=""> 2 Ice, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 1% Uranium Ore | Retains full ice output while recovering trace minerals. |
| **Shattered Synthesis** | 4 s | <img src="../docs/icons/promethium-asteroid-chunk.png" width="24" height="24" alt=""> 1 Promethium Asteroid Chunk | <img src="../docs/icons/holmium-ore.png" width="24" height="24" alt=""> 20% Holmium Ore, <img src="../docs/icons/tungsten-ore.png" width="24" height="24" alt=""> 1 Tungsten Ore, <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 2 Stone, <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 5% Flurolite, <img src="../docs/icons/uranium-ore.png" width="24" height="24" alt=""> 3% Uranium Ore | Deep-space source of Holmium and Tungsten with triple the Uranium Ore chance. |

### Cryogenic Plant recipes

All three chemical synthesis recipes run in the standard <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> **Cryogenic Plant** and support productivity:

| Recipe | Time | Ingredients | Outputs | Notes |
| --- | --- | --- | --- | --- |
| **Ammonia Extraction** | 5 s | <img src="../docs/icons/stone.png" width="24" height="24" alt=""> 5 Stone, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 100 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 50 Steam | <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 10 Ammonia | Produces Ammonia in space without Aquilo ocean pumping. |
| **Lithium-Focused Condensation** | 10 s | <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 1 Flurolite, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 100 Steam | <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> 40 Lithium Brine, <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> 10 Fluorine | Yields a 4:1 Lithium Brine to Fluorine ratio. |
| **Fluorine-Focused Condensation** | 10 s | <img src="../docs/icons/bte-flurolite.png" width="24" height="24" alt=""> 1 Flurolite, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 100 Steam | <img src="../docs/icons/fluorine.png" width="24" height="24" alt=""> 40 Fluorine, <img src="../docs/icons/lithium-brine.png" width="24" height="24" alt=""> 10 Lithium Brine | Mirror condensation yielding 4:1 Fluorine to Lithium Brine. |

**Tip:** Because Cryogenic Science Packs and Quantum Processors consume Lithium and Fluorine at different rates depending on module setups, pairing one **Lithium-Focused** plant with one **Fluorine-Focused** plant controlled by storage-tank circuit conditions prevents either fluid from backing up.

## Orbital biotechnology

All four biological recipes run exclusively in the <img src="../docs/icons/bte-growth-facility.png" width="24" height="24" alt=""> **Growth Facility**, support productivity bonuses (such as research productivity), and pause spoilage while outputs sit inside the facility. Because the Growth Facility has crafting speed **4**, a **60 s** cultivation cycle completes every **15 s** (3.8 fruit/s per facility before productivity), and a **120 s** incubation cycle completes every **30 s** (0.6 net eggs/s).

| Recipe | Base time | Ingredients | Outputs | Notes |
| --- | --- | --- | --- | --- |
| **Yumako Cultivation** | 60 s | <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 25 Nutrients, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 500 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 250 Steam, <img src="../docs/icons/yumako-seed.png" width="24" height="24" alt=""> 1 Yumako Seed, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 5 Calcite, <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 10 Carbon, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 125 Ammonia | <img src="../docs/icons/yumako.png" width="24" height="24" alt=""> 57 Yumako | 57 fruits processed in a Biochamber (+50% innate productivity) average 1.71 seeds, sustaining seed stock in orbit. |
| **Jellynut Cultivation** | 60 s | <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 25 Nutrients, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 500 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 250 Steam, <img src="../docs/icons/jellynut-seed.png" width="24" height="24" alt=""> 1 Jellynut Seed, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 5 Calcite, <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 10 Carbon, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 125 Ammonia | <img src="../docs/icons/jellynut.png" width="24" height="24" alt=""> 57 Jellynut | Pairs with Yumako Cultivation to run closed-loop Bioflux and Nutrients chains. |
| **Biter Egg Incubation** | 120 s | <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 50 Nutrients, <img src="../docs/icons/bioflux.png" width="24" height="24" alt=""> 5 Bioflux, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 500 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 250 Steam, <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> 1 Biter Egg, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 5 Calcite, <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 10 Carbon, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 125 Ammonia | <img src="../docs/icons/biter-egg.png" width="24" height="24" alt=""> 19 Biter Eggs | Multiplies Biter Eggs in orbit for <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium Science Packs without Nauvis rocket shipments. |
| **Pentapod Egg Incubation** | 120 s | <img src="../docs/icons/nutrients.png" width="24" height="24" alt=""> 50 Nutrients, <img src="../docs/icons/bioflux.png" width="24" height="24" alt=""> 5 Bioflux, <img src="../docs/icons/water.png" width="24" height="24" alt=""> 500 Water, <img src="../docs/icons/steam.png" width="24" height="24" alt=""> 250 Steam, <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> 1 Pentapod Egg, <img src="../docs/icons/calcite.png" width="24" height="24" alt=""> 5 Calcite, <img src="../docs/icons/carbon.png" width="24" height="24" alt=""> 10 Carbon, <img src="../docs/icons/ammonia.png" width="24" height="24" alt=""> 125 Ammonia | <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> 19 Pentapod Eggs | Supplies <img src="../docs/icons/biochamber.png" width="24" height="24" alt=""> Biochambers with fresh eggs for <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural Science Packs. |

## Orbital science production

Space Lab removes the planetary surface restrictions from the four Space Age regional science pack recipes while leaving their machines, crafting times, ingredients, productivity support, and technology unlocks unchanged:

| Science pack | Machine | Lifted restriction | Recipe |
| --- | --- | --- | --- |
| <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural Science Pack | <img src="../docs/icons/biochamber.png" width="24" height="24" alt=""> Biochamber | 2,000 hPa pressure (Gleba) | 4 s: <img src="../docs/icons/bioflux.png" width="24" height="24" alt=""> 1 Bioflux + <img src="../docs/icons/pentapod-egg.png" width="24" height="24" alt=""> 1 Pentapod Egg → 1 pack |
| <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic Science Pack | <img src="../docs/icons/cryogenic-plant.png" width="24" height="24" alt=""> Cryogenic Plant | 300 hPa pressure (Aquilo) | 20 s: standard Cryogenics recipe and hot Fluoroketone return |
| <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic Science Pack | <img src="../docs/icons/electromagnetic-plant.png" width="24" height="24" alt=""> Electromagnetic Plant | 99% magnetic field (Fulgora) | 10 s: standard Electromagnetics recipe |
| <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic Science Pack | <img src="../docs/icons/foundry.png" width="24" height="24" alt=""> Foundry | 4,000 hPa pressure (Vulcanus) | 10 s: <img src="../docs/icons/tungsten-carbide.png" width="24" height="24" alt=""> 3 Tungsten Carbide + <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 2 Tungsten Plates + <img src="../docs/icons/molten-copper.png" width="24" height="24" alt=""> 200 Molten Copper → 1 pack |

When combined with [Beyond the Edge: Warp Drive](../warp-drive/README.md), assembling all 12 science packs directly aboard a deep-space platform allows onboard laboratories to consume **100%** of the **Practical Warp Drive** tachyon signal without incurring the **10×** remote planetary relay loss.

## Lore and astrochemistry

- **Silicate rubble from crushing:** Mechanical shattering of metallic, carbonaceous, or icy asteroid bodies inevitably produces silicate mineral aggregate. Stone-Focused crushing recovers that bulk rubble rapidly, whereas Flurolite-Focused crushing trades stone throughput for finer mineral separation.
- **Ammonia from carbonaceous stone:** Carbonaceous chondrites lock nitrogen inside ammonium-bearing phyllosilicates. High-pressure hydrothermal reaction in a Cryogenic Plant liberates gaseous ammonia directly from crushed asteroid silicate.
- **Flurolite and heavy inclusions:** Lithium and fluorine concentrate together in evolved crustal pegmatites. Shattered planetary debris—especially Promethium chunks originating from the Shattered Planet—retains fluoro-spodumene (**Flurolite**) alongside heavy-metal inclusions of holmium, tungsten, and uranium.
- **Zero-gravity bioreactors:** Rather than removing biological spoilage, the Growth Facility reproduces planetary life-support conditions in microgravity: grow lamps, thermal exchange, hydrolysis oxygen, ammonia nitrogen, calcite pH buffering, carbon feedstock, and concentrated Nutrients/Bioflux media across nineteen isolated vats (3 × 19 = 57 fruits per harvest, 1 × 19 = 19 incubated eggs).

## Compatibility and technical details

- **Dependencies:** Requires `base >= 2.1.0` and `space-age >= 2.1.0`. [Beyond the Edge: Warp Drive](../warp-drive/README.md) is optional.
- **Existing saves:** Safe to add to an ongoing late-game save. Existing factories and recipes remain unchanged; removing surface restrictions on the four planetary science packs only permits additional placement locations.
- **Technical reference:** Per-recipe vat tinting, silhouette lighting layers, and sprite projection are documented in [Growth Facility architecture](docs/growth-facility.md).
- **Asset attribution:** Growth Facility building sheets, vat animations, item icon, and primary technology artwork are original renders produced by this repository's 3D sprite pipeline. Flurolite and technology sub-icons tint and layer standard Space Age icons at runtime without bundling vanilla graphics.
