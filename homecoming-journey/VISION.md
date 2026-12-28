# Beyond the Edge: Homecoming Journey

**Beyond the Edge: Homecoming Journey** is the planned endgame campaign for **Factorio: Space Age** that unites all four mods in the Beyond the Edge family.

> Inspired by Earendel's [Space Exploration](https://mods.factorio.com/mod/space-exploration) mod, with its network of ancient planetary artifacts, orbital science, and astrogation victory.

Homecoming Journey takes a modular, vanilla-first approach. The campaign builds on standard *Space Age* gameplay and adds only the features and mechanics its story needs. The journey begins with an ancient tachyon signal discovered on Nauvis and ends with an **Inter-Stellar Stargate** carried to the **Shattered Planet**. Along the way, the player uncovers **five ancient planetary gates** and the **Fulgoran outposts** built around them, calculates the coordinates of their home world, and leaves the star system.

> **Status:** Design document only. Nothing is implemented yet. [PLAN.md](PLAN.md) covers the technical architecture, integration contracts, and open balance questions. Standalone combat belongs to [Mechanoids](../mechanoids/VISION.md). Standalone gate construction and rail transit belong to [Stargate](../stargate/README.md).

## How the four mods unite

Homecoming Journey requires all four sibling mods:

- **[Space Lab](../spacelab/README.md)** lets space platforms extract every remaining resource from asteroids, which opens up full production in deep space. Platforms can then manufacture all 12 science packs and late-game products such as cryogenic coolant and fusion fuel.
- **[Warp Drive](../warp-drive/README.md)** detects tachyon signals and lets space platforms enter subspace and travel at warp speed. Its tachyon readings greatly accelerate research, and its speed makes the full 4,000,000 km trip to the Shattered Planet practical.
- **[Mechanoids — Guardians of the Ruins](../mechanoids/VISION.md)** introduces the Fulgoran security machines that guard the ruins. Each site starts with a fixed garrison, and cleared sites face raids about every 30 minutes.
- **[Stargate](../stargate/README.md)** provides direct subspace travel between planet surfaces, circuit-controlled gate dialling, and automated rail transit between planets.

Together, these four mods supply the mechanics behind the full story and campaign.

## Premise: ancient ruins, the Fulgoran exodus, and the Shattered Planet

Long before the Fulgorans rose, an unknown civilization built **five planetary Stargates**, one on each world in the system: Nauvis, Fulgora, Vulcanus, Gleba, and Aquilo. Their builders vanished and left the rings dormant.

Ages later, the Fulgorans uncovered the gate ruin on Fulgora and reverse-engineered its subspace physics. They excavated and reactivated all five planetary gates, linked the five worlds, and stationed autonomous **Mechanoid** garrisons with subspace beacons to guard their Fulgoran vaults and off-world gate outposts. Over time, overconsumption and neglect turned Fulgora into a lightning-swept scrapyard beyond repair. Applying what they had learned from the planetary rings, the Fulgorans fabricated the four arcs of a giant orbital **Inter-Stellar Stargate** across their planetary outposts, left the star system, and erased their destination behind them.

In standalone **Stargate**, mining scrap on Fulgora uncovers encrypted fragments of those Fulgoran engineering records, and laboratories decrypt them. In **Homecoming Journey**, the engineer follows the trail across all five worlds. The engineer does not try to follow the Fulgorans. Their vanguard wiped their exodus coordinates when sealing the network, and jumping blindly into an alien civilization's stronghold would be reckless anyway. The engineer's own background stays unspoken, and the goal is simply to get home:

- **Finding the way home:** The crashed ship's black box still records the **spectral signature and relative direction of the engineer's home star**, but only in shipboard units without a cosmic reference frame. The Fulgoran outposts around the five ancient gates preserve the Fulgoran numeral system, galactic plane diagrams, distance units, spectral filters, and drift offsets. Together, these let the engineer translate the ship's records into Fulgoran Stargate coordinates.
- **The Shattered Planet challenge:** Planetary gates work only as ring-to-ring bridges within the star system. With no partner ring waiting at the engineer's home world, the **Inter-Stellar Stargate** must project an **unassisted single-ring exit portal** across interstellar space. That requires an intense tachyon field as a subspace lens, along with clear sightlines outside the sun's gravity well and inner-system dust glare. The **Shattered Planet** debris belt, 4,000,000 km away, is the only region that meets every condition. The planet itself is likely the scar of the Fulgoran exodus, fractured when they tapped its tachyon core or fired their unshielded jump.

