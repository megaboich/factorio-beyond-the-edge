# Beyond the Edge: Stargate

**Beyond the Edge: Stargate** is a standalone mod for **Factorio: Space Age** that adds player-built interplanetary portals and cross-surface rail stations. Progression spans three technologies (**Experimental Gates**, **Controllable Stargate Jumps**, and **Stargate Rail Transit**), a rocket-portable <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit**, a **Stargate Construction Site** supplied with bulk materials on the ground, and the permanent **Stargate** itself. Characters, vehicles, wildlife, and manual or automated trains travel between paired gates across any planetary surfaces.

## Overview and structure

A Stargate is a heavy portal installation built on a recessed concrete basin. An upright segmented steel and tungsten ring stands two tiles south of the platform center between twin support towers housing cooling fans, hydraulics, and status lamps. Superconducting capacitor racks line the east and west walls alongside cryogenic plumbing, leaving a wide central apron and portal opening clear for foot, vehicle, and dual-lane rail traffic.

All three build stages (**Construction Site**, **Assembling Stargate**, and **Finished Stargate**) snap to the same 2×2 grid as railway tracks. Across the 14-tile width, the layout provides 4 tiles of side platform, a 2-tile rail lane, a 2-tile center median, a second 2-tile rail lane, and 4 tiles of side platform—allowing incoming and outgoing rails to connect flush against the south edge of the building.

| Property | <img src="../docs/icons/bte-stargate-construction-kit.png" width="48" height="48" alt=""><br>Construction Site | Assembling Stargate | Finished Stargate |
| --- | --- | --- | --- |
| **Dimensions** | 14×14 (2×2 rail grid) | 14×14 (2×2 rail grid) | 14×14 (2×2 rail grid) |
| **Health** | 3,000 | 5,000 | 20,000 |
| **Resistances** | 100% impact, 80% fire, 50% acid | 100% impact, 80% fire, 50% acid | 100% impact, 80% fire, 50% acid |
| **Placement** | Planetary surfaces (gravity ≥ 0.1 m/s²) | Automatic (60 s assembly) | Permanent (not minable or blueprintable) |
| **Aquilo heating** | Accepts materials while cold | Continues assembly while cold | Requires 1 MW from adjacent heat pipes |
| **Power bank** | None | None | 10 GJ capacitor (1 GW active upkeep) |
| **Minable** | Refunds kit and all delivered items | No | No |

## Technologies

**Experimental Gates** requires <img src="../docs/icons/technology/quantum-processor.png" width="24" height="24" alt=""> Quantum Processor, <img src="../docs/icons/technology/fusion-reactor.png" width="24" height="24" alt=""> Fusion Reactor, and all four Tier 3 Module technologies (Speed, Productivity, Efficiency, and Quality Module 3). All three Stargate technologies consume 10 science packs—every pack except Military and Promethium (<img src="../docs/icons/automation-science-pack.png" width="24" height="24" alt=""> Automation, <img src="../docs/icons/logistic-science-pack.png" width="24" height="24" alt=""> Logistic, <img src="../docs/icons/chemical-science-pack.png" width="24" height="24" alt=""> Chemical, <img src="../docs/icons/production-science-pack.png" width="24" height="24" alt=""> Production, <img src="../docs/icons/utility-science-pack.png" width="24" height="24" alt=""> Utility, <img src="../docs/icons/space-science-pack.png" width="24" height="24" alt=""> Space, <img src="../docs/icons/metallurgic-science-pack.png" width="24" height="24" alt=""> Metallurgic, <img src="../docs/icons/agricultural-science-pack.png" width="24" height="24" alt=""> Agricultural, <img src="../docs/icons/electromagnetic-science-pack.png" width="24" height="24" alt=""> Electromagnetic, and <img src="../docs/icons/cryogenic-science-pack.png" width="24" height="24" alt=""> Cryogenic)—so gates can be built before travelling to the Solar System Edge.

