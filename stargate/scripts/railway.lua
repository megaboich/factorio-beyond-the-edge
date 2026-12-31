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
-- smashes carriages that cannot come out, and gives the complete train its schedule back. If the
-- partner has no tracks, the signal stays red, but a train that enters anyway is taken and every
-- carriage is wrecked there (derail()).
--
-- With the travel energy cost on, a train that reserves the entry signal is turned away while the gate
-- has not enough energy for it, and waits at the red signal (funded()). Past the signal nothing waits:
-- each carriage pays as it goes in, and the first that cannot closes the connection (step_in()). The
-- rate is fixed when the train starts to cross (crossing_rate()).
local Gate = require("scripts.gate")
local Progression = require("scripts.progression")
local Station = require("scripts.rail_station")
local Transfer = require("scripts.transfer")
local Parking = require("scripts.rail_parking")
local Riders = require("scripts.rail_riders")
local TravelCost = require("scripts.travel_cost")
local Hazards = require("scripts.hazards")
local Notices = require("scripts.notices")
local Events = require("scripts.events")

---@class GateCar
---@field car LuaEntity
---@field due integer
---@field speed number
---@field slot integer?
---@field switch integer?
---@field first boolean?
---@field flashed boolean?
---@field viewed boolean?
---@field rider {character:LuaEntity,player:integer?,unit:integer?,to:integer?,shielded:boolean?}?
---@field shielded boolean? Whether it could be damaged before limbo; nil in older saves.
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
---@field old_id integer? The id the train had before its first gate, for other mods; nil in older saves.
---@field rate number? Joules per tonne for every carriage, fixed at the start; nil in older saves.
---@field paid integer? The carriage whose travel cost was taken last, by unit number.
---@field unpaid boolean? The store ran out on the carriage in the ring.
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
---@field crashed boolean? A carriage has crashed at the exit. The rest of the train follows it.
---@field led boolean?
---@field pushing boolean?
---@field trackless boolean? The partner has no tracks: every carriage is wrecked there.
---@field force integer? The train's force, for messages; nil in older saves.
---@field exit_name string? The partner's name, for a message once it is gone.
---@field reported boolean? Whether the loss of this train has been reported.
---@field halted boolean? The next gate has cut this train: the part that is out does not move on.
---@field cut GateCut? Set once its sending gate has failed with the train in it.

-- A train whose sending gate failed. What is out by then stops behind the partner, and players are told
-- once it stands (finish_arrived()).
---@class GateCut
---@field gate string The sending gate's name.
---@field force integer The sending gate's force.
---@field rear string? A map link to what stayed behind, if anything did.
---@field lost string? A map link to where a carriage was destroyed, if one was.
---@field wrecked string? The name of the destroyed carriage.
---@field wreck_at integer? When its other half comes out of the partner, as a wreck, once the ring is clear.
---@field whole boolean? Nothing had gone in yet and nothing was lost.

local Railway = {}

-- Set by control.lua for the train dispatchers (scripts/ltn.lua, scripts/cybersyn.lua):
-- `parked(candidates, clone)` when a transfer's first carriage has gone into limbo, with the ids of
-- the trains its delivery may be on (the train as it came in, then the parts it was split into),
-- `released(car, clone)` when that carriage comes out as `clone`, and `arrived(train)` once a train is
-- wholly through with its schedule back. `cut(ids, train)` when a train lost carriages in a failing gate:
-- `train`, in manual mode, is the half its delivery is on, and `ids` are those it had until then.
Railway.hooks = {}

Railway.MODES = Station.MODES
Railway.station = Station.station
Railway.gate_of = Station.gate_of
Railway.maintain = Station.maintain
local center, layout, lane_area = Station.center, Station.layout, Station.lane_area
local RAIL_END, EDGE, ROLLING_STOCK = Station.RAIL_END, Station.EDGE, Station.ROLLING_STOCK

-- An invisible locomotive (prototypes/rails.lua) put at the front of an arriving part that has no
-- locomotive facing out, so that it can follow its schedule from its first carriage.
local TUG = "bte-stargate-tug"
-- Keep the arrival pocket behind the veil; the extra northern rail is for approach braking.
local ARRIVAL_END = -5
-- The ring's plane. A carriage is taken once its rear has passed it, so it has driven in under the
-- veil before it disappears. The art fades it by height; its centre never changes sprite order.
local RING_PLANE = 2
-- Tiles a carriage waiting for room at the partner may roll on behind the ring before the train is
-- stopped.
local SLACK = 1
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
-- Where the front half of a cut train stops: its rear this far south of the gate's centre, just past the
-- edge. One that is pushed by hand stops as soon as it is clear of the ring, as it ignores red signals.
local CUT_STOP, CUT_STOP_PUSHED = EDGE, RING_PLANE + 1
-- Over how many tiles it brakes, at least, and for each tile a tick of its speed: about 25 ticks at SPEED,
-- 16 at MAX_SPEED.
local BRAKE_MIN, BRAKE_PER_SPEED = 4, 8
-- Where the wreck of the carriage that was cut through lies behind the partner, from the gate's centre:
-- its middle just south of the ring.
local CUT_WRECK = RING_PLANE + 1.5
-- Tiles a tick: the slowest it moves on to where it brakes.
local CUT_SPEED = 0.1
-- Tiles: near enough to that place to count as there.
local CUT_NEAR = 0.05
-- How long each carriage is out of the world between the gates: a character's whole trip
-- (scripts/transfer.lua), so a driver seated in a carriage waits as long as one on foot or in a
-- Spidertron. Each parked carriage records its camera cut separately. Transfers saved before
-- the wait have none (`transfer.delay` nil).
local LIMBO_TICKS = Gate.TRAVEL_TICKS
-- How long before its release a parked driver's camera cuts to the partner.
local CAMERA_HORIZON = LIMBO_TICKS - Gate.CUT_TICKS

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

