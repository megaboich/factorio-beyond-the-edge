# Beyond the Edge: Homecoming Journey — development plan

**Status:** Documentation only. The mod has no `info.json` and is not enrolled in the build. **Updated:** 2026-11-30.

[VISION.md](VISION.md) describes the player experience. This plan covers how to build it: campaign state, site placement, hardware and databank progression, assembly of the Inter-Stellar Stargate, the coordinate dialer, and the APIs the sibling mods must provide. Enemy combat belongs to [Mechanoids](../mechanoids/PLAN.md), and gate transport belongs to [Stargate](../stargate/PLAN.md). All numbers here are candidates until prototypes and playtests confirm them.

## 1. Identity, dependencies, and ownership

The planned mod is `bte-homecoming-journey`, titled `Beyond the Edge: Homecoming Journey`. It hard-requires every sibling and has no standalone mode. Minimum sibling versions are set once their integration APIs exist.

| Dependency | Role in the campaign |
| --- | --- |
| `base >= 2.1.0`, `space-age >= 2.1.0` | Engine and expansion |
| `bte-spacelab` | Orbital production of fuel, ammunition, coolant, and science |
| `bte-warp-drive` | Detection of the first Nauvis signal, the tachyon research bonus, and deep-space travel |
| `bte-mechanoids` | Guardian units, fixed garrisons, and recurring raids |
| `bte-stargate` | Gate construction, capacitor power, travel, locked links, and train stations |

Each mod owns a clear part of the campaign:

- **Homecoming** owns the discovery triggers and the eight ancient gate sites with their fixed links. It checks each site for solid ground and gates the story and restoration steps. It also owns the four hardware segments, the four databanks, the **Fulgoran Codex and coordinate dialer** window, the **Inter-Stellar Stargate** and its surplus charging, the Shattered Planet route check, and the victory state.
- **Mechanoids** owns unit behaviour, garrison rosters, the record of which garrisons are cleared, and raid spawning.
- **Stargate** owns the `14×14` gate buildings, material delivery, planetary power through `power_bank.lua`, safe transfers, pairing locks, and train passage. That includes handling trains safely when a gate collapses.

The mods talk only through versioned `remote` interfaces and custom events. No mod reads another mod's `storage` or loads assets from another mod's `__bte-<mod>__/` path. Installing Mechanoids and Stargate without Homecoming never switches on campaign rules.

| Without Homecoming | With Homecoming |
| --- | --- |
| Mechanoids guards rich resource deposits on Fulgora. | Mechanoids guards eight ancient gates across all five planets. Raids target one or two cleared gates about every 30 minutes. |
| Stargate progresses from an experimental kit to a random jump, then controlled pairs, then rail transit. | The Nauvis signal leads to `DB 1` and *Ruin Deciphering*, then a one-way jump to Fulgora that reveals its other three gates. Rail transit unlocks after the first return trip, player gates after all eight ancient gates, and the orbital finale follows. |
| Player gates pair freely after standalone research. | Ancient gates keep fixed Fulgoran partners and never appear as targets for player gates. They collapse into ruins when destroyed. Player gates unlock after all eight ancient gates are restored and can be destroyed permanently. |

## 2. Gate network, site placement, and encounters

### Network and progression rules

The Warp Drive's first successful jump reveals the `nauvis-to-fulgora` ruin far out on Nauvis. Clearing its garrison and inspecting it recovers **DB 1** and unlocks **Ruin Deciphering**. No ancient gate can be restored until that research is complete. A restored gate whose partner is still a ruin works only one way, because a ruin holds no power to send anyone back.

Arriving on Fulgora through `nauvis-to-fulgora` reveals **all three remaining Fulgoran gates at once**, so the outer planets can be visited in any order. The four Fulgoran gates hold the hardware segments, and the four outer gates hold the databanks:

