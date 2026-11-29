# Beyond the Edge: Homecoming Journey

**Beyond the Edge: Homecoming Journey** is the planned capstone campaign for **Factorio: Space Age** that unites all four mods in the Beyond the Edge family. Beginning with an anomalous deep-space tachyon reading on Nauvis and culminating in a massive orbital gate carried to the far end of the Shattered Planet route, the campaign tasks an established late-game factory with uncovering, restoring, defending, and industrializing an **eight-gate ancient Fulgoran network** to escape the star system and bring the engineer home.

> **Status:** Design document only (not yet implemented). Candidate power budgets and campaign milestones are design targets; technical architecture and open integration questions are tracked in [PLAN.md](PLAN.md). Standalone combat and resource-deposit encounters belong to [Mechanoids](../mechanoids/VISION.md), and standalone gate construction and rail transport belong to [Stargate](../stargate/README.md).

## The next chapter of Beyond the Edge

Homecoming Journey has hard requirements on all four other family mods:

- [Space Lab](../spacelab/README.md) makes self-sufficient orbital industry and full-chain space research possible.
- [Warp Drive](../warp-drive/README.md) turns deep-space exploration into tachyon research and subspace travel.
- [Mechanoids — Guardians of the Ruins](../mechanoids/VISION.md) supplies the ancient mechanical defenders, initial ruin garrisons, and recurring reclamation raids.
- [Stargate](../stargate/README.md) supplies gate restoration, portal travel, pairing, and interplanetary rail logistics.

The campaign gives these capabilities a clear destination: uncover the civilization that spanned these worlds before their collapse, rebuild and defend their network, master their technology, and open a way home. Unlike the other four mods, Homecoming Journey is not standalone—installing Mechanoids and Stargate together without this campaign does not silently enable its story or restrictions.

## The journey

### 1. A signal on Nauvis

The Warp Drive's first successful activation detects something unexpected: unusual **tachyon activity on Nauvis**, originating from a distant, unexplored region far beyond the factory's perimeter.

Reaching the coordinates reveals the ruins of an enormous ring-shaped Fulgoran structure. Biters inhabit the surrounding wilderness while ancient **Mechanoids** still guard the installation itself—surviving security machines that immediately treat the engineer as an intruder.

The first objective is an expedition worthy of an endgame factory: bring advanced weapons, armor, ammunition, and field supplies, defeat the resident guardian garrison, and secure the site.

### 2. Decipher what was left behind

Once the defenders are cleared, the ruin's control pedestals and inscribed ring segments become accessible, exposing encrypted records and unfamiliar symbols from a civilization the engineer cannot yet reproduce.

Inspecting the site unlocks **Ruin Deciphering** research. With Warp Drive installed, deep-space tachyon observations accelerate laboratory progress—the same phenomenon that betrayed the ruin's location helps decode its operating principles.

Deciphering turns an archaeological relic into an engineering project. Delivering tungsten, superconductors, quantum electronics, and structural materials restores the ancient ring, while establishing **1 GW** of charging capacity (**500 MW** active field upkeep) brings the installation online.

### 3. Step through to Fulgora

Activating the restored Nauvis gate opens a hardwired connection to **Fulgora**—the ruined homeworld of the ancient builders who constructed the gate network.

Stepping through deposits the engineer on a distant, uncharted Fulgoran island beside an unpowered, unrestored partner ruin guarded by Mechanoids amid lightning storms and oil seas. Because an unrestored ruin cannot dial back on its own, crossing an ancient threshold is a true expeditionary commitment—arriving unprepared means fighting for survival, respawning, or reloading prior to the jump.

Securing, deciphering, and restoring this Fulgoran receiver establishes two-way travel, taps into the builders' central records, and reveals the architecture of the wider network: **Fulgora was the hub of the entire star system**, and three more ancient gates still stand across its islands.

This establishes the campaign's core loop:

**Discover → secure → decipher → restore → defend → connect → recover knowledge.**

