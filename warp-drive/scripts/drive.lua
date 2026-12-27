local Anomalies = require("scripts.anomalies")
local CircuitSignals = require("scripts.circuit_signals")
local Shockwaves = require("scripts.shockwaves")
local Visuals = require("scripts.visuals")

---@alias WarpMode 'warp'|'detector'

---@alias WarpPhase 'idle'|'charging'|'warp'|'cooldown'|'detecting'|'detector-offline'

---@class WarpConditionInput
---@field enabled boolean?
---@field first_signal SignalID?
---@field second_signal SignalID?
---@field comparator string?
---@field constant integer?

---@class LegacyWarpOutputs
---@field [string] SignalID|boolean|nil `output_<reading>_enabled` and `output_<reading>_signal`, with a prefix in tags.

---@class WarpTags
---@field bte_warp_drive_activate WarpConditionInput?
---@field bte_warp_drive_deactivate WarpConditionInput?
---@field bte_warp_drive_detector_start WarpConditionInput?
---@field bte_warp_drive_detector_stop WarpConditionInput?
---@field bte_warp_drive_read_on boolean?
---@field bte_warp_drive_input_networks CircuitNetworkSelection?
---@field bte_warp_drive_output_networks CircuitNetworkSelection?
---@field bte_warp_drive_output_signals table<string,SignalID|false>?
---@field bte_warp_drive_mode WarpMode?

---@class WarpCondition : WarpConditionInput
---@field enabled boolean
---@field first_signal SignalID?
---@field second_signal SignalID?
---@field comparator string
---@field constant integer

---@class WarpBounds
---@field left number
---@field right number
---@field top number
---@field bottom number
---@field platform_top number
---@field has_foundation boolean
---@field asteroid_strip BoundingBox

---@class WarpRecord
---@field entity LuaEntity
---@field surface LuaSurface|false|nil
---@field platform LuaSpacePlatform|false|nil
---@field platform_index integer
---@field cooldown_until integer
---@field state WarpPhase
---@field mode WarpMode
---@field direction number
---@field activate WarpCondition
---@field deactivate WarpCondition
---@field detector_start WarpCondition
---@field detector_stop WarpCondition
---@field detector_on boolean
---@field read_on boolean? Whether the drive publishes its readings. Nil means yes.
---@field output_signals table<string,SignalID|false>? Chosen signal per reading. False means cleared, nil the default.
---@field publisher CircuitPublisher?
---@field input_networks CircuitNetworkSelection? The wire colors the drive reads. Nil means both.
---@field output_networks CircuitNetworkSelection? The wire colors that carry its readings. Nil means both.
---@field bank PowerBankState?
---@field power_options PowerBankOptions?
---@field power_options_buf PowerBankOptions?
---@field animation LuaEntity?
---@field circuit_output LuaEntity?
---@field detector LuaEntity?
---@field support LuaEntity?
---@field charge LuaEntity?
---@field field_hum LuaEntity?
---@field power LuaEntity?
---@field last_distance number?
---@field warp_level number?
---@field requested_warp_level number?
---@field detector_power number?
---@field detector_power_ratio number?
---@field support_power number?
---@field support_demand_watts number?
---@field power_input_count number?
---@field power_sample_watts number?
---@field power_sample_support_watts number?
---@field reserve_energy number?
---@field migrated_reserve_energy number?
---@field support_sample_demand_watts number?
---@field support_sample_joules number?
---@field support_sample_watts number?
---@field warp_target number?
---@field support_check_after integer?
---@field speed_exit_at integer?
---@field warp_sound_next_tick integer?
---@field warp_background_sound_index integer?
---@field charge_sound_next_tick integer?
---@field charge_sound_step integer?
---@field power_network_id integer?
---@field practical_cached boolean?
---@field power_disabled boolean?
---@field power_idled boolean?
---@field bounds_dirty boolean?
---@field asteroid_sweep boolean?
---@field name_tagged boolean?
---@field last_exit_reason string?
---@field warp_warning 'power'|'speed'|nil
---@field power_mode 'experimental'|'practical'|nil
---@field warp_ramp_state 'stabilizing'|'reserve'|'power-limited'|'accelerating'|'engine-limited'|nil
---@field lightning_bounds WarpBounds?
---@field anomaly_bounds WarpBounds?
---@field anomalies WarpAnomaly[]?
---@field anomaly_tick integer?
---@field anomaly_field_since integer?
---@field anomaly_field_until integer?
---@field shockwave_tick integer?
---@field shockwaves_sent integer?
---@field last_arc_spike integer?
---@field visual_activation_until integer?
---@field shockwave_reach number?
---@field next_charge_arc_tick number?
---@field visual_glow_level number?
---@field visual_speed number?
---@field shockwaves WarpRing[]?
---@field arc_spike_ready integer[]?
---@field arc_spike_target integer[]?
---@field visual_glow LuaRenderObject?
---@field visual_interior LuaRenderObject?
---@field visual_state string?

