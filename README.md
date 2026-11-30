# Factorio: Beyond the Edge

**Beyond the Edge** is a collection of post-game mods for **Factorio: Space Age** that expand orbital industry, deep-space propulsion, and interplanetary transportation beyond the Solar System Edge.

Each mod is packaged, versioned, and playable independently. **Space Lab** and **Warp Drive** are released on the Factorio Mod Portal, **Stargate** is playable in standalone form in this repository, and two further expansions—**Mechanoids** and the all-family **Homecoming Journey** campaign—are in design.

| Mod | Status | Summary | Documentation |
| --- | --- | --- | --- |
| **Beyond the Edge: Space Lab** | Released | Expands asteroid chemistry and adds orbital biotechnology so space platforms can produce all 12 science packs in space. | [Space Lab manual](spacelab/README.md) |
| **Beyond the Edge: Warp Drive** | Released | Uses deep-space tachyon observations to research a subspace drive that accelerates platform travel along long routes. | [Warp Drive manual](warp-drive/README.md) |
| **Beyond the Edge: Stargate** | In development | Builds planetary gates that link surfaces for characters, vehicles, wildlife, and automated interplanetary trains. | [Stargate manual](stargate/README.md) |
| **Beyond the Edge: Mechanoids** | Planned | Introduces ancient mechanical guardians defending massive resource deposits and ruins, followed by periodic subspace reclamation raids. | [Mechanoids vision](mechanoids/VISION.md) |
| **Beyond the Edge: Homecoming Journey** | Planned | Combines all four mods into an eight-gate Fulgoran ruin network, four hardware relics, four encrypted databanks, and an orbital journey home. | [Homecoming vision](homecoming-journey/VISION.md) |

All mods target **Factorio 2.1** with the **Space Age** expansion.

## Beyond the Edge: Space Lab

<table>
  <tr>
    <th width="50%">Growth Facility</th>
    <th width="50%">Demo video (1.7 min)</th>
  </tr>
  <tr>
    <td align="center"><img src="spacelab/docs/growth-facility-pentapod-egg.gif" alt="Growth Facility incubating Pentapod Eggs" width="200"></td>
    <td align="center"><a href="https://www.youtube.com/watch?v=JVCqwXjkNm8"><img src="https://img.youtube.com/vi/JVCqwXjkNm8/maxresdefault.jpg" alt="Space Lab demo on YouTube" height="194"></a></td>
  </tr>
</table>

In standard Space Age, science production and research are designed to take place on planets rather than in space, so stone, ammonia, lithium, fluorine, Gleba crops, biological eggs, and the four regional science packs cannot be obtained or crafted in orbit. **Space Lab** makes full-chain orbital research possible: new Crusher and Cryogenic Plant recipes extract mineral and chemical feedstocks directly from asteroid chunks, a trace mineral (**Flurolite**) supplies lithium and fluorine chemistry, and the **Growth Facility** cultivates Gleba fruit and incubates eggs aboard the platform. Lifting the planetary surface restrictions on the four regional science packs lets a space platform run the entire late-game science chain on its own.

Full mechanics, recipes, and technology tables: [Space Lab manual](spacelab/README.md).

## Beyond the Edge: Warp Drive

<table>
  <tr>
    <th width="50%">Warp Drive</th>
    <th width="50%">Demo video (3.5 min)</th>
  </tr>
  <tr>
    <td align="center"><img src="warp-drive/docs/warp-drive-warp.gif" alt="Warp Drive at subspace warp" width="200"></td>
    <td align="center"><a href="https://www.youtube.com/watch?v=FKd6wIzOH2k"><img src="https://img.youtube.com/vi/FKd6wIzOH2k/maxresdefault.jpg" alt="Warp Drive demo on YouTube" height="182"></a></td>
  </tr>
</table>

**Warp Drive** adds a platform drive core and a two-stage research progression built around the **4,000,000 km** route to the Shattered Planet. Before its final technology is completed, the building operates as a subspace tachyon detector whose research multiplier rises steeply with distance into deep space. Completing that research upgrades the same core into a subspace drive that multiplies thruster speed while suppressing asteroid encounters—turning long-range expeditions into an automation cycle between high-speed warp jumps and normal-space resource harvesting.

Full mechanics, formulas, and circuit controls: [Warp Drive manual](warp-drive/README.md).

## Beyond the Edge: Stargate

<table>
  <tr><th>Active Stargate</th></tr>
  <tr><td align="center"><a href="stargate/README.md#operation-and-portal-travel"><img src="stargate/docs/stargate-active.gif" alt="An open Stargate with a rippling blue veil" width="200"></a></td></tr>
</table>

