# Beyond the Edge: Stargate

**Beyond the Edge: Stargate** is a standalone mod for **Factorio**, with or without the **Space Age** expansion. It adds player-built gates that link planetary surfaces. Without Space Age, gates link Nauvis with itself and with surfaces added by other mods. Characters, vehicles, wildlife, and trains (manual or automated) travel between paired gates on any planets.

The mod adds:
- Three technologies: **Experimental Gates**, **Controllable Stargate Jumps**, and **Stargate Rail Transit**.
- A <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** that fits in one rocket.
- A **Stargate Construction Site** that collects bulk materials on the ground.
- The permanent **Stargate**.

## How it works

1. Research **Experimental Gates** and craft a **Stargate Construction Kit**.
2. Place the kit on a planet and deliver bulk materials to the **Construction Site**. The gate assembles itself in 60 s.
3. Power the finished gate. It charges its own capacitor bank and opens once the bank is full.
4. Walk or drive into the open ring. A gate with no partner sends the traveller to a random place on a visited world. After researching **Controllable Stargate Jumps**, two gates can be paired into a fixed route.
5. With **Stargate Rail Transit** research completed, a paired gate becomes a train station that passes whole trains to its partner.

## Technologies

The prerequisites and science packs depend on whether Space Age is installed. The costs are the same in both games.

| | With Space Age | Without Space Age |
| --- | --- | --- |
| **Experimental Gates** requires | <img src="../docs/icons/technology/quantum-processor.png" width="24" height="24" alt=""> Quantum Processor, <img src="../docs/icons/technology/fusion-reactor.png" width="24" height="24" alt=""> Fusion Reactor, and all four tier 3 module technologies (Speed, Productivity, Efficiency, and Quality Module 3; Quality Module 3 only when Quality is enabled) | <img src="../docs/icons/technology/space-science-pack.png" width="24" height="24" alt=""> Space Science Pack and the three tier 3 module technologies (Speed, Productivity, and Efficiency Module 3) |
| Science packs (all three technologies) | Every pack except Military and Promethium, so gates can be built before travelling to the Solar System Edge. <img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space, <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic, <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic | Every base game pack except Military. <img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space |

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-stargate-experimental-gates.png" width="48" height="48" alt=""><br>**Experimental Gates** | 1,000 × 60 s | The <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** recipe. Until pairing is researched, gates open to random destinations. |
| <img src="../docs/icons/technology/bte-stargate-controlled-jumps.png" width="48" height="48" alt=""><br>**Controllable Stargate Jumps** | 2,000 × 60 s | **Paired gate** selection, which links two gates on any planets. Stays locked until a player character makes one jump through an unpaired gate (on foot or in a vehicle). |
| <img src="../docs/icons/technology/bte-stargate-rail-transit.png" width="48" height="48" alt=""><br>**Stargate Rail Transit** | 5,000 × 60 s | **Train station** mode (**Single track** or **Double track**), so trains pass between paired gates. |

## Construction

A gate is built in two parts. The kit holds the precision electronics and fits in one rocket. The heavy plates are delivered on the ground.

### Stargate Construction Kit

One <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** takes **60 s** to craft. It stacks to 1 and weighs **1,000 kg** (one full rocket).

| With Space Age | Without Space Age |
| --- | --- |
| <img src="../docs/icons/quantum-processor.png" width="24" height="24" alt=""> 16 Quantum Processors | <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> 50 Processing Units |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> 10 Supercapacitors | <img src="../docs/icons/accumulator.png" width="24" height="24" alt=""> 20 Accumulators |
| <img src="../docs/icons/quality-module-3.png" width="24" height="24" alt=""> 8 Quality Module 3 (8 Efficiency Module 3 when Quality is disabled) | <img src="../docs/icons/speed-module-3.png" width="24" height="24" alt=""> 8 Speed Module 3 |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 50 Tungsten Plates | <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> 50 Low Density Structures |
| <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete | <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> 50 Superconductors | <img src="../docs/icons/steel-plate.png" width="24" height="24" alt=""> 100 Steel Plates |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> 50 Holmium Plates | |