---@class LegacyWarpRecord : WarpRecord
---@field enabled boolean?
---@field circuit_enabled boolean?
---@field empty_engage_signal_migrated boolean?
---@field circuit_first_signal SignalID?
---@field circuit_second_signal SignalID?
---@field circuit_comparator string?
---@field circuit_constant integer?

local Drive = {}

local DRIVE_NAME = "bte-warp-drive-controller"
local DRIVE_ITEM_NAME = "bte-warp-drive"
local POWER_NAME = "bte-warp-drive-power-interface"
local SUPPORT_NAME = "bte-warp-drive-support-load"
local DETECTOR_NAME = "bte-warp-drive-detector-load"
local CHARGE_NAME = "bte-warp-drive-charge-buffer"
local LEGACY_POWER_NAMES = {
  SUPPORT_NAME,
  DETECTOR_NAME,
  "bte-warp-drive-charge-buffer-100mj",
  "bte-warp-drive-charge-buffer-1gj",
  "bte-warp-drive-charge-buffer-10gj",
  CHARGE_NAME
}
local CIRCUIT_OUTPUT_NAME = "bte-warp-drive-circuit-output"
local ANIMATION_NAME = "bte-warp-drive-animation"
local FIELD_HUM_NAME = "bte-warp-drive-field-hum"
local PRACTICAL_TECH = "bte-practical-warp-drive"
local CHARGE_JOULES_PER_KG = 100
local TICKS_PER_SECOND = 60
local WARP_BOOST_PER_LEVEL = 10
-- The drive's readings by the letter of their default signal: warp level, distance to the destination,
-- charge of the reserve, speed, and tachyon density. Only the density exists before Practical research.
Drive.OUTPUT_KEYS = {"W", "D", "C", "S", "T"}
local OUTPUT_DEFAULTS = CircuitSignals.defaults(Drive.OUTPUT_KEYS)
-- Until 0.2.1 each reading had its own switch and signal field. The flag is the switch's default.
local LEGACY_OUTPUTS = {
  W = {"output_warp", true},
  D = {"output_distance", false},
  C = {"output_charge", true},
  S = {"output_speed", true},
  T = {"output_tachyon_density", false}
}
-- The comparator that is true exactly when the keyed one is false.
local INVERSE_COMPARATORS = {
  [">"] = "≤",
  ["<"] = "≥",
  ["="] = "≠",
  ["≥"] = "<",
  ["≤"] = ">",
  ["≠"] = "="
}
-- Warp engagement conditions, then Tachyon Science Boost detector conditions.
local CONDITION_KEYS = {"activate", "deactivate", "detector_start", "detector_stop"}
local COMPANION_FIELDS = {
  [POWER_NAME] = "power",
  [CIRCUIT_OUTPUT_NAME] = "circuit_output",
  [ANIMATION_NAME] = "animation",
  [FIELD_HUM_NAME] = "field_hum"
}
local CLONED_COMPANION_NAMES = {
  [POWER_NAME] = true,
  [CIRCUIT_OUTPUT_NAME] = true,
  [ANIMATION_NAME] = true,
  [FIELD_HUM_NAME] = true
}
for _, legacy_name in ipairs(LEGACY_POWER_NAMES) do
  CLONED_COMPANION_NAMES[legacy_name] = true
end
Drive.CLONED_ENTITY_FILTERS = {{filter = "name", name = DRIVE_NAME}}
for companion_name in pairs(CLONED_COMPANION_NAMES) do
  Drive.CLONED_ENTITY_FILTERS[#Drive.CLONED_ENTITY_FILTERS + 1] = {
    filter = "name",
    name = companion_name
  }
end
local SECONDARY_INPUT = defines.electric_interface_mode.secondary_input

function Drive.init_storage()
  storage.drives = storage.drives or {}
end

---@return table<integer,WarpRecord>
function Drive.records()
  Drive.init_storage()
  return storage.drives
end