| Technology | Cost | Unlocks |
| --- | --- | --- |
| <img src="../docs/icons/technology/bte-stargate-experimental-gates.png" width="48" height="48" alt=""><br>**Experimental Gates** | 1,000 × 60 s | Unlocks the <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** recipe. Newly built gates open to uncontrolled random destinations until pairing is researched. |
| <img src="../docs/icons/technology/bte-stargate-controlled-jumps.png" width="48" height="48" alt=""><br>**Controllable Stargate Jumps** | 2,000 × 60 s | Unlocks **Paired gate** selection so two Stargates of the same force can link reciprocally across any planetary surfaces. Remains locked in the technology tree until a player character completes at least one jump through an unpaired gate (on foot or in a vehicle). |
| <img src="../docs/icons/technology/bte-stargate-rail-transit.png" width="48" height="48" alt=""><br>**Stargate Rail Transit** | 5,000 × 60 s | Unlocks **Train station** mode (**Single track** or **Double track**) so trains pass directly between paired gates. |

## Construction

Gate construction is split into a compact rocket-portable kit containing precision electronics and a ground-side bulk material delivery, allowing the core components to ship in a single rocket while heavy structural plates are supplied locally.

### Stargate Construction Kit

Crafting one <img src="../docs/icons/bte-stargate-construction-kit.png" width="24" height="24" alt=""> **Stargate Construction Kit** takes **60 s** (1 per stack, **1,000 kg** / 1 cargo rocket load):

- <img src="../docs/icons/quantum-processor.png" width="24" height="24" alt=""> 16 Quantum Processors
- <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> 10 Supercapacitors
- <img src="../docs/icons/quality-module-3.png" width="24" height="24" alt=""> 8 Quality Module 3
- <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> 50 Tungsten Plates
- <img src="../docs/icons/refined-concrete.png" width="24" height="24" alt=""> 100 Refined Concrete
- <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> 50 Superconductors
- <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> 50 Holmium Plates

### Site delivery and assembly

Placing the kit establishes a **Stargate Construction Site** on any planetary surface (gravity ≥ 0.1 m/s²; gates cannot be built on space platforms). The site behaves as an unpowered **11-slot** container pre-filtered to exact stack multiples of four materials, accepting deliveries by hand, inserter, or robot without ever overfilling:

| Material | Required amount | Filtered slots |
| --- | --- | --- |
| <img src="../docs/icons/tungsten-plate.png" width="24" height="24" alt=""> Tungsten Plate | 250 | 5 |
| <img src="../docs/icons/holmium-plate.png" width="24" height="24" alt=""> Holmium Plate | 300 | 3 |
| <img src="../docs/icons/superconductor.png" width="24" height="24" alt=""> Superconductor | 200 | 1 |
| <img src="../docs/icons/supercapacitor.png" width="24" height="24" alt=""> Supercapacitor | 200 | 2 |

Once all 11 slots are full, the site consumes the materials and transitions into an **Assembling Stargate**. Over **60 s**, six progressive assembly stages erect the ring, support towers, machinery housings, and side capacitor banks inside perimeter hazard tape. When assembly finishes, the permanent **Stargate** replaces it, preserving force, quality, and health percentage.

Nine amber chevrons mark the finished ring. Four steel-jacketed cables connect the side pylons to sockets between the chevrons. The capacitor banks and console carry the cyan or red power indicators.

Harmless electrical arcs jump between chevrons as the bank fills. Each bolt makes a short crack at its source chevron. At full charge the gate spends **8 GJ over 2 s**. The flashes grow more frequent. In the last **0.75 s** of discharge, the top chevron and two lower chevrons light up as an equilateral triangle. Two more triangles join it at quarter-second intervals. On a double-track gate, each later triangle uses the nearest exposed chevron in place of its hidden corner.

As the veil starts to form, the three triangles switch to the full star with a single zap. A standard gate shows nine bolts. A double-track gate shows ten: seven form the star, one joins the two bottom chevrons across the tracks, and two cross from the far-left and far-right chevrons to the opposite bottom chevrons.

At night, a single bolt casts a soft blue glow around its midpoint. The triangles and full star light the ring as a whole. The star holds for the first **1 s** of veil formation. The bolts keep changing shape until they all cut out at once. The forming veil casts its own cyan light. It brightens as the aperture fills, then dims slightly to the steady glow of the open gate. Only the settled veil can send travellers or start a train transfer. Disengaging during the discharge cancels startup and leaves the unspent energy in the bank.

**Note:** While still a Construction Site, mining returns the kit and any delivered materials. Once assembly begins, the structure is permanent: neither an assembling gate nor a finished gate can be mined or deconstructed, and destruction at any stage leaves only scorched remnants (fading after 15 minutes) with no material refund.

