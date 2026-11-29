-- Cybersyn 2 deliveries through station gates, the LTN test's cases (tests/mods/bte-stargate-ltn-test)
-- with Cybersyn 2 stations and trains:
-- * multi-hop: depot and provider on the first of three surfaces linked by two gate pairs, the
--   requester on the third, so the train passes through the second (A to B1, then B2 to C) and
--   comes back the same way;
-- * depot elsewhere: depot and requester on one surface, the provider on another, so the train
--   leaves its depot through a gate (D to E) before it loads, and comes back to deliver.
-- Checks the gate networks given to Cybersyn 2, the schedule each leg through gates gets, that each
-- delivery is unloaded and its train is back at its depot, then that removing a gate splits the
-- network that ran through it.
local GATE = "bte-stargate"
local COMBINATOR = "cybersyn2-combinator"
local GROUP = "[virtual-signal=cybersyn2] "
local TIMEOUT = 30000
-- When the moving case's train is let go: after the other deliveries have started, so Cybersyn 2's
-- warm-up is over and it dispatches the train at once.
local LATE = 1800

local function fail(message)
  error("STARGATE_CYBERSYN_TEST_FAIL: " .. message)
end

local function expect(label, actual, expected)
  if actual ~= expected then
    fail(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 100}, 10)
  s.force_generate_chunk_requests()
  return s
end

local function straight(s, x, from, to)
  for y = from, to, 2 do
    s.create_entity({name = "straight-rail", position = {x, y}, direction = defines.direction.north, force = "player"})
  end
end

local function gate(s, x, mode, name)
  local g = s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true})
  remote.call("bte-stargate-test", "set_station", g.unit_number, mode)
  remote.call("bte-stargate-test", "set_name", g.unit_number, name)
  return g
end

local function power(s, x)
  s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
  local source = s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"})
  source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
end