-- Drives needing per-tick work (charging/probing bank, shockwaves, anomalies, or active warp).
-- Built lazily so saves reloaded without a version bump migrate on their first tick.
---@return table<integer,WarpRecord>
function Drive.active_records()
  local active = storage.active_drives
  if not active then
    active = {}
    for index, record in pairs(Drive.records()) do
      active[index] = record
    end
    storage.active_drives = active
  end
  return active
end

---@param record WarpRecord
function Drive.wake(record)
  if record and record.platform_index then
    Drive.active_records()[record.platform_index] = record
  end
end

---@param record WarpRecord
function Drive.sleep(record)
  if record and record.platform_index and storage.active_drives then
    storage.active_drives[record.platform_index] = nil
  end
end

---@param platform_index integer
---@return WarpRecord?
function Drive.get(platform_index)
  return Drive.records()[platform_index]
end

--- A copy of an activate or deactivate circuit condition with every field normalized. A condition on a
--- signal whose item or quality no longer exists is switched off, because reading it raises an error.
---@param condition WarpConditionInput?
---@return WarpCondition
function Drive.normalize_condition(condition)
  condition = type(condition) == "table" and condition or {}
  local first, second = condition.first_signal, condition.second_signal
  local missing = false
  if first and not CircuitSignals.valid(first) then
    first, missing = nil, true
  end
  if second and not CircuitSignals.valid(second) then
    second, missing = nil, true
  end
  return {
    enabled = condition.enabled == true and not missing,
    first_signal = first,
    comparator = CircuitSignals.COMPARATORS[CircuitSignals.COMPARATOR_INDEX[condition.comparator] or 1],
    second_signal = second,
    constant = CircuitSignals.clamp(tonumber(condition.constant) or 0)
  }
end

-- Signal choices in the current format, from the separate fields of an older record or blueprint.
-- An output that was switched off becomes a cleared one.
---@param source LegacyWarpOutputs
---@param prefix string
---@return table<string,SignalID|false>
local function legacy_output_signals(source, prefix)
  local signals = {}
  for key, legacy in pairs(LEGACY_OUTPUTS) do
    local on = source[prefix .. legacy[1] .. "_enabled"]
    if on == nil then
      on = legacy[2]
    end
    local signal = source[prefix .. legacy[1] .. "_signal"]
    ---@cast signal SignalID?
    signals[key] = on and (signal or OUTPUT_DEFAULTS[key]) or false
  end
  return signals
end

---@param signals table<string,SignalID|false>?
---@return table<string,SignalID|false>
local function normalize_output_signals(signals)
  local normalized = {}
  for _, key in ipairs(Drive.OUTPUT_KEYS) do
    local signal = signals and signals[key]
    if signal and not CircuitSignals.valid(signal) then
      signal = false
    end
    normalized[key] = signal
  end
  return normalized
end

-- The record's signal choices. Converts an older record on first use, because a save can be reloaded
-- without a version change that would rebuild it.
---@param record WarpRecord
---@return table<string,SignalID|false>
local function output_signals(record)
  if not record.output_signals then
    local fields = record --[[@as LegacyWarpOutputs]]
    record.output_signals = normalize_output_signals(
      fields.output_warp_signal and legacy_output_signals(fields, "") or nil)
    for _, legacy in pairs(LEGACY_OUTPUTS) do
      fields[legacy[1] .. "_enabled"], fields[legacy[1] .. "_signal"] = nil, nil
    end
    fields.output_detector_power_enabled, fields.output_detector_power_signal = nil, nil
    fields.wired_output, fields.output_section, fields.last_signals = nil, nil, nil
  end
  return record.output_signals
end

--- The signal the drive publishes the reading `key` on, or nil when the player cleared it.
---@param record WarpRecord
---@param key string
---@return SignalID?
function Drive.output_signal(record, key)
  local chosen = output_signals(record)[key]
  if chosen == false then
    return nil
  end
  return chosen or OUTPUT_DEFAULTS[key]
end

---@param record WarpRecord
---@param key string
---@param signal SignalID?
function Drive.set_output_signal(record, key, signal)
  output_signals(record)[key] = signal or false
  if record.publisher then
    record.publisher.slots = nil
  end
end

---@param record WarpRecord
---@return boolean
function Drive.reads(record)
  return record.read_on ~= false
end

-- Switches a wire color on or off for the drive's conditions or its readings.
---@param record WarpRecord
---@param side "input"|"output"
---@param color "red"|"green"
---@param on boolean
function Drive.set_network(record, side, color, on)
  local key = side .. "_networks"
  record[key] = CircuitSignals.select(record[key], color, on)
  if side == "output" and record.publisher then
    CircuitSignals.set_outputs(record.publisher, record.entity, record.output_networks)
  end