## Operation and portal travel

When a Stargate opens, a blue veil gathers inward from the rim. Once it fills the ring, fine aqua ripples continue to cross its surface for as long as the portal stays open. Crossing this veil initiates a jump; crossing the bare concrete apron of a closed gate does not.

![The open Stargate: aqua ripples cross the veil above the concrete approach](docs/stargate-active.gif)

Selecting the finished gate opens its control panel:

- **Name:** Assigned a generated designation on completion (such as *Abydos-417*) and freely renameable.
- **Paired gate:** Unlocked by **Controllable Stargate Jumps**. Links the gate reciprocally with any other gate owned by the same force on the same or another planet (breaking any prior pairing on either gate). Pairing cannot be changed while a train is actively passing through an affected gate, and destroying a gate leaves its former partner unpaired.
- **Engage gate:** Switches the gate on or off.
- **Engage when:** Appears when Red or Green circuit wire is connected to the terminal at the base of the west tower. Holds the gate closed whenever the circuit condition evaluates false.
- **Keep charged when disengaged:** Maintains full capacitor charge (**50 MW** trickle) while disengaged or held closed by circuit logic. Re-enabling a full gate starts its four-second activation sequence.

Characters, cars, tanks, Spidertrons, and ground units can walk or drive across the central concrete apron and through a closed ring freely, colliding only with the side capacitor banks, towers, and corner cabinets. Only the **sending** gate requires power and heat; a receiving gate accepts incoming travellers and trains even while closed, unpowered, switched off, or frozen.

### Uncontrolled experimental jumps

An engaged gate with **no partner** still opens, leading to a random visited planet (any planet whose landing area has been charted by the force or already hosts one of its gates, including the origin planet). Stepping or driving through deposits the traveller at the nearest unexplored chunk to that planet's spawn point containing collision-free solid ground (skipping pure water or lava chunks). There is no receiving gate at the landing site, and cliffs, islands, or nearby enemies are not cleared—expeditions should carry personal equipment and a return plan. Completing the first jump through an unpaired gate unlocks **Controllable Stargate Jumps** for research.

### Characters, vehicles, and wildlife

- **On foot:** Stepping into an open ring triggers a shimmering vortex flash for ~2 seconds at the origin gate, shifts the camera to the destination, plays a 1-second converging shimmer, and walks the character five tiles south clear of the portal (cancelling the cutscene skips the camera delay).
- **Vehicles:** Cars, tanks, and Spidertrons enter once their center crosses into the ring—whether crewed, carrying passengers, rolling in unmanned, or driven remotely—bringing all seated crew, cargo, fuel, ammunition, and equipment grids intact. Remote drivers are returned to normal view at the origin surface when the vehicle enters. Arriving vehicles emerge facing south and drive five tiles clear (clearing Spidertron autopilot queues). Vehicles incompatible with the destination surface's conditions remain at the origin ring, and any arriving traveller or vehicle has a **5 s** return-bounce immunity if the partner gate is also open.
- **Hostile wildlife:** Biters, spitters, and pentapods wandering into an open portal cross to the partner gate regardless of force, emerging south of the destination ring. Defend gates placed near active nests accordingly.

### Freezing on Aquilo

On surfaces requiring heating (such as Aquilo), a finished Stargate requires **1 MW of heat** from adjacent heat pipes (compared to 100 kW for an assembling machine or 300 kW for a Rocket Silo). Without heat, the gate freezes: ice coats the platform, status lights go dark, capacitor charging halts while stored charge leaks away, and the portal cannot open to send travellers. Frozen gates still **receive** travellers and trains sent from a warm partner gate. Construction Sites and Assembling Stargates continue accepting materials and completing assembly in the cold, displaying frost whenever unheated so 1 MW heat pipe coverage can be verified before completion.

## Power consumption

Each Stargate runs on a dedicated **10 GJ superconducting capacitor bank** rather than drawing directly as a fixed-wattage consumer. The bank powers only its own gate and never discharges back into the electric grid or registers as accumulator capacity.

