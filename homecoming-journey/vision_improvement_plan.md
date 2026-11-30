# Beyond the Edge: Homecoming Journey — Vision Improvement Plan

> **Purpose:** Consolidated architectural, narrative, and gameplay improvements for **Beyond the Edge: Homecoming Journey**, ready for ingestion into `VISION.md` and `PLAN.md` across the `megaboich/factorio-beyond-the-edge` repository.

---

## 1. Mod Suite Positioning & Design Philosophy

### Inspiration vs. Identity
- **Open Inspiration:** Acknowledge Earendel's *Space Exploration* openly as the inspiration behind multi-planet ancient gate networks, orbital science, and an astrogation-driven portal victory condition.
- **Native *Space Age* Identity:** Position **Beyond the Edge** not as a 300+ hour total-conversion overhaul, but as a **modular, vanilla-first endgame expansion built directly on Factorio: Space Age**.
- **Minimal Custom Bloat:** Leverage vanilla *Space Age* mechanics out of the box—planets, quality, fusion reactors, elevated rails, foundries, electromagnetic plants, and space platforms—adding custom buildings and recipes only where mechanically essential:
  - **Space Lab:** Self-sufficient orbital manufacturing and asteroid byproduct synthesis.
  - **Warp Drive:** Deep-space propulsion and tachyon telemetry.
  - **Mechanoids:** Ancient ruin garrisons and recurring subspace reclamation raids.
  - **Stargate:** Hardwired ancient gate hub, interplanetary rail transit, and late-game player-crafted gates.
  - **Homecoming Journey:** The campaign tying all four standalone mods into one cohesive endgame arc.

| Design Axis | Classic Overhaul Approach | Beyond the Edge Approach |
| :--- | :--- | :--- |
| **Base Game Integration** | Replaces vanilla endgame with hundreds of custom intermediates and surfaces. | Extends vanilla *Space Age* planets, fusion power, and elevated rails directly. |
| **Recipe Complexity** | Heavy custom multi-tier production chains. | Minimal new recipes; relies on vanilla items and *Space Lab* orbital synthesis. |
| **Modularity** | Monolithic single modpack. | 4 standalone mods + 1 optional campaign capstone. |
| **Target Scale** | 200–500+ hour marathon. | Focused post-Aquilo endgame arc that gives megabases and elevated rails a clear purpose. |

---

## 2. Narrative Arc: The Fulgoran Exodus & The Engineer's Origin

### Core Story Premise
1. **Why Fulgora is a Ruined Scrapworld:** Ages ago, the Fulgorans industrialized Fulgora beyond ecological collapse—choking its atmosphere in perpetual lightning storms and submerging its continents in oil seas and scrap. To survive, they built an **eight-gate hub-and-spoke network** across the star system and launched a final exodus fleet via a massive orbital gate.
2. **Why the Engineer Does Not Follow the Fulgorans:**
   - The final destination entry of the Fulgorans' exodus log was **purged/destroyed** when their vanguard sealed the network behind them—so their exact destination remains unknown.
   - Even if known, jumping blindly into an advanced alien civilization's stronghold is an unnecessary risk, and keeping the engineer's own background mysterious preserves *Factorio*'s core tone.
3. **Reverse-Engineering the Route Home:**
   - The engineer's crashed ship black-box / deep-space star tracker already records the **spectral signature and relative vector of the engineer's home star**, but in shipboard units useless without a cosmic reference frame.
   - Across the eight ancient ruins, the player recovers the Fulgorans' **astronomical coordinate language, galactic plane diagrams, scale units, and physics calibration offsets**—allowing the player to translate their own home-star telemetry into valid **Fulgoran Stargate lock coordinates** and chart a personal route home.

---

## 3. Plausible Physics: Why the Final Gate Must Fire at the Shattered Planet

1. **Unanchored Jump Physics (No Receiver Ring at Home):**
   - Standard planetary Stargates operate as **paired ring-to-ring bridges** (~1 GW surge / 500 MW active upkeep).
   - Because there is no Stargate waiting at the engineer's homeworld, the Massive Orbital Stargate must project an **open-ended, single-ring exit aperture** across intergalactic space—requiring an intense ambient tachyon field to act as a natural subspace lens.