### Site delivery and assembly

Placing the kit creates a **Stargate Construction Site**. With Space Age, it can be placed on any planetary surface with gravity of at least 0.1 m/s², but not on space platforms. The site is an unpowered container. Its slots are filtered to exact stacks of four materials, so it never overfills: **11 slots** with Space Age and **13 slots** without. Materials can be delivered by hand, inserter, or robot.

| With Space Age | Amount | Slots | Without Space Age | Amount | Slots |
| --- | --- | --- | --- | --- | --- |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> Tungsten Plate | 250 | 5 | <img src="../docs/icons/steel-plate.png" width="24" height="24" alt=""> Steel Plate | 500 | 5 |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> Holmium Plate | 300 | 3 | <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> Low Density Structure | 200 | 4 |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> Superconductor | 200 | 1 | <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> Processing Unit | 200 | 2 |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> Supercapacitor | 200 | 2 | <img src="../docs/icons/accumulator.png" width="24" height="24" alt=""> Accumulator | 100 | 2 |
| **Total** | | **11** | **Total** | | **13** |

When all slots are full, the site consumes the materials and becomes an **Assembling Stargate**. Assembly takes **60 s**. The finished **Stargate** then replaces it and keeps its quality and health percentage.

Before opening, a full gate spends **8 GJ over 1 s** on its activation, then forms the veil for 2 s. Only a fully formed veil can send travellers or start a train transfer. Disengaging during activation cancels it and keeps the unspent energy in the bank.

**Note:** A Construction Site can be mined, which returns the kit and all delivered materials. Once assembly starts, the gate is permanent: neither an assembling nor a finished gate can be mined or deconstructed. Destruction at any stage leaves only scorched remnants (they fade after 15 minutes) and refunds nothing.

### Specifications

| Property | <img src="../docs/icons/bte-stargate-construction-kit.png" width="48" height="48" alt=""><br>Construction Site | Assembling Stargate | Finished Stargate |
| --- | --- | --- | --- |
| **Dimensions** | 14×14 (2×2 rail grid) | 14×14 (2×2 rail grid) | 14×14 (2×2 rail grid) |
| **Health** | 3,000 | 5,000 | 20,000 |
| **Resistances** | 100% impact, 80% fire, 50% acid | 100% impact, 80% fire, 50% acid | 100% impact, 80% fire, 50% acid |
| **Placement** | Planetary surfaces (gravity ≥ 0.1 m/s²) | Automatic (60 s assembly) | Permanent (not minable or blueprintable) |
| **Aquilo heating** | Accepts materials while cold | Continues assembly while cold | Requires 1 MW from adjacent heat pipes |
| **Power bank** | None | None | 10 GJ capacitor (1 GW active upkeep) |
| **Minable** | Refunds kit and all delivered items | No | No |

## Operation and portal travel

An open gate shows a blue veil inside the ring. Crossing the veil starts a jump. Crossing the concrete floor of a closed gate does not.

![The open Stargate: aqua ripples cross the veil above the concrete approach](docs/stargate-active.gif)

Selecting a finished gate opens its control panel:

- **Name:** A new gate is named after its planet with the next free number, such as *Nauvis gate 1*. It can be renamed.
- **Paired gate:** Unlocked by **Controllable Stargate Jumps**. Links the gate both ways with any other gate, on the same or another planet. In multiplayer, only gates of the same force can be paired. Any earlier pairing on either gate is broken. Pairing cannot change while a train is passing through an affected gate. Destroying a gate leaves its partner unpaired.
- **Engage gate:** Turns the gate on or off.
- **Engage when:** Appears when a red or green circuit wire is connected to the terminal at the base of the west tower. The gate stays closed while the condition is false.
- **Keep charged when disengaged:** Keeps the capacitor full (**50 MW** trickle) while the gate is disengaged or held closed by the circuit. Re-enabling a full gate starts its three-second opening sequence.