| Gate state | Capacitor behavior | Network power draw |
| --- | --- | --- |
| **Disengaged (idle)** | Self-discharges at 0.5% per second (50 MW when full; drops to 37% in 200 s) | 0 W (50 MW if **Keep charged when disengaged** is ticked) |
| **Charging (closed)** | Fills 0 → 10 GJ (~10 s on ample surplus power) | Up to 1.05 GW (1 GW charge + 50 MW leak) |
| **Opening** | A full 10 GJ store discharges 4 GW internally for 2 s, followed by 2 s of veil formation | About 2 GJ retained, less normal leakage |
| **Open (refilling)** | Sustains 1 GW wormhole upkeep while refilling 8 GJ (~37 s) | Up to 1.25 GW (1 GW upkeep + 50 MW leak + 200 MW refill) |
| **Open (full)** | Holds 10 GJ steady | 1.05 GW (1 GW upkeep + 50 MW leak) |

To protect factory production, the capacitor bank ramps its demand up gradually while the electric network is **100%** satisfied and backs off immediately whenever generation falls short, sharing surplus power automatically across multiple gates on the same grid. Standard accumulators on the network will still discharge into an active gate if generators fall behind; if the **10 GJ** bank drains completely to **0 J**, the portal closes and must recharge to **10 GJ** before reopening. Status lamps glow cyan during normal operation and turn red while charging or whenever delivered power falls below **1 GW** while open.

For the complete capacitor formulas, exponential decay curves, and multi-gate sharing charts, see [Power bank mechanics](../docs/power.md).

## Train station mode

Researching **Stargate Rail Transit** enables the **Train station** selector in the gate window. Each layout installs ramped tracks across the basin and a train stop named after the gate. The stop sits on the last rail at the north edge, so approaching trains brake for a point well beyond the south entrance.

- **Single track, bidirectional:** One central rail lane shared by northbound departures and southbound arrivals. Simple to connect, but a train cannot enter while another occupies the partner gate's single track; two trains waiting nose-to-nose at paired single-track gates will deadlock unless passing sidings are provided outside.
- **Double track, right-hand or left-hand running:** Dedicated departure and arrival lanes spaced two tiles to either side of the center line (4 tiles center-to-center), supporting continuous simultaneous two-way rail traffic.

Clicking a station gate opens Factorio's native train stop window (allowing train limits and circuit connections) with the Stargate panel docked to its right; renaming either renames both. Player rails connect flush to the gate's south edge, while player rail signals must sit outside the gate's footprint. Foot, vehicle, and unit travel continue to work alongside trains, emerging down the center median on double-track gates or beside the rail on single-track gates.

### Signaling and transit rules

1. **Entry signal:** A rail signal at the south entrance of the departure lane turns green when the gate is open, its partner is in station mode with no other train currently emerging, and the rail block immediately beyond the partner's south exit is clear. Otherwise the signal stays red and automatic trains wait normally at the entrance without raising "No path" alerts.
2. **Crossing the threshold:** Trains target the gate's internal stop behind the ring and are captured at full approach speed as their front stock crosses the south edge. Like any Factorio rail block, an automatic train that has already reserved a green entry signal proceeds even if the gate closes moments later. Manually driven trains ignore red signals and enter any open gate (or roll to a halt behind the ring if the gate is closed, departing once it opens).
3. **Waypoint scheduling:** Because trains enter the portal before reaching the recessed stop marker, wait conditions on the gate station itself never hold a train. Place cargo, fluid, or circuit wait conditions on ordinary stations before and after the gate.
4. **Carriage-by-carriage transfer and arrival:** Each locomotive or wagon vanishes into the veil and emerges southbound from the partner gate coupled to the consist ahead, retaining all cargo, fluid temperature, fuel, equipment grids, quality, health, color, train group, interrupts, and seated drivers (ejecting remote drivers as with vehicles). Once the first forward-facing locomotive emerges, an automatic train resumes self-driving toward its next schedule stop and switches track branches normally while trailing wagons continue emerging behind it.
5. **Chained gates:** A consist longer than the track loop between two station gates can enter a second gate while its rear wagons are still emerging from the first, chaining cleanly across multiple gates in sequence provided the next gate accepts the train.
6. **Blocked exits and collisions:** Once a train begins entering a gate, the entire consist is sent through regardless of subsequent power loss. If an emerging train slows or halts before its tail clears the portal (due to a red signal, parked train, station, or dead-end track), the gate pushes the consist straight forward until all rolling stock clears the ring. If the front of the train hits an immovable obstruction, any carriages still inside the ring or yet to emerge collide and are destroyed with their cargo (throwing seated drivers clear onto the platform).

