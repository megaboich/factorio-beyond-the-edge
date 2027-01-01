# Beyond the Edge: Stargate

**Beyond the Edge: Stargate** is a standalone mod for **Factorio**, with or without the **Space Age** expansion. It adds Stargates that players build on their planets. Activating a gate opens a wormhole to its paired gate. Characters, vehicles, wildlife, and trains (manual or automated) cross it instantly. Travel is one-way, from the sending gate to the receiving gate, until two-way travel is researched. Without Space Age, gates connect places on Nauvis and surfaces added by other mods.

The mod adds:
- **Stargates**: permanent buildings that open wormholes to each other. A <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** and bulk materials are needed to build one.
- **Train stations** inside gates, which send whole trains to another planet. They also work with the LTN and Cybersyn 2 train logistics mods.
- **Circuit control** to choose destinations, activate gates, and read their status.
- A **technology tree with three tiers** that unlocks gates, longer connections, two-way travel, and the features above.

<table>
  <tr><th width="50%">Opening burst, circuits, and trains (version 0.2.0)</th>
  <th width="50%">Building a gate, Spidertron, and LTN (old demo)</th>
  </tr>
  <tr><td align="center"><a href="https://www.youtube.com/watch?v=Tc-ihxS6nJE"><img src="../media-posts/stargate/video/video2/thumbnail-small.jpg" alt="Watch the Stargate 0.2.0 video on YouTube"></a></td>
  <td align="center"><a href="https://www.youtube.com/watch?v=GeVcboYy4k0"><img src="../media-posts/stargate/video/video1/thumbnail-small.jpg" alt="Watch the first Stargate demo on YouTube"></a></td>
  </tr>
</table>

## How it works

