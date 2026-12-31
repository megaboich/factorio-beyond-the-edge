-- Optional Cybersyn 2 support: paired station gates carry Cybersyn 2 deliveries between surfaces,
-- also through chains of gates, as a route plugin. How it works and why: docs/logistic-trains.md.
local Routes = require("scripts.routes")

local Cybersyn = {}

local CS2 = "cybersyn2"
local INTERFACE = "bte-stargate-cybersyn"
Cybersyn.active = script.active_mods[CS2] ~= nil

---@return boolean
local function available()
  return Cybersyn.active and remote.interfaces[CS2] ~= nil
end

function Cybersyn.init_storage()
  storage.cybersyn = storage.cybersyn or {}
  local data = storage.cybersyn
  data.networks = data.networks or {}
  data.networks_by_force = data.networks_by_force or {}
  data.topologies = data.topologies or {}
  data.our_topologies = data.our_topologies or {}
  data.trains = data.trains or {}
  data.moving = data.moving or {}
  data.failed = data.failed or {}
end

local function state()
  Cybersyn.init_storage()
  return storage.cybersyn
end

-- The Cybersyn 2 topology of the gate network `surface_index` (and `force_index`) is in, or nil.
---@param surface_index integer
---@param force_index integer
---@return integer?
local function topology(surface_index, force_index)
  local data = state()
  local by_force = force_index and data.networks_by_force[force_index]
  local root = by_force and by_force[surface_index] or (not force_index and data.networks[surface_index])
  if not root then
    return nil
  end
  local key = (force_index and force_index ~= 1) and (force_index .. ":" .. root) or root
  local id = data.topologies[key]
  if not id then
    local name = (force_index and force_index ~= 1)
      and ("bte-stargate-" .. force_index .. "-" .. root)
      or ("bte-stargate-" .. root)
    id = remote.call(CS2, "get_or_create_topology", name)
    if id then
      data.topologies[key] = id
      data.our_topologies[id] = true
    end
  end
  return id
end

-- Syncs Cybersyn 2's topologies with the shared routing graph when `graph.revision` advances.
---@param graph GateGraph
---@param force_update boolean?
function Cybersyn.sync(graph, force_update)
  if not available() then
    return
  end
  local data = state()
  graph = graph or Routes.get(force_update == true)
  if graph.revision == data.revision and not force_update then
    return
  end
  data.revision = graph.revision
  data.networks = graph.networks
  data.networks_by_force = graph.networks_by_force
  data.topologies = {}
  data.our_topologies = {}
  remote.call(CS2, "retopologize")
end

function Cybersyn.gate_removed()
  if storage.cybersyn then
    storage.cybersyn.revision = nil
  end
  Routes.invalidate()
end

---@param train LuaTrain
---@return LuaEntity?
local function stock_of(train)
  return train.front_stock or train.back_stock or train.carriages[1]
end

-- Gives `train` a new id by uncoupling and recoupling its first two carriages (leaving it manual so
-- the caller sets its new schedule before pathfinding once). Cybersyn 2 fails any delivery whose
-- known train turns manual, and the railway drives every train through a gate in manual mode.
---@param train LuaTrain
---@return LuaTrain
local function renew(train)
  local first, second = train.carriages[1], train.carriages[2]
  if not second then
    return train
  end
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    if first.get_connected_rolling_stock(way) == second then
      first.disconnect_rolling_stock(way)
      first.connect_rolling_stock(way)
      break
    end
  end
  return first.train
end