2. **Origin of the Shattered Planet:**
   - The **4,000,000 km Shattered Planet** is the physical scar of the Fulgorans' ancient exodus—fractured either when they harvested its tachyon-dense core or by the backlash of their unshielded intergalactic jump.
   - Its debris field is the **only region in the star system** with enough residual tachyon resonance to anchor an unassisted exit portal, while sitting outside the sun's gravity well and inner-system dust glare to resolve a clean extragalactic star lock.
3. **Unifying All Four Mods at the Climax:**
   - **Warp Drive:** Detects the initial Nauvis tachyon anomaly and propels the flagship across 4,000,000 km of deep space.
   - **Space Lab:** Sustains orbital fuel, ammo, and coolant production during the long voyage without planetary rocket tethers.
   - **Stargate:** Turns Fulgora into the central interplanetary rail interchange feeding the orbital shipyard.
   - **Mechanoids:** Guard the 8 ruins and launch ~30-minute reclamation raids, requiring automated perimeter defenses around every gate.

---

## 4. The 8-Gate Split: 4 Hardware Relics + 4 Encrypted Databanks

Instead of repeating identical rewards across all eight ruins, divide the network's discoveries into **4 physical gate segments** and **4 encrypted databanks**:

| Gate Site | Reward Type | Historical & Mechanical Unlock |
| :--- | :--- | :--- |
| **1. Nauvis Spoke** | **Databank 1** (*The Rosetta Ring*) | **Fulgoran Lingua-Deciphering Tech:** Unlocks the in-game **Fulgoran Codex**, decodes base-8 numerals, reveals the **full architectural blueprint** of the Massive Orbital Stargate, and gives early **power-envelope estimates** so players can size their flagship's fusion cluster ahead of time. |
| **2. Fulgora Hub 1** | **Hardware Part 1** (*Primary Emitter Arc*) | First physical megastructure segment recovered from Fulgora's central transit ruin (*The Turning of the Sky* evacuation logs). |
| **3. Fulgora Hub 2** | **Databank 2** (*The Broken Spire*) | **Galactic Plane & 3D Inclination Diagrams:** Teaches how Fulgoran navigators anchored jump math to the galactic ecliptic plane after axial destabilization. |
| **4. Fulgora Hub 3** | **Hardware Part 2** (*Phase Stabilizer Arc*) | Second physical megastructure segment recovered from Fulgora's dismantled industrial district (*The Scrapyard Reckoning* manifests). |
| **5. Fulgora Hub 4** | **Databank 3** (*The Purged Charter*) | **Distance Scale Units & Star-Chart Grid:** Defines phase-tick range units and spectral filters while revealing that the Fulgorans' own exodus coordinates were wiped—confirming the player must plot their own homeward vector. |
| **6. Vulcanus Spoke** | **Hardware Part 3** (*Thermal Capacitor Arc*) | Third physical megastructure segment recovered from Vulcanus's deep-mantle forge outpost (*The Forge Calibration* logs). |
| **7. Gleba Spoke** | **Hardware Part 4** (*Subspace Anchor Arc*) | Fourth physical megastructure segment recovered from Gleba's biological vault ruin (*The Long Drift* records). |
| **8. Aquilo Spoke** | **Databank 4** (*The Silent Watch*) | **Final Calibration Offsets & Checksum Rule:** Combines high-energy phase offset, epoch stellar drift correction, and the final dialer checksum needed to lock homeward coordinates at the Shattered Planet. |

---

## 5. Multi-Part Orbital Gate Assembly & Parallel Endgame Pacing

### Physical Ring Assembly Puzzle on Space Platforms
- **4 Distinct Segment Entities:** The four recovered hardware parts are placed on a space platform as separate directional buildings (North/South/East/West or Emitter/Stabilizer/Capacitor/Anchor arcs).
- **Spatial Alignment Puzzle:** Each segment features asymmetric conduit ports, phase-bus connectors, and orientation markers. Players must arrange and rotate all four segments into the exact interlocking ring geometry around a clear central aperture.
- **Snap-Merge into a Single Megastructure:** Once all four segments are properly aligned (confirmed via a visual alignment preview), triggering assembly merges them into the unified **Massive Orbital Stargate** entity.

