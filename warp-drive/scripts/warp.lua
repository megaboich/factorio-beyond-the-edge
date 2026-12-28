local Anomalies = require("scripts.anomalies")
local Arcs = require("scripts.arcs")
local CircuitSignals = require("scripts.circuit_signals")
local Drive = require("scripts.drive")
local PowerBank = require("scripts.power_bank")
local Shockwaves = require("scripts.shockwaves")
local Visuals = require("scripts.visuals")

local Warp = {}

local PRACTICAL_TECH = "bte-practical-warp-drive"
local POWER_NAME = "bte-warp-drive-power-interface"
local CHARGE_JOULES_PER_KG = 100
local SUPPORT_WATTS_PER_KG = 10
local SUPPORT_POWER_TOLERANCE = 0.999
local DIRECT_FULL = 0.999
local SPEED_EXIT_GRACE_TICKS = 5 * 60
-- Streaks on screen: one per this many tiles of effect field, at least 48, at most 900.
local WARP_STREAK_TILES = 512
local WARP_STREAK_MIN = 48
local WARP_STREAK_MAX = 900
-- Streak particles (prototypes/entities.lua): their life in ticks, and their speed south in tiles
-- per tick, 50% faster than the earlier 3.7 tiles per 10 ticks.
local WARP_STREAK_NAME = "bte-warp-drive-streak"
local WARP_STREAK_LIFE = 120
local WARP_STREAK_SPEED = 0.555
local LIGHTNING_NAME = "bte-warp-drive-lightning"
-- A strike draws its cloud at the entity position and its bolt this many tiles south of it,
-- the length of the prototypes' source_offset.
local LIGHTNING_BOLT_LENGTH = 25
-- Ship-wide activation shockwaves (scripts/shockwaves.lua) grow to the smallest of these reaches,
-- in tiles, that covers the platform, or further to sweep away every asteroid present at warp
-- entry, up to SHOCKWAVE_MAX_REACH.
local SHOCKWAVE_REACHES = {32, 64, 128, 256}
local SHOCKWAVE_MAX_REACH = 512
-- Lightning strikes only around the drive: each bolt lands within LIGHTNING_DRIVE_RADIUS of it.
local LIGHTNING_DRIVE_RADIUS = 10
-- Chance per 10-tick update of a strike near the drive: about one every 1.7 seconds.
local LIGHTNING_DRIVE_STRIKE_CHANCE = 0.1
-- Effects fill this far around the platform, beyond what the most zoomed-out game view shows of
-- open space around a ship.
local WARP_EFFECT_FIELD_MARGIN = 128
local CHARGE_SOUND_COUNT = 20
local CHARGE_SOUND_TICKS = 30
local WARP_ACTIVATION_SOUND = "bte-warp-drive-activation"
local WARP_DEACTIVATION_SOUND = "bte-warp-drive-deactivation"
local FAILED_ACTIVATION_COOLDOWN_TICKS = 5 * 60
-- Length of warp-activation.ogg; the background loop starts where its tail hands off.
local WARP_ACTIVATION_SOUND_TICKS = 5 * 60
local WARP_BACKGROUND_TICKS = 6 * 60
local DETECTOR_REFERENCE_POWER_WATTS = 100000000
local DETECTOR_MAX_POWER_WATTS = 1000000000
local MINIMUM_SPEED = 50
local WARP_BOOST_PER_LEVEL = 10
local WARP_LEVEL_SECONDS = 2
local ENDPOINT_MARGIN_KM = 1000
local COOLDOWN_TICKS = 600
local UPDATE_TICKS = 10
local TICKS_PER_SECOND = 60

---@param platform LuaSpacePlatform
---@return number
local function platform_speed_km_per_second(platform)
  return (platform.speed or 0) * TICKS_PER_SECOND
end

---@param platform LuaSpacePlatform
---@return number
local function engine_warp_limit(platform)
  return math.max(0, platform_speed_km_per_second(platform)) / MINIMUM_SPEED
end

---@param level number?
---@return number
local function warp_multiplier(level)
  return WARP_BOOST_PER_LEVEL * math.max(0, level or 0)
end

---@param platform LuaSpacePlatform
---@param level number?
---@return number
local function effective_speed_km_per_second(platform, level)
  local speed = platform_speed_km_per_second(platform)
  return speed * (level and warp_multiplier(level) or 1)
end

-- LuaSpacePlatform.weight is already expressed in kilograms. Prototype weight constants use
-- grams internally, but applying that data-stage conversion here under-scales runtime loads.
---@param platform LuaSpacePlatform
---@return number
local function platform_weight_kg(platform)
  return platform.weight
end

---@param platform LuaSpacePlatform
---@return number
local function support_watts_per_level(platform)
  return platform_weight_kg(platform) * SUPPORT_WATTS_PER_KG
end

---@param platform LuaSpacePlatform
---@param level number
---@return number
local function support_watts(platform, level)
  return support_watts_per_level(platform) * level
end

---@param platform LuaSpacePlatform
---@return number
local function required_charge(platform)
  return platform_weight_kg(platform) * CHARGE_JOULES_PER_KG
end

---@param record WarpRecord
---@return PowerBankState
local function bank(record)
  if not record.bank then
    -- Drives from before the bank kept the reserve on the record.
    record.bank = {charge = record.reserve_energy or 0}
    record.reserve_energy = nil
  end
  return record.bank
end

---@param record WarpRecord
---@return number
local function reserve(record)
  return bank(record).charge or 0
end

---@param record WarpRecord
---@param joules number
local function set_reserve(record, joules)
  bank(record).charge = joules
end

---@param platform LuaSpacePlatform
---@return number?
local function connection_margin(platform)
  local connection = platform.space_connection
  if not connection or connection.length <= 0 then
    return nil
  end
  return ENDPOINT_MARGIN_KM / connection.length
end

-- LuaSpacePlatform.speed has no travel sign. Distance deltas are therefore the authoritative
-- direction sample; retaining the last nonzero sign also bridges ticks where distance stalls.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@return number
local function update_direction(record, platform)
  local distance = platform.distance
  if not distance then
    record.last_distance = nil
    record.direction = 0
    return 0
  end
  if record.last_distance then
    local delta = distance - record.last_distance
    if math.abs(delta) > 0.000000001 then
      record.direction = delta > 0 and 1 or -1
    end
  end
  record.last_distance = distance
  return record.direction
end

-- Warp changes normalized connection distance directly, bypassing Factorio's natural arrival
-- handling. Keep the final 1,000 km unwarped so normal travel completes the endpoint transition.
---@param platform LuaSpacePlatform
---@param direction number
---@return boolean
local function endpoint_clear(platform, direction)
  local margin = connection_margin(platform)
  local distance = platform.distance
  if not margin or not distance or margin * 2 >= 1 or direction == 0 then
    return false
  end
  if direction > 0 then
    return distance > margin and distance < 1 - margin
  end
  return distance < 1 - margin and distance > margin
end

