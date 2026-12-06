-- The gate as a train station: rails, a station, and signals through its lanes, and trains sent
-- through the ring one carriage at a time to the partner's arrival lane. How it works, what was
-- measured, and how it differs from RiftRail, whose carriage-by-carriage clone technique it follows:
-- docs/railway.md.
--
-- In short: the entry signal at the departure edge is red until the gate could send a train, so
-- trains wait in front of it under their schedule. Railway.check (every Gate.TRANSFER_TICKS) syncs
-- that signal and takes a train whose front crosses the edge; Railway.update (every tick) drives it
-- in, clones each carriage behind the veil onto the partner's arrival lane, drives the arriving part
-- out, smashes carriages that cannot come out, and gives the complete train its schedule back.
local Gate = require("scripts.gate")
local Routes = require("scripts.routes")

local Railway = {}

-- Set by control.lua for the train dispatchers (scripts/ltn.lua, scripts/cybersyn.lua):
-- `sent(candidates, clone)` when a transfer's first carriage has come out, with the ids of the
-- trains its delivery may be on (the train as it came in, then the parts it was split into), and
-- `arrived(train)` once a train is wholly through with its schedule back.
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
local NORTH = defines.direction.north
local SIGNAL_OPEN = defines.signal_state.open

function Railway.init_storage()
  storage.rail_transfers = storage.rail_transfers or {}
  storage.rail_guard = storage.rail_guard or {}
  storage.rail_held = storage.rail_held or {}
end

-- Station-mode gates by unit_number; built lazily for saves reloaded without a version bump.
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
local function held_trains()
  storage.rail_held = storage.rail_held or {}
  return storage.rail_held
end

local function center(record)
  if record.center then
    return record.center
  end
  local position = record.entity.position
  return {x = position.x + CENTER, y = position.y + CENTER}
end

local function layout(record)
  return record.railway and LAYOUTS[record.railway]
end

-- The lanes a mode uses, as x offsets.
local function lanes(mode)
  local spec = LAYOUTS[mode]
  if spec.depart == spec.arrive then
    return {spec.depart}
  end
  return {spec.depart, spec.arrive}
end

local function lane_area(record, dx, from, to)
  local c = center(record)
  return {{c.x + dx - 0.9, c.y + from}, {c.x + dx + 0.9, c.y + to}}
end

local HIDDEN = "bte-stargate-rail-hidden"

