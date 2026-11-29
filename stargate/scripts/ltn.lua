-- Optional LTN (Logistic Train Network) support: paired station gates carry LTN deliveries between
-- surfaces, also through chains of gates. How it works and why: docs/logistic-trains.md.
local Routes = require("scripts.routes")

local Ltn = {}

local LTN = "logistic-train-network"
Ltn.active = script.active_mods["LogisticTrainNetwork"] ~= nil
-- Every LTN network: the gates only carry trains, the stations' own networks decide who serves whom.
local ALL_NETWORKS = -1

-- LTN's mark for temporary stops it cleans up on depot reset (`not_at_station` + `time` with `or`),
-- naming the gate itself so the first condition is false while standing at the gate and a fast train
-- reaching the hidden stop between 3-tick checks stays bound to it until taken.
local function wait_for(gate_name)
  return {
    {type = "not_at_station", station = gate_name},
    {type = "time", ticks = 600, compare_type = "or"}
  }
end

local function available()
  return Ltn.active and remote.interfaces[LTN] ~= nil
end

function Ltn.init_storage()
  storage.ltn = storage.ltn or {links = {}, homes = {}, moving = {}}
  storage.ltn.homes = storage.ltn.homes or {}
  storage.ltn.moving = storage.ltn.moving or {}
  storage.ltn.stops = nil
end

local function state()
  Ltn.init_storage()
  return storage.ltn
end