-- Held trains by id; created on first use too, for saves from before holding.
---@return table<integer,{gate:integer,train:LuaTrain}>
local function held_trains()
  storage.rail_held = storage.rail_held or {}
  return storage.rail_held
end

-- Factorio uses sixteen clockwise directions starting at north, numbered from zero.
local COMPASS = {
  [0] = defines.direction.north, defines.direction.northnortheast, defines.direction.northeast, defines.direction.eastnortheast,
  defines.direction.east, defines.direction.eastsoutheast, defines.direction.southeast, defines.direction.southsoutheast,
  defines.direction.south, defines.direction.southsouthwest, defines.direction.southwest, defines.direction.westsouthwest,
  defines.direction.west, defines.direction.westnorthwest, defines.direction.northwest, defines.direction.northnorthwest
}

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
  if record.railway and #Station.stock_on_rails(record, record.railway) > 0 then
    return false, {"bte-stargate-gui.station-occupied"}
  end
  -- Removes the rails, station, and signals, and clears carriages off them.
  Gate.remove_railway(record)
  record.railway = mode
  Station.build(record)
  Gate.refresh(record)
  return true
end

-- After a configuration change: rebuilds what is missing, and cleans up migrated fields.
function Railway.rebuild()
  storage.route_plans = nil -- Obsolete per-train exit reservations from development saves.
  local kept = {}
  Railway.init_storage(kept)
  Station.rebuild()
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

-- The arrival lane's offset from the centre. Without tracks, trains come out in the middle.
---@param target StargateRecord
---@return number
local function arrive_dx(target)
  local spec = layout(target)
  return spec and spec.arrive or 0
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
  return {x = center(target).x + arrive_dx(target), y = y}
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
-- A carriage of a train that was cut is guarded at every gate until it moves again. Otherwise a gate that
-- opens again would pull in the half that stands there.
---@param car LuaEntity
---@param record StargateRecord
---@return boolean?
local function guarded(car, record)
  local guard = storage.rail_guard[car.unit_number]
  if type(guard) == "table" and guard.cut and car.train.speed == 0 then return true end
  if type(guard) == "table" and game.tick < guard.tick then
    return guard.gate == record.unit_number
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

-- Couple and split operations change train IDs. Keep these lookups for one admission check
-- only. An emerging train can already be departing through the next gate, so track both ends.
---@return table<integer,boolean>?,table<integer,boolean>?,table<integer,GateTrain>?
local function index_transfers()
  if not storage.rail_transfers[1] then return nil, nil, nil end
  local lanes, departing, arriving = {}, {}, {}
  for _, transfer in ipairs(storage.rail_transfers) do
    local car, last = transfer.car, transfer.last
    if car and car.valid then
      lanes[transfer.from] = true
      local train = car.train
      if train then departing[train.id] = true end
    end
    -- A reservation alone must not lower the barrier while the first carriage is in limbo.
    if last and last.valid then
      local target = storage.gates[transfer.to]
      if target and target.railway == "single" then lanes[transfer.to] = true end
      local train = last.train
      if train and not arriving[train.id] then arriving[train.id] = transfer end
    end
  end
  return lanes, departing, arriving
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
  -- A short bright cyan light on the surroundings while the splash plays (scripts/gate_visuals.lua VEIL_LIGHT).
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

-- How often the cost of a train that was turned away is worked out again, as its cargo or the distance
-- can change.
local RECOUNT_TICKS = 60