-- Rolling stock anywhere on the gate's rails.
local function stock_on_rails(record, mode)
  local found = {}
  for _, dx in pairs(lanes(mode)) do
    for _, car in pairs(record.entity.surface.find_entities_filtered({type = ROLLING_STOCK, area = lane_area(record, dx, RAIL_END - 0.5, EDGE + 0.5)})) do
      found[#found + 1] = car
    end
  end
  return found
end

local function busy(record)
  local id = record.entity.unit_number
  for _, transfer in pairs(storage.rail_transfers or {}) do
    if transfer.from == id or transfer.to == id then
      return true
    end
  end
  return false
end

Railway.in_transfer = busy
Gate.in_rail_transfer = busy

function Railway.can_enable(force)
  local tech = force and force.valid and force.technologies["bte-stargate-rail-transit"]
  return tech ~= nil and tech.researched
end

-- The layout's version: gates built with an earlier one get the missing pieces and a moved station.
local LAYOUT = 8

-- Places the rails and station for record.railway, adding whatever is missing (after a configuration
-- change, or a layout from an earlier version: then a train may stand on the rails, so nothing is
-- removed but a misplaced station).
local function build(record)
  local spec = layout(record)
  if not spec then
    return
  end
  local gate = record.entity
  local surface = gate.surface
  local c = center(record)
  local rails, seen_rails = {}, {}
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
  local function remember_signal(sig)
    if sig and sig.valid and not seen_signals[sig.unit_number] then
      seen_signals[sig.unit_number] = true
      signals[#signals + 1] = sig
    end
  end
  for _, old in pairs(record.signals or {}) do
    remember_signal(old)
  end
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
  record.signals = signals
  -- The entry signal's switch, closed until Railway.check finds the gate ready.
  if entry and not (record.entry_control and record.entry_control.valid) then
    local control = surface.create_entity({name = ENTRY_CONTROL, position = entry.position, force = gate.force,
      create_build_effect_smoke = false})
    if control then
      control.destructible = false
      local behavior = control.get_or_create_control_behavior()
      behavior.get_section(1).set_slot(1, {value = {type = CLOSE_SIGNAL.type, name = CLOSE_SIGNAL.name, quality = "normal"}, min = 1})
      behavior.enabled = true
      control.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(
        entry.get_wire_connector(defines.wire_connector_id.circuit_red, true), false, defines.wire_origin.script)
      local signal_behavior = entry.get_or_create_control_behavior()
      signal_behavior.close_signal = true
      signal_behavior.circuit_condition = {first_signal = CLOSE_SIGNAL, comparator = ">", constant = 0}
      record.entry_control, record.entry_open = control, false
    end
  end
  record.rail_layout = LAYOUT
  local id = record.unit_number or gate.unit_number
  record.unit_number = id
  station_gates()[id] = record
  Routes.invalidate()
end

-- Whether the block out of `target`'s arrival lane is free and not reserved, as its exit signal
-- shows. A gate without the signal (it could not be placed) is not held back.
local function exit_clear(target)
  local signal = target.exit_signal
  if signal == nil and target.signals then
    for _, candidate in pairs(target.signals) do
      if candidate.valid and candidate.name == EXIT_SIGNAL then
        signal = candidate
        target.exit_signal = signal
        break
      end
    end
  end
  return not (signal and signal.valid) or signal.signal_state == SIGNAL_OPEN
end

-- Switches station mode: nil (off) or one of Railway.MODES. Refused, returning false and a reason,
-- while Stargate rail transit is unresearched (for enabling) or while a train is on the gate's rails
-- or passing through either way.
function Railway.set_mode(record, mode)
  if not (record and record.entity.valid) then
    return false
  end
  if mode == record.railway then
    return true
  end
  if mode and not Railway.can_enable(record.entity.force) then
    return false, {"bte-stargate-gui.station-locked"}
  end
  if record.railway and (busy(record) or #stock_on_rails(record, record.railway) > 0) then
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
function Railway.station(record)
  return record.station and record.station.valid and record.station or nil
end

-- The gate that owns `station`.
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
  Railway.init_storage()
  storage.station_gates = nil
  storage.map_labels_pruned = nil
  for _, record in pairs(storage.gates) do
    if record.entity.valid and record.railway then
      build(record)
    end
  end
  Railway.maintain()
  -- Tugs live only as long as their transfer; any other is left over (a deleted surface, an error).
  local kept = {}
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
end

-- Which way a positive speed moves `train` along a north-south track: 1 south, -1 north. Positive
-- speed moves a train towards its front stock; with one carriage, the way that carriage faces.
local function south_sign(train)
  local front, back = train.front_stock, train.back_stock
  if front ~= back then
    return front.position.y > back.position.y and 1 or -1
  end
  return math.cos(front.orientation * 2 * math.pi) < 0 and 1 or -1
end

-- Drives `train` along the lanes at `speed` tiles a tick: south (out of a gate) or north (into one).
local function drive(train, south, speed)
  train.manual_mode = true
  train.speed = speed * south_sign(train) * (south and 1 or -1)
end

-- Which way a positive speed moves `train` out of a gate whose arrival lane holds its end `tail`:
-- 1 away from it, -1 towards it. Out along the straight lane that is south, but a train running on
-- round a loop into another gate can have its tail further south than its head.
local function out_sign(train, tail)
  if train.front_stock ~= train.back_stock and tail and (tail == train.front_stock or tail == train.back_stock) then
    return tail == train.back_stock and 1 or -1
  end
  return south_sign(train)
end

-- Drives `train` out of a gate at `speed`, away from its end `tail`.
local function drive_out(train, tail, speed)
  train.manual_mode = true
  train.speed = speed * out_sign(train, tail)
end

-- The end of `train` going into `record`'s gate: the one on its departure lane. A train that runs
-- out of one gate and round into another may have its other end further north.
local function head(train, record)
  local c, spec = center(record), layout(record)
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
local function drive_in(train, front, speed)
  if train.front_stock == train.back_stock or not front then
    drive(train, false, speed)
    return
  end
  train.manual_mode = true
  train.speed = front == train.front_stock and speed or -speed
end

-- The carriage of `train` furthest in (northmost).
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
local function half_length(name)
  local cached = half_lengths[name]
  if not cached then
    local prototype = prototypes.entity[name]
    cached = ((prototype.joint_distance or 4) + (prototype.connection_distance or 3)) / 2
    half_lengths[name] = cached
  end
  return cached
end

-- Where the next carriage of kind `name` appears: on the partner's arrival lane, its front at the
-- back of the arrival pocket, still behind the ring's plane, so it drives out through the veil. After the first,
-- each is placed exactly one coupling length behind the previous one, which room() lets move at
-- least that far first: at speed it has moved up to a tick's travel further, and a clone placed at
-- the rail end then would not couple.
local function spawn_position(target, name, last)
  local c = center(target)
  -- Keep the half-tile offset tuned to the artwork, independent of the station's braking target.
  local y = c.y + ARRIVAL_END + half_length(name) - 0.5
  if last and last.valid then
    y = math.max(y, last.position.y - half_length(last.name) - half_length(name))
  end
  return {x = c.x + layout(target).arrive, y = y}
end

-- Whether the arrival lane has room for a carriage of kind `name`: the previous clone has moved a
-- coupling's length on, or for the first, nothing stands there.
local function room(transfer, target, name)
  local spawn = spawn_position(target, name)
  local last = transfer.last
  if last and last.valid then
    return last.position.y - spawn.y >= half_length(last.name) + half_length(name) - 0.01
  end
  return target.entity.surface.count_entities_filtered({type = ROLLING_STOCK,
    area = lane_area(target, layout(target).arrive, ARRIVAL_END - 0.5, ARRIVAL_END + 2 * half_length(name) + 0.5), limit = 1}) == 0
end

-- Whether `car` came out of `record`'s gate less than GUARD_TICKS ago. Guards are kept per gate:
-- a train that came out of one gate and drove straight into another was kept waiting there.
local function guarded(car, record)
  local guard = storage.rail_guard[car.unit_number]
  if type(guard) == "table" and game.tick < guard.tick then
    return guard.gate == record.entity.unit_number
  end
  storage.rail_guard[car.unit_number] = nil
  return false
end

-- The transfer whose part still coming out is `train`, if any.
local function arrival(train)
  for _, transfer in pairs(storage.rail_transfers) do
    if transfer.last and transfer.last.valid and transfer.last.train == train then
      return transfer
    end
  end
end

-- Whether automatic `train` is heading for `record`'s station, or standing at it.
local function bound_for(train, record)
  local station = record.station
  return station ~= nil and (train.path_end_stop == station or train.station == station)
end

local function in_transfer(train)
  for _, transfer in pairs(storage.rail_transfers) do
    if transfer.car and transfer.car.valid and transfer.car.train == train then
      return true
    end
  end
  return false
end

-- Whether the partner's arrival lane is free of other transfers.
local function receiving(target)
  local transfers = storage.rail_transfers
  if not transfers or transfers[1] == nil then
    return false
  end
  local id = target.unit_number or target.entity.unit_number
  for i = 1, #transfers do
    if transfers[i].to == id then
      return true
    end
  end
  return false
end

-- One carriage meeting the veil at lane `dx` of `record`'s gate: the splash animation (16 frames, four
-- ticks each, starting on its first frame whatever the tick), centred on the lane and covering the
-- column of the veil the carriage fills on screen as it vanishes or appears, and a short sound there.
local SPLASH_FRAMES = 16
local SPLASH_TICKS = 64
local function splash(record, dx, sound)
  local gate = record.entity
  local speed = SPLASH_FRAMES / SPLASH_TICKS
  rendering.draw_animation({
    animation = "bte-stargate-splash", target = {gate.position.x + dx, gate.position.y}, surface = gate.surface,
    -- Over the veil's front part (elevated-higher-object), which would dim it.
    render_layer = "explosion", animation_speed = speed,
    animation_offset = (SPLASH_FRAMES - (game.tick * speed) % SPLASH_FRAMES) % SPLASH_FRAMES, time_to_live = SPLASH_TICKS
  })
  local c = center(record)
  gate.surface.play_sound({path = sound, position = {c.x + dx, c.y + RING_PLANE}})
  -- A short bright cyan light on the surroundings while the splash plays (scripts/gate.lua VEIL_LIGHT).
  rendering.draw_light({sprite = "utility/light_medium", scale = 3.5, intensity = 0.9, color = {0.3, 0.85, 1},
    surface = gate.surface, target = {c.x + dx, c.y + RING_PLANE - 1.6}, time_to_live = 48})
end

-- The splash brightens for its first quarter before it peaks, so each starts this many ticks before
-- the moment it should hide: the arriving carriage appearing, when it is sent, and the departing one
-- vanishing, which on screen happens earlier, once its centre passes the ring's line and it is drawn
-- behind the ring and the veil.
local SPLASH_PEAK_TICKS = 16
-- The departing carriage is seen to vanish a little after its centre passes the line, so its splash
-- starts later than the peak alone would say (tuned in game).
local DEPART_LEAD_TICKS = 11

local function start(record, target, train, car, chain)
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
  storage.rail_transfers[#storage.rail_transfers + 1] = {
    from = record.entity.unit_number, to = target.entity.unit_number, car = car, saved = saved,
    speed = speed, acceleration = acceleration, top = math.min(math.max(top, speed, SPEED), MAX_SPEED)
  }
  drive_in(train, leading(train, record), speed)
end

-- How far beyond the gate's edge a held train may stand and still be held; a train moved further
-- away (by hand) goes back to its schedule.
local HOLD_REACH = 12

-- Whether `train` stands on `record`'s departure lane, between the ring and HOLD_REACH beyond the edge.
local function on_departure_lane(record, train)
  local front = train.front_stock
  if not (front and front.valid and front.surface == record.entity.surface) then
    return false
  end
  local c, spec = center(record), layout(record)
  for _, car in pairs({front, train.back_stock}) do
    local position = car.position
    if math.abs(position.x - c.x - spec.depart) < 1 and position.y > c.y + RAIL_END and position.y < c.y + EDGE + HOLD_REACH then
      return true
    end
  end
  return false
end

local function hold(train, record)
  held_trains()[train.id] = {train = train, gate = record.entity.unit_number}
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

-- What `record`'s gate does with `train` when it is still coming out of another gate and its head
-- has reached this one: nil if it is not, "take" if the gate takes it as it would the same train
-- arriving on its own (automatic, this gate's station its next stop; driven by hand, the gate open),
-- else "jam"; and that other transfer. Never into the gate it is still coming out of: its tail is
-- there. A train with no locomotive facing out ahead has not had its schedule back yet (steer()); it
-- gets it now to tell. Left to the transfer behind, a train that could not go in was pushed against
-- the end of this gate's hidden rails for ever, its tail waiting at the sender (a test).
local function hand_over(train, record, linked, open)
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
    ok = (open or not record.ready) and current and record.station and current.station == record.station.backer_name
  end
  return ok and linked and "take" or "jam", transfer
end

-- Sends any train that has reached the edge of an open station gate whose partner is a station too.
function Railway.check()
  if next(held_trains()) then
    release_held()
  end
  local stations = station_gates()
  if not next(stations) then
    return
  end
  local gates = storage.gates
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
      local ready = false
      if record.open then
        local target = record.partner and gates[record.partner]
        if target and target.entity.valid and layout(target) and not receiving(target) then
          ready = exit_clear(target)
        end
      end
      if record.entry_open ~= ready then
        local control = record.entry_control
        if control and control.valid then
          control.get_control_behavior().enabled = not ready
          record.entry_open = ready
        end
      end
      if rail.valid and rail.trains_in_block > 0 and record.entity.valid then
        local target = Gate.partner(record)
        local linked = (target and layout(target) and not receiving(target)) == true
        local edge_y = record.depart_edge_y
        local filter = record.depart_filter
        if not filter then
          edge_y = center(record).y + EDGE + REACH
          filter = {type = ROLLING_STOCK, area = lane_area(record, spec.depart, RAIL_END - 0.5, EDGE + REACH)}
          record.depart_filter, record.depart_edge_y = filter, edge_y
        end
        local open = linked and record.open == true or Gate.is_open(record)
        local surface = record.surface or record.entity.surface
        for _, car in pairs(surface.find_entities_filtered(filter)) do
          local train = car.name ~= TUG and car.train
          local over, chain
          if train and car.bounding_box.left_top.y <= edge_y and not in_transfer(train) then
            over, chain = hand_over(train, record, linked, open)
          end
          local automatic = train and (not train.manual_mode or held_trains()[train.id])
          if over == "take" then
            -- Its tug would be sent first; the next gate's transfer steers it from here.
            drop_tug(chain)
            train = car.train
            start(record, target, train, car, chain)
            break
          elseif over == "jam" then
            -- The transfer behind counts as blocked (blocked()) and wrecks what is still coming out.
            chain.jammed = true
          -- On a single track, arrivals come out on this lane: the part still coming out is never
          -- taken, nor an automatic train that stopped there on its way elsewhere, nor for
          -- GUARD_TICKS one driven by hand that came out here. An automatic train heading back in goes
          -- at once; a time guard on every arrival kept one standing there with no path (seen in game).
          elseif train and car.bounding_box.left_top.y <= edge_y and not in_transfer(train)
            and not arrival(train) and train.speed * in_sign(train, record) >= -0.01
            and (automatic and (held_trains()[train.id] or bound_for(train, record))
              or not automatic and not guarded(car, record)) then
            -- An automatic train is here only because the signal let it in, or it had reserved its way
            -- through before the signal closed and, as at any vanilla signal, kept going: it goes,
            -- whatever has changed since. A train driven by hand goes while the gate is open, as if
            -- it ran a red signal; carriages that cannot come out are wrecked.
            -- A reserved automatic train may finish a departure after disengagement,
            -- but that exception must never admit a train during an engaged gate's startup.
            if linked and (open or (automatic and not record.ready)) then
              start(record, target, train, car)
              break
            elseif automatic then
              -- The partner cannot take a train: stopped here, or it would drive on into the ring
              -- towards the station behind it.
              hold(train, record)
            end
          end
        end
      end
    end
  end
end

-- The character riding a carriage (rolling stock seats only a driver), put out to be seated in its
-- clone, and the players looking at it, to look at the clone.
local function crew(car)
  local driver = car.get_driver()
  if driver then
    car.set_driver(nil)
    if driver.object_name == "LuaPlayer" then
      -- Driven remotely: put out, the view left where it was, as for vehicles (scripts/transfer.lua).
      local position, surface = driver.position, driver.surface
      if driver.controller_type == defines.controllers.remote then
        driver.set_controller({type = defines.controllers.remote, position = position, surface = surface})
      end
      driver = nil
    end
  end
  local watchers = {}
  for _, player in pairs(game.connected_players) do
    if player.opened == car then
      watchers[#watchers + 1] = player
    end
  end
  return driver, watchers
end

-- Moves one carriage through: from the departure lane to a clone on the partner's arrival lane.
-- Returns false, with the carriage as it was, if it could not be turned or cloned.
local function send(transfer, record, target, car)
  local position = spawn_position(target, car.name, transfer.last)
  -- The clone keeps the carriage's orientation, and it must leave the partner facing the way it
  -- entered relative to its motion: lanes always run north into one gate and south out of the other,
  -- so every carriage is turned first, which needs it uncoupled.
  -- The train as it was, and the rest of it, whose ids change as this carriage is uncoupled.
  local before = car.train and car.train.id
  local neighbours = not transfer.first_sent and Railway.hooks.sent and {
    car.get_connected_rolling_stock(defines.rail_direction.front),
    (car.get_connected_rolling_stock(defines.rail_direction.back))
  }
  car.disconnect_rolling_stock(defines.rail_direction.front)
  car.disconnect_rolling_stock(defines.rail_direction.back)
  local turned = car.rotate()
  local clone = turned and car.clone({position = position, surface = target.entity.surface, force = car.force,
    create_build_effect_smoke = false})
  if not clone then
    if turned then
      car.rotate()
    end
    car.connect_rolling_stock(defines.rail_direction.front)
    car.connect_rolling_stock(defines.rail_direction.back)
    return false
  end
  local driver, watchers = crew(car)
  if driver and driver.valid then
    driver.teleport(clone.position, clone.surface)
    clone.set_driver(driver)
  end
  for _, player in pairs(watchers) do
    if player.valid then
      player.opened = clone
    end
  end
  if neighbours then
    -- Before the carriage goes: the part it was on may hold the train's delivery.
    local candidates = {before, car.train.id}
    for _, other in pairs(neighbours) do
      if other.valid and other.train then
        candidates[#candidates + 1] = other.train.id
      end
    end
    Railway.hooks.sent(candidates, clone, car, neighbours)
    transfer.first_sent = true
  end
  car.destroy()
  storage.rail_guard[clone.unit_number] = {tick = game.tick + GUARD_TICKS, gate = transfer.to}
  transfer.last = clone
  transfer.ease = transfer.ease or 0.5
  return true
end

-- How many ticks the arrived part must stand still, with the next carriage due, before that carriage
-- is smashed: a train pushed each tick moves on the next one unless something stops it.
local STUCK_TICKS = 3

-- Whether the next carriage can never come through: the arrived part has stopped (a dead end, or a
-- train in its way), or something else stands on the arrival lane.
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

-- Destroys one carriage at `position` on `target`'s surface, with its cargo: its explosion and
-- remnants appear there, and its driver lands on the floor beside the arrival lane, towards the
-- gate's centre (between the tracks of a two-track gate, east of a single one: a train coming out
-- has it on its left), clear of the track where carriages may stand and in front of the portal.
local function wreck(target, car, position)
  local surface = target.entity.surface
  local driver = crew(car)
  if driver and driver.valid then
    local c, arrive = center(target), layout(target).arrive
    local x = c.x + (arrive == 0 and 2 or arrive / 2)
    local spot = surface.find_non_colliding_position("character", {x, c.y + EDGE - 1}, 4, 0.25)
    driver.teleport(spot or {x, c.y + EDGE - 1}, surface)
  end
  local explosion = car.name .. "-explosion"
  surface.create_entity({name = prototypes.entity[explosion] and explosion or "big-explosion", position = position})
  local remnants = car.name .. "-remnants"
  if prototypes.entity[remnants] then
    surface.create_entity({name = remnants, position = position, direction = defines.direction.south})
  end
  car.destroy({raise_destroy = true})
end

-- How far a carriage's rear may still be behind the ring's plane for it to count as out: a
-- locomotive stopped at the gate's edge, with no track beyond, has its rear 0.2 tiles behind.
local EMERGED_SLACK = 0.5

-- Whether `car`, arrived at `target`, has come out of the ring: wholly, or all but the slack.
local function out_of_ring(target, car)
  return car.bounding_box.left_top.y >= center(target).y + RING_PLANE - EMERGED_SLACK
end

-- Crushes the arrived carriages that have not come out of the ring once the arrived part has
-- stopped: only what has come out survives.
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
local function emerged(transfer, target)
  local last = transfer.last
  return not (last and last.valid) or out_of_ring(target, last)
end

-- A carriage that finds no room at the partner crashes into what stands there: after the arrived
-- carriages still in the ring (crush()), against the rear of the carriage ahead.
local function crash(transfer, target, car)
  crush(transfer, target)
  local last = transfer.last
  local position = spawn_position(target, car.name)
  if last and last.valid then
    position.y = last.bounding_box.left_top.y - 1
  end
  wreck(target, car, position)
end

-- The saved schedule with the gate's own stop passed (unless `keep_gate_stop` is set, for carriages
-- that stayed behind at the sender): rail records name places on the old surface and are dropped on
-- arrival; a temporary stop at the gate is removed, a permanent one skipped.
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
local function keep_speed(train, speed)
  pcall(function()
    train.speed = speed
  end)
end

-- Couples a tug facing out to the front of the arrived part `train`, whose rear end is `last`.
-- Returns the train it makes, or nil if there is no room (then it is driven out by hand as before).
local function add_tug(transfer, train, last)
  local head = train.front_stock == last and train.back_stock or train.front_stock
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
local function drop_rear_tug(transfer)
  local tug = transfer.rear_tug
  transfer.rear_tug = nil
  if tug and tug.valid then
    tug.destroy()
  end
end

-- Whether sending `front` leaves the rest of the departing `train` with no locomotive facing in:
-- it is the last one.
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
local function add_rear_tug(transfer, rest)
  local train = rest.train
  local rear = train.front_stock == rest and train.back_stock or train.front_stock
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
  local tug = rear.surface.create_entity({name = TUG, force = rear.force, direction = direction,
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
local function steer(transfer)
  local last = transfer.last
  local train = last and last.valid and last.train
  if not train or transfer.saved.manual or transfer.stop then
    return
  end
  local movers = out_sign(train, last) > 0 and train.locomotives.front_movers or train.locomotives.back_movers
  if #movers == 0 then
    train = not transfer.tug and add_tug(transfer, train, last)
    if not train then
      return
    end
  end
  -- Restoring the schedule leaves a fresh clone standing; the carriages behind would then wait at
  -- the ring for it and the whole train crawl (seen in game).
  local current = math.max(math.abs(train.speed), transfer.speed or SPEED)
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

-- Moves the arrived part on each tick while carriages are still coming.
-- * Without its schedule back (driven by hand, or no locomotive facing out yet): driven straight
--   out at the transfer speed.
-- * With it: drives itself, so the game picks its branches like any train's.
-- * Once it would slow down (its speed drops, or it brakes for a signal or station, or has no path),
--   it is pushed straight on instead (transfer.pushing) until the transfer ends, gathering speed
--   with the part still going in. Left to brake, it stopped in the ring and every carriage behind
--   was crushed (seen in game). The push is manual because the game ignores a speed set on an
--   automatic train that wants to stop (measured).
local function move_out(transfer, target, speed)
  local last = transfer.last
  local train = last and last.valid and last.train
  if not train then
    return
  end
  if not transfer.stop then
    drive_out(train, last, speed)
    return
  end
  if transfer.pushing then
    transfer.pushing = math.max(transfer.pushing, speed)
    drive_out(train, last, math.max(transfer.pushing, SPEED))
    return
  end
  -- Just handed back after a coupling, the train still reports its manual state for this tick.
  local handed = train.manual_mode
  if handed then
    drive_itself(transfer, train)
  end
  local current = math.abs(train.speed)
  local pace = transfer.pace or current
  if (not handed and train.state ~= defines.train_state.on_the_path) or current < pace - 1e-4 then
    transfer.pushing = math.max(pace, current, speed)
    drive_out(train, last, math.max(transfer.pushing, SPEED))
  else
    transfer.pace = current
  end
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

local function finish_arrived(transfer)
  local last = transfer.last
  drop_tug(transfer)
  if not (last and last.valid and last.train) then
    return
  end
  local train = last.train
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
    keep_speed(train, (transfer.speed or SPEED) * out_sign(train, last))
  end
  if Railway.hooks.arrived and not transfer.saved.manual then
    Railway.hooks.arrived(train)
  end
end

local function finish(index, transfer)
  drop_rear_tug(transfer)
  table.remove(storage.rail_transfers, index)
  prune_guards()
  finish_arrived(transfer)
end

local function restore_sender(car, saved)
  if car and car.valid and car.train then
    car.train.speed = 0
    restore_schedule(car.train, saved, true)
    car.train.manual_mode = saved.manual
  end
end

-- A transfer whose gate or partner is gone stops: the carriages outside the dead gate's rails stay
-- there with their schedule, and those already through keep the copy.
local function abort(index, transfer)
  local car = transfer.car
  if car and car.valid and car.name == TUG then
    car = car.get_connected_rolling_stock(defines.rail_direction.front) or car.get_connected_rolling_stock(defines.rail_direction.back)
  end
  drop_rear_tug(transfer)
  restore_sender(car, transfer.saved)
  finish(index, transfer)
end

-- Before a removed gate's rails are cleared: wrecks any carriages caught on those rails (throwing
-- their drivers clear, since a rail cannot be removed from under rolling stock), and restores the
-- schedules and modes of any connected carriages that survive outside the gate.
function Railway.gate_removed(id, record)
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
    if transfer.from == id or transfer.to == id then
      aborted[#aborted + 1] = {
        transfer = transfer,
        sender = survivor(transfer.car),
        arrived = survivor(transfer.last)
      }
      table.remove(storage.rail_transfers, index)
    end
  end
  for _, car in pairs(rail_cars) do
    if car.valid then
      local surface, position = car.surface, car.position
      local driver = crew(car)
      if driver and driver.valid then
        local beside = {position.x + 2, position.y}
        local spot = surface.find_non_colliding_position("character", beside, 8, 0.25) or beside
        driver.teleport(spot, surface)
      end
      local explosion = car.name .. "-explosion"
      surface.create_entity({name = prototypes.entity[explosion] and explosion or "big-explosion", position = position})
      local remnants = car.name .. "-remnants"
      if prototypes.entity[remnants] then
        surface.create_entity({name = remnants, position = position, direction = defines.direction.south})
      end
      car.destroy({raise_destroy = true})
    end
  end
  if #aborted > 0 then
    prune_guards()
  end
  for _, entry in pairs(aborted) do
    drop_rear_tug(entry.transfer)
    restore_sender(entry.sender, entry.transfer.saved)
    entry.transfer.last = entry.arrived
    finish_arrived(entry.transfer)
  end
  if next(held_trains()) then
    release_held()
  end
end

-- Runs every tick while a train is passing through.
function Railway.update()
  for index = #storage.rail_transfers, 1, -1 do
    local transfer = storage.rail_transfers[index]
    local record, target = Gate.get(transfer.from), Gate.get(transfer.to)
    if not (record and target and layout(record) and layout(target)) then
      abort(index, transfer)
    else
      -- Both parts gather speed together, as one train would; one with no locomotive working
      -- (wagons pushed in, or out of fuel) is driven at SPEED at least.
      local acceleration = transfer.acceleration or 0
      -- A train that came in slow, or held standing, gains speed from the start, or it would never
      -- get its first carriage through.
      local ease = transfer.ease or ((transfer.speed or SPEED) < SPEED and 0.5 or 0)
      local speed = math.min(transfer.top or SPEED, (transfer.speed or SPEED) + acceleration * ease)
      if ease > 0 and ease < 1 then
        transfer.ease = math.min(1, ease + 0.5 * speed / EASE_LENGTH)
      end
      if acceleration <= 0 then
        speed = math.max(speed, SPEED)
      end
      -- Its part already out has been taken into the next gate (hand_over()): that transfer drives
      -- it, and this one only adds carriages to its tail.
      local out = transfer.last
      local handed = out and out.valid and out.train and in_transfer(out.train)
      local car = transfer.car
      local train = car and car.valid and car.train
      -- Once out, the train drives itself and may pull away faster than the script feeds it, or the
      -- next carriage appears falling behind and does not couple (seen in game). While carriages
      -- are still going in, it is held to the whole train's speed: its front locomotive alone,
      -- light, gained speed several times faster, and the rest keeping up with it jerked the train
      -- forward (seen in game). Once all are through, or handed on, the rest keeps up with it.
      if out and out.valid and out.train then
        local current = math.abs(out.train.speed)
        if train and not handed and current > speed then
          -- A hyper-accelerating modded locomotive that gains > 0.5 tiles/tick in a single C++ tick
          -- would outrun the coupling window in automatic mode; hold it manually until coupled.
          if current - speed > 0.5 then
            transfer.pushing = speed
            drive_out(out.train, out, speed)
          else
            keep_speed(out.train, speed * (out.train.speed > 0 and 1 or -1))
          end
        else
          speed = math.max(speed, current)
        end
      end
      transfer.speed = speed
      if not train then
        -- Everything is sent: the arrived part is driven out until its last carriage has emerged;
        -- if it stops first, what is still in the ring is crushed.
        if emerged(transfer, target) or handed then
          finish(index, transfer)
        elseif blocked(transfer) then
          crush(transfer, target)
          finish(index, transfer)
        else
          move_out(transfer, target, speed)
        end
      else
        -- The train's northmost carriage, found once: afterwards each carriage sent leaves the next
        -- one in front, so transfer.car stays it without walking every carriage's box each tick.
        if not transfer.led then
          transfer.car, transfer.led = leading(train, record), true
        end
        local front = transfer.car
        if front.name == TUG then
          -- Everything it kept company has gone in.
          drop_rear_tug(transfer)
          transfer.car = nil
          goto continue
        end
        local puller = last_puller(transfer, record, train, front)
        local box = front.bounding_box
        local front_y, rear = box.left_top.y, box.right_bottom.y
        local c = center(record)
        local lead = speed * SPLASH_PEAK_TICKS
        transfer.flashed = transfer.flashed or {}
        local flashed = transfer.flashed[front.unit_number] or 0
        if flashed < 1 and (front_y + rear) / 2 <= c.y + RING_PLANE + speed * DEPART_LEAD_TICKS then
          flashed = 1
          splash(record, layout(record).depart, "bte-stargate-car-in")
        end
        if flashed < 2 and rear <= c.y + RING_PLANE + lead then
          flashed = 2
          splash(target, layout(target).arrive, "bte-stargate-car-out")
        end
        transfer.flashed[front.unit_number] = flashed
        local ready = rear <= c.y + RING_PLANE
        local fits = ready and room(transfer, target, front.name)
        if ready and (fits or not handed and blocked(transfer)) then
          local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
          if not rest or rest == front then
            rest = front.get_connected_rolling_stock(defines.rail_direction.back)
          end
          local last = transfer.last
          local arriving = last and last.valid and last.train and math.abs(last.train.speed)
          local gone = fits and send(transfer, record, target, front)
          if gone then
            transfer.failed = nil
            -- Coupling slows the arrived part for the added weight; it keeps the speed it had.
            if not handed then
              if arriving and transfer.last.train then
                transfer.last.train.speed = arriving * out_sign(transfer.last.train, transfer.last)
              end
              steer(transfer)
            end
          elseif fits then
            -- A carriage that cannot be turned or cloned (something else in the way at the partner)
            -- is tried again next tick, but a started train must finish: after STUCK_TICKS failures
            -- it counts as blocked.
            transfer.failed = (transfer.failed or 0) + 1
          end
          if not gone and (not fits or transfer.failed >= STUCK_TICKS) then
            crash(transfer, target, front)
            transfer.failed, gone = nil, true
          end
          if gone and puller and rest and rest.valid then
            add_rear_tug(transfer, rest)
          end
          if gone then
            transfer.car = rest
            train = rest and rest.valid and rest.train
            rear = train and rest.bounding_box.right_bottom.y
          else
            -- Reconnecting after a failed clone replaces the LuaTrain instance.
            train = front.valid and front.train
          end
        end
        if train and train.valid then
          -- A carriage past the ring waiting for room at the partner rolls on behind the veil for
          -- up to SLACK, as the part already out moves at the same speed and makes room within a
          -- tick or so; stopping it at once stood the train still for a tick (a visible jerk).
          if rear <= c.y + RING_PLANE - SLACK then
            train.manual_mode = true
            train.speed = 0
          else
            drive_in(train, transfer.car, speed)
          end
        end
        if not handed then
          move_out(transfer, target, speed)
        end
      end
    end
    ::continue::
  end
end

function Railway.active()
  return storage.rail_transfers and storage.rail_transfers[1] ~= nil
end

return Railway