| Site ID (label) | Fixed partner | Setting | Reward and unlock |
| --- | --- | --- | --- |
| `nauvis-to-fulgora` (**Nauvis→Fulgora**) | `fulgora-to-nauvis` | Distant Nauvis wilderness with a Mechanoid garrison | **DB 1: Lingua & Base-8 Codex** (`db-lingua-codex`). Unlocks *Ruin Deciphering*, which allows restoration and opens the Codex and gate blueprint. Arrival on Fulgora reveals its other three gates. |
| `fulgora-to-nauvis` (**Fulgora→Nauvis**) | `nauvis-to-fulgora` | Fulgoran island with lightning, oil seas, and Mechanoids | **HW 1: Primary Emitter Arc** (`primary-emitter-arc`) |
| `fulgora-to-vulcanus` (**Fulgora→Vulcanus**) | `vulcanus-to-fulgora` | Fulgoran island with room for a garrison and rails | **HW 2: Phase Stabilizer Arc** (`phase-stabilizer-arc`) |
| `vulcanus-to-fulgora` (**Vulcanus→Fulgora**) | `fulgora-to-vulcanus` | Lava basins, heavy Mechanoids, and nearby demolishers | **DB 2: Galactic Ecliptic Telemetry** (`db-galactic-ecliptic`). Unlocks *Galactic Plane Astrogation*. |
| `fulgora-to-gleba` (**Fulgora→Gleba**) | `gleba-to-fulgora` | Fulgoran island with room for a garrison and rails | **HW 3: Thermal Capacitor Arc** (`thermal-capacitor-arc`) |
| `gleba-to-fulgora` (**Gleba→Fulgora**) | `fulgora-to-gleba` | Pentapods and Mechanoids around spoilable supply lines | **DB 3: Interstellar Scale Metrics** (`db-interstellar-scale`). Unlocks *Star-Chart Scale Calibration*, which confirms the Fulgorans erased their destination. |
| `fulgora-to-aquilo` (**Fulgora→Aquilo**) | `aquilo-to-fulgora` | Fulgoran island with room for a garrison and rails | **HW 4: Subspace Anchor Arc** (`subspace-anchor-arc`) |
| `aquilo-to-fulgora` (**Aquilo→Fulgora**) | `fulgora-to-aquilo` | Frozen Aquilo island with a Mechanoid garrison | **DB 4: Phase Offset & Checksum Data** (`db-phase-checksum`). Unlocks *Final Astrogation & Matrix Lock*. |

Two Stargate upgrades are optional. Neither blocks the databank research, and space platforms stay a full alternative:

- **Rail transit:** The first return trip through any restored ancient pair unlocks `bte-stargate-rail-transit` for research. It enables **Train station** mode on ancient gates while their **Paired gate** setting stays locked. A train between two outer planets crosses two gates, changing at Fulgora.
- **Player gates:** Restoring all eight ancient gates unlocks `bte-stargate-experimental-gates` and `bte-stargate-controlled-jumps`. Player-built gates can then pair freely with each other.

The Warp Drive needs a versioned first-activation event and query. On existing saves, drives that already jumped are found on configuration change, idempotently. The player never has to repeat the first jump, and the Warp Drive science bonus is never applied twice.

### Site placement and encounters