-- The trains heading for the gate's station.
---@param station LuaEntity
---@return LuaTrain[]
local function bound(station)
  local trains = {}
  for _, train in pairs(station.get_train_stop_trains()) do
    if not train.manual_mode and train.has_path and train.path_end_stop == station then trains[#trains + 1] = train end
  end
  return trains
end

local TURNS = {defines.rail_connection_direction.straight, defines.rail_connection_direction.left,
  defines.rail_connection_direction.right}

local BEHIND = {[defines.rail_direction.front] = defines.rail_direction.back,
  [defines.rail_direction.back] = defines.rail_direction.front}

-- Whether `train` has reserved the way up to and including `entry`: every signal on its own path to there
-- is reserved. A train beside it, in another lane, has a closed signal ahead. A signal can only be
-- reserved by a train that has no other one before it, so this cannot be mistaken.
---@param train LuaTrain
---@param entry LuaEntity
---@return boolean
local function has_reserved(train, entry)
  local path = train.path
  if not path then return false end
  local rails, size, i = path.rails, path.size, path.current
  local at = (path.is_front and train.front_end or train.back_end).make_copy()
  while i <= size and rails[i] ~= at.rail do i = i + 1 end
  -- A signal belongs to the rail before it or to the one after it, depending on which of the two places
  -- beside the joint it stands at. The one at the start of this segment is behind the train.
  local passed = at.rail.get_rail_segment_signal(BEHIND[at.direction], true)
  while i <= size do
    for _, signal in pairs({at.rail.get_rail_segment_signal(BEHIND[at.direction], true) or passed,
      at.rail.get_rail_segment_signal(at.direction, false) or passed}) do
      if signal == entry then return true end
      if signal ~= passed and signal.signal_state ~= defines.signal_state.reserved then return false end
    end
    i = i + 1
    local ahead = i <= size and rails[i]
    local moved = false
    for _, turn in ipairs(TURNS) do
      local try = at.make_copy()
      if ahead and try.move_forward(turn) and try.rail == ahead then
        at, moved = try, true
        break
      end
    end
    if not moved then return false end
  end
  return false
end

-- The train that has reserved the entry signal. The game does not tell which one has.
---@param station LuaEntity
---@param entry LuaEntity
---@return LuaTrain?
local function reserving(station, entry)
  local moving = {}
  for _, train in pairs(bound(station)) do
    if train.state == defines.train_state.on_the_path or train.state == defines.train_state.arrive_station then
      moving[#moving + 1] = train
    end
  end
  for i = 2, #moving do
    if has_reserved(moving[i], entry) then return moving[i] end
  end
  -- Most of the time, only one train is on the move.
  return moving[1]
end

-- Makes a train drop its reservation of the entry signal, which has to be closed by now. It then
-- brakes for the red signal, or for a chain signal before it, and stops there as usual.
-- Closing a signal does not stop a train that has reserved it, but replacing a rail behind it does.
-- This stops every train heading for the gate, wherever it is, so each gets its path and speed back.
-- Switching the train to manual and back would do too, but Cybersyn 2 then gives up its delivery.
---@param record StargateRecord
---@param station LuaEntity
local function turn_away(record, station)
  local trains, speeds = bound(station), {}
  for i, train in pairs(trains) do speeds[i] = train.speed end
  if not Station.replace_rail(record) then return end
  for i, train in pairs(trains) do
    if train.valid then
      -- Also those that stand at a signal, or players get a "no path" alert one tick later.
      train.recalculate_path(true)
      train.speed = speeds[i]
    end
  end
end

-- Whether the entry signal may be green, as far as the travel energy cost goes. It stays green until a
-- train that the gate cannot pay for reserves it. The signal then closes, and at the next check, once
-- the circuit network has closed it, the train is turned away. It opens again when there is enough
-- energy for that train. If another one goes first, it is checked in the same way.
---@param record StargateRecord
---@param target StargateRecord
---@return boolean
local function funded(record, target)
  local station, entry = record.station, record.entry_signal
  if not TravelCost.enabled() or not (station and station.valid and entry and entry.valid) then
    record.refused, record.cleared, record.approved = nil, nil, nil
    return true
  end
  local reserved = entry.signal_state == defines.signal_state.reserved
  local refused = record.refused
  if refused then
    local train = refused.train
    if not refused.turned then
      refused.turned = true
      if reserved then turn_away(record, station) end
      return false
    end
    if game.tick % RECOUNT_TICKS < Gate.TRANSFER_TICKS then
      if not train.valid or train.manual_mode or train.path_end_stop ~= station then
        record.refused = nil
        return true
      end
      refused.cost = TravelCost.at_rate(TravelCost.current_rate(record, target), train.carriages)
    end
    if not Gate.affords(record, refused.cost) then return false end
    record.refused = nil
    return true
  end
  if not reserved then
    record.cleared = nil
  elseif not record.cleared then
    -- Checked once, as soon as it reserves the signal, while it still has room to brake.
    local train = reserving(station, entry)
    local rate = TravelCost.current_rate(record, target)
    local cost = train and TravelCost.at_rate(rate, train.carriages) or 0
    if train and not Gate.affords(record, cost) then
      record.refused = {train = train, cost = cost}
      return false
    end
    record.cleared = cost
    record.approved = train and {train = train.id, to = target.unit_number, rate = rate} or nil
  end
  return true
end

-- The rate for a train that starts to cross, fixed for all of its carriages. With mods that move planets
-- the distance can change at any time, and a rise must not cost the train a wagon. There are two moments:
--   1. The train reserves the entry signal: funded() checks that the store covers the whole train. This is
--      the last point where it can be turned away. Trains reserve a signal about when they reach their
--      braking distance, so soon after it they cannot stop before the gate.
--   2. Its front crosses the gate's edge, a second or more later: the crossing starts, at the rate of this
--      moment.
-- If the rate has risen in between and the store cannot cover the new one, the train pays the rate of the
-- first moment, which the store did cover. This is rare: planets hardly move in that time, and the gate goes
-- on charging. It takes a distance that jumps, or a weak power grid (reported with a jump of 20%).
-- Only the rate is protected. Energy lost to a power cut or another traveler can still cut the train.
-- `cleared` is gone by the second moment, as the train has passed the signal, hence `approved`.
---@param record StargateRecord
---@param target StargateRecord
---@param train LuaTrain
---@param manual boolean?
---@return number
local function crossing_rate(record, target, train, manual)
  local rate, approved = TravelCost.current_rate(record, target), record.approved
  if not approved or approved.train ~= train.id then return rate end
  record.approved = nil
  if not manual and approved.to == target.unit_number and approved.rate < rate
    and not Gate.affords(record, TravelCost.at_rate(rate, train.carriages)) then
    return approved.rate
  end
  return rate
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
  local transfer = {
    from = record.unit_number, to = target.unit_number, car = car,
    delay = LIMBO_TICKS, queue = {}, next_out = 1, sent = 0,
    trackless = not layout(target) or nil, force = car.force_index, exit_name = target.name
  }
  local needed = carriages(train, chain)
  -- Parking reserves capacity before the schedule is captured below.
  ---@cast transfer GateTrain
  if not Parking.reserve(transfer, needed) then
    record.slots_needed = needed
    return false
  end
  record.slots_needed = nil
  local schedule = train.get_schedule()
  -- A held train came in automatic; one handed on from another transfer (`chain`) is driven by the
  -- script, and came in as that transfer's train did.
  local held = held_trains()
  local saved = {manual = chain and chain.saved.manual or not chain and train.manual_mode and not held[train.id]}
  held[train.id] = nil
  if chain then transfer.old_id = chain.old_id else transfer.old_id = train.id end
  transfer.rate = crossing_rate(record, target, train, saved.manual)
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
  Gate.hold(target)
  transfer.holding = true
  if chain then chain.forward = transfer end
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
    held = {train = train, gate = record.unit_number}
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
-- Returns whether this gate takes it. If not, it jams: nothing waits in transit for a gate to open.
-- A pushed train may still need its schedule restored to identify the next stop.
---@param train LuaTrain
---@param record StargateRecord
---@param open boolean?
---@param transfer GateTrain
---@return boolean?
local function hand_over(train, record, open, transfer)
  if not open or transfer.saved.manual then return open end
  if not transfer.stop then
    restore_schedule(train, transfer.saved)
    local schedule = train.get_schedule()
    if (schedule.get_record_count() or 0) > 0 then
      transfer.stop = schedule.current
    end
  end
  local current = transfer.stop and train.get_schedule().get_record({schedule_index = transfer.stop})
  return current and record.station and current.station == record.station.backer_name
end

-- Returns true once this lane has taken a train or jammed a handover. Only the live link
-- determines the exit, even for a train with a temporary dispatcher stop.
---@param record StargateRecord
---@param target StargateRecord? The exit if the gate can send now.
---@param car LuaEntity
---@param train LuaTrain
---@param departing table<integer,boolean>
---@param arriving table<integer,GateTrain>?
---@return boolean
local function admit(record, target, car, train, departing, arriving)
  local id = train.id
  if departing[id] or car.bounding_box.left_top.y > record.depart_edge_y then return false end
  local chain = arriving and arriving[id]
  if chain and arriving then
    -- The same single track carries arrivals and departures. Only another gate may take
    -- this train before its tail has cleared the ring.
    if chain.to == record.unit_number then return false end
    if not hand_over(train, record, target ~= nil, chain) then
      chain.jammed = true
      return false
    end
    -- Removing the tug can replace the train, even if parking then fails.
    drop_tug(chain)
    train = car.train
    ---@cast train -nil
    arriving[id] = nil
    arriving[train.id] = chain
  else
    if train.speed * in_sign(train, record) < -0.01 then return false end
    local held = held_trains()[id]
    if not train.manual_mode or held then
      if not held and not bound_for(train, record) then return false end
    elseif guarded(car, record) then
      -- Automatic trains can turn back immediately. Only manual ones need the time guard.
      return false
    end
  end
  if target and start(record, target, train, car, chain) then
    departing[train.id] = true
    return true
  end
  if chain then
    chain.jammed = true
    return true
  end
  if not train.manual_mode or held_trains()[id] then hold(train, record) end
  return false
end

-- Sends any train that has reached the edge of an open station gate. If the partner has no tracks, the
-- signal stays red. A train driven by hand, or already past the signal, still goes in and is wrecked there.
function Railway.check()
  if not storage.rail_receiving then Railway.init_storage() end
  if next(held_trains()) then
    release_held()
  end
  local stations = Station.gates()
  if not next(stations) then
    return
  end
  local occupied, departing, arriving = index_transfers()
  for id, record in pairs(stations) do
    local spec = layout(record)
    local rail = spec and record.edge_rail
    if not spec then
      stations[id] = nil
    elseif not rail then
      if record.entity.valid then
        Station.build(record)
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
      local ready, green = false, false
      if record.open and not incoming then
        local target = Gate.partner(record)
        if target and target.entity.valid and not receiving(target) then
          -- Also closed while limbo has no parking slot for the train it last had to turn away.
          ready = Station.exit_clear(target) and Parking.free() >= (record.slots_needed or 1)
          green = ready and layout(target) ~= nil and funded(record, target)
        end
      end
      Station.interlock(record, green, ready or (occupied and occupied[id]) == true)
      if rail.valid and rail.trains_in_block > 0 and record.entity.valid then
        local target = Gate.partner(record)
        -- A receiving veil blocks even reserved automatic trains and handovers from another gate.
        local linked = not incoming and not record.receiving and target ~= nil and not receiving(target)
        local filter = record.depart_filter or Station.departure_filter(record, spec.depart)
        local exit = linked and Gate.is_open(record) and target or nil
        local surface = record.surface or record.entity.surface
        departing = departing or {}
        for _, car in pairs(surface.find_entities_filtered(filter)) do
          local train = car.name ~= TUG and car.train
          if train and admit(record, exit, car, train, departing, arriving) then break end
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
  local entry = {car = clone, slot = slot, due = game.tick + delay, speed = transfer.speed or SPEED, first = first,
    shielded = Transfer.shield(clone)}
  local receiver = Gate.get(transfer.to)
  -- advance checks the receiver before either side of this train steps.
  ---@cast receiver -nil
  entry.switch = game.tick + Gate.CUT_TICKS
  Gate.enter(record, receiver)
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

-- How many ticks the arrived part must stand still, with the next carriage due, before that carriage
-- is smashed: a train pushed each tick moves on the next one unless something stops it.
local STUCK_TICKS = 3

-- A carriage cannot be cloned onto a character, vehicle, or unit standing behind the ring, so it runs
-- them over first. As for a traveller at a blocked exit (transfer.lua, crush), each side hits with its own
-- health. The carriage is still in limbo, where it must not die, so its own damage is worked out here.
-- Returns whether the way is clear.
---@param car LuaEntity
---@param surface LuaSurface
---@param position MapPosition.struct
---@return boolean
local function run_over(car, surface, position)
  local prototype = car.prototype
  local box = prototype.collision_box
  local resistance = prototype.resistances and prototype.resistances.impact or {decrease = 0, percent = 0}
  local health = car.health
  ---@cast health -nil
  for _, other in pairs(Transfer.in_the_way(car, surface, {{position.x + box.left_top.x, position.y + box.left_top.y},
      {position.x + box.right_bottom.x, position.y + box.right_bottom.y}})) do
    -- room() waits for other trains.
    while other.valid and not other.train do
      if health <= 0 or not other.destructible then return false end
      local answer = other.health
      ---@cast answer -nil
      other.damage(health, car.force, "impact", nil, car)
      -- At least 1, so that every fight ends.
      health = health - math.max(1, (answer - resistance.decrease) * (1 - resistance.percent))
    end
  end
  if health <= 0 then return false end
  car.health = health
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
  if target.railway == "single" and target.train_block then Station.sync_train_block(target, true) end
  if obstructed then position.y = position.y - (ARRIVAL_END - RAIL_END) end
  if not run_over(car, target.entity.surface, position) then
    -- Lost to something sturdier: wrecked now, instead of trying again.
    transfer.failed_out = STUCK_TICKS
    return false
  end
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
  if entry.shielded then clone.destructible = true end
  if entry.first and Railway.hooks.released then Railway.hooks.released(car, clone) end
  Parking.release(entry)
  car.destroy()
  Riders.release(entry, clone)
  storage.rail_guard[clone.unit_number] = {tick = game.tick + GUARD_TICKS, gate = transfer.to}
  transfer.last = clone
  transfer.out_speed = entry.speed
  return true
end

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

-- The explosion and the remnants of a carriage called `name`. On a gate's floor, they need a copy of the
-- remnants that is drawn above it (data-final-fixes.lua).
---@param surface LuaSurface
---@param name string
---@param position MapPosition
---@param on_gate boolean?
---@param direction defines.direction?
local function remains(surface, name, position, on_gate, direction)
  local explosion = name .. "-explosion"
  surface.create_entity({name = prototypes.entity[explosion] and explosion or "big-explosion", position = position})
  local prefix = on_gate and "bte-stargate-" or ""
  local remnants = prefix .. name .. "-remnants"
  if not prototypes.entity[remnants] then remnants = prefix .. "cargo-wagon-remnants" end
  surface.create_entity({name = remnants, position = position, direction = direction or defines.direction.south})
end

-- Use the same explosion and remnants for a local collision and a remote crash landing.
---@param surface LuaSurface
---@param car LuaEntity
---@param position MapPosition
---@param on_gate boolean?
---@param direction defines.direction?
local function debris(surface, car, position, on_gate, direction)
  remains(surface, car.name, position, on_gate, direction)
  car.destroy({raise_destroy = true})
end

-- A fire on a wreck. Flames and lights expire on their own and cannot hurt riders or start a forest fire.
---@param surface LuaSurface
---@param position MapPosition
---@param ticks integer
local function flame(surface, position, ticks)
  rendering.draw_animation({animation = "bte-stargate-wreck-flame", surface = surface, target = position,
    render_layer = "explosion", animation_offset = math.random(0, 89), time_to_live = ticks})
  rendering.draw_light({sprite = "utility/light_medium", surface = surface, target = position, scale = 2,
    color = {1, 0.4, 0.08}, intensity = 0.8, time_to_live = ticks})
end

-- The carriage called `name` that a failing gate cut through blows up and burns, at both gates.
---@param surface LuaSurface
---@param name string
---@param position MapPosition.struct
local function blow_up(surface, name, position)
  remains(surface, name, position, true)
  surface.create_entity({name = "massive-explosion", position = position})
  for _, offset in ipairs({{-0.6, -2}, {0.5, 0}, {-0.3, 2}}) do
    local at = {x = position.x + offset[1], y = position.y + offset[2]}
    surface.create_entity({name = "big-explosion", position = at})
    flame(surface, at, math.random(600, 900))
  end
end

-- The force that owns the train, for messages.
---@param transfer GateTrain
---@return LuaForce?
local function owner(transfer)
  return transfer.force and game.forces[transfer.force] or nil
end

-- Tells the train's force and the gate's what became of a train, once per train.
---@param transfer GateTrain
---@param target StargateRecord
---@param key string
local function report(transfer, target, key)
  if transfer.reported then return end
  transfer.reported = true
  Notices.send({target.entity.force, owner(transfer)}, key, Notices.gate(target.name),
    Notices.place(target.entity.surface, center(target)))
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
    local c, arrive = center(target), arrive_dx(target)
    local x = c.x + (arrive == 0 and 2 or arrive / 2)
    local spot = surface.find_non_colliding_position("character", {x, c.y + EDGE - 1}, 4, 0.25) or {x, c.y + EDGE - 1}
    if driver and driver.valid then driver.teleport(spot, surface) end
    if entry then Riders.land(entry, surface, spot) end
  end
  debris(surface, car, position, true)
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
    report(transfer, target, "train-blocked")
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
-- is the parked carriage's place in limbo, given up, and its waiting driver. Everything behind it crashes
-- as well (step_out()): the train ends here, and a later carriage would come out with nothing to couple to.
---@param transfer GateTrain
---@param target StargateRecord
---@param car LuaEntity
---@param entry GateCar?
local function crash(transfer, target, car, entry)
  crush(transfer, target)
  transfer.crashed = true
  local last = transfer.last
  local position = spawn_position(target, car.name)
  if last and last.valid then
    -- The part ahead may have driven on since.
    position.y = math.min(last.bounding_box.left_top.y - 1, position.y + 2 * half_length(car.name))
  end
  if entry then
    Parking.release(entry)
  end
  wreck(target, car, position, entry)
  report(transfer, target, "train-blocked")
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
local function head_for_stop(transfer, train)
  if transfer.saved.removed then
    -- A coupled locomotive brings the schedule it was cloned with, which still has the temporary
    -- stop restore_schedule took out, so the stop's index would point at the old gate (an LTN test:
    -- a double-headed train stood with no path behind the gate it came out of).
    restore_schedule(train, transfer.saved)
  end
  train.get_schedule().go_to_station(transfer.stop)
end

---@param transfer GateTrain
---@param train LuaTrain
local function drive_itself(transfer, train)
  local current = train.speed
  head_for_stop(transfer, train)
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

-- How far the rear of a cut train's front half still is from where it stops.
---@param transfer GateTrain
---@param target StargateRecord
---@return number
local function cut_distance(transfer, target)
  local stop = transfer.pushing and CUT_STOP_PUSHED or CUT_STOP
  return center(target).y + stop - transfer.last.bounding_box.left_top.y
end

-- Its speed on the way there: steady at first, then braking evenly.
---@param transfer GateTrain
---@param target StargateRecord
---@param speed number
---@return number
local function cut_speed(transfer, target, speed)
  speed = math.max(speed, CUT_SPEED)
  local left = math.max(0, cut_distance(transfer, target))
  return math.min(left, speed * math.min(1, math.sqrt(left / math.max(BRAKE_MIN, BRAKE_PER_SPEED * speed))))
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
  -- Still coupling carriages, or braking a half that was cut off: its speed is not its own.
  local braking = transfer.cut and not entry
  local feeding = entry or transfer.car or braking
  if braking then speed = cut_speed(transfer, target, speed) end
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

-- Keeps the gates from taking in a half of a cut train while it stands (guarded()).
---@param train LuaTrain
---@param gate integer?
local function guard_half(train, gate)
  for _, car in pairs(train.carriages) do
    storage.rail_guard[car.unit_number] = {tick = game.tick, gate = gate, cut = true}
  end
end

-- Whether the carriage `unit_number` of a cut train still stands where it stopped.
---@param unit_number integer
---@return boolean
local function still_cut(unit_number)
  local car = game.get_entity_by_unit_number(unit_number)
  local train = car and car.valid and car.train
  return train and train.manual_mode and train.speed == 0 or false
end

local function prune_guards()
  local guards = storage.rail_guard
  if not guards then
    return
  end
  local tick = game.tick
  for unit_number, guard in pairs(guards) do
    if type(guard) ~= "table" or guard.tick <= tick and not (guard.cut and still_cut(unit_number)) then
      guards[unit_number] = nil
    end
  end
end

-- Tells players that a train was cut, and where its halves stand. `front` is a map link to the half that
-- came out, if any did.
---@param transfer GateTrain
---@param front string?
local function report_cut(transfer, front)
  local cut = transfer.cut
  if not cut then return end
  transfer.cut = nil
  local target = Gate.get(transfer.to)
  local forces = {owner(transfer), game.forces[cut.force]}
  if target and target.entity.valid then forces[#forces + 1] = target.entity.force end
  local gate = Notices.gate(cut.gate)
  if cut.whole then
    Notices.send(forces, "train-stopped", gate, cut.rear)
  elseif front and cut.rear then
    Notices.send(forces, "train-cut", gate, front, cut.rear)
  elseif front or cut.rear then
    Notices.send(forces, "train-cut-end", gate, front or cut.rear)
  else
    Notices.send(forces, "train-cut-lost", gate, cut.lost)
  end
end

---@param car LuaEntity
---@return string
local function place_of(car)
  return Notices.place(car.surface, car.position)
end

---@param transfer GateTrain
local function finish_arrived(transfer)
  local last = transfer.last
  drop_tug(transfer)
  if not (last and last.valid and last.train) then
    report_cut(transfer)
    return
  end
  local train = last.train
  ---@cast train -nil
  for _, car in pairs(train.carriages) do
    storage.rail_guard[car.unit_number] = {tick = game.tick + GUARD_TICKS, gate = transfer.to}
  end
  if in_transfer(train) then
    -- Handed on to the next gate, whose transfer gives it its schedule back, or stops it if it was cut.
    if transfer.cut and transfer.forward then transfer.forward.cut, transfer.cut = transfer.cut, nil end
    return
  end
  if transfer.halted then
    -- end_departure() of the next gate gave it its schedule back. Carriages may have coupled since.
    train.manual_mode = true
    train.speed = 0
    guard_half(train, transfer.to)
    report_cut(transfer, place_of(last))
    return
  end
  if transfer.cut then
    if transfer.stop then head_for_stop(transfer, train) else restore_schedule(train, transfer.saved) end
    -- Both calls above can switch it to automatic.
    train.manual_mode = true
    train.speed = 0
    guard_half(train, transfer.to)
    if Railway.hooks.cut then Railway.hooks.cut({train.id}, train) end
    report_cut(transfer, place_of(last))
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
  if transfer.holding then Gate.end_receive(transfer.to, transfer.sent == 0) end
  prune_guards()
  finish_arrived(transfer)
  local last, target = transfer.last, Gate.get(transfer.to)
  local train = last and last.valid and last.train
  -- One that is already going into another gate counts once it is through there.
  if train and target and not in_transfer(train) then
    Events.train(train, transfer.old_id, Gate.get(transfer.from), target)
  end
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

-- Running out of energy, for the upkeep or for a travel cost, is the only shutdown that interrupts an
-- admitted departure. A carriage that could not be paid for is lost. The engine may have moved one more
-- rear edge past the plane since step_in last ran. Park it first.
---@param record StargateRecord
function Gate.cut_train(record)
  local plane = center(record).y + RING_PLANE
  for _, transfer in pairs(storage.rail_transfers or {}) do
    if transfer.from == record.unit_number and transfer.car and transfer.car.valid then
      local front = transfer.led and transfer.car or leading(transfer.car.train, record)
      local id = transfer.car.train.id
      local lost, wrecked
      if front and front.valid and front.name ~= TUG then
        local box = front.bounding_box
        if box.left_top.y < plane then
          local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
            or front.get_connected_rolling_stock(defines.rail_direction.back)
          if transfer.unpaid or box.right_bottom.y > plane or not park(transfer, record, front) then
            -- Its driver dies with it.
            local driver = Riders.eject(front)
            lost = place_of(front)
            wrecked = front.name
            blow_up(front.surface, front.name, front.position)
            front.destroy({raise_destroy = true})
            if driver and driver.valid then Hazards.destroy(driver, record.entity) end
          end
          front = rest
        end
      end
      if front and front.valid and front.name == TUG then front = nil end
      end_departure(transfer, front)
      local rear
      if front and front.valid and front.train then
        front.train.manual_mode = true
        front.train.speed = 0
        rear = place_of(front)
        guard_half(front.train, record.unit_number)
        -- Its tail may still be coming out of another gate. It stands, so what has no room there is crushed.
        local upstream = arrival(front.train)
        if upstream then
          report_cut(upstream, rear)
          upstream.halted, upstream.jammed, upstream.saved.manual, upstream.stop = true, true, true, nil
        end
        if lost and transfer.sent == 0 and Railway.hooks.cut then Railway.hooks.cut({id, front.train.id}, front.train) end
      end
      if transfer.cut then report_cut(transfer, rear) end
      if lost or rear then
        transfer.cut = {gate = record.name, force = record.entity.force_index, rear = rear, lost = lost,
          whole = not lost and transfer.sent == 0 or nil, wrecked = wrecked,
          wreck_at = wrecked and game.tick + (transfer.delay or 0) or nil}
      end
    end
  end
end

-- Wrecks `car` at `pos` and leaves it burning.
---@param surface LuaSurface
---@param car LuaEntity
---@param pos MapPosition
local function burn(surface, car, pos)
  debris(surface, car, pos, false, COMPASS[math.random(0, 7) * 2])
  flame(surface, pos, math.random(300, 540))
end

-- How far beyond the gate's edge a derailed carriage may slide, in tiles, and that distance for each
-- tile a tick of its speed.
local SLIDE_MIN, SLIDE_PER_SPEED = 3, 9
-- How far to the side it may end up. Its driver lands beyond that.
local SLIDE_WIDTH = 5

-- Parked carriage `entry` comes out of a gate without tracks. The first lands straight ahead, the rest
-- pile up around it, further out the faster the train was. Each hits whoever stands where it lands.
---@param transfer GateTrain
---@param target StargateRecord
---@param entry GateCar
local function derail(transfer, target, entry)
  local surface, c, car = target.entity.surface, center(target), entry.car
  local pos = {x = c.x, y = c.y + EDGE + 2}
  if transfer.next_out > 1 then
    pos.x = pos.x + (math.random() * 2 - 1) * SLIDE_WIDTH
    pos.y = pos.y + math.random() * (SLIDE_MIN + SLIDE_PER_SPEED * entry.speed)
  end
  run_over(car, surface, pos)
  Parking.release(entry)
  burn(surface, car, pos)
  if entry.rider then
    local aside = {c.x + SLIDE_WIDTH + 4, c.y + EDGE + 2}
    Riders.land(entry, surface, surface.find_non_colliding_position("character", aside, 8, 0.25) or aside)
  end
  report(transfer, target, "train-derailed")
end

-- Scatter successive cars around the survivors, a golden angle apart so long trains fill the
-- clearing.
---@param surface LuaSurface
---@param point MapPosition
---@param car LuaEntity
---@param angle number
local function scatter(surface, point, car, angle)
  local radius = 5 + 9 * math.random()
  local pos = {x = point.x + radius * math.cos(angle), y = point.y + radius * math.sin(angle)}
  pos = surface.find_non_colliding_position("character", pos, 4, 0.5) or point
  burn(surface, car, pos)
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
  if surface and point and transfer.exit_name then
    Notices.send({owner(transfer)}, "train-lost", Notices.gate(transfer.exit_name),
      Notices.place(surface, {x = point.x or point[1], y = point.y or point[2]}))
  end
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
    splash(target, arrive_dx(target), entry.speed)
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
    -- Each carriage pays as it goes in, once even if parking it has to be tried again.
    if fits and transfer.paid ~= front.unit_number then
      transfer.paid = front.unit_number
      if not Gate.spend(record, TravelCost.at_rate(transfer.rate or TravelCost.per_tonne(record, target), {front})) then
        transfer.unpaid = true
        Gate.overdraw(record) -- cuts this train
        return
      end
    end
    -- Inspect the locomotive list only on the tick we attempt to remove this carriage.
    local puller = last_puller(transfer, record, train, front)
    local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
    if not rest or rest == front then
      rest = front.get_connected_rolling_stock(defines.rail_direction.back)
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
  if not entry or entry.due > tick + CAMERA_HORIZON then return end
  -- The queue is ordered by due tick. Nothing beyond the camera horizon can be due to flash.
  for i = head, transfer.sent do
    local pending = queue[i]
    if pending.due > tick + CAMERA_HORIZON then break end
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
  if transfer.trackless then
    derail(transfer, target, entry)
    Gate.leave(target, true)
    queue[head], transfer.next_out = nil, head + 1
    return
  end
  local fits = not transfer.crashed and room(transfer, target, entry.car.name)
  if not (fits or transfer.crashed or not handed and blocked(transfer)) then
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
  if not (target and (layout(target) or transfer.trackless)) then
    -- Silent removal by another script, before the periodic gate cleanup.
    end_departure(transfer, transfer.car)
    collapse(transfer)
    finish(index, transfer)
    return
  end
  local handed = handed_over(transfer)
  local source = transfer.car and Gate.get(transfer.from)
  if source and not source.link and Gate.exhausted(source) then Gate.cut_train(source) end
  if transfer.car then departure(transfer, target, handed, tick) end
  step_out(transfer, target, handed, tick)
  local pending = transfer.queue[transfer.next_out]
  if pending then continue_sound(transfer, "body_out", target, tick) end
  -- The last car must clear the ring even when the departure gate no longer exists.
  if not (transfer.car or pending) then
    local cut, last = transfer.cut, transfer.last
    local out = emerged(transfer, target)
    if out and cut and cut.wreck_at and tick >= cut.wreck_at then
      -- The last thing to come through. The gate closes with the explosion, not after the usual wait.
      cut.wreck_at = nil
      local c = center(target)
      blow_up(target.entity.surface, cut.wrecked, {x = c.x + arrive_dx(target), y = c.y + CUT_WRECK})
      if transfer.holding then Gate.end_receive(transfer.to, true) end
      transfer.holding = nil
    end
    local wreck_due = cut and cut.wreck_at
    local moving = cut and last and last.valid and cut_distance(transfer, target) > CUT_NEAR
    if (handed or out and not moving) and not wreck_due then return finish(index, transfer) end
    if not handed and blocked(transfer) then
      crush(transfer, target)
      if not wreck_due then return finish(index, transfer) end
    end
  end
  if not handed and transfer.last and not transfer.halted then move_out(transfer, target, pending, tick) end
end

function Railway.update()
  if not storage.rail_receiving then Railway.init_storage() end
  local tick = game.tick
  for index = #storage.rail_transfers, 1, -1 do
    advance(index, storage.rail_transfers[index], tick)
  end
end

-- What a gate's next train costs, for its window: the state of the train, and the joules it still needs.
---@param record StargateRecord
---@return 'waits'|'approaches'|'crosses'|nil,number
function Railway.travel_need(record)
  if not (record.railway and TravelCost.enabled()) then return nil, 0 end
  for _, transfer in pairs(storage.rail_transfers) do
    local target = Gate.get(transfer.to)
    if transfer.from == record.unit_number and target and transfer.car and transfer.car.valid and transfer.car.train then
      return "crosses", TravelCost.at_rate(transfer.rate or TravelCost.per_tonne(record, target), transfer.car.train.carriages)
    end
  end
  if record.refused then return "waits", record.refused.cost end
  if record.cleared then return "approaches", record.cleared end
  return nil, 0
end

---@return boolean
function Railway.active()
  return storage.rail_transfers and storage.rail_transfers[1] ~= nil
end

return Railway