### Parallel Flight & Research Climax (Zero Dead-Time)
1. **Assemble Early, Launch Immediately:** As soon as all 4 hardware parts are collected and snap-merged onto the flagship—even while later databank research is still running—the player can launch toward the **4,000,000 km Shattered Planet** route.
2. **Mid-Voyage Science Drain:** While the flagship fights through deep-space asteroid gauntlets, the player's planetary labs (fed by the Fulgora 8-gate rail hub) and orbital *Space Lab* burn through the heavy final databank research tiers.
3. **Convergence at 4,000,000 km:** Reaching the Shattered Planet's tachyon zone coincides with finishing the final translation, allowing the player to solve the coordinate lock in the **Fulgoran Codex & Dialer UI** (with clear diagnostic telemetry on miscalculations) and energize the gate.

---

## 6. Power Budget & Map-Generation Guardrails

### Empirical Flagship Power Calibration
- **Surplus-Driven Charging (Replacing Fixed 10 GW Wall):** Rather than enforcing an arbitrary 10 GW requirement that forces ships into flying power bricks, calibrate the Massive Orbital Stargate around realistic endgame fusion builds (e.g., a **~12-reactor fusion cluster** simultaneously running railguns, laser/tesla defenses, ammo/fuel production, and *Warp Drive*).
- **Capacitor Stabilization Model:** Once inside the Shattered Planet tachyon zone, the gate draws **available grid surplus** into an internal subspace capacitor bank alongside a modest steady maintenance load. Combat and propulsion naturally take priority over charging, while higher fusion surplus accelerates the final lock-in.

### World-Gen & Soft-Lock Safeguards
- **Fulgora Hub Island Connectivity:** Enforce placement distance/elevation constraints (or shallow oil-sand shoal stepping stones) between Fulgora's four hub islands so **Elevated Rails** can bridge all four hub gates into a central rail interchange *before* unlocking Aquilo foundations.
- **Aquilo Ruin Shelf Sizing:** Generate a sufficiently large frozen landmass/ice shelf around Aquilo's gate (Gate 4) so players can establish initial heating towers/fusion power, perimeter turrets, and a rail loop without immediate foundation soft-locks, and telegraph thermal survival requirements in prior databank logs.
- **Clean Train & Raid Handling:** When a ~30-minute Mechanoid reclamation raid collapses a restored ancient gate back into its ruined state, gracefully complete or reroute active transiting trains and fire a clear alert so remote rail lines fail safely without entity corruption.

---

## 7. Actionable Checklist for `VISION.md` & `PLAN.md`

- [ ] **Update `README.md` (Root):** Add the concise *Space Exploration* inspiration note and the vanilla-first, modular *Space Age* positioning table.
- [ ] **Update `homecoming/VISION.md`:**
  - [ ] Replace the fixed 10 GW gate requirement with empirical surplus-capacitor charging calibrated around a 12-reactor fusion flagship.
  - [ ] Document the **4 Hardware Parts + 4 Encrypted Databanks** split across the 8 ruins.
  - [ ] Specify the **4-segment spatial alignment & snap-merge puzzle** for the Massive Orbital Stargate.
  - [ ] Update the lore to reflect Fulgora's purged exodus target vs. translating the engineer's own home-star telemetry at the Shattered Planet tachyon zone.
- [ ] **Update `homecoming/PLAN.md`:**
  - [ ] Add map-gen constraints for Fulgora's 4 hub islands (elevated-rail reachability) and Aquilo's ruin shelf footprint.
  - [ ] Define prototype specs for the 4 gate segments, snap-merge validation logic, and Fulgoran Codex / diagnostic dialer UI.
  - [ ] Add playtest benchmark milestone: 12-reactor fusion flagship survival + surplus measurement on the 4,000,000 km Shattered Planet run.
