-- Station geometry, rails, stops, signals, and the barrier for manual trains. Admission
-- and transfers stay in railway.lua. No dependency on the gate lifecycle is needed here.
local Routes = require("scripts.routes")
local Station = {}

local RAIL = "bte-stargate-rail"
local STATION = "bte-stargate-station"
local EXIT_SIGNAL = "bte-stargate-exit-signal"
local ENTRY_SIGNAL = "bte-stargate-entry-signal"
local ENTRY_CONTROL = "bte-stargate-entry-control"
-- The entry signal closes while its control sends this signal.
local CLOSE_SIGNAL = {type = "virtual", name = "signal-red"}
-- Invisible barrier across the departure lane while the gate cannot accept a train.
local TRAIN_BLOCK = "bte-stargate-train-block"
-- A carriage passes the ring when its rear clears this plane, in tiles south of the center.
local RING_PLANE = 2
-- Flush with the ring so the barrier spans 2.0..3.0 relative to center: stopped trains
-- keep their nose ahead of the veil while wagons on the gate's south edge (y = 6) remain clear.
local BARRIER_Y = RING_PLANE + 0.5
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
local EDGE = 7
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
Station.MODES = {"single", "right", "left"}
local NORTH = defines.direction.north
local SIGNAL_OPEN = defines.signal_state.open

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

-- Removes station mode's rails and stop, and any carriage on those rails first:
-- a rail cannot be removed from under one.
---@param record StargateRecord
function Station.remove(record)
  for _, rail in pairs(record.rails or {}) do
    if rail.valid then
      for _, car in pairs(rail.surface.find_entities_filtered({type = ROLLING_STOCK, area = rail.bounding_box})) do
        car.destroy()
      end
      rail.destroy()
    end
  end
  if record.station and record.station.valid then
    record.station.destroy()
  end
  for _, signal in pairs(record.rail_signals or {}) do
    if signal.valid then
      signal.destroy()
    end
  end
  if record.entry_control and record.entry_control.valid then
    record.entry_control.destroy()
  end
  if record.train_block and record.train_block.valid then
    record.train_block.destroy()
  end
  if storage.station_gates then
    local id = record.unit_number or (record.entity and record.entity.valid and record.entity.unit_number)
    if id then
      storage.station_gates[id] = nil
    end
  end
  record.rails, record.edge_rail, record.arrive_rail, record.arrive_direction, record.station = nil, nil, nil, nil, nil
  record.rail_signals, record.exit_signal, record.entry_signal = nil, nil, nil
  record.entry_control, record.entry_open, record.train_block = nil, nil, nil
  record.depart_filter, record.depart_edge_y, record.stopped = nil, nil, nil
  record.refused, record.cleared, record.approved = nil, nil, nil
  Routes.invalidate()
end

-- The layout's version: gates built with an earlier one get the missing pieces and a moved station.
local LAYOUT = 9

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
    force = record.entity.force, create_build_effect_smoke = false, preserve_ghosts_and_corpses = true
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
  Station.departure_filter(record, spec.depart)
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
  record.entry_signal, record.rail_signals = entry, signals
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

-- Replaces a hidden rail behind the ring, so that every path through it is computed again.
---@param record StargateRecord
---@return boolean
function Station.replace_rail(record)
  local spec = layout(record)
  if not spec then return false end
  local c = center(record)
  local surface = record.entity.surface
  -- Neither the station's rail nor one the signals are connected to.
  local position = {c.x + spec.depart, c.y + HIDDEN_Y[3]}
  local old = surface.find_entity(HIDDEN, position)
  if not old then return false end
  local at
  for i, rail in pairs(record.rails) do
    if rail == old then at = i end
  end
  if not old.destroy() then return false end
  local rail = surface.create_entity({name = HIDDEN, position = position, direction = NORTH,
    force = record.entity.force, create_build_effect_smoke = false})
  if not rail then return false end
  rail.destructible = false
  record.rails[at or #record.rails + 1] = rail
  return true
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

-- The gate's station, if it is in station mode.
---@param record StargateRecord
---@return LuaEntity?
function Station.station(record)
  return record.station and record.station.valid and record.station or nil
end

-- The gate that owns `station`.
---@param station LuaEntity
---@return StargateRecord?
function Station.gate_of(station)
  for _, record in pairs(storage.gates) do
    if record.station == station then
      return record
    end
  end
end

-- Periodic upkeep (every 30 ticks): upgrades layouts from older saves (reinstalling the same
-- version raises no configuration change) and drops obsolete map labels.
function Station.maintain()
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

function Station.rebuild()
  storage.station_gates = nil
  storage.map_labels_pruned = nil
  for _, record in pairs(storage.gates) do
    if record.entity.valid and record.railway then
      build(record)
    end
  end
  Station.maintain()
end

-- Cache the lane filter at build time, or on first use for a save that predates it.
---@param record StargateRecord
---@param dx number
---@return EntitySearchFilters
function Station.departure_filter(record, dx)
  record.depart_filter = {type = ROLLING_STOCK, area = lane_area(record, dx, RAIL_END - 0.5, EDGE + REACH)}
  record.depart_edge_y = center(record).y + EDGE + REACH
  return record.depart_filter
end

-- `ready` turns the entry signal green. `passable` opens the barrier that stops trains driven by hand.
---@param record StargateRecord
---@param ready boolean
---@param passable boolean
function Station.interlock(record, ready, passable)
  if record.entry_open ~= ready then
    local control = record.entry_control
    if control and control.valid then
      local behavior = control.get_control_behavior()
      ---@cast behavior LuaConstantCombinatorControlBehavior
      behavior.enabled = not ready
      record.entry_open = ready
    end
  end
  sync_train_block(record, passable, record.edge_rail)
end

Station.ROLLING_STOCK = ROLLING_STOCK
Station.EDGE = EDGE
Station.RING_PLANE = RING_PLANE
Station.RAIL_END = RAIL_END
Station.center = center
Station.layout = layout
Station.lane_area = lane_area
Station.gates = station_gates
Station.stock_on_rails = stock_on_rails
Station.sync_train_block = sync_train_block
Station.build = build
Station.exit_clear = exit_clear

return Station