-- Syncs LTN's surface connections with the shared routing graph: one connection per reachable pair
-- of surfaces of the same force, skipped completely until `graph.revision` advances.
function Ltn.sync(graph, force_update)
  if not available() then
    return
  end
  local data = state()
  graph = graph or Routes.get(force_update == true)
  if graph.revision == data.revision and not force_update then
    return
  end
  data.revision = graph.revision
  local wanted = {}
  for force, adj in pairs(graph.by_force or {}) do
    local surfaces = {}
    for from_s, links in pairs(adj) do
      surfaces[from_s] = true
      for i = 1, #links do
        surfaces[links[i].to] = true
      end
    end
    for a in pairs(surfaces) do
      for b in pairs(surfaces) do
        if a < b then
          local forward = Routes.routes(graph, a, b, force)[1]
          local backward = forward and Routes.routes(graph, b, a, force)[1]
          if forward and backward and forward[1] then
            local first, last = forward[1].gate.entity, forward[#forward].partner.entity
            wanted[first.unit_number .. "|" .. last.unit_number] = {first, last}
          end
        end
      end
    end
  end
  for pair, entities in pairs(data.links) do
    if not wanted[pair] then
      if entities[1].valid and entities[2].valid then
        remote.call(LTN, "disconnect_surfaces", entities[1], entities[2])
      end
      data.links[pair] = nil
    end
  end
  for pair, entities in pairs(wanted) do
    if not data.links[pair] then
      remote.call(LTN, "connect_surfaces", entities[1], entities[2], ALL_NETWORKS)
      data.links[pair] = entities
    end
  end
end

-- Before a gate goes: LTN is told first while the entity is still valid.
function Ltn.gate_removed(id)
  if not available() then
    return
  end
  local data = state()
  for pair, entities in pairs(data.links) do
    local a, b = entities[1], entities[2]
    if (a.valid and a.unit_number == id) or (b.valid and b.unit_number == id) or not (a.valid and b.valid) then
      if a.valid and b.valid then
        remote.call(LTN, "disconnect_surfaces", a, b)
      end
      data.links[pair] = nil
    end
  end
  data.revision = nil
  Routes.invalidate()
end

-- Adds a route's departure gates as temporary stops at `index`, in the order the train meets them,
-- redirecting the train to the first gate when inserting at its active destination.
local function add_stops(schedule, index, route)
  local records = Routes.records(route, wait_for)
  for i = #records, 1, -1 do
    records[i].index = {schedule_index = index}
    schedule.add_record(records[i])
  end
  if #route > 0 and schedule.current == index + #route then
    schedule.go_to_station(index)
  end
end

-- All stops matching the train's home depot record on `surface_index` (fast-pathed when parked there).
local function depot_stops(train, schedule, surface_index, force)
  local first = schedule.get_record({schedule_index = 1})
  local name = first and first.station
  if not name then
    return nil, nil
  end
  if train.station and train.station.valid and train.station.surface_index == surface_index
      and train.station.backer_name == name then
    return name, {train.station}
  end
  local stops = game.train_manager.get_train_stops({
    surface = surface_index,
    station_name = name,
    force = force
  })
  return name, stops
end

local function ours(delivery)
  for _, connection in pairs(delivery.surface_connections or {}) do
    local e1, e2 = connection.entity1, connection.entity2
    if (e1 and e1.valid and e1.name == "bte-stargate") or (e2 and e2.valid and e2.name == "bte-stargate") then
      return true
    end
  end
  return false
end

-- Routes one new delivery: looks up provider and requester in O(1) by unit_number (no on_stops_updated
-- subscription needed), handles trains that already reached a same-surface provider before LTN raised
-- on_dispatcher_updated, and inserts each cross-surface leg's gates from the back forward.
local function route_delivery(delivery, graph)
  local train = delivery.train
  if not (train and train.valid and ours(delivery)) then
    return
  end
  local provider = delivery.from_id and game.get_entity_by_unit_number(delivery.from_id)
  local requester = delivery.to_id and game.get_entity_by_unit_number(delivery.to_id)
  if not (provider and provider.valid and requester and requester.valid) then
    return
  end
  local car = train.carriages[1]
  local here, force = car.surface_index, car.force
  local force_index = car.force_index
  if here == provider.surface_index and here == requester.surface_index then
    return
  end
  local p_index, _, p_type = remote.call(LTN, "get_next_logistic_stop", train)
  local r_index, r_type
  if p_type == "provider" then
    r_index, _, r_type = remote.call(LTN, "get_next_logistic_stop", train, p_index + 1)
  elseif p_type == "requester" then
    -- The train already reached (or departed) its same-surface provider during LTN's slow cycle.
    r_index, r_type, p_index = p_index, p_type, nil
  end
  if r_type ~= "requester" then
    return
  end
  local schedule = train.get_schedule()
  local depot_name, depots = depot_stops(train, schedule, here, force)
  if requester.surface_index ~= here and depots and #depots > 0 then
    state().homes[train.id] = {station = depot_name, surface = here, force = force_index}
    local route = Routes.best(graph, requester, requester.surface_index, here, depots, train, force_index)
    if route then
      add_stops(schedule, r_index + 1, route)
    end
  end
  if provider.surface_index ~= requester.surface_index then
    local leg_start = p_index and provider or train
    local leg_surface = p_index and provider.surface_index or here
    local route = Routes.best(graph, leg_start, leg_surface, requester.surface_index, requester, train, force_index)
    if route then
      add_stops(schedule, r_index, route)
    end
  end
  if p_index and here ~= provider.surface_index then
    local route = Routes.best(graph, train, here, provider.surface_index, provider, train, force_index)
    if route then
      add_stops(schedule, p_index, route)
    end
  end
end

function Ltn.on_dispatcher_updated(event)
  local new_deliveries = event.new_deliveries
  if not (new_deliveries and next(new_deliveries)) then
    return
  end
  local graph = Routes.get()
  local deliveries = event.deliveries
  for _, train_id in pairs(new_deliveries) do
    local delivery = deliveries[train_id]
    if delivery then
      route_delivery(delivery, graph)
    end
  end
end

-- When `ltn-dispatcher-requester-delivery-reset` is enabled, LTN resets the train's schedule as it
-- leaves the requester (stripping return gate stops before raising on_delivery_completed). Re-adds
-- the return route to the train's home depot surface whenever that stripped it.
function Ltn.on_delivery_completed(event)
  local data = storage.ltn
  local home = data and data.homes and data.homes[event.train_id]
  if not home then
    return
  end
  data.homes[event.train_id] = nil
  local train = event.train
  if not (train and train.valid and train.carriages[1]) then
    return
  end
  local here = train.carriages[1].surface_index
  if here == home.surface then
    return
  end
  local schedule = train.get_schedule()
  local count = schedule.get_record_count()
  if count > 1 then
    return
  end
  if count == 0 and home.station then
    schedule.add_record({
      station = home.station,
      wait_conditions = {{type = "inactivity", ticks = 300}}
    })
  end
  local force = train.carriages[1].force
  local depots = home.station and game.train_manager.get_train_stops({
    surface = home.surface,
    station_name = home.station,
    force = force
  }) or nil
  local route = Routes.best(Routes.get(), train, here, home.surface, depots, train, home.force)
  if route and #route > 0 then
    add_stops(schedule, 2, route)
    schedule.go_to_station(2)
  end
end

function Ltn.on_delivery_failed(event)
  local data = storage.ltn
  if data and data.homes and event.train_id then
    data.homes[event.train_id] = nil
  end
end

function Ltn.carriage_sent(candidates, clone, car, neighbours)
  if not available() then
    return false
  end
  local data = state()
  local train = clone.train
  local home
  for i = 1, #candidates do
    local id = candidates[i]
    if not home and data.homes[id] then
      home = data.homes[id]
      data.homes[id] = nil
    end
  end
  if not home and next(data.moving) then
    if car and data.moving[car.unit_number] then
      home = data.moving[car.unit_number]
      data.moving[car.unit_number] = nil
    elseif neighbours then
      for _, n in pairs(neighbours) do
        if n.valid and n.train then
          for _, member in pairs(n.train.carriages) do
            if data.moving[member.unit_number] then
              home = data.moving[member.unit_number]
              data.moving[member.unit_number] = nil
              break
            end
          end
        end
        if home then break end
      end
    end
  end
  local reassigned = false
  for i = 1, #candidates do
    if remote.call(LTN, "reassign_delivery", candidates[i], train) then
      reassigned = true
      break
    end
  end
  if home then
    data.moving[clone.unit_number] = home
  end
  return reassigned
end

function Ltn.arrived(train)
  if not (available() and train.valid) then
    return
  end
  local data = storage.ltn
  if data and next(data.moving) then
    for _, car in pairs(train.carriages) do
      local home = data.moving[car.unit_number]
      if home then
        data.moving[car.unit_number] = nil
        data.homes[train.id] = home
        break
      end
    end
  end
  if train.manual_mode then
    return
  end
  local index = remote.call(LTN, "get_or_create_next_temp_stop", train)
  if index then
    local schedule = train.get_schedule()
    if schedule.current > index then
      schedule.go_to_station(index)
    end
  end
end

function Ltn.check()
  local data = storage.ltn
  if not data then
    return
  end
  if next(data.homes) then
    for id in pairs(data.homes) do
      if not game.train_manager.get_train_by_id(id) then
        data.homes[id] = nil
      end
    end
  end
  if next(data.moving) then
    for unit in pairs(data.moving) do
      local car = game.get_entity_by_unit_number(unit)
      if not (car and car.valid) then
        data.moving[unit] = nil
      end
    end
  end
end

function Ltn.register()
  if not available() then
    return
  end
  script.on_event(remote.call(LTN, "on_dispatcher_updated"), Ltn.on_dispatcher_updated)
  script.on_event(remote.call(LTN, "on_delivery_completed"), Ltn.on_delivery_completed)
  script.on_event(remote.call(LTN, "on_delivery_failed"), Ltn.on_delivery_failed)
end

return Ltn