-- Takes a train over for a leg to another surface of its network: `stop` is where it goes on to
-- (nil when returning home to its depot on `target_surface`).
---@param delivery_id integer
---@param topology_id integer
---@param train LuaTrain
---@param stock LuaEntity
---@param target_surface integer|false|nil
---@param stop LuaEntity?
---@return boolean
local function route(delivery_id, topology_id, train, stock, target_surface, stop)
  local here = stock.surface_index
  local force_index = stock.force_index
  local data = state()
  local net = data.networks_by_force[force_index] or data.networks
  if not (target_surface and target_surface ~= here and net[here] and net[here] == net[target_surface]) then
    return false
  end
  -- Resolve the continuation stop name (and depot stops on `target_surface` for "complete") first,
  -- so Routes.best verifies reachability and track cost all the way to the train's depot.
  local schedule = train.get_schedule()
  local current_records = schedule.get_records() or {}
  local next_station = stop and stop.backer_name
  if not next_station then
    for _, record in pairs(current_records) do
      if record.station and not record.temporary then
        next_station = record.station
        break
      end
    end
  end
  ---@type LuaEntity|LuaEntity[]|nil
  local goals = stop
  if not goals and next_station then
    goals = game.train_manager.get_train_stops({
      surface = target_surface,
      station_name = next_station,
      force = stock.force
    })
  end
  local graph = Routes.get()
  local found = Routes.best(graph, train, here, target_surface, goals, train, force_index)
  if not found then
    -- No gate links remain (e.g. destroyed mid-tick before retopologize): returning false on our
    -- cross-surface topology would crash Cybersyn 2 on add_record. Renew the train so the stale
    -- volatile wrapper dies cleanly on the next check while the real train stays in its group.
    if topology_id and data.our_topologies[topology_id] then
      local group_name = train.group
      train.group = nil
      train = renew(train)
      train.group = group_name
      train.manual_mode = false
      data.failed[delivery_id] = true
      return true
    end
    return false
  end
  local records = Routes.records(found, Routes.WAIT)
  if next_station then
    records[#records + 1] = {station = next_station, temporary = true, wait_conditions = Routes.WAIT}
  end
  -- Out of its group so its schedule can change without Cybersyn 2's train monitor adopting split
  -- parts; keep permanent records and interrupts in case Factorio deletes the empty group.
  local kept = {}
  for _, record in pairs(current_records) do
    if not record.temporary then
      kept[#kept + 1] = record
    end
  end
  local group = {name = train.group, records = kept, interrupts = schedule.get_interrupts()}
  local speed = train.speed
  train.group = nil
  train = renew(train)
  local own = train.get_schedule()
  own.set_records(records)
  own.go_to_station(1)
  train.manual_mode = false
  -- Restores speed along the new path; ignored if the new path reverses the train's direction.
  pcall(function() train.speed = speed end)
  data.trains[train.id] = {delivery = delivery_id, group = group, hops = #found}
  return true
end

---@param delivery_id integer
---@param action string
---@param topology_id integer
---@param train LuaTrain
---@param stock LuaEntity
---@param home_surface integer
---@param stop LuaEntity?
---@return boolean
local function route_callback(delivery_id, action, topology_id, _, train, stock, home_surface, _, stop)
  if not (train and train.valid and stock and stock.valid) then
    return false
  end
  if action == "complete" then
    return route(delivery_id, topology_id, train, stock, home_surface, nil)
  end
  return route(
    delivery_id,
    topology_id,
    train,
    stock,
    stop and stop.valid and stop.surface_index,
    stop and stop.valid and stop or nil
  )
end

-- Keep the original group with the transfer too. The delivery follows just the leading carriage,
-- which can be several gates ahead or already destroyed when a gate cuts off the rear.
---@param record {group:{name:string,records:ScheduleRecord[],interrupts:ScheduleInterrupt[]}}
---@return boolean,GateSchedule
local function taken(record)
  local group = record.group
  return true, {manual = true, group = group.name, records = group.records, interrupts = group.interrupts, current = 1}
end

-- Follows a taken-over train into its clone at the partner gate, including chained transfers where a
-- long train enters the next gate before its tail has finished leaving the previous one (skipping
-- Cybersyn.arrived for the earlier hop).
---@param candidates integer[]
---@param clone LuaEntity
---@param car LuaEntity
---@param neighbours LuaEntity[]
---@return boolean,GateSchedule?
function Cybersyn.parked(candidates, clone, car, neighbours)
  local data = storage.cybersyn
  if not data then
    return false
  end
  for i = 1, #candidates do
    local id = candidates[i]
    local record = data.trains[id]
    if record then
      data.trains[id] = nil
      data.moving[clone.unit_number] = record
      return taken(record)
    end
  end
  if next(data.moving) then
    if car and data.moving[car.unit_number] then
      local record = data.moving[car.unit_number]
      data.moving[car.unit_number] = nil
      record.hops = math.max(1, record.hops - 1)
      data.moving[clone.unit_number] = record
      return taken(record)
    end
    if neighbours then
      for _, n in pairs(neighbours) do
        if n.valid and n.train then
          for _, member in pairs(n.train.carriages) do
            local record = data.moving[member.unit_number]
            if record then
              data.moving[member.unit_number] = nil
              record.hops = math.max(1, record.hops - 1)
              data.moving[clone.unit_number] = record
              return taken(record)
            end
          end
        end
      end
    end
  end
  return false
end

-- A parked carriage came out of limbo as `clone`: its tracking record follows it, still on the same
-- hop (parked counted that hop as the carriage went in).
---@param car LuaEntity
---@param clone LuaEntity
function Cybersyn.released(car, clone)
  local data = storage.cybersyn
  local record = data and data.moving[car.unit_number]
  if record then
    data.moving[car.unit_number] = nil
    data.moving[clone.unit_number] = record
  end
end

-- Puts a taken-over train back into its Cybersyn 2 group, with the schedule it had there.
---@param train LuaTrain
---@param group {name:string,records:ScheduleRecord[],interrupts:ScheduleInterrupt[]}
---@return LuaSchedule
local function rejoin(train, group)
  train.schedule = nil
  train.group = group.name
  local schedule = train.get_schedule()
  if schedule.get_record_count() == 0 then
    schedule.set_records(group.records)
    schedule.set_interrupts(group.interrupts)
  end
  return schedule
end

-- A gate that failed cut `train`, which had one of `ids` until then. It is back in its group, so Cybersyn 2
-- takes it up again once a player switches it to automatic. Its delivery fails.
---@param ids integer[]
---@param train LuaTrain
function Cybersyn.cut(ids, train)
  local data = storage.cybersyn
  if not (data and available()) then
    return
  end
  local record
  for _, id in pairs(ids) do
    record, data.trains[id] = record or data.trains[id], nil
  end
  for _, car in pairs(train.carriages) do
    record, data.moving[car.unit_number] = record or data.moving[car.unit_number], nil
  end
  if not record then
    return
  end
  rejoin(train, record.group)
  train.manual_mode = true
  remote.call(CS2, "route_plugin_handoff", record.delivery, nil)
  remote.call(CS2, "fail_delivery", record.delivery, "train cut by a gate that failed")
end

---@param train LuaTrain
function Cybersyn.arrived(train)
  local data = storage.cybersyn
  if not (data and next(data.moving) and train.valid) then
    return
  end
  for _, car in pairs(train.carriages) do
    local record = data.moving[car.unit_number]
    if record then
      data.moving[car.unit_number] = nil
      record.hops = record.hops - 1
      if record.hops > 0 then
        data.trains[train.id] = record
        return
      end
      local schedule = rejoin(train, record.group)
      if schedule.get_record_count() > 0 then
        schedule.go_to_station(1)
      end
      remote.call(CS2, "route_plugin_handoff", record.delivery, train)
      return
    end
  end
end

-- Periodic check (every 30 ticks): fails unroutable cross-surface deliveries and deliveries whose
-- taken-over train was destroyed, calling route_plugin_handoff first so Cybersyn 2 clears volatility
-- and destroys dead Cybersyn.Train objects instead of leaking them in storage.vehicles.
function Cybersyn.check()
  if not Cybersyn.active then
    return
  end
  local data = storage.cybersyn
  if not data or (not next(data.trains) and not next(data.moving) and not next(data.failed)) then
    return
  end
  if not available() then
    return
  end
  for delivery_id in pairs(data.failed) do
    data.failed[delivery_id] = nil
    remote.call(CS2, "route_plugin_handoff", delivery_id, nil)
    remote.call(CS2, "fail_delivery", delivery_id, "no reachable stargate route")
  end
  for id, record in pairs(data.trains) do
    if not game.train_manager.get_train_by_id(id) then
      data.trains[id] = nil
      remote.call(CS2, "route_plugin_handoff", record.delivery, nil)
      remote.call(CS2, "fail_delivery", record.delivery, "train destroyed in a gate's route")
    end
  end
  for unit, record in pairs(data.moving) do
    local car = game.get_entity_by_unit_number(unit)
    if not (car and car.valid) then
      data.moving[unit] = nil
      remote.call(CS2, "route_plugin_handoff", record.delivery, nil)
      remote.call(CS2, "fail_delivery", record.delivery, "train destroyed in a gate's route")
    end
  end
end

---@param stop LuaEntity?
---@return integer?
local function node_topology(_, stop)
  return stop and stop.valid and topology(stop.surface_index, stop.force_index) or nil
end

---@param train LuaTrain
---@return integer?
local function vehicle_topology(_, train)
  local stock = train and train.valid and stock_of(train)
  return stock and topology(stock.surface_index, stock.force_index) or nil
end

function Cybersyn.register()
  -- Cybersyn 2 reads callbacks through our remote interface rather than dynamic event IDs.
end

if Cybersyn.active then
  remote.add_interface(INTERFACE, {
    route_callback = route_callback,
    node_topology_callback = node_topology,
    vehicle_topology_callback = vehicle_topology
  })
end

return Cybersyn
