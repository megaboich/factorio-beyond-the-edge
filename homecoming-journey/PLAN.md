# Beyond the Edge: Homecoming Journey — development plan

**Status:** documentation-only placeholder. **Restructured:** 2026-11-12.

[VISION.md](VISION.md) preserves the former Stargate campaign vision. This plan owns story/content/orchestration, not duplicate implementations of [Mechanoids combat](../mechanoids/PLAN.md) or [Stargate transport](../stargate/PLAN.md). Candidate budgets, timings, APIs, and encounter behavior still require prototypes and playtests.

## 1. Identity, hard dependencies, and ownership

Planned identity: `bte-homecoming-journey`, title `Beyond the Edge: Homecoming Journey`.

Required installation:

| Dependency | Role |
| --- | --- |
| `base >= 2.1.0`, `space-age >= 2.1.0` | Game and expansion |
| `bte-spacelab` | Orbital production and research infrastructure |
| `bte-warp-drive` | Opening detection, tachyon-assisted research, deep-space travel |
| `bte-mechanoids` | Guardian prototypes, finite initial garrisons, and recurring reclamation raids |
| `bte-stargate` | Construction, powered player travel, connections, and train passage |

All four family dependencies are **hard**, not optional. Read their actual versions from their metadata when implementing; declare supported minimum versions after integration contracts exist. No standalone campaign fallback. These directories remain placeholders without `info.json`; do not advertise them as installable.

Homecoming owns discovery signals, eight ancient site identities/layouts (four on Fulgora paired one-to-one with Nauvis, Vulcanus, Gleba, and Aquilo), fixed hub-and-spoke ancient-network topology, inspection/deciphering, restoration requirements, databanks and artifacts across the eight sites, unlock gating for player-craftable Stargates after all eight ancient gates are active, optional final navigation puzzle, campaign research/balance, Massive Space Gate, route qualification, and ending.

Mechanoids owns enemy behavior/rosters. Stargate owns gate companions, construction accounting, operational power, transfer safety, pairing/connection enforcement, and train sessions. Homecoming requests and queries these capabilities; it does not reach into private `storage`, share Lua files across packages, or copy their implementations.

## 2. Campaign versus standalone progression

The campaign's ancient ruins are not Stargate's immediate standalone experimental kit route. Ancient gates get their own Fulgoran-style art on the same 14x14 footprint as Stargate's modern gate, so ancient and player-built gates stay rail-grid compatible. The family mods retain useful independent play; installing Homecoming deliberately structures gate progression around restoring the Fulgoran network first.

| Without Homecoming | With Homecoming |
| --- | --- |
| Mechanoids guards massive resource deposits on Fulgora (finite garrison + recurring warp-in raids) | Campaign requests Mechanoid garrisons + post-clearance ~30 min warp-in raids at eight authored ancient gate sites across all five planets |
| Stargate: experimental research → kit/material assembly → random first jump → controlled pairs → trains | Ancient Nauvis discovery → one-way jump to Fulgora → restore first pair (unlocks **Stargate Rail Transit**) → restore all 8 ancient gates → unlock player-craftable Stargates → orbital homecoming |
| Player-built gate pairs available directly via research | Ancient Fulgoran gates allow **Train station** mode once researched, keep immutable fixed pairings, and cannot be targeted by player gates; player-craftable gates unlock after all 8 ancient gates are restored |
| Standalone construction/research/power tuned for accessibility | Ancient gate budgets and enormous capstone tuned for full-family endgame |

**Coexistence of ancient and player-crafted gates:** In campaign mode, activating the **first restored ancient gate pair** (`nauvis:spoke` ↔ `fulgora:nauvis_hub`) unlocks **Stargate Rail Transit** for research so restored ancient gates can be switched into **Train station** mode in their GUI while their **Paired gate** destination stays permanently locked. Standalone player-craftable Stargate kits remain gated behind restoring and activating **all 8 ancient Fulgoran gates**. Ancient gates keep locked Fulgoran pairings (4 on Fulgora ↔ 1 each on Nauvis, Vulcanus, Gleba, and Aquilo) and never appear as selectable targets for player-built gates; ancient ruins are indestructible (collapsing back to a repairable ruin if destroyed), whereas player-crafted gates unlocked afterward can pair freely with other player-crafted gates and can be permanently destroyed like standalone Stargates. Ensure existing saves migrating into or out of campaign state are handled cleanly without silently deleting player-built gates.

