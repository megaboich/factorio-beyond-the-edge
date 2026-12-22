# Beyond the Edge: Stargate

**Beyond the Edge: Stargate** is a standalone mod for **Factorio**, with or without the **Space Age** expansion. It adds Stargates that players build on their planets. Activating a gate opens a wormhole to its paired gate. Characters, vehicles, wildlife, and trains (manual or automated) cross it instantly. Travel is one-way, from the sending gate to the receiving gate, until two-way travel is researched. Without Space Age, gates connect places on Nauvis and surfaces added by other mods.

The mod adds:
- **Stargates**: permanent buildings that open wormholes to each other.
- A construction process in two steps. A <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit**, which fits in one rocket, places a **Stargate Construction Site**. Once the bulk materials are delivered to the site, it turns into a gate.
- Ten technologies for construction, operating time, trains, circuit control, and two-way travel.

## How it works

1. Research **Stargates** and craft one **Stargate Construction Kit** for each gate. If both gates are on the same surface, **Multiple gates per surface** is also required.
2. Place the kit on a planet to create a **Construction Site**, then deliver the bulk materials to it. The gate assembles itself in 60 s.
3. In the gate window, select the other gate under **Destination**, then select **Activate**. The sending gate first charges its capacitors to the full **10 GJ** from spare network power, at up to **1 GW**. While the connection is open, it needs another **1 GW**. The receiving gate needs no power.
4. With the **Deadly opening burst** map setting on, keep both gates and the area in front of them clear while the wormhole forms.
5. Walk or drive into the open gate. The connection stays open for up to 5 minutes. To return, wait until it closes, either by deactivation at the sending gate or at the time limit. Then activate the other gate.
6. After **Stargate rail transit** research, a gate can become a train station that sends whole trains to its partner.

## Technologies

With Space Age, the **Stargates** technology unlocks once **10,000 <img src="../docs/icons/scrap.png" width="24" height="24" alt=""> scrap** has been mined on Fulgora. Scrap mined before the mod was installed also counts. The technology unlocks only the kit recipe. Its ingredients still need their own research.

The upgrades come in three tiers. Each tier adds science packs to the cost.

| Tier | Science packs with Space Age | Science packs without Space Age |
| --- | --- | --- |
| 1 | <img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space, <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic, and <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic | <img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, and <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space |
| 2 | Tier 1, plus <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural and <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic | Tier 1, plus <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production and <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility |
| 3 | Tier 2, plus <img src="../docs/icons/promethium-science-pack.png" width="24" height="24" alt=""> Promethium | Same as tier 2 |

Without Space Age, the **Stargates** technology requires <img src="../docs/icons/technology/space-science-pack.png" width="24" height="24" alt=""> Space Science Pack and the three tier 3 module technologies (Speed, Productivity, and Efficiency Module 3). It costs all six base game science packs.

Each upgrade requires **Stargates** and the technologies that unlock its tier's science packs. The operating time upgrades are researched in order. **Double track Stargates** also requires **Stargate rail transit** and **Stargate duplex mode**.

| Technology | Tier | Cost | Unlocks |
| --- | --- | --- | --- |
| <img src="../docs/icons/technology/bte-stargate-experimental-gates.png" width="48" height="48" alt=""> Stargates | | Scrap milestone, or 1,000 × 60 s without Space Age | <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> Stargate Construction Kit, pairing, and one-way travel. |
| <img src="../docs/icons/technology/bte-stargate-operating-time-1.png" width="48" height="48" alt=""> Stargate operating time 1 | 1 | 2,000 × 60 s | Connections stay open for up to 10 minutes. |
| <img src="../docs/icons/technology/bte-stargate-circuit-control.png" width="48" height="48" alt=""> Stargate circuit control | 1 | 2,000 × 60 s | Destination selection, conditions, and readouts by circuit. |
| <img src="../docs/icons/technology/bte-stargate-rail-transit.png" width="48" height="48" alt=""> Stargate rail transit | 1 | 3,000 × 60 s | Single-track stations. |
| <img src="../docs/icons/technology/bte-stargate-operating-time-2.png" width="48" height="48" alt=""> Stargate operating time 2 | 2 | 3,000 × 60 s | 20 minutes. |
| <img src="../docs/icons/technology/bte-stargate-duplex.png" width="48" height="48" alt=""> Stargate duplex mode | 2 | 5,000 × 60 s | Two-way travel. |
| <img src="../docs/icons/technology/bte-stargate-operating-time-3.png" width="48" height="48" alt=""> Stargate operating time 3 | 2 | 4,000 × 60 s | 38 minutes. |
| <img src="../docs/icons/technology/bte-stargate-double-track.png" width="48" height="48" alt=""> Double track Stargates | 3 | 5,000 × 60 s | Separate arrival and departure tracks in two-way mode. |
| <img src="../docs/icons/technology/bte-stargate-unlimited.png" width="48" height="48" alt=""> Unlimited Stargate operating time | 3 | 5,000 × 60 s | No time limit. |
| <img src="../docs/icons/technology/bte-stargate-multiple-gates.png" width="48" height="48" alt=""> Multiple gates per surface | 3 | 10,000 × 60 s | More than one gate on a surface. |

