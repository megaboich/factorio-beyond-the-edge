# Beyond the Edge: Stargate — Remaining Plan & Future Scope

Single consolidated planning document for `bte-stargate` (replaces the former `VISION.md`, `PLAN.md`, and `docs/review-plan.md`).

All standalone mechanics — the three-technology progression (**Experimental Gates** → first random jump → **Controllable Stargate Jumps** → **Stargate Rail Transit**), solid-ground random landings, construction, adaptive power bank, reciprocal pairing, character/vehicle/enemy travel, and carriage-by-carriage train station transit — are implemented, tested, and documented in [README.md](README.md) and [`docs/`](docs/).

Only future sibling-mod integration and optional post-release evaluations remain below.

---

## 1. Homecoming Journey Integration Boundary (`S4`)

Owned jointly with [Homecoming Journey](../homecoming-journey/PLAN.md) when the campaign mod is implemented (`bte-stargate` stays standalone with zero hard dependencies on [Mechanoids](../mechanoids/PLAN.md), Warp Drive, Space Lab, or Homecoming Journey):

- **Versioned `remote` interface & custom events:**
  - Register campaign-owned ancient gate anchors and unrestored receivers by caller-owned stable ID (idempotent across reloads).
  - Configure campaign gate power profiles and locked links without reading or mutating `bte-stargate`'s private `storage`: lock out manual **Paired gate** re-pairing on campaign-managed ancient gates (and exclude them from player-gate target pickers) while still allowing **Train station** mode selection once **Stargate Rail Transit** is researched, and enforcing energy, collision, and train-transfer safety checks.
  - Support campaign technology gating hooks: unlock **Stargate Rail Transit** upon the first completed return trip between any restored ancient gate pair without requiring standalone **Controllable Stargate Jumps**, and hold standalone player-craftable gate technologies until all eight ancient gates are restored.
  - Handle campaign collapse-to-ruin cleanly for active trains: when a campaign-managed ancient gate collapses back into its ruined state (for example during a Mechanoid reclamation raid), gracefully finish or reroute any train currently in transit without leaving orphaned carriages or broken station state, and fire a clear alert.
  - Emit events / query hooks for completed construction, player transfer, and train transfer.
- **Ancient Fulgoran gate art (`tools/sprites/`):**
  - Separate 3D model and generated sprite sheets on the same `14x14` rail-aligned footprint for Homecoming Journey's ancient gate network.

---

## 2. Optional Standalone Evaluations (Uncommitted)

These are candidate future enhancements rather than settled promises:

- **Base-game (non-Space Age) compatibility:** evaluate making `space-age` an optional dependency so Stargate can run on vanilla Factorio 2.1—and alongside other multi-planet mods such as [Space Exploration](https://mods.factorio.com/mod/space-exploration)—by switching gate recipes, construction bills, and technology prerequisites to base-game materials whenever Space Age is not installed.
- **Lower-memory gate animations (deferred):** Compare 24-frame veil loops (from 48), 15-frame opening and 9-frame closing (from 30 and 18), and 16-frame passage effects (from 32) at game scale. Keep front/back and cover/glow poses aligned, one-shot endpoints intact, and travel and sound cues at their current times. The preview estimates 385 → 208 MiB of decoded frame pixels; verify actual in-game memory and motion before adopting. Regenerate the candidate with `node memory-preview.mjs stargate` from `tools/sprites/`.
- **Project Cybersyn:** LTN and Cybersyn 2 are supported ([README](README.md#logistic-train-networks), [`docs/logistic-trains.md`](docs/logistic-trains.md)). The original Project Cybersyn has no API for another mod's surface connections; support would wait for one.
- **Multi-gate routing:** evaluate whether a station gate should ever address multiple destination gates via circuit signals (standalone gates currently keep one reciprocal partner by design).
- **Per-train energy cost:** evaluate whether sending a train should draw additional energy per carriage beyond keeping the sending gate open (`1 GW` upkeep); accepted trains currently always finish their trip once past the entry signal.
- **Interactive client spot checks:** multi-rider cutscene skipping, spidertron leg settling on crowded pads, and blueprint/cursor grid snapping in a live client window (automated screenshot probes are documented in [`docs/testing.md`](docs/testing.md#seeing-what-is-drawn)).