### 4. Restore the eight-gate Fulgoran hub network

Rather than scattering dozens of repetitive ruins across every world, the ancient network consists of **eight Stargates arranged in four fixed Fulgoran pairs**:

- **Four hub gates on Fulgora**, distributed across distinct ruin islands.
- **One planetary spoke gate on each of the other four worlds**—**Nauvis**, **Vulcanus**, **Gleba**, and **Aquilo**—each permanently linked to its dedicated partner gate on Fulgora.

| Fixed ancient link | Expedition character |
| --- | --- |
| **Nauvis ↔ Fulgora (Gate 1)** | First contact on Nauvis followed by a one-way expedition to the Fulgoran origin world, uncovering the central hub across lightning-swept islands. |
| **Fulgora (Gate 2) ↔ Vulcanus** | Heavily armored Mechanoid installations set amid lava basins and demolisher territory. |
| **Fulgora (Gate 3) ↔ Gleba** | A remote biological frontier where pentapods and Mechanoids pressure supply lines and spoilable logistics. |
| **Fulgora (Gate 4) ↔ Aquilo** | A generated frozen landmass and ice shelf holding the ancient gate and its Mechanoid garrison above the ammonia ocean—demanding combat clearance alongside heat-pipe infrastructure and imported structural materials. |

Keeping the ancient network to **eight gates** ensures every expedition is distinct and memorable while giving the star system real logistics geography: **every ancient route between outer planets passes through Fulgora**. Moving Vulcanus metallurgy to Nauvis, rushing fresh Gleba bio-products toward research centers, or supplying Aquilo by rail means bridging Fulgora's four hub gates across its islands and oil oceans.

### 5. Databanks, artifacts, and unlocking player-crafted Stargates

Every one of the **eight ancient gate sites** rewards exploration with **encrypted Fulgoran databanks, ancient artifacts, or both**:

- **Gradual technological progression:** Early databanks reveal the coordinates of the remaining Fulgoran hub gates, deepen the engineer's mastery of subspace phase mechanics, and unlock initial research into the **Massive Orbital Stargate**.
- **Irreplaceable ancient components:** Across the network, recovered **artifacts** serve as surviving Fulgoran core components that modern assemblers cannot fabricate—all required alongside industrial materials to assemble the final orbital gate.
- **Fixed ancient links vs. unlockable player-built gates:** The eight Fulgoran gates have **immutable, hardwired pairings** set by their creators—their destinations cannot be reassigned in the gate UI, and no other gate can dial into an ancient Fulgoran gate. Only **after all eight ancient gates have been restored and activated** does the engineer piece together enough Fulgoran phase theory to unlock **player-craftable Stargates**. Newly manufactured player gates can be placed wherever needed and paired freely with any other player-built gate, allowing late-campaign factories to add direct point-to-point shortcuts alongside the ancient Fulgora hub.

### 6. Interplanetary rail through the Fulgora interchange

Restoring and activating the **first ancient gate pair** (**Nauvis ↔ Fulgora**) immediately unlocks **Stargate Rail Transit** for research. Completing it enables the **Train station** mode selector (**Single track** or **Double track**) in the control window of every restored ancient gate—allowing automated trains to run directly through the ruins even while their **Paired gate** destination field remains permanently locked to its Fulgoran partner.

Throughout network recovery and industrial scaling, Fulgora becomes the **grand central rail interchange** of the solar system. Trains carrying restoration supplies, Vulcanus tungsten, Gleba bio-exports, Fulgora holmium electronics, and planetary science packs emerge from one Fulgoran hub gate, cross elevated island viaducts and sorting yards powered by Fulgora's lightning grids, and depart through another hub gate toward Nauvis or Aquilo. Once all eight ancient gates are online and player-craftable Stargates unlock, the engineer can decide where the Fulgora hub suffices and where dedicated player-built express rail gates are worth constructing.

### 7. Build the Massive Stargate in space—and lock the final coordinates