---@param force LuaForce
---@return boolean
local function practical_researched(force)
  local technology = force.technologies[PRACTICAL_TECH]
  return technology ~= nil and technology.researched
end

-- True when a condition is enabled, has a first signal, and holds on the summed red and green
-- networks (Drive.input). A disabled or incomplete condition, or one without a wire, is never true.
---@param record WarpRecord
---@param condition WarpCondition
---@return boolean
local function condition_true(record, condition)
  local entity = record.entity
  if not condition or not condition.enabled or not entity or not entity.valid then
    return false
  end
  return CircuitSignals.holds(condition, function(signal)
    return Drive.input(record, signal)
  end)
end

---@param record WarpRecord
---@return boolean
local function activate_requested(record)
  return condition_true(record, record.activate)
end

-- The deactivate condition wins over the activate condition and the Engage button.
---@param record WarpRecord
---@return boolean
local function deactivate_requested(record)
  return condition_true(record, record.deactivate)
end

---@param record WarpRecord
---@param path string
local function play_global_sound(record, path)
  local entity = record.entity
  if entity and entity.valid then
    -- Omitting position makes drive audio global on the platform surface instead of
    -- attenuating it around the controller.
    entity.surface.play_sound({path = path})
  end
end

---@param record WarpRecord
local function reset_charge_sound(record)
  record.charge_sound_next_tick = nil
  record.charge_sound_step = nil
end


-- Factorio cannot stop or retain runtime sounds. Half-second one-shots therefore emulate a
-- loop and only select a new charge step at a file boundary, avoiding mid-waveform clicks.
---@param record WarpRecord
---@param platform LuaSpacePlatform
local function update_charge_sound(record, platform)
  if record.state ~= "charging" then
    reset_charge_sound(record)
    return
  end
  if record.charge_sound_next_tick and game.tick < record.charge_sound_next_tick then
    return
  end
  local charge = required_charge(platform)
  local ratio = charge > 0 and math.min(1, reserve(record) / charge) or 0
  -- The reserve grows in 10-tick increments, so at full power each half-second boundary lands
  -- exactly on a step edge. Rounding before flooring keeps float error (0.45 * 20 = 8.9999...)
  -- from repeating one step and then skipping the next.
  local step = math.min(CHARGE_SOUND_COUNT,
    math.floor(ratio * CHARGE_SOUND_COUNT + 0.000001) + 1)
  play_global_sound(record, string.format("bte-warp-drive-buzz-%02d", step))
  record.charge_sound_step = step
  record.charge_sound_next_tick = game.tick + CHARGE_SOUND_TICKS
end

---@param record WarpRecord
local function reset_warp_background_sound(record)
  record.warp_sound_next_tick = nil
  record.warp_background_sound_index = nil
  Drive.destroy_field_hum(record)
end

-- The activation's last seconds fade in the end of the synthesized background loop. Segment
-- 01 begins exactly when activation ends, then the two six-second phase-contiguous files alternate.
---@param record WarpRecord
local function start_warp_sound(record)
  reset_charge_sound(record)
  play_global_sound(record, WARP_ACTIVATION_SOUND)
  record.warp_background_sound_index = 1
  record.warp_sound_next_tick = game.tick + WARP_ACTIVATION_SOUND_TICKS
end

---@param record WarpRecord
local function update_warp_background_sound(record)
  if record.state ~= "warp" then
    reset_warp_background_sound(record)
    return
  end
  -- Fades in under the activation; also restores the hum after a rebuild or in older saves.
  Drive.ensure_field_hum(record)
  if not record.warp_sound_next_tick then
    -- An active save from before custom audio has no recoverable playback phase. Start its
    -- background at a segment boundary rather than guessing partway through a sound.
    record.warp_background_sound_index = 1
    record.warp_sound_next_tick = game.tick
  end
  if game.tick < record.warp_sound_next_tick then
    return
  end
  local index = record.warp_background_sound_index or 1
  play_global_sound(record, string.format("bte-warp-drive-background-%02d", index))
  record.warp_background_sound_index = index == 1 and 2 or 1
  record.warp_sound_next_tick = game.tick + WARP_BACKGROUND_TICKS
end

---@param record WarpRecord
---@param power LuaEntity
---@param disabled boolean?
local function disable_power(record, power, disabled)
  disabled = disabled == true
  if record.power_options ~= nil or not record.power_idled or record.power_disabled ~= disabled then
    PowerBank.idle(bank(record), power, disabled)
    record.power_options = nil
    record.power_idled = true
    record.power_disabled = disabled
    record.power_network_id = nil
    record.power_input_count = nil
  end
end

---@param record WarpRecord
---@param ticks integer
---@param reason string
local function start_cooldown(record, ticks, reason)
  record.cooldown_until = math.max(record.cooldown_until or 0, game.tick + ticks)
  record.last_exit_reason = reason
end

---@param record WarpRecord
---@param reason string?
---@return boolean
local function start_failed_activation(record, reason)
  local step = record.state == "charging" and record.charge_sound_step
  if not step then
    return false
  end
  play_global_sound(record, string.format("bte-warp-drive-failed-activation-%02d", step))
  start_cooldown(record, FAILED_ACTIVATION_COOLDOWN_TICKS,
    reason or "activation-interrupted")
  reset_charge_sound(record)
  set_reserve(record, 0)
  record.state = "cooldown"
  return true
end

---@param record WarpRecord
---@param reason string
local function exit_warp(record, reason)
  local was_warp = record.state == "warp"
  if was_warp then
    record.state = "idle"
    start_cooldown(record, COOLDOWN_TICKS, reason or "unknown")
    play_global_sound(record, WARP_DEACTIVATION_SOUND)
  else
    start_failed_activation(record, reason)
  end
  reset_charge_sound(record)
  reset_warp_background_sound(record)
  Drive.destroy_support(record)
  record.warp_level = nil
  record.requested_warp_level = nil
  record.warp_target = nil
  record.support_power = 0
  record.support_demand_watts = nil
  record.warp_ramp_state = nil
  record.speed_exit_at = nil
  record.warp_warning = nil
  record.lightning_bounds = nil
  record.bounds_dirty = nil
  record.asteroid_sweep = nil
  Shockwaves.cancel(record)
  if was_warp then
    set_reserve(record, 0)
  end
  if record.power and record.power.valid then
    -- Keep the mandatory 1 J working buffer stable. Emptying a larger previous buffer here
    -- makes Factorio refill it even with zero logical usage, creating an idle power spike.
    disable_power(record, record.power, game.tick < record.cooldown_until)
  end
end

-- Every entry requirement except the reserve itself: charging may begin, or continue, only
-- while these all hold.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param direction number
---@return boolean
local function prerequisites_met(record, platform, direction)
  return practical_researched(platform.force)
    and platform.space_connection ~= nil
    and platform.distance ~= nil
    and not platform.paused
    and platform_speed_km_per_second(platform) >= MINIMUM_SPEED
    and endpoint_clear(platform, direction)
    and game.tick >= record.cooldown_until
end

