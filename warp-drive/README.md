# Beyond the Edge: Warp Drive

**Beyond the Edge: Warp Drive** is a standalone post-game mod for **Factorio: Space Age**. It adds the <img src="../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive**, a space platform building with two operating modes:

- **Warp drive:** Lets the platform enter subspace and travel at 10 or more times its thruster speed. No asteroids appear during warp. This mode requires **Practical Warp Drive** research.
- **Tachyon detector:** Speeds up research. The bonus grows with the distance traveled toward the Shattered Planet. It makes the very expensive **Practical Warp Drive** research possible, and it boosts all other research afterwards.

[![Watch the Warp Drive demo on YouTube](../media-posts/warp-drive/video/thumbnail-small.jpg)](https://www.youtube.com/watch?v=i347-PD4jQw)

## How it works

To unlock warp travel:

1. Research **Theoretical Warp Drive**, craft a **Warp Drive**, and place it on a space platform. The tachyon detector starts automatically.
2. Select **Practical Warp Drive** as the active research and supply science packs to laboratories on the platform or on planets.
3. Send the platform toward the Shattered Planet, with as much spare power as possible, until the research is complete.

Once **Practical Warp Drive** is researched:

1. Open the drive window and set **Operating mode** to **Warp drive**.
2. Set a destination. Once the platform is more than 1,000 km from its starting point and its thruster speed is at least 50 km/s, press **Engage warp drive**. The drive charges for about 10 s and enters warp.
3. Warp ends automatically 1,000 km before the destination. To leave warp earlier, press **Disengage**.

Asteroids cannot be collected during warp. On long trips, the platform has to leave warp from time to time to collect resources.

## Warp Drive

| Property | Value |
| --- | --- |
| **Dimensions** | 8×8, one per space platform |
| **Health** | 3,000 |
| **Detector power** | Up to 1 GW of spare power |
| **Warp power** | 10 MW per warp level for each 1,000 t of platform mass |
| **Rocket capacity** | 1 |

![Warp Drive in warp](docs/warp-drive-warp.gif)

Crafting one **Warp Drive** takes **120 s**:

- <img src="../docs/icons/quantum-processor.png" width="24" height="24" alt=""> 200 Quantum Processors
- <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> 500 Superconductors
- <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 1,000 Tungsten Plates
- <img src="../docs/icons/carbon-fiber.png" width="24" height="24" alt=""> 500 Carbon Fibers
- <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> 500 Supercapacitors

## Technologies

Both technologies cost all 12 science packs. **Theoretical Warp Drive** requires <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium Science Pack research.

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-theoretical-warp-drive.png" width="48" height="48" alt=""><br>**Theoretical Warp Drive** | 10,000 × 120 s | The <img src="../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive** as a tachyon detector. |
| <img src="../docs/icons/technology/bte-practical-warp-drive.png" width="48" height="48" alt=""><br>**Practical Warp Drive** | 1,000,000,000 × 120 s | Warp travel with every Warp Drive, and the general science boost. |

The cost of **Practical Warp Drive** is only practical with the tachyon bonus.

## Tachyon detector

The detector adds bonus progress to the active research. Laboratories consume science packs at their normal rate. The detector uses only spare power, so it does not slow down other machines (see [Power bank mechanics](../docs/power.md)).

Until **Practical Warp Drive** is researched, the bonus applies only to that technology.

### Which laboratories receive the bonus

| Laboratories on the drive's platform | Bonus applies to | Strength |
| --- | --- | --- |
| At least one | Working laboratories on that platform | 100% |
| None | Working laboratories on all planets | 10% |

A single laboratory on the platform, even an idle one, stops the bonus for planets. Bonuses from several platforms without laboratories add up.

Onboard laboratories need science packs from planets, or from the platform itself with [Beyond the Edge: Space Lab](../spacelab/README.md).

### Research bonus

Each laboratory's bonus is its normal research rate multiplied by $B$:

```math
B = T \cdot S \cdot P \cdot R
```

| Factor | Value |
| --- | --- |
| **Tachyon density** ($T$) | 10 to 10,000 particles/s, depending on the platform's position |
| **Speed** ($S$) | 1 at rest, plus 1 for each 100 km/s |
| **Power** ($P$) | 1 for each 100 MW delivered to the detector, up to 10 at 1 GW |
| **Relay** ($R$) | 1 for laboratories on the platform, 0.1 for laboratories on planets |

Tachyon density rises steeply after the Solar System Edge:

![Tachyon density between the Solar System Edge and the Shattered Planet](docs/tachyon-density-chart.svg)

| Position | Distance past the Solar System Edge | Density ($T$) |
| --- | ---: | ---: |
| Nauvis, Vulcanus, Gleba, or Fulgora | | 10 |
| Aquilo | | 30 |
| Solar System Edge | 0 km | 100 |
| | 100,000 km | about 1,000 |
| | 500,000 km | about 5,000 |
| | 2,000,000 km | about 9,100 |
| Shattered Planet | 4,000,000 km | 10,000 |

**Example:** A platform travels at 50 km/s ($S = 1.5$), 500,000 km past the Solar System Edge ($T = 5{,}000$), and supplies 500 MW to the detector ($P = 5$). The bonus is **37,500×** for laboratories on the platform, or **3,750×** for laboratories on planets. With 100 onboard laboratories at a research speed of 1, **Practical Warp Drive** takes about 9 hours.

The **Severely impatient mode** map setting multiplies the bonus for **Practical Warp Drive** by another 1,000.

### General science boost

After **Practical Warp Drive** is researched, the detector boosts any active research. The bonus uses the same formula, divided by 10,000. At the Shattered Planet, at 50 km/s and with 1 GW of detector power, laboratories receive:

- **On the platform:** +1,500% research speed.
- **On planets:** +150% research speed for each platform.

To use the boost, set **Operating mode** to **Tachyon detector (science boost)** and press **Start boost**.

## Warp travel

### Entering warp

1. Set **Operating mode** to **Warp drive**.
2. Check **Entry requirements** in the drive window:
   - The platform is traveling along a route longer than 2,000 km.
   - It is more than 1,000 km from both ends of the route.
   - Its thruster speed is at least 50 km/s.
   - The re-entry lockout has ended.
3. Press **Engage warp drive**. The drive fills its warp reserve, which takes about 10 s with enough spare power, and then enters warp.

If the **Engage warp drive** button is disabled, its tooltip shows the reason.

If a requirement is no longer met while the drive is charging, charging stops and the reserve is lost. The next attempt is possible after 5 s.

### Warp level and speed

The drive enters warp at **Warp-1**. The level then rises by 1 every 2 s until it reaches the limit set by thruster speed or spare power. Each level needs 50 km/s of thruster speed and multiplies the platform's speed by another 10:

```math
v_{\mathrm{warp}} = 10 \cdot \mathrm{level} \cdot v_{\mathrm{thruster}}
```

There is no maximum level. Examples for a **10,000 t** platform:

| Warp level | Thruster speed | Speed in warp | Power once the reserve is full |
| --- | ---: | ---: | ---: |
| **Warp-1** | 50 km/s | 500 km/s | 105 MW |
| **Warp-2** | 100 km/s | 2,000 km/s | 205 MW |
| **Warp-5** | 250 km/s | 12,500 km/s | 505 MW |
| **Warp-10** | 500 km/s | 50,000 km/s | 1,005 MW |

If the platform slows down, the warp level drops with it.

### Warp reserve

The drive stores energy in its own warp reserve. The size of the reserve and the power it needs depend on the platform's mass:

| | For each 1,000 t | 10,000 t platform |
| --- | ---: | ---: |
| **Full reserve** | 100 MJ | 1 GJ |
| **Charging** | Up to 10.5 MW | Up to 105 MW |
| **Entering warp** | Spends 80 MJ, 20 MJ remains | Spends 800 MJ, 200 MJ remains |
| **Refilling during warp** | Up to 10 MW | Up to 100 MW |
| **Each warp level** | 10 MW | 100 MW |
| **Loss from a full reserve** | 0.5 MW | 5 MW |

If the platform does not generate enough power for the current level, the reserve covers the difference and the level stops rising. Without any power, a full reserve lasts about 10 s at Warp-1, 5 s at Warp-2, and 1 s at Warp-10. Right after entering warp, it lasts one fifth of that.

The drive uses only spare power, so turrets and other machines keep running. Formulas and charts: [Power bank mechanics](../docs/power.md).

### Leaving warp

Warp ends when:

- **Disengage** is pressed or the **Disengage if** condition is true.
- The platform is 1,000 km from the end of the route, or stops traveling.
- The warp reserve is empty.
- Thruster speed stays below 50 km/s for 5 s.

After that, the drive cannot enter warp again for **10 s**.

## Circuit network

Red and green wires connect to the terminal at the front left of the drive. Without a wire, the drive window shows **Circuit not connected**, and conditions have no effect. Once a wire is connected, the **Circuit connection** panel appears. The numbers in its title are the IDs of the connected networks, with their signals in the tooltip.

The **Input** and **Output** sections of the panel each have an **R** and a **G** checkbox for the red and the green wire, as in other buildings. All colors are selected at first. Conditions use the sum of the selected input colors. With both wires connected, the drive's own signals count twice, as in other buildings. To count them once, select only one color under **Output**.

The panel shows the current value of each signal in the corner of its slot. Each condition compares a signal with a second signal or a constant. Its row turns green while the condition is true. To choose the second signal or the constant, click the right slot. A right click clears it.

| Condition | Effect while true |
| --- | --- |
| **Engage if** | The drive engages as soon as all entry requirements are met. When the condition becomes false, warp continues. |
| **Disengage if** | Charging or warp stops, and the drive cannot engage. |
| **Start detector if** or **Start boost if** | The detector starts and stays on until it is stopped. |
| **Stop detector if** or **Stop boost if** | The detector stops and cannot start. |

If both conditions of a pair are true, **Disengage** and **Stop** take priority. Only the conditions of the selected operating mode are active.

With **Read warp drive signals** on, the drive sends these outputs on the selected output colors. Each output can use another signal. Clear a signal to leave that output out. **W**, **D**, **C**, and **S** are available after **Practical Warp Drive** research.

| Default signal | Value |
| --- | --- |
| **W** | Warp level, rounded down, or 0 outside warp |
| **D** | Distance to the destination in km |
| **C** | Charge of the warp reserve in percent |
| **S** | Current speed in km/s, including warp |
| **T** | Tachyon density in particles/s |

**Tip:** To automate long trips, set **Engage** to a high level of fuel and ammunition, such as 80%, and **Disengage** to a low level, such as 20%. The platform then leaves warp to collect asteroids whenever it runs low.

## Compatibility and technical details

- **Dependencies:** `base >= 2.1.0` and `space-age >= 2.1.0`. [Beyond the Edge: Space Lab](../spacelab/README.md) is optional.
- **Existing saves:** The mod can be added to an existing save. It does not change existing recipes, technologies, or buildings.
- **Technical references:**
  - [Power bank mechanics](../docs/power.md): the shared capacitor model.
  - [Architecture](docs/architecture.md): entities, visual effects, asteroid removal, and power.
  - [Audio](docs/audio.md): how the sounds are generated and played.
- **Asset attribution:** Scripts in this repository generate all sprites, icons, effects, and sounds. The lightning uses Factorio's own lightning renderer, and the electric arcs use the Tesla turret beam graphics from Space Age.