1. Mine **10,000 scrap** on Fulgora, or **10,000 stone** without Space Age. This completes the **Ancient Stargate artifacts** technology, which unlocks further Stargate research.
2. Research **Stargate artifact decryption** and craft a **Stargate Construction Kit**.
3. Place the kit on a planet to create a **Construction Site**, then deliver the bulk materials to it. The gate assembles itself in 60 s.
4. Build a second gate on another planet in the same way, because a gate needs another gate to connect to. Players can build only one gate per planet until **Multiple gates per surface** is researched.
5. In the gate window, select the other gate under **Destination**, then select **Activate**. Keep both gates and the area in front of them clear, because the [opening burst](#deadly-opening-burst) is deadly. The sending gate first charges its capacitors to the full **10 GJ** from spare network power, at up to **1 GW**. While the connection is open, it needs another **1 GW**. The receiving gate needs no power.
6. Walk or drive into the open gate. The connection stays open for up to 5 minutes. To return, wait until it closes, either by deactivation at the sending gate or at the time limit. Then activate the other gate.
7. After **Stargate rail transit** research, a gate can become a train station that sends whole trains to its partner.

## Technologies

![Stargate technology tree with the effect, cost, and science packs of each technology](docs/technology-tree.svg)

## Construction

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

Materials can be delivered to the **Stargate Construction Site** by hand, by inserter, or by robot. Each slot accepts one material, so the site never takes more than the gate needs.

| With Space Age | Amount | Slots | Without Space Age | Amount | Slots |
| --- | --- | --- | --- | --- | --- |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> Tungsten Plate | 250 | 5 | <img src="../docs/icons/steel-plate.png" width="24" height="24" alt=""> Steel Plate | 500 | 5 |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> Holmium Plate | 300 | 3 | <img src="../docs/icons/low-density-structure.png" width="24" height="24" alt=""> Low Density Structure | 200 | 4 |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> Superconductor | 200 | 1 | <img src="../docs/icons/processing-unit.png" width="24" height="24" alt=""> Processing Unit | 200 | 2 |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> Supercapacitor | 200 | 2 | <img src="../docs/icons/accumulator.png" width="24" height="24" alt=""> Accumulator | 100 | 2 |
| **Total** | | **11** | **Total** | | **13** |

Assembly starts once all materials are delivered.

**Note:** Mining a Construction Site returns the kit and all delivered materials. Once assembly starts, the gate is permanent. It cannot be mined, only destroyed. Destroying a site or a gate refunds nothing.

## Operation and travel

### Gate window

Selecting a finished gate opens its window. The top shows what the gate is doing, or why it cannot activate. A timer counts down to the next change: a full charge, the opening, the shutdown, or the end of the cooldown. During a connection it also shows the other gate and what is in transit. Otherwise it shows why the last connection ended.

![The gate window: the status at the top, operation, stored energy, and train station on the left, and the circuit network on the right](docs/gate-window.webp)

**Direction**, **Train station**, and **Circuit connection** appear only after their research, and **Circuit connection** only while a wire is connected. They have their own sections: [One-way and two-way connections](#one-way-and-two-way-connections), [Train station mode](#train-station-mode), and [Circuit network](#circuit-network).

- **Name:** A new gate gets a name such as *Nauvis gate 1*. Its **ID** is a separate number for circuit control. It stays the same when the gate is renamed and is never reused.
- **Destination:** Chooses the gate to connect to. Each gate keeps its own destination, and several gates can share one. A gate marked **Busy** is in another connection. It can be chosen before that connection closes. In multiplayer with several forces, the list also shows the gates of the other forces. See [Multiplayer with several forces](#multiplayer-with-several-forces).
- **Stored energy:** Shows this gate's charge and, in two-way mode, the partner's. **Keep buffer charged** keeps this gate's capacitors full, so it can open without waiting. With the [travel energy cost](#travel-energy-cost) on, it also shows the cost per tonne to the destination.

### Activating a gate

After **Activate** is pressed, the gate charges its capacitors, which takes about 10 s with enough spare power, and then opens in **4.2 s**. An unstable vortex, the **kawoosh**, bursts out of the ring during this time. It kills and destroys what is in its path unless the [Deadly opening burst](#deadly-opening-burst) map setting is off. When the window shows **Active**, characters and vehicles can enter the gate. Trains need a [station gate](#train-station-mode).

![An open Stargate: aqua ripples cross the ring above the concrete approach](docs/stargate-active.gif)

If the **Activate** button is disabled, the status text in the window shows the reason. The most common reasons are:

- No destination is selected, or the destination is busy with another connection.
- A sending gate is not connected to an electric network.
- A sending gate is still cooling down after the last connection.
- The **Deactivate if** circuit condition is true.
- A gate has double tracks, but the direction is **One-way**.

If the gate stays at **Charging**, **No spare power**, or **Charging stalled**, the electric network needs more spare power.

### Multiplayer with several forces

⚠️ **Experimental:** This has not been tested in a game with several players. Please report problems on [GitHub Issues](https://github.com/megaboich/factorio-beyond-the-edge/issues).

In multiplayer, players can belong to different forces. A gate can connect to any finished gate, including gates of hostile forces. The **Destination** list shows the owner after the name of each such gate. A hostile owner is shown in red, and the window shows a warning when the gate is selected. The gate can still be activated.

When the wormhole starts to form, the force that owns the other gate gets a chat message with the location of its gate. In two-way mode, that force can also come through.

When a gate is destroyed, its owner gets a chat message with the location, also in single player. In multiplayer, every force that was connected to it or had selected it as a destination gets the same message.

Travelers and trains cannot be attacked while they are in transit, even when hostile forces cross at the same time.

### One-way and two-way connections

Connections are one-way until **Stargate duplex mode** is researched.

| | One-way | Two-way |
| --- | --- | --- |
| Can send | Only the gate that activates | Both gates |
| Needs power | Only the sending gate | Both gates |
| Can be closed with **Deactivate** | At the sending gate | At either gate |
| Cools down afterward | Only the sending gate | Both gates |

Travelers and trains always come out on the south side of a gate. Nothing can enter the receiving gate of a one-way connection. It does not even need a connection to an electric network.

### Closing and cooldown

A connection closes when a player or a circuit condition deactivates it, when it reaches the operating time, or when a gate that needs energy runs out of it. The operating time starts once the wormhole has formed. Unused charge stays in the capacitors. When a gate runs out of energy, players get a chat message with its location. In multiplayer, the forces that own the two gates get it.

The cooldown lasts 10% of the time the gate was open, up to 60 s. For example, a 5-minute connection gives 30 s of cooldown. The receiving gate of a one-way connection has none, so it can start a return trip as soon as the last crossing finishes.

### Laws of crossing

1. **What goes in comes out.** Everything that has passed through the ring arrives at the other gate, even if the sending gate has closed or been destroyed since. Only the laws below make exceptions.
2. **A gate that closes lets trains finish.** Trains that have started to cross go through. Nothing else can enter. In a one-way connection, the receiving gate closes 3 s after the last arrival.
3. **A gate that runs out of energy does not wait.** Both gates close at once, and everything in transit is lost. Characters, creatures, vehicles, and carriages still come out of the closed gate, but die or are destroyed at that moment. A train that is going in is [cut in two](#signaling-and-transit-rules). This also applies while the gate lets a train finish. In two-way mode, it affects both directions.
4. **Without room, a train crashes.** The gate pushes an arriving train forward if it stops too early. If the train cannot move, the carriage at the exit is destroyed, with every carriage behind it. The cause does not matter: another train, the end of the track, or a next gate that is closed or busy.
5. **Arriving trains run over what is in their way.** This includes characters, creatures, and vehicles on either side of the ring. Tanks and the largest biters can survive this and wreck carriages.
6. **Without tracks, a train is destroyed.** If the other gate has no tracks, every carriage is destroyed on arrival. The [entry signal](#signaling-and-transit-rules) does not stop trains driven by hand, or trains still coming out of another gate.
7. **If the receiving gate is destroyed, trains in transit are lost.** Their drivers land together at a random place on a planet they have visited.
8. **Every opening clears wrecks** from the gate and the area in front of it. Wrecks that the opening burst makes stay until the next opening.

Destroyed carriages lose their cargo. Their drivers survive, except under law 3.

### Characters, vehicles, and wildlife

Characters and vehicles can move freely through the ring of a closed gate. Only the machinery at its sides blocks them.

Each crossing takes **3.4 s**. A traveler who enters on their left also comes out on their left. If the gate is also a train station, beware of trains: there are no safeguards, and the next train through can hit a traveler.

- **Vehicles:** Cars, tanks, and Spidertrons cross with their crew, cargo, fuel, ammunition, and equipment. They can be driven, driven remotely, or empty.
  - Remote driving ends when the vehicle enters the gate.
  - Spidertrons lose their autopilot queue.
  - A vehicle that cannot exist on the destination surface does not cross.
- **Hostile wildlife:** Biters, spitters, and pentapods that wander into an open gate also cross. Gates near active nests need defenses.

### Status lights and control panel

| Status lights | Meaning |
| --- | --- |
| Cyan | Idle or open |
| Yellow | Opening |
| Red | Charging, or open with less power than it needs |
| Dark | Closed without power |

The control panel in the bottom left corner of the gate has three lights:

| Control panel | Light | Meaning |
| --- | --- | --- |
| **Large screen** | Green | Sending gate of a one-way connection |
| | Red | Receiving gate of a one-way connection |
| | Cyan | Either gate of a two-way connection |
| | Dark | No connection |
| **Small screen** | Blinking orange | Travelers or trains are on their way to this gate |
| | Dark | Nothing is on its way |
| **Bar** | Red to green | Charge of the capacitor bank. The bar gets longer as the bank charges, and is full and green when the bank is full. |
| | Dark | The bank is empty |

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

If generation falls short while the gate is open, the bank covers the difference. The connection closes when the bank is empty. Accumulators on the grid also discharge into an open gate.

Formulas, decay curves, and sharing charts: [Power bank mechanics](../docs/power.md).

### Travel energy cost

With the **Hardcore: travel energy cost** [map setting](#map-settings) on, the sending gate spends stored energy on everything it sends: **100 MJ per tonne**.

| Traveler or carriage | Counts as | Cost |
| --- | --- | --- |
| Character, with any inventory | 0.5 t | 50 MJ |
| Car, with any cargo and passengers | 1 t | 100 MJ |
| Tank or Spidertron, with any cargo and passengers | 2 t | 200 MJ |
| Biter or other creature with up to 100 health | 0.5 t | 50 MJ |
| Any other creature | 1 t | 100 MJ |
| Locomotive | 2 t | 200 MJ |
| Empty wagon | 1 t | 100 MJ |
| Cargo wagon with 4,000 iron plates | 5 t | 500 MJ |
| Full fluid wagon | 6 t | 600 MJ |

- **Cargo:** Only cargo in wagons adds weight. Items weigh the same as in a rocket. 10,000 units of fluid weigh 1 t.
- **Creatures:** Those with up to 100 health are small and medium biters and spitters, and small wrigglers.
- **Distance:** The cost follows the shortest space route. It is the same up to 15,000 km, such as from Nauvis to Vulcanus. Longer routes cost more in proportion: Nauvis to Aquilo is 45,000 km and costs three times as much.
- **Who pays:** Each gate pays for what it sends. Arrivals are free. In a two-way connection, both gates pay for their own side.
- **Trains:** The gate checks an automatic train once, when it approaches the [entry signal](#signaling-and-transit-rules). Without enough energy for the whole train, the train waits at the signal.
- **Moving planets:** With mods that move planets, the cost changes with the distance. While a train waits, the gate works out its cost again every second. All carriages pay the rate from the moment the train starts to cross.
- **Too heavy trains:** A train that costs more than the 10 GJ a gate can store never gets a green signal. It blocks the trains behind it and in other lanes until it is unloaded or removed.
- **No check:** Characters, vehicles, creatures, trains driven by hand, and trains still coming out of another gate go straight in.
- **Payment:** Every traveler and carriage pays when it goes through the ring.

⚠️ **Out of energy:** A traveler or carriage that the gate cannot pay for is destroyed in the ring, with everyone inside. The gate has then run out of energy, and [law 3](#laws-of-crossing) applies. The green signal is no guarantee: a Spidertron or a pack of biters that goes in with a train can use up the energy the train needs, and so can a power shortage.

For example, a locomotive with four wagons of iron plates costs 2.2 GJ to a nearby planet. A gate has about 2 GJ left after opening and refills at 200 MW, so the train waits a moment.

### Freezing on Aquilo

On planets that require heating, such as Aquilo, a finished gate needs **1 MW of heat** from adjacent heat pipes. For comparison, a Rocket Silo needs 300 kW.

A frozen gate cannot charge or send, its stored charge leaks away, and its lights go dark. It can still **receive** travelers and trains through a one-way connection. A gate that freezes while it sends closes as if it had run out of energy ([law 3](#laws-of-crossing)). Construction and assembly continue in the cold.

## Train station mode

After **Stargate rail transit** research, the **Train station** selector in the gate window turns a gate into a station gate. It lays tracks through the gate and adds a train stop named after the gate. Trains pass this stop without stopping.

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

The [laws of crossing](#laws-of-crossing) say when trains are cut, crash, or are lost.

- **Entry signal:** Each station gate has a built-in rail signal. It turns green when the gate is open and the arrival track at the partner gate is clear. It stays red if the partner gate has no tracks. Automatic trains wait at a red signal. With **Deadly opening burst** on, add a [chain signal](#deadly-opening-burst) so that they wait further back. With the [travel energy cost](#travel-energy-cost) on, the signal turns red when a train approaches that the gate has not enough energy for. The train then stops at the signal, or at a chain signal before it, such as in a stacker. The signal turns green again once there is enough energy.
- **Manual trains:** Manually driven trains ignore the signal, but a closed gate stops them before the ring. On a single track, the gate also stops them while another train is arriving. The arriving train can still hit a train that waits in its path.
- **Crossing:** Trains enter at full speed, one carriage at a time. They keep their cargo, fuel, equipment, drivers, train group, and schedule. An automatic train heads for its next stop as soon as its first carriage is out.
- **Long trains:** A train can be longer than the track between two gates and pass through several gates at once.
- **Cut trains:** When a gate runs out of energy, the carriage in its ring is destroyed and leaves a wreck at both gates. The carriages in transit are destroyed as they come out. The rear half stops at the sending gate. The front half, which is what has already come out, stops just past the receiving gate. Both halves keep their schedule and train group, but stay in manual mode until a player switches them back to automatic. An LTN or Cybersyn 2 delivery of the train fails.
- **Messages:** When a train is destroyed on arrival, players get a chat message with the location. When a train is cut in two, they get one with the locations of both halves. If the receiving gate is destroyed, they get a message with the landing place. In multiplayer, these messages go to the force that owns the train. The first one also goes to the force that owns the receiving gate, and the second one to the forces that own the two gates.

**Tip:** On the arrival side, place the first rail signal, junction, or station at least the length of your longest train past the gate.

The video below shows an arrival with too little free track. The wagons still in the gate when the train stops are destroyed.

https://github.com/user-attachments/assets/327e9706-8cbd-4cf7-bd67-c6efa6742ae1

## Logistic train networks

Station gates work with LTN and Cybersyn 2 automatically. Deliveries need a route in both directions. This can be one two-way connection, or two one-way connections between separate pairs of gates.

### Shared routing rules

- **Routes through several gates:** Trains can cross several planets on the way, such as Nauvis ↔ Fulgora ↔ Aquilo.
- **Route choice:** Trains take the route with the **fewest gates**. Among equal routes, Factorio's train pathfinder chooses the cheapest track. Routes without a usable track are skipped.
- **Closed gates:** Routes also use gates that are closed or have no power. Trains wait in front of them until they open.
- ⚠️ **Destination changes:** Changing a gate's destination, manually or by a circuit signal, does not reroute trains already on their way. A train that ends up on the wrong planet can stop on the arrival track with "No path" and block the trains behind it.
- **Unique names:** A station gate that shares its name with another train stop on its planet is left out of automatic routes.

### LTN – Logistic Train Network

With [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork) installed:

- Gates serve all LTN networks. Network IDs on depots, providers, and requesters work as usual.
- For a depot on one planet to send empty trains to a provider on another, enable LTN's **Advanced cross-surface delivery** map setting.

### Cybersyn 2

With [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) installed:

- Connected planets share one Cybersyn 2 topology, and network masks work as usual. Train groups and stations that use gates must not have a custom topology signal.
- The original Project Cybersyn is not supported.

## Circuit network

After **Stargate circuit control** research, red and green wires connect to the gate next to the control panel in the bottom left corner. Every signal below can be changed in the gate window. Without a wire, the window shows **Circuit not connected**. Its **Circuit connection** panel appears once a wire is connected. The numbers in its title are the IDs of the connected networks, with their signals in the tooltip.

The **Input** and **Output** sections of the window each have an **R** and a **G** checkbox for the red and the green wire, as in other buildings. The gate reads its destination and conditions only from the selected input colors, and sends its values only on the selected output colors. All colors are selected at first. With both wires connected, conditions count the gate's own values twice, as in other buildings. To count them once, select only one color under **Output**.

- **Set destination by signal:** The destination signal (`G` by default) chooses a gate by ID. For example, `G=3` chooses the gate with ID 3. It does not open the gate. If the value is 0 or not the ID of another gate, the destination is **None**. A new value takes effect once the gate is no longer connected.
- **Activate if** and **Deactivate if:** Each compares a signal with a second signal or a constant. The row turns green while the condition is true. For example, `X>0` activates the gate and `Y>0` closes the connection. Deactivation takes priority. An open connection stays open when `X` disappears. While `X` stays on, the gate reopens after each cooldown.
- **Read stargate signals:** The gate outputs these values:

| Default signal | Value |
| --- | --- |
| `E` | Charge of this gate in MJ. Full capacitors give 10,000. |
| `A` | Seconds since the connection opened, starting at 1, or 0 while it is closed. `A>0` means that the gate is open. |
| `D` | ID of the gate this one sends to, from activation until the connection closes, otherwise 0. It keeps its value when `G` changes. |
| `I` | Incoming travelers and carriages still in transit. A vehicle and its crew count as one. |
| `L` | Seconds since the last crossing in either direction, or since opening if there was none. |
| `C` | Seconds until the cooldown of this gate ends, or 0 when it is over. |
| `M` | [Travel energy cost](#travel-energy-cost) of one tonne to the destination in MJ, also before activation. It is 0 while the map setting is off. |

The <img src="docs/active-stargate-signal.png" width="24" height="24" alt=""> **Active Stargate** signal is an icon for circuits, map markers, station names, and chat. No gate uses it by default. Gate messages in chat show it before each gate's name.

**Tip:** Gates on the same wire add up their values, also through radars. To connect several gates to one network, use it only as **Input**, for example on red, and select only **G** under **Output** for the gate's own values.

**Tip:** An open gate stays open without traffic. Set **Deactivate if** to `L>60` to close it after a minute without a crossing. The gate reads its own values too, if their color is also selected under **Input**. With both wires connected, select only one color under **Output**, or the gate closes after 30 seconds.

## Map settings

| Setting | Default | Effect |
| --- | --- | --- |
| **Deadly opening burst** | On, or off in saves from 0.1 | Every opening burst kills and destroys what it touches on the gate or in front of it. Arcs hurt creatures next to the ring of a charging gate. See [below](#deadly-opening-burst). |
| **Allow two-way travel** | On | Paired gates can send in both directions. |
| **Allow double tracks** | On | Two-way station gates can use separate arrival and departure tracks. |
| **Allow multiple gates per planet** | On | Players can build more than one gate per planet. Turning it off destroys every gate except the oldest on each planet. |
| **Allow unlimited operation** | On | Connections can stay open with no time limit. Otherwise, they close after 38 minutes at most. |
| **Cheat: easy research for gate features** | Off | Every upgrade costs only tier 1 science packs: 1,000 × 60 s, or 2,000 × 60 s in tier 3. Turning it on or off keeps all research and progress. |
| **Hardcore: travel energy cost** | Off | The sending gate spends stored energy on everything it sends, by weight and distance. See [Travel energy cost](#travel-energy-cost). |

Turning off an "Allow" setting hides its research and takes the feature away from existing gates. Completed research works again when the setting is turned back on.

The **settings review** window previews how a change would affect the current game. It opens when an update adds new settings, or when an admin makes a change that conflicts with existing gates. The change then waits until the admin selects **Apply**.

### Deadly opening burst

With this setting on, activating a gate is dangerous:

- **Charging:** Electric arcs hurt characters and creatures within 2 tiles of the ring.
- **Opening:** From the start of the burst until the gate is open, everything that enters the ring is killed or destroyed.
- **Opening burst:** The burst destroys everything it touches. A vehicle is destroyed even if only its front is in the way.

The burst is dangerous at both gates. Keep both gates and the area in front of them clear while the wormhole forms. The burst fills the ring and shoots out to the south, up to 4 tiles past the front of the gate. It is about as wide as a double track. What stands beside it survives, even on the gate.

- **Killed:** characters, biters, and other creatures.
- **Destroyed:** vehicles, trains, buildings, construction ghosts, and trees.
- **Spared:** flooring, rails, rail signals, and low objects such as belts, pipes, lamps, and combinators.

**Waiting trains:** The front of an automatic train that waits at the [entry signal](#signaling-and-transit-rules) is in reach of the burst, so its locomotive is destroyed. To protect it, place a rail chain signal on the track to the gate, at least 4 tiles in front of the building. Trains then wait there until the gate is open. If arriving trains use the same track, place the chain signal on the branch for departing trains, before the tracks join.

## Compatibility and technical details

- **Dependencies:** `base >= 2.1.0`. Optional: `space-age >= 2.1.0`, `LogisticTrainNetwork >= 2.7.1`, and `cybersyn2 >= 0.6.1`.
- **Other mods:** Overhaul mods can replace the construction materials, kit recipe, and research costs. Site deliveries are rounded up to whole stacks. Mods can also change the weights and distances of the travel energy cost, and follow gates, connections, and crossings with events ([interface for other mods](docs/mod-interface.md)).
- **Winter is Coming:** Gates work with [Winter is Coming](https://mods.factorio.com/mod/winter-is-coming) in every season. With its default settings, gates on Nauvis need no heat, not even in winter. If its settings make winter freeze all buildings, gates freeze too and need [heat](#freezing-on-aquilo). If a gate on Nauvis stopped working with an earlier version of Stargate, it works again after the update, but it needs a new destination and its tracks have to be set again.
- **Multiplayer:** Experimental. The mod is tested with one player and with characters of several forces, but not with several connected players.
- **Saves from 0.1:** Gate pairings, station tracks, and circuit conditions are kept, together with the research the gates already use.
- **Technical references:**
  - [Architecture](docs/architecture.md): entities, layers, collision, power, and [sounds](docs/architecture.md#gate-sounds).
  - [Kawoosh animation](docs/kawoosh.md): how the opening is designed and rendered.
  - [Portal transit](docs/portal-transit.md): how travelers cross, and emergency landings.
  - [Railway mechanics](docs/railway.md): how trains cross, and a comparison with RiftRail and the Space Exploration space elevator.
  - [Logistic train integration](docs/logistic-trains.md): routing, LTN, and Cybersyn 2.
  - [Travel energy cost](docs/travel-cost.md): how costs are paid.
  - [Interface for other mods](docs/mod-interface.md): remote functions and events.
  - [Power bank mechanics](../docs/power.md): the shared capacitor model.
  - [Remaining plan](PLAN.md): proposals that are not implemented yet.
- **Asset attribution:** Scripts in this repository generate the construction stages, ring and track sprites, remnants, map markers, GUI track diagrams, icons, and gate sounds. The crossing sounds use two CC0 recordings from Freesound: [Underwater Movement](https://freesound.org/people/Tim_Verberne/sounds/484187/) by Tim_Verberne and [Underwater Submerge Transition](https://freesound.org/people/KolbyRFX/sounds/852167/) by KolbyRFX. The electric arcs use the Tesla turret beam graphics from Space Age, or the Destroyer's electric beam from the base game without it. Each bolt plays the base game's accumulator window closing sound.