end

---@param record WarpRecord
---@return boolean
function Drive.wired(record)
  local red, green = CircuitSignals.wires(record.entity, record.publisher)
  return red or green
end

--- The value of `signal` for the drive's conditions: the selected input colors added up, including
--- the drive's own readings on them. nil without a wire on those colors.
---@param record WarpRecord
---@param signal SignalID
---@return integer?
function Drive.input(record, signal)
  local red, green = CircuitSignals.inputs(record.entity, record.publisher, record.input_networks)
  if not (red or green) then return nil end
  return CircuitSignals.read(record.entity, signal, red, green)
end

-- Earlier versions had one mutually exclusive choice between automatic control and a single
-- level-triggered circuit condition, which gated detection before Practical research and exited
-- warp as soon as it turned false after it. Convert that condition into start/activate conditions
-- plus their exact inverse as stop/deactivate conditions, so migrated circuits keep their
-- behaviour; automatic warp control has no equivalent and becomes manual.
---@param record LegacyWarpRecord
local function migrate_legacy_engagement(record)
  local first = record.circuit_first_signal
  -- Older versions also silently supplied signal E; that default is cleared, not migrated.
  if first and first.type == "virtual" and first.name == "signal-E"
      and not record.empty_engage_signal_migrated then
    first = nil
  end
  local circuit = record.circuit_enabled == true
  local comparator = CircuitSignals.COMPARATORS[CircuitSignals.COMPARATOR_INDEX[record.circuit_comparator] or 1]
  ---@type WarpConditionInput
  local condition = {
    enabled = circuit,
    first_signal = first,
    comparator = comparator,
    second_signal = record.circuit_second_signal,
    constant = record.circuit_constant
  }
  record.activate = Drive.normalize_condition(condition)
  record.detector_start = Drive.normalize_condition(condition)
  condition.comparator = INVERSE_COMPARATORS[comparator]
  record.deactivate = Drive.normalize_condition(condition)
  record.detector_stop = Drive.normalize_condition(condition)
  record.detector_on = record.enabled ~= false and not circuit
  if record.last_exit_reason == "control-disabled" then
    record.last_exit_reason = "manual"
  elseif record.last_exit_reason == "circuit-condition" then
    record.last_exit_reason = "circuit-deactivate"
  end
  record.enabled = nil
  record.circuit_enabled = nil
  record.circuit_first_signal = nil
  record.circuit_comparator = nil
  record.circuit_second_signal = nil
  record.circuit_constant = nil
  record.empty_engage_signal_migrated = nil
end

---@param record WarpRecord|LegacyWarpRecord|{}
---@param entity LuaEntity
---@param platform LuaSpacePlatform
---@return WarpRecord
function Drive.normalize_record(record, entity, platform)
  ---@cast record LegacyWarpRecord
  record.entity = entity
  record.surface = entity.surface
  record.platform = platform
  record.platform_index = platform.index
  record.publisher = nil
  record.name_tagged = nil
  if record.activate == nil then
    migrate_legacy_engagement(record)
  end
  for _, key in ipairs(CONDITION_KEYS) do
    record[key] = Drive.normalize_condition(record[key])
  end
  if record.mode ~= "warp" and record.mode ~= "detector" then
    local practical = entity.force.technologies[PRACTICAL_TECH]
      and entity.force.technologies[PRACTICAL_TECH].researched
    record.mode = practical and "warp" or "detector"
  end
  if record.detector_on == nil then
    record.detector_on = record.mode == "detector"
  end
  record.output_signals = normalize_output_signals(output_signals(record))
  record.state = record.state or "idle"
  record.cooldown_until = record.cooldown_until or 0
  record.last_distance = platform.distance
  record.direction = record.direction or 0
  return record
end

---@param record WarpRecord
function Drive.destroy_support(record)
  if not record then
    return
  end
  if record.support then
    if record.support.valid then
      record.support.destroy()
    end
    record.support = nil
    record.support_sample_watts = nil
    record.support_sample_demand_watts = nil
    record.support_sample_joules = nil
  end
end

---@param record WarpRecord
function Drive.destroy_detector(record)
  if record and record.detector and record.detector.valid then
    record.detector.destroy()
  end
  if record then
    record.detector = nil
    record.detector_power = 0
    record.detector_power_ratio = 0
  end