## Construction

A gate is built in two steps. The kit contains the advanced components and fits in one rocket. The bulk materials are delivered to the construction site separately.

Players can build only **one gate** per surface until **Multiple gates per surface** is researched. A construction site counts as a gate. In multiplayer, the limit applies to all forces together, and the force that builds the second gate needs the research.

A gate occupies **14×14** tiles and has **20,000** health. It can be built on planets with a gravity of at least 0.1 m/s², but not on space platforms.

### Stargate Construction Kit

Crafting a <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** takes **60 s**. Kits do not stack, and each weighs **1,000 kg**, a full rocket load.

| With Space Age | Without Space Age |
| --- | --- |
| <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> 50 Processing Units | <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> 50 Processing Units |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> 10 Supercapacitors | <img src="../docs/icons/accumulator.png" width="24" height="24" alt=""> 20 Accumulators |
| <img src="../docs/icons/quality-module-3.png" width="24" height="24" alt=""> 8 Quality Module 3 (<img src="../docs/icons/speed-module-3.png" width="24" height="24" alt=""> 8 Speed Module 3 when Quality is disabled) | <img src="../docs/icons/speed-module-3.png" width="24" height="24" alt=""> 8 Speed Module 3 |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 50 Tungsten Plates | <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> 50 Low Density Structures |
| <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete | <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> 50 Superconductors | <img src="../docs/icons/steel-plate.png" width="24" height="24" alt=""> 100 Steel Plates |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> 50 Holmium Plates | |

### Site delivery and assembly

Placing the kit creates a **Stargate Construction Site**. Materials can be delivered by hand, by inserter, or by robot. Each slot accepts one material, so the site never takes more than the gate needs.

| With Space Age | Amount | Slots | Without Space Age | Amount | Slots |
| --- | --- | --- | --- | --- | --- |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> Tungsten Plate | 250 | 5 | <img src="../docs/icons/steel-plate.png" width="24" height="24" alt=""> Steel Plate | 500 | 5 |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> Holmium Plate | 300 | 3 | <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> Low Density Structure | 200 | 4 |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> Superconductor | 200 | 1 | <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> Processing Unit | 200 | 2 |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> Supercapacitor | 200 | 2 | <img src="../docs/icons/accumulator.png" width="24" height="24" alt=""> Accumulator | 100 | 2 |
| **Total** | | **11** | **Total** | | **13** |

Once all materials are delivered, the site becomes an **Assembling Stargate**. The finished **Stargate** replaces it after **60 s**.

**Note:** Mining a Construction Site returns the kit and all delivered materials. Once assembly starts, the gate is permanent. It cannot be mined, only destroyed. Destroying a site or a gate refunds nothing.

## Operation and travel

### Activating a gate

1. Select a finished gate to open its window.
2. Under **Destination**, select the gate to connect to.
3. After **Stargate duplex mode** research, select **One-way** or **Two-way** under **Direction**.
4. Press **Activate**.