---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param direction number
---@return string?
local function immediate_exit_reason(record, platform, direction)
  if deactivate_requested(record) then
    return "circuit-deactivate"
  end
  if not platform.space_connection or platform.distance == nil or platform.paused then
    return "travel-stopped"
  end
  if not endpoint_clear(platform, direction) then
    return "endpoint-clearance"
  end
end

-- The drive's power is a power bank (scripts/power_bank.lua; docs/power.md at the repository root):
-- its store is the warp reserve, kept in storage, and its interface is ticked every tick
-- (Warp.tick) with record.power_options, which these 10-tick updates set. The bank asks the
-- network adaptively, so the drive takes what the ship can spare instead of its full demand at once.
-- The reserve refills (and an engaged drive charges) at up to one warp level of support power.
---@param platform LuaSpacePlatform
---@return number
local function refill_watts(platform)
  return support_watts_per_level(platform)
end

-- Hands a settled drive or detector bank to the engine (PowerBank.enter_direct) and snapshots the
-- network's cumulative input counter so any later shortfall is caught accurately. Each platform has
-- at most one drive, so POWER_NAME's input count on that network belongs to this drive alone.
---@param record WarpRecord
---@param store PowerBankState
---@param power LuaEntity
---@param need number
---@param capacity number
local function begin_direct(record, store, power, need, capacity)
  PowerBank.expected(store)
  PowerBank.enter_direct(store, power, need, capacity)
  local id = power.electric_network_id
  local sub = id and power.electric_network
  local stats = sub and sub.parent_network.statistics
  record.power_network_id = id
  record.power_input_count = stats and stats.get_input_count(POWER_NAME)
end

-- Verifies a direct bank received what it assumed from its network's flow statistics, charging any
-- shortfall to the store and waking the adaptive tick path.
---@param record WarpRecord
---@param power LuaEntity
local function check_direct(record, power)
  local store = record.bank
  if not (store and store.direct) then
    return
  end
  local expected = PowerBank.expected(store)
  local id = power and power.valid and power.electric_network_id
  if not id then
    record.power_network_id, record.power_input_count = nil, nil
    PowerBank.leave_direct(store, power)
    Drive.wake(record)
    return
  end
  local sub = power.electric_network
  local stats = sub and sub.parent_network.statistics
  local count = stats and stats.get_input_count(POWER_NAME)
  local prev_id, prev_count = record.power_network_id, record.power_input_count
  record.power_network_id, record.power_input_count = id, count
  if not count then
    PowerBank.leave_direct(store, power)
    Drive.wake(record)
  elseif prev_id == id and prev_count then
    local missing = expected - (count - prev_count)
    if missing > store.direct / TICKS_PER_SECOND + 1e3 then
      PowerBank.shortfall(store, power, missing)
      record.power_network_id, record.power_input_count = nil, nil
      Drive.wake(record)
    end
  end
end

-- Once a second for non-warping direct banks (steady detectors); active warp checks every 10 ticks.
function Warp.check_power()
  for _, record in pairs(Drive.records()) do
    local store = record.bank
    if store and store.direct and record.state ~= "warp" then
      check_direct(record, record.power)
    end
  end
end

-- What the interface asks for from the next tick on (PowerBank.tick options), reusing one table per
-- record so 10-tick updates allocate nothing.
---@param record WarpRecord
---@param power LuaEntity
---@param sink boolean?
---@param capacity number
---@param load number
---@param max_draw number
local function request_power(record, power, sink, capacity, load, max_draw)
  if record.power_disabled ~= false or record.power_idled then
    power.disabled_by_script = false
    record.power_disabled = false
    record.power_idled = nil
  end
  local options = record.power_options_buf
  if not options then
    options = {capacity = capacity}
    record.power_options_buf = options
  end
  options.sink = sink or nil
  options.capacity = capacity
  options.load = load
  options.max_draw = max_draw
  record.power_options = options
  local store = bank(record)
  if store.direct then
    if store.direct ~= PowerBank.direct_need(options)
        or (not sink and (store.charge or 0) < capacity * DIRECT_FULL) then
      PowerBank.leave_direct(store, power)
      record.power_network_id, record.power_input_count = nil, nil
      Drive.wake(record)
    end
  else
    Drive.wake(record)
  end
end

-- The average power delivered since the last update, in watts.
---@param record WarpRecord
---@return number
local function sample_power(record)
  local delivered = PowerBank.delivered(bank(record))
  record.support_power = delivered
  return delivered
end

-- Experimental research uses the same private interface for the detector, which stores nothing.
---@param record WarpRecord
---@param power LuaEntity
local function initialize_detector_mode(record, power)
  if record.power_mode ~= "experimental" then
    power.energy = 0
    record.power_mode = "experimental"
    record.migrated_reserve_energy = nil
    record.power_idled, record.power_disabled = nil, nil
    record.power_network_id, record.power_input_count = nil, nil
    PowerBank.reset(bank(record))
  end
end

-- Samples the detector's delivered power and keeps it asking adaptively for up to its maximum.
-- Both modes share it: before Practical research for the research acceleration, afterwards for
-- the Tachyon Science Boost while the drive is idle.
---@param record WarpRecord
---@param power LuaEntity?
local function update_detector(record, power)
  if not power then
    record.detector_power_ratio = 0
    record.detector_power = 0
    return
  end
  local delivered = PowerBank.delivered(bank(record))
  record.detector_power = math.min(DETECTOR_MAX_POWER_WATTS, delivered)
  record.detector_power_ratio = record.detector_power / DETECTOR_REFERENCE_POWER_WATTS
  request_power(record, power, true, 0, 0, DETECTOR_MAX_POWER_WATTS)
end

---@param record WarpRecord
---@param power LuaEntity?
local function stop_detector(record, power)
  if power then
    disable_power(record, power, true)
  end
  record.detector_power = 0
  record.detector_power_ratio = 0
end

-- The Start and Stop buttons latch the detector; its conditions set and reset that latch while
-- they hold, the stop condition taking precedence.
---@param record WarpRecord
local function update_detector_latch(record)
  if condition_true(record, record.detector_stop) then
    record.detector_on = false
  elseif condition_true(record, record.detector_start) then
    record.detector_on = true
  end
end

-- Asteroid chunks and asteroid entities are separate runtime objects. During warp both are
-- cleared every tick (Warp.tick): the platform keeps spawning them ~72 tiles ahead of its leading
-- edge, so restricting the per-tick entity scan to that empty north strip avoids scanning the
-- platform's building chunks every tick (10x+ faster).
local EMPTY_FILTER = {}
local ASTEROID_FIND_FILTER = {type = "asteroid"}
local ASTEROID_STRIP_FILTER = {type = "asteroid", area = nil}

---@param surface LuaSurface
---@param filter EntitySearchFilters
local function destroy_asteroids(surface, filter)
  local asteroids = surface.find_entities_filtered(filter)
  for index = 1, #asteroids do
    asteroids[index].destroy()
  end
end

