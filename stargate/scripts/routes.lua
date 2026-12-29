---@alias GateOrigin StargateRecord|LuaEntity|LuaTrain

---@class GateRouteLink
---@field id integer
---@field force integer
---@field from integer
---@field to integer
---@field name string
---@field gate StargateRecord
---@field partner StargateRecord

---@class GateGraph
---@field revision integer
---@field checked_tick integer?
---@field dirty boolean?
---@field links GateRouteLink[]
---@field by_force table<integer,table<integer,GateRouteLink[]>>
---@field networks table<integer,integer>
---@field networks_by_force table<integer,table<integer,integer>>
---@field signature string

-- The routes station gates make between surfaces, shared by the train dispatcher integrations
-- (scripts/ltn.lua, scripts/cybersyn.lua, and any future dispatcher module): which gates link which
-- surfaces, cached networks and routes, the cheapest driveable route with the fewest gate hops, and
-- the temporary schedule records that send a train through a route's gates.
local Routes = {}

-- Default wait condition for temporary gate stops: long enough that even a supersonic train reaching
-- the hidden stop between 3-tick checks stays bound to it until the railway takes it.
Routes.WAIT = {{type = "time", ticks = 600}}

-- Fallback re-check interval for external mods creating or destroying train-stops without raising
-- Factorio build/destroy events; normal gate and stop changes invalidate immediately.
local FALLBACK_CHECK_TICKS = 300
local MAX_CANDIDATES_PER_TIER = 64
local ARRIVE_DX = {single = 0, right = -2, left = 2}

function Routes.init_storage()
  storage.routes = storage.routes or {
    dirty = true,
    checked_tick = -FALLBACK_CHECK_TICKS,
    revision = 0,
    signature = nil,
    links = {},
    by_force = {},
    networks = {},
    networks_by_force = {}
  }
end

function Routes.invalidate()
  if storage.routes then
    storage.routes.dirty = true
  end
end

---@param rail LuaEntity
---@param compass defines.direction
---@return defines.rail_direction
local function forward_direction(rail, compass)
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    if rail.get_rail_end(way).location.direction == compass then
      return way
    end
  end
  return defines.rail_direction.front
end

-- The rail and southbound direction out of an arrival gate's exit lane. Cached on the gate record by
-- Station.build; resolved lazily for gates from older saves.
---@param record StargateRecord
---@return LuaEntity?,defines.rail_direction?
local function arrival_start(record)
  local rail = record.arrive_rail
  if rail and rail.valid then
    return rail, record.arrive_direction
  end
  local dx = ARRIVE_DX[record.railway]
  if not (dx and record.entity and record.entity.valid) then
    return nil, nil
  end
  local pos = record.entity.position
  rail = record.entity.surface.find_entity("bte-stargate-rail", {pos.x + 1 + dx, pos.y + 5})
  if not rail then
    return nil, nil
  end
  local dir = forward_direction(rail, defines.direction.south)
  record.arrive_rail, record.arrive_direction = rail, dir
  return rail, dir
end

-- Scans station gates for valid cross-surface links of the same force whose station name is unique on
-- their surface (trains are sent to gates by station name and could otherwise take the other stop).
---@return GateRouteLink[]
local function build_links()
  local result = {}
  local gates = storage.gates or {}
  local candidates = storage.station_gates or gates
  -- Pick a deterministic return link for the dispatcher graph only. A one-way
  -- caller never offers a return trip. All trains use the open link at entry.
  local returns = {}
  for id, caller in pairs(candidates) do
    local hub = caller.duplex and caller.partner and gates[caller.partner]
    if hub and not hub.partner and hub.railway and caller.railway and caller.station and caller.station.valid
        and caller.entity.valid and hub.entity.valid and caller.entity.force_index == hub.entity.force_index
        and caller.entity.surface_index ~= hub.entity.surface_index then
      local best = returns[caller.partner]
      if not best or caller.id < gates[best].id then returns[caller.partner] = id end
    end
  end
  for id, record in pairs(candidates) do
    local partner = gates[record.partner or returns[id]]
    local station = record.railway and record.station
    local other = partner and partner.railway and partner.station
    if station and station.valid and other and other.valid and record.entity.valid and partner.entity.valid
      and station.surface_index ~= other.surface_index and record.entity.force_index == partner.entity.force_index then
      local name = station.backer_name
      local same = game.train_manager.get_train_stops({
        surface = station.surface,
        station_name = name,
        force = record.entity.force
      })
      if #same == 1 then
        result[#result + 1] = {
          id = id,
          force = record.entity.force_index,
          from = station.surface_index,
          to = other.surface_index,
          name = name,
          gate = record,
          partner = partner
        }
      end
    end
  end
  table.sort(result, function(a, b) return a.id < b.id end)
  return result
end

