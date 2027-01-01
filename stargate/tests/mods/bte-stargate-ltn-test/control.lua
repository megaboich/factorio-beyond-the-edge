-- LTN deliveries through station gates, two cases at once on their own LTN networks (the test's
-- settings-updates.lua turns on LTN's advanced cross-surface delivery):
-- * multi-hop, network 1: depot and provider on the first of three surfaces linked by two gate
--   pairs, the requester on the third, so the train passes through the second (A to B1, then B2 to
--   C) and comes back the same way;
-- * advanced, network 2: depot and requester on one surface, the provider on another, so the train
--   leaves its depot through a gate (D to E) before it loads, and comes back to deliver.
-- Checks the surface connections registered with LTN, the gate stops added to each train's
-- schedule, that each delivery completes and its train is back at its depot, then that removing a
-- gate drops the connections that ran through it. All the while, the buildings of the gates are
-- replaced with copies and back.
local GATE = "bte-stargate"
local LTN = "logistic-train-network"
local TIMEOUT = 30000
-- Registers the LTN event handlers (below), from on_init and on_load.
local register

---@param message string
local function fail(message)
  error("STARGATE_LTN_TEST_FAIL: " .. message)
end

---@param label string
---@param actual unknown
---@param expected unknown
local function expect(label, actual, expected)
  if actual ~= expected then
    fail(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 100}, 8)
  s.force_generate_chunk_requests()
  return s
end

---@param s LuaSurface
---@param x number
---@param from number?
---@param to number?
local function straight(s, x, from, to)
  for y = from, to, 2 do
    s.create_entity({name = "straight-rail", position = {x, y}, direction = defines.direction.north, force = "player"})
  end
end

---@param s LuaSurface
---@param x number
---@param mode string?
---@param name string
---@return LuaEntity
local function gate(s, x, mode, name)
  local g = assert(s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true}))
  remote.call("bte-stargate-test", "set_duplex", g.unit_number, true)
  remote.call("bte-stargate-test", "set_station", g.unit_number, mode)
  remote.call("bte-stargate-test", "set_name", g.unit_number, name)
  return g
end

---@param a LuaEntity
---@param b LuaEntity
local function connect(a, b)
  assert(remote.call("bte-stargate-test", "pair", a.unit_number, b.unit_number))
  local ok, reason = remote.call("bte-stargate-test", "set_enabled", a.unit_number, true)
  assert(ok, "Gate activation failed: " .. serpent.line(reason))
end

---@param s LuaSurface
---@param x number
local function power(s, x)
  s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
  local source = s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"})
  source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
end