end

---@param record WarpRecord
function Drive.destroy_charge(record)
  if record and record.charge and record.charge.valid then
    record.charge.destroy()
  end
  if record then
    record.charge = nil
  end
end

---@param record WarpRecord
local function destroy_power(record)
  if record and record.power and record.power.valid then
    record.power.destroy()
  end
  if record then
    record.power = nil
    record.power_sample_watts = nil
    record.power_sample_support_watts = nil
  end
end

---@param record WarpRecord
local function destroy_circuit_output(record)
  if record and record.circuit_output and record.circuit_output.valid then
    record.circuit_output.destroy()
  end
  if record then
    record.circuit_output = nil
    record.publisher = nil
  end
end

---@param record WarpRecord
local function destroy_animation(record)
  if record and record.animation and record.animation.valid then
    record.animation.destroy()
  end
  if record then
    record.animation = nil
  end
end

---@param record WarpRecord
function Drive.destroy_field_hum(record)
  if record and record.field_hum and record.field_hum.valid then
    record.field_hum.destroy()
  end
  if record then
    record.field_hum = nil
  end
end

---@param record WarpRecord
function Drive.destroy_companions(record)
  Drive.destroy_support(record)
  Drive.destroy_detector(record)
  Drive.destroy_charge(record)
  destroy_power(record)
  destroy_animation(record)
  Drive.destroy_field_hum(record)
  destroy_circuit_output(record)
  Visuals.reset(record)
end

---@param record WarpRecord
---@param field string
---@param name string
---@return LuaEntity?
local function find_companion(record, field, name)
  local entity = record and record.entity
  if not entity or not entity.valid then
    return nil
  end
  local companion = record[field]
  if companion and companion.valid
      and companion.surface.index == entity.surface.index
      and companion.position.x == entity.position.x
      and companion.position.y == entity.position.y then
    return companion
  end
  if companion and companion.valid then
    companion.destroy()
  end
  record[field] = nil
  for _, candidate in pairs(entity.surface.find_entities_filtered({name = name, position = entity.position})) do
    if not record[field] then
      record[field] = candidate
    else
      candidate.destroy()
    end
  end
  return record[field]
end

-- Rebuilds and scripted controller replacement can invalidate stored references. Preserve
-- exactly one colocated companion of each type and remove all other companions on the platform.
---@param record WarpRecord
local function recover_orphan_companions(record)
  local entity = record and record.entity
  if not entity or not entity.valid then
    return
  end
  for name, field in pairs(COMPANION_FIELDS) do
    find_companion(record, field, name)
  end
  for name, field in pairs(COMPANION_FIELDS) do
    for _, companion in pairs(entity.surface.find_entities_filtered({name = name})) do
      if companion ~= record[field] then
        companion.destroy()
      end
    end
  end
  local migrated_energy = 0
  for _, name in ipairs(LEGACY_POWER_NAMES) do
    for _, companion in pairs(entity.surface.find_entities_filtered({name = name})) do
      if string.find(name, "bte-warp-drive-charge-buffer", 1, true) then
        migrated_energy = math.max(migrated_energy, companion.energy)
      end
      companion.destroy()
    end
  end
  if migrated_energy > 0 then
    record.migrated_reserve_energy = math.max(record.migrated_reserve_energy or 0,
      migrated_energy)
  end
  record.support = nil
  record.detector = nil
  record.charge = nil
end

---@param record WarpRecord
---@param field string
---@param name string
---@param direction defines.direction?
---@return LuaEntity?,boolean
local function create_companion(record, field, name, direction)
  local existing = record[field]
  if existing and existing.valid then
    return existing, false
  end
  local companion = find_companion(record, field, name)
  if companion then
    return companion, true
  end
  local entity = record.entity
  if not entity or not entity.valid then
    return nil, false
  end
  -- Keep companions exactly on the controller rather than letting the engine snap them to the grid.
  record[field] = entity.surface.create_entity({
    name = name,
    position = entity.position,
    direction = direction,
    force = entity.force,
    snap_to_grid = false,
    create_build_effect_smoke = false
  })
  return record[field], true
end

---@param record WarpRecord
---@return LuaEntity?
function Drive.ensure_support(record)
  local companion = create_companion(record, "support", SUPPORT_NAME)
  return companion
end

---@param record WarpRecord
---@return LuaEntity?
function Drive.ensure_detector(record)
  local companion = create_companion(record, "detector", DETECTOR_NAME)
  return companion
end

