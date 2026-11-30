# Beyond the Edge: Homecoming Journey

**Beyond the Edge: Homecoming Journey** is the planned endgame campaign for **Factorio: Space Age** that unites all four mods in the Beyond the Edge family.

> Inspired by Earendel's [Space Exploration](https://mods.factorio.com/mod/space-exploration) mod, with its network of ancient planetary artifacts, orbital science, and astrogation victory.

Homecoming Journey takes a modular, vanilla-first approach. The campaign builds on standard *Space Age* gameplay and adds only the features and mechanics its story needs. The journey begins with an ancient tachyon signal discovered on Nauvis and ends with a **Inter-Stellar Stargate** carried to the Shattered Planet. Along the way, the player uncovers an **ancient Fulgoran interplanetary transportation network**, calculates the coordinates of their home world, and leaves the star system.

> **Status:** Design document only. Nothing is implemented yet. [PLAN.md](PLAN.md) covers the technical architecture, integration contracts, and open balance questions. Standalone combat belongs to [Mechanoids](../mechanoids/VISION.md). Standalone gate construction and rail transit belong to [Stargate](../stargate/README.md).

## How the four mods unite

Homecoming Journey requires all four sibling mods:

- **[Space Lab](../spacelab/README.md)** lets space platforms extract every remaining resource from asteroids, which opens up full production in deep space. Platforms can then manufacture all 12 science packs and late-game products such as cryogenic coolant and fusion fuel.
- **[Warp Drive](../warp-drive/README.md)** detects tachyon signals and moves space platforms through subspace at warp speed. Its tachyon readings greatly accelerate research, and its speed makes the full 4,000,000 km trip to the Shattered Planet practical.
- **[Mechanoids — Guardians of the Ruins](../mechanoids/VISION.md)** introduces the ancient machines that guard the ruins. Each ruin starts with a fixed garrison, and cleared ruins face raids about every 30 minutes.
- **[Stargate](../stargate/README.md)** provides direct subspace travel between planet surfaces. It also supports stable, efficient rail transit between planets.

Together, these four mods supply the mechanics behind the full story and campaign.

## Premise: the Fulgoran exodus and the Shattered Planet

Ages ago, the Fulgorans industrialized Fulgora and built an advanced interplanetary civilization. They linked Fulgora to Nauvis, Vulcanus, Gleba, and Aquilo with a network of **eight gates**. Over time, overconsumption and neglect of their environment turned their world into a scrapyard beyond repair. The Fulgorans then left the star system through a giant orbital gate and erased their destination behind them.

The engineer does not follow them. The engineer's own background stays unspoken, and the goal is simply to get home:

- **Finding the way home:** The crashed ship's black box still records the **position of the engineer's home star**, but only in shipboard units. The ancient ruins preserve the Fulgoran numeral system, galactic maps, distance units, and calibration data. Together, these let the engineer translate the ship's records into Fulgoran Stargate coordinates.
- **The Shattered Planet challenge:** The engineer's home world lies in another star system. Ordinary Stargates cannot overcome the sun's gravity to reach that far. The **Inter-Stellar Stargate** is powerful enough, but with no partner gate waiting on the other side, it can only open inside a strong tachyon field. The **Shattered Planet** belt, 4,000,000 km away, is the only place that meets every condition. The planet may even have been torn apart by the Fulgoran exodus itself, when their gate destabilized its tachyon field.

## Campaign progression

### Phase 1 — First contact (`Nauvis ↔ Fulgora`)