---@param platform LuaSpacePlatform
---@param surface LuaSurface
---@param strip BoundingBox?
local function clear_warp_asteroids(platform, surface, strip)
  platform.destroy_asteroid_chunks(EMPTY_FILTER)
  surface = surface or platform.surface
  if strip then
    ASTEROID_STRIP_FILTER.area = strip
    destroy_asteroids(surface, ASTEROID_STRIP_FILTER)
  else
    destroy_asteroids(surface, ASTEROID_FIND_FILTER)
  end
end

-- At warp entry the activation shockwave sweeps the asteroids away instead: each vanishes the
-- tick the ring's oval front reaches it.
---@param platform LuaSpacePlatform
---@param center MapPosition.struct
---@param radius number
local function sweep_warp_asteroids(platform, center, radius)
  local depth = radius * Shockwaves.ROUND_DEPTH
  local area = {{center.x - radius, center.y - depth}, {center.x + radius, center.y + depth}}
  for _, asteroid in pairs(platform.surface.find_entities_filtered({type = "asteroid", area = area})) do
    if Shockwaves.oval_distance(center, asteroid.position) <= radius then
      asteroid.destroy()
    end
  end
  for _, chunk in pairs(platform.find_asteroid_chunks_filtered({area = area})) do
    if Shockwaves.oval_distance(center, chunk.position) <= radius then
      platform.destroy_asteroid_chunks({position = chunk.position, limit = 1})
    end
  end
end

---@param record WarpRecord
---@param left number
---@param right number
---@param top number
---@param bottom number
---@param has_foundation boolean?
local function set_bounds_from_extents(record, left, right, top, bottom, has_foundation)
  record.lightning_bounds = {
    left = left - WARP_EFFECT_FIELD_MARGIN,
    right = right + WARP_EFFECT_FIELD_MARGIN,
    top = top - WARP_EFFECT_FIELD_MARGIN,
    bottom = bottom + WARP_EFFECT_FIELD_MARGIN,
    platform_top = top,
    has_foundation = has_foundation == true,
    asteroid_strip = {{left - 80, top - 112}, {right + 80, top - 20}}
  }
  record.bounds_dirty = nil
end

-- Cache occupied extents outside the 10-tick update so large platforms get a proportional field.
---@param record WarpRecord
---@param platform LuaSpacePlatform
local function update_warp_effect_bounds(record, platform)
  local left
  local right
  local top
  local bottom
  for _, tile in pairs(platform.surface.find_tiles_filtered({
    name = "empty-space",
    invert = true
  })) do
    if tile.prototype.is_foundation then
      local x = tile.position.x
      local y = tile.position.y
      left = left and math.min(left, x) or x
      right = right and math.max(right, x + 1) or x + 1
      top = top and math.min(top, y) or y
      bottom = bottom and math.max(bottom, y + 1) or y + 1
    end
  end
  local has_foundation = left ~= nil
  if not has_foundation then
    local hub = platform.hub
    local center = hub and hub.valid and hub.position or record.entity.position
    left, right = center.x - 16, center.x + 16
    top, bottom = center.y - 16, center.y + 16
  end
  set_bounds_from_extents(record, left, right, top, bottom, has_foundation)
end

-- Rounds an expected number of starts per update up or down at random, keeping its average.
---@param expected number
---@return integer
local function random_count(expected)
  local count = math.floor(expected)
  if math.random() < expected - count then
    count = count + 1
  end
  return count
end

-- Streaks are particles the engine moves every tick, so they glide smoothly; each update only
-- spawns enough at random places to keep about `count` alive. They always head south, the way
-- the starfield streams past a travelling platform, whichever way it is going, and their speed
-- scales with the current warp level (1x at Warp-1, 4x at Warp-4). Spawn points reach one
-- particle's travel north of the field, so streaks are as dense at its north edge as anywhere,
-- and new streaks fade in (prototypes/entities.lua) rather than pop up.
local STREAK_POS = {x = 0, y = 0}
local STREAK_MOVE = {0, 0}
local STREAK_SPEC = {
  name = WARP_STREAK_NAME,
  position = STREAK_POS,
  movement = STREAK_MOVE,
  height = 0,
  vertical_speed = 0,
  frame_speed = 1
}

---@param record WarpRecord
---@param platform LuaSpacePlatform
local function render_warp_streaks(record, platform)
  local bounds = record.lightning_bounds
  if record.bounds_dirty or not bounds or not bounds.asteroid_strip then
    update_warp_effect_bounds(record, platform)
    bounds = record.lightning_bounds
  end
  ---@cast bounds -nil
  local width = bounds.right - bounds.left
  local height = bounds.bottom - bounds.top
  local count = math.floor(width * height / WARP_STREAK_TILES)
  count = math.max(WARP_STREAK_MIN, math.min(WARP_STREAK_MAX, count))
  local speed = WARP_STREAK_SPEED * math.max(1, record.warp_level or 1)
  local travel = WARP_STREAK_LIFE * speed
  local spawns = random_count(count * UPDATE_TICKS / WARP_STREAK_LIFE * (height + travel) / height)
  local surface = record.surface or platform.surface
  local left = bounds.left
  local top = bounds.top - travel
  local span_y = height + travel
  STREAK_MOVE[2] = speed
  for _ = 1, spawns do
    STREAK_POS.x = left + math.random() * width
    STREAK_POS.y = top + math.random() * span_y
    surface.create_particle(STREAK_SPEC)
  end
end

---@param surface LuaSurface
---@param position MapPosition
local function strike(surface, position)
  -- execute_lightning rejects space-platform surfaces because their planet has no lightning
  -- generator. Direct creation is the engine-supported path also used by menu simulations.
  surface.create_entity({name = LIGHTNING_NAME, position = position, force = "neutral"})
end

-- Occasional strikes around the drive, independent of the wider effect field. Each is a full
-- strike whose cloud is drawn at the entity position and whose bolt lands LIGHTNING_BOLT_LENGTH
-- tiles south, so the cloud goes that far north of the landing point. The square root spreads
-- landings evenly over the disc instead of crowding its centre.
---@param record WarpRecord
---@param platform LuaSpacePlatform
local function render_warp_lightning(record, platform)
  local entity = record.entity
  if entity and entity.valid and math.random() < LIGHTNING_DRIVE_STRIKE_CHANCE then
    local angle = math.random() * 2 * math.pi
    local distance = LIGHTNING_DRIVE_RADIUS * math.sqrt(math.random())
    strike(platform.surface, {
      x = entity.position.x + distance * math.cos(angle),
      y = entity.position.y + distance * math.sin(angle) - LIGHTNING_BOLT_LENGTH
    })
  end
end