---@param record WarpRecord
---@return LuaEntity?
function Drive.ensure_power(record)
  local power, created = create_companion(record, "power", POWER_NAME)
  if created and power then
    record.power_idled = nil
    record.power_disabled = nil
    record.power_network_id = nil
    record.power_input_count = nil
    if record.bank then
      record.bank.applied = nil
    end
    if power.electric_interface_mode ~= SECONDARY_INPUT then
      -- Tertiary EEIs are counted as accumulator storage. Secondary input gives this draw-only
      -- interface ordinary machine semantics without exposing its one-tick buffer as storage.
      power.electric_interface_mode = SECONDARY_INPUT
    end
  end
  return power
end

--- The positional warp-field hum: a companion that exists only while warp holds.
---@param record WarpRecord
---@return LuaEntity?
function Drive.ensure_field_hum(record)
  local companion = create_companion(record, "field_hum", FIELD_HUM_NAME)
  return companion
end

---@param record WarpRecord
---@return LuaEntity?
function Drive.ensure_animation(record)
  local existing = record.animation
  if existing and existing.valid then
    return existing
  end
  local entity = record and record.entity
  local companion = create_companion(record, "animation", ANIMATION_NAME,
    entity and entity.valid and entity.direction or nil)
  return companion
end

---@param record WarpRecord
---@return CircuitPublisher?
function Drive.ensure_circuit_output(record)
  local output, created = create_companion(record, "circuit_output", CIRCUIT_OUTPUT_NAME)
  if not output then
    return nil
  end
  local publisher = record.publisher
  if created or not publisher or publisher.entity ~= output or not publisher.section.valid then
    publisher = CircuitSignals.create_publisher(record.entity, output, record.output_networks)
    record.publisher = publisher
  end
  return publisher
end

---@param record WarpRecord
---@return Tags
function Drive.serialize_settings(record)
  return {
    bte_warp_drive_mode = record.mode,
    bte_warp_drive_activate = Drive.normalize_condition(record.activate),
    bte_warp_drive_deactivate = Drive.normalize_condition(record.deactivate),
    bte_warp_drive_detector_start = Drive.normalize_condition(record.detector_start),
    bte_warp_drive_detector_stop = Drive.normalize_condition(record.detector_stop),
    bte_warp_drive_read_on = Drive.reads(record),
    bte_warp_drive_input_networks = CircuitSignals.select(record.input_networks),
    bte_warp_drive_output_networks = CircuitSignals.select(record.output_networks),
    bte_warp_drive_output_signals = normalize_output_signals(output_signals(record))
  }
end

---@param blueprint LuaItemStack|LuaRecord|nil
---@param mapping LuaLazyLoadedValue|table<integer,LuaEntity>|nil
function Drive.tag_blueprint(blueprint, mapping)
  if not blueprint
      or (blueprint.object_name == "LuaItemStack" and not blueprint.valid_for_read)
      or (blueprint.object_name == "LuaRecord" and not blueprint.valid)
      or not blueprint.is_blueprint_setup() then
    return
  end
  if mapping and mapping.object_name == "LuaLazyLoadedValue" then
    -- Blueprint event mappings are event-scoped lazy values; resolve them before matching
    -- blueprint entity numbers to live controller records.
    mapping = mapping.get()
  end
  mapping = mapping or {}
  for _, blueprint_entity in pairs(blueprint.get_blueprint_entities() or {}) do
    if blueprint_entity.name == DRIVE_NAME then
      local entity = mapping[blueprint_entity.entity_number]
      local platform = entity and entity.valid and entity.surface.platform
      local record = platform and Drive.get(platform.index)
      if record then
        blueprint.set_blueprint_entity_tags(blueprint_entity.entity_number,
          Drive.serialize_settings(record))
      end
    end
  end
end

---@param record WarpRecord
---@param tags Tags?
---@return boolean
function Drive.apply_settings(record, tags)
  if not record or not tags then
    return false
  end
  local applied = false
  ---@cast tags WarpTags
  if tags.bte_warp_drive_mode == "warp" or tags.bte_warp_drive_mode == "detector" then
    if record.state ~= "warp" and record.state ~= "charging" then
      record.mode = tags.bte_warp_drive_mode
    end
    applied = true
  end
  if tags.bte_warp_drive_activate == nil then
    return applied
  end
  for _, key in ipairs(CONDITION_KEYS) do
    record[key] = Drive.normalize_condition(tags["bte_warp_drive_" .. key])
  end
  record.read_on = tags.bte_warp_drive_read_on ~= false
  -- Settings copied before the colors could be chosen use both.
  record.input_networks = CircuitSignals.select(tags.bte_warp_drive_input_networks)
  record.output_networks = CircuitSignals.select(tags.bte_warp_drive_output_networks)
  record.output_signals = normalize_output_signals(tags.bte_warp_drive_output_signals
    or legacy_output_signals(tags --[[@as LegacyWarpOutputs]], "bte_warp_drive_"))
  if record.publisher then
    CircuitSignals.set_outputs(record.publisher, record.entity, record.output_networks)
    record.publisher.slots = nil
  end
  return true