1. **Seeded, bounded search:** Candidate positions come from `(map_seed, planet, site_id)` and lie a few thousand tiles beyond every player settlement, not only `(0, 0)`. The search runs in small batches and logs a diagnostic if no position qualifies. It never overwrites player structures. Sites are charted and marked only when revealed, not all at install.
2. **Solid ground around every gate:** On all five planets, each site needs enough contiguous land around the `14×14` gate for its garrison, raid landing zones, defenses, and a rail approach. Fulgora gets no artificial stepping stones, because vanilla [Rail support foundations](https://wiki.factorio.com/Rail_support_foundations_(research)) already cross deep oil. Aquilo gets no enlarged shelf or heat warnings, because players reach this stage with an Aquilo base and Mech Armor.
3. **Garrisons, raids, and peaceful mode:** Homecoming sends Mechanoids each garrison's roster and a safe zone around the arrival point. Kills by native enemies count, and a garrison never refills after a retreat or reload. Once a site is cleared, Mechanoids sends a raid about every 30 minutes to one or two cleared gates, arriving in a portal flash. With enemies disabled, the security step is skipped and restoration works as usual.

## 3. Restoration, durability, and planetary power

- **Separate state:** Homecoming tracks each site through `hidden → discovered → secured → deciphered → restored`. Stargate tracks construction and live power. Ancient gates use their own Fulgoran art on the same `14×14` rail-aligned footprint as player gates.
- **Durability:** Unrestored ancient anchors are indestructible, so demolishers and raids cannot remove them, and they cannot be mined (`minable_flag = false`). A destroyed restored gate collapses back into a repairable ruin. It keeps its site ID, cleared garrison, recovered rewards, and unlocked research. Stargate finishes or reroutes any train in transit and raises an alert. Player gates follow the standard Stargate destruction rules.
- **Restoration materials:** Restoration reuses Stargate's material delivery. Partial deliveries are kept, each stage is consumed once, and repairing a collapsed gate never awards its reward again. The candidate bill for each ancient gate:
  - *Frame:* 400 steel plates, 200 tungsten plates, 80 low density structures
  - *Phase hardware:* 200 superconductors, 40 supercapacitors, 40 quantum processors
  - *Control and repair:* 100 processing units, 200 electronic circuits, 100 repair packs
- **Planetary power:** Ancient gates run on Stargate's `power_bank.lua`, with a `10 GJ` capacitor, `1 GW` of upkeep while open, and adaptive draw from spare power ([`docs/power.md`](../docs/power.md)). Any campaign-specific figures pass through Stargate's API rather than a second power ledger.

## 4. Hardware, databanks, research, and the Fulgoran Codex

- **Hardware segments:** Each of `primary-emitter-arc`, `phase-stabilizer-arc`, `thermal-capacitor-arc`, and `subspace-anchor-arc` has a tracked identity and revision. A lost or destroyed segment can be reissued at its cleared Fulgoran site, and copies never count twice.
- **Databanks:** Decoding `db-lingua-codex`, `db-galactic-ecliptic`, `db-interstellar-scale`, or `db-phase-checksum` adds its entry to the **Fulgoran Codex** for good, even if the item is lost later.
- **Research:** Campaign technologies use the `bte-homecoming-journey-*` prefix. The four databank researches are independent once their databanks are recovered. They can run in parallel in any lab, on a planet or in orbit, and the Warp Drive tachyon bonus applies to all of them.

| Technology | Becomes available when | Candidate cost |
| --- | --- | --- |
| **Ruin Deciphering** (`DB 1`) | `nauvis-to-fulgora` is inspected. Required for restoration; opens the Codex, base-8 numerals, gate blueprint, and power estimate. | 10,000 units |
| **Galactic Plane Astrogation** (`DB 2`) | `vulcanus-to-fulgora` is cleared. | Set in H2 or H4 |
| **Star-Chart Scale Calibration** (`DB 3`) | `gleba-to-fulgora` is cleared. | Set in H2 or H4 |
| **Final Astrogation & Matrix Lock** (`DB 4`) | `aquilo-to-fulgora` is cleared. Can finish during the voyage. | 1,000,000 units, tuned against the voyage |
| **Inter-Stellar Stargate Integration** | `DB 1` is decoded and the first hardware segment is recovered. Unlocks placing and merging the segments. | 100,000 units |

- **Fulgoran Codex and coordinate dialer:** The Codex also translates the Fulgoran inscriptions the player finds, word by word as databanks are decoded. The script, its base-8 numerals, and what each databank teaches are specified in [docs/fulgoran-language.md](docs/fulgoran-language.md), with the 2,000 most frequent words in [docs/fulgoran-dictionary.md](docs/fulgoran-dictionary.md). The dialer converts the black box's home star reading into Fulgoran lock coordinates. Each databank supplies one step: base-8 glyphs (`DB 1`), galactic inclination (`DB 2`), distance units and a spectral filter (`DB 3`), and the phase offset, stellar drift, and checksum (`DB 4`). The puzzle is seeded per save and has exactly one solution. It works in every language. A wrong entry returns a specific message, such as an axis mismatch, scale overflow, drift error, or checksum failure, and never costs progress.

## 5. The Inter-Stellar Stargate and the Shattered Planet finale

1. **Placing and aligning the segments:** The four arc buildings are `bte-homecoming-journey-orbital-emitter-arc`, `bte-homecoming-journey-orbital-stabilizer-arc`, `bte-homecoming-journey-orbital-capacitor-arc`, and `bte-homecoming-journey-orbital-anchor-arc`. They travel by rocket and can be placed only on space platforms. Asymmetric conduits and orientation markers show how they fit around a clear central opening, with a candidate combined footprint of `24×24`. Geometry is checked when an arc is built, rotated, mined, or destroyed, never every tick. A `LuaRendering` preview shows matching joints and any blocked tiles in the opening.
2. **Merging the gate:** When all four segments align around a clear opening on one platform, a button in the GUI replaces them in one step with `bte-homecoming-journey-interstellar-stargate` and its internal capacitor. The merged state is stored so that platform damage can be recovered cleanly. All four segments come from Fulgora, so the gate can be merged and launched while `DB 1–4` research is still running.
3. **Route check:** The gate qualifies inside the final **1%** (`40,000 km`) of the `4,000,000 km` route between the Solar System Edge and the Shattered Planet, read from `LuaSpacePlatform.distance`. `shattered-planet` has `fly_condition = true`, so the check must work while flying through, without parking, and must not miss the window at warp speed.
4. **Charging from spare power:** The capacitor size is tuned against a flagship with **about twelve fusion reactors** running railguns, laser and tesla turrets, Space Lab ammunition and fuel production, and the Warp Drive (milestone `H3.5`). Inside the tachyon zone, the gate draws spare grid power plus a modest maintenance load, using the same rules as `power_bank.lua`, so weapons and propulsion keep priority. The HUD shows the remaining route window, stored energy against the target, current draw, and coordinate lock status. Leaving the zone or draining the bank resets only the charge.
5. **Victory:** Completion is recorded once, when the charge and the coordinate lock both succeed inside the zone. `game.set_game_state` (`game_finished`, `player_won`, `can_continue`) must be tested on a save that already won vanilla *Space Age*, so play can continue afterwards.

## 6. Runtime architecture and sibling APIs

`control.lua` registers filtered events directly, and all mutable state lives in this mod's `storage`. Names use `bte-homecoming-journey-*` for prototypes, `bte_homecoming_journey_*` for GUI elements, and `__bte-homecoming-journey__/` for assets. Planned modules:

- `scripts/campaign.lua`: the story state machine, research gating, and reconciliation on configuration change
- `scripts/sites.lua`: seeded placement, solid ground checks, and indestructible ancient anchors
- `scripts/relics.lua`: hardware segment identity, revision, and reissue, plus databank unlocks
- `scripts/codex.lua`: Codex entries, the seeded black box reading, and dialer validation
- `scripts/finale.lua`: the alignment preview, segment merge, route check, gate charging, and victory
- `scripts/integrations.lua`: versioned wrappers for sibling APIs, which fail with a clear error when an API is missing or too old
- `scripts/gui.lua`: the campaign status window, the Codex and dialer window, and the gate assembly and charging HUD

Each sibling must provide:

- **Warp Drive:** a first-activation event and a query for drives that already jumped.
- **Stargate (`S4`):** Registration and queries for ancient gate anchors and their power figures. A lock on the **Paired gate** picker, with ancient gates hidden from player gate targets, while **Train station** mode stays available once `bte-stargate-rail-transit` is researched. Unlock hooks for rail transit (first return trip) and player gates (all eight ancient gates restored). Clean train completion or rerouting, with an alert, when an ancient gate collapses. Events for completed construction and transfers.
- **Mechanoids (`M3`):** Idempotent garrison registration and clearance queries on all five planets. Safe zones around arrival points. Raids about every 30 minutes against one or two cleared gates. No duplicate standalone encounter at a campaign site.
- **Space Lab:** Its normal prototypes and recipes. It needs no runtime API unless a concrete need appears.

## 7. Milestones and validation

| Milestone | Goal | Exit criterion |
| --- | --- | --- |
| **H0** | Contracts | Dependency metadata, Stargate `S4` (locked pairs, rail and player gate hooks, safe train collapse), and Mechanoids `M3` are agreed. |
| **H1** | First Fulgora link | The Warp Drive signal leads to `nauvis-to-fulgora`. Clearing it yields `DB 1` and *Ruin Deciphering*. Restoration opens the one-way jump, which reveals the other three Fulgoran gates. Restoring `fulgora-to-nauvis` yields `HW 1`, and the first return trip unlocks optional rail transit. |
| **H2** | Eight-gate network | All eight sites are placed on solid ground across five planets and can be finished in any order. All hardware and databanks are recoverable. Raids run with safe train collapse, and player gates unlock after all eight gates. |
| **H3** | Orbital finale | Segment alignment and merging, the Codex and dialer, the Shattered Planet fly-through check, gate charging, victory, and continued play all work. |
| **H3.5** | Flagship benchmark | A playtest flies a flagship with about twelve fusion reactors along the full route under combat and Warp Drive load. The results set the capacitor size, maintenance load, and charge time. |
| **H4** | Release | Pacing of the voyage against the research, rail against space platform logistics, generated art and audio, `README.md`, and `tests/prototypes.py` are done. |

Validation needs the following:

- `tests/run-prototype-tests.sh` must load Homecoming with its full dependency set and reject it when a sibling is missing. It must also keep testing each sibling alone and Mechanoids with Stargate but without Homecoming.
- Runtime tests cover seeded placement, garrison persistence, raids, peaceful mode, gate collapse with trains inside, segment loss and reissue, alignment and merging, dialer messages, fast fly-through with interrupted charging, and continuing a save that already won vanilla *Space Age*.
- A visible client checks the GUIs, the alignment preview, and arrival layouts.

## 8. References and open decisions

- **References:** [Stargate plan (`S4`)](../stargate/PLAN.md), [Mechanoids plan (`M3`)](../mechanoids/PLAN.md), [power bank](../docs/power.md), [Warp Drive runtime](../warp-drive/control.lua), [development rules](../AGENTS.md), and the Factorio API for [`LuaSpacePlatform.distance`](https://lua-api.factorio.com/latest/classes/LuaSpacePlatform.html#distance) and [`LuaGameScript.set_game_state`](https://lua-api.factorio.com/latest/classes/LuaGameScript.html#set_game_state).
- **Open decisions:** The gate's capacitor size and maintenance load, after `H3.5`. The dialer's exact formulas and messages. The ancient restoration bill compared with the cost of a player gate. Recovery of hardware segments when a platform is destroyed. How the player physically steps through the final portal. Rules for multiple forces.
- **Next step:** Implement the Stargate `S4` hooks while Mechanoids builds `M0` independently.