The gate first charges its capacitors to the full **10 GJ**. This takes about 10 s with enough spare power. The gate then opens in **4.2 s**. An unstable vortex, the **kawoosh**, bursts out of the ring during this time. When the window shows **Active**, characters and vehicles can enter the gate. Trains need a [station gate](#train-station-mode).

If the **Activate** button is disabled, the status text in the window shows the reason. The most common reasons are:

- No destination is selected, or the destination is busy with another connection.
- A sending gate is not connected to an electric network.
- A sending gate is still cooling down after the last connection.
- The **Deactivate if** circuit condition is true.
- A gate has double tracks, but the direction is **One-way**.

If the gate stays at **Charging**, **No spare power**, or **Charging stalled**, the electric network needs more spare power.

To close the connection, press **Deactivate**. In one-way mode, this is only possible at the sending gate. Unused charge stays in the capacitors.

### Opening hazard

With the **Deadly opening burst** map setting on (it is off by default), every opening is dangerous at both gates. The burst covers the gate, except its two back (north) rows, and an area 8 tiles wide and 6 tiles long in front of it (south).
- **Killed:** characters, biters, and other creatures.
- **Destroyed:** vehicles, trains, buildings, construction ghosts, and trees.
- **Spared:** flooring, rails, rail signals, and low objects such as belts, pipes, lamps, and combinators.

![An open Stargate: aqua ripples cross the ring above the concrete approach](docs/stargate-active.gif)

### Gate window

Selecting a finished gate opens its window. It shows what the gate is doing and why the last connection ended.

- **Name:** A new gate gets a name such as *Nauvis gate 1*. Its **ID** is a separate number for circuit control. It stays the same when the gate is renamed and is never reused.
- **Destination:** Chooses the gate to connect to. Each gate keeps its own destination, and several gates can share one. A gate in another connection is marked **Busy**. It can be chosen, but activation is only possible once that connection has closed. In multiplayer, the list shows only gates of the same force.
- **Direction:** In **One-way** mode, only the gate that activates can send. In **Two-way** mode, both gates send, so both need power. If either gate runs out of power, the connection closes.
- **Stored energy:** Shows this gate's charge and, in two-way mode, the partner's. **Keep buffer charged** keeps this gate's capacitors full, so it can open without waiting. This takes a steady **50 MW**.
- **Train station:** Chooses the track layout. See [Train station mode](#train-station-mode).

### Operating time and cooldown

The operating time starts once the wormhole has formed. After shutdown, each sending gate cools down for 10% of the time it was open, up to 60 s. For example, a 5-minute connection gives 30 s of cooldown.

The receiving gate of a one-way connection has no cooldown. It can start a return trip as soon as the last crossing finishes.

### Receiving only

The receiving gate of a one-way connection needs no power. It works even without a connection to an electric network.

- Nothing can enter the receiving gate. Travelers and trains come out on its south side.
- It stays open until the sending gate is deactivated or runs out of power, or the time limit is reached.
- If something is still in transit at that moment, the receiving gate closes 3 s after the last arrival.

### Status lights and control panel

| Status lights | Meaning |
| --- | --- |
| Cyan | Idle or open |
| Yellow | Opening |
| Red | Charging, or open with less power than it needs |
| Dark | Closed without power |

During a connection, the control panel in the bottom left corner of the gate shows the gate's role:

| Control panel | Meaning |
| --- | --- |
| Green | Sending gate of a one-way connection |
| Red | Receiving gate of a one-way connection |
| Amber | Either gate of a two-way connection |

### Circuit network

After **Stargate circuit control** research, red and green wires connect to the gate next to the control panel in the bottom left corner. Every signal below can be changed in the gate window.

- **Set destination by signal:** The destination signal (`G` by default) chooses a gate by ID. For example, `G=3` chooses the gate with ID 3. It does not open the gate. Without a signal, the gate keeps the destination chosen by hand. A new value takes effect once the gate is no longer connected.
- **Activate if** and **Deactivate if:** Each compares a signal with a number. For example, `X>0` activates the gate and `Y>0` closes the connection. Deactivation takes priority. An open connection stays open when `X` disappears. While `X` stays on, the gate reopens after each cooldown.
- **Read stargate signals:** The gate outputs these values:

| Default signal | Value |
| --- | --- |
| `E` | Charge of this gate in MJ. Full capacitors give 10,000. |
| `A` | 1 while the connection is open, otherwise 0. |
| `T` | Seconds since the connection opened. |
| `R` | Seconds remaining, or −1 for unlimited operation. |
| `I` | Incoming travelers and carriages still in transit. A vehicle and its crew count as one. |
| `L` | Seconds since the last crossing in either direction, or since opening if there was none. |
| `D` | Gate ID of the destination, or 0 without one. |
| `P` | Energy cost of sending one character without cargo, in MJ. |
| `W` | Energy cost of sending one empty cargo wagon, in MJ. |
| `M` | Energy cost of each tonne of cargo, in MJ. |

`P`, `W`, and `M` are 0 unless the [travel energy cost](#travel-energy-cost) is turned on.

**Tip:** An open gate stays open without traffic. Set **Deactivate if** to `L>60` to close it after a minute without a crossing.

### Characters, vehicles, and wildlife

Characters and vehicles can move freely through the ring of a closed gate. Only the machinery at its sides blocks them.

Each crossing takes **5.2 s**. Travelers come out facing south and move 6.5 tiles clear of the gate. They must stay out of the ring for 1 s before going back through the same gate.

- **Vehicles:** Cars, tanks, and Spidertrons cross with their crew, cargo, fuel, ammunition, and equipment. They can be driven, driven remotely, or empty.
  - Remote driving ends when the vehicle enters the gate.
  - Spidertrons lose their autopilot queue.
  - A vehicle that cannot exist on the destination surface does not cross.
- **Hostile wildlife:** Biters, spitters, and pentapods that wander into an open gate also cross. Gates near active nests need defenses.

### Freezing on Aquilo

On planets that require heating, such as Aquilo, a finished gate needs **1 MW of heat** from adjacent heat pipes. For comparison, a Rocket Silo needs 300 kW.

A frozen gate cannot charge or send, its stored charge leaks away, and its lights go dark. It can still **receive** travelers and trains through a one-way connection. Construction and assembly continue in the cold.

### Map settings

| Setting | Default | Effect |
| --- | --- | --- |
| **Deadly opening burst** | Off | On the gate and up to 6 tiles in front of it, the opening burst kills characters, biters, and other creatures, and destroys vehicles, trains, buildings, and trees. |
| **Allow two-way travel** | On | Paired gates can send in both directions. |
| **Allow double tracks** | On | Two-way station gates can use separate arrival and departure tracks. |
| **Allow multiple gates per planet** | On | Players can build more than one gate per planet. Turning it off destroys every gate except the oldest on each planet. |
| **Allow unlimited operation** | On | Connections can stay open with no time limit. Otherwise, they close after 38 minutes at most. |
| **Cheat: easy research for gate features** | Off | Every upgrade costs only tier 1 science packs. |
| **Travel energy cost (MJ per tonne)** | 0 | The sending gate spends stored energy on everything it sends. 0 turns the cost off. See [Travel energy cost](#travel-energy-cost). |
| **Travel energy cost rises with distance** | On | Longer space routes cost more. |
| **Wait for enough travel energy** | Off | Travelers and trains wait until the sending gate has enough energy, so a train is never cut. |

Turning off an "Allow" setting hides its research and takes the feature away from existing gates. Completed research works again when the setting is turned back on.

With **Cheat: easy research for gate features** on, each upgrade costs 1,000 × 60 s, or 2,000 × 60 s in tier 3. The setting can be changed at any time without losing research or progress.

The **settings review** window previews how a change would affect the current game. It opens when an update adds new settings, or when an admin changes a setting that affects existing gates. The change then waits until the admin selects **Apply**.

## Power consumption

Each gate has its own **10 GJ capacitor bank**. The bank powers only its own gate and never feeds power back into the grid.

| Gate state | What happens | Network power draw |
| --- | --- | --- |
| **Idle** | Loses 0.5% of its charge per second (50 MW when full). After 200 s, 37% is left. | 0 W, or 50 MW with **Keep buffer charged** |
| **Charging** | Fills from 0 to 10 GJ in about 10 s with enough spare power. | Up to 1.05 GW |
| **Opening** | Spends 8 GJ in 1 s. About 2 GJ remains. | Up to 50 MW |
| **Open, refilling** | Refills the 8 GJ in about 37 s. | Up to 1.25 GW |
| **Open, full** | Stays at 10 GJ. | 1.05 GW |
| **Receiving only** | No activation cost or upkeep. | 0 W, or the same as charging with **Keep buffer charged** |

In two-way mode, these figures apply to each gate.

The bank charges only from spare power, so it does not slow down the factory. Several gates on one grid share the spare power. Leakage rises with the charge, so a weak supply never fills the bank. For example, a steady **10 MW** can only sustain **2 GJ**. A full charge needs more than **50 MW**.

If generation falls short while the gate is open, the bank covers the difference. The connection closes when the bank is empty. The gate must then recharge to the full **10 GJ** before it can open again. Accumulators on the grid also discharge into an open gate.

### Travel energy cost

This is an optional challenge, off by default. The **Travel energy cost** map setting makes the sending gate spend stored energy on every character, vehicle, creature, and carriage, by weight. **100 MJ per tonne** is a good start. At that rate:

| Traveler or carriage | Weight | Cost |
| --- | --- | --- |
| Character without cargo | 0.1 t | 10 MJ |
| Car | 0.7 t | 70 MJ |
| Spidertron | 3 t | 300 MJ |
| Tank | 4 t | 400 MJ |
| Locomotive | 2 t | 200 MJ |
| Empty cargo wagon | 1 t | 100 MJ |
| Cargo wagon with 4,000 iron plates | 5 t | 500 MJ |
| Full fluid wagon | 6 t | 600 MJ |

- **Cargo:** Items weigh the same as in a rocket. Fuel, ammunition, and items in a character's inventory count too. Equipment in a grid and the crew of a vehicle or train are free.
- **Distance:** The cost follows the shortest space route. It is the same for routes up to 15,000 km, such as Nauvis to Vulcanus. Nauvis to Aquilo is 45,000 km and costs three times as much. Mods that move planets can supply the current distance instead.
- **Refilling:** An open gate refills its capacitors at up to 200 MW. At 100 MJ per tonne, this pays for 2 t per second.

The gate does not check the cost before a crossing. If the stored energy runs out:

- The connection closes.
- A character, vehicle, or creature stays at the sending gate.
- A train is cut. The carriage in the ring is destroyed with its cargo. The carriages behind it stop at the gate, and those already through still arrive.

**Tip:** Build a depot before the gate and let each train go by circuit signals. Read the train's contents and compare its cost with the stored energy `E`. A loaded wagon costs `W` plus `M` for each tonne of cargo.

With the **Wait for enough travel energy** map setting on, nothing is lost:

- Travelers stay outside until the gate has enough energy.
- A train waits at the entry signal until the gate has enough energy for the whole train. The train then pays before its first carriage crosses.
- The gate always keeps 1 GJ for its upkeep. A train that costs more than about 9 GJ can never cross, and the gate window says so.

Formulas, decay curves, and sharing charts: [Power bank mechanics](../docs/power.md).

## Train station mode

After **Stargate rail transit** research, the **Train station** selector in the gate window turns a gate into a station gate. It lays tracks through the gate and adds a train stop named after the gate. Trains pass this stop without stopping. Both gates of a pair need a station.

- **Single track:** One central track serves both directions in turn. Two trains waiting nose to nose at paired gates block each other, so two-way traffic needs passing sidings outside the gates.
- **Double track, right-hand or left-hand running:** Separate departure and arrival tracks, 4 tiles apart. Trains can cross in both directions at the same time. This requires **Double track Stargates** research and **Two-way** mode.

The layout can be changed only while the gate is closed and its tracks are empty. Characters, vehicles, and wildlife can still use a station gate.

### Cross-planet train schedules

Trains can only find paths on the planet they are on. For a trip to another planet, the schedule lists the local gate as a stop. The train passes through the open gate and then heads for its next stop on the other planet.

The schedule window lists only stations on the train's current planet, but it keeps stops that were added on another planet. A route between two planets is therefore set up in two steps:

1. On the first planet, add the local stations, then the gate leading to the second planet.
2. Send the train through the gate. On the second planet, add the stations there, then the gate leading back.

For example, an iron plate train uses a two-way connection between **Nauvis Gate** and **Vulcanus Gate**:

| Stop | Planet | Action |
| --- | --- | --- |
| Iron Plate Pickup | Nauvis | Load iron plates. |
| Nauvis Gate | Nauvis | Pass through to Vulcanus. |
| Iron Plate Drop | Vulcanus | Unload iron plates. |
| Vulcanus Gate | Vulcanus | Pass through to Nauvis. |

A train goes wherever the gate is connected when it enters. If **Nauvis Gate** is open to Gleba instead, the train looks for **Iron Plate Drop** there and reports "No path" if there is none.

### Signaling and transit rules

- **Entry signal:** Each station gate has a built-in rail signal. It turns green when the gate is open and the arrival track at the partner gate is clear. Automatic trains wait at a red signal. No other signals are needed near the gate.
- **Manual trains:** Manually driven trains ignore the signal, but a closed gate stops them before the ring. On a single track, the gate also stops them while another train is arriving. The arriving train can still hit a train that waits in its path.
- **Crossing:** Trains enter at full speed, one carriage at a time. They keep their cargo, fuel, equipment, drivers, train group, and schedule. An automatic train heads for its next stop as soon as its first carriage is out.
- **Long trains:** A train can be longer than the track between two gates and pass through several gates at once.
- **Blocked exits:** If an arriving train stops before its last carriage is out, the gate pushes it forward. If the train cannot move, the carriages still crossing are destroyed with their cargo.
- **Shutdown:** A train that has started to cross finishes its crossing. If the sending gate runs out of energy instead, the carriage halfway through the ring is destroyed. The carriages behind it stop at the gate, and those already through still arrive.
- **Gate destruction:** If the sending gate is destroyed, carriages in transit still arrive. If the receiving gate is destroyed, they are lost with their cargo. Their drivers land together at a random place on a planet they have visited.

**Tip:** On the arrival side, place the first rail signal, junction, or station at least the length of your longest train past the gate.

The video below shows an arrival with too little free track. The wagons still in the gate when the train stops are destroyed.

https://github.com/user-attachments/assets/327e9706-8cbd-4cf7-bd67-c6efa6742ae1

## Logistic train networks

Station gates work with LTN and Cybersyn 2 automatically. Deliveries need a route in both directions. This can be one two-way connection, or two one-way connections between separate pairs of gates.

### Shared routing rules

- **Routes through several gates:** Trains can cross several planets on the way, such as Nauvis ↔ Fulgora ↔ Aquilo.
- **Route choice:** Trains take the route with the **fewest gates**. Among equal routes, Factorio's train pathfinder chooses the cheapest track. Routes without a usable track are skipped.
- **Closed gates:** Routes also use gates that are closed or have no power. The train waits at the red entry signal until the gate opens.
- ⚠️ **Destination changes:** Changing a gate's destination, manually or by a circuit signal, does not reroute trains already on their way. A train that ends up on the wrong planet can stop on the arrival track with "No path" and block the trains behind it.
- **Unique names:** A station gate that shares its name with another train stop on its planet is left out of automatic routes.

### LTN – Logistic Train Network

With [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork) (2.7.1 or newer) installed:

- Gates serve all LTN networks. Network IDs on depots, providers, and requesters work as usual.
- For a depot on one planet to send empty trains to a provider on another, enable LTN's **Advanced cross-surface delivery** map setting.

### Cybersyn 2

With [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) (0.6.1 or newer) installed:

- Connected planets share one Cybersyn 2 topology, and network masks work as usual. Train groups and stations that use gates must not have a custom topology signal.
- The original Project Cybersyn is not supported.

## Compatibility and technical details

- **Dependencies:** `base >= 2.1.0`. Optional: `space-age >= 2.1.0`, `LogisticTrainNetwork >= 2.7.1`, and `cybersyn2 >= 0.6.1`.
- **Other mods:** Overhaul mods can replace the construction materials, kit recipe, and research costs. Site deliveries are rounded up to whole stacks. Mods can also change the weights and the [travel energy cost](docs/travel-cost.md).
- **Saves from 0.1:** Gate pairings, station tracks, and circuit conditions are kept, together with the research the gates already use.
- **Technical references:**
  - [Architecture](docs/architecture.md): entities, layers, collision, power, and [sounds](docs/architecture.md#gate-sounds).
  - [Kawoosh animation](docs/kawoosh.md): how the opening is designed and rendered.
  - [Portal transit](docs/portal-transit.md): how travelers cross, and emergency landings.
  - [Railway mechanics](docs/railway.md): how trains cross, and a comparison with RiftRail and the Space Exploration space elevator.
  - [Logistic train integration](docs/logistic-trains.md): routing, LTN, and Cybersyn 2.
  - [Power bank mechanics](../docs/power.md): the shared capacitor model.
  - [Remaining plan](PLAN.md): proposals that are not implemented yet.
- **Asset attribution:** Scripts in this repository generate the construction stages, ring and track sprites, remnants, map markers, GUI track diagrams, icons, and gate sounds. The crossing sounds use two CC0 recordings from Freesound: [Underwater Movement](https://freesound.org/people/Tim_Verberne/sounds/484187/) by Tim_Verberne and [Underwater Submerge Transition](https://freesound.org/people/KolbyRFX/sounds/852167/) by KolbyRFX. The electric arcs use the Tesla turret beam graphics from Space Age, or the Destroyer's electric beam from the base game without it. Each bolt plays the base game's accumulator window closing sound.