**Stargate** adds planetary portals that develop from experimental transport devices into links between rail networks. The first uncontrolled jump opens the way to gate pairing, establishing fixed routes for travel on foot or by vehicle. Tanks and Spidertrons cross with their crews, equipment, and cargo intact. **Stargate Rail Transit** extends those routes to whole trains, with a choice of one bidirectional track or separate arrival and departure tracks. Automated freight services can cross several planets on a single schedule; **LTN** and **Cybersyn 2** also support deliveries through multiple gate pairs.

Full mechanics, power figures, and railway rules: [Stargate manual](stargate/README.md) · [Future campaign integration plan](stargate/PLAN.md).

## Planned expansions

- **Mechanoids — Guardians of the Ruins:** Standalone robotic defenders guarding massive resource deposits amid ancient ruins, combining persistent initial garrisons with periodic portal-flash reclamation raids once claimed. [Vision](mechanoids/VISION.md) · [Development plan](mechanoids/PLAN.md).
- **Homecoming Journey:** A full-family campaign requiring Space Lab, Warp Drive, Mechanoids, and Stargate. Uncovers an eight-gate Fulgoran network across all five planets—splitting discoveries into four physical orbital-gate segments and four encrypted databanks—unlocks player-built gates upon full restoration, and culminates in assembling and energizing the Inter-Stellar Stargate at the far end of the Shattered Planet route. [Vision](homecoming-journey/VISION.md) · [Development plan](homecoming-journey/PLAN.md).

## Design philosophy

**Beyond the Edge** draws open inspiration from Earendel's [Space Exploration](https://mods.factorio.com/mod/space-exploration)—specifically multi-planet ancient gate networks, full-chain orbital science, and an astrogation-driven portal victory—while adopting a **modular, vanilla-first identity** built directly on **Factorio: Space Age**.

Rather than replacing the base game with a monolithic 300+ hour total-conversion overhaul, the collection builds on top of vanilla *Space Age*—leaving its planets, production chains, fusion reactors, elevated rails, quality system, and space platforms intact, and adding new recipes, buildings, enemies, and mechanics only where needed.

| Design axis | Classic overhaul approach | Beyond the Edge approach |
| --- | --- | --- |
| **Base game integration** | Replaces vanilla endgame with hundreds of custom intermediates and surfaces. | Builds on vanilla *Space Age* by adding targeted recipes, buildings, enemies, and mechanics without replacing core progression. |
| **Recipe complexity** | Heavy custom multi-tier production chains. | Minimal new recipes and intermediates, crafted from existing vanilla *Space Age* items. |
| **Modularity** | Monolithic single modpack. | Four standalone mods plus one optional campaign mod. |
| **Target scale** | 200–500+ hour marathon. | Focused post-Aquilo endgame arc giving megabases, fusion power, elevated rail networks, and high-quality late-game gear a clear purpose in building deep-space flagships. |

## Mod independence and synergy

Every standalone mod in the collection (**Space Lab**, **Warp Drive**, **Stargate**, and the planned **Mechanoids**) requires only Factorio 2.1 and Space Age, and can be added safely to an existing late-game save without disrupting running factories.

When installed together, their mechanics complement one another naturally:

- **Space Lab + Warp Drive:** Producing all 12 science packs aboard a deep-space platform lets onboard laboratories consume the Warp Drive's tachyon signal at **100%** efficiency, avoiding the **10×** remote planetary relay loss. Without Space Lab, Warp Drive automatically relays telemetry back to planetary laboratories so research remains achievable from home.
- **Shared capacitor power architecture:** Both the Warp Drive and the Stargate draw gigawatt-scale power through an internal superconducting capacitor bank that harvests surplus grid generation without browning out factory assemblers. See [Power bank mechanics](docs/power.md) for the full electrical model and charts.
- **Explicit campaign opt-in:** Installing Stargate and Mechanoids together does not enable story restrictions or campaign encounters; those belong exclusively to **Homecoming Journey** when installed.

## Links

- **Factorio Mod Portal:**
  - [Beyond the Edge: Space Lab](https://mods.factorio.com/mod/bte-spacelab)
  - [Beyond the Edge: Warp Drive](https://mods.factorio.com/mod/bte-warp-drive)
- **Community discussions:**
  - [Factorio Forums release thread](https://forums.factorio.com/viewtopic.php?t=136909)
  - [Reddit discussion on r/factorio](https://www.reddit.com/r/factorio/comments/1xs3eze/the_shattered_planet_was_4000000_km_of_waiting/)
- **Demo videos:**
  - [Space Lab on YouTube](https://www.youtube.com/watch?v=JVCqwXjkNm8)
  - [Warp Drive on YouTube](https://www.youtube.com/watch?v=FKd6wIzOH2k)

## Development

Local packaging (`./make.sh`), architecture rules, asset generators, and automated test suites are documented in [AGENTS.md](AGENTS.md). Mod Portal copy and video production scripts live under [media-posts/](media-posts/README.md).