end

---@param entity LuaEntity
---@param tags Tags?
---@return WarpRecord?
function Drive.register(entity, tags)
  if not entity or not entity.valid or entity.name ~= DRIVE_NAME then
    return nil
  end
  local platform = entity.surface.platform
  if not platform then
    entity.destroy({raise_destroy = true})
    return nil
  end
  local drives = Drive.records()
  local existing = drives[platform.index]
  if existing and existing.entity and existing.entity.valid and existing.entity ~= entity then
    entity.surface.spill_item_stack({
      position = entity.position,
      stack = {name = DRIVE_ITEM_NAME, count = 1},
      force = entity.force,
      allow_belts = false
    })
    entity.destroy({raise_destroy = true})
    platform.force.print({"bte-warp-drive.duplicate"})
    return nil
  end
  if existing and existing.entity ~= entity then
    Drive.destroy_companions(existing)
  end
  local record = Drive.normalize_record(existing or {}, entity, platform)
  drives[platform.index] = record
  recover_orphan_companions(record)
  Drive.ensure_animation(record)
  Drive.ensure_circuit_output(record)
  Drive.apply_settings(record, tags)
  Drive.wake(record)
  return record
end

---@param event {entity:LuaEntity,tags:Tags?}
---@return WarpRecord?
function Drive.register_from_event(event)
  return Drive.register(event.entity, event.tags)
end

-- Map-editor and scripted area clones copy both the controller and its hidden companions in
-- arbitrary order. Destroy cloned companions unconditionally so Drive.register creates fresh,
-- properly wired ones only when the cloned controller lands on an unoccupied platform.
---@param event EventData.on_entity_cloned
function Drive.on_entity_cloned(event)
  local destination = event.destination
  if not destination or not destination.valid then
    return
  end
  if CLONED_COMPANION_NAMES[destination.name] then
    destination.destroy()
    return
  end
  if destination.name ~= DRIVE_NAME then
    return
  end
  local platform = destination.surface.platform
  local existing = platform and Drive.records()[platform.index]
  if not platform or (existing and existing.entity and existing.entity.valid and existing.entity ~= destination) then
    destination.destroy()
    return
  end
  local source = event.source
  local source_platform = source and source.valid and source.surface.platform
  local source_record = source_platform and Drive.get(source_platform.index)
  Drive.register(destination, source_record and Drive.serialize_settings(source_record) or nil)
end

-- While warp holds, the platform's name ends with a cyan WARP-<level> tag: mods cannot add lines
-- to the platform status panel or the space map's platform tooltip, but both show the name. The tag
-- goes last so platform lists still sort by the player's name, and each update rebuilds the name
-- from whatever precedes the tag, so renaming the platform during warp keeps the new name.
local NAME_TAG_PATTERN = " %[color=cyan%]WARP%-[%d%.]+%[/color%]$"

--- Tags `platform`'s name with warp `level`, or removes the tag when `level` is nil.
---@param platform LuaSpacePlatform
---@param level number?
---@param record WarpRecord?
function Drive.set_name_tag(platform, level, record)
  if record and not level and not record.name_tagged then
    return
  end
  local current = platform.name
  local base = (string.gsub(current, NAME_TAG_PATTERN, ""))
  local name = level and base .. string.format(" [color=cyan]WARP-%.1f[/color]", level) or base
  if current ~= name then
    platform.name = name
  end
  if record then
    record.name_tagged = level ~= nil or nil
  end
end

---@param platform_index integer
---@return LuaSpacePlatform?
local function find_platform(platform_index)
  for _, force in pairs(game.forces) do
    for _, platform in pairs(force.platforms) do
      if platform.valid and platform.index == platform_index then
        return platform
      end
    end
  end
end

