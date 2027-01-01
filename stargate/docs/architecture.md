# Stargate: Architecture and grid geometry

Technical reference for the **Beyond the Edge: Stargate** entity lifecycle, `2×2` rail-grid alignment, ground and elevated render layers, collision barriers, Aquilo frost, and 3D sprite geometry. Gameplay, recipes, and power figures are in the [Stargate manual](../README.md).

## Appearance in game

What players see, kept out of the manual because the game shows it. The sections below explain how each part is drawn.

- **Building:** A recessed concrete basin. A steel and tungsten ring stands two tiles south of the center, between two support towers. Capacitor racks line the east and west walls.
- **Assembly:** Six visible stages over 60 s. The ring, support towers, machinery housings, and side capacitor banks rise inside hazard tape.
- **Finished ring:** Nine amber chevrons. Four ribbed brown hoses run from the side pylons to sockets between the chevrons. The capacitor banks show cyan or red power lights. The control panel shows the gate's role, arrivals, and the charge.
- **Charging:** The gate hums as electric arcs jump between chevrons. They hurt nearby creatures only with [**Deadly opening burst**](#the-veil) on. Each bolt makes a short crack at its source chevron.
- **Activation (8 GJ over 1 s):** Single strikes continue at their full-charge rate, about eight a second.
- **Veil forming:** All arcs stop and the kawoosh starts.
- **Night:** Each bolt casts a soft blue glow around its midpoint. The forming veil casts cyan light. It brightens as the ring fills, then dims slightly to the steady glow of an open gate.
- **Open gate:** A blue veil grows inward from the rim. Once it fills the ring, aqua ripples cross it for as long as the gate stays open.
- **Jump on foot:** An oval [cyan halo](portal-transit.md#crossing-halo) fades where the character entered. After about 2 s the camera moves to the destination. The exit spot glows for 1 s before the character appears. The halo then fades as the character walks out.
- **Frozen gate:** Ice covers the platform and the status lights go dark.
- **Unpowered gate:** A closed gate that no power reaches shows gray lamps and unlit chevrons.
- **Status lamps:** Cyan when ready or open, red while charging or short of power, and yellow from the start of activation until the veil settles. They turn from one color to the next over 1 s.

## Rail-grid alignment and `(1, 1)` center offset

All three Stargate buildings (`bte-stargate-construction-site`, `bte-stargate-assembling`, and `bte-stargate`) have a `14×14` footprint with `build_grid_size = 2`, the same `2×2` grid that rails use.

On a `2×2` grid, an even-width entity snaps its origin (`entity.position`) to **even** tile coordinates. Straight rails snap their centerlines to **odd** coordinates. A `14`-tile building centered on `(0, 0)` would sit half a rail cell out of alignment.

The cross-section is `4` tiles side apron, `2`-tile rail, `2`-tile center median, `2`-tile rail, and `4` tiles side apron. To put the outer edges on rail cell boundaries and both rail beds on odd coordinates, all boxes and sprite shifts are offset **one tile southeast** of `entity.position`:

- **Collision box:** `{{-5.9, -5.9}, {7.9, 7.9}}`
- **Selection box:** `{{-6.0, -6.0}, {8.0, 8.0}}`
- **True geometric center (`CENTER`):** `entity.position + (1, 1)`
- **Sprite shift:** Every exported layer shift adds `{1, 1}` (checked in `stargate/tests/prototypes.py`).

### Construction site and finished gate compared

The construction site and the finished gate occupy the same tiles. The site can look larger because its hazard tape stands on posts, so the north strip is drawn about half a tile above the footprint. The finished gate has no tape. Only the devices in its north corners rise above the edge.

![A construction site and a finished gate side by side on numbered tiles, with the same 14×14 outline. The hazard tape of the site and the corner devices of the gate are drawn above the top edge](construction-footprint.webp)

A headless probe placed all three buildings at the same positions. Each snapped to even coordinates and blocked chests on the same `14×14` tiles.

## Three-stage construction lifecycle

Each stage replaces the previous entity at the same position. Force, quality, and health fraction carry over (`scripts/construction.lua`, `prototypes/construction.lua`, `data-final-fixes.lua`).

Overhaul mods can replace `data.raw["mod-data"]["bte-stargate-construction-bill"].data.requirements` in the data or data updates stage. Each entry has `name` and `amount`. The final fixes round amounts up to whole stacks. The kit recipe and technologies retain their published names. Discovery needs the `scripted` trigger on `bte-stargate-ancient-artifacts`.

1. **Construction Site (`bte-stargate-construction-site`):** A `container`. `data-final-fixes.lua` computes its slot count and item filters from resolved stack sizes and publishes them in the `bte-stargate-construction` `mod-data` prototype.
   - `11` slots: `5` Tungsten Plate, `3` Holmium Plate, `1` Superconductor, and `2` Supercapacitor.
   - `quality_affects_inventory_size = false`.
   - Containers have no partial-stack insertion limit. Exact stack multiples prevent inserter or robot overfill without slot-swapping scripts.
   - If another mod changes stack sizes unevenly, completion consumes the bill and spills any surplus beside the pad.
2. **Assembling Stargate (`bte-stargate-assembling`):** A `30`-tick check detects a complete bill and replaces the site with a non-minable `simple-entity-with-owner`.
   - It cycles `graphics_variation` `1` through `6` across `build_ticks` (`3,600` ticks, `60 s`).
   - Stage `1` reuses the Construction Site sprite, so the swap is invisible.
   - Two `LuaRendering` rectangles draw a progress bar on `entity-info-icon-above`, clear of the tall ring.
3. **Finished Stargate (`bte-stargate`):** A permanent `assembling-machine` (`20,000` health, `gravity >= 0.1`, non-minable, non-deconstructable).
   - It is locked to a hidden zero-ingredient `bte-stargate-portal` recipe on a `void` energy source.
   - The machine provides wire connectors, the hum, and native Aquilo freezing (`heating_energy = "1MW"`). Scripted conditions control the connection independently of the recipe.

### Buildings replaced by other mods

The need for heat belongs to a prototype and cannot change with the season. Mods with seasons, such as Winter is Coming, therefore replace a building with a copy of its prototype and announce the old one as destroyed. `scripts/buildings.lua` recognizes a gate by the fixed recipe `bte-stargate-portal`, which copies inherit. No other mod is named in the code.

- **Key:** `storage.gates` keeps a gate under the unit number of its first building (`record.unit_number`), so destinations, links, trips, and guards stay valid. `storage.gate_keys` leads from the unit number of a later building (`record.building`) to that key. `Gate.get` takes either number. Read the current building from `record.entity`, and never use its unit number as a key.
- **Removal by script:** `script_raised_destroy` only marks the gate in `storage.detached`. `Gate.settle` runs first in the next tick and removes the gate if no other gate building stands in its place. Gates that are killed, mined, or on a deleted surface are removed at once.
- **Attaching:** `Gate.adopt` gives a new building to the gate at the same position, before the placement limit is checked. If the building was replaced without events, `Gate.get` finds the new one when the old one is no longer valid. `attach` wires the readings again, updates the cause of deaths in the opening burst, and invalidates the routes, because LTN keeps its connections by entity.
- **New gates in the same place:** A building of another force and a clone are new gates. `Gate.detach` keeps the force of the old building. Without an event, the force of the capacitor counts. `Gate.evict` removes the old gate before the new one gets its parts, and `record.lost` keeps the removal from attaching the new building.
- **Construction:** Another mod can replace the finished gate while the `script_raised_built` of its creation runs. `create_entity` then returns `nil`, and `replace` looks for the gate at the position.
- **Frost on sites:** The thermometer of a site is never replaced. If a gate copy without a need for heat exists, only planets that required heating in the data updates stage count as cold (`data-updates.lua`, `bte-stargate-cold-planets`). With settings that make winter freeze all buildings, sites on Nauvis therefore show no frost in winter.
- **Broken gates from older versions:** They have the recipe but no record. `Gate.rebuild` registers them as new gates.

## Progression and connections

`scripts/progression.lua` checks the force's production total at initialization, on configuration changes, on force merges, and once per second. It counts scrap on Fulgora, or stone on all surfaces without Space Age (`DISCOVERY`). At `10,000`, `script_trigger_research` completes `bte-stargate-ancient-artifacts`, which has a `scripted` trigger. This makes `bte-stargate-experimental-gates` (shown as **Stargate artifact decryption**) available for lab research, and that technology unlocks the kit recipe. The engine does not allow a trigger and a science cost on one technology. A force that already has the decryption, such as one from a 0.1 save, gets the artifacts with it.

Placement checks count live sites, builds, and gates across all forces on the target surface. Construction replacements inherit the original reservation. Adoption never evicts existing gates. `storage.next_address` allocates IDs independently of `unit_number`. The latter remains the internal key for transfers and pairings.

`record.partner` is the gate's own selected destination. It is one-sided: `Gate.pair` never writes another gate's record, so several gates may select the same destination. `Gate.locked` covers only the gate's own link and crossings; a busy destination blocks activation through `Gate.blocked` (`target-busy`). While linked, `Gate.partner` returns the other end of `record.link`, and every runtime path (transfers, railway, the window) uses it. `Gate.selected` returns the destination itself.

Circuit conditions apply only while `record.activate_on` or `record.deactivate_on` is true. New gates set both false. Records saved before the switch existed hold `nil`, which `Circuits.uses` reads as on when the condition has a signal.

`storage.links` contains one record per activation, keyed by the initiating gate. Both ends reference it. A one-way receiver pays no upkeep. It suspends charging from reservation onward unless `keep_charged` is on. Duplex discharge waits for both banks. `Gate.power_blocker` permits a disconnected sender only when every sending bank can ignite immediately. In that case discharge starts on the activation tick, before leakage can drop either bank below `FULL`. A grid with no generation still has an `electric_network_id` and can recover while the link waits.

`Gate.tick` checks heat, stored energy, and timeout before advancing transfers. `link.opened` anchors both timers. `link.limit` captures the researched limit in ticks at opening. A missing limit means unlimited operation.

Shutdown removes the link, closes entry signals, and sets each sender's `cool_until` to the current tick plus `min(3600, ceil(elapsed / 10))`. The traveler counts and railway transfers keep the pair locked independently of the clock. Only a supply failure interrupts a train already admitted to an intact pair.

`scripts/circuits.lua` owns the gate's conditions and readings. It uses `scripts/circuit_signals.lua` for wires, publishing, and comparing, and the window uses `scripts/circuit_gui.lua` for its circuit section. `scripts/circuit_picker.lua` is the dialog that sets the right side of a condition. Warp Drive has verbatim copies of these modules, so none of them may depend on the gate.

`CircuitGui.panels` lays out both windows below the header: the building's own controls on the left, the circuit network on the right, each in its own scroll pane. `CircuitGui.section` builds the **Input** and **Output** frames with their color checkboxes, like the game's own circuit connection panel. The window sets the exact height of `<prefix>body` for the player's screen.

The Stargate window has only the parts whose research is done and allowed (`Progression.has`). Without circuit control or a wire it has no right panel, because none of its settings has an effect then. It is `CircuitGui.COMPACT_WIDTH` wide, the left panel fills it, and `update_body_height` fits the height to the parts shown. Without duplex mode it has no direction switch, and without rail transit no train station section. A gate that still has the feature, such as a two-way gate waiting for its downgrade, keeps its control. `features` tags the window, so it is rebuilt when research or a map setting changes these parts. The header shows the state, one countdown (`countdown`), a sentence, and up to three facts (`fact`).

The dialog rebuilds the game's **Select a signal** with **Or set a constant**, because mods can open only the plain signal picker. The right slot is a locked `choose-elem-button`: it draws the signal, and a click on it opens the dialog. While the dialog is open, it is `player.opened`, and the window ignores its own `on_gui_closed`. The window passes its GUI events to `CircuitPicker.handle` and applies the choice that returns. The search asks for the names of all signals with `request_translations` and keeps them in `storage.circuit_picker[player_index]` until the dialog closes. It lists the prototypes that are loaded, so content of other mods appears without extra code. Mods can add any number of item groups, so the dialog fits itself to the screen: the slots shrink first, and then the tabs scroll.

`scripts/circuits.lua` reads the external red and green wires before processing requests at either end. `G` resolves through `storage.addresses`. While a wired gate has **Set destination by signal** on, a value of 0, no signal, an unknown ID, or the gate's own ID clears the destination. The window disables the **Destination** list, because the next poll would override a choice by hand. The selected destination never implies activation. Deactivation wins over activation. A hidden constant combinator publishes the six optional signals (`E`, `A`, `D`, `I`, `L`, and `C`) over script wires. `A` is the number of seconds since opening, rounded up and at least 1, so it also shows that the connection is open. `D` is the ID of the other end of the link, from activation until the link closes. It is 0 on an unconnected gate, even with a destination selected, and on a one-way receiver. `C` is the gate's own cooldown in seconds, rounded up, so it reaches 0 only when the gate is ready. The gate window reads the same values. A legacy enable condition becomes a start condition and its inverse becomes a stop condition.

`record.input_networks` and `record.output_networks` are `CircuitNetworkSelection` tables, as in `LuaControlBehavior`. `nil` means both colors. `CircuitSignals.set_outputs` connects or disconnects the script wires of the hidden combinator. `CircuitSignals.inputs` gives the colors to read: the selected ones with a player's wire. `CircuitSignals.read` adds them up. Own readings on both count twice, as in the game's own buildings. If the selected input colors have no wire, the gate has no destination signal and no conditions, as if it were unwired.

The circuit module owns `record.circuit_signals` and `record.publisher`. The railway owns `record.rail_signals`. Rebuild splits the old mixed `signals` table before pruning gates. Numeric keys hold rail entities. Named keys hold signal choices, including explicit `false` for a cleared picker. Before the first poll, rebuild checks saved signal names and qualities against current prototypes. Pre-address saves start with address selection and publishing off. Research granted during migration remains completed even when map settings temporarily suspend it.

Each publisher groups readings by signal and quality when the mapping changes. Each poll sums the readings in each group and writes only changed slots. Disabling readouts removes the private combinator. A gate with all inputs off also removes it when the link, arrivals, cooldown, and whole MJ are all gone. The next nonzero reading resumes wire discovery. The window checks the actual connectors when displaying wire status.

`storage.gate_order` holds the gates sorted by name and unit number. Adding, removing, renaming, or rebuilding gates invalidates it. The window checks force, validity, and availability on each refresh. `CircuitGui.view` keeps the named controls for one frame per player and validates them on refresh.

### Measured polling and routing cost

A Factorio 2.1.25 headless probe compared the initial 0.2.0 circuit implementation with the grouped outputs and indexed return routes. Each figure is the median time per call from three warm batches with `helpers.create_profiler()`. The gate batches repeated `Gate.update` 500 times with empty idle banks at a fixed tick. The routing batches forced 40 graph rebuilds with unpaired stations. These timings exclude the rest of the simulation.

| Workload | Before | After |
| --- | ---: | ---: |
| 100 unwired gates | 0.160 ms | 0.100 ms |
| 100 red-wired gates without destinations | 0.673 ms | 0.099 ms |
| 100 red-wired gates with readouts off | 0.619 ms | 0.090 ms |
| 100 red-wired gates publishing destination IDs | 0.780 ms | 0.404 ms |
| 100 stations, one graph rebuild | 0.560 ms | 0.026 ms |
| 400 stations, one graph rebuild | 8.739 ms | 0.102 ms |

## Ground artwork and elevated arch

`scripts/gate_visuals.lua` manages pictures, lights, sounds, fades, and map markers. `Gate.refresh` advances the connection and checks hazards before `Visuals.update` draws the result. The receiving barrier moves occupants after the opening burst has caught them.

The six-tile passage between the side barriers keeps ground travelers in the middle of the ring. The deck, machinery, inner walls, and ramp form one ground picture, and travelers always draw over it. Only the upper arch and the front veil draw above travelers. The devices in the north corners rise above the platform's edge, so they are drawn once more in the layer where entities sort by position: a character, vehicle, or building north of the gate is drawn behind them. Every layout keeps this order during opening and shutdown.

| Companion or layer | Render layer | Anchor position | Visual role |
| --- | --- | --- | --- |
| `bte-stargate` (`shadow.png`) | Ground shadow | Gate origin | External cast shadow only. The base already contains self-shadow. |
| `bte-stargate-body` | `floor-mechanics` | Ring plane (`CENTER + (0, 2)`) | One base per layout (plain, single, double). Double layouts share a base and add direction arrows. Three variations each: lit, frozen, and unlit. The lamps are white with `apply_runtime_tint`, and `entity.color` holds their color. |
| `bte-stargate-console` | `lower-object` | Ring plane (`CENTER + (0, 2)`) | The control panel's large screen, white, with `apply_runtime_tint`. Placed only while the gate is linked (or a receiving veil outlasts its link). `entity.color` comes from `CONSOLE_TINTS` in `scripts/gate_visuals.lua`: green sending, red receiving, cyan two-way. |
| `bte-stargate-console-incoming` | `lower-object` | Ring plane (`CENTER + (0, 2)`) | The small screen in orange, 30 ticks on and 30 off. Placed only while the gate is linked (or a receiving veil outlasts its link) and `record.inbound > 0`. |
| `bte-stargate-console-charge` | `lower-object` | Ring plane (`CENTER + (0, 2)`) | The status strip, one variation for each of its 20 lengths (`CHARGE_STEPS`). `entity.color` goes from red over yellow to green (`CHARGE_TINTS`). Placed while the bank holds any charge, with or without power or a connection. |
| `bte-stargate-top` | `elevated-object` | Ring plane (`CENTER + (0, 2)`) | Upper arc and high lamps (`glow-lights-high`), drawn above `under-elevated` Spidertron bodies, as Space Age elevated rails are. |
| `bte-stargate-devices` | `object` | `CENTER + (0, -6.5)`, inside the side barriers, so nothing can stand level with it | The transformer and the arc chamber with their cabinets and wires, in the same three variations as `top`. Same pixels as in the base, cut out by `tools/sprites/stargate-devices-bake.mjs`. Their lamps are only in this layer (`glow-lights-devices`). |
| `bte-stargate-veil` and `-veil-top` | `lower-object-above-shadow` and `elevated-higher-object` | Ring plane (`CENTER + (0, 2)`) | Back part of the veil under every entity, front part over all of them, each whole. Each holds its cover and its `48`-frame (`192`-tick) light, plus a steady `rendering.draw_light` while open. The kawoosh opens the veil, and closing fades the same veil out (see [The veil](#the-veil)). |
| `render_mode = "chart"` sprite | Map chart | `CENTER` | Shows `bte-stargate-map` (closed) or `bte-stargate-map-open` (active) in map view, where hidden companions are not drawn. |

- The base sheets show dark, matte lenses.
- Neutral status masks take the color in `LAMP_TINTS` (`scripts/gate_visuals.lua`) through `entity.color` on the body, the top, and the devices.
- The three console lights are cut from one white sheet (`CONSOLE_LIGHTS` in `prototypes/entities.lua`). The lamp sheets leave these lenses out, so a light is dark whenever its companion is not placed. A frozen gate has none of the three.
- `Gate.show_charges` updates the charge strip of every gate every `Gate.LAMP_TICKS` (5), because a switched-off gate leaks without being polled. It calls the engine only when the step changes: one pass over 103 mostly idle gates took 0.022 ms in a headless 2.1 probe. The last step lights only at 99.9%, the charge that lets the gate open.
- `set_lamps` starts a fade when lit lamps change color, and `Gate.fade_lamps` paints it every `Gate.LAMP_TICKS` (5) for `LAMP_FADE_TICKS` (60). One pass over 100 fading gates took 0.17 ms in a 2.1.28 graphics probe. A change during a fade starts from the color shown. Dark and frozen lamps have no color to start from, so they light up in the new one.
- The nine amber chevrons have separate `glow-locks` sheets and keep their color during an alarm.
- Each lower mask stays clear of its layout's ramp.
- Clipping planes stop lights from appearing in both `body` and `top`.
- Frozen gates omit both sets of lights.
- Starting gates tint the lamps yellow from the first discharge tick until the veil settles (`Gate.starting`).
- Unlit gates reuse the base sheets without any light layer, so no extra sprites are rendered. `scripts/gate_visuals.lua` shows them while a closed, unstarted gate's capacitor is on no electric network, or while a charging gate has received nothing for `STARVED_TICKS` (6). An idle bank has `received == 0` on the tick it starts to charge. Without the delay, the lamps went dark for a moment and then lit up in red instead of fading from cyan.
- Raise `GATE_LOOK` after renumbering variations or changing the readings. `storage.gate_look` then refreshes the pictures and circuit outputs of existing gates once, because installing a build with the same version does not raise `on_configuration_changed`.

## Collision barriers and portal trigger zone

Characters walk freely across the concrete basin but cannot pass through the side hardware:

- `bte-stargate` omits `player` and `is_object` from its `collision_mask`. It keeps `object`, so external buildings and player rails still collide with the footprint.
- `scripts/gate.lua` places hidden, indestructible barriers that collide only on a custom `bte-stargate-barrier` layer:
  - `bte-stargate-side-block` along the east and west capacitor and tower strips beyond `|x| = 3`.
  - `bte-stargate-cabinet-block` and `bte-stargate-rack-block` on the front corners.
- `data-final-fixes.lua` adds `bte-stargate-barrier` to every ground `character`, `car`, `spider-leg`, and `unit` that already collides with `player`. Flying modded entities are not blocked.
- The **portal zone** spans `|dx| < 3.0`, wall to wall between the side barriers, so a vehicle hugging a tower cannot slip past.
- It reaches from `1.0` tile north to `1.5` tiles south of the ring plane. The `2.5`-tile depth exceeds the distance a fast car on refined concrete covers between `3`-tick checks.
- Characters and units trigger across the whole zone. In the center the visible veil reaches about `2` tiles south of the ring. At normal speed a character walks up to `0.45` tiles between scans. Its feet are about one tile inside the veil when it vanishes.
- Vehicles trigger when their center reaches `0.5` tiles south of the ring. Cars and tanks can trigger earlier if they would cross the zone between scans.
- A receiving veil adds `bte-stargate-receive-block` on the same layer. It covers the full `6 × 2.5` tile trigger until the fade ends. Placement moves occupants to nearby free ground once. Trains ignore the barrier and use the [station interlock](railway.md#track-geometry-recessed-stop-and-signaling).
- Spidertrons and pentapods can step over that barrier. The portal scan returns their bodies to the nearer edge as soon as their collision boxes overlap the trigger. It also moves back any other traveler whose center gets past the barrier. Only a gate open for departures calls `Transfer.start`.
- Arrivals at an open gate appear `0.5` tiles south of the ring. A receiving barrier moves that line to its south edge plus the traveler's collision extent and `0.05` tiles of clearance. Sideways, travelers come out at the mirrored offset from the center at which they entered the sending gate (`-GateTransit.dx`). They enter facing north and leave facing south, so they stay on the same hand. A traveler sent back out of the sending gate, because the partner is gone, keeps its offset. `Gate.arrival` limits the offset to the portal zone, less the traveler's collision extent. The tracks of a station gate change nothing: travelers can come out on the rails, because trains are meant to be dangerous. Only a driver whose carriage is wrecked in the gate is set down beside a single track, at `dx = -2.5`.

## Power bank and Aquilo frost

- **Capacitor companion (`bte-stargate-capacitor`):** A footprint-wide, zero-collision `electric-energy-interface` (`secondary-input`, up to `1.25 GW` input, `0 W` output).
  - `scripts/power_bank.lua` drives it with parameters from `bte-stargate-power`: `10 GJ` capacity, `1 GW` upkeep, `1 GW` charge rate, and `200 MW` running refill. See [Power bank mechanics](../../docs/power.md).
  - A full, settled gate enters C++ direct-draw mode after `5 s` and leaves `storage.active_gates`.
  - A disengaged gate without `keep_charged` zeroes its interface and computes exponential decay analytically from `decay_from`.
  - `Gate.charge_state` estimates time to full charge at the measured input, accounting for rising leakage. It omits the estimate when the input cannot cover full-bank leakage. A stalled bank reports its total leakage. The energy tooltip reports only the portion supplied by the grid.
- **Aquilo freezing (`heating_energy = "1MW"`):** An unheated finished gate on Aquilo freezes natively (`entity.frozen`).
   - Charging and departures stop. An incoming trip can still form a receiving veil.
  - The gate shows one shared frosted base and a frosted upper arch, both without status lamps.
  - Station layouts add only their cropped ramp over this base. Neither the whole frozen building nor a floor-frost companion is duplicated for tracks.
  - Factorio never freezes `container` or `simple-entity-with-owner` prototypes. Construction Sites and Assembling Stargates therefore spawn a hidden, zero-collision `assembling-machine` (`bte-stargate-thermometer`, `1 MW` heating) over their footprint (`storage.cold`).
  - The thermometer drives the frost overlays (`bte-stargate-site-frost` and assembling variations `7–12`). Sites still accept deliveries and finish assembly.

## 3D model notes

All Stargate sprites (`construction-site`, `assembling-1..5`, `stargate`, `remnants`, icons, and map markers) come from `tools/sprites/lib/stargate-parts.js` and `models/stargate*.js`. Commands are in [`docs/dev/generated-assets.md`](../../docs/dev/generated-assets.md). The rules for shapes, colors, wear, and contrast that all mods share are in [`docs/dev/sprite-modeling.md`](../../docs/dev/sprite-modeling.md). The Stargate emulator, [`tools/html-emulator/stargate/`](../../tools/html-emulator/stargate/index.html), previews layers and audio.

- Vertical structures lean slightly inward (`lean()`) above `y = 0`, so side faces stay readable in orthographic projection.
- Concrete basin tiles sample vanilla `refined-concrete.png` via `FACTORIO_DATA`.

### Blender final renders

- The rear concrete apron descends from the north rim to the low bed under the ring over 7.75 tiles. The grade eases to level at both ends and blends into the side decks outside the rail lanes.
- It replaced a vertical rear wall, which read as a dark stripe through the portal.
- The rail tops follow their own ramp profile. Only the supports reach down to the sloping concrete.

Blender Cycles renders the building, floor, upper arc, track, station bodies, frozen pictures, and shadows (`node render.mjs ... --blender`, `tools/sprites/blender.js` and `blender.py`). The glow layers (lamps, veil, opening, closing, splash) stay WebGL.

- Both renderers use the same models, camera, and canvas, so every sheet keeps its WebGL size, crop, and shift. WebGL remains the quick draft view.
- The page records each lit pass as a scene snapshot. Blender renders the snapshots, cached in `out/<model>.blender/` until the scene or `blender.py` changes. The page then renders the model again with Blender's images in place.

The port must keep these fixes. Each one was found as an artifact in the sheets:

- Parts wholly cut by the `top` and `low` clipping planes are left out. Drawn transparent, their stacks at the capacitors exhausted Cycles' transparent bounces, which renders opaque black.
- Each part is lifted by a different fraction of a pixel, so overlapping coplanar faces (the floor curbs at its corners) do not shadow each other black.
- Transparent parts (decals, the veil) cast no shadow and emit no light, as in WebGL. Otherwise the remnants' scorch marks darken the floor twice.
- The west capacitor bank casts a short shadow from its plinth, feet, and lower ribs. Parts more than 0.9 tile above the rim, including the terminal busbars and overhead leads, stay visible but carry `noCastShadow` in both renderers. This keeps the cable silhouette off the rear slope.
- The shadow catcher leaves faint noise over the whole ground plane. Anything under 2% opacity is cleared so the shadow sheet crops.
- `lib/frost.js` is rebuilt node for node, with the same value-noise construction on Blender's white noise. Output passes through three.js's ACES curve so Blender pictures match the WebGL glow layers.

**Surface wear.** The gate is new, high-tech machinery in daily use, so it shows handling and light grime but almost no rust. Each material in `lib/stargate-parts.js` names a `WEAR` preset, and `weather()` in `blender.py` applies it:

- Edges come from a bevel normal, which also softens hard edges in the shading. Crevices come from ambient occlusion, and the rest from world-space noise. The geometry and the sprite outlines do not change.
- Materials without `userData.wear` render as before, so older models are not affected. WebGL drafts show the colors without wear.
- Rivets must be at least 3 px wide at 64 px per tile to show in game. The `studs` option of `lib/textures.js` draws them at that size.
- `lib/machines.js` holds the parts, palette, and wear presets that all buildings share. `lib/stargate-machines.js` places the gate's finer machinery: the west transformer and field coil, the east arc chamber, tank, and solenoid, windings, cable trays, leads, and the desk's keys. The transformer and the arc chamber stand on the cabinets in the north corners and rise about a tile above the platform's north edge. `machinery()` adds each part in the construction stage that builds its bank, tower, or front rack, and `wreckage()` leaves a burnt coil and tank in the ruin. Its parts merge into one mesh per material, split at the arch's cut so the `top` layer can leave out the lower ones.
- The lamps, veil, track, and shadow sheets do not depend on wear. To refresh only the lit pictures, use `--only=main,top,frost,top-frozen,chevrons-left,chevrons-right` for the gate, `--only=main,frozen` for the site and stages, and `--only=main` for the ruin.

**Finish.** After Blender, `render.js` sharpens the lit sheets and deepens their shadows (`grade` in `models/stargate.js`):

- The raw renders looked soft beside vanilla machines. The darkest 5% of the gate's pixels were at 11 to 18 of 255 on the machinery, against 2 to 5 on the rocket silo, nuclear reactor, and beacon. The detail finer than one pixel varied by 7 to 12 levels, against 11 to 15 on most vanilla machines. With the finish, the machinery measures 1 to 7 and 11 to 17.
- The floor gets only a fifth of the effect, so it still matches vanilla concrete. The ruin is sharpened without darker shadows.
- The upper arch and the picture under it get the same finish. They differ by 5.0 levels on average, against 4.4 before, and show no seam in game.
- The finish needs no new Blender render. After changing `grade`, run the export command again: it uses the cached Blender images and takes under a minute.

Blender's sky dome, camera fill, and their strengths are set at the top of `blender.py`. The inside of the ring's lower arc renders darker than in WebGL, because Blender shadows the ambient light that WebGL's environment adds everywhere.

## The veil

The original portal sheets sit six sprite pixels (6/64 tile) too far south against the remodeled emitter. The rim masks and original cover show the offset at the lower center of the double-track opening. Both veil halves, the transition, and the transit effects share the correction. The physical portal plane and rails do not move.

The open portal is a cover (a deep teal disc with normal blending) under its additive light. Both sit at the front of the ring's core, just behind the lamp circle on its front face (`VEIL_Z`, `veil()`, and `veilDepth()` in `tools/sprites/lib/stargate-parts.js`). In the ring's middle plane, the 50° camera showed the veil a third of a tile above the lamps.

The game draws the veil twice, each time whole:

- **Back part** (`cover-veil-back`, `glow-veil-back`): a companion under every entity but over the track and floor. Its cover is at 50 %.
- **Front part** (`-front`): a companion over every entity. Its cover is clear over the bottom 10 % of the disc and opaque from 90 % of the way up (`veilFront()`).
- The light is split between the parts in the same proportion. Where nothing stands between them, they add up to one veil.

The camera makes this work without sorting:

- From 50°, a point at height `h` above the deck on the veil lies on the line of sight to the ground `h / tan 50°` tiles behind it.
- Anything behind the ring, track included, shows higher up the veil and fades into the portal under the front part.
- Anything in front of the ring overlaps only the thin bottom of the gradient. A carriage roof at the ring is veiled a little, a Spidertron body there more.
- An earlier design split the veil at the ring's center into a lower half sorted with entities and an upper half over Spidertrons. That was harmless for light only. With a cover, it cut trains in front of the veil in two, swallowed a wagon once its center passed the ring, and left a seam where the halves met.
- The splashes draw on `explosion`, over the front part, which would otherwise dim them.
- The base is always below the back veil, so its inner walls show through without a separate inner-wall sprite.
- Closing fades the veil over the same base. Restoring a whole wall above the collapse on its first tick used to cause a flash.

**The light** (`glow-veil`) is additive: fine ripples from every direction, lit from a core in the middle.

- 28 wave trains with directions spread by the golden angle, so none dominates. A few broad trains always read as a grid.
- A slow drifting warp, and six surges. Each surge is a slightly bigger swell that rises in a new place and fades before revealing where it began.
- Every term repeats a whole number of times per loop.
- The glints face the core, so they form loose rings around it, brightest and densest in the middle. No extra glow is added.

The [kawoosh](kawoosh.md) opens the gate over 192 ticks (48 frames, plus one held slot). A white crest draws the mist in from the rim. The surface stretches outward, the sides draw in, and the outer spray follows the center back through the ring. One rebound settles into the veil. The renderer calculates the motion of the spray offline. Both gates play the same sheets.

**Deadly opening burst** is on by default. `Review.configuration_changed` turns it off in a save that has never reviewed the setting, which means that the save comes from 0.1. The settings review that opens after the update then shows it off. The mod can only see the save, so this does not apply to new games of players who had 0.1 installed.

With the setting on, `scripts/hazards.lua` holds characters in the zone at ignition. It checks the zone again at tick 64, the first frame at full extension (frame 16). Closing the connection releases held characters immediately. Each burst retains its own link so that a new connection at the same gate cannot trigger the old strike. `ZONE` follows what the foam covers on the screen. Relative to the building center, it is 9 tiles wide from `−3` to `3` (the ring's opening), 6 tiles wide from `3` to `10` (the column), and 4 tiles wide from `10` to `11` (its tip). The column stops 4 tiles in front of the gate. An earlier zone covered the whole width of the gate and destroyed a tank 3 tiles beside the foam. The holding, damage, and ghost removal checks all catch every entity whose collision box reaches into the zone (`touched`), and use the same [sprite measurements](kawoosh.md#factorio-integration). Remnants have no collision box, so the strike clears them up to 1.5 tiles outside the zone (`WRECK_REACH`). It does so before it destroys anything, so what a burst leaves stays until the next one. The hidden parts that a gate places later, such as the veil as it opens, have `preserve_ghosts_and_corpses` for this. `INSET` keeps out boxes that only share an edge with the zone, such as those of a gate right beside this one.

An automatic locomotive that waits at the entry signal is destroyed. It stops with its center 11 tiles and its front 8.4 tiles south of the building center, and the zone ends at 11. A signal on the fourth tile in front of the gate moves the front to 12.4 tiles. One on the third tile leaves it at 10.4, still in the zone.

The same setting makes two other parts of the opening dangerous:

- **Forming veil:** From ignition until the gate opens (192 ticks), `burn` checks the [portal zone](#collision-barriers-and-portal-trigger-zone) every tick. It kills every character, vehicle, and unit whose center is inside, so nothing can walk through the ring before the strike. A receiving gate's barrier already keeps most travelers out.
- **Arcs:** Each strike during charging and discharge calls `Hazards.shock`. It deals 4 electric damage to characters on foot and units within 2 tiles of the ring (a line 5 tiles to each side of its center). A full charge is about 45 strikes, or 180 damage before resistances. Vehicles protect their riders. Units take the damage without an attacker, so they do not turn on the gate.

`bte-stargate-kawoosh-back` draws the back veil. `bte-stargate-kawoosh` draws the mist and the front veil above the arch. `tools/sprites/kawoosh-bake.mjs` prepares the end of the veil loop with the same covers and additive lights as the open gate. The companions take over on loop frame 0. Closing dissolves the open veil. `start_fade` draws `bte-stargate-veil-fade-back` and `-front` (the companions' own sheets, on their layers) at the loop frame each companion shows, then removes the companions. `Gate.fade_veils` eases the tint of both, and the veil light's intensity, from full to zero over `FADE_TICKS` (60 ticks), then destroys them. It runs from `on_tick` only while `storage.veil_fades` holds a fade, because a switched-off gate is no longer polled. A gate that closes while still forming fades its kawoosh the same way. Closing adds no sheets of its own.

`scripts/gate.lua` runs startup from two saved deadlines:

1. A full capacitor discharges for 60 ticks. A switch, circuit, or freeze can cancel startup.
2. The last debit tick prevents a GUI refresh or save reload from spending the same energy twice.
3. The veil forms for 192 ticks, while the kawoosh plays.
4. Only the handoff to the stable veil sets `record.open`, releases the departure signal when the exit is clear, and starts scanning for travelers.

### Receiving veil

`Gate.hold` adds one hold per traveler or train and `Gate.end_receive` removes it. A traveler holds the veil while in limbo. A train holds it from the moment the gate accepts it (`start()` in `railway.lua`) until its tail has cleared the ring. Separately, `Gate.enter` counts individual objects in limbo (`inbound`) for `I`. `record.open` permits departures. `record.receiving` controls the temporary veil and barrier independently.

1. **Forming:** `engage_receiver` runs from `advance_link` on the tick the sender's discharge ends and its veil starts forming. It sets `ignite_at` to that tick, so `advance_receiver` starts the receiver's kawoosh in the same `apply`, ending on the sender's `veil_from`. At ignition `scripts/hazards.lua` tests entity centers against the lethal rows before placing the barrier. A link already open on load (an older save) settles the receiver at once.
2. **Steady:** Both veils settle together. While the link exists, `Gate.end_receive` sets no idle timer, so the veil stays between arrivals. The receiver cannot close the link: `Gate.set_enabled` refuses a passive gate, and its circuit stop is ignored.
3. **Closing:** `stop_end` sets `receive_until` to the shutdown tick when nothing holds the veil, so the receiver fades with its sender. Otherwise the last `Gate.end_receive` starts the `180`-tick idle timer. If an accepted train never sent a carriage, the fade starts at once. A [failed gate](#a-gate-that-fails) does not wait for what holds the veil. The normal `60`-tick fade plays, and the barrier stays in place through it.

Only a live connection accepts a traveler or a train, and each holds the veil from then on. After a planned shutdown, the receiver is therefore still open for every arrival. Nothing opens it again.

### A gate that fails

`shutdown` calls `Gate.fail` if a gate has no energy left, cannot pay a travel cost, or freezes. `Railway` calls it too if that happens while a train still goes in after a planned shutdown.

1. Both veils start to fade on the same tick, whatever holds them. The holds stay, so both gates are locked until everything in transit has come out.
2. `Gate.cut_train` [cuts the trains](railway.md#cut-trains) going in and marks the carriages in limbo as lost.
3. `Gate.lose_travelers` marks the travelers in limbo as lost. `finish()` in `transfer.lua` places each one at its usual time, with a glow 1.5 times as large, and passes it to `Hazards.destroy`. Riders die with their vehicle.

The gate record stores the counts, phase, and deadlines. Rebuild adopts old transfers and preserves their existing deadlines.

### Veil lighting and timing

`scripts/charge_arcs.lua` draws only single strikes. They grow more frequent while the bank charges and run at the full-charge rate through the discharge. `ChargeArcs.stop` removes the bolts and lights when the veil starts forming.

The veil owns a separate cyan light. Its intensity rises smoothly to 0.70 at 80% of formation and returns to the steady 0.55 at tick 180. The last three opening frames therefore match the settled light at night.

Two rules keep the handoff to the open veil smooth:

- The opening's surface runs at the loop's pace and ends one frame before the loop's first frame.
- Entity animations run on the game tick, so each veil companion has one variation per frame, each starting the loop at a different frame. `show_veil` picks the variation for its first frame on the tick it places the companion and stops the kawoosh there, so the two never draw together.

The Stargate emulator (`tools/html-emulator/stargate/`, `?out=blender` for the Blender renders) uses the game's active veil and shutdown. **Activate** plays the [kawoosh sequence](kawoosh.md) from its source layers.

## Gate sounds

[`prototypes/entities.lua`](../prototypes/entities.lua) sets the playback gains. These are linear multipliers before distance attenuation or the emulator's **Volume** slider. The files below are 48 kHz mono Ogg Vorbis in [`resources/audio/`](../resources/audio/). Each name omits `stargate-` and `.ogg`.

| Sound | Gain | Duration | When it plays |
| --- | ---: | ---: | --- |
| `hum` | 0.80 | 4 s loop | From charging through discharge, veil formation, and operation. |
| `open` | 0.80 | 4.1 s | Once at ignition. The echo continues for 0.9 s after travel becomes possible. |
| `close` | 0.64 | 2 s | Once when the veil starts to fade. The rush lasts 1 s and the echo lasts another 1 s. |
| `wagon-1` to `wagon-6` | 0.49 | 0.67 s each | One random whoosh on entry and another on exit for each carriage. |
| `traveller-1` to `traveller-6` | 0.39 | 0.67 s each | The same for each traveler: a softer whoosh, 20% quieter than a carriage's. |
| `person-1` to `person-6` | 0.80 | 1.2 s each | A random splash alongside each character's whoosh. |
| `vehicle` | 0.80 | 2.5 s | The splash for vehicles and units. |
| `train-body` | 0.80 | 1.4 s | Bubbling starts with the first carriage at each gate. |
| `train-body-loop` | 0.80 | 2 s | Repeats every second while carriages are passing. |

The `Visuals.update` function in [`scripts/gate_visuals.lua`](../scripts/gate_visuals.lua) runs the hidden recipe while an engaged gate receives more power than the bank leaks. A precharged gate starts the loop at discharge. A disengaged gate stays silent while topping up. During startup and operation, the machine stays in `working` status so its `working_sound` continues at the same gain. Only `record.open` permits travel and starts the upkeep draw.

Each charging strike plays `bte-stargate-charge-zap` at its source chevron. This uses the base game's accumulator closing sound at gain 1.00. Strikes stop at ignition.

The [opening and closing cues](kawoosh.md#opening-sound) follow veil visibility. Cancelling during discharge stops the hum and arcs without playing a closing cue. Cancelling during formation starts the closing cue because the veil is already visible. Factorio lets the opening sound finish once triggered.

The [traveler splash](portal-transit.md#crossing-sounds) and [train bubbling](railway.md#crossing-sounds) keep their own gains. Carriages pass at speed, so their whoosh strikes harder and is brighter than a traveler's. But they add up, above all when two trains cross, so it has little hiss and is only 2 dB louder. Two trains of 12 carriages at 30 tiles/s peak about 3 LU above the crossing of a vehicle (the crossing clips alone, without engines and wheels). The author found a sharper whoosh at 0.56 (4 LU above) tiring, and a darker one at 0.42 (2 LU above) too weak. Only train carriages apply a further reduction above 30 tiles/s. See [audio generation](../../docs/dev/generated-assets.md#stargate-crossing-sound-references) and [listening checks](testing.md#checking-the-sound-mix).
