# Beyond the Edge: Stargate — Backlog and Future Scope

The [manual](README.md) and [technical references](docs/) describe the current mod. This plan lists only proposals that are not implemented.

## 1. Player backlog

**Asked** counts requests after the 0.1 launch on YouTube through 2027-01-02, and on the Mod Portal and Reddit through 2026-12-12. It also includes one Reddit comment on 0.2.0 and one Mod Portal discussion, both read on 2027-01-02.

### Later proposals

- **Opening without the burst** (1, with 19 upvotes on Reddit). A late research lets a gate open gently. A checkbox in the gate window turns it on for each gate, so players who like the burst can still finish all research. The **Deadly opening burst** map setting stays.
- **Limit active connections instead of gates** (3). Players could build several gates on a planet, but only one could be active at a time. This could replace the limit of one gate per planet or become a separate map setting.
- **LTN routes through gates on the same planet** (1). Trains can already use such gates in their own schedules, but the LTN integration adds gates only to deliveries between planets.
- **Opening cost and upkeep** (7). Opening cost could scale with distance. One player suggested 10 GW upkeep instead of 1 GW.
- **Travel volume setting.** Consider a separate setting only if more requests come in after the quieter crossing sounds of 0.2.0.
- **Optional auto-sleep** (1). Consider a built-in idle timer as a convenience. Leave it off by default. The `L` signal already covers circuit-controlled shutdown.

### Dialing visuals (deferred)

| # | Item | Asked | Notes |
| --- | --- | --- | --- |
| 1 | **Turning inner ring and chevrons** | 12 | The ring turns and the chevrons lock one by one while dialing, with a matching sound. Many upvotes on Reddit. Fits circuit dialing and the ancient gates of Homecoming Journey best. One player prefers the current look, without the show's symbols. |
| 2 | **Entry ramp** | 1 | A ramp in front of the ring, so cars do not drive over the lip. |
| 3 | **Other orientations** | 3 | Entry from the sides or the top. The current angle relies on the ring hiding wagons while they pass, so other angles do not look right. Low priority. |

## 2. Integrations

- **Space Exploration recipes** (asked twice). With SE installed, the kit and the site use SE materials:
  - Kit: 16 naquium processors, 4 naquium tessaracts, 10 holmium solenoids, 8 efficiency modules 6, and 100 refined concrete.
  - Site: 300 naquium plates, 200 aeroframe scaffolds, 200 heavy composites, and 200 superconductive cables.
  - Research needs deep space science 4. No arcospheres.
  - Needs checking: the SE 0.7 item names and emergency landings in SE orbits and asteroid fields.
- **Project Cybersyn** (1): LTN and Cybersyn 2 are supported ([README](README.md#logistic-train-networks), [`docs/logistic-trains.md`](docs/logistic-trains.md)). The original Project Cybersyn has no API for surface connections added by another mod, but a first test delivery through the gates worked, so support looks possible. The player who asked has since moved to Cybersyn 2. No date.

## 3. Ideas under evaluation

Mentioned by players, not yet decided. Ordered by demand.

- **Incoming visitors** (3): gates nobody dialed open from outside and bring hostile forces.
- **Ancient gates to find and repair** (1): a pair of gates already stands on two random planets. Players find them before they can research and build their own. [Homecoming Journey](../homecoming-journey/PLAN.md) plans five ancient gates, one per planet. Needs deciding: whether the standalone mod gets its own version.
- **Gates on space platforms** (1): a setting that ignores the gravity limit. Trains on platforms would need another mod.
- **Interactive client spot checks** in a live client window:
  - Cutscene skipping with several riders.
  - Spidertron leg settling on crowded pads.
  - Grid snapping for blueprints and the cursor.

  Automated screenshot probes are documented in [`docs/testing.md`](docs/testing.md#seeing-what-is-drawn).

### Won't do

- A protective iris. The gate design should stay distinct from the TV series.
- A smaller gate that is only a ring (1). The gate must fit two tracks, and its ring must cover a whole wagon for a smooth crossing.
- Demolishers crossing gates (1). They are very long and move partly underground. The gate would have to be gigantic and turn to face them.
- Biters that freeze into statues on Aquilo (1, with 12 likes).
- Creatures from different planets fighting each other (1).
- Combat robots following a player through a gate, logistic robots crossing gates, or pollution passing through.
- Promethium fuel (2). Gates run on electricity alone.

## 4. Homecoming Journey integration boundary (`S4`)

This work is owned jointly with [Homecoming Journey](../homecoming-journey/PLAN.md) once the campaign mod is implemented. `bte-stargate` stays standalone. It has no hard dependency on [Mechanoids](../mechanoids/PLAN.md), Warp Drive, Space Lab, or Homecoming Journey.

- **Versioned `remote` interface and custom events:**
  - Register the five campaign-owned ancient gate anchors (one per planet), including unrestored `0 W` one-way receivers, by a stable ID owned by the caller. Registration is idempotent across reloads.
  - Configure campaign gate power profiles and address discovery without reading or changing the private `storage` of `bte-stargate`:
    - Filter undiscovered ancient gates out of the **Destination** picker and circuit `G` addresses until the campaign reveals them, while allowing discovered ancient gates to dial each other freely.
    - Exclude player-crafted gates from targeting ancient gates unless enabled by campaign progression, and keep ancient sites separate from the standalone surface gate limit until player gates unlock.
    - Allow **Train station** mode, **Duplex mode**, **Circuit control**, and **Operating time** upgrades on restored ancient gates once researched.
    - Keep enforcing energy, collision, and train transfer safety checks.
  - Support campaign technology gating hooks:
    - Unlock the Stargate upgrade researches after the first completed return trip between restored ancient gates, without waiting for `bte-stargate-experimental-gates`.
    - Keep `bte-stargate-experimental-gates` (craftable player gates) and `bte-stargate-multiple-gates` locked until all five ancient gates are restored.
  - Handle a campaign gate collapsing back to ruin while trains are active. This can happen during a Mechanoid reclamation raid. Any train in transit must finish or reroute without orphaned carriages or broken station state, and a clear alert fires.
  - Emit events and query hooks for completed construction, player transfer, and train transfer.
- **Ancient gate art (`tools/sprites/`):**
  - A separate 3D model and generated sprite sheets for the five ancient planetary gates of Homecoming Journey, combining precursor ring geometry with Fulgoran control hardware on the same `14x14` rail-aligned footprint.