Characters, cars, tanks, Spidertrons, and ground units can move freely across the floor and through a closed ring. They collide only with the side capacitor banks, towers, and corner cabinets.

Only the **sending** gate needs power and heat. A receiving gate accepts travellers and trains even while it is closed, unpowered, switched off, or frozen.

### Uncontrolled experimental jumps

An engaged gate with **no partner** still opens. It leads to a random visited world: any planet, or any other world added by a mod, whose landing area has been charted or that already has a gate. This includes the origin world. Space platforms are never chosen.

The traveller arrives at the nearest unexplored chunk to that world's spawn point that has collision-free solid ground. Chunks of only water or lava are skipped. On a small world that is already fully explored, such as a limited-size moon, the traveller arrives at the explored chunk farthest from the spawn point instead. There is no gate at the landing site. Cliffs, islands, and nearby enemies are not cleared, so expeditions should carry equipment and a way back.

The first jump through an unpaired gate unlocks **Controllable Stargate Jumps** for research.

### Characters, vehicles, and wildlife

- **On foot:** The jump takes about 3 seconds, during which the camera follows the character to the destination. The character then walks five tiles south, clear of the gate. Cancelling the cutscene skips the wait.
- **Vehicles:** Cars, tanks, and Spidertrons jump once their center enters the ring. This works with a crew, with passengers, with no one aboard, or with a remote driver. Crew, cargo, fuel, ammunition, and equipment grids travel with the vehicle.
  - Remote drivers return to normal view on the origin surface when the vehicle enters.
  - Arriving vehicles face south and drive five tiles clear. Spidertron autopilot queues are cleared.
  - Vehicles that cannot exist on the destination surface stay at the origin ring.
  - An arriving Spidertron cannot re-enter the gate it came out of for **1 s** while it walks clear. Other gates, vehicles, and characters are not affected.
- **Hostile wildlife:** Biters, spitters, and pentapods that wander into an open gate cross to the partner gate as well. They emerge south of the destination ring. Gates near active nests need defending.

### Freezing on Aquilo

On surfaces that require heating, such as Aquilo, a finished gate needs **1 MW of heat** from adjacent heat pipes. For comparison, an assembling machine needs 100 kW and a Rocket Silo 300 kW.

Without heat, the gate freezes:
- Ice covers the gate and its status lights go dark.
- Charging stops, and the stored charge leaks away.
- The gate cannot open to send travellers.

A frozen gate still **receives** travellers and trains from a warm partner. Construction Sites and Assembling Stargates keep accepting materials and assembling in the cold. They show frost while unheated, so the 1 MW heat pipe coverage can be checked before the gate is finished.

## Power consumption

Each gate has its own **10 GJ superconducting capacitor bank** instead of drawing a fixed wattage. The bank powers only its own gate. It never discharges back into the grid and does not count as accumulator capacity.

| Gate state | Capacitor behavior | Network power draw |
| --- | --- | --- |
| **Disengaged (idle)** | Self-discharges at 0.5% per second (50 MW when full; drops to 37% in 200 s) | 0 W (50 MW if **Keep charged when disengaged** is ticked) |
| **Charging (closed)** | Fills 0 → 10 GJ (~10 s on ample surplus power) | Up to 1.05 GW (1 GW charge + 50 MW leak) |
| **Opening** | A full 10 GJ store discharges 8 GW internally for 1 s, followed by 2 s of veil formation | About 2 GJ retained, less normal leakage |
| **Open (refilling)** | Sustains 1 GW wormhole upkeep while refilling 8 GJ (~37 s) | Up to 1.25 GW (1 GW upkeep + 50 MW leak + 200 MW refill) |
| **Open (full)** | Holds 10 GJ steady | 1.05 GW (1 GW upkeep + 50 MW leak) |

The bank protects factory production:
- It raises its demand gradually while the grid is **100%** satisfied.
- It backs off at once when generation falls short.
- Several gates on one grid share the surplus automatically.

Accumulators on the grid still discharge into an open gate if generators fall behind. If the bank drains to **0 J**, the gate closes and must recharge to the full **10 GJ** before it can reopen.