-- The smallest shockwave reach that covers the platform's foundation from the drive.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@return number
local function shockwave_reach(record, platform)
  local bounds = record.lightning_bounds
  local center = record.entity.position
  -- Far enough to sweep the asteroids already around the ship while the ring still glows.
  local farthest = 0
  for _, asteroid in pairs(platform.surface.find_entities_filtered({type = "asteroid"})) do
    farthest = math.max(farthest, Shockwaves.oval_distance(center, asteroid.position))
  end
  for _, chunk in pairs(platform.find_asteroid_chunks_filtered({})) do
    farthest = math.max(farthest, Shockwaves.oval_distance(center, chunk.position))
  end
  local sweep = farthest > 0 and math.min(SHOCKWAVE_MAX_REACH, Shockwaves.sweep_reach(farthest)) or 0
  local margin = WARP_EFFECT_FIELD_MARGIN
  ---@cast bounds -nil
  local dx = math.max(center.x - bounds.left, bounds.right - center.x) - margin
  local dy = math.max(center.y - bounds.top, bounds.bottom - center.y) - margin
  local reach = math.sqrt(dx * dx + dy * dy)
  for _, candidate in ipairs(SHOCKWAVE_REACHES) do
    if candidate >= reach then
      return math.max(candidate, sweep)
    end
  end
  return math.max(SHOCKWAVE_REACHES[#SHOCKWAVE_REACHES], sweep)
end

---@param record WarpRecord
---@param platform LuaSpacePlatform
local function render_warp_effect(record, platform)
  render_warp_streaks(record, platform)
  render_warp_lightning(record, platform)
end

-- Entry spends 80 % of the full reserve (PowerBank.activate), retaining 20 % as support
-- reserve. The bank's request then climbs to the support demand; support shortfall checks are
-- deferred two updates while it does.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@return boolean
local function enter_warp(record, platform)
  local charge = required_charge(platform)
  local buffer = Drive.ensure_power(record)
  if not buffer or not PowerBank.activate(bank(record), charge) then
    return false
  end
  record.state = "warp"
  record.warp_level = 1
  record.requested_warp_level = 1
  record.warp_target = engine_warp_limit(platform)
  record.support_power = 0
  record.warp_ramp_state = "stabilizing"
  record.speed_exit_at = nil
  record.warp_warning = nil
  record.last_exit_reason = nil
  local support_demand = support_watts(platform, 1)
  record.support_demand_watts = PowerBank.max_draw(charge, support_demand, refill_watts(platform))
  request_power(record, buffer, false, charge, support_demand, record.support_demand_watts)
  record.support_check_after = game.tick + UPDATE_TICKS * 2
  start_warp_sound(record)
  update_warp_effect_bounds(record, platform)
  Shockwaves.start(record, shockwave_reach(record, platform))
  Arcs.burst(record)
  record.asteroid_sweep = true
  Drive.wake(record)
  render_warp_effect(record, platform)
  return true
end

---@param record WarpRecord
local function update_experimental(record)
  start_failed_activation(record, "research-revoked")
  if record.state == "warp" then
    exit_warp(record, "research-revoked")
  end
  local power = Drive.ensure_power(record)
  if power then
    initialize_detector_mode(record, power)
  end
  update_detector_latch(record)
  if record.detector_on then
    update_detector(record, power)
  else
    stop_detector(record, power)
  end
  record.state = record.detector_power_ratio > 0.01 and "detecting" or "detector-offline"
end

---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param direction number
---@param charge_buffer LuaEntity
local function update_active_warp(record, platform, direction, charge_buffer)
  check_direct(record, charge_buffer)
  local delivered_watts = sample_power(record)
  local immediate_reason = immediate_exit_reason(record, platform, direction)
  if immediate_reason then
    exit_warp(record, immediate_reason)
    return
  end
  local speed = platform_speed_km_per_second(platform)
  if speed < MINIMUM_SPEED then
    record.speed_exit_at = record.speed_exit_at or game.tick + SPEED_EXIT_GRACE_TICKS
    record.warp_warning = "speed"
    if game.tick >= record.speed_exit_at then
      exit_warp(record, "insufficient-speed")
      return
    end
  else
    record.speed_exit_at = nil
    record.warp_warning = nil
  end
  local charge = required_charge(platform)
  -- During the grace period, retain Warp-1 rather than collapsing the level to zero.
  local engine_limit = math.max(record.speed_exit_at and 1 or 0, engine_warp_limit(platform))
  local level = math.min(record.warp_level or 1, engine_limit)
  local requested_level = record.requested_warp_level or level
  local power_limited = false
  local reserve_active = false
  local target_level = engine_limit
  -- The level's support is drawn from the reserve every tick (PowerBank.tick), which the network
  -- refills. Delivery below the support and the leak means the reserve is draining: hold the
  -- level, and leave warp when it runs dry. Otherwise climb, unless the bank fell short recently.
  if game.tick >= (record.support_check_after or 0) then
    -- What reaches the reserve, against the support and the leak of a full reserve (the level a
    -- refilled reserve must hold).
    local stored_watts = delivered_watts
    local watts_per_level = support_watts_per_level(platform)
    local leak = PowerBank.leak(charge)
    local power_limit = watts_per_level > 0 and math.max(0, stored_watts - leak) / watts_per_level or 0
    local required_watts = support_watts(platform, level) + leak
    if stored_watts < required_watts * SUPPORT_POWER_TOLERANCE then
      reserve_active = true
      power_limited = true
      target_level = math.min(engine_limit, power_limit)
      requested_level = level
      if reserve(record) <= 1 then
        exit_warp(record, "reserve-depleted")
        return
      end
      if not record.warp_warning then
        record.warp_warning = "power"
      end
    elseif game.tick >= (bank(record).hold_until or 0) then
      level = math.min(requested_level, engine_limit)
    else
      power_limited = true
      target_level = math.min(engine_limit, power_limit)
    end
  end
  local level_step = UPDATE_TICKS / TICKS_PER_SECOND / WARP_LEVEL_SECONDS
  local next_level = reserve_active and level or math.min(engine_limit, level + level_step)
  record.warp_level = level
  record.requested_warp_level = next_level
  record.warp_target = target_level
  if reserve_active then
    record.warp_ramp_state = "reserve"
  elseif power_limited then
    record.warp_ramp_state = "power-limited"
  elseif level + 0.0001 < engine_limit then
    record.warp_ramp_state = "accelerating"
  else
    record.warp_ramp_state = "engine-limited"
  end
  -- The load is the current level's support; the draw may reach the next level's, plus the leak
  -- and the refill, so the network's spare power shows before the level climbs.
  record.support_demand_watts = PowerBank.max_draw(charge, support_watts(platform, next_level),
    refill_watts(platform))
  request_power(record, charge_buffer, false, charge, support_watts(platform, level),
    record.support_demand_watts)
  -- Platform distance is a 0..1 fraction of connection.length. Add only the speed above
  -- natural travel, because Factorio advances the ordinary one-times speed itself.
  local connection = platform.space_connection
  local margin = connection_margin(platform)
  -- Active warp has passed the endpoint and connection checks.
  ---@cast connection -nil
  local extra_distance = direction * (warp_multiplier(level) - 1) * platform.speed
    * UPDATE_TICKS / connection.length
  local boundary = direction > 0 and 1 - margin or margin
  local target = platform.distance + extra_distance
  if (direction > 0 and target >= boundary) or (direction < 0 and target <= boundary) then
    platform.distance = boundary
    exit_warp(record, "endpoint-clearance")
  else
    platform.distance = target
    record.last_distance = target
    render_warp_effect(record, platform)
  end
end

---@param record WarpRecord
---@param charge_buffer LuaEntity
local function update_cooldown(record, charge_buffer)
  Drive.destroy_support(record)
  stop_detector(record, charge_buffer)
  set_reserve(record, 0)
  record.state = "cooldown"
end

---@param record WarpRecord
---@param charge_buffer LuaEntity
---@param reason string?
local function reset_preparation(record, charge_buffer, reason)
  local failed_activation = start_failed_activation(record, reason)
  reset_charge_sound(record)
  Drive.destroy_support(record)
  disable_power(record, charge_buffer, true)
  set_reserve(record, 0)
  record.support_power = 0
  record.support_demand_watts = nil
  record.state = failed_activation and "cooldown" or "idle"
  if reason and not failed_activation then
    record.last_exit_reason = reason
  end
end

-- Effective operating mode of a drive: before Practical research the drive can only run as a
-- tachyon detector; after it, the player chooses between "detector" (science boost) and "warp".
---@param record WarpRecord
---@return WarpMode
local function effective_mode(record)
  local entity = record and record.entity
  if not entity or not entity.valid or not practical_researched(entity.force) then
    return "detector"
  end
  return record.mode == "detector" and "detector" or "warp"
end

-- Not engaged: the reserve stays empty, and the power interface serves the Tachyon Science Boost
-- detector only while the drive is in detector mode and switched on.
---@param record WarpRecord
---@param charge_buffer LuaEntity
local function update_idle(record, charge_buffer)
  reset_charge_sound(record)
  Drive.destroy_support(record)
  set_reserve(record, 0)
  record.support_power = 0
  record.support_demand_watts = nil
  if effective_mode(record) == "detector" then
    update_detector_latch(record)
    if record.detector_on then
      update_detector(record, charge_buffer)
      record.state = record.detector_power_ratio > 0.01 and "detecting" or "idle"
      return
    end
  end
  stop_detector(record, charge_buffer)
  record.state = "idle"
end

-- Engaging pauses the detector. Its last sample is discarded, so detector energy delivered before
-- this update is never credited to the warp reserve.
---@param record WarpRecord
local function begin_charging(record)
  record.state = "charging"
  PowerBank.delivered(bank(record))
  record.detector_power = 0
  record.detector_power_ratio = 0
end

-- Charging is the engaged state before warp: it begins from the Engage button or a true activate
-- condition, then continues on its own until warp entry. Interrupted preparation loses its
-- accumulated reserve; reaching full charge must be one continuous final step after every other
-- entry requirement is satisfied.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param direction number
---@param charge_buffer LuaEntity
local function update_idle_or_charging(record, platform, direction, charge_buffer)
  local deactivate = deactivate_requested(record)
  if record.state ~= "charging" then
    if effective_mode(record) ~= "warp" or deactivate or not activate_requested(record)
        or not prerequisites_met(record, platform, direction) then
      update_idle(record, charge_buffer)
      return
    end
    begin_charging(record)
  elseif deactivate then
    reset_preparation(record, charge_buffer, "circuit-deactivate")
    return
  elseif not prerequisites_met(record, platform, direction) then
    local reason = platform_speed_km_per_second(platform) < MINIMUM_SPEED
      and "charging-speed-interrupted" or nil
    reset_preparation(record, charge_buffer, reason)
    return
  end
  local charge = required_charge(platform)
  -- Charging draws up to Warp-1 support power plus the leak. Since reserve capacity is ten
  -- seconds of that mass-scaled demand, ample generation fills an empty reserve in about ten
  -- seconds once the bank's request has climbed.
  set_reserve(record, math.min(reserve(record), charge))
  if reserve(record) + 1 >= charge then
    enter_warp(record, platform)
  else
    sample_power(record)
    record.support_demand_watts = PowerBank.max_draw(charge, 0, refill_watts(platform))
    request_power(record, charge_buffer, false, charge, 0, record.support_demand_watts)
    record.state = "charging"
  end
end

-- Charging progress, or detector power relative to its maximum, for the core overlays.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@return number
local function visual_level(record, platform)
  if record.state == "detecting" then
    return (record.detector_power or 0) / DETECTOR_MAX_POWER_WATTS
  end
  local charge = required_charge(platform)
  return charge > 0 and reserve(record) / charge or 0
end

-- Advances the drive's electrical and warp state. Returns false when the power interface could
-- not be created, which skips this update's sound scheduling.
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@param direction number
---@return boolean
local function update_state(record, platform, direction)
  local practical = practical_researched(platform.force)
  record.practical_cached = practical
  if not practical then
    update_experimental(record)
    return true
  end
  local charge_buffer = Drive.ensure_power(record)
  if not charge_buffer then
    return false
  end
  local charge = required_charge(platform)
  if record.power_mode ~= "practical" then
    PowerBank.reset(bank(record))
    record.power_idled, record.power_disabled = nil, nil
    record.power_network_id, record.power_input_count = nil, nil
    set_reserve(record, math.min(record.migrated_reserve_energy or 0, charge))
    record.migrated_reserve_energy = nil
    record.detector_power = 0
    record.detector_power_ratio = 0
    record.power_mode = "practical"
  end
  if record.state == "warp" then
    update_active_warp(record, platform, direction, charge_buffer)
  elseif game.tick < record.cooldown_until then
    update_cooldown(record, charge_buffer)
  else
    update_idle_or_charging(record, platform, direction, charge_buffer)
  end
  return true
end

---@param record WarpRecord
---@return boolean,LuaSpacePlatform?
function Warp.update(record)
  local entity = record.entity
  if not entity or not entity.valid then
    Drive.destroy_companions(record)
    return false
  end
  local platform = record.platform
  local surface = record.surface
  if not (platform and platform.valid and surface and surface.valid) then
    surface = entity.surface
    platform = surface.platform
    record.surface = surface
    record.platform = platform
  end
  if not platform or platform.index ~= record.platform_index then
    Drive.destroy_companions(record)
    return false
  end
  Drive.ensure_animation(record)
  Drive.ensure_circuit_output(record)
  local direction = update_direction(record, platform)
  if update_state(record, platform, direction) then
    update_charge_sound(record, platform)
    update_warp_background_sound(record)
  end
  Drive.set_name_tag(platform, record.state == "warp" and (record.warp_level or 1) or nil, record)
  local level = visual_level(record, platform)
  Visuals.update(record, level)
  Arcs.update(record, level)
  Anomalies.update(record, surface, record.lightning_bounds, record.state == "warp")
  return true, platform
end

--- Per-tick work, limited to what cannot wait for the 10-tick update: charging or probing banks,
-- growing activation shockwaves, drifting background anomalies smoothly south, and clearing
-- asteroids while warp holds. Returns false once the drive is completely idle or on direct power,
-- letting control.lua remove it from storage.active_drives.
---@param record WarpRecord
---@return boolean?
function Warp.tick(record)
  local power = record.power
  local options = record.power_options
  if options and power and power.valid then
    local store = bank(record)
    if store.direct then
      if store.direct ~= PowerBank.direct_need(options)
          or (not options.sink and (store.charge or 0) < options.capacity * DIRECT_FULL) then
        PowerBank.leave_direct(store, power)
        record.power_network_id, record.power_input_count = nil, nil
      end
    end
    if not store.direct then
      PowerBank.tick(store, power, options)
      if PowerBank.ready_for_direct(store, options) then
        -- ready_for_direct has checked that direct_need is non-nil.
        local need = PowerBank.direct_need(options)
        ---@cast need -nil
        begin_direct(record, store, power, need,
          options.sink and 0 or options.capacity)
      end
    end
  end
  if record.shockwave_tick or record.shockwaves then
    Shockwaves.update(record)
  end
  if record.anomalies then
    Anomalies.tick(record)
  end
  if record.state == "warp" then
    local platform = record.platform
    local surface = record.surface
    if not (platform and platform.valid and surface and surface.valid) then
      local entity = record.entity
      surface = entity and entity.valid and entity.surface
      platform = surface and surface.platform
      record.surface, record.platform = surface, platform
    end
    if platform then
      if record.asteroid_sweep then
        local center, radius, pending = Shockwaves.front(record)
        if center then
          ---@cast radius -nil
          sweep_warp_asteroids(platform, center, radius)
          return true
        elseif pending then
          return true
        end
        record.asteroid_sweep = nil
      end
      local bounds = record.lightning_bounds
      ---@cast surface LuaSurface
      clear_warp_asteroids(platform, surface, bounds and bounds.asteroid_strip)
      return true
    end
  end
  return (options ~= nil and not (record.bank and record.bank.direct))
    or record.shockwave_tick ~= nil
    or record.shockwaves ~= nil
    or record.anomalies ~= nil
end

---@param record WarpRecord
---@param value number?
---@return number
function Warp.set_test_reserve(record, value)
  local store = bank(record)
  if value ~= nil then
    if store.direct then
      PowerBank.leave_direct(store, record.power)
      record.power_network_id, record.power_input_count = nil, nil
    end
    store.charge = value
    Drive.wake(record)
  end
  return store.charge or 0
end

---@class WarpSnapshot
---@field mode WarpMode
---@field practical boolean
---@field travel_active boolean
---@field clearance boolean
---@field endpoint_blocked boolean
---@field activate_active boolean
---@field deactivate_active boolean
---@field detector_start_active boolean
---@field detector_stop_active boolean
---@field detector_paused boolean
---@field prerequisites_met boolean
---@field speed_ready boolean
---@field power_ready boolean
---@field cooldown_ready boolean
---@field mode_switch_blocker string?
---@field detector_start_blocker string?
---@field detector_stop_blocker string?
---@field engage_blocker string?
---@field disengage_blocker string?
---@field location LuaSpaceLocationPrototype?
---@field route_from LuaSpaceLocationPrototype?
---@field route_to LuaSpaceLocationPrototype?
---@field destination LuaSpaceLocationPrototype?
---@field closest_endpoint LuaSpaceLocationPrototype?
---@field remaining_km number?
---@field endpoint_distance_km number
---@field required_charge number
---@field stored_charge number
---@field charge_ratio number
---@field speed number
---@field effective_speed number
---@field warp_boost number
---@field support_required number
---@field mass_kg number
---@field demand_watts number
---@field engine_level_limit number
---@field outage_seconds number
---@field cooldown_seconds number

---@param record WarpRecord
---@return WarpSnapshot?
function Warp.snapshot(record)
  local entity = record.entity
  local platform = entity and entity.valid and entity.surface.platform
  if not platform then
    return nil
  end
  local practical = practical_researched(entity.force)
  local connection = platform.space_connection
  local destination
  local route_from
  local route_to
  local remaining_km = 0
  if connection and platform.distance then
    destination = record.direction < 0 and connection.from or connection.to
    route_from = connection.from
    route_to = connection.to
    if record.direction < 0 then
      route_from, route_to = route_to, route_from
    end
    remaining_km = (record.direction < 0 and platform.distance
      or 1 - platform.distance) * connection.length
  end
  local closest_endpoint
  local endpoint_distance_km = 0
  if connection and platform.distance then
    if platform.distance <= 0.5 then
      closest_endpoint = connection.from
      endpoint_distance_km = platform.distance * connection.length
    else
      closest_endpoint = connection.to
      endpoint_distance_km = (1 - platform.distance) * connection.length
    end
  end
  local charge = required_charge(platform)
  local stored_charge = practical and math.min(reserve(record), charge) or 0
  local speed = platform_speed_km_per_second(platform)
  local support_required = support_watts(platform, math.max(1, record.warp_level or 1))
  local activate_active = activate_requested(record)
  local deactivate_active = deactivate_requested(record)
  local prerequisites = prerequisites_met(record, platform, record.direction)
  local detector_start_active = condition_true(record, record.detector_start)
  local detector_stop_active = condition_true(record, record.detector_stop)
  local detector_start_blocker = record.detector_on and "running"
    or (detector_stop_active and "deactivate" or nil)
  local detector_stop_blocker = not record.detector_on and "stopped"
    or (detector_start_active and "activate" or nil)
  local engage_blocker = detector_start_blocker
  local disengage_blocker = detector_stop_blocker
  if practical then
    engage_blocker = Warp.engage_blocker(record, platform)
    disengage_blocker = record.state ~= "warp" and record.state ~= "charging" and "idle" or nil
  end
  local mode = effective_mode(record)
  local mode_switch_blocker = not practical and "locked"
    or ((record.state == "warp" or record.state == "charging") and "engaged" or nil)
  return {
    practical = practical,
    mode = mode,
    mode_switch_blocker = mode_switch_blocker,
    location = platform.space_location,
    route_from = route_from,
    route_to = route_to,
    destination = destination,
    remaining_km = remaining_km,
    travel_active = connection ~= nil and platform.distance ~= nil and not platform.paused,
    clearance = endpoint_clear(platform, record.direction),
    closest_endpoint = closest_endpoint,
    endpoint_distance_km = endpoint_distance_km,
    endpoint_blocked = endpoint_distance_km <= ENDPOINT_MARGIN_KM,
    activate_active = activate_active,
    deactivate_active = deactivate_active,
    detector_start_active = detector_start_active,
    detector_stop_active = detector_stop_active,
    detector_start_blocker = detector_start_blocker,
    detector_stop_blocker = detector_stop_blocker,
    detector_paused = practical and (record.state == "warp" or record.state == "charging"
      or record.state == "cooldown"),
    prerequisites_met = prerequisites,
    engage_blocker = engage_blocker,
    disengage_blocker = disengage_blocker,
    required_charge = charge,
    stored_charge = stored_charge,
    charge_ratio = charge > 0 and math.min(1, stored_charge / charge) or 0,
    speed = speed,
    speed_ready = speed >= MINIMUM_SPEED,
    effective_speed = effective_speed_km_per_second(platform,
      record.state == "warp" and (record.warp_level or 1) or nil),
    warp_boost = record.state == "warp" and warp_multiplier(record.warp_level) or 1,
    support_required = support_required,
    -- Details for the Warp tab beyond the header's headline figures.
    mass_kg = platform_weight_kg(platform),
    demand_watts = record.support_demand_watts or 0,
    engine_level_limit = engine_warp_limit(platform),
    -- How long the current reserve would carry a complete power outage during warp.
    -- The level's support and the leak (a share of what is stored) both come out of the reserve.
    outage_seconds = PowerBank.cover_seconds(stored_charge, support_required),
    power_ready = (record.support_power or 0) >= support_required * SUPPORT_POWER_TOLERANCE,
    cooldown_ready = game.tick >= record.cooldown_until,
    cooldown_seconds = math.max(0, record.cooldown_until - game.tick) / TICKS_PER_SECOND
  }
end

--- Why the Engage button cannot start warp now, or nil when it can: already engaged, waiting
-- for the switch to practical mode, held off by the deactivate condition, locked out, or
-- missing a specific entry requirement (travel, speed, or endpoint clearance).
---@param record WarpRecord
---@param platform LuaSpacePlatform
---@return string?
function Warp.engage_blocker(record, platform)
  if record.state == "warp" then
    return "warp"
  elseif record.state == "charging" then
    return "charging"
  elseif effective_mode(record) ~= "warp" then
    return "mode"
  elseif record.power_mode ~= "practical" then
    return "locked"
  elseif deactivate_requested(record) then
    return "deactivate"
  elseif game.tick < record.cooldown_until then
    return "cooldown"
  elseif not platform.space_connection or not platform.distance or platform.paused then
    return "travel"
  elseif platform_speed_km_per_second(platform) < MINIMUM_SPEED then
    return "speed"
  elseif not endpoint_clear(platform, record.direction) then
    return "clearance"
  end
  return nil
end

--- Switches the drive's operating mode between "detector" and "warp". Blocked before Practical
-- research (for "warp") and while charging or in warp. Returns whether the mode changed.
---@param record WarpRecord
---@param mode WarpMode
---@return boolean
function Warp.set_mode(record, mode)
  local entity = record and record.entity
  if not entity or not entity.valid or (mode ~= "warp" and mode ~= "detector") then
    return false
  end
  if mode == "warp" and not practical_researched(entity.force) then
    return false
  end
  if record.state == "warp" or record.state == "charging" then
    return false
  end
  if record.mode == mode then
    return false
  end
  record.mode = mode
  record.detector_on = false
  if mode == "warp" then
    local power = Drive.ensure_power(record)
    stop_detector(record, power)
    if record.state == "detecting" then
      record.state = "idle"
      Visuals.update(record, 0)
    end
  else
    -- Wake so an active start-boost circuit condition can engage the detector on the next update.
    Drive.wake(record)
  end
  return true
end

--- The Start buttons: latch the detector on for the next update. Returns whether it changed.
---@param record WarpRecord
---@return boolean
function Warp.start_detector(record)
  if effective_mode(record) ~= "detector" or record.detector_on
      or condition_true(record, record.detector_stop) then
    return false
  end
  record.detector_on = true
  Drive.wake(record)
  return true
end

--- The Stop buttons: latch the detector off for the next update. Returns whether it changed.
---@param record WarpRecord
---@return boolean
function Warp.stop_detector(record)
  if not record.detector_on or condition_true(record, record.detector_start) then
    return false
  end
  record.detector_on = false
  return true
end

--- The large left button. Before Practical research it is Start tachyon detector; after it,
-- Engage begins charging immediately rather than at the next 10-tick update, so the buildup hum
-- answers the click. Returns whether the drive engaged.
---@param record WarpRecord
---@return boolean
function Warp.engage(record)
  local entity = record.entity
  local platform = entity and entity.valid and entity.surface.platform
  if not platform then
    return false
  end
  if not practical_researched(platform.force) then
    return Warp.start_detector(record)
  end
  local charge_buffer = Drive.ensure_power(record)
  if not charge_buffer or Warp.engage_blocker(record, platform) then
    return false
  end
  begin_charging(record)
  update_idle_or_charging(record, platform, record.direction, charge_buffer)
  update_charge_sound(record, platform)
  return record.state == "charging" or record.state == "warp"
end

--- The large right button. Before Practical research it is Stop tachyon detector; after it,
-- Disengage abandons charging with the usual interrupted-activation lockout, or exits warp.
-- Returns whether anything was disengaged.
---@param record WarpRecord
---@return boolean
function Warp.disengage(record)
  local entity = record.entity
  local platform = entity and entity.valid and entity.surface.platform
  if not platform then
    return false
  end
  if not practical_researched(platform.force) then
    return Warp.stop_detector(record)
  end
  if record.state == "warp" then
    exit_warp(record, "manual")
    return true
  elseif record.state == "charging" then
    local charge_buffer = Drive.ensure_power(record)
    if charge_buffer then
      reset_preparation(record, charge_buffer, "manual")
      return true
    end
  end
  return false
end

---@param event {surface_index:integer,name:defines.events?,tile:LuaTilePrototype?,tiles:{position:TilePosition}[]?}
function Warp.platform_tiles_changed(event)
  local surface = game.get_surface(event.surface_index)
  local platform = surface and surface.platform
  local record = platform and Drive.get(platform.index)
  if not record or record.state ~= "warp" then
    return
  end
  local tile_proto = event.tile
  if tile_proto then
    if not tile_proto.is_foundation then
      return
    end
    local b = record.lightning_bounds
    if b and b.has_foundation and not record.bounds_dirty and event.tiles then
      local m = WARP_EFFECT_FIELD_MARGIN
      local left, right, top, bottom = b.left + m, b.right - m, b.top + m, b.bottom - m
      local changed = false
      for _, entry in ipairs(event.tiles) do
        local pos = entry.position
        local x, y = pos.x, pos.y
        if x < left then left = x; changed = true end
        if x + 1 > right then right = x + 1; changed = true end
        if y < top then top = y; changed = true end
        if y + 1 > bottom then bottom = y + 1; changed = true end
      end
      if changed then
        set_bounds_from_extents(record, left, right, top, bottom, true)
      end
      return
    end
    record.bounds_dirty = true
    return
  end
  local b = record.lightning_bounds
  if b and b.has_foundation and not record.bounds_dirty and event.tiles
      and event.name ~= defines.events.script_raised_set_tiles then
    local m = WARP_EFFECT_FIELD_MARGIN
    local left, right, top, bottom = b.left + m, b.right - m, b.top + m, b.bottom - m
    for _, entry in ipairs(event.tiles) do
      local pos = entry.position
      local x, y = pos.x, pos.y
      if x <= left or x + 1 >= right or y <= top or y + 1 >= bottom then
        record.bounds_dirty = true
        return
      end
    end
    return
  end
  record.bounds_dirty = true
end

return Warp