Installing only Mechanoids + Stargate does not trigger a campaign, delay kit crafting, populate five planets with campaign encounters, or add victory prerequisites.

## 3. Discovery and eight-gate Fulgoran hub network

Warp Drive's **first successful activation reveals unusual tachyon activity on Nauvis**, in a distant unexplored region. Inspecting the secured ruin enables paid **Ruin Deciphering** research. Restoration then accepts high-tech components and powered commissioning.

Initial normal progression: **Nauvis → Fulgora**. Stepping through the restored Nauvis gate is a genuine one-way commitment onto a distant Fulgoran island beside its unpowered, unrestored partner ruin guarded by Mechanoids—there is no artificial emergency/prepaid return reserve on unrestored ruins (Factorio's normal respawn and autosaves handle unprepared deaths). Restoring and activating that first Fulgoran receiver establishes two-way transit, unlocks **Stargate Rail Transit** for research, and reveals the remaining **three ancient hub gates on Fulgora**, each hardwired to one of the remaining worlds (**Vulcanus**, **Gleba**, and **Aquilo**), for **8 ancient gates total (4 fixed pairs)**:

| Fixed pair | Hub site (Fulgora) | Spoke site | Reward focus |
| --- | --- | --- | --- |
| Pair 1 | `fulgora:nauvis_hub` | `nauvis:spoke` | Initial deciphering, Fulgora hub map & network records |
| Pair 2 | `fulgora:vulcanus_hub` | `vulcanus:spoke` | Databanks + structural/containment artifact |
| Pair 3 | `fulgora:gleba_hub` | `gleba:spoke` | Databanks + biological/synchronization artifact |
| Pair 4 | `fulgora:aquilo_hub` | `aquilo:spoke` | Databanks + cryogenic/phase artifact; completing all 8 unlocks player-craftable Stargates |

Stable IDs such as `nauvis:spoke` and `fulgora:nauvis_hub` are record keys, not prototype names. Location seeds persist through reload, damage collapse, and repair. Each of the 8 sites provides databanks and/or artifacts driving gradual research progress toward the Massive Space Gate.

Because every ancient spoke terminates on Fulgora, **any ancient-network route between non-Fulgora planets (such as Vulcanus → Nauvis or Nauvis → Aquilo) traverses two gate hops via Fulgora's island railway**, naturally making Fulgora an interplanetary logistics hub until all 8 gates are restored and player-craftable gates unlock.

### Warp integration and existing saves

Warp Drive currently has a test-only interface, not a production discovery API. Add a supported versioned activation event/query in its own mod before relying on it; hard dependency does not grant access to private state. Reconcile already-activated drives/eligible existing forces on configuration changes, deduplicate detection, and do not require a previously completed first activation to occur again. Exact late-game eligibility and current vanilla research IDs require resolved-prototype checks.

Its existing general-science bonus can accelerate eligible paid research under the detector's normal rules. Never apply the bonus a second time, bypass pack consumption, or change Warp Drive's research-routing implementation from campaign code.

## 4. Site generation, environments, and encounters

Deterministic bounded placement jobs:

1. Derive candidate sequence from map seed, planet, role; persist job progress.
2. Search distant uncharted locations outside established infrastructure, accounting for multiple settlements rather than only `(0, 0)`.
3. Generate footprint and approaches, validate terrain, safe arrival, restoration space, and practical access.
4. Reject player construction or incompatible terrain; never erase a factory to force a site.
5. Commit location/identity once, request gate site from Stargate and encounter from Mechanoids idempotently.
6. Chart the intended area and create force marker; do not generate all eight encounters on installation.

Candidate distance starts a few thousand tiles from settlement, adjusted by map settings/exploration; bounded batches and no-valid-location diagnostics prevent infinite searches. Preserve committed IDs across cross-mod retries.

| Planet | Sites | Encounter / restoration identity | Databank / artifact theme |
| --- | --- | --- | --- |
| Nauvis | 1 spoke | Biters nearby and Mechanoid perimeter; learn inspection/materials/startup | Initial address / Fulgora coordinates |
| Fulgora | 4 hubs | Large enough ruin islands, lightning, Mechanoid garrisons, central interplanetary rail interchange | Hub records, phase / resonance databanks |
| Vulcanus | 1 spoke | Lava-separated terrain, strong Mechanoids, nearby demolisher territory | Structure / containment |
| Gleba | 1 spoke | Pentapod pressure and Mechanoid garrison, several approaches, spoilable logistics | Synchronization / living signal |
| Aquilo | 1 spoke | Generated contiguous landmass / ice shelf around the ruin supporting its Mechanoid garrison, heat-pipe routing, rail approaches, and raid landing zones | Thermal balance / control |

Mechanoids defend all eight ancient gate ruins across every planet, including Fulgora and Aquilo (on Aquilo, site generation must lay down solid ground / ice shelf around the gate rather than placing an unguarded ruin over open ammonia ocean). Do not assume controlled demolisher spawning; ancient anchors must survive demolishers. Coordinate lightning/heat policy for actual gate companions with Stargate; mobile enemy environmental checks belong to Mechanoids.

Pass compositions/exclusion geometry to Mechanoids; query completed placement plus no surviving resident guards before marking initial clearance. Native kills count, and standing garrisons do not silently refill on reload or retreat. Arrival pads lie outside initial firing envelopes. Once a site's resident garrison is cleared, Mechanoids' recurring raid scheduler becomes eligible to target it: on a randomized **~30-minute** cadence, reclamation squads warp into open ground at standoff distance from **1 or 2 cleared ancient gates at a time** (using the Stargate portal-shimmer visual) and receive attack commands against structures around the corresponding gate(s). Ordinary factory combat and perimeter turret defenses remain valid. Campaign databanks and artifacts are site rewards, never random corpse loot.

Peaceful/enemies-disabled direction: disabled security with a restoration objective rather than a compulsory ambush. Final policy must agree with Mechanoids' standalone setting behavior. Do not conflate this campaign's eight ancient sites with standalone Fulgoran encounter density.

## 5. Restoration, damage, and campaign power

Campaign progress and gate operation are separate:

```text
hidden -> discovered -> secured -> deciphered -> restored
```

Homecoming records the story states; Stargate records actual construction and operational readiness. Losing power does not erase knowledge. **Ancient Fulgoran anchors are indestructible and unmineable**: restored ancient machinery can collapse back to a repairable ruin when heavily damaged, retaining site identity, clearance, deciphering, and databank/artifact credit. **Player-crafted Stargates** (unlocked only after all eight ancient gates are restored) follow standard standalone mortality and **can be permanently destroyed**. Prevent mining with the current API (`minable_flag`, not read-only `minable`); verify against the supported engine. Decide whether Homecoming owns the ancient anchor entity while Stargate owns machinery, with explicit removal/rebuild contracts.

Use Stargate's material-fed assembly, not duplicate inventory logic. Secure → inspect/decipher → structural delivery → phase hardware → powered calibration. Inherited **candidate campaign bill per ordinary ancient gate**:

| Stage | Candidate budget |
| --- | --- |
| Frame | 400 steel plates, 200 tungsten plates, 80 low-density structures |
| Phase hardware | 200 superconductors, 40 supercapacitors, 40 quantum processors |
| Control/repair | 100 processing units, 200 electronic circuits, 100 repair packs |

Not standalone kit costs and not final balance. Prototype with cheap fixtures. Preserve partial materials, consume each stage once, define damage recovery/refunds without duplication, and never replenish defenders or re-award an artifact because a terminal was rebuilt.

Power targets retained from the original vision:

| Operation | Target / inherited candidate |
| --- | --- |
| Ancient planetary activation | **1 GW** charging target; candidate **30 GJ** activation charge |
| Operating reserve | Candidate **1 GJ** |
| Active ancient gate | **500 MW** per gate; manual offline state avoids active upkeep |
| Orbital activation | **10 GW**, candidate **120 seconds** in valid route band |

At full charge, 31 GJ takes 31 seconds at 1 GW; 1 GJ covers 2 seconds at 500 MW. Pair upkeep is 1 GW; eight always-active ancient gates draw 4 GW. Orbital pulse is 1.2 TJ plus platform demand. Interpret startup as charging rate initially, not a verified hard supply threshold. Durations/reserves remain provisional.

Stargate implements actual per-gate joule accounting through its power bank; unrestored ancient receivers are unpowered arrival endpoints only and provide no prepaid return reserve. Homecoming supplies ancient gate profiles; the orbital device's distinct power reservoir belongs here. Test same-grid multiple gates rather than copying Warp Drive's one-drive-per-platform network statistics.

## 6. Artifacts, research, and industrial scale

Five distinct artifact identities, one per planetary archive. **First unique recovery enables Massive Stargate research; all five are required for construction.** Repeated recovery, stale items, or duplicate copies of one identity cannot count as different components.

Persist force-level discoveries, archive decoding, identity recovery, issuance revision, carried/deposited state, and incorporation. Physical items carry stable identity and revision; reissue at a decoded archive invalidates older copies. Construction deposits enter recorded escrow once. Lost corpses, discarded items, and gate/platform damage must have defined recovery without resetting paid research. Prototype ledger before physical sockets, but full campaign requires physical delivery of all five.

Proposed campaign technology namespace: `bte-homecoming-journey-*`, not the former combined plan's `bte-stargate-space-gate`/matrix/deciphering identifiers. Those were never implemented or published.

| Research | Availability | Inherited candidate budget |
| --- | --- | --- |
| Ruin Deciphering | First secured ruin inspected | 10,000 units |
| Ancient Network Stabilization, if needed | First restored ancient link | 25,000 units |
| Massive Stargate | First unique artifact recovered | 100,000 units |
| Tachyon Matrix Stabilization | Massive Stargate research complete | 1,000,000 units |

Stargate owns controlled-pair and rail technologies. In campaign mode:
- Activating the **first restored ancient gate pair** (`nauvis:spoke` ↔ `fulgora:nauvis_hub`) unlocks `bte-stargate-rail-transit` for research, enabling **Train station** mode selection in restored ancient gate GUIs while keeping **Paired gate** destination locked.
- Restoring and activating **all 8 ancient gates** unlocks player-craftable Stargate research (`bte-stargate-experimental-gates` / `bte-stargate-controlled-jumps`) so newly crafted player gates can select destinations freely among player gates.
Merely requesting a gate must not silently mark paid research complete. Exact pack lists/times and prerequisites remain open.

One million units take about 16.7 hours at 1,000 effective units/minute, or 100 minutes at 10,000. Twelve packs per unit would mean twelve million pack inputs before productivity. This is a pacing decision, not a decorative large number.

Tune against the complete factory loop: planetary production and Stargate trains, launch/platform logistics, Space Lab orbital industry, and Warp Drive's legitimate research assistance. Measure sustained science delivery, laboratory use, loading buffers, congestion, power, and capstone completion time under comparable capacity/modifiers. Players may choose gate trains plus conventional transport; completion checks research and construction, not a mandatory transport choice. Cheap developer fixtures must not dictate release ambition.

### Journal and exploratory navigation puzzle

Reading a databank records permanent force-level clues even if its item is lost. Across the eight ancient sites, databanks and artifacts gradually advance phase research, reveal the Fulgora hub topology, unlock player-craftable Stargates upon full 8-gate restoration, and supply spatial/rune clues for the orbital finale.

Exploratory finale puzzle (unsettled concept): a mathematical, geometric, or astrometric coordinate problem using Stargate-style Fulgoran rune symbols and hints recovered across the eight databanks, solved by the player to compute and lock the destination coordinates on the Massive Space Gate at the Shattered Planet. Ensure any seeded puzzle is deterministic, uniquely solvable from recovered clues, non-destructive on wrong attempts, and preserved across reloads and localization.

## 7. Orbital gate and homecoming

The Massive Space Gate is this campaign's platform-only device, not standalone Stargate's planetary gate or a claim that trains work on platforms.

1. Recover first artifact, research design, manufacture substantial frame/emitter/control components.
2. Recover remaining artifacts, ship materials and all five validated identities to a platform.
3. Complete assembly; a staged frame is unfinished until all components are incorporated exactly once.
4. Reveal **10 GW** and **far end of the Shattered Planet route** requirements; finish decoding/calibration and matrix research.
5. Reach the region, sustain activation, open the route to the engineer's original home, and conclude the campaign.

Validate the actual platform at runtime, not pressure alone. Candidate footprint **24 × 24 tiles**, subject to art and playtesting. Set component weight/stack/rocket compatibility so the device is actually shippable/buildable while preserving hub, propulsion, defenses, and cargo access.

### Route qualification

`shattered-planet` has `fly_condition = true`; do not require parking there. Inherited candidate region: final **1% of the actual Solar System Edge–Shattered Planet connection** nearest Shattered Planet (40,000 km on vanilla 4,000,000 km route).

Use connection endpoints and normalized `LuaSpacePlatform.distance`; do not confuse starmap radius with travel distance or assume distance always increases in travel direction. Verify endpoint order, fly-through, both travel directions (location-based initial proposal), and route completion in the engine.

Show distance/remaining window, required speed/time, delivered power/reserve, and pulse progress. The valid region must hold through the pulse. High-speed Warp Drive travel must not skip the region between samples. If a 120-second pulse cannot fit, adjust communicated speed/band/duration rather than require an impossible parked state. Brownout direction: short reserve-backed grace then reset pulse only; preserve artifacts/research/puzzle.

### Ending and persistence

Record force completion and tick exactly once; present a safe return to the original home, not just an energy achievement. Decide the actual passenger/homecoming interaction in a visible prototype: ordinary planetary walk-through assumptions do not establish platform travel behavior.

Keep the factory/network available for post-victory continuation. Test `game.set_game_state` (`game_finished`, `player_won`, `can_continue`) in a save that already won vanilla and continued. Preserve unrelated scenario state; campaign ledger/presentation can remain authoritative if replaying the standard victory screen is inappropriate.

## 8. Architecture and integration contracts

Proposed modules: `scripts/campaign.lua` (story/research), `sites.lua` (jobs/anchors/layouts), `artifacts.lua` (ledger/reissue), `journal.lua` (clues/puzzle), `integrations.lua` (explicit sibling contracts), `finale.lua` (orbital assembly/power/route/completion), `gui.lua` (campaign-facing controls). Keep direct event registration in `control.lua`; no generic dispatcher framework.

Persist schema, force campaigns, stable sites, placement jobs, artifact escrow, puzzle version, orbital records/pulse, and integration IDs in **this mod's** `storage`. Only reference/query sibling-owned gate and encounter IDs; no duplicate rosters, train sessions, or planetary power ledgers. Reconcile idempotently on configuration changes and after late/deduplicated events, not through broad per-tick scans. Force merges and surface deletion need explicit policies. Cooperative one-force first; competing-force ownership/artifact access remains open.

Required future contracts:

- Warp Drive: first-activation event and existing-activation query; no new research-bonus implementation.
- Stargate: register/query campaign sites/receivers, material/power profiles, locked-link policy (locking **Paired gate** selection in UI while permitting **Train station** mode once `bte-stargate-rail-transit` is researched), unlock hook for `bte-stargate-rail-transit` on first pair activation, and successful transfer/construction events.
- Mechanoids: idempotent encounter registration/query, resident-garrison-clear event, post-clearance ~30-minute portal-flash reclamation raids against 1–2 cleared gates, safe arrival exclusions, no duplicated standalone site at the same location.
- Space Lab: initially use its actual recipes/labs through normal gameplay; introduce no remote interface without a concrete integration need. Hard dependency does not mean every sibling needs a runtime API.

These are proposed contracts, not tools currently exposed by the mods. Handle missing/unsupported interfaces as explicit compatibility errors and declare minimum supported versions when real APIs exist. Never work around an absent API by reading another mod's state.

Campaign GUI shows inspection/restoration blockers, clearance, research, journal, artifacts, discovered network, and final construction/route/power progress. Stargate still owns transport UI and safety checks. Use `bte-homecoming-journey-*` names, `bte_homecoming_journey_*` GUI names, `__bte-homecoming-journey__/` assets; no cross-package graphics references. Generate art/audio through repository tools.

## 9. Milestones and validation

| Milestone | Exit criterion |
| --- | --- |
| H0 — Boundaries and APIs | Locked ancient pairs + post-8-gate player-craftable unlock contracts and dependency metadata planned |
| H1 — First Fulgora link | Warp activation → Nauvis garrison clear → inspect/research/restore → one-way Fulgora landing → clear/restore Fulgora hub (unlocks **Stargate Rail Transit** & reveals remaining 3 Fulgora hub gates) |
| H2 — Eight-gate network | All 8 persistent ancient sites (incl. Aquilo generated shelf), ~30 min portal-flash reclamation raids on cleared gates, databanks/artifacts, unlock of player-craftable Stargates |
| H3 — Orbital capstone | Shippable assembly, validated artifacts, real fly-through probe, optional navigation/symbol puzzle, 10 GW activation, homecoming and continuation |
| H4 — Industrial release pass | Complete family, Fulgora rail-hub and player-gate supply comparisons, final costs, persistence, generated assets/documentation |

H1 depends on tested Mechanoids encounter support and Stargate transfer/construction APIs, not yet on train implementation. Full release H4 includes Stargate's later train logistics. Neither independent mod must wait for the full campaign to be playable or releasable.

Prototype tests cover campaign entities/items, artifacts, recipes, technology availability/costs, surface constraints, locale, anchors, orbital geometry/power, and dependency-sensitive changes. Runtime fixtures use temporary saves/mod directories; recreating saves after helper edits is mandatory.

Required runtime/interactive matrix:

- First activation and qualifying existing save; repeated initialization, events, and integration retries.
- Site generation in generated/ungenerated and charted/uncharted areas (including Aquilo landmass/ice-shelf generation around its gate); same seed, bounded failure, no factory overwrite.
- Resident garrison placement/clear query, native kills, no mid-clearance refill, safe arrival outside initial firing range, and post-clearance ~30-minute portal-flash reclamation raids targeting 1–2 cleared gates; peaceful variant.
- Restoration consumption/refunds, damage back to ruin (including under reclamation raids), artifact duplication/loss/reissue, first-artifact research versus five-artifact construction.
- Ancient hub-and-spoke reachability through Fulgora, locked ancient pairings (non-targetable by player gates) with **Train station** UI enabled once `bte-stargate-rail-transit` is researched after first pair activation, unlock of player-craftable gates on 8th ancient restoration, and ancient collapse-to-ruin vs. player-gate destruction.
- Shared-grid power, one-way arrival at unpowered unrestored ruins, co-op arrivals, force merges, surface deletion, save/configuration changes.
- Fly-through endpoint orientation, fast approaches, valid-region duration, interrupted pulse, platform loss, existing vanilla win, and continuation.
- Sustained science/material throughput, train congestion/power and spoilage, research pacing with legitimate Warp bonuses and Space Lab production.

Test Space Age baseline, each independent mod alone, Mechanoids + Stargate without campaign, relevant optional combinations, and the complete dependency-valid Homecoming stack. Negative dependency checks should reject Homecoming with any required sibling missing; do not attempt to load it alone as though it were standalone. Update shared test tooling to understand dependency closures before enrolling Homecoming.

No gameplay implementation or Factorio validation has happened here. Prior technical research used official **2.1.24** docs; check installed engine/API floor during implementation. Keep visible checks for combat, controller/GUI, camera, lightning/heating, practical walking routes, and final homecoming. Headless results cannot substitute for them.

Implemented mechanics eventually live in `homecoming-journey/README.md` with matching tests/icons. Keep overview links in the root README, exclude plans/test helpers from packages, and add metadata/build enrollment only when loadable. Run `git diff --check`; leave changes unstaged.

## 10. Evidence and remaining decisions

- [Stargate plan](../stargate/PLAN.md): preserved player/energy/train safety and preservation matrix; the Rift Rail source map and pinned reference are in [Stargate's railway notes](../stargate/docs/railway.md#provenance).
- [Mechanoids plan](../mechanoids/PLAN.md): preserved candidate combat stats, resident-garrison and reclamation-raid bookkeeping, AI details, pinned Robot Army/Castra/AbandonedRuins references and licensing.
- [Warp Drive composition](../warp-drive/control.lua), [research/route calculation](../warp-drive/scripts/research.lua), [power](../warp-drive/scripts/warp.lua).
- [Platform distance](https://lua-api.factorio.com/2.1.24/classes/LuaSpacePlatform.html#distance), [game state](https://lua-api.factorio.com/2.1.24/classes/LuaGameScript.html#set_game_state), [vanilla planet/location source](https://github.com/wube/factorio-data/blob/master/space-age/prototypes/planet/planet.lua) (moving upstream source; recheck resolved prototypes).
- [Development rules](../AGENTS.md), [packaging](../make.sh), [prototype runner](../tests/run-prototype-tests.sh).

Highest-value open decisions: exact databank vs. artifact split across the 8 sites; existing-save first-activation detection; ancient restoration bill versus post-restoration player-crafted gate costs; peaceful/security policy; artifact recovery under platform loss; concrete design of the mathematical/geometric/symbol navigation puzzle; final-route activation window; actual homecoming interaction; competitive-force site ownership.

**Next campaign action:** settle the gate progression/coexistence contract while Stargate develops S0 and Mechanoids develops M0 independently.
