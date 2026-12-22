-- The gate as a train station: rails, a station, and signals through its lanes, and trains sent
-- through the ring one carriage at a time to the partner's arrival lane. How it works, what was
-- measured, and how it differs from RiftRail, whose carriage-by-carriage clone technique it follows:
-- docs/railway.md.
--
-- In short: the entry signal at the departure edge is red until the gate could send a train, so
-- trains wait in front of it under their schedule. Railway.check (every Gate.TRANSFER_TICKS) syncs
-- that signal and takes a train whose front crosses the edge; Railway.update (every tick) drives it
-- in, parks each carriage behind the veil on a rail in limbo for LIMBO_TICKS (as long as a
-- character's trip), then clones it onto the partner's arrival lane, drives the arriving part out,
-- smashes carriages that cannot come out, and gives the complete train its schedule back.
local Gate = require("scripts.gate")
local Progression = require("scripts.progression")
local Routes = require("scripts.routes")
local Transfer = require("scripts.transfer")
local Parking = require("scripts.rail_parking")
local Riders = require("scripts.rail_riders")
local TravelCost = require("scripts.travel_cost")

---@class GateCar
---@field car LuaEntity
---@field due integer
---@field speed number
---@field slot integer?
---@field switch integer?
---@field first boolean?
---@field flashed boolean?
---@field viewed boolean?
---@field rider {character:LuaEntity,player:integer?,unit:integer?,to:integer?}?
---@field watchers integer[]?

---@class GateSchedule
---@field manual boolean
---@field records ScheduleRecord[]?
---@field interrupts ScheduleInterrupt[]?
---@field current integer?
---@field group string?
---@field station string?
---@field removed boolean?

---@class GateTrain
---@field from integer
---@field to integer
---@field delay integer
---@field sent integer
---@field next_out integer
---@field queue GateCar[]
---@field saved GateSchedule
---@field car LuaEntity?
---@field last LuaEntity?
---@field tug LuaEntity?
---@field rear_tug LuaEntity?
---@field forward GateTrain?
---@field reserved integer?
---@field stop integer?
---@field stuck integer?
---@field waiting_at integer?
---@field body_in integer?
---@field body_out integer?
---@field acceleration number?
---@field speed number?
---@field top number?
---@field out_speed number?
---@field pace number?
---@field ease number?
---@field last_y number?
---@field failed integer?
---@field failed_out integer?
---@field first_sent boolean?
---@field flashed table<integer,integer>?
---@field holding boolean?
---@field jammed boolean?
---@field led boolean?
---@field pushing boolean?
---@field prepaid boolean? The whole train's travel cost was taken as it started.
---@field paid integer? The carriage whose cost was taken last, by unit number.
---@field unpaid boolean? The gate ran out of energy on the carriage in the ring.

local Railway = {}

-- Set by control.lua for the train dispatchers (scripts/ltn.lua, scripts/cybersyn.lua):
-- `parked(candidates, clone)` when a transfer's first carriage has gone into limbo, with the ids of
-- the trains its delivery may be on (the train as it came in, then the parts it was split into),
-- `released(car, clone)` when that carriage comes out as `clone`, and `arrived(train)` once a train is
-- wholly through with its schedule back.
Railway.hooks = {}

local RAIL = "bte-stargate-rail"
local STATION = "bte-stargate-station"
local EXIT_SIGNAL = "bte-stargate-exit-signal"
local ENTRY_SIGNAL = "bte-stargate-entry-signal"
local ENTRY_CONTROL = "bte-stargate-entry-control"
-- An invisible locomotive (prototypes/rails.lua) put at the front of an arriving part that has no
-- locomotive facing out, so that it can follow its schedule from its first carriage.
local TUG = "bte-stargate-tug"
-- The entry signal closes while its control sends this signal.
local CLOSE_SIGNAL = {type = "virtual", name = "signal-red"}
-- Invisible barrier across the departure lane while the gate cannot accept a train.
local TRAIN_BLOCK = "bte-stargate-train-block"
-- Flush with RING_PLANE (2) so the barrier spans 2.0..3.0 relative to centre: stopped trains
-- keep their nose ahead of the veil while wagons on the gate's south edge (y = 6) remain clear.
local BARRIER_Y = 2.5
-- Signals sit beside a lane's rail end: west of it facing north guards southbound trains, east of it
-- facing south northbound ones (measured; any other side or direction is placed but never attached).
local SIGNAL_DX = 1.5
local ROLLING_STOCK = {"locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon", "infinity-cargo-wagon"}
-- The building's centre is one tile south-east of its position (prototypes/entities.lua).
local CENTER = 1
-- Rail pieces' centres, in tiles south of the gate's centre: the visible track from the gate's south
-- edge (7) to the ring (2, ending a tile behind its plane), then hidden track behind it to RAIL_END,
-- long enough for a carriage to pass wholly behind the veil.
local RAIL_Y = {2, 4, 6}
local HIDDEN_Y = {-6, -4, -2, 0}
local RAIL_END = HIDDEN_Y[1] - 1
-- Keep the arrival pocket behind the veil; the extra northern rail is for approach braking.
local ARRIVAL_END = -5
local EDGE = 7
-- The ring's plane. A carriage is taken once its rear has passed it, so it has driven in under the
-- veil before it disappears. The art fades it by height; its centre never changes sprite order.
local RING_PLANE = 2
-- Tiles a carriage waiting for room at the partner may roll on behind the ring before the train is
-- stopped.
local SLACK = 1
-- A train is taken once its front reaches the gate's edge.
local REACH = 0.1
-- The station, beside the departure lane on a northbound train's right, at the far end of the hidden
-- rails behind the ring. A train brakes to stop there, so it still crosses the edge, where it is
-- taken, at speed (it would stop with its front 1.4 tiles short of the rails' end).
local STATION_DX = 2
local STATION_Y = HIDDEN_Y[1]
-- Lane offsets from the centre for each mode; the departure lane takes the station.
local LAYOUTS = {
  single = {depart = 0, arrive = 0},
  right = {depart = 2, arrive = -2},
  left = {depart = -2, arrive = 2}
}
Railway.MODES = {"single", "right", "left"}
-- Tiles a tick (64.8 km/h): the slowest a train is driven through the ring, if it came in slower and
-- has no locomotive to speed it up, and the speed the splash timings were tuned at.
local SPEED = 0.3
-- Tiles a tick (324 km/h, above vanilla nuclear fuel's 1.383): the fastest carriages step through
-- the ring, so the first clone is still on the gate's straight arrival rail when the second spawns
-- one coupling length behind it, even when a curve starts right outside the partner's edge. Once the
-- last carriage emerges, the complete train accelerates freely back to its own top speed.
local MAX_SPEED = 1.5
-- A train passing through keeps the speed it came in with and gathers speed as it would on its own:
-- vanilla trains gain about ACCELERATION * (locomotives * fuel acceleration multiplier) / weight tiles
-- a tick each tick from a standstill (measured: 0.0011 for one locomotive and four wagons on coal,
-- the same for two and eight, three times that on nuclear fuel). Air resistance, which slows the gain
-- near top speed, is left out; the train's own top speed caps it. The gain eases in (EASE_LENGTH):
-- a train that was braking for the station and then gained speed at once looked jerky (seen in game).
local ACCELERATION = 6.8
-- Tiles (a vanilla carriage's coupling length) over which the gain eases from half to full, once the
-- first carriage is through; until then the train keeps the speed it came in with, unless that is
-- below SPEED.
local EASE_LENGTH = 7
-- How long an arrived carriage is not sent back (a single-track gate's arrivals start on its
-- departure lane).
local GUARD_TICKS = 300
-- How long each carriage is out of the world between the gates: a character's whole trip
-- (scripts/transfer.lua), so a driver seated in a carriage waits as long as one on foot or in a
-- Spidertron. Each parked carriage records its camera cut separately. Transfers saved before
-- the wait have none (`transfer.delay` nil).
local LIMBO_TICKS = Gate.TRAVEL_TICKS
local NORTH = defines.direction.north
local SIGNAL_OPEN = defines.signal_state.open

---@param kept table<integer,boolean>?
function Railway.init_storage(kept)
  storage.rail_transfers = storage.rail_transfers or {}
  storage.rail_guard = storage.rail_guard or {}
  storage.rail_held = storage.rail_held or {}
  if kept or not (storage.rail_slots and storage.rail_slots.reserved) then Parking.rebuild(kept) end
  if kept or not storage.rail_riders then Riders.rebuild() end
  if kept or not storage.rail_receiving then
    storage.rail_receiving = {}
    for _, transfer in pairs(storage.rail_transfers) do
      storage.rail_receiving[transfer.to] = true
      transfer.queue = transfer.queue or {}
      transfer.next_out = transfer.next_out or 1
      transfer.sent = transfer.sent or #transfer.queue
      -- Older saves inferred a handover by scanning every transfer on every tick.
      local last = transfer.last
      transfer.forward = nil
      if last and last.valid then
        for _, other in pairs(storage.rail_transfers) do
          if other.car and other.car.valid and other.car.train == last.train then transfer.forward = other end
        end
      end
    end
  end
end

-- Station-mode gates by unit_number; built lazily for saves reloaded without a version bump.
---@return table<integer,StargateRecord>
local function station_gates()
  local stations = storage.station_gates
  if not stations then
    stations = {}
    for id, record in pairs(storage.gates or {}) do
      if record.railway and record.entity.valid then
        stations[id] = record
      end
    end
    storage.station_gates = stations
  end
  return stations
end

-- Held trains by id; created on first use too, for saves from before holding.
---@return table<integer,{gate:integer,train:LuaTrain}>
local function held_trains()
  storage.rail_held = storage.rail_held or {}
  return storage.rail_held
end

---@param record StargateRecord
---@return MapPosition.struct
local function center(record)
  if record.center then
    return record.center
  end
  local position = record.entity.position
  return {x = position.x + CENTER, y = position.y + CENTER}
end

---@param record StargateRecord
---@return {depart:number,arrive:number}?
local function layout(record)
  return record.railway and LAYOUTS[record.railway]
end

-- The lanes a mode uses, as x offsets.
---@param mode GateLayout?
---@return number[]
local function lanes(mode)
  local spec = LAYOUTS[mode]
  if spec.depart == spec.arrive then
    return {spec.depart}
  end
  return {spec.depart, spec.arrive}
end

---@param record StargateRecord
---@param dx number
---@param from number
---@param to number
---@return BoundingBox
local function lane_area(record, dx, from, to)
  local c = center(record)
  return {{c.x + dx - 0.9, c.y + from}, {c.x + dx + 0.9, c.y + to}}
end

-- Factorio uses sixteen clockwise directions starting at north, numbered from zero.
local COMPASS = {
  [0] = defines.direction.north, defines.direction.northnortheast, defines.direction.northeast, defines.direction.eastnortheast,
  defines.direction.east, defines.direction.eastsoutheast, defines.direction.southeast, defines.direction.southsoutheast,
  defines.direction.south, defines.direction.southsouthwest, defines.direction.southwest, defines.direction.westsouthwest,
  defines.direction.west, defines.direction.westnorthwest, defines.direction.northwest, defines.direction.northnorthwest
}

local HIDDEN = "bte-stargate-rail-hidden"

-- Rolling stock anywhere on the gate's rails.
---@param record StargateRecord
---@param mode GateLayout?
---@return LuaEntity[]
local function stock_on_rails(record, mode)
  local found = {}
  for _, dx in pairs(lanes(mode)) do
    for _, car in pairs(record.entity.surface.find_entities_filtered({type = ROLLING_STOCK, area = lane_area(record, dx, RAIL_END - 0.5, EDGE + 0.5)})) do
      found[#found + 1] = car
    end
  end
  return found
end

---@param record StargateRecord
---@return boolean?
local function busy(record)
  local id = record.unit_number or record.entity.unit_number
  for _, transfer in pairs(storage.rail_transfers or {}) do
    if transfer.from == id or transfer.to == id then
      return true
    end
  end
  return false
end

Railway.in_transfer = busy
Gate.in_rail_transfer = busy

---@param force LuaForce
---@return boolean
function Railway.can_enable(force)
  local tech = force and force.valid and force.technologies["bte-stargate-rail-transit"]
  return tech ~= nil and tech.researched
end

-- The layout's version: gates built with an earlier one get the missing pieces and a moved station.
local LAYOUT = 8

-- Keeps an invisible rolling-stock-only barrier across the departure lane while the gate cannot
-- accept a train, so manual and remotely driven trains stop before the veil instead of rolling
-- onto the hidden rails. Automatic pathfinding, characters, vehicles, and units are unaffected
-- (prototypes/rails.lua, data-final-fixes.lua).
---@param record StargateRecord
---@param allow boolean
---@param rail LuaEntity?
local function sync_train_block(record, allow, rail)
  local block = record.train_block
  if allow then
    if block and block.valid then block.destroy() end
    if block ~= nil then record.train_block = nil end
    return
  end
  if block and block.valid then return end
  local spec = layout(record)
  if not (spec and record.entity.valid) then return end
  local c = center(record)
  local surface = record.surface or record.entity.surface
  if rail and rail.valid and rail.trains_in_block > 0 then
    -- Leave the barrier down while stock overlaps it or sits north of it (such as an arriving
    -- train's tail rolling south on a single track).
    local area = lane_area(record, spec.depart, RAIL_END - 0.5, BARRIER_Y + 0.5)
    if surface.count_entities_filtered({type = ROLLING_STOCK, area = area, limit = 1}) > 0 then
      return
    end
  end
  local created = surface.create_entity({
    name = TRAIN_BLOCK, position = {c.x + spec.depart, c.y + BARRIER_Y},
    force = record.entity.force, create_build_effect_smoke = false
  })
  if created then
    created.destructible = false
    record.train_block = created
  end
end

-- Places the rails and station for record.railway, adding whatever is missing (after a configuration
-- change, or a layout from an earlier version: then a train may stand on the rails, so nothing is
-- removed but a misplaced station).
---@param record StargateRecord
local function build(record)
  local spec = layout(record)
  if not spec then
    return
  end
  local gate = record.entity
  local surface = gate.surface
  local c = center(record)
  local rails, seen_rails = {}, {}
  ---@param rail LuaEntity?
  local function remember_rail(rail)
    if rail and rail.valid and not seen_rails[rail.unit_number] then
      seen_rails[rail.unit_number] = true
      rails[#rails + 1] = rail
    end
  end
  for _, rail in pairs(record.rails or {}) do
    remember_rail(rail)
  end
  for _, dx in pairs(lanes(record.railway)) do
    for name, ys in pairs({[RAIL] = RAIL_Y, [HIDDEN] = HIDDEN_Y}) do
      for _, dy in pairs(ys) do
        local position = {c.x + dx, c.y + dy}
        local rail = surface.find_entity(name, position)
        if not rail then
          rail = surface.create_entity({name = name, position = position, direction = NORTH,
            force = gate.force, create_build_effect_smoke = false})
          if rail then
            rail.destructible = false
          end
        end
        remember_rail(rail)
      end
    end
  end
  record.rails = rails
  -- A departure-lane piece inside the entry signal (the edge piece is cut by it): its block, the
  -- gate's lane, tells whether a train is in.
  record.edge_rail = surface.find_entity(RAIL, {c.x + spec.depart, c.y + RAIL_Y[2]})
  local arrive_rail = surface.find_entity(RAIL, {c.x + spec.arrive, c.y + RAIL_Y[2]})
  ---@type defines.rail_direction
  local arrive_direction = defines.rail_direction.front
  if arrive_rail then
    for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      if arrive_rail.get_rail_end(way).location.direction == defines.direction.south then
        arrive_direction = way
        break
      end
    end
  end
  record.arrive_rail, record.arrive_direction = arrive_rail, arrive_direction
  record.depart_edge_y = c.y + EDGE + REACH
  record.depart_filter = {type = ROLLING_STOCK, area = lane_area(record, spec.depart, RAIL_END - 0.5, EDGE + REACH)}
  local at = {x = c.x + spec.depart + STATION_DX, y = c.y + STATION_Y}
  local station = record.station
  if station and station.valid and (station.position.x ~= at.x or station.position.y ~= at.y) then
    -- Move the existing stop so train limits, wiring and dispatcher references survive the upgrade.
    if not station.teleport(at) then station.destroy() end
  end
  if not (record.station and record.station.valid) then
    station = surface.create_entity({name = STATION, position = at, direction = NORTH, force = gate.force,
      create_build_effect_smoke = false})
    if station then
      station.destructible = false
      station.backer_name = record.name
      record.station = station
    end
  end
  local signals, seen_signals = {}, {}
  ---@param sig LuaEntity?
  local function remember_signal(sig)
    if sig and sig.valid and not seen_signals[sig.unit_number] then
      seen_signals[sig.unit_number] = true
      signals[#signals + 1] = sig
    end
  end
  for _, old in pairs(record.rail_signals or {}) do
    remember_signal(old)
  end
  ---@param name string
  ---@param dx number
  ---@param direction defines.direction
  ---@return LuaEntity?
  local function signal(name, dx, direction)
    local position = {c.x + dx, c.y + EDGE - 0.5}
    local found = surface.find_entity(name, position)
    if not found then
      found = surface.create_entity({name = name, position = position, direction = direction,
        force = gate.force, create_build_effect_smoke = false})
      if found then
        found.destructible = false
      end
    end
    remember_signal(found)
    return found
  end
  record.exit_signal = signal(EXIT_SIGNAL, spec.arrive - SIGNAL_DX, NORTH)
  local entry = signal(ENTRY_SIGNAL, spec.depart + SIGNAL_DX, defines.direction.south)
  record.rail_signals = signals
  -- The entry signal's switch, closed until Railway.check finds the gate ready.
  if entry and not (record.entry_control and record.entry_control.valid) then
    local control = surface.create_entity({name = ENTRY_CONTROL, position = entry.position, force = gate.force,
      create_build_effect_smoke = false})
    if control then
      control.destructible = false
      local behavior = control.get_or_create_control_behavior()
      ---@cast behavior LuaConstantCombinatorControlBehavior
      behavior.get_section(1).set_slot(1, {value = {type = CLOSE_SIGNAL.type, name = CLOSE_SIGNAL.name, quality = "normal"}, min = 1})
      behavior.enabled = true
      control.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(
        entry.get_wire_connector(defines.wire_connector_id.circuit_red, true), false, defines.wire_origin.script)
      local signal_behavior = entry.get_or_create_control_behavior()
      ---@cast signal_behavior LuaRailSignalBaseControlBehavior
      signal_behavior.close_signal = true
      signal_behavior.circuit_condition = {first_signal = CLOSE_SIGNAL, comparator = ">", constant = 0}
      record.entry_control, record.entry_open = control, false
    end
  end
  record.rail_layout = LAYOUT
  record.train_block = surface.find_entity(TRAIN_BLOCK, {c.x + spec.depart, c.y + BARRIER_Y})
  sync_train_block(record, record.entry_open == true, record.edge_rail)
  local id = record.unit_number or gate.unit_number
  record.unit_number = id
  station_gates()[id] = record
  Routes.invalidate()
end

-- Whether the block out of `target`'s arrival lane is free and not reserved, as its exit signal
-- shows. A gate without the signal (it could not be placed) is not held back.
---@param target StargateRecord
---@return boolean
local function exit_clear(target)
  local signal = target.exit_signal
  if signal == nil and target.rail_signals then
    for _, candidate in pairs(target.rail_signals) do
      if candidate.valid and candidate.name == EXIT_SIGNAL then
        signal = candidate
        target.exit_signal = signal
        break
      end
    end
  end
  return not (signal and signal.valid) or signal.signal_state == SIGNAL_OPEN
end

-- Recheck on submission too: a circuit or another player can start the connection while
-- the picker is open. A receiving veil can outlast the link and the final crossing.
---@param record StargateRecord
---@return boolean?
function Railway.layout_locked(record)
  return Gate.locked(record) or record.ignite_at ~= nil or record.receiving ~= nil
end

-- Switches station mode: nil (off) or one of Railway.MODES.
---@param record StargateRecord
---@param mode GateLayout?
---@return boolean,LocalisedString?
function Railway.set_mode(record, mode)
  if not (record and record.entity.valid) then
    return false
  end
  if mode == record.railway then
    return true
  end
  if Railway.layout_locked(record) then
    return false, {"bte-stargate-gui.station-busy"}
  end
  if mode and not Railway.can_enable(record.entity.force) then
    return false, {"bte-stargate-gui.station-locked"}
  end
  if mode and mode ~= "single" and (not record.duplex or not Progression.has(record.entity.force, "double-track")) then
    return false, {"bte-stargate-gui.need-double"}
  end
  if record.railway and #stock_on_rails(record, record.railway) > 0 then
    return false, {"bte-stargate-gui.station-occupied"}
  end
  -- Removes the rails, station, and signals, and clears carriages off them.
  Gate.remove_railway(record)
  record.railway = mode
  build(record)
  Gate.refresh(record)
  return true
end

-- The gate's station, if it is in station mode.
---@param record StargateRecord
---@return LuaEntity?
function Railway.station(record)
  return record.station and record.station.valid and record.station or nil
end

-- The gate that owns `station`.
---@param station LuaEntity
---@return StargateRecord?
function Railway.gate_of(station)
  for _, record in pairs(storage.gates) do
    if record.station == station then
      return record
    end
  end
end

-- Periodic upkeep (every 30 ticks): upgrades layouts from older saves (reinstalling the same
-- version raises no configuration change) and drops obsolete map labels.
function Railway.maintain()
  for id, record in pairs(station_gates()) do
    if not record.railway or not record.entity.valid then
      storage.station_gates[id] = nil
    elseif record.rail_layout ~= LAYOUT then
      build(record)
    end
  end
  if not storage.map_labels_pruned then
    for _, record in pairs(storage.gates) do
      if record.map_label then
        if record.map_label.valid then
          record.map_label.destroy()
        end
        record.map_label = nil
      end
    end
    storage.map_labels_pruned = true
  end
end

-- After a configuration change: rebuilds what is missing, and cleans up migrated fields.
function Railway.rebuild()
  storage.route_plans = nil -- Obsolete per-train exit reservations from development saves.
  local kept = {}
  Railway.init_storage(kept)
  storage.station_gates = nil
  storage.map_labels_pruned = nil
  for _, record in pairs(storage.gates) do
    if record.entity.valid and record.railway then
      build(record)
    end
  end
  Railway.maintain()
  -- Tugs live only as long as their transfer; any other is left over (a deleted surface, an error).
  -- The slot pool is counted again from the transfers, so a slot lost by an error comes back.
  for _, transfer in pairs(storage.rail_transfers) do
    for _, tug in pairs({transfer.tug, transfer.rear_tug}) do
      if tug.valid then
        kept[tug.unit_number] = true
      end
    end
  end
  for _, surface in pairs(game.surfaces) do
    for _, tug in pairs(surface.find_entities_filtered({name = TUG})) do
      if not kept[tug.unit_number] then
        tug.destroy()
      end
    end
  end
  -- So are carriages parked in limbo for no transfer.
  local limbo = game.get_surface(Transfer.LIMBO)
  if limbo then
    for _, car in pairs(limbo.find_entities_filtered({type = ROLLING_STOCK})) do
      if not kept[car.unit_number] then
        car.destroy()
      end
    end
  end
end

-- Which way a positive speed moves `train` along a north-south track: 1 south, -1 north. Positive
-- speed moves a train towards its front stock; with one carriage, the way that carriage faces.
---@param train LuaTrain
---@return number
local function south_sign(train)
  local front, back = train.front_stock, train.back_stock
  -- A live train has at least one carriage, also when both ends coincide.
  ---@cast front -nil
  ---@cast back -nil
  if front ~= back then
    return front.position.y > back.position.y and 1 or -1
  end
  return math.cos(front.orientation * 2 * math.pi) < 0 and 1 or -1
end

-- Drives `train` along the lanes at `speed` tiles a tick: south (out of a gate) or north (into one).
---@param train LuaTrain
---@param south boolean
---@param speed number
local function drive(train, south, speed)
  train.manual_mode = true
  train.speed = speed * south_sign(train) * (south and 1 or -1)
end

-- Which way a positive speed moves `train` out of a gate whose arrival lane holds its end `tail`:
-- 1 away from it, -1 towards it. Out along the straight lane that is south, but a train running on
-- round a loop into another gate can have its tail further south than its head.
---@param train LuaTrain
---@param tail LuaEntity
---@return number
local function out_sign(train, tail)
  if train.front_stock ~= train.back_stock and tail and (tail == train.front_stock or tail == train.back_stock) then
    return tail == train.back_stock and 1 or -1
  end
  return south_sign(train)
end

-- Drives `train` out of a gate at `speed`, away from its end `tail`.
---@param train LuaTrain
---@param tail LuaEntity
---@param speed number
local function drive_out(train, tail, speed)
  train.manual_mode = true
  train.speed = speed * out_sign(train, tail)
end

-- The end of `train` going into `record`'s gate: the one on its departure lane. A train that runs
-- out of one gate and round into another may have its other end further north.
---@param train LuaTrain
---@param record StargateRecord
---@return LuaEntity?
local function head(train, record)
  local c, spec = center(record), layout(record)
  ---@cast spec -nil
  for _, car in pairs({train.front_stock, train.back_stock}) do
    if car and car.surface == record.entity.surface and math.abs(car.position.x - c.x - spec.depart) < 1
      and car.position.y < c.y + EDGE + 8 then
      return car
    end
  end
end

-- Which way a positive speed moves `train` into `record`'s gate: 1 in, -1 out. Judged by its end on
-- the departure lane (head()), as a train coming round a curve or loop can have its other end
-- further north: comparing the two ends' `y` (south_sign()) then reads a train driving in as one
-- driving out, which was left to brake almost to a stop at the station (a save).
---@param train LuaTrain
---@param record StargateRecord
---@return number
local function in_sign(train, record)
  local into = record and head(train, record)
  if into and train.front_stock ~= train.back_stock then
    return into == train.front_stock and 1 or -1
  end
  return -south_sign(train)
end

-- How fast `train`, about to be driven north into a gate, gains speed each tick, and its top speed
-- that way (prototypes and fuel, see ACCELERATION). Only locomotives facing the way the train goes
-- in pull; any facing the other way are dead weight.
---@param train LuaTrain
---@param record StargateRecord
---@return number,number
local function pulling(train, record)
  local forward = in_sign(train, record) > 0
  local movers = forward and train.locomotives.front_movers or train.locomotives.back_movers
  local force = 0
  for _, loco in pairs(movers) do
    local burning = loco.burner and loco.burner.currently_burning
    force = force + (burning and burning.name.fuel_acceleration_multiplier or (loco.burner and 0 or 1))
  end
  local top = forward and train.max_forward_speed or train.max_backward_speed
  return ACCELERATION * force / math.max(train.weight, 1), top
end

-- Drives `train` into a gate at `speed`, its end `front` first.
---@param train LuaTrain
---@param front LuaEntity?
---@param speed number
local function drive_in(train, front, speed)
  if train.front_stock == train.back_stock or not front then
    drive(train, false, speed)
    return
  end
  train.manual_mode = true
  train.speed = front == train.front_stock and speed or -speed
end

-- The carriage of `train` furthest in (northmost).
---@param train LuaTrain
---@param record StargateRecord
---@return LuaEntity?
local function leading(train, record)
  local into = record and head(train, record)
  if into then
    return into
  end
  local best, best_y
  for _, car in pairs(train.carriages) do
    local y = car.bounding_box.left_top.y
    if not best_y or y < best_y then
      best, best_y = car, y
    end
  end
  return best
end

-- The distance between the centres of two coupled carriages, from their prototypes (7 for vanilla).
local half_lengths = {}
---@param name string
---@return number
local function half_length(name)
  local cached = half_lengths[name]
  if not cached then
    local prototype = prototypes.entity[name]
    cached = ((prototype.joint_distance or 4) + (prototype.connection_distance or 3)) / 2
    half_lengths[name] = cached
  end
  return cached
end

-- Keep the half-tile offset tuned to the artwork, independent of the station's braking target.
---@param target StargateRecord
---@param name string
---@return number
local function spawn_y(target, name)
  return center(target).y + ARRIVAL_END + half_length(name) - 0.5
end

-- Where the next carriage of kind `name` appears: on the partner's arrival lane, its front at the
-- back of the arrival pocket, still behind the ring's plane, so it drives out through the veil. After the first,
-- each is placed exactly one coupling length behind the previous one, which room() lets move at
-- least that far first: at speed it has moved up to a tick's travel further, and a clone placed at
-- the rail end then would not couple.
---@param target StargateRecord
---@param name string
---@param last LuaEntity?
---@return MapPosition.struct
local function spawn_position(target, name, last)
  local y = spawn_y(target, name)
  if last and last.valid then
    y = math.max(y, last.position.y - half_length(last.name) - half_length(name))
  end
  return {x = center(target).x + layout(target).arrive, y = y}
end

-- Whether the arrival lane has room for a carriage of kind `name`: the previous clone has moved a
-- coupling's length on, or for the first, nothing stands there.
---@param transfer GateTrain
---@param target StargateRecord
---@param name string
---@return boolean?
local function room(transfer, target, name)
  local last = transfer.last
  if last and last.valid then
    return last.position.y - spawn_y(target, name) >= half_length(last.name) + half_length(name) - 0.01
  end
  return target.entity.surface.count_entities_filtered({type = ROLLING_STOCK,
    area = lane_area(target, layout(target).arrive, RAIL_END - 0.5, ARRIVAL_END + 2 * half_length(name) + 0.5), limit = 1}) == 0
end

-- Whether `car` came out of `record`'s gate less than GUARD_TICKS ago. Guards are kept per gate:
-- a train that came out of one gate and drove straight into another was kept waiting there.
---@param car LuaEntity
---@param record StargateRecord
---@return boolean?
local function guarded(car, record)
  local guard = storage.rail_guard[car.unit_number]
  if type(guard) == "table" and game.tick < guard.tick then
    return guard.gate == record.entity.unit_number
  end
  storage.rail_guard[car.unit_number] = nil
  return false
end

-- The transfer whose part still coming out is `train`, if any.
---@param train LuaTrain
---@return GateTrain?
local function arrival(train)
  for _, transfer in pairs(storage.rail_transfers) do
    if transfer.last and transfer.last.valid and transfer.last.train == train then
      return transfer
    end
  end
end

-- Whether automatic `train` is heading for `record`'s station, or standing at it.
---@param train LuaTrain
---@param record StargateRecord
---@return boolean?
local function bound_for(train, record)
  local station = record.station
  return station ~= nil and (train.path_end_stop == station or train.station == station)
end

---@param train LuaTrain
---@return boolean?
local function in_transfer(train)
  for _, transfer in pairs(storage.rail_transfers) do
    if transfer.car and transfer.car.valid and transfer.car.train == train then
      return true
    end
  end
  return false
end

-- Whether the partner's arrival lane is free of other transfers.
---@param target StargateRecord
---@return boolean?
local function receiving(target)
  return storage.rail_receiving[target.unit_number or target.entity.unit_number]
end

-- Index moving stock once per check. A reservation alone must not lower the barrier:
-- the first carriage is still in limbo for 312 ticks after it leaves the sender.
---@return table<integer,boolean>?
local function occupied_lanes()
  if not storage.rail_transfers[1] then return nil end
  local lanes_in_use = {}
  for _, transfer in ipairs(storage.rail_transfers) do
    if transfer.car and transfer.car.valid then lanes_in_use[transfer.from] = true end
    if transfer.last and transfer.last.valid then
      local target = storage.gates[transfer.to]
      if target and target.railway == "single" then lanes_in_use[transfer.to] = true end
    end
  end
  return lanes_in_use
end

-- One carriage meeting the veil at lane `dx` of `record`'s gate: the splash animation (16 frames, four
-- ticks each, starting on its first frame whatever the tick), centred on the lane and covering the
-- column of the veil the carriage fills on screen as it vanishes or appears, and a short sound there.
local SPLASH_FRAMES = 16
local SPLASH_TICKS = 64
-- Above 30 tiles/s, several whooshes overlap. The number per second grows with speed, so
-- reduce each one's amplitude by the square root of the rate to keep their combined power steady.
local WHOOSH_SPEED = 0.5 -- tiles per tick
---@param record StargateRecord
---@param dx number
---@param train_speed number
local function splash(record, dx, train_speed)
  local gate = record.entity
  local speed = SPLASH_FRAMES / SPLASH_TICKS
  rendering.draw_animation({
    animation = "bte-stargate-splash", target = {gate.position.x + dx, gate.position.y}, surface = gate.surface,
    -- Over the veil's front part (elevated-higher-object), which would dim it.
    render_layer = "explosion", animation_speed = speed,
    -- Factorio advances before drawing. Offset by half a tick so draw 64 still shows the
    -- final frame instead of looping to the first (as for the traveller in transfer.lua).
    animation_frame = -speed / 2, time_to_live = SPLASH_TICKS
  })
  local c = center(record)
  gate.surface.play_sound({path = "bte-stargate-wagon", position = {c.x + dx, c.y + RING_PLANE},
    volume_modifier = train_speed > WHOOSH_SPEED and math.sqrt(WHOOSH_SPEED / train_speed) or 1})
  -- A short bright cyan light on the surroundings while the splash plays (scripts/gate.lua VEIL_LIGHT).
  rendering.draw_light({sprite = "utility/light_medium", scale = 3.5, intensity = 0.9, color = {0.3, 0.85, 1},
    surface = gate.surface, target = {c.x + dx, c.y + RING_PLANE - 1.6}, time_to_live = 48})
end

-- The splash brightens for its first quarter before it peaks, so each starts this many ticks before
-- the moment it should hide: the arriving carriage appearing, when it is sent, and the departing one
-- vanishing, which on screen happens earlier, once its centre passes the ring's line and it is drawn
-- behind the ring and the veil.
local SPLASH_PEAK_TICKS = 16
-- How often the train body's loop is replayed while a train passes (prototypes/entities.lua).
local BODY_TICKS = 60
-- The departing carriage is seen to vanish a little after its centre passes the line, so its splash
-- starts later than the peak alone would say (tuned in game).
local DEPART_LEAD_TICKS = 11

-- An upstream reservation counts everything yet to arrive at that gate, including stock several
-- hops back. Counting only the physical remainder loses the third and earlier hops of a long train.
---@param train LuaTrain
---@param chain GateTrain?
---@return integer
local function carriages(train, chain)
  local count = #train.carriages -- hand_over drops the arrival tug before counting
  if chain then
    count = count + chain.sent - chain.next_out + 1 + (chain.reserved or 0)
    -- A pre-limbo save has no reservation for its departing remainder.
    if not chain.delay and chain.car and chain.car.valid then
      for _, car in pairs(chain.car.train.carriages) do
        if car.name ~= TUG then count = count + 1 end
      end
    end
  end
  return count
end

-- Every carriage that will go into the gate with `train`: its own, those of the transfers behind it
-- still in transit, and those still waiting to enter the gates before that.
---@param train LuaTrain
---@param chain GateTrain?
---@return LuaEntity[]
local function all_carriages(train, chain)
  local cars, seen = {}, {}
  ---@param car LuaEntity
  local function add(car)
    if car.valid and car.name ~= TUG and not seen[car.unit_number] then
      seen[car.unit_number] = true
      cars[#cars + 1] = car
    end
  end
  for _, car in pairs(train.carriages) do add(car) end
  while chain do
    for i = chain.next_out, chain.sent do
      if chain.queue[i] then add(chain.queue[i].car) end
    end
    if chain.car and chain.car.valid and chain.car.train then
      for _, car in pairs(chain.car.train.carriages) do add(car) end
    end
    local behind
    for _, transfer in pairs(storage.rail_transfers) do
      if transfer.forward == chain then behind = transfer end
    end
    chain = behind
  end
  return cars
end

-- With the wait setting on, whether the sending gate has the energy for the whole train. If not, it
-- notes how much the train waits for, which keeps the entry signal red until there is enough.
---@param record StargateRecord
---@param target StargateRecord
---@param train LuaTrain
---@param chain GateTrain?
---@return boolean, number
local function affordable(record, target, train, chain)
  if not (TravelCost.enabled() and TravelCost.waits()) then return true, 0 end
  local cost = TravelCost.quote_all(record, target, all_carriages(train, chain))
  if cost <= 0 or Gate.affords(record, cost) then
    record.energy_needed = nil
    return true, cost
  end
  record.energy_needed = cost
  return false, cost
end

-- Takes `train` into `record`'s gate. Returns false, leaving it be, if limbo has not a parking slot
-- for each of its carriages; the gate then waits for that many (record.slots_needed).
---@param record StargateRecord
---@param target StargateRecord
---@param train LuaTrain
---@param car LuaEntity
---@param chain GateTrain?
---@return boolean
local function start(record, target, train, car, chain)
  local enough, cost = affordable(record, target, train, chain)
  if not enough then return false end
  local transfer = {
    from = record.entity.unit_number, to = target.entity.unit_number, car = car,
    delay = LIMBO_TICKS, queue = {}, next_out = 1, sent = 0
  }
  local needed = carriages(train, chain)
  -- Parking reserves capacity before the schedule is captured below.
  ---@cast transfer GateTrain
  if not Parking.reserve(transfer, needed) then
    record.slots_needed = needed
    return false
  end
  record.slots_needed = nil
  if cost > 0 then
    Gate.spend(record, cost)
    transfer.prepaid = true
  end
  local schedule = train.get_schedule()
  -- A held train came in automatic; one handed on from another transfer (`chain`) is driven by the
  -- script, and came in as that transfer's train did.
  local held = held_trains()
  local saved = {manual = chain and chain.saved.manual or not chain and train.manual_mode and not held[train.id]}
  held[train.id] = nil
  if schedule then
    saved.records = schedule.get_records()
    saved.interrupts = schedule.get_interrupts()
    saved.group = schedule.group
    -- Handed on from another transfer, it was heading for that transfer's stop, this gate; each
    -- coupling there set its schedule back to the first record.
    saved.current = chain and chain.stop or schedule.current
  end
  saved.station = record.station and record.station.valid and record.station.backer_name or record.name
  local acceleration, top = pulling(train, record)
  local speed = math.min(math.abs(train.speed), MAX_SPEED)
  transfer.saved, transfer.speed, transfer.acceleration = saved, speed, acceleration
  transfer.top = math.min(math.max(top, speed, SPEED), MAX_SPEED)
  storage.rail_transfers[#storage.rail_transfers + 1] = transfer
  storage.rail_receiving[transfer.to] = true
  if chain then chain.forward, chain.waiting_at = transfer, nil end
  drive_in(train, leading(train, record), speed)
  return true
end

-- How far beyond the gate's edge a held train may stand and still be held; a train moved further
-- away (by hand) goes back to its schedule.
local HOLD_REACH = 12

-- Whether `train` stands on `record`'s departure lane, between the ring and HOLD_REACH beyond the edge.
---@param record StargateRecord
---@param train LuaTrain
---@return boolean?
local function on_departure_lane(record, train)
  local front = train.front_stock
  if not (front and front.valid and front.surface == record.entity.surface) then
    return false
  end
  local c, spec = center(record), layout(record)
  ---@cast spec -nil
  for _, car in pairs({front, train.back_stock}) do
    local position = car.position
    if math.abs(position.x - c.x - spec.depart) < 1 and position.y > c.y + RAIL_END and position.y < c.y + EDGE + HOLD_REACH then
      return true
    end
  end
  return false
end

---@param train LuaTrain
---@param record StargateRecord
local function hold(train, record)
  local trains = held_trains()
  local held = trains[train.id]
  if not held then
    held = {train = train, gate = record.entity.unit_number}
    trains[train.id] = held
  end
  train.manual_mode = true
  train.speed = 0
end

-- Lets go of held trains the gate can no longer take: its gate is gone or out of station mode, the
-- train was moved off the lane, or someone switched it back to automatic.
local function release_held()
  local trains = held_trains()
  for id, held in pairs(trains) do
    local train = held.train
    if not (train.valid and train.manual_mode) then
      trains[id] = nil
    else
      local record = Gate.get(held.gate)
      if not (record and record.entity.valid and layout(record) and on_departure_lane(record, train)) then
        trains[id] = nil
        train.manual_mode = false
      end
    end
  end
end

-- Defined with the transfer below.
local restore_schedule, drop_tug

-- A train still emerging from another gate can reach this entrance before its tail clears.
-- Take it, wait for its scheduled entrance to open, or mark a jam if it cannot enter.
-- A pushed train may still need its schedule restored to identify the next stop.
---@param train LuaTrain
---@param record StargateRecord
---@param open boolean?
---@param target StargateRecord?
---@return 'wait'|'take'|'jam'|nil, GateTrain?
local function hand_over(train, record, open, target)
  local transfer = arrival(train)
  if not transfer or transfer.to == record.entity.unit_number then
    return nil
  end
  local ok
  if transfer.saved.manual then
    ok = open
  else
    if not transfer.stop then
      restore_schedule(train, transfer.saved)
      local schedule = train.get_schedule()
      if (schedule.get_record_count() or 0) > 0 then
        transfer.stop = schedule.current
      end
    end
    local current = transfer.stop and train.get_schedule().get_record({schedule_index = transfer.stop})
    ok = current and record.station and current.station == record.station.backer_name
    if ok and not open then
      -- Pause releases behind the train while the next entrance is closed.
      transfer.waiting_at = record.unit_number
      train.manual_mode, train.speed = true, 0
      return "wait", transfer
    end
  end
  if ok and target and not affordable(record, target, train, transfer) then
    -- It cannot be refused while it is still coming out, so it stands until there is enough energy.
    transfer.waiting_at = record.unit_number
    train.manual_mode, train.speed = true, 0
    return "wait", transfer
  end
  return ok and "take" or "jam", transfer
end

-- Sends any train that has reached the edge of an open station gate whose partner is a station too.
function Railway.check()
  if not storage.rail_receiving then Railway.init_storage() end
  if next(held_trains()) then
    release_held()
  end
  local stations = station_gates()
  if not next(stations) then
    return
  end
  local occupied = occupied_lanes()
  for id, record in pairs(stations) do
    local spec = layout(record)
    local rail = spec and record.edge_rail
    if not spec then
      stations[id] = nil
    elseif not rail then
      if record.entity.valid then
        build(record)
      else
        stations[id] = nil
      end
    else
      -- The entry signal is green only while a train could go through now, so automatic trains wait in
      -- front of it, still heading for the gate's station, and none looks for a path beyond the gate.
      -- Room behind the partner's veil is not checked: an entity search per gate every check was three
      -- quarters of this sync's cost (measured), and a free exit with no transfer running nearly always
      -- means room. Closed gates skip the partner lookup entirely unless a train is in the block.
      local incoming = record.railway == "single" and receiving(record)
      local ready = false
      if record.open and not incoming then
        local target = Gate.partner(record)
        if target and target.entity.valid and layout(target) and not receiving(target) then
          -- Also closed while limbo has no parking slot for the train it last had to turn away.
          ready = exit_clear(target) and Parking.free() >= (record.slots_needed or 1)
        end
      end
      if record.energy_needed then
        -- Nothing waits any more, or the train has only to be taken: both open the entrance again.
        if not (rail.valid and rail.trains_in_block > 0) or not (TravelCost.enabled() and TravelCost.waits())
            or Gate.affords(record, record.energy_needed) then
          record.energy_needed = nil
        else
          ready = false
        end
      end
      if record.entry_open ~= ready then
        local control = record.entry_control
        if control and control.valid then
          local behavior = control.get_control_behavior()
          ---@cast behavior LuaConstantCombinatorControlBehavior
          behavior.enabled = not ready
          record.entry_open = ready
        end
      end
      sync_train_block(record, ready or (occupied and occupied[id]) == true, rail)
      if rail.valid and rail.trains_in_block > 0 and record.entity.valid then
        local target = Gate.partner(record)
        -- A receiving veil blocks even reserved automatic trains and handovers from another gate.
        local linked = not incoming and not record.receiving and (target and layout(target) and not receiving(target)) == true
        local edge_y = record.depart_edge_y
        local filter = record.depart_filter
        if not filter then
          edge_y = center(record).y + EDGE + REACH
          filter = {type = ROLLING_STOCK, area = lane_area(record, spec.depart, RAIL_END - 0.5, EDGE + REACH)}
          record.depart_filter, record.depart_edge_y = filter, edge_y
        end
        local open = linked and Gate.is_open(record)
        local surface = record.surface or record.entity.surface
        for _, car in pairs(surface.find_entities_filtered(filter)) do
          local train = car.name ~= TUG and car.train
          local over, chain
          local candidate = train and car.bounding_box.left_top.y <= edge_y and not in_transfer(train)
          if candidate then
            ---@cast train LuaTrain
            over, chain = hand_over(train, record, open, open and target or nil)
          end
          local held = train and held_trains()[train.id]
          local automatic = train and (not train.manual_mode or held)
          if over == "wait" then
            break
          elseif over == "take" then
            -- Its tug would be sent first; the next gate's transfer steers it from here.
            drop_tug(chain)
            train = car.train
            ---@cast target -nil
            ---@cast train LuaTrain
            ---@cast chain GateTrain
            if not start(record, target, train, car, chain) then
              -- No parking for all of it: it cannot stop while still coming out, so it jams.
              chain.waiting_at, chain.jammed = nil, true
            end
            break
          elseif over == "jam" then
            -- The transfer behind counts as blocked (blocked()) and wrecks what is still coming out.
            chain.jammed = true
          -- On a single track, arrivals come out on this lane: the part still coming out is never
          -- taken, nor an automatic train that stopped there on its way elsewhere, nor for
          -- GUARD_TICKS one driven by hand that came out here. An automatic train heading back in goes
          -- at once; a time guard on every arrival kept one standing there with no path (seen in game).
          elseif candidate and train and not arrival(train) and train.speed * in_sign(train, record) >= -0.01
            and (automatic and (held or bound_for(train, record))
              or not automatic and not guarded(car, record)) then
            -- The schedule names the entrance. The live connection at admission fixes
            -- the exit for the entire train, including LTN and Cybersyn deliveries.
            if open and target and start(record, target, train, car) then
              break
            elseif automatic then
              -- The partner cannot take a train: stopped here, or it would drive on into the ring
              -- towards the station behind it.
              hold(train, record)
            elseif record.energy_needed then
              -- Driven by hand past an entrance that was open a moment ago: stop it before the ring.
              train.speed = 0
              sync_train_block(record, false, rail)
            end
          end
        end
      end
    end
  end
end

-- Moves one carriage into limbo: off the departure lane onto its own parking rail, until it may come
-- out at the partner (release()). Returns false, with the carriage as it was, if it could not be
-- turned or parked.
---@param transfer GateTrain
---@param record StargateRecord
---@param car LuaEntity
---@return boolean
local function park(transfer, record, car)
  local slot, surface, position = Parking.take(transfer)
  if not slot then
    return false
  end
  -- The clone keeps the carriage's orientation, and it must leave the partner facing the way it
  -- entered relative to its motion: lanes always run north into one gate and south out of the other,
  -- so every carriage is turned first, which needs it uncoupled.
  -- The train as it was, and the rest of it, whose ids change as this carriage is uncoupled.
  ---@cast position -nil
  ---@cast surface -nil
  local first = not transfer.first_sent
  local before = first and Railway.hooks.parked and car.train.id
  local neighbours = before and {
    car.get_connected_rolling_stock(defines.rail_direction.front),
    (car.get_connected_rolling_stock(defines.rail_direction.back))
  }
  car.disconnect_rolling_stock(defines.rail_direction.front)
  car.disconnect_rolling_stock(defines.rail_direction.back)
  local turned = car.rotate()
  local clone = turned and car.clone({position = position, surface = surface, force = car.force,
    create_build_effect_smoke = false})
  if not clone then
    if turned then
      car.rotate()
    end
    car.connect_rolling_stock(defines.rail_direction.front)
    car.connect_rolling_stock(defines.rail_direction.back)
    Parking.retry(transfer, slot)
    return false
  end
  -- A clone retains velocity even in manual mode. It otherwise coasts to the end of the slot.
  clone.train.manual_mode = true
  clone.train.speed = 0
  local delay = transfer.delay or 0
  local entry = {car = clone, slot = slot, due = game.tick + delay, speed = transfer.speed or SPEED, first = first}
  local receiver = Gate.get(transfer.to)
  -- advance checks the receiver before either side of this train steps.
  ---@cast receiver -nil
  entry.switch = game.tick + Gate.enter(record, receiver, not transfer.holding)
  transfer.holding = true
  Riders.board(entry, car, record, transfer.to, delay)
  if neighbours then
    -- Before the carriage goes: the part it was on may hold the train's delivery.
    local candidates = {before, car.train.id}
    for _, other in pairs(neighbours) do
      if other.valid and other.train then
        candidates[#candidates + 1] = other.train.id
      end
    end
    Railway.hooks.parked(candidates, clone, car, neighbours)
  end
  transfer.first_sent = true
  car.destroy()
  transfer.sent = transfer.sent + 1
  transfer.queue[transfer.sent] = entry
  transfer.ease = transfer.ease or 0.5
  return true
end

-- Brings parked carriage `entry` out of limbo onto the partner's arrival lane, coupled to the part
-- already out, with its driver seated and its window open again for whoever had it open. Returns
-- false, leaving it parked, if it could not be cloned there.
---@param transfer GateTrain
---@param target StargateRecord
---@param entry GateCar
---@param obstructed boolean?
---@return boolean
local function release(transfer, target, entry, obstructed)
  local car = entry.car
  local position = spawn_position(target, car.name, transfer.last)
  -- Clear the barrier on the release tick. If a train drove up to it, use the extra
  -- northern rail so Factorio cannot couple the two trains at spawn. They meet at speed.
  if target.railway == "single" and target.train_block then sync_train_block(target, true) end
  if obstructed then position.y = position.y - (ARRIVAL_END - RAIL_END) end
  local clone = car.clone({position = position, surface = target.entity.surface, force = car.force,
    create_build_effect_smoke = false})
  if not clone then
    return false
  end
  -- Cloning can succeed on a curve without coupling. Never commit a loose wagon, transfer a
  -- delivery, or move the rider until both carriages belong to the same newly created train.
  local last = transfer.last
  if last and last.valid and clone.train ~= last.train then
    clone.destroy()
    return false
  end
  if entry.first and Railway.hooks.released then Railway.hooks.released(car, clone) end
  Parking.release(entry)
  car.destroy()
  Riders.release(entry, clone)
  storage.rail_guard[clone.unit_number] = {tick = game.tick + GUARD_TICKS, gate = transfer.to}
  transfer.last = clone
  transfer.out_speed = entry.speed
  return true
end

-- How many ticks the arrived part must stand still, with the next carriage due, before that carriage
-- is smashed: a train pushed each tick moves on the next one unless something stops it.
local STUCK_TICKS = 3

-- Whether the next carriage can never come through: the arrived part has stopped (a dead end, or a
-- train in its way), or something else stands on the arrival lane.
---@param transfer GateTrain
---@return boolean?
local function blocked(transfer)
  if transfer.jammed then
    return true
  end
  local last = transfer.last
  if not (last and last.valid) then
    return true
  end
  local y = last.position.y
  if transfer.last_y == y then
    transfer.stuck = (transfer.stuck or 0) + 1
  else
    transfer.last_y, transfer.stuck = y, 0
  end
  return transfer.stuck >= STUCK_TICKS
end

-- Use the same explosion and remnants for a local collision and a remote crash landing.
---@param surface LuaSurface
---@param car LuaEntity
---@param position MapPosition
---@param direction defines.direction?
local function debris(surface, car, position, direction)
  local explosion = car.name .. "-explosion"
  surface.create_entity({name = prototypes.entity[explosion] and explosion or "big-explosion", position = position})
  local remnants = car.name .. "-remnants"
  if not prototypes.entity[remnants] then remnants = "cargo-wagon-remnants" end
  surface.create_entity({name = remnants, position = position, direction = direction or defines.direction.south})
  car.destroy({raise_destroy = true})
end

-- A local collision throws the driver onto the apron, between the tracks of a double gate or
-- east of the single track. Only a crewed carriage needs a search for a safe spot.
---@param target StargateRecord
---@param car LuaEntity
---@param position MapPosition
---@param entry GateCar?
local function wreck(target, car, position, entry)
  local surface = target.entity.surface
  local driver = Riders.eject(car)
  if driver or entry and entry.rider then
    local c, arrive = center(target), layout(target).arrive
    local x = c.x + (arrive == 0 and 2 or arrive / 2)
    local spot = surface.find_non_colliding_position("character", {x, c.y + EDGE - 1}, 4, 0.25) or {x, c.y + EDGE - 1}
    if driver and driver.valid then driver.teleport(spot, surface) end
    if entry then Riders.land(entry, surface, spot) end
  end
  debris(surface, car, position)
end

-- How far a carriage's rear may still be behind the ring's plane for it to count as out: a
-- locomotive stopped at the gate's edge, with no track beyond, has its rear 0.2 tiles behind.
local EMERGED_SLACK = 0.5

-- Whether `car`, arrived at `target`, has come out of the ring: wholly, or all but the slack.
---@param target StargateRecord
---@param car LuaEntity
---@return boolean
local function out_of_ring(target, car)
  return car.bounding_box.left_top.y >= center(target).y + RING_PLANE - EMERGED_SLACK
end

-- Crushes the arrived carriages that have not come out of the ring once the arrived part has
-- stopped: only what has come out survives.
---@param transfer GateTrain
---@param target StargateRecord
local function crush(transfer, target)
  local last = transfer.last
  while last and last.valid and not out_of_ring(target, last) do
    local ahead
    for _, direction in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      local other = last.get_connected_rolling_stock(direction)
      if other and other.position.y > last.position.y then
        ahead = other
      end
    end
    wreck(target, last, last.position)
    last = ahead
  end
  transfer.last = last
end

-- Whether the arrived part's rearmost carriage has come out.
---@param transfer GateTrain
---@param target StargateRecord
---@return boolean?
local function emerged(transfer, target)
  local last = transfer.last
  return not (last and last.valid) or out_of_ring(target, last)
end

-- A carriage that finds no room at the partner crashes into what stands there: after the arrived
-- carriages still in the ring (crush()), against the rear of the carriage ahead. `entry`, if given,
-- is the parked carriage's place in limbo, given up, and its waiting driver.
---@param transfer GateTrain
---@param target StargateRecord
---@param car LuaEntity
---@param entry GateCar?
local function crash(transfer, target, car, entry)
  crush(transfer, target)
  local last = transfer.last
  local position = spawn_position(target, car.name)
  if last and last.valid then
    position.y = last.bounding_box.left_top.y - 1
  end
  if entry then
    Parking.release(entry)
  end
  wreck(target, car, position, entry)
end

-- The saved schedule with the gate's own stop passed (unless `keep_gate_stop` is set, for carriages
-- that stayed behind at the sender): rail records name places on the old surface and are dropped on
-- arrival; a temporary stop at the gate is removed, a permanent one skipped.
---@param train LuaTrain
---@param saved GateSchedule
---@param keep_gate_stop boolean?
function restore_schedule(train, saved, keep_gate_stop)
  if not saved.records or #saved.records == 0 then
    return
  end
  local records, current = {}, saved.current or 1
  for index, record in ipairs(saved.records) do
    if record.rail and not keep_gate_stop then
      if index < (saved.current or 1) then
        current = current - 1
      end
    else
      records[#records + 1] = record
    end
  end
  if #records == 0 then
    return
  end
  current = math.max(1, math.min(current, #records))
  if not keep_gate_stop and not saved.manual and records[current] and records[current].station == saved.station then
    if records[current].temporary then
      saved.removed = true
      table.remove(records, current)
      if current > #records then
        current = 1
      end
    else
      current = current % #records + 1
    end
  end
  if #records == 0 then
    return
  end
  local schedule = train.get_schedule()
  if saved.group then
    -- Keep the train in its group while stripping any temporary stops left on the clone or from an
    -- earlier coupling pass, and recreate the group's permanent schedule if it became empty.
    schedule.group = saved.group
    for index = (schedule.get_record_count() or 0), 1, -1 do
      local existing = schedule.get_record({schedule_index = index})
      if existing and (existing.temporary or existing.rail) then
        schedule.remove_record({schedule_index = index})
      end
    end
    if (schedule.get_record_count() or 0) == 0 then
      local permanent = {}
      for _, record in ipairs(records) do
        if not record.temporary then
          permanent[#permanent + 1] = record
        end
      end
      if #permanent > 0 then
        schedule.set_records(permanent)
      end
      schedule.set_interrupts(saved.interrupts or {})
    end
    for index, record in ipairs(records) do
      if record.temporary then
        local copy = {}
        for k, v in pairs(record) do
          copy[k] = v
        end
        copy.index = {schedule_index = index}
        schedule.add_record(copy)
      end
    end
  else
    schedule.set_records(records)
    schedule.set_interrupts(saved.interrupts or {})
  end
  if not saved.manual then
    schedule.go_to_station(math.min(current, schedule.get_record_count() or current))
  end
end

-- Gives an automatic train a speed. The game refuses one against its path's direction, as when its
-- next stop lies behind it and a locomotive at its rear will take it back (an error, found in a
-- test); it then brakes and turns by itself.
---@param train LuaTrain
---@param speed number
local function keep_speed(train, speed)
  pcall(function()
    train.speed = speed
  end)
end

-- Couples a tug facing out to the front of the arrived part `train`, whose rear end is `last`.
-- Returns the train it makes, or nil if there is no room (then it is driven out by hand as before).
---@param transfer GateTrain
---@param train LuaTrain
---@param last LuaEntity
---@return LuaTrain?
local function add_tug(transfer, train, last)
  local head = train.front_stock == last and train.back_stock or train.front_stock
  ---@cast head -nil
  local position = head.position
  local tug = head.surface.create_entity({name = TUG, force = head.force, direction = defines.direction.south,
    position = {position.x, position.y + half_length(head.name) + half_length(TUG)}})
  if not tug then
    return nil
  end
  if not tug.connect_rolling_stock(defines.rail_direction.back) then
    tug.connect_rolling_stock(defines.rail_direction.front)
  end
  if tug.train ~= last.train then
    tug.destroy()
    return nil
  end
  transfer.tug = tug
  return tug.train
end

-- Removes the transfer's arrival tug, if any.
-- The train left behind is a new one with no schedule (LTN and Cybersyn 2 tests), so an
-- automatic part that has had its schedule back gets it again.
---@param transfer GateTrain
function drop_tug(transfer)
  local tug = transfer.tug
  transfer.tug = nil
  if tug and tug.valid then
    local next = tug.get_connected_rolling_stock(defines.rail_direction.back)
      or tug.get_connected_rolling_stock(defines.rail_direction.front)
    tug.destroy()
    if next and next.valid and next.train and transfer.stop then
      restore_schedule(next.train, transfer.saved)
    end
  end
end

-- Removes the transfer's departure tug, if any.
---@param transfer GateTrain
local function drop_rear_tug(transfer)
  local tug = transfer.rear_tug
  transfer.rear_tug = nil
  if tug and tug.valid then
    tug.destroy()
  end
end

-- Whether sending `front` leaves the rest of the departing `train` with no locomotive facing in:
-- it is the last one.
---@param transfer GateTrain
---@param record StargateRecord
---@param train LuaTrain
---@param front LuaEntity
---@return boolean?
local function last_puller(transfer, record, train, front)
  if transfer.rear_tug or front.type ~= "locomotive" or #train.carriages < 2 or arrival(train) then
    return false
  end
  local movers = in_sign(train, record) > 0 and train.locomotives.front_movers or train.locomotives.back_movers
  return #movers == 1 and movers[1] == front
end

-- Couples a tug facing in behind the rear carriage of the wagons left going in, `rest` at their
-- front, on the tick their locomotive went. Without one the game may set their front at their rear,
-- which on a left-hand curve drew them up to two tiles off for a tick (docs/railway.md); a
-- locomotive coupled on the same tick sets it back (measured). Not earlier: coupling gives the train
-- a new id, and LTN and Cybersyn 2 lose a delivery whose train changes id before its first carriage
-- is through (their tests). Not while the train still comes out of another gate (last_puller()):
-- its rear is in that gate's ring, where the next carriage must couple.
---@param transfer GateTrain
---@param rest LuaEntity
local function add_rear_tug(transfer, rest)
  local train = rest.train
  ---@cast train -nil
  local rear = train.front_stock == rest and train.back_stock or train.front_stock
  ---@cast rear -nil
  local next = rear.get_connected_rolling_stock(defines.rail_direction.front)
  if not next or next.train ~= train then
    next = rear.get_connected_rolling_stock(defines.rail_direction.back)
  end
  if not next or rear == rest then
    return
  end
  -- Along the line from its neighbour, which holds closely enough on a curve: the tug is placed on
  -- the nearest rail and couples by itself (measured).
  local p, q = rear.position, next.position
  local dx, dy = p.x - q.x, p.y - q.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 0.1 then
    return
  end
  local gap = half_length(rear.name) + half_length(TUG)
  local direction = math.floor(math.atan2(-dx, dy) / (2 * math.pi) * 16 + 0.5) % 16
  local tug = rear.surface.create_entity({name = TUG, force = rear.force, direction = COMPASS[direction],
    position = {p.x + dx / d * gap, p.y + dy / d * gap}})
  if tug and tug.train ~= rest.train then
    tug.destroy()
    tug = nil
  end
  transfer.rear_tug = tug
end

-- Once an automatic train's arrived part has a locomotive facing out, gives it its schedule back
-- so that it can drive itself; transfer.stop, its current stop, marks that from then on. A part
-- that has none gets a tug first: driven out by hand, it would take the default branch at a
-- junction just beyond the gate.
---@param transfer GateTrain
local function steer(transfer)
  local last = transfer.last
  local train = last and last.valid and last.train
  if not train or transfer.saved.manual or transfer.stop then
    return
  end
  ---@cast last -nil
  local movers = out_sign(train, last) > 0 and train.locomotives.front_movers or train.locomotives.back_movers
  if #movers == 0 then
    train = not transfer.tug and add_tug(transfer, train, last)
    if not train then
      return
    end
  end
  -- Restoring the schedule leaves a fresh clone standing; the carriages behind would then wait at
  -- the ring for it and the whole train crawl (seen in game).
  local current = math.max(math.abs(train.speed), transfer.out_speed or transfer.speed or SPEED)
  restore_schedule(train, transfer.saved)
  local schedule = train.get_schedule()
  if (schedule.get_record_count() or 0) > 0 then
    transfer.stop = schedule.current
  end
  keep_speed(train, current * out_sign(train, last))
end

-- Puts the arrived part (back) in automatic mode, heading for its stop, at the speed it has.
-- Needed after every coupling, which makes a train manual and sets its schedule back to the first
-- record (measured).
---@param transfer GateTrain
---@param train LuaTrain
local function drive_itself(transfer, train)
  local current = train.speed
  if transfer.saved.removed then
    -- A coupled locomotive brings the schedule it was cloned with, which still has the temporary
    -- stop restore_schedule took out, so the stop's index would point at the old gate (an LTN test:
    -- a double-headed train stood with no path behind the gate it came out of).
    restore_schedule(train, transfer.saved)
  end
  train.get_schedule().go_to_station(transfer.stop)
  train.manual_mode = false
  keep_speed(train, current)
end

-- Replay the distance between cars, not a stale sample of the departing train's speed. While it
-- accelerates, the speed at the first car is too low to clear a coupling pitch by the next due
-- tick. Correct for actual movement each tick, allowing for rail rounding and the speed cap.
---@param transfer GateTrain
---@param target StargateRecord
---@param entry GateCar
---@param tick integer
---@return number
local function arrival_speed(transfer, target, entry, tick)
  local speed = transfer.out_speed or transfer.speed or SPEED
  if not entry or not entry.car.valid or entry.due <= tick then return speed end
  local last = transfer.last
  ---@cast last -nil
  local pitch = half_length(last.name) + half_length(entry.car.name)
  local distance = spawn_y(target, entry.car.name) + pitch - last.position.y
  return math.min(MAX_SPEED, math.max(0.01, (distance + 0.02) / (entry.due - tick)))
end

-- Automatic mode lets the engine steer through junctions. A braking or pathless train ignores
-- speed assignments, so push it manually. That push still has to respect the next coupling.
---@param transfer GateTrain
---@param target StargateRecord
---@param entry GateCar
---@param tick integer
local function move_out(transfer, target, entry, tick)
  local last = transfer.last
  local train = last and last.valid and last.train
  if not train then return end
  ---@cast last -nil
  local speed = arrival_speed(transfer, target, entry, tick)
  local feeding = entry or transfer.car
  if transfer.stop and not transfer.pushing then
    local handed = train.manual_mode
    if handed then drive_itself(transfer, train) end
    local current = math.abs(train.speed)
    -- Hyper-accelerating locomotives gain more than half a tile per tick between updates and
    -- can outrun the straight pocket. Keep them manual until the last wagon is coupled.
    if not handed and (train.state ~= defines.train_state.on_the_path or current < (transfer.pace or 0) - 1e-4)
        or feeding and current - speed > 0.5 then
      transfer.pushing = true
    else
      if feeding then keep_speed(train, speed * out_sign(train, last)) end
      transfer.pace = feeding and speed or current
      return
    end
  end
  if transfer.pushing and not feeding then speed = math.max(speed, SPEED) end
  drive_out(train, last, speed)
end

local function prune_guards()
  local guards = storage.rail_guard
  if not guards then
    return
  end
  local tick = game.tick
  for unit_number, guard in pairs(guards) do
    if type(guard) ~= "table" or guard.tick <= tick then
      guards[unit_number] = nil
    end
  end
end

---@param transfer GateTrain
local function finish_arrived(transfer)
  local last = transfer.last
  drop_tug(transfer)
  if not (last and last.valid and last.train) then
    return
  end
  local train = last.train
  ---@cast train -nil
  for _, car in pairs(train.carriages) do
    storage.rail_guard[car.unit_number] = {tick = game.tick + GUARD_TICKS, gate = transfer.to}
  end
  if in_transfer(train) then
    -- Handed on to the next gate, whose transfer gives it its schedule back.
    return
  end
  if transfer.stop then
    -- It drives itself from here, at the speed it has.
    drive_itself(transfer, train)
  else
    restore_schedule(train, transfer.saved)
    train.manual_mode = transfer.saved.manual
    -- Leaves at the speed it came through; an automatic train then follows its path.
    keep_speed(train, (transfer.out_speed or transfer.speed or SPEED) * out_sign(train, last))
  end
  if Railway.hooks.arrived and not transfer.saved.manual then
    Railway.hooks.arrived(train)
  end
end

---@param index integer
---@param transfer GateTrain
local function remove_transfer(index, transfer)
  storage.rail_receiving[transfer.to] = nil
  table.remove(storage.rail_transfers, index)
end

---@param index integer
---@param transfer GateTrain
local function finish(index, transfer)
  remove_transfer(index, transfer)
  if transfer.holding then Gate.end_receive(transfer.to) end
  prune_guards()
  finish_arrived(transfer)
end

-- Departure can end long before arrival. Release unused credits exactly once, and give the
-- schedule back only to stock that survived on the sender's side of an interrupted transfer.
---@param transfer GateTrain
---@param car LuaEntity?
local function end_departure(transfer, car)
  if car and car.valid and car.name == TUG then
    car = car.get_connected_rolling_stock(defines.rail_direction.front) or car.get_connected_rolling_stock(defines.rail_direction.back)
  end
  transfer.car = nil
  drop_rear_tug(transfer)
  Parking.cancel(transfer)
  if car and car.valid and car.train then
    car.train.speed = 0
    restore_schedule(car.train, transfer.saved, true)
    car.train.manual_mode = transfer.saved.manual
  end
end

-- Running out of energy, for the upkeep or for a carriage's travel cost, is the only shutdown that
-- interrupts an admitted departure. The carriage that could not be paid for is lost. The engine may
-- have moved one more rear edge past the plane since step_in last ran. Park it first.
---@param record StargateRecord
function Gate.cut_train(record)
  local plane = center(record).y + RING_PLANE
  for _, transfer in pairs(storage.rail_transfers or {}) do
    if transfer.from == record.unit_number and transfer.car and transfer.car.valid then
      local front = transfer.led and transfer.car or leading(transfer.car.train, record)
      if front and front.valid and front.name ~= TUG then
        local box = front.bounding_box
        if box.left_top.y < plane then
          local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
            or front.get_connected_rolling_stock(defines.rail_direction.back)
          if transfer.unpaid or box.right_bottom.y > plane or not park(transfer, record, front) then
            wreck(record, front, front.position)
          end
          front = rest
        end
      end
      end_departure(transfer, front)
      if front and front.valid and front.train then
        front.train.manual_mode = true
        front.train.speed = 0
      end
    end
  end
end

-- Scatter successive cars around the survivors, a golden angle apart so long trains fill the
-- clearing. Flames and lights expire on their own and cannot hurt riders or start a forest fire.
---@param surface LuaSurface
---@param point MapPosition
---@param car LuaEntity
---@param angle number
local function scatter(surface, point, car, angle)
  local radius = 5 + 9 * math.random()
  local pos = {x = point.x + radius * math.cos(angle), y = point.y + radius * math.sin(angle)}
  pos = surface.find_non_colliding_position("character", pos, 4, 0.5) or point
  debris(surface, car, pos, COMPASS[math.random(0, 7) * 2])
  local ticks = math.random(300, 540)
  rendering.draw_animation({animation = "bte-stargate-wreck-flame", surface = surface, target = pos,
    render_layer = "explosion", animation_offset = math.random(0, 89), time_to_live = ticks})
  rendering.draw_light({sprite = "utility/light_medium", surface = surface, target = pos, scale = 2,
    color = {1, 0.4, 0.08}, intensity = 0.8, time_to_live = ticks})
end

-- Loss of the receiving gate collapses this hop. Choose one visited world for the entire queue,
-- independently of the sender's power or survival. A surface being deleted is still valid here.
---@param transfer GateTrain
---@param deleting_surface integer?
local function collapse(transfer, deleting_surface)
  local anchor
  for _, entry in pairs(transfer.queue) do
    if entry.rider and entry.rider.character.valid then
      anchor = entry.rider.character
      break
    end
    if entry.car.valid then anchor = entry.car end
  end
  ---@type LuaSurface?, MapPosition?
  local surface, point
  if anchor then surface, point = Transfer.emergency_landing(anchor, deleting_surface) end
  local angle = math.random() * 2 * math.pi
  for i = transfer.next_out, transfer.sent do
    local entry = transfer.queue[i]
    Parking.release(entry)
    if entry.rider then
      local character = entry.rider.character
      local spot = surface and point and character.valid and surface.find_non_colliding_position(character.name, point, 3, 0.5)
      Riders.land(entry, surface, spot or point)
    end
    if entry.car.valid then
      if surface and point then
        scatter(surface, point, entry.car, angle)
        angle = angle + 2.399963
      else
        entry.car.destroy({raise_destroy = true})
      end
    end
  end
  transfer.queue = {}
end

-- Before a removed gate's rails are cleared: wrecks any carriages caught on those rails (throwing
-- their drivers clear, since a rail cannot be removed from under rolling stock), and restores the
-- schedules and modes of any connected carriages that survive outside the gate.
---@param id integer
---@param record StargateRecord
---@param deleting_surface integer?
function Railway.gate_removed(id, record, deleting_surface)
  Railway.init_storage()
  local doomed, rail_cars = {}, {}
  for _, rail in pairs(record and record.rails or {}) do
    if rail.valid then
      for _, car in pairs(rail.surface.find_entities_filtered({type = ROLLING_STOCK, area = rail.bounding_box})) do
        if car.valid and not doomed[car.unit_number] then
          doomed[car.unit_number] = true
          rail_cars[#rail_cars + 1] = car
        end
      end
    end
  end
  ---@param car LuaEntity?
  ---@return LuaEntity?
  local function survivor(car)
    if car and car.valid and car.train then
      for _, member in pairs(car.train.carriages) do
        if member.valid and not doomed[member.unit_number] and member.name ~= TUG then
          return member
        end
      end
    end
  end
  local aborted = {}
  for index = #storage.rail_transfers, 1, -1 do
    local transfer = storage.rail_transfers[index]
    if transfer.from == id and transfer.to ~= id then
      -- Even with an empty queue the final carriage may still need to be pushed out.
      aborted[#aborted + 1] = {transfer = transfer, sender = survivor(transfer.car), keep = true}
    elseif transfer.to == id then
      aborted[#aborted + 1] = {
        transfer = transfer,
        sender = survivor(transfer.car),
        arrived = survivor(transfer.last)
      }
      remove_transfer(index, transfer)
    end
  end
  for _, car in pairs(rail_cars) do
    if car.valid then
      local surface, position = car.surface, car.position
      local driver = Riders.eject(car)
      if driver and driver.valid then
        local beside = {position.x + 2, position.y}
        local spot = surface.find_non_colliding_position("character", beside, 8, 0.25) or beside
        driver.teleport(spot, surface)
      end
      debris(surface, car, position)
    end
  end
  if #aborted > 0 then
    prune_guards()
  end
  for _, entry in pairs(aborted) do
    end_departure(entry.transfer, entry.sender)
    if not entry.keep then
      collapse(entry.transfer, deleting_surface)
      entry.transfer.last = entry.arrived
      finish_arrived(entry.transfer)
    end
  end
  if next(held_trains()) then
    release_held()
  end
end

-- Fires the arrival splash for parked carriage `entry` SPLASH_PEAK_TICKS before it is due, so its
-- peak hides the carriage appearing; the first also starts the arrival side's body sound. A driver
-- waiting with it switches shots independently of the splash.
---@param transfer GateTrain
---@param target StargateRecord
---@param entry GateCar
---@param tick integer
local function announce(transfer, target, entry, tick)
  if entry.rider and not entry.viewed and tick >= (entry.switch or entry.due - 64) then
    Riders.show(entry, target.entity, tick)
  end
  if not entry.flashed and tick >= entry.due - SPLASH_PEAK_TICKS then
    entry.flashed = true
    splash(target, layout(target).arrive, entry.speed)
    if not transfer.body_out then
      transfer.body_out = tick
      local t = center(target)
      target.entity.surface.play_sound({path = "bte-stargate-train-body", position = {t.x, t.y + RING_PLANE}})
    end
  end
end

-- Steps the departure side: drives the train in and parks each carriage whose rear has passed the
-- ring.
---@param transfer GateTrain
---@param record StargateRecord
---@param target StargateRecord
---@param train LuaTrain
---@param speed number
---@param handed boolean?
local function step_in(transfer, record, target, train, speed, handed)
  -- The train's northmost carriage, found once: afterwards each carriage sent leaves the next
  -- one in front, so transfer.car stays it without walking every carriage's box each tick.
  if not transfer.led then
    transfer.car, transfer.led = leading(train, record), true
  end
  local front = transfer.car
  -- step_in runs only while the sending train still has stock.
  ---@cast front -nil
  if front.name == TUG then
    -- Everything it kept company has gone in.
    drop_rear_tug(transfer)
    transfer.car = nil
    return
  end
  local puller = last_puller(transfer, record, train, front)
  local box = front.bounding_box
  local front_y, rear = box.left_top.y, box.right_bottom.y
  local c = center(record)
  transfer.flashed = transfer.flashed or {}
  local flashed = transfer.flashed[front.unit_number] or 0
  if flashed < 1 and (front_y + rear) / 2 <= c.y + RING_PLANE + speed * DEPART_LEAD_TICKS then
    flashed = 1
    splash(record, layout(record).depart, speed)
    -- One quiet liquid body under the whole train on each side: it starts with the first
    -- carriage, and its loop is replayed while the rest pass.
    if not transfer.body_in then
      transfer.body_in = game.tick
      record.entity.surface.play_sound({path = "bte-stargate-train-body", position = {c.x, c.y + RING_PLANE}})
    end
  end
  transfer.flashed[front.unit_number] = flashed
  local ready = rear <= c.y + RING_PLANE
  -- A carriage goes into limbo at once. Only a transfer saved before the wait (no delay) still
  -- needs room at the partner first, as its carriages come straight out.
  local delay = transfer.delay or 0
  local fits = ready and (delay > 0 or not transfer.queue[transfer.next_out] and room(transfer, target, front.name))
  if ready and (fits or delay == 0 and not handed and blocked(transfer)) then
    local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
    if not rest or rest == front then
      rest = front.get_connected_rolling_stock(defines.rail_direction.back)
    end
    -- Each carriage pays as it goes into limbo, once even if parking it has to be tried again.
    if fits and delay > 0 and not transfer.prepaid and transfer.paid ~= front.unit_number then
      if not Gate.spend(record, TravelCost.quote(record, target, front)) then
        transfer.unpaid = true
        Gate.overdraw(record) -- cuts this train
        return
      end
      transfer.paid = front.unit_number
    end
    local gone = fits and park(transfer, record, front)
    if gone then
      transfer.failed = nil
    elseif fits then
      -- A carriage that cannot be turned or parked is tried again next tick, but a started train
      -- must finish: after STUCK_TICKS failures it is wrecked.
      transfer.failed = (transfer.failed or 0) + 1
    end
    if not gone and (not fits or transfer.failed >= STUCK_TICKS) then
      if delay > 0 then
        wreck(target, front, spawn_position(target, front.name))
      else
        crash(transfer, target, front)
      end
      transfer.failed, gone = nil, true
    end
    if gone and puller and rest and rest.valid then
      add_rear_tug(transfer, rest)
    end
    if gone then
      transfer.car = rest
      if not (rest and rest.valid and rest.train) then return end
      train = rest.train
      rear = rest.bounding_box.right_bottom.y
    else
      -- Reconnecting after a failed clone replaces the LuaTrain instance.
      if not (front.valid and front.train) then return end
      train = front.train
    end
  end
  if train and train.valid then
    -- A carriage past the ring waiting for room at the partner (transfers saved before the wait)
    -- rolls on behind the veil for up to SLACK, as the part already out moves at the same speed
    -- and makes room within a tick or so; stopping it at once stood the train still for a tick.
    if rear <= c.y + RING_PLANE - SLACK then
      train.manual_mode = true
      train.speed = 0
    else
      drive_in(train, transfer.car, speed)
    end
  end
end

-- Steps the arrival side: brings out the next parked carriage once it is due and there is room,
-- or crashes it if the part already out has stopped.
---@param transfer GateTrain
---@param target StargateRecord
---@param handed boolean?
---@param tick integer
local function step_out(transfer, target, handed, tick)
  local queue = transfer.queue
  local head = transfer.next_out
  local entry = queue[head]
  if not entry or entry.due > tick + LIMBO_TICKS - 54 then return end
  -- The queue is ordered by due tick. Nothing beyond the camera horizon can be due to flash.
  for i = head, transfer.sent do
    local pending = queue[i]
    if pending.due > tick + LIMBO_TICKS - 54 then break end
    announce(transfer, target, pending, tick)
  end
  if tick < entry.due then return end
  if not entry.car.valid then
    Gate.leave(target, false)
    queue[head], transfer.next_out = nil, head + 1
    Parking.release(entry)
    Riders.recover(entry, target)
    return
  end
  local fits = room(transfer, target, entry.car.name)
  if not (fits or not handed and blocked(transfer)) then
    return
  end
  local last = transfer.last
  local arriving = last and last.valid and last.train and math.abs(last.train.speed)
  local rail = not last and target.railway == "single" and target.edge_rail
  local obstructed = rail and rail.valid and rail.trains_in_block > 0
  local gone = fits and release(transfer, target, entry, obstructed)
  if gone then
    transfer.failed_out = nil
    transfer.last_y, transfer.stuck = nil, nil
    -- Coupling slows the arrived part for the added weight; it keeps the speed it had.
    if not handed then
      if arriving and transfer.last.train then
        transfer.last.train.speed = arriving * out_sign(transfer.last.train, transfer.last)
      end
      -- A tug would bridge the gap and couple both trains. Let move_out drive the
      -- first carriage into the obstruction before handing control to the schedule.
      if not obstructed then steer(transfer) end
    end
  elseif fits then
    -- Something else in the way at the partner: tried again next tick, then counted as blocked.
    transfer.failed_out = (transfer.failed_out or 0) + 1
  end
  if not gone and (not fits or transfer.failed_out >= STUCK_TICKS) then
    crash(transfer, target, entry.car, entry)
    transfer.failed_out, gone = nil, true
  end
  if gone then
    Gate.leave(target, true)
    queue[head], transfer.next_out = nil, head + 1
  end
end

-- A short, self-fading piece on each side. Before the body loop was added, saves stored true.
---@param transfer GateTrain
---@param side string
---@param gate StargateRecord
---@param tick integer
local function continue_sound(transfer, side, gate, tick)
  local at = transfer[side]
  if type(at) == "number" and tick - at >= BODY_TICKS then
    transfer[side] = tick
    local c = center(gate)
    gate.entity.surface.play_sound({path = "bte-stargate-train-body-loop", position = {c.x, c.y + RING_PLANE}})
  end
end

---@param transfer GateTrain
---@param target StargateRecord
---@param handed boolean?
---@param tick integer
local function departure(transfer, target, handed, tick)
  local record = Gate.get(transfer.from)
  local car = transfer.car
  ---@cast car -nil
  if not (record and layout(record) and car.valid and car.train) then
    end_departure(transfer, car)
    return
  end
  -- A held train accelerates immediately. A moving one starts accelerating at the veil. Only
  -- stock still entering can accelerate: a parked train gains no speed in limbo.
  local acceleration = transfer.acceleration or 0
  local ease = transfer.ease or ((transfer.speed or SPEED) < SPEED and 0.5 or 0)
  local speed = math.min(transfer.top or SPEED, (transfer.speed or SPEED) + acceleration * ease)
  if ease > 0 and ease < 1 then transfer.ease = math.min(1, ease + 0.5 * speed / EASE_LENGTH) end
  if acceleration <= 0 then speed = math.max(speed, SPEED) end
  if not transfer.delay and handed then speed = math.max(speed, math.abs(transfer.last.train.speed)) end
  transfer.speed = speed
  local train = car.train
  ---@cast train -nil
  step_in(transfer, record, target, train, speed, handed)
  if transfer.car and transfer.car.valid then
    continue_sound(transfer, "body_in", record, tick)
  else
    end_departure(transfer)
  end
end

-- The next gate takes control of the physical train on a loop. Store the handover once, but
-- recheck the coupling: a split or an interrupted downstream transfer can give control back.
---@param transfer GateTrain
---@return boolean?
local function handed_over(transfer)
  local front = transfer.forward and transfer.forward.car
  local last = transfer.last
  return front and front.valid and last and last.valid and front.train == last.train
end

---@param index integer
---@param transfer GateTrain
---@param tick integer
---@return nil
local function advance(index, transfer, tick)
  local target = Gate.get(transfer.to)
  if not (target and layout(target)) then
    -- Silent removal by another script, before the periodic gate cleanup.
    end_departure(transfer, transfer.car)
    collapse(transfer)
    finish(index, transfer)
    return
  end
  local handed = handed_over(transfer)
  if transfer.car then departure(transfer, target, handed, tick) end
  if transfer.waiting_at then
    local gate, last = Gate.get(transfer.waiting_at), transfer.last
    if gate and layout(gate) and last and last.valid and on_departure_lane(gate, last.train) then return end
    transfer.waiting_at = nil
  end
  step_out(transfer, target, handed, tick)
  local pending = transfer.queue[transfer.next_out]
  if pending then continue_sound(transfer, "body_out", target, tick) end
  -- The last car must clear the ring even when the departure gate no longer exists.
  if not (transfer.car or pending) then
    if handed or emerged(transfer, target) then return finish(index, transfer) end
    if blocked(transfer) then
      crush(transfer, target)
      return finish(index, transfer)
    end
  end
  if not handed and transfer.last then move_out(transfer, target, pending, tick) end
end

function Railway.update()
  if not storage.rail_receiving then Railway.init_storage() end
  local tick = game.tick
  for index = #storage.rail_transfers, 1, -1 do
    advance(index, storage.rail_transfers[index], tick)
  end
end

---@return boolean
function Railway.active()
  return storage.rail_transfers and storage.rail_transfers[1] ~= nil
end

return Railway