-- A U-turn from the track out of a single-track gate at x 0 (lane x 1) round to the east and north
-- into the next one's lane; returns that gate's x (as the runtime test's chain does). Used both ways.
---@param s LuaSurface
---@param from number?
---@return number
local function loop(s, from)
  from = from or 21
  straight(s, 1, 9, from)
  local rail = assert(s.find_entity("straight-rail", {1, from}))
  local tail
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = rail.get_rail_end(way)
    if e.location.direction == defines.direction.south then
      tail = e
    end
  end
  for _ = 1, 40 do
    local direction = tail.location.direction
    if direction == defines.direction.north then
      break
    end
    local best, turn
    for _, extension in pairs(tail.get_rail_extensions("rail")) do
      local t = (direction - extension.goal.direction) % 16
      if extension.goal.rail_layer == 0 and t > 0 and t < 8 and (not turn or t < turn) then
        best, turn = extension, t
      end
    end
    local built = assert(s.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"}))
    for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      local e = built.get_rail_end(way)
      local at = e.location.position
      if e.location.direction == best.goal.direction and math.abs(at.x - best.goal.position.x) < 0.01
        and math.abs(at.y - best.goal.position.y) < 0.01 then
        tail = e
      end
    end
  end
  local lane = tail.location.position.x
  straight(s, lane, 9, tail.location.position.y - 1)
  return lane - 1
end

-- A one-way right-hand loop for a `right`-mode gate at {gx, 0}: southbound out of its arrival lane
-- (gx - 1) to `from`, U-turn east to northbound at gx + 25, then an S-jog west from y 85 into its
-- departure lane (gx + 3). Returns the northbound lane x (gx + 25).
---@param s LuaSurface
---@param gx number
---@param from number?
---@return number
local function rhd_loop(s, gx, from)
  local arrive, depart = gx - 1, gx + 3
  straight(s, arrive, 9, from)
  local rail = assert(assert(s.find_entity("straight-rail", {arrive, from})))
  local tail
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = rail.get_rail_end(way)
    if e.location.direction == defines.direction.south then
      tail = e
    end
  end
  ---@param want fun(direction:defines.direction,goal:defines.direction):number?
  local function step_turn(want)
    local best, score
    for _, ext in pairs(tail.get_rail_extensions("rail")) do
      if ext.goal.rail_layer == 0 then
        local s_val = want(tail.location.direction, ext.goal.direction)
        if s_val and (not score or s_val < score) then
          best, score = ext, s_val
        end
      end
    end
    local built = assert(s.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"}))
    for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      local e = built.get_rail_end(way)
      local at = e.location.position
      if e.location.direction == best.goal.direction and math.abs(at.x - best.goal.position.x) < 0.01
        and math.abs(at.y - best.goal.position.y) < 0.01 then
        tail = e
      end
    end
  end
  for _ = 1, 40 do
    if tail.location.direction == defines.direction.north then
      break
    end
    step_turn(function(d, g)
      local t = (d - g) % 16
      return t > 0 and t < 8 and t or nil
    end)
  end
  local up = tail.location.position.x
  straight(s, up, 85, tail.location.position.y - 1)
  rail = assert(s.find_entity("straight-rail", {up, 85}))
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = rail.get_rail_end(way)
    if e.location.direction == defines.direction.north then
      tail = e
    end
  end
  while tail.location.direction ~= defines.direction.northnorthwest do
    step_turn(function(d, g)
      return (d - g) % 16 == 1 and 1 or nil
    end)
  end
  while tail.location.position.x > depart + 1.5 do
    step_turn(function(d, g)
      return d == g and 0 or nil
    end)
  end
  while tail.location.direction ~= defines.direction.north do
    step_turn(function(d, g)
      return (g - d) % 16 == 1 and 1 or nil
    end)
  end
  straight(s, depart, 9, tail.location.position.y - 1)
  return up
end

-- An LTN stop on `network` with a constant combinator on its input sending `signals`, on the side
-- away from the track at x 1.
---@param s LuaSurface
---@param position MapPosition
---@param direction defines.direction
---@param name string
---@param network integer?
---@param signals [string,string,integer][]
---@param lane number?
---@return LuaEntity
local function ltn_stop(s, position, direction, name, network, signals, lane)
  local stop = s.create_entity({name = "logistic-train-stop", position = position, direction = direction,
    force = "player", raise_built = true})
  assert(stop)
  stop.backer_name = name
  local input = s.find_entities_filtered({name = "logistic-train-stop-input", position = stop.position, radius = 3})[1]
  if not input then
    fail("LTN made no input for " .. name)
  end
  local combinator = s.create_entity({name = "constant-combinator", position = {input.position.x + (input.position.x < (lane or 1) and -2 or 2), input.position.y},
    force = "player"})
  assert(combinator)
  local behavior = combinator.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  local section = assert(behavior.get_section(1))
  -- This LTN's default network is none (0).
  signals[#signals + 1] = {"virtual", "ltn-network-id", network}
  for i, signal in ipairs(signals) do
    section.set_slot(i, {value = {type = signal[1], name = signal[2], quality = "normal"}, min = signal[3]})
  end
  combinator.get_wire_connector(defines.wire_connector_id.circuit_red, true).connect_to(
    input.get_wire_connector(defines.wire_connector_id.circuit_red, true), false)
  return stop
end

local south, north = defines.direction.south, defines.direction.north

-- Signals both ways across the track at `y`: LTN looks for a path from the depot to the provider only
-- beyond the train's own block.
---@param s LuaSurface
---@param y number?
---@param lane number?
local function signals(s, y, lane)
  lane = lane or 1
  s.create_entity({name = "rail-signal", position = {lane - 1.5, y}, direction = north, force = "player"})
  s.create_entity({name = "rail-signal", position = {lane + 1.5, y}, direction = south, force = "player"})
end

-- Locomotive, `wagons` cargo wagons (default 1), and (unless `single_headed`) a rear locomotive,
-- heading south (or north with `northwards`) for `depot` on track `lane`.
---@param s LuaSurface
---@param depot string?
---@param lane number?
---@param y number?
---@param northwards boolean?
---@param wagons integer?
---@param single_headed boolean?
---@return LuaEntity
local function train(s, depot, lane, y, northwards, wagons, single_headed)
  lane, y, wagons = lane or 1, y or 290, wagons or 1
  ---@type defines.direction, defines.direction, number
  local ahead, behind, step = south, north, -7
  if northwards then
    ahead, behind, step = north, south, 7
  end
  local loco = assert(s.create_entity({name = "locomotive", position = {lane, y}, direction = ahead, force = "player"}))
  for i = 1, wagons do
    s.create_entity({name = "cargo-wagon", position = {lane, y + i * step}, direction = ahead, force = "player"})
  end
  loco.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  if not single_headed then
    local back = assert(s.create_entity({name = "locomotive", position = {lane, y + (wagons + 1) * step}, direction = behind, force = "player"}))
    back.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  end
  loco.train.get_schedule().add_record({station = depot, wait_conditions = {{type = "inactivity", ticks = 120}}})
  return loco
end

local function multi_hop()
  local s1, s2, s3 = lab("bte-ltn-1"), lab("bte-ltn-2"), lab("bte-ltn-3")
  -- A direct 1-hop gate pair I1-I2 on a disconnected rail island (x -40): Routes.best must find I1
  -- unreachable from s1's main track and fall back to the 2-hop route A -> B1, B2 -> C.
  local i1 = gate(s1, -40, "single", "LTN gate I1")
  power(s1, -40)
  straight(s1, -39, 9, 41)
  local i2 = gate(s3, -40, "single", "LTN gate I2")
  power(s3, -40)
  straight(s3, -39, 9, 41)
  connect(i1, i2)
  local a = gate(s1, 0, "single", "LTN gate A")
  power(s1, 0)
  straight(s1, 1, 9, 401)
  local provider = ltn_stop(s1, {3, 151}, north, "LTN provider", 1, {{"item", "iron-plate", 12000}})
  local depot = ltn_stop(s1, {-1, 321}, south, "LTN depot", 1, {{"virtual", "ltn-depot", 1}})
  signals(s1, 221)
  -- Second: B1's track loops round into B2.
  local b1 = gate(s2, 0, "single", "LTN gate B1")
  power(s2, 0)
  local x = loop(s2)
  local b2 = gate(s2, x, "single", "LTN gate B2")
  power(s2, x + 22)
  -- Third: C's track runs south to the requester.
  local c = gate(s3, 0, "single", "LTN gate C")
  power(s3, 0)
  straight(s3, 1, 9, 401)
  local requester = ltn_stop(s3, {-1, 201}, south, "LTN requester", 1, {{"item", "iron-plate", -12000}})
  connect(a, b1)
  connect(b2, c)
  return {name = "multi-hop", b2 = b2, i1 = i1, loco = train(s1, "LTN depot", 1, 315, false, 6),
    provider = provider, requester = requester, depot = depot, item = "iron-plate",
    want = "LTN depot > LTN provider > LTN gate A > LTN gate B2 > LTN requester > LTN gate C > LTN gate B1"}
end

---@param name string?
---@param key string?
---@param item string?
---@param network integer?
---@return DispatcherCase
local function advanced(name, key, item, network)
  key, item, network = key or "", item or "stone", network or 2
  local home, away = lab("bte-ltn-" .. key .. "home"), lab("bte-ltn-" .. key .. "away")
  local prefix = "LTN " .. key
  -- Home: D at 0, its track south to the requester and the depot, both southbound: the train comes
  -- to them out of the gate.
  local d = gate(home, 0, "single", "LTN gate " .. key .. "D")
  power(home, 0)
  straight(home, 1, 9, 401)
  local requester = ltn_stop(home, {-1, 151}, south, prefix .. "home requester", network, {{"item", item, -2000}})
  local depot = ltn_stop(home, {-1, 301}, south, prefix .. "home depot", network, {{"virtual", "ltn-depot", 1}})
  signals(home, 221)
  -- Away: E's track runs south to the provider.
  local e = gate(away, 0, "single", "LTN gate " .. key .. "E")
  power(away, 0)
  straight(away, 1, 9, 401)
  local provider = ltn_stop(away, {-1, 201}, south, prefix .. "away provider", network, {{"item", item, 2000}})
  connect(d, e)
  return {name = name or "advanced", home = home, surfaces = {home.name, away.name}, from_gate = d, to_gate = e,
    loco = train(home, prefix .. "home depot"), provider = provider, requester = requester, depot = depot, item = item,
    want = prefix .. "home depot > LTN gate " .. key .. "D > " .. prefix .. "away provider > LTN gate " .. key .. "E > "
      .. prefix .. "home requester"}
end

-- Two routes of one gate each between two surfaces, both loops (as B1 to B2): T1 and U1 on track x
-- 1, T2 and U2 on the loops' other ends, where the depot, provider, and requester are. Every link
-- to T1 is made first, so it comes first of the routes; the pathfinder must pick T2 to U2 both ways.
local function tie()
  local x_surface, y_surface = lab("bte-ltn-tie-x"), lab("bte-ltn-tie-y")
  local t1 = gate(x_surface, 0, "single", "LTN gate T1")
  power(x_surface, 0)
  local x = loop(x_surface, 361)
  local t2 = gate(x_surface, x, "single", "LTN gate T2")
  power(x_surface, x + 22)
  local lane = x + 1
  local provider = ltn_stop(x_surface, {lane + 2, 151}, north, "LTN tie provider", 4, {{"item", "copper-ore", 2000}}, lane)
  local depot = ltn_stop(x_surface, {lane - 2, 301}, south, "LTN tie depot", 4, {{"virtual", "ltn-depot", 1}}, lane)
  signals(x_surface, 221, lane)
  local u1 = gate(y_surface, 0, "single", "LTN gate U1")
  power(y_surface, 0)
  local y = loop(y_surface, 361)
  local u2 = gate(y_surface, y, "single", "LTN gate U2")
  power(y_surface, y + 22)
  local requester = ltn_stop(y_surface, {y - 1, 201}, south, "LTN tie requester", 4, {{"item", "copper-ore", -2000}}, y + 1)
  connect(t1, u1)
  connect(t2, u2)
  return {name = "tie-break", loco = train(x_surface, "LTN tie depot", lane), provider = provider, requester = requester,
    depot = depot, item = "copper-ore",
    want = "LTN tie depot > LTN tie provider > LTN gate T2 > LTN tie requester > LTN gate U2"}
end

-- Two-track `right`-mode gates with a single-headed (1-1) train on one-way RHD loops, AND a
-- disconnected return island (R1's arrival on r_home dead-ends with no path to LTN rhd depot, while
-- S1 is cheaper than S2 on r_away).
local function two_track()
  local r_home, r_away = lab("bte-ltn-rhd-home"), lab("bte-ltn-rhd-away")
  local r1 = gate(r_home, 22, "right", "LTN gate R1")
  power(r_home, 22)
  local r2 = gate(r_home, 0, "right", "LTN gate R2")
  power(r_home, 0)
  local up_home = rhd_loop(r_home, 0, 281)
  straight(r_home, 25, 9, 85)
  r_home.create_entity({name = "train-stop", position = {27, 25}, direction = north, force = "player", raise_built = true}).backer_name = "LTN rhd penalty home"
  straight(r_home, 21, 9, 41)
  local depot = ltn_stop(r_home, {-3, 221}, south, "LTN rhd depot", 16, {{"virtual", "ltn-depot", 1}}, -1)
  local provider = ltn_stop(r_home, {up_home + 2, 161}, north, "LTN rhd provider", 16, {{"item", "steel-plate", 2000}}, up_home)
  r_home.create_entity({name = "rail-signal", position = {-2.5, 181}, direction = north, force = "player"})
  r_home.create_entity({name = "rail-signal", position = {up_home + 1.5, 221}, direction = south, force = "player"})

  local s1 = gate(r_away, 22, "right", "LTN gate S1")
  power(r_away, 22)
  local s2 = gate(r_away, 0, "right", "LTN gate S2")
  power(r_away, 0)
  rhd_loop(r_away, 0, 261)
  straight(r_away, 25, 9, 85)
  straight(r_away, 21, 9, 41)
  r_away.create_entity({name = "train-stop", position = {5, 25}, direction = north, force = "player", raise_built = true}).backer_name = "LTN rhd penalty away"
  local requester = ltn_stop(r_away, {-3, 161}, south, "LTN rhd requester", 16, {{"item", "steel-plate", -2000}}, -1)

  connect(r1, s1)
  connect(r2, s2)
  return {name = "two-track RHD", loco = train(r_home, "LTN rhd depot", -1, 200, false, 1, true),
    provider = provider, requester = requester, depot = depot, item = "steel-plate",
    want = "LTN rhd depot > LTN rhd provider > LTN gate R2 > LTN rhd requester > LTN gate S2"}
end

-- Same-surface provider right ahead of the depot, with highest requester priority so LTN dispatches
-- this train at the very start of its slow dispatch cycle; by the time on_dispatcher_updated fires
-- 5+ stages later, the train has already arrived at (or loaded and left) the provider, so
-- get_next_logistic_stop returns "requester" instead of "provider".
local function at_provider()
  local p_home, p_away = lab("bte-ltn-near-home"), lab("bte-ltn-near-away")
  local p1 = gate(p_home, 0, "single", "LTN gate P1")
  power(p_home, 0)
  straight(p_home, 1, 9, 401)
  local provider = ltn_stop(p_home, {3, 155}, north, "LTN near provider", 32, {{"item", "copper-plate", 2000}})
  local start_depot = ltn_stop(p_home, {3, 169}, north, "LTN near depot", 32, {{"virtual", "ltn-depot", 1}})
  local return_depot = ltn_stop(p_home, {-1, 321}, south, "LTN near depot", 32, {{"virtual", "ltn-depot", 1}})
  signals(p_home, 163)
  signals(p_home, 251)
  local p2 = gate(p_away, 0, "single", "LTN gate P2")
  power(p_away, 0)
  straight(p_away, 1, 9, 401)
  local requester = ltn_stop(p_away, {-1, 201}, south, "LTN near requester", 32,
    {{"item", "copper-plate", -2000}, {"virtual", "ltn-requester-priority", 10}})
  connect(p1, p2)
  return {name = "at-provider", loco = train(p_home, "LTN near depot", 1, 178, true),
    provider = provider, requester = requester, depot = return_depot, start_depot = start_depot, item = "copper-plate",
    want = "LTN near depot > LTN near provider > LTN gate P1 > LTN near requester > LTN gate P2"}
end

-- Two parallel gates behind a missing rail piece ({1, 51}): Routes.best finds no driveable gate
-- initially and must still fall back to the shortest-hop gate route instead of dropping the gate
-- stops; once {1, 51} is laid at tick 2200, the train repaths and completes the delivery.
local function broken_rail()
  local case = advanced("broken rail", "cut ", "uranium-ore", 64)
  local d2 = gate(case.home, 24, "single", "LTN gate cut D2")
  power(case.home, 24)
  local away = game.surfaces[case.surfaces[2]]
  local e2 = gate(away, 24, "single", "LTN gate cut E2")
  power(away, 24)
  connect(d2, e2)
  case.home.find_entity("straight-rail", {1, 51}).destroy()
  case.repair_at = 2200
  return case
end

script.on_init(function()
  for _, name in pairs({"bte-stargate-experimental-gates", "bte-stargate-duplex", "bte-stargate-rail-transit",
      "bte-stargate-double-track", "bte-stargate-multiple-gates", "bte-stargate-unlimited"}) do
    game.forces["player"].technologies[name].researched = true
  end
  -- Each train is sent once LTN has read the stops: one it saw arrive before then would never count
  -- as parked.
  -- destroyed: its train is destroyed going through the gate; LTN fails that delivery and a new
  -- train must then make it.
  local lost = advanced("destroyed", "lost ", "coal", 8)
  lost.want = nil
  local halved = advanced("cut short", "half ", "sulfur", 128)
  halved.want = nil
  for _, car in pairs(halved.loco.train.carriages) do car.destroy() end
  -- Long enough to have carriages at both gates and in transit at once.
  halved.loco = train(halved.home, halved.depot.backer_name, 1, 290, false, 26)
  -- This one is cut before anything is out: its delivery is lost in transit.
  local early = advanced("cut early", "early ", "wood", 256)
  early.want, early.early = nil, true
  for _, car in pairs(early.loco.train.carriages) do car.destroy() end
  early.loco = train(early.home, early.depot.backer_name, 1, 290, false, 3)
  storage.cases = {multi_hop(), advanced(), tie(), lost, two_track(), at_provider(), broken_rail(), halved, early}
  storage.halved = {halved, early}
  storage.at_provider_case = storage.cases[6]
  register()
end)

---@param train LuaTrain
---@return string
local function stations(train)
  local list = {}
  for _, record in pairs(train.get_schedule().get_records() or {}) do
    if record.station then
      list[#list + 1] = record.station
    end
  end
  return table.concat(list, " > ")
end

-- The case whose depot, provider, or requester is the stop with unit number `id`.
---@param id integer
---@return DispatcherCase?
local function case_of(id)
  for _, case in pairs(storage.cases) do
    for _, stop in pairs({case.depot, case.provider, case.requester}) do
      if stop.valid and stop.unit_number == id then
        return case
      end
    end
  end
end

register = function()
  script.on_event(remote.call(LTN, "on_dispatcher_updated"), function(event)
    ---@cast event {deliveries:table<integer,{train:LuaTrain,to_id:integer}>,new_deliveries:integer[]}
    -- A train waiting in limbo between two gates still carries its delivery: LTN sees it there.
    for _, delivery in pairs(event.deliveries) do
      local front = delivery.train and delivery.train.valid and delivery.train.front_stock
      if front and front.surface.name == "bte-stargate-limbo" then
        storage.seen_in_limbo = true
      end
    end
    for _, id in pairs(event.new_deliveries) do
      local delivery = event.deliveries[id]
      local case = delivery and case_of(delivery.to_id)
      if case and not case.route then
        -- This handler runs after the Stargate's, which has added the gates by now.
        case.was_at_provider = delivery.train and delivery.train.valid
          and (delivery.train.station == case.provider or delivery.train.get_item_count(case.item) > 0)
        case.route = stations(delivery.train)
        if case.name == "advanced" then
          -- Rebuild the exit after dispatch. The schedule can still reach every stop,
          -- but the new gate has a different ID. The delivery must use the live link.
          -- Not in this tick: a gate built at once in the same place would count as the same gate.
          case.rebuild_on = case.to_gate.surface
          case.to_gate.destroy({raise_destroy = true})
          case.rebuild_at = game.tick + 1
        end
        log("STARGATE_LTN_TEST: " .. case.name .. " schedule " .. case.route .. " at_provider=" .. tostring(case.was_at_provider))
      end
    end
  end)
  script.on_event(remote.call(LTN, "on_dispatcher_no_train_found"), function(event)
    ---@cast event {to_id:integer}
    local case = case_of(event.to_id)
    if case then
      case.no_train = serpent.line(event):sub(1, 300)
    end
  end)
  script.on_event(remote.call(LTN, "on_delivery_completed"), function()
    -- Which one is told by the trains' places below.
    storage.completed = (storage.completed or 0) + 1
  end)
  script.on_event(remote.call(LTN, "on_delivery_failed"), function(event)
    ---@cast event {to_id:integer}
    local lost = storage.cases[4]
    if lost.destroyed and not lost.failed then
      lost.failed = game.tick
      return
    end
    ---@cast event {shipment:table<string,integer>}
    for _, case in ipairs(storage.halved) do
      if case.cut and not case.cut_failed and event.shipment["item," .. case.item] then
        case.cut_failed = true
        return
      end
    end
    fail("delivery failed: " .. serpent.line(event))
  end)
end
script.on_load(register)

---@return string
local function report()
  local where = {}
  for _, train in pairs(game.train_manager.get_trains({})) do
    where[#where + 1] = train.id .. "@" .. train.carriages[1].surface.name .. " " .. serpent.line(train.carriages[1].position)
      .. " state " .. train.state .. " at " .. tostring(train.station and train.station.backer_name) .. " schedule " .. stations(train)
  end
  local cases = {}
  for _, case in pairs(storage.cases) do
    cases[#cases + 1] = case.name .. ": route " .. tostring(case.route) .. ", reached " .. tostring(case.reached)
      .. ", returned " .. tostring(case.returned) .. ", no train " .. tostring(case.no_train)
  end
  return table.concat(cases, "; ") .. "; trains: " .. table.concat(where, "; ")
end

-- Replaces every gate's building with a copy and back, as a mod with seasons does, every second time
-- without events. Trains, routes, and deliveries must not notice. Returns the new buildings by the unit
-- numbers of the old ones.
local COPY, SWAP_FROM, SWAP_EVERY = "bte-stargate-test-copy", 400, 330
---@return table<integer,LuaEntity>
local function swap_gates()
  local silent = (game.tick - SWAP_FROM) % (2 * SWAP_EVERY) == 0
  local replaced = {}
  for _, surface in pairs(game.surfaces) do
    for _, old in pairs(surface.find_entities_filtered({name = {GATE, COPY}})) do
      local number = old.unit_number
      ---@cast number -nil
      if not silent then script.raise_script_destroy({entity = old}) end
      local new = assert(surface.create_entity({name = old.name == GATE and COPY or GATE, position = old.position,
        force = old.force, direction = old.direction, quality = old.quality, fast_replace = true, spill = false,
        snap_to_grid = false, create_build_effect_smoke = false}))
      if not silent then script.raise_script_built({entity = new}) end
      replaced[number] = new
    end
  end
  return replaced
end

-- The cut train's sending gate loses its power while the train goes through. The delivery must fail at
-- once: its train is in two halves, both in manual mode, or only the rear half is left. After the gate has
-- power again, a new train makes it.
---@param case DispatcherCase
local function cut_short(case)
  local home, away = case.home, game.surfaces[case.surfaces[2]]
  local d = case.from_gate
  ---@cast d -nil
  local stock = {type = {"locomotive", "cargo-wagon"}}
  local source = home.find_entities_filtered({name = "bte-stargate-test-power"})[1]
  if not case.cut then
    -- Two carriages are out at the other gate, or in transit.
    local out = case.early and #remote.call("bte-stargate-test", "parked", home.name) or away.count_entities_filtered(stock)
    if out < 2 or home.count_entities_filtered(stock) == 0 then return end
    source.power_production, source.energy = 0, 0
    home.find_entities_filtered({name = "bte-stargate-capacitor", position = d.position, radius = 8})[1].energy = 0
    remote.call("bte-stargate-test", "take_charge", d.unit_number)
    remote.call("bte-stargate-test", "set_charge", d.unit_number, 0)
    case.cut = game.tick
  elseif not case.early and not storage.full_at and away.count_entities_filtered(stock) >= 2
      and #remote.call("bte-stargate-test", "parked", home.name) == 0 then
    -- Other transfers reserve the last free slots while the front half brakes.
    storage.full_at = game.tick
    remote.call("bte-stargate-test", "hog_slots", 0)
  elseif not case.early and storage.full_at and game.tick < storage.full_at + 100 then
    remote.call("bte-stargate-test", "hog_slots", 0)
  elseif not case.early and storage.full_at and game.tick == storage.full_at + 100 then
    remote.call("bte-stargate-test", "hog_slots", nil)
  elseif not case.replaced and game.tick >= case.cut + 1400 then -- LTN looks for failed deliveries every 560 ticks or less often.
    if not case.failed then
      expect("the gate has cut the train", remote.call("bte-stargate-test", "is_open", d.unit_number), false)
      if case.early then expect("nothing in transit arrives", away.count_entities_filtered(stock), 0) end
      for _, s in pairs(case.early and {home} or {home, away}) do
        local half = s.find_entities_filtered(stock)
        expect("a half of the cut train on " .. s.name, #half > 1, true)
        local whole = half[1].train
        ---@cast whole -nil
        expect("which is coupled", #whole.carriages, #half)
        expect("in manual mode", whole.manual_mode, true)
        expect("and stands", whole.speed, 0)
        expect("the dispatcher has released this half", remote.call("bte-stargate-test", "dispatcher_tracks", whole), false)
      end
      expect("the parking pool was full during braking", case.early or storage.full_at ~= nil, true)
      expect("LTN has failed the delivery of the cut train", case.cut_failed, true)
      for _, s in pairs({home, away}) do
        for _, car in pairs(s.find_entities_filtered(stock)) do car.destroy({raise_destroy = true}) end
      end
      source.power_production, source.energy = 1e9, 1e10
      remote.call("bte-stargate-test", "set_charge", d.unit_number, 10e9)
      case.failed = game.tick
    end
    if remote.call("bte-stargate-test", "state", d.unit_number).cooldown > 0 then return end
    local ok, reason = remote.call("bte-stargate-test", "set_enabled", d.unit_number, true)
    assert(ok, "Gate activation failed: " .. serpent.line(reason))
    case.replaced = train(home, case.depot.backer_name)
    case.replaced.train.manual_mode = false
  end
end

script.on_event(defines.events.on_tick, function(event)
  local cases = storage.cases
  if not cases or storage.done then
    return
  end
  if event.tick >= SWAP_FROM and not storage.removed and (event.tick - SWAP_FROM) % SWAP_EVERY == 0 then
    local numbers = {}
    for i, case in pairs(cases) do
      numbers[i] = {}
      for _, key in ipairs({"b2", "i1", "from_gate", "to_gate", "replacement"}) do
        if case[key] and case[key].valid then numbers[i][key] = case[key].unit_number end
      end
    end
    local replaced = swap_gates()
    for i, keys in pairs(numbers) do
      for key, number in pairs(keys) do cases[i][key] = replaced[number] end
    end
  end
  if event.tick == 60 then
    expect("surface connections registered with LTN (three pairs for multi-hop, one each for the eight others)",
      remote.call("bte-stargate-test", "ltn_links"), 11)
  end
  local advanced = cases[2]
  if advanced.rebuild_at and game.tick >= advanced.rebuild_at then
    advanced.replacement = gate(advanced.rebuild_on, 0, "single", "LTN gate E")
    advanced.rebuild_at = nil
  end
  if advanced.replacement and remote.call("bte-stargate-test", "state", advanced.from_gate.unit_number).cooldown == 0 then
    connect(advanced.from_gate, advanced.replacement)
    advanced.replacement = nil
    advanced.reconnected = game.tick
  elseif advanced.reconnected and game.tick == advanced.reconnected + 1100 then
    expect("a dispatched train enters after its exit is replaced", advanced.loco.valid, false)
  end
  -- The lost train, once it is half through the gate: every carriage is destroyed. Once LTN has
  -- failed that delivery, a new train comes to the depot.
  local lost = cases[4]
  if not lost.destroyed then
    local home = #lost.home.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
    -- Carriages wait in limbo between the gates, so "half through" counts those there as well.
    local parked = remote.call("bte-stargate-test", "parked", lost.home.name)
    local away = #game.surfaces[lost.surfaces[2]].find_entities_filtered({type = {"locomotive", "cargo-wagon"}}) + #parked
    if home > 0 and away > 0 then
      -- Set first: LTN fails the delivery as the first carriage goes.
      lost.destroyed = game.tick
      for _, car in pairs(parked) do
        car.destroy({raise_destroy = true})
      end
      for _, name in pairs(lost.surfaces) do
        for _, car in pairs(game.surfaces[name].find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
          car.destroy({raise_destroy = true})
        end
      end
      lost.destroyed = game.tick
      log("STARGATE_LTN_TEST: destroyed the lost train in the gate")
    end
  elseif lost.failed and not lost.replaced then
    lost.replaced = train(lost.home, lost.depot.backer_name)
    lost.replaced.train.manual_mode = false
  end
  for _, case in ipairs(storage.halved) do cut_short(case) end
  local all = true
  for _, case in pairs(cases) do
    -- Let all trains park at their depots once LTN has scanned all 22 stops (~360 ticks).
    if event.tick == 540 then
      case.loco.train.manual_mode = false
    end
    if case.repair_at and event.tick == case.repair_at then
      case.home.create_entity({name = "straight-rail", position = {1, 51}, direction = defines.direction.north, force = "player"})
    end
    -- Loads and unloads by script: no inserters needed.
    for _, train in pairs(game.train_manager.get_trains({})) do
      if train.state == defines.train_state.wait_station and train.station then
        if train.station == case.provider then
          if train.get_item_count(case.item) == 0 then
            for _, w in pairs(train.cargo_wagons) do
              w.get_inventory(defines.inventory.cargo_wagon).insert({name = case.item, count = 2000})
            end
          end
        elseif train.station == case.requester then
          case.reached = case.reached or game.tick
          for _, w in pairs(train.cargo_wagons) do
            w.get_inventory(defines.inventory.cargo_wagon).clear()
          end
          local comb = case.requester.surface.find_entities_filtered({name = "constant-combinator", position = case.requester.position, radius = 6})[1]
          if comb then
            local behavior = comb.get_control_behavior()
            ---@cast behavior LuaConstantCombinatorControlBehavior
            behavior.get_section(1).clear_slot(1)
          end
        elseif (train.station == case.depot or train.station == case.start_depot) and case.reached and (case ~= lost and case ~= storage.halved[1] and case ~= storage.halved[2] or case.replaced) then
          case.returned = case.returned or game.tick
        end
      end
    end
    all = all and case.returned ~= nil
  end
  if storage.removed then
    if game.tick == storage.removed + 45 then
      -- B2, I1, and the duplicate-named LTN gate D are all dropped (8 left: A-B1 + 7 other cases).
      expect("surface connections once B2 and I1 are gone and LTN gate D collides", remote.call("bte-stargate-test", "ltn_links"), 8)
      storage.dup_stop.destroy({raise_destroy = true})
    elseif game.tick >= storage.removed + 90 then
      expect("surface connections once duplicate stop is removed", remote.call("bte-stargate-test", "ltn_links"), 9)
      expect("tracked LTN home/moving records left once every train is home", remote.call("bte-stargate-test", "ltn_records"), 0)
      log("STARGATE_LTN_TEST_PASS: multi-hop, advanced, tie-break, destroyed-train, two-track RHD, at-provider, broken-rail, and cut-train deliveries completed, every"
        .. " train back at its depot, connections dropped with a gate and duplicate stop")
      storage.done = true
    end
  elseif all then
    expect("completed deliveries", storage.completed, 9)
    expect("a delivery stayed on its train while the train waited in limbo", storage.seen_in_limbo, true)
    expect("at-provider train had already reached provider before on_dispatcher_updated", cases[6].was_at_provider, true)
    for _, case in pairs(cases) do
      if case.want then
        expect(case.name .. ": gate stops in the delivery's schedule", case.route, case.want)
      end
    end
    cases[1].b2.destroy({raise_destroy = true})
    cases[1].i1.destroy({raise_destroy = true})
    local dup = cases[2].home.create_entity({name = "train-stop", position = {3, 381}, direction = north, force = "player", raise_built = true})
    dup.backer_name = "LTN gate D"
    storage.dup_stop = dup
    storage.removed = game.tick
  elseif event.tick > TIMEOUT then
    fail("not every delivery completed with its train back at the depot by tick " .. TIMEOUT .. ": " .. report())
  end
end)