Completing the research and gathering the ancient artifacts unlocks the **Massive Stargate**, which carries two extraordinary requirements:

1. **Built exclusively on a space platform:** The player must design a deep-space flagship around the gate's massive footprint, ship every recovered artifact and bulk structural stage into orbit, and sustain **10 GW** of activation power.
2. **Activated at the far end of the Shattered Planet route:** Building the gate in orbit is only half the test—the platform must survive the **4,000,000 km** voyage to the Shattered Planet region and power the gate there, drawing together **Warp Drive** propulsion, **Space Lab** orbital self-sufficiency, and the **Stargate**-linked planetary factories behind it.

> **Exploratory concept — Navigational symbol & geometry puzzle:** Under consideration (not yet finalized), activating the Massive Orbital Stargate at the Shattered Planet may also ask the player to solve an authentic **mathematical, geometric, or astrometric navigation problem** themselves—interpreting Fulgoran rune symbols and spatial hints collected across the eight databanks (inspired by classic Stargate address-dialing lore) to compute and lock the true coordinates of the engineer's home star system.

### 8. Go home

At the far edge of the Shattered Planet route, the Massive Stargate locks onto its destination and opens a stable passage out of the star system. The engineer steps through and returns home—**concluding the campaign**, while keeping the save open for continued post-victory play.

## Guardians and recurring reclamation raids

Mechanoid forces—fast melee **Skirmishers**, ranged **Sentinels**, and heavy **Bulwarks**—defend all eight ancient ruins across every planet (including the generated landmass around Aquilo's gate) in two distinct phases:

1. **Resident garrison clearance:** Each ruin starts with a finite standing garrison. Damage dealt and machines destroyed persist across retreats and reloads, making initial site capture a deliberate military expedition across varied planetary terrain—from Vulcanus lava basins to Fulgora's ruin plateaus and Aquilo's frozen shelf.
2. **Periodic warp-in counterattacks:** Defeating a gate's standing garrison triggers dormant off-world security protocols. On a randomized **~30-minute** cadence, reclamation squads materialize onto open ground at standoff distance from **one or two cleared gates at a time**—arriving in the same shimmering subspace portal flash seen during Stargate transit—and march in to attack everything built around the gate. Every restored Stargate and railhead therefore requires fortified perimeter defenses, ammunition supply, and automated repairs to stay online.

## Indestructible ancient ruins, destructible player gates

- **Ancient Fulgoran gates cannot be permanently lost:** Unrestored ancient ruins are **indestructible**, ensuring a wandering Vulcanus demolisher, biter wave, or Mechanoid reclamation raid can never erase a mandatory campaign objective. If a restored ancient gate is overwhelmed and destroyed during an attack, it collapses back into its ruined state—severing transit until repaired while preserving all cleared garrison progress, recovered databanks, and campaign milestones.
- **Player-crafted gates follow standard mortal rules:** Once all eight ancient gates are restored and player-craftable Stargates are unlocked, any new gates manufactured and placed by the player behave like standalone Stargates—they **can be permanently destroyed** if left undefended, leaving only scorched remnants.

## Design pillars

- **Curiosity anchored on Fulgora:** Stepping from Nauvis straight onto Fulgora grounds the gate network in Space Age's own ancient-ruin planet and turns Fulgora into a natural central hub.
- **Eight meaningful expeditions, lasting defense:** Four hub-and-spoke pairs touch every planet once on the outer rim and four times across Fulgora's islands, transitioning cleanly from expeditionary assault into fortified perimeter defense against recurring subspace raids.
- **Early rail logistics, earned full mastery:** Activating the first Nauvis–Fulgora link unlocks interplanetary rail through hardwired ancient gates immediately, while restoring all eight gates unlocks freely targetable player-crafted Stargates.
- **A factory-scale finale:** Orbital manufacturing, deep-space warp flight, fortified interplanetary railways, and a candidate navigational coordinate puzzle converge on one definitive journey home.