---@param list GateRouteLink[]
---@return string
function Routes.signature(list)
  local parts = {}
  for i = 1, #list do
    local link = list[i]
    -- The buildings, not only the gates: LTN keeps its connections by entity.
    parts[i] = link.gate.entity.unit_number .. ">" .. link.partner.entity.unit_number .. "@" .. link.force .. ":" .. link.from .. ":" .. link.name
  end
  return table.concat(parts, "|")
end

-- Strongly connected surface components of size >= 2: maps each surface index to the smallest
-- surface index in its component (deliveries must be able to travel both out and back).
---@param list GateRouteLink[]
---@return table<integer,integer>
function Routes.networks(list)
  local out, nodes = {}, {}
  for i = 1, #list do
    local link = list[i]
    if not nodes[link.from] then nodes[link.from] = true end
    if not nodes[link.to] then nodes[link.to] = true end
    local bucket = out[link.from]
    if not bucket then
      bucket = {}
      out[link.from] = bucket
    end
    bucket[#bucket + 1] = link.to
  end
  local index, indices, lowlink, stack, on_stack = 0, {}, {}, {}, {}
  local result = {}
  ---@param v integer
  local function strongconnect(v)
    index = index + 1
    indices[v], lowlink[v] = index, index
    stack[#stack + 1] = v
    on_stack[v] = true
    for _, w in ipairs(out[v] or {}) do
      if not indices[w] then
        strongconnect(w)
        if lowlink[w] < lowlink[v] then
          lowlink[v] = lowlink[w]
        end
      elseif on_stack[w] and indices[w] < lowlink[v] then
        lowlink[v] = indices[w]
      end
    end
    if lowlink[v] == indices[v] then
      local comp, root = {}, v
      repeat
        local w = stack[#stack]
        stack[#stack] = nil
        on_stack[w] = false
        comp[#comp + 1] = w
        if w < root then
          root = w
        end
      until w == v
      if #comp >= 2 then
        for i = 1, #comp do
          result[comp[i]] = root
        end
      end
    end
  end
  for v in pairs(nodes) do
    if not indices[v] then
      strongconnect(v)
    end
  end
  return result
end

-- Returns the cached routing graph, recomputing links and networks only when invalidated or after
-- FALLBACK_CHECK_TICKS. `revision` advances only when the link signature actually changes.
---@param force_refresh boolean?
---@return GateGraph
function Routes.get(force_refresh)
  Routes.init_storage()
  local data = storage.routes
  ---@cast data GateGraph
  local now = game and game.tick or 0
  if not force_refresh and not data.dirty and (now - (data.checked_tick or 0)) < FALLBACK_CHECK_TICKS then
    return data
  end
  data.dirty = false
  data.checked_tick = now
  local list = build_links()
  local key = Routes.signature(list)
  if key == data.signature and not force_refresh then
    return data
  end
  data.signature = key
  data.revision = (data.revision or 0) + 1
  data.links = list
  local by_force, force_lists = {}, {}
  for i = 1, #list do
    local link = list[i]
    local out = by_force[link.force]
    if not out then
      out = {}
      by_force[link.force] = out
      force_lists[link.force] = {}
    end
    local bucket = out[link.from]
    if not bucket then
      bucket = {}
      out[link.from] = bucket
    end
    bucket[#bucket + 1] = link
    local fl = force_lists[link.force]
    fl[#fl + 1] = link
  end
  data.by_force = by_force
  data.networks = Routes.networks(list)
  local networks_by_force = {}
  for force, fl in pairs(force_lists) do
    networks_by_force[force] = Routes.networks(fl)
  end
  data.networks_by_force = networks_by_force
  return data
end

---@return GateRouteLink[]
function Routes.links()
  return Routes.get().links
end

---@param source GateGraph|GateRouteLink[]
---@param force integer?
---@return table<integer,GateRouteLink[]>
local function adjacency_of(source, force)
  if source and source.by_force then
    if force then
      return source.by_force[force] or {}
    end
    local _, first = next(source.by_force)
    return first or {}
  end
  local list = source or Routes.links()
  local out = {}
  for i = 1, #list do
    local link = list[i]
    if not force or link.force == force then
      out[link.from] = out[link.from] or {}
      table.insert(out[link.from], link)
    end
  end
  return out
end

-- Shortest-hop routes from surface `from` to `to` (used by LTN surface connection sync).
---@param source GateGraph|GateRouteLink[]
---@param from integer
---@param to integer
---@param force integer?
---@return GateRouteLink[][]
function Routes.routes(source, from, to, force)
  if from == to then
    return {{}}
  end
  local out = adjacency_of(source, force)
  local depth, frontier = {[from] = 0}, {from}
  while #frontier > 0 and not depth[to] do
    local next_frontier = {}
    for _, surface in ipairs(frontier) do
      for _, link in ipairs(out[surface] or {}) do
        if not depth[link.to] then
          depth[link.to] = depth[surface] + 1
          next_frontier[#next_frontier + 1] = link.to
        end
      end
    end
    frontier = next_frontier
  end
  if not depth[to] then
    return {}
  end
  local found = {}
  ---@param surface integer
  ---@param path GateRouteLink[]
  local function walk(surface, path)
    if surface == to then
      found[#found + 1] = {table.unpack(path)}
      return
    end
    for _, link in ipairs(out[surface] or {}) do
      if depth[link.to] == depth[surface] + 1 and (depth[link.to] < depth[to] or link.to == to) then
        path[#path + 1] = link
        walk(link.to, path)
        path[#path] = nil
      end
    end
  end
  walk(from, {})
  return found
end

-- Cycle-free routes grouped by hop count (tiers[hops] = {route, ...}), bounded so dense graphs stay
-- fast while disconnected islands on a direct hop can fall back to longer multi-hop routes.
---@param out table<integer,GateRouteLink[]>
---@param from integer
---@param to integer
---@return GateRouteLink[][][]?,integer,integer,integer?
local function tiered_routes(out, from, to)
  local depth, frontier, surface_count = {[from] = 0}, {from}, 1
  while #frontier > 0 do
    local next_frontier = {}
    for _, surface in ipairs(frontier) do
      for _, link in ipairs(out[surface] or {}) do
        if not depth[link.to] then
          depth[link.to] = depth[surface] + 1
          surface_count = surface_count + 1
          next_frontier[#next_frontier + 1] = link.to
        end
      end
    end
    frontier = next_frontier
  end
  local min_hops = depth[to]
  if not min_hops then
    return nil, 0, 0
  end
  local max_hops = math.min(surface_count - 1, min_hops + 3)
  local tiers, seen, total = {}, {[from] = true}, 0
  ---@param surface integer
  ---@param path GateRouteLink[]
  ---@param hops integer
  local function dfs(surface, path, hops)
    if surface == to then
      local bucket = tiers[hops]
      if not bucket then
        bucket = {}
        tiers[hops] = bucket
      end
      if #bucket < MAX_CANDIDATES_PER_TIER then
        bucket[#bucket + 1] = {table.unpack(path)}
        total = total + 1
      end
      return
    end
    if hops >= max_hops then
      return
    end
    for _, link in ipairs(out[surface] or {}) do
      local next_surface = link.to
      if not seen[next_surface] then
        local bucket = tiers[hops + 1]
        if next_surface ~= to or not bucket or #bucket < MAX_CANDIDATES_PER_TIER then
          seen[next_surface] = true
          path[#path + 1] = link
          dfs(next_surface, path, hops + 1)
          path[#path] = nil
          seen[next_surface] = nil
        end
      end
    end
  end
  dfs(from, {}, 0)
  return tiers, min_hops, max_hops, total
end

---@param train LuaTrain?
---@return boolean
local function is_single_headed(train)
  if not (train and train.valid) then
    return false
  end
  local locos = train.locomotives
  return (#locos.front_movers > 0) ~= (#locos.back_movers > 0)
end

---@param from GateOrigin
---@param goals LuaEntity[]
---@param req_type string
---@param single_headed boolean
---@return LuaTrainManager.request_train_path_param?
local function make_request(from, goals, req_type, single_headed)
  local request = {type = req_type, goals = goals}
  local kind = from.object_name
  if kind == "LuaTrain" then
    if not from.valid then
      return nil
    end
    request.train = from
  elseif kind == "LuaEntity" then
    if not from.valid then
      return nil
    end
    local rail = from.connected_rail
    if not rail then
      return nil
    end
    if single_headed then
      request.starts = {{rail = rail, direction = forward_direction(rail, from.direction)}}
    else
      request.starts = {
        {rail = rail, direction = defines.rail_direction.front},
        {rail = rail, direction = defines.rail_direction.back}
      }
    end
  elseif from.entity then
    -- An arrival gate record: trains emerge southbound on its arrival lane, not from its station.
    ---@cast from StargateRecord
    local rail, dir = arrival_start(from)
    if not rail then
      return nil
    end
    request.starts = {{rail = rail, direction = dir}}
  else
    return nil
  end
  return request
end

---@param goal LuaEntity|LuaEntity[]|nil
---@return LuaEntity[]?
local function normalize_goals(goal)
  if not goal then
    return nil
  end
  if goal.object_name == "LuaEntity" then
    return goal.valid and {goal} or nil
  end
  local valid = {}
  for i = 1, #goal do
    if goal[i] and goal[i].valid then
      valid[#valid + 1] = goal[i]
    end
  end
  return #valid > 0 and valid or nil
end

-- Cheapest driveable route from `start` (a LuaTrain or train-stop) on `start_surface` to
-- `goal_surface`, heading for `goal` (nil, a train-stop, or an array of same-named train-stops).
-- Prefers fewest gate hops first, breaking ties by Factorio's rail pathfinder penalty (batched with
-- `all-goals-penalties` when several gates share a start), and falls back to +1 hop only when every
-- shorter-hop route is unreachable by rail (such as a gate on another Fulgora island).
---@param source GateGraph|GateRouteLink[]
---@param start GateOrigin
---@param start_surface integer
---@param goal_surface integer
---@param goal LuaEntity|LuaEntity[]|nil
---@param train LuaTrain?
---@param force integer?
---@return GateRouteLink[]?
function Routes.best(source, start, start_surface, goal_surface, goal, train, force)
  if start_surface == goal_surface then
    return {}
  end
  if not force then
    if train and train.valid and train.carriages[1] then
      force = train.carriages[1].force_index
    elseif start and start.object_name == "LuaTrain" and start.valid and start.carriages[1] then
      force = start.carriages[1].force_index
    elseif start and start.object_name == "LuaEntity" and start.valid then
      force = start.force_index
    end
  end
  local out = adjacency_of(source, force)
  local tiers, min_hops, max_hops, total = tiered_routes(out, start_surface, goal_surface)
  if not tiers or total == 0 then
    return nil
  end
  -- Single route between the two surfaces: skip pathfinding completely (0 C++ pathfinder calls).
  if total == 1 then
    return tiers[min_hops] and tiers[min_hops][1]
  end

  local single_headed = is_single_headed(train or (start and start.object_name == "LuaTrain" and start or nil))
  local final_goals = normalize_goals(goal)
  local step_cache, final_cache = {}, {}

  ---@param from GateOrigin
  ---@return string
  local function origin_key(from)
    local kind = from.object_name
    if kind == "LuaTrain" then
      return "t:" .. from.id
    elseif kind == "LuaEntity" then
      return "e:" .. from.unit_number
    end
    return "g:" .. (from.unit_number or from.entity.unit_number)
  end

  ---@param from GateOrigin
  ---@param target_goals LuaEntity[]
  ---@param cache_key string
  ---@return number?
  local function step_cost(from, target_goals, cache_key)
    local hit = step_cache[cache_key]
    if hit ~= nil then
      return hit or nil
    end
    local req = make_request(from, target_goals, "path", single_headed)
    if not req then
      step_cache[cache_key] = false
      return nil
    end
    local ok, res = pcall(game.train_manager.request_train_path, req)
    local val = (ok and res and res.found_path and res.penalty) or false
    step_cache[cache_key] = val
    return val or nil
  end

  -- Scores every route in one hop tier, memoizing shared stretches across candidate routes.
  for hops = min_hops, max_hops do
    local candidates = tiers[hops]
    if candidates and #candidates > 0 then
      local best, best_cost
      for _, route in ipairs(candidates) do
        ---@type number?, GateOrigin
        local cost_sum, from = 0, start
        for _, link in ipairs(route) do
          local station = link.gate.station
          local step = station and station.valid
            and step_cost(from, {station}, origin_key(from) .. ">" .. link.id)
          if not step then
            cost_sum = nil
            break
          end
          cost_sum = cost_sum + step
          from = link.partner
        end
        if cost_sum and final_goals then
          local okey = origin_key(from)
          local last_cost = final_cache[okey]
          if last_cost == nil then
            local req = make_request(from, final_goals, "path", single_headed)
            if req then
              local ok, res = pcall(game.train_manager.request_train_path, req)
              last_cost = (ok and res and res.found_path and res.penalty) or false
            else
              last_cost = false
            end
            final_cache[okey] = last_cost
          end
          cost_sum = last_cost and (cost_sum + last_cost) or nil
        end
        if cost_sum and (not best_cost or cost_sum < best_cost) then
          best, best_cost = route, cost_sum
        end
      end
      if best then
        return best
      end
    end
  end
  -- Every gate route is temporarily blocked by a broken rail: schedule the shortest-hop route so
  -- the train waits with Factorio's native "No path" alert and recovers once the rail is repaired.
  return tiers[min_hops] and tiers[min_hops][1]
end

-- Temporary schedule records for a route's departure gates, in order. `wait` may be a WaitCondition[]
-- table or a function(gate_name) -> WaitCondition[].
---@param route GateRouteLink[]
---@param wait WaitCondition[]|fun(name:string):WaitCondition[]|nil
---@return ScheduleRecord[]
function Routes.records(route, wait)
  local records = {}
  local is_fn = type(wait) == "function"
  for i = 1, #route do
    local name = route[i].name or route[i].gate.station.backer_name
    records[i] = {
      station = name,
      temporary = true,
      wait_conditions = is_fn and wait(name) or (wait or Routes.WAIT)
    }
  end
  return records
end

return Routes