**Tip:** Always leave an unobstructed, signal-free exit block beyond a receiving gate longer than the longest train using the line, placing branch junctions, stations, and block signals past that clearance zone.

## Logistic train networks

Station gates integrate automatically with optional logistic train dispatchers—requiring **zero configuration on the gates themselves** beyond pairing two station gates on different planets.

### Shared routing rules

Both supported dispatchers share the same cross-surface pathing behavior:

- **Multi-hop planetary networks:** Any surfaces linked by paired station gates—directly or across intermediate planets (such as Nauvis ↔ Fulgora ↔ Aquilo)—form a connected rail network. Dispatchers route trains through every intermediate gate to providers and requesters and back to their home depots.
- **Route selection:** Routes with the **fewest gate hops** always win first; ties at equal hop count are broken by Factorio's native train pathfinder to pick the lowest track-penalty route (automatically bypassing disconnected rail islands onto longer reachable routes when needed).
- **Gate power and frost ignored:** Network links remain active whether gates are open, closed, unpowered, or frozen; dispatched trains simply wait at a closed gate's red entry signal until it opens.
- **Unique station names:** Give every station gate a name shared by no other train stop on the same surface. A gate whose name collides with another stop on its planet is excluded from automated routing until renamed.
- **Track reachability:** Single-headed trains must be able to drive forward out of each arrival gate to reach their target stop or home depot; use double-headed locomotives where tracks terminate in dead-end bays.

### LTN – Logistic Train Network

With [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork) (2.7.1 or newer) installed:

- Gate pairs serve all LTN networks simultaneously; standard LTN Encoded Network IDs on depots, providers, and requesters still control which stops serve one another.
- To allow a depot on one planet to dispatch empty trains to a provider on another planet before delivering, enable LTN's **Advanced cross-surface delivery** map setting.

### Cybersyn 2

With [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) (0.6.1 or newer) installed:

- Connected surfaces automatically share a common Cybersyn 2 surface topology. Standard network masks work normally; leave manual topology signals unset on train groups and stations intended to use Stargates (setting an explicit custom topology overrides the shared gate topology).
- While traversing Stargates, a dispatched train temporarily leaves its Cybersyn 2 train group so its schedule displays the active gate hops and target stop, rejoining its group automatically after clearing the final gate.
- *(Note: Original Project Cybersyn is not supported, as it provides no cross-surface plugin API for external mods.)*

## Compatibility and technical details

- **Dependencies:** Requires `base >= 2.1.0` and `space-age >= 2.1.0`. Optional integrations activate automatically when `LogisticTrainNetwork >= 2.7.1` or `cybersyn2 >= 0.6.1` is present.
- **Existing saves:** Safe to add to an ongoing late-game save; existing gate pairings and station lines from earlier versions are preserved automatically.
- **Technical references:**
  - [Stargate architecture and grid geometry](docs/architecture.md) — Rail-grid coordinate alignment, stack-exact construction slots, ground artwork and elevated arch, collision barriers, and Aquilo frost mechanics.
  - [Portal transit and random destinations](docs/portal-transit.md) — Cross-surface cutscene choreography, vehicle vs. unit transfer, and uncharted solid-ground destination selection.
  - [Stargate railway mechanics](docs/railway.md) — Recessed stop braking geometry, carriage-by-carriage cloning, supersonic coupling guards, multi-gate chaining, Factorio curved-approach rendering quirks, and RiftRail comparison.
  - [Logistic train dispatcher integration](docs/logistic-trains.md) — Strongly connected surface graphs, tiered multi-hop pathfinding, LTN schedule injection, and Cybersyn 2 plugin handoff.
  - [Power bank mechanics](../docs/power.md) — Shared capacitor model, self-discharge, and surplus grid sharing.
  - [Remaining plan](PLAN.md) — Planned Homecoming Journey campaign hooks and future evaluations.
- **Asset attribution:** All Stargate construction stages, finished ring and track sprites, remnants, map markers, GUI track diagrams, icons, and portal/train audio are original assets generated by scripts in this repository.
  The electrical arcs use the Tesla turret's beam graphics from Space Age. Each bolt plays the base game's accumulator window closing sound.
