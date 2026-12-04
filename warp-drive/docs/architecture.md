# Warp Drive: Architecture and visual systems

Technical reference for the <img src="../../docs/icons/bte-warp-drive.png" width="24" height="24" alt=""> **Warp Drive** composite entity, electrical state machine, subspace visual effects, and circuit network wiring. Gameplay mechanics, tachyon formulas, and warp travel rules are documented in the [Warp Drive manual](../README.md); sound synthesis is covered in [audio.md](audio.md).

## Composite entity design

No single Factorio entity prototype supports a selectable `8×8` hull, continuous idle and active animations, simultaneous circuit condition reading and dynamic telemetry output, a private non-accumulator capacitor store, and a runtime-scaled multi-gigawatt electric load. A placed Warp Drive therefore consists of one visible controller entity and hidden non-colliding companions anchored at the exact same coordinates (`snap_to_grid = false`):

| Prototype | Engine type | Lifetime | Role |
| --- | --- | --- | --- |
| `bte-warp-drive-controller` | `constant-combinator` | Permanent | Visible `8×8` hull and shadow (`pressure = 0` space-platform restriction), `3,000` health, mining target, circuit wire terminal, and custom GUI anchor. |
| `bte-warp-drive-animation` | `electric-energy-interface` | Permanent | Zero-power `8`-frame additive status-lamp loop on `higher-object-under`. |
| `bte-warp-drive-power-interface` | `electric-energy-interface` | Permanent | Secondary-priority consumer (`up to 60 GW`, `0 W` output) driven by the shared [power bank](../../docs/power.md) (`scripts/power_bank.lua`). |
| `bte-warp-drive-circuit-output` | `constant-combinator` | Permanent | Emits configurable `W`, `D`, `C`, `S`, and `T` signals onto both wire colors via hidden `defines.wire_origin.script` links to the controller. |
| `bte-warp-drive-field-hum` | `simple-entity-with-owner` | During warp | Plays the positional `warp-field-hum.ogg` working sound around the core while in subspace. |

At most one Warp Drive may exist per space platform (`storage.drives`, keyed by `LuaSpacePlatform.index`). Placing a second controller on the same platform refunds the item onto the platform surface and notifies the force. Legacy companion prototypes from earlier versions remain registered solely so older saves can migrate their stored energy cleanly during `rebuild_drives`.

## Core state overlays

While the controller draws the static hull and shadow, `scripts/visuals.lua` renders two `LuaRendering` animations (`bte-warp-drive-<state>-interior`, sharing one `16`-frame `warp-drive-interior.png` sheet of the glass tube and turning rings across all states, and additive `bte-warp-drive-<state>-glow`) targeted at the controller on `higher-object-under`. Every `10`-tick drive update maps the drive record to one of four visual states:

| Drive record state | Visual state | Frame playback |
| --- | --- | --- |
| `detector-offline`, `idle`, `cooldown` | `standby` | Static `1`-frame interior; `16`-frame glow loop at `0.125` frames/tick. |
| `detecting` | `detecting` | Neutral `glow-charge` loop tinted green; speed (`0.125 – 0.5` frames/tick) and glow intensity (`70% – 100%`) scale with delivered detector power. |
| `charging` | `charging` | The same `glow-charge` loop tinted pink-electric; speed and intensity scale with capacitor charge percentage. |
| `warp` | `warp` | `16`-frame loop at `0.25` frames/tick, rings at double speed. |

Detecting and charging share one neutral sheet. The overlay's `tint` (`STATES[state].color` times the glow level) gives each its colour, so the mod ships one charge sheet instead of two. All glow sheets are full resolution (`scale = 0.5`).

Because Factorio computes animation frame index as `(tick * animation_speed + animation_offset) % frame_count`, changing `animation_speed` mid-loop recalculates `animation_offset` to preserve the current frame without visual popping, updating rendering properties only when speed or tint changes by more than `2%`.

There is no separate activation animation. On warp entry the warp overlays start on frame `0`. Each `64`-tick warp loop, a shock ring leaves the core, easing outward to reach the building's `4`-tile edge at tick `46`. That is when `scripts/shockwaves.lua` sends its first ship-wide ring from the same edge, so on entry the sprite's ring hands straight off to it. Later loops repeat the sprite ring alone.

`scripts/arcs.lua` draws the discharge arcs as `bte-warp-drive-arc` beams, a copy of the Tesla turret's chain beam without damage, stun, or sound. Warp entry fires all four spikes at the column at once, lasting `24` ticks, as the warp overlay's first shock ring leaves the core. Each `10`-tick update then has a `60%` chance of one more arc in warp, or `30%` while charging, lasting `6 – 14` ticks. Each arc runs from a random corner spike's tip to the core column's rib cage at one of three ring heights, at screen positions taken from the model (a point at height $h$ above ground position $(x, z)$ is drawn at $(x, z - h \cot 50°)$, with the column squashed by `ROUND_DEPTH`). Front spikes strike its front quarter and back spikes its sides, because its back is hidden. Beams remove themselves, so nothing is stored.

## Subspace field effects and asteroid clearing

Entering subspace transforms the surrounding platform view using four coordinated rendering layers and per-tick asteroid removal:

1. **Oval activation shockwaves (`scripts/shockwaves.lua`):** Factorio's `create_trivial_smoke` culls smoke spawned off-screen, which prevented shockwaves from appearing if the player panned over the ship mid-breach. Instead, `LuaRendering.draw_animation` scales an azure ring at `+46` ticks and a violet ring at `+56` ticks outward at `2.4` tiles/tick across an oval foreshortened by `ROUND_DEPTH = 0.78` (`Shockwaves.oval_distance`), sized (`32` to `512` tiles) to reach the platform's farthest foundation edge while still bright.
2. **Synchronized asteroid sweep (`scripts/warp.lua`):** Because `on_tick` executes before entity movement and rendering, asteroids left alive for `10` ticks would blink visibly against subspace clouds. During the initial breach, `on_tick` destroys asteroids and chunks strictly inside the expanding azure shockwave front so they vanish on contact. Once the ring completes, `on_tick` clears asteroid chunks and scans only the empty north spawn strip (`platform_top - 112` to `platform_top - 20`, where engine-spawned asteroids appear at `platform_top - 72`) every tick, avoiding full-surface scans of platform building chunks.
3. **Subspace particle streaks (`bte-warp-drive-streak`):** Sixty `optimized-particle` variations (`4` streak geometries × `5` cyan tints × `3` lengths from `tools/sprites/models/warp-field.js`) glide southward at `0.555` tiles/tick over a `120`-tick lifetime across foundation bounds padded by `128` tiles (`1` streak per `512` tiles, clamped to `48 – 900`), moved smoothly every tick by the C++ particle engine.
4. **Drifting subspace anomalies (`scripts/anomalies.lua`) and local lightning:** Up to `250` single-layer pastel anomalies drift continuously southward across the entire field and shift hue over `30 – 60 s` lifetimes. While north of `platform_top - 34` (covering the asteroid spawn line), each cloud draws with normal alpha blending (`bte-warp-drive-anomaly-front` on `explosion`, below `projectile` streaks) so newly spawned asteroids are veiled instead of backlit; as it crosses south toward the ship, its `LuaRenderObject` switches `animation` and `render_layer` in place to additive `bte-warp-drive-anomaly` on `under-tiles` so it glides seamlessly beneath the deck. Movement is staggered across odd and even ticks (`30 Hz` per cloud) and posing across alternating `10`-tick updates (`3 Hz` fade/hue, `1 Hz` scale/spin); when no connected player is viewing the platform surface (directly or via the Warp Drive camera), per-tick `LuaRendering` position updates sleep completely and resume cleanly from elapsed ticks when viewed. Roughly every `1.7 s`, a harmless clone of Fulgora's procedural lightning bolt (`bte-warp-drive-lightning`, zero damage/energy, paired with a custom blue-grey `warp-field-nebula` cloud `25` tiles north) strikes within `10` tiles of the drive.

## Electrical lifecycle and active-tick scheduling

All three electrical roles—tachyon detection, warp charging, and subspace field support—share `bte-warp-drive-power-interface` and `scripts/power_bank.lua` ([Power bank mechanics](../../docs/power.md)):

- **Detector (`sink` mode):** Prior to **Practical Warp Drive** (and while `idle` afterward when `detector_on` is latched), the bank requests up to `1 GW` and discards delivered energy each tick rather than storing it. Every `10` ticks, average delivered power scales the research multiplier (`0` to `10×` against `100 MW`), routed either `100%` to onboard platform laboratories if any exist on the ship's surface or `10%` to planetary laboratories (`scripts/research.lua`). Once a detector has drawn a steady `1 GW` for `5 s`, it enters direct C++ power mode and leaves `storage.active_drives` completely (checked once per second).
- **Charging (`100 J/kg`):** Engaging warp resets detector state so sampled detector power never credits the warp capacitor. `LuaSpacePlatform.weight` supplies platform mass directly in kilograms. Losing any entry prerequisite clears `bank.charge` immediately (starting a `300`-tick lockout if audible charge hum has begun).
- **Subspace support and level ramp:** `PowerBank.activate` expends `80%` of the capacitor and enters Warp-1. Each `10`-tick update compares average delivered power (after a `20`-tick startup grace) against current level support ($10\ \mathrm{W/kg} \cdot \ell$) plus full-capacitor leakage ($0.5\ \mathrm{W/kg}$). While satisfied and outside the bank's `2 s` shortfall hold, the drive requests the next level's support and ramps upward at `0.5` levels/s; during a brownout it holds level on stored capacitor charge until power returns or the reserve hits `0 J`. While warp is active, the platform's name appends ` [color=cyan]WARP-<level>[/color]` (`Drive.set_name_tag`), stripped cleanly on every exit, removal, or rebuild path.

## Circuit terminal and GUI synchronization

Red and Green circuit wire connection points (`wire = {-1.29, 2.6}` / `{-1.47, 2.6}`) match the projected insulator tips of the 3D model's southwest terminal (`shift = (x, z - y * cot 50°)`). Opening the controller entity intercepts Factorio's default combinator window to render `bte_warp_drive_window` (`scripts/gui.lua`, versioned via `layout_version`) unless the player's cursor holds a circuit wire, blueprint, or planner tool. Open windows refresh once per second when idle and every `10` ticks while charging or warping.
