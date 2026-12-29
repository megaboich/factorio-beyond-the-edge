# Factorio 2.1 Prototypes and Data Stage

Cross-mod rules and engine traps for Factorio 2.1 `data.lua` and `data-final-fixes.lua` files. Each quirk records how it was established.

## Recipe and Item Rules

- **Recipe categories:** Recipes use `categories = {"..."}`, not the older `category` field.
- **Probabilistic products:** Use `independent_probability`, not the older `probability` field.
- **Productivity:** Set `allow_productivity = true` explicitly on production recipes intended to support productivity modules.
- **Multi-output recipe icons:** Multi-output recipes need an explicit `icon`, `icons`, or `main_product`. Keep explicit layered `icons` for multi-output recipes and use `main_product` for ordinary single-output recipes.
- **Signal icons in chat:** `[virtual-signal=<name>]` in `LuaForce.print` shows the icon followed by the text `[Virtual Signal: <localised name>]`. `[img=virtual-signal/<name>]` shows only the icon. Seen in window captures of 2.1.28 with Stargate messages. `[gps=x,y,surface]` also prints its coordinates.
- **Signal panel visibility (`hide_from_signal_gui`):** When `hide_from_signal_gui` is unset, Factorio defaults it to `true` whenever a recipe's icon (or the first layer of `icons`) matches an existing item, fluid, or virtual signal. Process recipes that should appear in circuit signal pickers must set `hide_from_signal_gui = false` explicitly (established via `--dump-data` and in-game circuit signal panel verification on Space Lab).
- **Item-like prototype types:** `type = "item"` ingredients and results may refer to item-like prototype types. Yumako, Jellynut, and Bioflux are `capsule` prototypes, so prototype guards must not check only `data.raw.item`.
- **Science packs:** Science packs are `item` prototypes on this installation. Helper code checks `data.raw.item` before `data.raw.tool`.
- **Sound definitions:** Use explicit sound definitions rather than undefined globals such as `sounds.machine_open` or `sounds.machine_close`.
- **Runtime tinting:** Tinting is multiplicative. Strongly colored source sprites may not tint to the requested hue. Prefer neutral source art for colorized icons and glow masks.
- **Status icons per entity state:** the engine's frozen alert and power icons cannot be switched per entity at runtime. The Stargate hides them in the prototype (`alert_icon_scale = 0` on the gate, `render_no_network_icon = false` and `render_no_power_icon = false` on its electric energy interface) for good: its frost and unlit lamps already show both states, and its window explains them.
- **Runtime color on a companion:** a `simple-entity-with-owner` whose picture layer sets `apply_runtime_tint = true` (here with `draw_as_glow = true` and normal blending) takes any color from `LuaEntity.color` at runtime. That gives a dynamic color without one graphics variation per color. A Stargate graphics probe (`tests/factorio.sh graphics`) screenshotted a white console sheet drawn green and red on two gates, by day and at night (`stargate/scripts/gate_visuals.lua`, `show_console`). Writing `entity.color` every few ticks fades the tint, and only the layers with the flag change. The gate's lamps use this to turn from red to yellow to cyan (2.1.28 graphics probe, `Gate.fade_lamps`).

## Locale, Alerts, and Freezing

- **Recycling recipe locale keys:** An auto-generated recycling recipe names its item through `entity-name.<item name>`. An item whose `place_result` has a different name still needs that key, or the recycling recipe displays "Unknown key" (found as a prototype-locale test failure).
- **Localised string parameter limit:** A localised string takes at most 20 parameters. A tooltip listing many lines must nest each line in its own sub-list (`stargate/data-final-fixes.lua`).
- **Without Space Age:** `surface_conditions` fail to load unless `feature_flags["space_travel"]` is set ("Surface conditions require space-travel"), and `heating_energy` fails unless `feature_flags["freezing"]` is set ("Freezing is disabled"). Guard them with the feature flags rather than `mods["space-age"]`. Found by `--dump-data` with Space Age switched off (`BTE_VANILLA=1`).
- **Space Age without Quality:** Space Age only recommends Quality (`"+ quality >= 2.1.0"` in its `info.json`), so players can switch Quality off and keep Space Age. `mods["space-age"]` then does not imply quality modules or their technologies; referencing them stops the game from loading ("technology with name 'quality-module-3' does not exist"). Guard them with `mods["quality"]`. Found from a player bug report and reproduced by `--dump-data` with `BTE_NO_QUALITY=1`.
- **Base game beams:** the Tesla turret beams are Space Age only. The Destroyer's `electric-beam` is the nearest base game beam, but it has `target_offset = {0, -0.5}` (it aims at a target's body), so chained segments drawn with it meet half a tile apart unless the offset is cleared (seen in game, `stargate/prototypes/entities.lua`).
- **Frozen alerts and entity types:** The frozen icon is an alert icon placed by `alert_icon_shift` and hidden by `alert_icon_scale = 0`. `icon_draw_specification` moves only alt-mode icons. Only machine types freeze: chests, accumulators, electric energy interfaces, and simple entities never freeze, even when `heating_energy` is set (headless probe on Aquilo).
- **Warming one building:** `heating_energy` belongs to the prototype and `entities_require_heating` to the planet, so a building cannot be exempt from freezing on one planet only. A hidden `heat-interface` over the footprint with `heating_radius = 0`, no connections, and a fixed temperature of 1000 kept a gate warm on a heated-only Nauvis. Inserters touching the footprint still froze (2.1.28 headless probe with Winter is Coming 1.10.1).
- **Entities copied by another mod:** a JSON migration can rename a copy that another mod generated (`wic-summer-entity-bte-stargate`) back to the original, even when the copy's prototype no longer exists. Without the migration, the game deletes those entities on load (2.1.28 headless probe).
- **Overridden entity flags (`no-copy-paste` and `not-selectable-in-game`):** Putting `"no-copy-paste"` or `"not-selectable-in-game"` in `flags` does nothing in the data stage because Factorio's C++ prototype loader overwrites both from `allow_copy_paste` (default `true`) and `selectable_in_game` (default `true`), even though `--dump-data` still lists the raw `flags` strings. Always set `allow_copy_paste = false` and `selectable_in_game = false` directly on the prototype (established via `prototype-api.json` and runtime `LuaEntityPrototype.has_flag` check on Stargate).