## Campaign progression

### Phase 1: First contact (`Nauvis` and `Fulgora`)

1. **A signal on Nauvis:** After the Warp Drive's first jump, a map marker points to the source of an ancient tachyon signal: the ruined **Nauvis gate**, deep in uncharted Nauvis wilderness. A Fulgoran **Mechanoid** garrison stands guard over the excavated site.
2. **Deciphering the records:** Once the garrison falls, inspecting the Fulgoran outpost records recovers the first databank, **DB 1: Lingua & Base-8 Codex**, and unlocks **Ruin Deciphering** research. No ancient gate can be restored until this research is complete. Deciphering also opens the **Fulgoran Codex** window, which holds the base-8 numerals, the **Inter-Stellar Stargate** blueprint, and an early estimate of the orbital gate's power demand.
3. **Crossing to Fulgora:** Restoration consumes endgame materials and requires a full 10 GJ capacitor charge. Activating the restored **Nauvis gate** opens a 5-minute **one-way** connection to the only address in its Fulgoran log: the **Fulgora gate**. On Fulgora, the ruined gate forms a `0 W` receiving-only veil under Mechanoid guard. Because an unpowered ruin cannot dial out or send anyone back, the player must bring everything needed to clear and restore it.
4. **Returning to Nauvis:** Clearing and restoring the **Fulgora gate** recovers the first orbital gate segment, **HW 1: Primary Emitter Arc**, and reveals the Fulgoran gate addresses for **Vulcanus**, **Gleba**, and **Aquilo**. Completing the first return trip unlocks the optional Stargate upgrade research tree.

### Phase 2: The five-gate planetary network

Each planet has **one ancient gate**. Once an address is known, any restored gate can select any discovered gate as its **Destination** and hold one connection at a time. A restored gate can dial an unrestored ruin one way to land an expedition, and two restored gates can run two-way connections once **Stargate duplex mode** is researched.

With **Vulcanus**, **Gleba**, and **Aquilo** revealed at once, the player can visit the remaining three worlds in **any order**. The Fulgorans fabricated each specialized arc of their orbital gate at the outpost suited to its physics, and stored one astrogation databank at each outer-planet outpost. Each databank unlocks its own independent research, and Warp Drive tachyon readings speed up all four:

| Ancient gate | Environment and encounter | Fulgoran rewards | Unlocks and role |
| --- | --- | --- | --- |
| **Nauvis gate** | Distant Nauvis wilderness with a Mechanoid garrison | **DB 1: Lingua & Base-8 Codex** | Unlocks **Ruin Deciphering**, which enables gate restoration and opens the Fulgoran Codex and orbital blueprint. Stores the Fulgora gate address. |
| **Fulgora gate** | Fulgoran ruin island; lightning storms, oil seas, Mechanoids | **HW 1: Primary Emitter Arc** | Electromagnetic emitter segment of the orbital gate. Reveals the Vulcanus, Gleba, and Aquilo gate addresses. |
| **Vulcanus gate** | Lava basins, heavy Mechanoids, nearby demolishers | **DB 2: Galactic Ecliptic Telemetry** and **HW 2: Phase Stabilizer Arc** | Unlocks **Galactic Plane Astrogation** (galactic reference plane and 3D inclination) and yields the tungsten stabilizer segment. |
| **Gleba gate** | Pentapods and Mechanoids pressuring spoilable supply lines | **DB 3: Interstellar Scale Metrics** and **HW 3: Thermal Capacitor Arc** | Unlocks **Star-Chart Scale Calibration** (distance units, spectral filters, and proof that the Fulgorans erased their destination) and yields the thermal capacitor segment. |
| **Aquilo gate** | Frozen island above the ammonia ocean, guarded by Mechanoids | **DB 4: Phase Offset & Checksum Data** and **HW 4: Subspace Anchor Arc** | Unlocks **Final Astrogation & Matrix Lock** (phase offset, stellar drift correction, and dialer checksum) and yields the cryogenic anchor segment. |

Two sets of Stargate logistics upgrades remain **optional**. Players who rely on space platforms never need to research or build them:

- **Stargate upgrades** *(unlocked for research after the first return trip between restored gates)*: Makes **Stargate operating time 1–3**, **Unlimited Stargate operating time**, **Stargate circuit control**, **Stargate duplex mode**, **Stargate rail transit**, and **Double track Stargates** available. Ancient gates can then switch destinations by circuit signal (`G`), hold two-way links, and pass automated trains between planets.
- **Player-craftable Stargates** *(unlocked once all five ancient gates are restored)*: Unlocks **Stargate artifact decryption** and **Multiple gates per surface**, letting the player craft **Stargate Construction Kits** and build additional gates anywhere, such as dedicated rail pairs alongside the five ancient gates.

### Phase 3: Orbital assembly and deep-space voyage

- **Assembling the Inter-Stellar Stargate:** Once shipped to a space platform, **HW 1–4** become four directional arc buildings. Each carries asymmetric conduits and orientation markers. The player arranges and rotates the arcs around a clear central opening while an alignment preview shows which joints match. When all four fit, they merge into the finished **Inter-Stellar Stargate**.
- **Launching while research continues:** All four hardware segments are in hand as soon as the planetary gates are cleared, while the heaviest databank research (**DB 4** at 1,000,000 science units) still has a long way to go. The flagship can therefore assemble the orbital gate and depart immediately for the **Shattered Planet**, 4,000,000 km away. **Space Lab** keeps it supplied in orbit, and the **Warp Drive** carries it through subspace while multiplying research speed across all **DB 1–4** technologies during the voyage.

### Phase 4: Charging the gate, locking coordinates, and Homecoming

- **Charging from surplus power:** The orbital gate does not demand a fixed power target. Instead, it is tuned for a realistic endgame flagship, such as one with **about twelve fusion reactors** running weapons, production, and the Warp Drive. Inside the Shattered Planet tachyon zone, the gate fills its internal capacitor from **spare grid power** plus a modest maintenance load. Defenses and propulsion always come first, and extra fusion capacity shortens the charge.
- **The Fulgoran Codex and coordinate dialer:** The completed **DB 1–4** entries in the Codex let the player convert the black box's home star readings into Fulgoran coordinates. The dialer checks each attempt. A wrong entry returns a specific diagnostic message and never resets progress.
- **Homecoming:** With the capacitor full and the coordinates locked, the gate opens its exit portal and the campaign ends. The save stays open for continued play.

![Homecoming Journey campaign progression from Nauvis signal to Shattered Planet exit](docs/campaign-progression.svg)

## Guardians, raids, and gate durability

- **Fixed garrisons:** Each ancient gate outpost starts with a set Fulgoran garrison of fast melee **Skirmishers**, ranged **Sentinels**, and heavy **Bulwarks**. Destroyed machines stay destroyed, even after a retreat or a reload.
- **Recurring raids:** Clearing a garrison wakes the outpost's dormant Fulgoran security beacon. About every **30 minutes**, reclamation squads arrive in a subspace portal flash on open ground near **one or two cleared gates** and march on them. Restored gates therefore need permanent defenses, an ammunition supply, and automated repair.
- **Ancient gates survive, player gates do not:** An unrestored ancient ruin cannot be destroyed. A restored ancient gate that falls in battle collapses back into a repairable ruin. It keeps its cleared garrison, its recovered rewards, and all research. Any train passing through finishes or reroutes cleanly, and an alert names the fallen gate. Player-crafted Stargates follow the standard Stargate rules and can be destroyed for good.

## Design pillars

- **Precursor mystery, Fulgoran engineering:** Unknown builders left one gate per world. The Fulgorans reverse-engineered those rings, guarded them with Mechanoids, and left behind the script, astrogation data, and orbital hardware the engineer uses to get home.
- **One gate per planet, open order:** Fulgora reveals Vulcanus, Gleba, and Aquilo at once, and any restored gate can dial any discovered world. Players choose the order of expeditions while raids keep cleared outposts under pressure.
- **Optional logistics:** Circuit dialling, rail transit, and player-crafted Stargates reward players who build interplanetary train networks. Players who prefer space platforms never depend on them.
- **A finale for all four mods:** The player assembles the orbital gate in space, takes it to the Shattered Planet, finishes the databank research under Warp Drive boost on the way, charges the gate from spare fusion power, and dials home.