---@param platform_index integer
---@param record WarpRecord
function Drive.remove(platform_index, record)
  local drives = Drive.records()
  local current = drives[platform_index]
  if current and (not record or current == record) then
    local platform = find_platform(platform_index)
    if platform then
      Drive.set_name_tag(platform, nil)
    end
    Drive.destroy_companions(current)
    Anomalies.destroy(current)
    Shockwaves.destroy(current)
    drives[platform_index] = nil
    if storage.active_drives then
      storage.active_drives[platform_index] = nil
    end
  end
end

---@param entity LuaEntity
function Drive.unregister_entity(entity)
  if not entity or entity.name ~= DRIVE_NAME then
    return
  end
  for platform_index, record in pairs(Drive.records()) do
    if record.entity == entity then
      Drive.remove(platform_index, record)
      return
    end
  end
end

function Drive.rebuild()
  Drive.init_storage()
  local old_drives = storage.drives
  local rebuilt = {}
  local active = {}
  storage.drives = rebuilt
  storage.active_drives = active
  for _, force in pairs(game.forces) do
    for _, platform in pairs(force.platforms) do
      -- A platform that still waits for its starter pack has no surface yet.
      local surface = platform.surface
      local entities = surface and surface.find_entities_filtered({name = DRIVE_NAME}) or {}
      if #entities == 0 then
        -- A tag left by a drive that is gone; drives still in warp re-tag on their next update.
        Drive.set_name_tag(platform, nil)
      else
        local record = Drive.normalize_record(old_drives[platform.index] or {}, entities[1], platform)
        rebuilt[platform.index] = record
        active[platform.index] = record
        -- Overlay animations may have changed with the mod version; redraw them on the next update.
        Visuals.reset(record)
        recover_orphan_companions(record)
        Drive.ensure_animation(record)
        Drive.ensure_circuit_output(record)
        for index = 2, #entities do
          entities[index].destroy({raise_destroy = true})
        end
      end
    end
  end
  for platform_index, old in pairs(old_drives) do
    if not rebuilt[platform_index] then
      Drive.destroy_companions(old)
      Anomalies.destroy(old)
      Shockwaves.destroy(old)
    end
  end
end

-- The controller owns visible circuit connectors while a hidden constant combinator owns
-- their values, allowing lifecycle repair without replacing player-created wires.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param get_tachyon_density number|(fun(platform:LuaSpacePlatform):number)
function Drive.update_output_signals(record, platform, get_tachyon_density)
  local publisher = Drive.ensure_circuit_output(record)
  if not publisher then
    return
  end
  if not Drive.reads(record) then
    CircuitSignals.silence(publisher)
    return
  end
  if not publisher.slots then
    CircuitSignals.configure(publisher, Drive.OUTPUT_KEYS, record, Drive.output_signal)
    publisher.values = {}
  end
  -- An absent choice uses the default signal. Only an explicit false omits a reading.
  local selected = output_signals(record)
  local values = publisher.values
  if selected.T ~= false then
    local density = type(get_tachyon_density) == "function" and get_tachyon_density(platform) or get_tachyon_density
    ---@cast density number
    values.T = CircuitSignals.clamp(math.max(0, density))
  end
  local practical = record.practical_cached
  if practical == nil then
    local tech = platform.force.technologies[PRACTICAL_TECH]
    practical = tech ~= nil and tech.researched
  end
  if not practical then
    values.W, values.D, values.C, values.S = nil, nil, nil, nil
    CircuitSignals.publish(publisher, values)
    return
  end
  if selected.W ~= false then
    values.W = record.state == "warp" and CircuitSignals.clamp(record.warp_level or 1) or 0
  end
  if selected.D ~= false then
    local connection, distance = platform.space_connection, platform.distance
    local remaining = connection and distance
      and (record.direction < 0 and distance or 1 - distance) * connection.length or 0
    values.D = CircuitSignals.clamp(math.max(0, math.ceil(remaining)))
  end
  if selected.C ~= false then
    local charge = record.bank and record.bank.charge or record.reserve_energy or 0
    local required = platform.weight * CHARGE_JOULES_PER_KG
    values.C = required > 0 and math.min(100, math.floor(charge / required * 100)) or 0
  end
  if selected.S ~= false then
    local speed = (platform.speed or 0) * TICKS_PER_SECOND
    if record.state == "warp" then
      speed = speed * WARP_BOOST_PER_LEVEL * (record.warp_level or 1)
    end
    values.S = CircuitSignals.clamp(math.max(0, speed))
  end
  CircuitSignals.publish(publisher, values)
end

return Drive