1. **A signal on Nauvis:** After the Warp Drive's first jump, a map marker points to the source of an ancient tachyon signal: the ruined **Nauvis→Fulgora** gate, deep in uncharted Nauvis wilderness. A **Mechanoid** garrison stands guard over it.
2. **Deciphering the ruin:** Once the garrison falls, inspecting the ruin recovers the first databank, **DB 1: Lingua & Base-8 Codex**, and unlocks **Ruin Deciphering** research. No ancient gate can be restored until this research is complete. Deciphering also opens the **Fulgoran Codex** window, which holds the base-8 numerals, the **Inter-Stellar Stargate** blueprint, and an early estimate of the gate's power demand.
3. **Crossing to Fulgora:** Restoration consumes endgame materials and requires a fully charged capacitor. The restored **Nauvis→Fulgora** gate then carries the player one way to an uncharted Fulgoran island. There, the ruined **Fulgora→Nauvis** gate waits unpowered under Mechanoid guard. Because a ruin cannot send anyone back, the player must bring everything needed to clear and restore it.
4. **Returning to Nauvis:** Arrival on Fulgora marks the **three remaining Fulgoran gates** on the map. Restoring **Fulgora→Nauvis** yields the first orbital gate segment, **HW 1: Primary Emitter Arc**. The first return trip through any restored gate pair unlocks optional **Stargate Rail Transit** research.

### Phase 2 — The eight-gate Fulgoran network

With **Fulgora→Vulcanus**, **Fulgora→Gleba**, and **Fulgora→Aquilo** on the map, the player can visit the remaining worlds in **any order**. The rewards follow a simple pattern. The four Fulgoran gates hold the four **hardware segments** of the orbital gate (`HW 1–4`). The four gates on the outer planets hold the four **scientific databanks** (`DB 1–4`). Each databank unlocks its own research, and Warp Drive tachyon readings speed up all of them, so the four can run in any order:

| Ancient gate | Environment and encounter | Reward | Unlocks and role |
| --- | --- | --- | --- |
| **Nauvis→Fulgora** | Distant Nauvis wilderness with a Mechanoid garrison | **DB 1: Lingua & Base-8 Codex** | Unlocks **Ruin Deciphering**, which is required to restore gates and opens the Fulgoran Codex and orbital blueprint. Crossing to Fulgora reveals the other three Fulgoran gates. |
| **Fulgora→Nauvis** | Fulgoran ruin island; lightning storms, oil seas, Mechanoids | **HW 1: Primary Emitter Arc** | First orbital gate segment. Completes the two-way link with Nauvis. |
| **Fulgora→Vulcanus** | Fulgoran ruin island with room for a garrison and rails | **HW 2: Phase Stabilizer Arc** | Second orbital gate segment. Opens the one-way jump to Vulcanus. |
| **Vulcanus→Fulgora** | Lava basins, heavy Mechanoids, nearby demolishers | **DB 2: Galactic Ecliptic Telemetry** | Unlocks **Galactic Plane Astrogation**: the galactic reference plane and 3D inclination. Completes the link with Vulcanus. |
| **Fulgora→Gleba** | Fulgoran ruin island with room for a garrison and rails | **HW 3: Thermal Capacitor Arc** | Third orbital gate segment. Opens the one-way jump to Gleba. |
| **Gleba→Fulgora** | Pentapods and Mechanoids pressuring spoilable supply lines | **DB 3: Interstellar Scale Metrics** | Unlocks **Star-Chart Scale Calibration**: distance units, spectral filters, and proof that the Fulgorans erased their destination. Completes the link with Gleba. |
| **Fulgora→Aquilo** | Fulgoran ruin island with room for a garrison and rails | **HW 4: Subspace Anchor Arc** | Fourth orbital gate segment. Opens the one-way jump to Aquilo. |
| **Aquilo→Fulgora** | Frozen island above the ammonia ocean, guarded by Mechanoids | **DB 4: Phase Offset & Checksum Data** | Unlocks **Final Astrogation & Matrix Lock**: the phase offset, stellar drift correction, and dialer checksum. Completes the link with Aquilo. |

Two Stargate logistics upgrades are **optional**. Players who rely on space platforms never need to research or build them:

- **Stargate Rail Transit** *(unlocked by the first return trip through any restored pair)*: Enables **Train station** mode (**Single track** or **Double track**) on restored ancient gates. Their **Paired gate** destination stays fixed. Every ancient route passes through Fulgora, so elevated rails on [Rail support foundations](https://wiki.factorio.com/Rail_support_foundations_(research)) can join Fulgora's four gate islands into a central interplanetary rail interchange.
- **Player-craftable Stargates** *(unlocked once all eight ancient gates are restored)*: Lets the player manufacture new gates that pair freely with each other anywhere. The eight ancient gates keep their fixed Fulgoran links.

### Phase 3 — Orbital assembly and deep-space voyage

- **Assembling the Inter-Stellar Stargate:** Once shipped to a space platform, **HW 1–4** become four directional arc buildings. Each carries asymmetric conduits and orientation markers. The player arranges and rotates the arcs around a clear central opening while an alignment preview shows which joints match. When all four fit, they merge into the finished **Inter-Stellar Stargate**.
- **Launching while research continues:** All four segments come from Fulgora, so the gate can be assembled well before the databank research ends. The flagship can then depart early for the **Shattered Planet**, 4,000,000 km away. **Space Lab** keeps it supplied in orbit, and the **Warp Drive** carries it through subspace. Meanwhile, labs on the planets and aboard the ship finish **DB 1–4** during the voyage.

### Phase 4 — Charging the gate, locking coordinates, and Homecoming

- **Charging from surplus power:** The gate does not demand a fixed power target. Instead, it is tuned for a realistic endgame flagship, such as one with **about twelve fusion reactors** running weapons, production, and the Warp Drive. Inside the Shattered Planet tachyon zone, the gate fills its internal capacitor from **spare grid power** plus a modest maintenance load. Defenses and propulsion always come first, and extra fusion capacity shortens the charge.
- **The Fulgoran Codex and coordinate dialer:** The completed **DB 1–4** entries in the Codex let the player convert the black box's home star readings into Fulgoran coordinates. The dialer checks each attempt. A wrong entry returns a specific diagnostic message and never resets progress.
- **Homecoming:** With the capacitor full and the coordinates locked, the gate opens its exit portal and the campaign ends. The save stays open for continued play.

![Homecoming Journey campaign progression from Nauvis signal to Shattered Planet exit](docs/campaign-progression.svg)

## Guardians, raids, and gate durability

- **Fixed garrisons:** Each ancient ruin starts with a set garrison of fast melee **Skirmishers**, ranged **Sentinels**, and heavy **Bulwarks**. Destroyed machines stay destroyed, even after a retreat or a reload.
- **Recurring raids:** Clearing a garrison wakes the ruin's dormant security. About every **30 minutes**, reclamation squads appear in a portal flash on open ground near **one or two cleared gates** and march on them. Restored gates therefore need permanent defenses, an ammunition supply, and automated repair.
- **Ancient gates survive, player gates do not:** An unrestored ancient ruin cannot be destroyed. A restored ancient gate that falls in battle collapses back into a repairable ruin. It keeps its cleared garrison, its recovered rewards, and all research. Any train passing through finishes or reroutes cleanly, and an alert names the fallen gate. Player-crafted Stargates follow the standard Stargate rules and can be destroyed for good.

## Design pillars

- **Grounded on Fulgora:** The first jump leads from Nauvis straight to Fulgora. This ties the gate network to the ancient civilization *Space Age* already hints at, explains the Shattered Planet, and turns Fulgora into the natural crossing point for rail traffic.
- **Open exploration, lasting defense:** Fulgora reveals all of its remaining gates at once. Players choose whether to gather the orbital hardware first or run databank research in parallel, while raids keep every cleared site under pressure.
- **Optional logistics:** Rail transit and player-crafted Stargates reward players who build networks. Players who prefer space platforms never depend on them.
- **A finale for all four mods:** The player assembles the gate in orbit, flies it to the Shattered Planet, finishes the databank research on the way, charges the gate from spare fusion power, and dials home. Every mod in the family has a part in that final trip.