-- A U-turn from the track out of a single-track gate at x 0 (lane x 1) round to the east and north
-- into the next one's lane; returns that gate's x (as the runtime test's chain does). Used both ways.
local function loop(s, from)
  from = from or 21
  straight(s, 1, 9, from)
  local rail = s.find_entity("straight-rail", {1, from})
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
    local built = s.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"})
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
local function rhd_loop(s, gx, from)
  local arrive, depart = gx - 1, gx + 3
  straight(s, arrive, 9, from)
  local rail = s.find_entity("straight-rail", {arrive, from})
  local tail
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = rail.get_rail_end(way)
    if e.location.direction == defines.direction.south then
      tail = e
    end
  end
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
    local built = s.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"})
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
  rail = s.find_entity("straight-rail", {up, 85})
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = rail.get_rail_end(way)
    if e.location.direction == defines.direction.north then
      tail = e
    end
  end
  -- Turn one rail step west (northnorthwest, 15), step half-diagonals to depart + 1, then turn back to north.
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

local south, north = defines.direction.south, defines.direction.north

-- A constant combinator at `position` sending `signals` on `wire` into `target`'s input.
local function feed(s, position, target, wire, signals)
  local constant = s.create_entity({name = "constant-combinator", position = position, force = "player"})
  local section = constant.get_or_create_control_behavior().get_section(1)
  for i, signal in ipairs(signals) do
    section.set_slot(i, {value = {type = "item", name = signal[1], quality = "normal"}, min = signal[2]})
  end
  local from = wire == "red" and defines.wire_connector_id.circuit_red or defines.wire_connector_id.circuit_green
  local to = wire == "red" and defines.wire_connector_id.combinator_input_red or defines.wire_connector_id.combinator_input_green
  constant.get_wire_connector(from, true).connect_to(target.get_wire_connector(to, true), false)
  return constant
end

-- A train stop on track x 1, at `position` facing `direction`; with `pr` (1 provides, 2 requests) a
-- Cybersyn 2 station: its station combinator, which lets every train in, beside it away from the
-- track, with its true inventory `inventory` on the red wire and its orders `orders` on the green.
-- Returns the stop and the constant combinators sending those.
local function stop(s, position, direction, name, pr, inventory, orders, lane)
  local entity = s.create_entity({name = "train-stop", position = position, direction = direction, force = "player",
    raise_built = true})
  entity.backer_name = name
  if pr then
    local side = position[1] < (lane or 1) and -1 or 1
    local combinator = s.create_entity({name = COMBINATOR, position = {position[1] + side * 1.5, position[2]},
      direction = direction, force = "player"})
    if not combinator then
      fail("could not place the station combinator of " .. name)
    end
    -- Made a Thing with its settings at once (Cybersyn 2's defaults, then the station's own).
    local err = remote.call("things", "create_thing", {entity = combinator, tags = {mode = "station", pr = pr,
      allow_flags = 4, order_primary_network = "signal-A", order_secondary_network = "signal-A", order_flags = 3,
      inactivity_mode = 0, inactivity_timeout = 1, station_flags = 64, reserved_slots = 0, reserved_capacity = 0,
      spillover = 0}})
    if err then
      fail("Things made no thing of the station combinator of " .. name .. ": " .. serpent.line(err))
    end
    return entity, feed(s, {position[1] + side * 3.5, position[2] - 1}, combinator, "red", inventory or {}),
      feed(s, {position[1] + side * 3.5, position[2] + 1}, combinator, "green", orders or {})
  end
  return entity
end

-- Signals both ways across the track at `y`.
local function signals(s, y, lane)
  lane = lane or 1
  s.create_entity({name = "rail-signal", position = {lane - 1.5, y}, direction = north, force = "player"})
  s.create_entity({name = "rail-signal", position = {lane + 1.5, y}, direction = south, force = "player"})
end

-- Locomotive, `wagons` cargo wagons (default 1), and (unless `single_headed`) a rear locomotive,
-- heading south on track `lane`, in its own Cybersyn 2 group whose one record is `depot`.
-- With `northwards` it heads north from `y` instead.
local function train(s, depot, lane, y, northwards, wagons, single_headed)
  lane, y, wagons = lane or 1, y or 290, wagons or 1
  local ahead, behind, step = south, north, -7
  if northwards then
    ahead, behind, step = north, south, 7
  end
  local loco = s.create_entity({name = "locomotive", position = {lane, y}, direction = ahead, force = "player"})
  for i = 1, wagons do
    s.create_entity({name = "cargo-wagon", position = {lane, y + i * step}, direction = ahead, force = "player"})
  end
  loco.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  if not single_headed then
    local back = s.create_entity({name = "locomotive", position = {lane, y + (wagons + 1) * step}, direction = behind, force = "player"})
    back.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  end
  loco.train.group = GROUP .. depot
  loco.train.get_schedule().add_record({station = depot, wait_conditions = {{type = "inactivity", ticks = 120}}})
  return loco
end

local function multi_hop()
  local s1, s2, s3 = lab("bte-cs-1"), lab("bte-cs-2"), lab("bte-cs-3")
  -- A direct 1-hop gate pair I1-I2 on a disconnected rail island (x -40): Routes.best must find I1
  -- unreachable from s1's main track and fall back to the 2-hop route A -> B1, B2 -> C.
  local i1 = gate(s1, -40, "single", "CS gate I1")
  power(s1, -40)
  straight(s1, -39, 9, 41)
  local i2 = gate(s3, -40, "single", "CS gate I2")
  power(s3, -40)
  straight(s3, -39, 9, 41)
  remote.call("bte-stargate-test", "pair", i1.unit_number, i2.unit_number)
  local a = gate(s1, 0, "single", "CS gate A")
  power(s1, 0)
  straight(s1, 1, 9, 401)
  local provider, stock = stop(s1, {3, 151}, north, "CS provider", 1, {{"iron-plate", 12000}})
  local depot = stop(s1, {-1, 321}, south, "CS depot")
  signals(s1, 221)
  local b1 = gate(s2, 0, "single", "CS gate B1")
  power(s2, 0)
  local x = loop(s2)
  local b2 = gate(s2, x, "single", "CS gate B2")
  power(s2, x + 22)
  local c = gate(s3, 0, "single", "CS gate C")
  power(s3, 0)
  straight(s3, 1, 9, 401)
  local requester, _, orders = stop(s3, {-1, 201}, south, "CS requester", 2, {}, {{"iron-plate", -20}})
  remote.call("bte-stargate-test", "pair", a.unit_number, b1.unit_number)
  remote.call("bte-stargate-test", "pair", b2.unit_number, c.unit_number)
  -- Eight carriages (1-6-1, 56 tiles): longer than B1-B2's loop on s2, so B2 takes its head while
  -- its tail is still coming out of B1.
  return {name = "multi-hop", surfaces = {"bte-cs-1", "bte-cs-2", "bte-cs-3"}, b2 = b2, i1 = i1,
    loco = train(s1, "CS depot", 1, 315, false, 6),
    provider = provider, requester = requester, depot = depot, stock = stock, orders = orders, item = "iron-plate", legs = {},
    want = "CS gate A > CS gate B2 > CS requester | CS gate C > CS gate B1 > CS depot"}
end

-- The depot and requester on one surface, the provider on another; `key` names the case's
-- surfaces and stops. With `moving`, the train starts north of its south-facing depot heading north
-- towards the gate (away from its depot), so a premature pathfind to the depot during renew() would
-- reverse its path and crash on setting speed.
local function elsewhere(name, key, item, moving)
  local home, away = lab("bte-cs-" .. key .. "home"), lab("bte-cs-" .. key .. "away")
  local prefix = "CS " .. key
  local d = gate(home, 0, "single", "CS gate " .. key .. "D")
  power(home, 0)
  straight(home, 1, 9, 401)
  local requester, _, orders = stop(home, {-1, 151}, south, prefix .. "home requester", 2, {}, {{item, -40}})
  local depot = stop(home, {-1, 391}, south, prefix .. "home depot")
  local north_depot
  if moving then
    -- At LATE (1800) only north_depot (y 251) is open, so the train accelerates north from y 360;
    -- at LATE + 45 north_depot closes and south depot (y 391) opens, flipping the depot path south
    -- while the train is still moving north towards Gate D when Cybersyn 2 takes it over (~1865).
    depot.trains_limit = 0
    north_depot = stop(home, {3, 251}, north, prefix .. "home depot")
    north_depot.trains_limit = 1
  end
  signals(home, 221)
  local e = gate(away, 0, "single", "CS gate " .. key .. "E")
  power(away, 0)
  straight(away, 1, 9, 401)
  local provider, stock = stop(away, {-1, 201}, south, prefix .. "away provider", 1, {{item, 2000}})
  remote.call("bte-stargate-test", "pair", d.unit_number, e.unit_number)
  return {name = name, surfaces = {home.name, away.name}, home = home, north_depot = north_depot,
    loco = moving and train(home, depot.backer_name, 1, 360, true) or train(home, depot.backer_name),
    provider = provider, requester = requester, depot = depot, stock = stock, orders = orders, item = item, legs = {},
    want = "CS gate " .. key .. "D > " .. prefix .. "away provider | CS gate " .. key .. "E > " .. prefix .. "home requester"}
end

-- Two routes of one gate each between two surfaces, both loops (as B1 to B2): T1 and U1 on track x
-- 1, T2 and U2 on the loops' other ends, where the depot, provider, and requester are. Every link
-- to T1 is made first, so it comes first of the routes; the pathfinder must pick T2 to U2 both ways.
local function tie()
  local x_surface, y_surface = lab("bte-cs-tie-x"), lab("bte-cs-tie-y")
  local t1 = gate(x_surface, 0, "single", "CS gate T1")
  power(x_surface, 0)
  local x = loop(x_surface, 361)
  local t2 = gate(x_surface, x, "single", "CS gate T2")
  power(x_surface, x + 22)
  local lane = x + 1
  local provider, stock = stop(x_surface, {lane + 2, 151}, north, "CS tie provider", 1, {{"copper-ore", 2000}}, nil, lane)
  local depot = stop(x_surface, {lane - 2, 301}, south, "CS tie depot", nil, nil, nil, lane)
  signals(x_surface, 221, lane)
  local u1 = gate(y_surface, 0, "single", "CS gate U1")
  power(y_surface, 0)
  local y = loop(y_surface, 361)
  local u2 = gate(y_surface, y, "single", "CS gate U2")
  power(y_surface, y + 22)
  local requester, _, orders = stop(y_surface, {y - 1, 201}, south, "CS tie requester", 2, {}, {{"copper-ore", -40}}, y + 1)
  remote.call("bte-stargate-test", "pair", t1.unit_number, u1.unit_number)
  remote.call("bte-stargate-test", "pair", t2.unit_number, u2.unit_number)
  return {name = "tie-break", surfaces = {"bte-cs-tie-x", "bte-cs-tie-y"}, loco = train(x_surface, "CS tie depot", lane),
    provider = provider, requester = requester, depot = depot, stock = stock, orders = orders, item = "copper-ore", legs = {},
    want = "CS gate T2 > CS tie requester | CS gate U2 > CS tie depot"}
end

-- Two-track `right`-mode gates with a single-headed (1-1) train on one-way RHD loops, AND a
-- disconnected return island: R1-S1 is paired first; outbound R2 is cheaper than R1; on the return
-- ("complete") leg S1 is much cheaper on r_away than S2 (S2 has a stop penalty), but R1's arrival
-- lane on r_home is a dead-end island that cannot reach CS rhd depot, so complete must check depot
-- reachability on r_home and return via S2 -> R2.
local function two_track()
  local r_home, r_away = lab("bte-cs-rhd-home"), lab("bte-cs-rhd-away")
  local r1 = gate(r_home, 22, "right", "CS gate R1")
  power(r_home, 54)
  local r2 = gate(r_home, 0, "right", "CS gate R2")
  power(r_home, 0)
  local up_home = rhd_loop(r_home, 0, 281)
  -- R1's departure (x 25) branches straight north off the RHD loop with a stop penalty; R1's arrival
  -- (x 21) dead-ends at y 41 with no path to CS rhd depot.
  straight(r_home, 25, 9, 85)
  stop(r_home, {27, 25}, north, "CS rhd penalty home", nil, nil, nil, 25)
  straight(r_home, 21, 9, 41)
  local depot = stop(r_home, {-3, 221}, south, "CS rhd depot", nil, nil, nil, -1)
  local provider, stock = stop(r_home, {up_home + 2, 161}, north, "CS rhd provider", 1, {{"steel-plate", 2000}}, nil, up_home)
  r_home.create_entity({name = "rail-signal", position = {-2.5, 181}, direction = north, force = "player"})
  r_home.create_entity({name = "rail-signal", position = {up_home + 1.5, 221}, direction = south, force = "player"})

  local s1 = gate(r_away, 22, "right", "CS gate S1")
  power(r_away, 54)
  local s2 = gate(r_away, 0, "right", "CS gate S2")
  power(r_away, 0)
  rhd_loop(r_away, 0, 261)
  -- S1's departure (x 25) branches straight north with no penalty, while S2's departure (x 3) has a
  -- stop penalty, making S1 cheaper on r_away even though R1's arrival on r_home is a dead end.
  straight(r_away, 25, 9, 85)
  straight(r_away, 21, 9, 41)
  stop(r_away, {5, 25}, north, "CS rhd penalty away", nil, nil, nil, 3)
  local requester, _, orders = stop(r_away, {-3, 161}, south, "CS rhd requester", 2, {}, {{"steel-plate", -40}}, -1)

  remote.call("bte-stargate-test", "pair", r1.unit_number, s1.unit_number)
  remote.call("bte-stargate-test", "pair", r2.unit_number, s2.unit_number)
  return {name = "two-track RHD", surfaces = {"bte-cs-rhd-home", "bte-cs-rhd-away"},
    loco = train(r_home, "CS rhd depot", -1, 200, false, 1, true),
    provider = provider, requester = requester, depot = depot, stock = stock, orders = orders, item = "steel-plate", legs = {},
    want = "CS gate R2 > CS rhd requester | CS gate S2 > CS rhd depot"}
end

-- Two parallel gates behind a missing rail piece ({1, 51}): Routes.best finds no driveable gate
-- (found == nil). Instead of returning false and crashing Cybersyn 2 on a cross-surface rail
-- record, Stargate must fail the delivery cleanly; once the missing rail is laid at tick 2200,
-- Cybersyn 2 dispatches the same train again and completes the delivery.
local function broken_rail()
  local case = elsewhere("broken rail", "cut ", "uranium-ore")
  local d2 = gate(case.home, 24, "single", "CS gate cut D2")
  power(case.home, 56)
  local away = game.surfaces[case.surfaces[2]]
  local e2 = gate(away, 24, "single", "CS gate cut E2")
  power(away, 56)
  remote.call("bte-stargate-test", "pair", d2.unit_number, e2.unit_number)
  case.home.find_entity("straight-rail", {1, 51}).destroy()
  case.repair_at = 2200
  return case
end

script.on_init(function()
  for _, name in pairs({"bte-stargate-experimental-gates", "bte-stargate-controlled-jumps", "bte-stargate-rail-transit"}) do
    game.forces.player.technologies[name].researched = true
  end
  -- moving: its train is let go late, already at speed, heading north away from its depot towards
  -- the gate, so Cybersyn 2 hands it its delivery on the way. lost: its train is destroyed going
  -- through the gate, and a new one must then make the delivery with the old volatile vehicle cleaned up.
  local moving = elsewhere("moving", "run ", "copper-plate", true)
  moving.late = true
  local lost = elsewhere("destroyed", "lost ", "coal")
  lost.want = nil
  storage.cases = {multi_hop(), elsewhere("depot elsewhere", "", "stone"), tie(), moving, lost, two_track(), broken_rail()}
end)

local function stations(train)
  local list = {}
  for _, record in pairs(train.get_schedule().get_records() or {}) do
    if record.station then
      list[#list + 1] = record.station
    end
  end
  return table.concat(list, " > ")
end

local function case_on(surface_name)
  for _, case in pairs(storage.cases) do
    for _, name in pairs(case.surfaces) do
      if name == surface_name then
        return case
      end
    end
  end
end

-- Notes each schedule a train is given to go through gates, once: as it passes a gate the railway
-- drops that record, and what is left is the end of the same leg.
local function note_legs(train, case)
  local list = stations(train)
  if not list:find("CS gate", 1, true) then
    return
  end
  local last = case.legs[#case.legs]
  if last and (last == list or last:sub(-#list) == list) then
    return
  end
  case.legs[#case.legs + 1] = list
  log("STARGATE_CYBERSYN_TEST: " .. case.name .. " leg " .. list)
end

local STATES = {}
for name, value in pairs(defines.train_state) do
  STATES[value] = name
end

local function report()
  local where = {}
  for _, train in pairs(game.train_manager.get_trains({})) do
    where[#where + 1] = train.id .. "@" .. train.carriages[1].surface.name .. " " .. serpent.line(train.carriages[1].position)
      .. " state " .. STATES[train.state] .. " manual " .. tostring(train.manual_mode) .. " carriages " .. #train.carriages
      .. " path " .. tostring(train.has_path) .. " group " .. tostring(train.group) .. " at "
      .. tostring(train.station and train.station.backer_name) .. " schedule " .. stations(train)
  end
  local cases = {}
  for _, case in pairs(storage.cases) do
    cases[#cases + 1] = case.name .. ": legs " .. table.concat(case.legs, " | ") .. ", loaded " .. tostring(case.loaded)
      .. ", reached " .. tostring(case.reached) .. ", returned " .. tostring(case.returned)
  end
  return table.concat(cases, "; ") .. "; trains: " .. table.concat(where, "; ")
end

local function networks()
  return remote.call("bte-stargate-test", "cybersyn_networks")
end

script.on_event(defines.events.on_tick, function(event)
  local cases = storage.cases
  if not cases or storage.done then
    return
  end
  if event.tick == 60 then
    local seen = networks()
    expect("multi-hop surfaces in one network", seen["bte-cs-3"], "bte-cs-1")
    expect("multi-hop surfaces in one network", seen["bte-cs-2"], "bte-cs-1")
    expect("depot-elsewhere surfaces in their own network", seen["bte-cs-away"], "bte-cs-home")
    expect("tie-break surfaces in their own network", seen["bte-cs-tie-y"], "bte-cs-tie-x")
  end
  for _, case in pairs(cases) do
    if event.tick == (case.late and LATE or 300) then
      if case == cases[5] then
        case.old_id = case.loco.train.id
      end
      case.loco.train.manual_mode = false
      if case.late then
        local moving_train = case.loco.train
        if not pcall(function() moving_train.speed = 0.7 end) then
          moving_train.speed = -0.7
        end
      end
    end
    if case.north_depot and event.tick == LATE + 45 then
      case.depot.trains_limit = 1
      case.north_depot.trains_limit = 0
    end
    if case.repair_at and event.tick == case.repair_at then
      case.home.create_entity({name = "straight-rail", position = {1, 51}, direction = defines.direction.north, force = "player"})
    end
  end
  local moving, lost = cases[4], cases[5]
  -- The moving train's take-over: the tick its group is taken, it is still under way.
  if moving.loco.valid and not moving.taken and (moving.loco.train.group or "") == "" then
    moving.taken = moving.loco.train.speed
    log("STARGATE_CYBERSYN_TEST: moving train taken over at speed " .. moving.taken .. " tick " .. game.tick .. " at " .. serpent.line(moving.loco.position))
    if moving.taken == 0 then
      fail("the moving train was standing when it was taken over")
    end
  end
  -- The lost train, once it is half through the gate: every carriage is destroyed.
  if not lost.destroyed then
    local home = #lost.home.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
    local away = #game.surfaces[lost.surfaces[2]].find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
    if home > 0 and away > 0 then
      for _, name in pairs(lost.surfaces) do
        for _, car in pairs(game.surfaces[name].find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
          car.destroy({raise_destroy = true})
        end
      end
      lost.destroyed = game.tick
      log("STARGATE_CYBERSYN_TEST: destroyed the lost train in the gate")
    end
  elseif not lost.replaced and game.tick >= lost.destroyed + 120 then
    lost.replaced = train(lost.home, lost.depot.backer_name)
    lost.replaced.train.manual_mode = false
  end
  for _, train in pairs(game.train_manager.get_trains({})) do
    local case = case_on(train.carriages[1].surface.name)
    if case then
      note_legs(train, case)
      -- Load all wagons of the train.
      if train.state == defines.train_state.wait_station and train.station then
        if train.station == case.provider then
          if train.get_item_count(case.item) == 0 then
            for _, w in pairs(train.cargo_wagons) do
              w.get_inventory(defines.inventory.cargo_wagon).insert({name = case.item, count = 2000})
            end
            case.loaded = case.loaded or game.tick
            -- One delivery each: the provider has no more, and below the requester wants no more.
            case.stock.get_control_behavior().get_section(1).clear_slot(1)
          end
        elseif train.station == case.requester then
          case.reached = case.reached or game.tick
          for _, w in pairs(train.cargo_wagons) do
            w.get_inventory(defines.inventory.cargo_wagon).clear()
          end
          case.orders.get_control_behavior().get_section(1).clear_slot(1)
        elseif train.station == case.depot and case.reached and train.group and (case ~= lost or lost.replaced) then
          case.returned = case.returned or game.tick
        end
      end
    end
  end
  local all = true
  for _, case in pairs(cases) do
    all = all and case.returned ~= nil
  end
  if storage.removed then
    if game.tick == storage.removed + 45 then
      local seen = networks()
      expect("the third surface once B2 and I1 are gone", seen["bte-cs-3"], nil)
      expect("the second surface once B2 and I1 are gone", seen["bte-cs-2"], "bte-cs-1")
      expect("duplicate stop name drops its gate's network", seen["bte-cs-away"], nil)
      storage.dup_stop.destroy({raise_destroy = true})
    elseif game.tick >= storage.removed + 90 then
      local seen = networks()
      expect("removing duplicate stop restores its gate's network", seen["bte-cs-away"], "bte-cs-home")
      expect("taken-over records left once every train is home", remote.call("bte-stargate-test", "cybersyn_records"), 0)
      local leaked = remote.call("cybersyn2", "query", {type = "vehicles", luatrain_ids = {cases[5].old_id}})
      expect("destroyed volatile vehicle cleaned up in Cybersyn 2", #(leaked and leaked.data or {}), 0)
      log("STARGATE_CYBERSYN_TEST_PASS: multi-hop, depot-elsewhere, tie-break, moving, destroyed-train, two-track RHD, and broken-rail deliveries done,"
        .. " every train back at its depot, the network split with a gate and duplicate stop")
      storage.done = true
    end
  elseif all then
    for _, case in pairs(cases) do
      if case.want then
        expect(case.name .. ": schedules through the gates", table.concat(case.legs, " | "), case.want)
      end
    end
    cases[1].b2.destroy({raise_destroy = true})
    cases[1].i1.destroy({raise_destroy = true})
    -- A player train-stop renamed to match CS gate D must invalidate Routes and drop that link.
    local dup = cases[2].home.create_entity({name = "train-stop", position = {3, 381}, direction = north, force = "player", raise_built = true})
    dup.backer_name = "CS gate D"
    storage.dup_stop = dup
    storage.removed = game.tick
  elseif event.tick > TIMEOUT then
    fail("not every delivery done with its train back at the depot by tick " .. TIMEOUT .. ": " .. report())
  end
end)
