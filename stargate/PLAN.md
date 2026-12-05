# Beyond the Edge: Stargate — Remaining Plan and Future Scope

This is the single planning document for `bte-stargate`. It replaces the former `VISION.md`, `PLAN.md`, and `docs/review-plan.md`.

All standalone mechanics are implemented, tested, and documented in [README.md](README.md) and [`docs/`](docs/):

- Three-technology progression: **Experimental Gates**, then a first random jump, then **Controllable Stargate Jumps**, then **Stargate Rail Transit**.
- Random landings on solid ground.
- Construction.
- Adaptive power bank.
- Reciprocal pairing.
- Travel for characters, vehicles, and enemies.
- Train station transit, one carriage at a time.

Only future sibling-mod integration and optional evaluations after release remain below. Everything here is unresolved.

---

## 1. Homecoming Journey Integration Boundary (`S4`)

This work is owned jointly with [Homecoming Journey](../homecoming-journey/PLAN.md) once the campaign mod is implemented. `bte-stargate` stays standalone. It has no hard dependency on [Mechanoids](../mechanoids/PLAN.md), Warp Drive, Space Lab, or Homecoming Journey.

- **Versioned `remote` interface and custom events:**
  - Register campaign-owned ancient gate anchors and unrestored receivers by a stable ID owned by the caller. Registration is idempotent across reloads.
  - Configure campaign gate power profiles and locked links without reading or changing the private `storage` of `bte-stargate`:
    - Lock out manual **Paired gate** re-pairing on campaign-managed ancient gates.
    - Exclude these gates from the target pickers of player gates.
    - Still allow **Train station** mode once **Stargate Rail Transit** is researched.
    - Keep enforcing energy, collision, and train transfer safety checks.
  - Support campaign technology gating hooks:
    - Unlock **Stargate Rail Transit** after the first completed return trip between any restored ancient gate pair. Standalone **Controllable Stargate Jumps** is not required.
    - Hold the standalone technologies for craftable player gates until all eight ancient gates are restored.
  - Handle a campaign gate collapsing back to ruin while trains are active. This can happen, for example, during a Mechanoid reclamation raid. Any train in transit must finish or reroute without orphaned carriages or broken station state, and a clear alert fires.
  - Emit events and query hooks for completed construction, player transfer, and train transfer.
- **Ancient Fulgoran gate art (`tools/sprites/`):**
  - A separate 3D model and generated sprite sheets for the ancient gate network of Homecoming Journey, on the same `14x14` rail-aligned footprint.

---

## 2. Optional Standalone Evaluations (Uncommitted)

These are candidate enhancements, not settled promises:

- **Compatibility without Space Age:** Evaluate making `space-age` an optional dependency. Stargate could then run on base Factorio 2.1 and alongside other multi-planet mods such as [Space Exploration](https://mods.factorio.com/mod/space-exploration). Without Space Age, gate recipes, construction bills, and technology prerequisites would switch to base-game materials.
- **Project Cybersyn:** LTN and Cybersyn 2 are supported ([README](README.md#logistic-train-networks), [`docs/logistic-trains.md`](docs/logistic-trains.md)). The original Project Cybersyn has no API for surface connections added by another mod. Support waits for one.
- **Multi-gate routing:** Evaluate whether a station gate should ever address several destination gates through circuit signals. Standalone gates currently keep one reciprocal partner by design.
- **Energy cost per train:** Evaluate whether sending a train should draw extra energy per carriage, beyond keeping the sending gate open (`1 GW` upkeep). Accepted trains currently always finish their trip once past the entry signal.
- **Interactive client spot checks** in a live client window:
  - Cutscene skipping with several riders.
  - Spidertron leg settling on crowded pads.
  - Grid snapping for blueprints and the cursor.

  Automated screenshot probes are documented in [`docs/testing.md`](docs/testing.md#seeing-what-is-drawn).
