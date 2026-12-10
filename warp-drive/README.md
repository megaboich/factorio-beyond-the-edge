# Beyond the Edge: Warp Drive

**Beyond the Edge: Warp Drive** is a standalone post-game mod for **Factorio: Space Age** that adds one space-platform core (<img src="../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive**) and two technologies (**Theoretical Warp Drive** and **Practical Warp Drive**). During initial research, the drive operates as a deep-space tachyon detector whose laboratory bonus scales with distance toward the Shattered Planet; once research is complete, the same core propels the platform through subspace at high multiples of thruster speed and boosts general science when idle.

[![Watch the Warp Drive demo on YouTube](https://img.youtube.com/vi/i347-PD4jQw/maxresdefault.jpg)](https://www.youtube.com/watch?v=i347-PD4jQw)

## Overview

The route from the Solar System Edge to the Shattered Planet spans **4,000,000 km**. Rising asteroid density turns deep-space flight into an open-ended engineering test, yet travel times eventually stretch beyond what extra thrusters alone can solve. Warp Drive turns route depth into a research input and converts that breakthrough into subspace propulsion:

- **Deep-space tachyon detection:** Subspace tachyons are real-time field observations rather than inventory items. Flying deeper into space strengthens the signal and multiplies laboratory progress toward **Practical Warp Drive** using standard laboratories and science packs.
- **Subspace propulsion:** Warp multiplies conventional propulsion rather than teleporting the ship. Thrusters, propellant, platform mass, power generation, schedules, and travel direction continue to govern flight.
- **Resource harvesting trade-off:** Entering subspace clears surrounding asteroids and prevents new ones from appearing while warp holds. Because high speed also cuts off raw-material collection, sustained expeditions cycle between subspace jumps and normal-space harvesting.

The mod adds no custom laboratories, science packs, or intermediate items. At most one Warp Drive can be placed per space platform.

## Warp Drive

The <img src="../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive** is a platform-mounted drive core matching the footprint of the Space Platform Hub.

| Property | Value |
| --- | --- |
| **Dimensions** | 8×8 (maximum 1 per space platform) |
| **Health** | 3,000 |
| **Placement** | Space platforms only (0 hPa pressure) |
| **Detector power draw** | Up to 1 GW (adaptive surplus draw) |
| **Warp capacitor capacity** | 100 J per kg of platform mass (100 MJ per 1,000 t) |
| **Stack size / Rocket capacity** | 1 per stack / 1 per rocket (1,000 kg) |

![Warp Drive at warp](docs/warp-drive-warp.gif)

The drive is a tall glass core column on an octagonal steel plinth. Inside the column, five magnetic rings turn around a thin core of electric charge. Four discharge spikes stand at the corners. While detecting or charging, the rings counter-rotate around a pulsing plasma column, green for tachyon detection and pink-electric for charging, while electric arcs jump from the spikes to the column. While charging, the arcs crackle with zaps and strike faster and brighter as the charge builds, as on the Stargate. On entering warp, all four spikes strike the column at once and a shock ring spreads out. In warp, waves cascade down the column around flickering filaments, electric arcs jump from the spikes to the column, and once a second a shock ring leaves the core.

The core operates across five electrical states:

- **Standby:** Switched off, idle between jumps, or waiting out the post-warp lockout; consumes **0 W**.
- **Detecting tachyons:** Draws up to **1 GW** of surplus platform power to observe subspace tachyons—accelerating **Practical Warp Drive** research prior to unlock, or boosting general laboratory research afterward while warp is disengaged.
- **Charging:** Fills the internal warp capacitor (**100 J/kg** of platform mass) at up to **10.5 W/kg** once **Engage warp drive** is clicked or the engage circuit condition holds.
- **Activation:** Expends **80%** of the full reserve to breach subspace, retaining **20%** as an initial operating buffer and sending an outward shockwave across the platform that sweeps away existing asteroids.
- **Warp:** Multiplies thruster speed (**10×** at Warp-1, climbing **0.5 levels/s** while engine speed and **10 W/kg** per level of support power allow) and suppresses all incoming asteroids until disengaged.

Crafting one **Warp Drive** takes **120 s**:

- <img src="../docs/icons/quantum-processor.png" width="24" height="24" alt=""> 200 Quantum Processors
- <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> 500 Superconductors
- <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 1,000 Tungsten Plates
- <img src="../docs/icons/carbon-fiber.png" width="24" height="24" alt=""> 500 Carbon Fibers
- <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> 500 Supercapacitors

## Technologies

Both technologies require <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> **Promethium Science Pack** and consume all 12 science packs (<img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/military-science-pack.png" width="24" height="24" alt=""> Military, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space, <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic, and <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium). **Practical Warp Drive** is priced to require deep-space tachyon acceleration.

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-theoretical-warp-drive.png" width="48" height="48" alt=""><br>**Theoretical Warp Drive** | 10,000 × 120 s | Unlocks the <img src="../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive** in experimental detector mode, accelerating **Practical Warp Drive** research and exposing circuit signals **C** and **T**. |
| <img src="../docs/icons/technology/bte-practical-warp-drive.png" width="48" height="48" alt=""><br>**Practical Warp Drive** | 1,000,000,000 × 120 s | Upgrades every installed **Warp Drive** to full subspace propulsion, unlocks warp circuit conditions and telemetry (**W**, **D**, and **S**), and converts idle detection into a general science boost. |

## Tachyon detection and research

Prior to completing **Practical Warp Drive**, newly placed drives start with the tachyon detector enabled:

- **Power draw:** The detector draws up to **1 GW** of surplus platform generation without starving turrets, crushers, or life support (see [Power bank mechanics](../docs/power.md)).
- **Science pack consumption:** Laboratories consume science packs at their normal rate while the tachyon signal adds bonus research progress to **Practical Warp Drive**.
- **Map setting:** Enabling the runtime map setting **Severely impatient mode** multiplies the tachyon research bonus by an additional **1,000×**.

### Laboratory routing

Each active detector checks whether any laboratory buildings exist on its own space platform:

| Platform setup | Receiving laboratories | Relay efficiency ($R$) |
| --- | --- | --- |
| At least one laboratory on the drive's platform | Working laboratories on that platform only | **1.0** (100% local signal) |
| No laboratories on the drive's platform | All working planetary laboratories owned by the force | **0.1** (10%, 10× relay loss) |

Platforms without onboard laboratories automatically transmit tachyon telemetry back to planetary laboratories at **10%** strength, allowing research to proceed without shipping perishable science packs into deep space. Constructing laboratories directly on the detector ship—and either importing science packs or manufacturing all 12 in orbit with [Beyond the Edge: Space Lab](../spacelab/README.md)—delivers the full **100%** signal locally. Multiple remote detector ships stack additively across planetary laboratories.

### Tachyon signal formula

Ambient tachyon density $T$ rises from **10** to **100 particles/s** across the inner solar system, climbs sharply over the first **500,000 km** beyond the Solar System Edge, and approaches **10,000 particles/s** at the Shattered Planet:

![Final route tachyon density curve](docs/tachyon-density-chart.svg)

| Route position | Total distance from Nauvis | Distance past Solar System Edge | Density ($T$) |
| --- | ---: | ---: | ---: |
| Nauvis, Vulcanus, Gleba, or Fulgora | 0 – 15,000 km | — | 10 particles/s |
| Aquilo | 45,000 km | — | 30 particles/s |
| Solar System Edge | 145,000 km | 0 km | 100 particles/s |
| Early final route | 245,000 km | 100,000 km | ~1,000 particles/s |
| Mid-early final route | 645,000 km | 500,000 km | ~5,000 particles/s |
| Halfway to Shattered Planet | 2,145,000 km | 2,000,000 km | ~9,100 particles/s |
| Shattered Planet | 4,145,000 km | 4,000,000 km | 10,000 particles/s |

Each eligible laboratory receives a bonus research speed multiplier $B$:

```math
B = T \cdot S \cdot P \cdot R
```

| Factor | Scaling rule | Range |
| --- | --- | --- |
| **Density ($T$)** | Ambient tachyon particles/s at current route depth | 10 – 10,000 |
| **Speed ($S$)** | $1 + \frac{v}{100\ \mathrm{km/s}}$ (1× stationary, +1× per 100 km/s) | 1.5× at 50 km/s, 2.0× at 100 km/s (uncapped) |
| **Power ($P$)** | $\frac{P_{\mathrm{delivered}}}{100\ \mathrm{MW}}$ (+1× per 100 MW supplied to detector) | 0× – 10× (at 1 GW) |
| **Relay ($R$)** | 1.0 for onboard platform labs, 0.1 for remote planetary labs | 0.1 or 1.0 |

**Example:** A detector ship **500,000 km** beyond the Solar System Edge ($T \approx 5,000$) cruising at **50 km/s** ($S = 1.5$) on **500 MW** of detector power ($P = 5$) grants **~37,500×** bonus progress to each onboard laboratory, or **~3,750×** remotely to every planetary laboratory. At the Shattered Planet ($T = 10,000$) with **1 GW** ($P = 10$) and **50 km/s** ($S = 1.5$), the multiplier reaches **150,000×** locally (**15,000×** remotely).

## General science boost

Once **Practical Warp Drive** is completed, running the detector while warp is disengaged accelerates any active technology in the research queue using the same signal and laboratory routing scaled down by 10,000:

```math
B_{\mathrm{science}} = \frac{T \cdot S \cdot P \cdot R}{10000}
```

At the Shattered Planet (**10,000 particles/s**), **50 km/s** (1.5×), and **1 GW** (10×):

- **Onboard platform laboratories ($R = 1.0$):** **+1,500%** (16× research speed) on that platform.
- **Remote planetary relay ($R = 0.1$):** **+150%** (2.5× research speed) across all planetary laboratories per idle detector ship.

## Subspace warp travel

After **Practical Warp Drive** is researched, the drive can engage subspace flight along interplanetary and deep-space routes.

### Entry requirements

All four conditions must hold throughout charging:

1. Travelling along a space connection longer than **2,000 km**.
2. At least **1,000 km** clear of both route endpoints.
3. Normal-space thruster velocity $v_{\mathrm{engine}} \geq 50\ \mathrm{km/s}$.
4. Outside the post-warp re-entry lockout.

Losing any prerequisite during charging aborts the sequence, resets the warp capacitor to zero, and triggers a **5 s** lockout once audible charge buildup has begun.

### Capacitor charging, warp levels, and speed

Warp propulsion runs on an internal superconducting [power bank](../docs/power.md) scaled to total platform mass $m$ (in kilograms):

- **Capacity and charging:** The capacitor holds $m \cdot 100\ \mathrm{J/kg}$ and self-discharges at **0.5%** per second ($0.5\ \mathrm{W/kg}$ when full). Charging draws up to $10.5\ \mathrm{W/kg}$ from surplus power, reaching full charge in roughly **10 s**.
- **Subspace breach:** Activation expends **80%** of the full store ($80\ \mathrm{J/kg}$), retains **20%** ($20\ \mathrm{J/kg}$) as initial operating reserve, and enters **Warp-1** (**10×** speed).
- **Level ramp:** After a brief stabilization pause, the drive climbs at **0.5 levels/s** (1 level every 2 s) with no fixed ceiling, bounded by engine speed and available support power:

```math
L_{\mathrm{target}} = \min\left(\frac{v_{\mathrm{engine}}}{50\ \mathrm{km/s}},\ \frac{P_{\mathrm{available}}}{m \cdot 10\ \mathrm{W/kg}}\right), \qquad v_{\mathrm{subspace}} = 10 \cdot L_{\mathrm{current}} \cdot v_{\mathrm{engine}}
```

Each warp level requires **50 km/s** of thruster velocity and $10\ \mathrm{W/kg}$ of continuous support power, while the capacitor replenishes its spent activation charge at up to $10\ \mathrm{W/kg}$ (plus the next level's support while climbing). Reaching **Warp-10** (**100×** speed) requires **500 km/s** of thruster speed, **100.5 W/kg** once the reserve is full, and **18 s** of ramp time after stabilization.

### Worked example (10,000 t space platform)

For a **10,000 t** (10,000,000 kg) ship cruising at **250 km/s** (eligible for **Warp-5**):

| Phase | Reserve state | Power draw | Effective speed |
| --- | --- | --- | --- |
| **Charging (~10 s)** | 0 → 1.0 GJ (5 MW full leak) | Up to 105 MW | 250 km/s (1×) |
| **Activation** | Spends 800 MJ, keeps 200 MJ | Ramps from reserve | 2,500 km/s (10×, Warp-1) |
| **Climbing (~8 s to Warp-5)** | Refills 200 MJ → 1.0 GJ | Next level support + 100 MW refill | Climbs to 12,500 km/s (50×) |
| **Steady Warp-5** | Held full at 1.0 GJ | 505 MW (500 MW support + 5 MW leak) | 12,500 km/s (50×) |

### Brownouts, disengaging, and lockout

- **Insufficient thruster speed:** Dropping below a warp level's **50 km/s**-per-level threshold lowers the warp level immediately. Falling below **50 km/s** starts a **5 s** low-speed warning before dropping out of subspace.
- **Power brownouts:** When platform power falls short, the drive immediately backs off its grid demand so turrets and pumps stay powered, sustaining its current warp level from the internal capacitor. Under a complete power loss, a full reserve lasts $200 \ln(1 + 0.05 / L)$ seconds at Warp-$L$: **~9.8 s** at Warp-1, **~4.9 s** at Warp-2, and **~1.0 s** at Warp-10 (one-fifth of that immediately after activation before the reserve refills).
- **Exit and lockout:** Each jump is single-use. Warp ends when **Disengage** is clicked, the disengage circuit condition becomes true, the ship enters the final **1,000 km** approach to a destination, the capacitor runs dry, or speed stays below **50 km/s** for **5 s**. Exiting starts a **10 s** re-entry lockout.

## Controls and circuit network

Clicking the Warp Drive opens a status window with a live header, a mode-specific main panel on the left, and circuit controls with configurable telemetry outputs on the right:

- **Header:** Live camera view of the core, an **Operating mode** switch (**Tachyon detector (science boost)** or **Warp drive**), the active mode's primary status line and progress bar, and the current route, destination, effective speed, and travel ETA. Switching modes changes the drive's actual behavior: in **Warp drive** mode the tachyon detector and science boost stay off, and in **Tachyon detector (science boost)** mode warp stays inactive. The switch is locked while charging or in warp, and before **Practical Warp Drive** is researched. During warp, the platform name displays a cyan **WARP-\<level\>** badge on the space map.
- **Tachyon detector (science boost):** Manual start and stop buttons, current route density, final-route position curve, speed/power/relay multipliers, research boost and ETA, and detector start/stop circuit conditions.
- **Warp drive:** Manual engage and disengage buttons, entry prerequisite checklist, reserve charge and outage cover time, power and acceleration readouts, and engage/disengage circuit conditions.
- **Read Signals:** Configurable telemetry outputs shown in the right-hand panel below the current mode's circuit conditions.

### Circuit automation

Connect Red or Green wire to the terminal at the front-left of the dais. Conditions evaluate the sum of both wire networks and persist in blueprints and settings pastes:

| Condition | Effect while true |
| --- | --- |
| **Engage if condition** | Starts charging whenever all four entry requirements are met; turning false afterward does not cancel warp. |
| **Disengage if condition** | Cancels charging or exits warp immediately, overriding **Engage**. |
| **Start detector / boost if condition** | Latches the detector on until stopped. |
| **Stop detector / boost if condition** | Switches the detector off, overriding **Start**. |

**Tip:** Long Shattered Planet expeditions can be automated by setting **Engage** when propellant and ammunition buffers exceed **80%** and **Disengage** when either drops below **20%**, causing the ship to drop into normal space automatically whenever it needs to harvest asteroids.

All five telemetry signals can be toggled individually and reassigned (**W**, **D**, and **S** unlock with **Practical Warp Drive**; **D** and **T** default off):

| Default signal | Value |
| --- | --- |
| **W** | Integer warp level while in subspace (0 otherwise) |
| **D** | Whole kilometres remaining along the current space connection |
| **C** | Warp capacitor charge percentage (0 – 100) |
| **S** | Effective platform velocity in whole km/s |
| **T** | Ambient tachyon density in whole particles/s |

## Compatibility and technical details

- **Dependencies:** Requires `base >= 2.1.0` and `space-age >= 2.1.0`. [Beyond the Edge: Space Lab](../spacelab/README.md) is optional.
- **Existing saves:** Safe to add to an ongoing late-game save; existing recipes, technologies, and platforms remain untouched.
- **Technical references:**
  - [Power bank mechanics](../docs/power.md) — Capacitor self-discharge, adaptive surplus grid sharing, and cycle charts.
  - [Warp Drive architecture](docs/architecture.md) — Composite entity structure, subspace visual layers, shockwave asteroid sweep, and electrical state machine.
  - [Warp Drive audio synthesis](docs/audio.md) — Procedural 48 kHz sound bank, harmonic charge steps, and dimensional breach synthesis.
- **Asset attribution:** Hull sprites, core state overlays, item and technology icons, subspace shockwaves, streaks, and anomalies are original 3D/procedural renders generated in this repository, and all audio is synthesized locally. Harmless local subspace lightning uses Factorio's procedural Fulgora bolt renderer without bundling copied vanilla graphics.