## Animation Speed

- **Crafting machines play animations at half their crafting speed:** Frames per tick are `animation_speed * crafting_speed * 0.5`, so a machine with crafting speed 2 plays the prototype value unchanged. Measured on the Growth Facility's fans in 2.1 graphics probes with a screenshot every 2 ticks: multipliers of 0.50, 1.00, 2.0, and 4.5 at crafting speeds 1, 2, 4, and 9, without `perceived_performance`. `WorkingVisualisation::constant_speed` turns the adjustment off, according to the API docs.

## Prototype Organization and Validation

- **Scripted discovery:** A technology with `research_trigger = {type = "scripted", icon = ..., trigger_description = ...}` can show a custom requirement without a science unit. `LuaForce.script_trigger_research` completes it. A 2.1.25 headless Stargate test set the force's Fulgora scrap statistic to 9,999 and then 10,000. The recipe unlocked only at the threshold. `get_item_production_statistics(surface).get_input_count("scrap")` reports production for that force and surface, without a breakdown by source.
- Keep prototype code in feature-sized files. Duplicate constants across data and runtime stages when sharing them would couple incompatible Factorio load phases.
- Validate resolved `data.raw`. Source inspection alone does not catch prototype normalization or changes from other installed mods.

### Manual `--dump-data` Inspection

For fields that `./tests/run-prototype-tests.sh` does not cover, or to check interaction with other installed mods, dump with the standalone Factorio installation:

```sh
"/Applications/factorio.app/Contents/MacOS/factorio" \
  --mod-directory "$HOME/Library/Application Support/factorio/mods" \
  --dump-data
```

Fall back to the Steam binary when needed:

```sh
"$HOME/Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/MacOS/factorio" \
  --mod-directory "$HOME/Library/Application Support/factorio/mods" \
  --dump-data
```

The dump is written to `~/Library/Application Support/factorio/script-output/data-raw-dump.json`. When inspecting manually:

1. Build the changed mods with `./make.sh`.
2. Confirm the log loads each changed mod's `data.lua` (and `data-final-fixes.lua` when present) at its current version and exits without error.
3. Assert the exact resolved fields changed by the task that automated prototype tests do not cover, such as icons, module effects, productivity, fluid box details, sounds, and graphics.
4. Note any unrelated user mods loaded from the shared mod directory because they can alter resolved prototypes.

## Mod-Specific Prototype Constraints

- **Space Lab:** Load science-pack surface overrides through `data-final-fixes.lua` so they run after other data-stage changes, and mutate existing vanilla recipes rather than adding duplicates. Each growth recipe owns one of the four `crafting_machine_tint` channels, so a new growth recipe needs a free channel ([`spacelab/docs/growth-facility.md`](../../spacelab/docs/growth-facility.md)).
- **Warp Drive:** State overlay frame counts are duplicated in `warp-drive/prototypes/entities.lua` and `warp-drive/scripts/visuals.lua`, and the circuit wire points follow the 3D model's terminal. Change them together ([`warp-drive/docs/architecture.md`](../../warp-drive/docs/architecture.md)).
- **Stargate:** The construction bills (Space Age and base game) are written only in `stargate/prototypes/construction.lua` (mirrored by `stargate/README.md` and `stargate/tests/prototypes.py`). `data.lua` publishes the chosen bill as the `bte-stargate-construction-bill` mod-data so other mods can replace it, and `data-final-fixes.lua` rounds every amount up to whole stacks so a delivery cannot overshoot. The gate's 14x14 footprint is offset so its center is its position plus `(1, 1)` (`CENTER`), and every sprite shift follows the boxes. The complete body and ramp draw under the back veil and travelers; only the upper arch and front veil draw above travelers. Each lamp belongs to one neutral glow mask tinted cyan or red. Power figures live in the `bte-stargate-power` mod-data ([`stargate/docs/architecture.md`](../../stargate/docs/architecture.md), [`docs/power.md`](../power.md)).
- **Round geometry foreshortening:** Round parts of every building are squashed front to back by `ROUND_DEPTH = 0.78`; see [`sprite-modeling.md`](sprite-modeling.md#round-parts).