Status lights are cyan in normal operation. They turn yellow during activation and veil formation, and back to cyan once the gate is open. They turn red while charging, or when an open gate receives less than **1 GW**. A closed gate with no power reaching it (off the grid, or on a network with no generation) stays unlit.

Formulas, decay curves, and sharing charts: [Power bank mechanics](../docs/power.md).

## Train station mode

Researching **Stargate Rail Transit** enables the **Train station** selector in the gate window. Each layout places ramped tracks through the gate. It also adds a hidden train stop named after the gate, which trains drive towards but never stop at.

The gate's 14-tile width is split into 4 tiles of side platform, a 2-tile rail lane, a 2-tile center median, a second 2-tile rail lane, and 4 tiles of side platform. All build stages snap to the 2×2 rail grid, so player rails line up with the gate's tracks at its south edge.

- **Single track, bidirectional:** One central lane carries both departures (northbound) and arrivals (southbound). It is simple to connect. However, a train cannot enter while another train is on the partner gate's track. Two trains waiting nose to nose at paired single-track gates deadlock unless there are passing sidings outside.
- **Double track, right-hand or left-hand running:** Separate departure and arrival lanes, each two tiles from the center line (4 tiles apart). Trains can run both ways at the same time.

Clicking a station gate, or its station on the map, opens the Stargate window. Renaming the gate renames its station.

Characters, vehicles, and units can still use a station gate. They emerge along the center median on double-track gates, or beside the rail on single-track gates.

### Signaling and transit rules

1. **Built-in entry signal:** Each gate has its own rail signal at the entrance of the departure lane. It is linked to the partner gate and shows whether the arrival side is free. It turns green when all of these are true:
   - The gate is open.
   - Its partner is in station mode, with no other train emerging.
   - The rail block just past the partner's south exit is clear.

   Otherwise the signal is red. Automatic trains wait at the entrance as usual, without "No path" alerts. Player signals cannot be placed inside the gate, and none are needed near it.
2. **Entering:** Trains head for the gate's hidden stop behind the ring. They are captured at full speed when the front crosses the south edge. As with any rail block, an automatic train that has reserved a green entry signal continues even if the gate closes just after. Manually driven trains ignore red signals and enter any open gate. If the gate is closed, they stop behind the ring and leave once it opens.
3. **Transfer and arrival:** Each locomotive or wagon disappears into the veil one at a time. It emerges southbound from the partner gate, coupled to the carriage ahead. Each carriage keeps its cargo, fluid temperature, fuel, equipment grid, quality, health, color, train group, interrupts, and seated drivers. Remote drivers are ejected, as with vehicles. An automatic train drives on to its next stop from its first carriage and takes branches normally while the rest keep emerging, even when it comes out wagons first, pushed by a rear locomotive.
4. **Chained gates:** A train can be longer than the track between two station gates. Its front can enter a second gate while its rear is still emerging from the first. This works across any number of gates, as long as each next gate accepts the train.
5. **Blocked exits and collisions:** Once a train starts entering a gate, the whole train is sent through, even if power is lost. If the emerging train slows or stops before its tail clears the ring (a red signal, parked train, station, or dead end), the gate pushes it straight forward until every carriage is clear. If the front hits something that cannot move, any carriages still in the ring or not yet emerged collide and are destroyed with their cargo. Seated drivers are thrown clear onto the platform.

**Tip:** On the arrival side, place the first rail signal at least one longest-train length past the gate. The track between the gate and that signal then always has room for an arriving train. Place junctions and stations after it.

The video below shows an arrival with too little free track. The wagons still in the gate when the train stops are destroyed.

https://github.com/user-attachments/assets/327e9706-8cbd-4cf7-bd67-c6efa6742ae1



## Logistic train networks

Station gates work with supported train dispatcher mods automatically. The only setup is pairing two station gates on different planets.

### Shared routing rules

Both supported dispatchers route across planets in the same way:

- **Multi-hop networks:** Planets linked by paired station gates form one rail network, directly or through other planets (such as Nauvis ↔ Fulgora ↔ Aquilo). Dispatchers route trains through every gate on the way to providers and requesters, and back to their depots.
- **Route choice:** The route with the **fewest gate hops** always wins. Among routes with equal hops, Factorio's train pathfinder picks the one with the lowest track penalty. Unreachable rail islands are skipped in favor of longer reachable routes.
- **Gate state is ignored:** Links stay active whether gates are open, closed, unpowered, or frozen. A dispatched train waits at a closed gate's red entry signal until it opens.
- **Unique station names:** Each station gate needs a name that no other train stop on its planet uses. A gate with a duplicate name is left out of automated routing until it is renamed.
- **Reachable tracks:** Single-headed trains must be able to drive forward out of each arrival gate to their target stop or depot. Use locomotives at both ends where tracks end in dead-end bays.

### LTN – Logistic Train Network

With [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork) (2.7.1 or newer) installed:

- Gate pairs serve all LTN networks at once. LTN Encoded Network IDs on depots, providers, and requesters still decide which stops serve each other.
- For a depot on one planet to send empty trains to a provider on another, enable LTN's **Advanced cross-surface delivery** map setting.

### Cybersyn 2

With [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) (0.6.1 or newer) installed:

- Connected planets share one Cybersyn 2 surface topology. Network masks work normally. Leave manual topology signals unset on train groups and stations that should use gates, because a custom topology overrides the shared one.
- While passing through gates, a dispatched train leaves its Cybersyn 2 train group for a while. Its schedule then shows the gate hops and target stop. It rejoins its group after the last gate.
- The original Project Cybersyn is not supported. It has no cross-surface API for other mods.

## Compatibility and technical details

- **Dependencies:** `base >= 2.1.0`. Space Age (`space-age >= 2.1.0`) is optional: with it, gates use Space Age materials and science, freeze on Aquilo, and cannot be built without gravity. Optional integrations turn on automatically with `LogisticTrainNetwork >= 2.7.1` or `cybersyn2 >= 0.6.1`.
- **Other mods:** overhaul mods can replace the construction site's materials in their data or data-updates stage, through `data.raw["mod-data"]["bte-stargate-construction-bill"].data.requirements`, a list of `{name = <item>, amount = <count>}`. Amounts are rounded up to whole stacks. The kit recipe (`bte-stargate-construction-kit`) and the three technologies are ordinary prototypes, so their ingredients, science packs, and prerequisites can be edited like any other from a mod that loads after Stargate. Their names must stay the same, and **Controllable Stargate Jumps** must stay disabled at the start, because the first jump through an unpaired gate unlocks it.
- **Existing saves:** The mod can be added to a running late-game save. Gate pairings and station lines from earlier versions are kept.
- **Technical references:**
  - [Stargate architecture and grid geometry](docs/architecture.md): in-game appearance, rail grid alignment, exact-stack construction slots, ground artwork and elevated arch, collision barriers, and Aquilo frost.
  - [Portal transit and random destinations](docs/portal-transit.md): cross-surface cutscenes, vehicle and unit transfer, and choosing solid ground in uncharted areas.
  - [Stargate railway mechanics](docs/railway.md): stop braking geometry, carriage cloning, coupling guards at high speed, chaining several gates, curved-approach rendering quirks, and a comparison with RiftRail and the Space Exploration space elevator.
  - [Logistic train dispatcher integration](docs/logistic-trains.md): connected surface graphs, multi-hop pathfinding, LTN schedule injection, and the Cybersyn 2 plugin.
  - [Power bank mechanics](../docs/power.md): shared capacitor model, self-discharge, and surplus sharing.
  - [Remaining plan](PLAN.md): planned Homecoming Journey hooks and future evaluations.
- **Asset attribution:** All construction stages, ring and track sprites, remnants, map markers, GUI track diagrams, icons, and gate and train sounds are original assets generated by scripts in this repository. The electric arcs use the Tesla turret beam graphics from Space Age, or the Destroyer's electric beam from the base game without it. Each bolt plays the base game's accumulator window closing sound.
