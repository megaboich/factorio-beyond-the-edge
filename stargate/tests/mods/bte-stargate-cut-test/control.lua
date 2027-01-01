-- Trains that are cut because a gate runs out of energy or freezes: where both halves stop, in which
-- state, and what players are told. Every case has gates of its own, and all run at the same time.
local GATE = "bte-stargate"
local TIMEOUT = 12000
local FULL = 10e9
local STOCK = {type = {"locomotive", "cargo-wagon"}}
local GROUP = "cut group"
-- Relative to the gate's center: the ring's plane, the south edge, and how far past it a half may stop.
local RING, EDGE, REACH = 2, 7, 4
-- Carriages of a train long enough to be in two gates at once.
local CHAIN = 64
-- The replay runner sets this only on its temporary copy of the helper.
local snapshots = {}

---@class CutPlan
---@field name string
---@field cars string What the train consists of, from its front: L and l are locomotives facing forward and back, w is a wagon.
---@field when fun(case:CutCase):boolean? Whether to cut it now.
---@field out boolean? Some carriages are already out when it is cut. They survive.
---@field kept integer? How many stay behind, if none may be lost.
---@field told string? The message about the train.
---@field mode string?
---@field speed number? Driven by hand at this speed.
---@field from number? Where its front starts.
---@field rebuild boolean? Rebuild between the cut and the stop.
---@field signal number? A red signal this far from the far gate.
---@field cold boolean? The sending gate freezes instead.
---@field normal boolean? The gate is switched off instead.
---@field planned boolean? The gate is switched off first, one carriage before it fails.
---@field off boolean?
---@field reopen 'harmless'|'deadly'|nil Open the gates again afterwards.
---@field returning boolean? A second train crosses the other way and is cut too.
---@field resume boolean? Switch the front half back to automatic.

---@class CutCase: CutPlan
---@field state string?
---@field a LuaEntity
---@field b LuaEntity
---@field loco LuaEntity
---@field back LuaEntity?
---@field driver LuaEntity?
---@field cut integer?
---@field stopped integer?
---@field speeds number[]
---@field coupled integer?
---@field failed integer?
---@field places table<integer,MapPosition.struct>?
---@field pipe LuaEntity?
---@field reopened integer?
---@field front integer? How many carriages had come out when the gate failed.
---@field rear integer? How many stay behind.
---@field out_at_cut integer

---@param message string
local function fail(message)
  error("STARGATE_CUT_TEST_FAIL: " .. message)
end

---@param label string
---@param actual unknown
---@param expected unknown
local function expect(label, actual, expected)
  if actual ~= expected then
    fail(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 256}, 10)
  s.force_generate_chunk_requests()
  return s
end

---@param s LuaSurface
---@param x number
---@param from number
---@param to number
local function straight(s, x, from, to)
  for y = from, to, 2 do
    s.create_entity({name = "straight-rail", position = {x, y}, direction = defines.direction.north, force = "player"})
  end
end

---@param s LuaSurface
---@param x number
---@param name string
---@param mode string
---@return LuaEntity
local function gate(s, x, name, mode)
  local g = assert(s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true}))
  if mode ~= "single" then call("set_duplex", g.unit_number, true) end
  expect(name .. " has tracks", call("set_station", g.unit_number, mode), true)
  call("set_name", g.unit_number, name)
  s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
  s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"})
  return g
end

---@param g LuaEntity
---@param on boolean
local function power(g, on)
  for _, source in pairs(g.surface.find_entities_filtered({name = "bte-stargate-test-power", position = {g.position.x - 12, -6}, radius = 3})) do
    source.electric_buffer_size = 1e10
    source.power_production, source.energy = on and 1e9 or 0, on and 1e10 or 0
  end
  if not on then
    g.surface.find_entities_filtered({name = "bte-stargate-capacitor", position = g.position, radius = 8})[1].energy = 0
    call("take_charge", g.unit_number)
    call("set_charge", g.unit_number, 0)
  end
end

---@param from LuaEntity
---@param to LuaEntity
local function connect(from, to)
  for _, g in pairs({from, to}) do
    power(g, true)
    call("set_charge", g.unit_number, FULL)
  end
  local ok, reason = call("set_enabled", from.unit_number, true)
  if not ok then fail("activation: " .. serpent.line(reason)) end
end

-- A U-turn out of a single-track gate at x 0 round to the east and north, as in the LTN test.
-- Returns the x of the gate it leads into.
---@param s LuaSurface
---@return number
local function loop(s)
  local from = 21
  straight(s, 1, 9, from)
  ---@type LuaRailEnd
  local tail
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = assert(s.find_entity("straight-rail", {1, from})).get_rail_end(way)
    if e.location.direction == defines.direction.south then tail = e end
  end
  for _ = 1, 40 do
    local direction = tail.location.direction
    if direction == defines.direction.north then break end
    local best, turn
    for _, extension in pairs(tail.get_rail_extensions("rail")) do
      local t = (direction - extension.goal.direction) % 16
      if extension.goal.rail_layer == 0 and t > 0 and t < 8 and (not turn or t < turn) then best, turn = extension, t end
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

-- Carriages without the hidden locomotives.
---@param s LuaSurface
---@param area BoundingBox?
---@return LuaEntity[]
local function carriages(s, area)
  local found = {}
  for _, car in pairs(s.find_entities_filtered({type = STOCK.type, area = area})) do
    if car.name ~= "bte-stargate-tug" then found[#found + 1] = car end
  end
  return found
end

---@param g LuaEntity
---@return LuaEntity[]
local function cars_at(g)
  return carriages(g.surface)
end

-- The carriages of a train on `s`, its front `y` tiles south of the gate at x 0.
---@param s LuaSurface
---@param x number
---@param y number
---@param cars string
---@param stops string[]
---@return LuaEntity
local function train(s, x, y, cars, stops)
  local first
  for i = 1, #cars do
    local kind = cars:sub(i, i)
    local car = assert(s.create_entity({name = kind == "w" and "cargo-wagon" or "locomotive", position = {x, y + 7 * i - 3},
      direction = kind == "l" and defines.direction.south or defines.direction.north, force = "player"}))
    if kind == "w" then car.insert({name = "iron-plate", count = 10 * i})
    else car.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3}) end
    first = first or car
  end
  expect("the train is coupled", #first.train.carriages, #cars)
  local whole = first.train
  ---@cast whole -nil
  if #stops > 0 then
    whole.group = GROUP .. stops[1]
    local schedule = whole.get_schedule()
    for _, station in ipairs(stops) do
      schedule.add_record({station = station, wait_conditions = {{type = "inactivity", ticks = 60000}}})
    end
  end
  return first
end

-- Wrecks on the gate, above its floor.
---@param g LuaEntity
---@return integer
local function wrecks(g)
  return g.surface.count_entities_filtered({name = {"bte-stargate-locomotive-remnants", "bte-stargate-cargo-wagon-remnants"},
    area = {{g.position.x - 7, g.position.y - 7}, {g.position.x + 7, g.position.y + 7}}})
end

-- The carriage furthest in at the sending gate. Only the departure lane counts.
---@param gate_entity LuaEntity
---@param mode string?
---@return LuaEntity?
local function next_in(gate_entity, mode)
  local c, best = gate_entity.position, nil
  local x = c.x + (mode == "right" and 3 or 1)
  for _, car in pairs(carriages(gate_entity.surface, {{x - 0.5, -10}, {x + 0.5, 300}})) do
    if not best or car.position.y < best.position.y then best = car end
  end
  return best
end

-- Whether a carriage stands half in the ring once `count` have passed it.
---@param count integer
---@return fun(case:CutCase):boolean
local function halfway(count)
  return function(case)
    local car = next_in(case.a, case.mode)
    return car ~= nil and storage.passed[case.name] == count
      and car.bounding_box.left_top.y < 1 + RING - 1 and car.bounding_box.right_bottom.y > 1 + RING + 2.5
  end
end

-- Whether a carriage stands half in the ring once `count` have come out at the other gate.
---@param count integer
---@return fun(case:CutCase):boolean
local function arriving(count)
  return function(case)
    if case.out_at_cut < count then return false end
    local car = next_in(case.a, case.mode)
    return car ~= nil and car.bounding_box.left_top.y < 1 + RING - 1 and car.bounding_box.right_bottom.y > 1 + RING + 2.5
  end
end

-- Long enough to have carriages at both gates and in transit at once.
local LONG = "LL" .. ("w"):rep(28)

---@type CutPlan[]
local CASES = {
  {name = "single", cars = LONG, out = true, told = "train-cut", when = arriving(3), resume = true},
  {name = "rebuilt", cars = LONG, out = true, told = "train-cut", when = arriving(2), rebuild = true},
  -- Its front has been out for a while and drives itself when the energy runs out.
  {name = "late", cars = LONG, out = true, told = "train-cut", when = arriving(8), speed = 0.35},
  {name = "fast", cars = LONG, told = "train-cut-end", when = halfway(5), speed = 1.45, from = 12},
  {name = "driven", cars = "Lww", told = "train-cut-end", when = halfway(1), speed = 0.2},
  -- Pushed by locomotives at its rear: no locomotive comes out, so a hidden one leads it.
  {name = "pushed", cars = ("w"):rep(26) .. "LLL", out = true, told = "train-cut", when = arriving(3)},
  {name = "last", cars = "Lwww", told = "train-cut-lost", when = halfway(3)},
  {name = "whole", cars = "Lwww", kept = 4, told = "train-stopped", when = function(case)
    return call("in_rail_transfer", case.a.unit_number) and storage.passed[case.name] == 0
  end},
  {name = "first", cars = "Lwww", told = "train-cut-end", when = halfway(0)},
  {name = "alone", cars = "L", told = "train-cut-lost", when = halfway(0)},
  -- Its last carriage has already gone in and the first is not out yet: the whole train is in transit.
  {name = "through", cars = "Lww", told = "train-cut-lost", when = function(case) return storage.passed[case.name] == 3 end},
  -- All of it is out, but its end has not cleared the ring.
  {name = "clear", cars = "Lww", out = true, when = function(case) return case.out_at_cut == 3 end},
  {name = "normal", cars = "Lwwww", when = halfway(2), normal = true},
  -- Switched off with a train going in, then out of energy before the train is through.
  {name = "planned", cars = LONG, out = true, told = "train-cut", when = arriving(3), planned = true},
  {name = "planned double", cars = LONG, out = true, told = "train-cut", when = arriving(3),
    planned = true, mode = "right", returning = true},
  {name = "manual second", cars = LONG, out = true, told = "train-cut", when = arriving(3), speed = 0.35},
  {name = "signal", cars = LONG, out = true, told = "train-cut", when = arriving(3), signal = 60},
  {name = "double", cars = LONG, out = true, told = "train-cut", when = arriving(3), mode = "right", returning = true,
    reopen = "harmless"},
  {name = "burst", cars = LONG, out = true, told = "train-cut", when = arriving(3), mode = "right", reopen = "deadly"},
  {name = "again", cars = LONG, out = true, told = "train-cut", when = arriving(3), reopen = "harmless"},
  {name = "again deadly", cars = LONG, out = true, told = "train-cut", when = arriving(3), reopen = "deadly"}
}
if script.active_mods["space-age"] then
  CASES[#CASES + 1] = {name = "frozen", cars = LONG, out = true, told = "train-cut", when = arriving(3), cold = true}
  CASES[#CASES + 1] = {name = "planned frozen", cars = LONG, out = true, told = "train-cut", when = arriving(3), cold = true, planned = true}
end

---@param case CutCase
local function build(case)
  case.mode, case.speeds, case.out_at_cut = case.mode or "single", {}, 0
  local s
  if case.cold then
    s = game.planets[case.planned and "bte-stargate-test-cold" or "aquilo"].create_surface()
    s.request_to_generate_chunks({0, 120}, 6)
    s.force_generate_chunk_requests()
    local tiles = {}
    for x = -20, 20 do for y = -20, 280 do tiles[#tiles + 1] = {name = "refined-concrete", position = {x, y}} end end
    s.set_tiles(tiles)
    for _, entity in pairs(s.find_entities_filtered({area = {{-20, -20}, {20, 280}}})) do
      if entity.valid and entity.type ~= "character" then entity.destroy() end
    end
  else
    s = lab("cut " .. case.name .. " a")
  end
  local t = lab("cut " .. case.name .. " b")
  case.a, case.b = gate(s, 0, case.name .. " A", case.mode), gate(t, 0, case.name .. " B", case.mode)
  if case.cold then case.pipe = assert(s.create_entity({name = "heat-interface", position = {-6.5, 8.5}, force = "player"})) end
  local double = case.mode == "right"
  for _, x in pairs(double and {-1, 3} or {1}) do
    straight(s, x, 9, case.cold and 271 or 291)
    straight(t, x, 9, 291)
  end
  local arrive, depart = double and -1 or 1, double and 3 or 1
  local far = assert(t.create_entity({name = "train-stop", position = {arrive - 2, 281}, direction = defines.direction.south, force = "player"}))
  far.backer_name = case.name .. " far"
  if case.signal then
    t.create_entity({name = "rail-signal", position = {-0.5, case.signal}, direction = defines.direction.north, force = "player"})
    t.create_entity({name = "cargo-wagon", position = {1, case.signal + 20}, direction = defines.direction.north, force = "player"})
  end
  local stops = {case.name .. " A", case.name .. " far"}
  case.loco = train(s, depart, case.from or 30, case.cars, stops)
  if case.name == "driven" then
    case.driver = assert(s.create_entity({name = "character", position = {12, 40}, force = "player"}))
    case.loco.set_driver(case.driver)
  end
  if case.returning then
    local home = assert(s.create_entity({name = "train-stop", position = {arrive - 2, 281}, direction = defines.direction.south, force = "player"}))
    home.backer_name = case.name .. " home"
    case.back = train(t, depart, 30, LONG, {case.name .. " B", case.name .. " home"})
  end
  expect("pairing", call("pair", case.a.unit_number, case.b.unit_number), true)
  if case.cold then
    case.pipe.set_heat_setting({temperature = 500, mode = "exactly"})
    case.state = "warming"
  else
    connect(case.a, case.b)
    case.state = "opening"
  end
end

-- The messages about `case` with this key.
---@param case CutCase
---@param key string
---@return {args:LocalisedString[]}[]
local function told(case, key)
  local found = {}
  for _, message in ipairs(storage.told) do
    if message.key == "bte-stargate-notice." .. key and serpent.line(message.args):find("]" .. case.name .. " [AB]%[") then
      found[#found + 1] = message
    end
  end
  return found
end

---@param case CutCase
---@param g LuaEntity
---@param cars LuaEntity[]
---@param label string
local function stands(case, g, cars, label)
  label = case.name .. ": " .. label
  local whole = cars[1].train
  ---@cast whole -nil
  expect(label .. " is coupled", #whole.carriages, #cars)
  expect(label .. " is in manual mode", whole.manual_mode, true)
  expect(label .. " stands", whole.speed, 0)
  expect(label .. " has its group", whole.group, GROUP .. case.name .. " A")
  local schedule = whole.get_schedule()
  expect(label .. " has its stops", schedule.get_record_count(), 2)
  expect(label .. " has its gate", schedule.get_record({schedule_index = 1}).station, case.name .. " A")
  expect(label .. " has its destination", schedule.get_record({schedule_index = 2}).station, case.name .. " far")
  local second = case.name == "manual second" or g == case.b and not case.speed
  expect(label .. " kept its selected stop", schedule.current, second and 2 or 1)
end

-- The northern end of the northernmost of `cars`, relative to the center of `g`.
---@param g LuaEntity
---@param cars LuaEntity[]
---@return number
local function tail(g, cars)
  local y = math.huge
  for _, car in pairs(cars) do y = math.min(y, car.bounding_box.left_top.y) end
  return y - g.position.y - 1
end

---@param name string
---@param text string
---@param g LuaEntity
local function linked(name, text, g)
  local x, y = text:match("%[gps=(%-?%d+),(%-?%d+)," .. g.surface.name:gsub("%-", "%%-") .. "%]")
  expect(name .. ": the message links to " .. call("state", g.unit_number).name,
    x ~= nil and math.abs(tonumber(x) - g.position.x) < 15 and math.abs(tonumber(y) - g.position.y) < 15, true)
end

---@param case CutCase
local function check(case)
  local front, rear = cars_at(case.b), cars_at(case.a)
  if case.signal then
    for i = #front, 1, -1 do if #front[i].train.carriages == 1 then table.remove(front, i) end end
  end
  expect(case.name .. ": no hidden locomotive is left", case.a.surface.count_entities_filtered({name = "bte-stargate-tug"})
    + case.b.surface.count_entities_filtered({name = "bte-stargate-tug"}), 0)
  local back = 0
  if case.returning then
    -- The trains of the other direction, by lane.
    for _, list in pairs({front, rear}) do
      local lane = list == front and case.b.position.x - 1 or case.a.position.x + 3
      for i = #list, 1, -1 do if math.abs(list[i].position.x - lane) > 1 then table.remove(list, i) end end
    end
    local there = carriages(case.a.surface, {{-2, -10}, {0, 300}})
    local here = carriages(case.b.surface, {{2, -10}, {4, 300}})
    expect(case.name .. ": the train the other way also has a front half", #there > 0 and #there[1].train.carriages, #there)
    expect(case.name .. ": and a rear half", #here > 0 and #here[1].train.carriages, #here)
    for _, list in pairs({there, here}) do
      expect(case.name .. ": which stands in manual mode", list[1].train.manual_mode and list[1].train.speed, 0)
    end
    local at = tail(case.a, there)
    expect(case.name .. ": near the gate (" .. at .. ")", at >= RING and at <= EDGE + REACH, true)
    expect(case.name .. ": one message for each train", #told(case, "train-cut"), 2)
    back = #LONG - #there - #here
    expect(case.name .. ": and what was in transit is lost", back > 3, true)
  end
  case.front, case.rear = #front, #rear
  -- What was in transit or in the ring comes out at the other gate as a wreck. The carriage in the ring leaves
  -- one at the sending gate as well.
  local lost = #case.cars - #front - #rear
  local here, there = wrecks(case.a) - back, wrecks(case.b) - lost
  log("cut run: " .. case.name .. ": " .. #front .. " out, " .. lost .. " lost, " .. #rear .. " behind, wrecks " .. wrecks(case.a) .. " and " .. wrecks(case.b))
  expect(case.name .. ": at most the carriage in the ring is wrecked at the sending gate (" .. here .. ")", here == 0 or here == 1, true)
  expect(case.name .. ": all that is lost is wrecked at the receiving gate (" .. there .. ")", there == 0 or case.returning and there == 1, true)
  expect(case.name .. ": carriages are out", #front > 0, case.out or case.normal or false)
  if case.kept then expect(case.name .. ": nothing is lost", #rear, case.kept) end
  if case.out and case.told then expect(case.name .. ": what was in transit is lost", lost > 3, true) end
  if not case.told then
    for _, key in ipairs({"train-cut", "train-cut-end", "train-cut-lost", "train-stopped"}) do
      expect(case.name .. ": no message about the train", #told(case, key), 0)
    end
    expect(case.name .. ": the train drives on", front[1].train.manual_mode, false)
    expect(case.name .. ": to its stop", front[1].train.get_schedule().current, 2)
    return
  end
  local messages = told(case, case.told)
  expect(case.name .. ": messages", #messages, case.returning and 2 or 1)
  local text = serpent.line(messages[1].args)
  if not case.returning then
    local total = 0
    for _, key in ipairs({"train-cut", "train-cut-end", "train-cut-lost", "train-stopped", "train-blocked"}) do total = total + #told(case, key) end
    expect(case.name .. ": one message about the train", total, 1)
    if case.name == "through" then linked(case.name, text, case.b)
    elseif case.rear > 0 or case.front == 0 then linked(case.name, text, case.a)
    else expect(case.name .. ": no link to the sending gate", text:find(case.a.surface.name, 1, true), nil) end
  end
  if case.rear > 0 then
    stands(case, case.a, rear, "the rear half")
    local y = tail(case.a, rear)
    expect(case.name .. ": the rear half stands at the gate (" .. y .. ")", y < EDGE + REACH, true)
  end
  if case.driver then expect(case.name .. ": a driver in transit dies", case.driver.valid, false) end
  if case.front == 0 then
    if case.name == "through" then return end
    expect(case.name .. ": no word of a front half", text:find(case.b.surface.name, 1, true), nil)
    return
  end
  if not case.returning then linked(case.name, text, case.b) end
  stands(case, case.b, front, "the front half")
  local y = tail(case.b, front)
  expect(case.name .. ": the front half is clear of the ring and near the gate (" .. y .. ")", y >= RING and y <= EDGE + REACH, true)
  -- Once the last carriage is out, it gets slower on every tick and takes a few ticks to stop.
  local slowing, previous = 0, math.huge
  for _, speed in ipairs(case.speeds) do
    if speed > previous + 0.005 then fail(case.name .. ": the front half gains speed: " .. serpent.line(case.speeds)) end
    if speed > 0.02 and speed < 0.9 * case.speeds[1] then slowing = slowing + 1 end
    previous = speed
  end
  log("cut run: " .. case.name .. " stops " .. y .. " tiles from the center, after " .. slowing .. " ticks of braking from " .. case.speeds[1])
  expect(case.name .. ": it brakes visibly", slowing >= 5, true)
  expect(case.name .. ": it brakes hard", slowing <= 45, true)
end

---@param case CutCase
---@return table<integer,MapPosition.struct>
local function positions(case)
  local places = {}
  for _, g in pairs({case.a, case.b}) do
    for _, car in pairs(cars_at(g)) do places[car.unit_number] = car.position end
  end
  return places
end

-- The carriages of the case's train that are out at the receiving gate.
---@param case CutCase
---@return LuaEntity[]
local function arrived(case)
  local x = case.mode == "right" and -1 or 1
  local cars = carriages(case.b.surface, {{x - 0.5, -10}, {x + 0.5, 300}})
  for i = #cars, 1, -1 do if case.signal and cars[i].position.y == case.signal + 20 then table.remove(cars, i) end end
  return cars
end

---@param case CutCase
local function count_passed(case)
  -- The carriages that have gone in, from what is missing at the sending gate.
  local x = case.mode == "right" and 3 or 1
  local left = #carriages(case.a.surface, {{x - 0.5, -10}, {x + 0.5, 300}})
  case.out_at_cut = #arrived(case)
  storage.passed[case.name] = #case.cars - left
end

---@param case CutCase
local function cut(case)
  if case.normal then call("set_enabled", case.a.unit_number, false)
  elseif case.cold then case.pipe.destroy()
  else power(case.a, false) end
end

---@param case CutCase
local function advance(case)
  local a, b = case.a.unit_number, case.b.unit_number
  if case.state == "warming" then
    if game.tick < 200 or case.a.frozen then return end
    connect(case.a, case.b)
    case.state = "opening"
  elseif case.state == "opening" then
    if not call("is_open", a) or case.mode == "right" and not call("is_open", b) then return end
    if case.back then case.back.train.manual_mode = false end
    if case.name == "manual second" then
      case.loco.train.get_schedule().go_to_station(2)
      case.loco.train.manual_mode = true
      expect("selected stop before crossing", case.loco.train.get_schedule().current, 2)
    end
    if case.speed then case.loco.train.speed = case.speed else case.loco.train.manual_mode = false end
    case.state = "crossing"
  elseif case.state == "crossing" then
    if case.speed and case.name ~= "driven" then
      -- Keep it at speed up to the gate.
      if storage.passed[case.name] == 0 and case.loco.valid then case.loco.train.speed = case.speed end
    end
    count_passed(case)
    if case.planned and not case.off and storage.passed[case.name] == 2 then
      call("set_enabled", a, false)
      case.off = true
    end
    if case.when(case) then
      cut(case)
      case.cut, case.state = game.tick, "cut"
    end
  elseif case.state == "cut" then
    -- Both veils go out as the energy does, and do not wait for what is in transit.
    if wrecks(case.a) > 0 then
      case.failed = case.failed or game.tick
      expect(case.name .. ": the receiving gate closes at once", call("state", b).receiving ~= "steady", true)
      expect(case.name .. ": and the sending gate", call("state", a).receiving ~= "steady", true)
      if game.tick == case.failed + 62 then
        expect(case.name .. ": the rings are empty", (call("state", b).receiving or "closed") .. (call("state", a).receiving or "closed"), "closedclosed")
        expect(case.name .. ": while the gate is still taken", call("state", b).locked, true)
      end
    end
    if case.cold and call("is_open", a) then return end
    if case.rebuild and (game.tick - case.cut) % 7 == 0 then call("rebuild") end
    local cars = arrived(case)
    if case.told and #cars > 0 and call("rail_transfers") > 0 then
      -- Until the gate has failed, more carriages come out and couple. What counts is from the last one on.
      if case.coupled ~= #cars then case.coupled, case.speeds = #cars, {}
      else case.speeds[#case.speeds + 1] = math.abs(cars[1].train.speed) end
    end
    if not call("in_rail_transfer", a) and not call("in_rail_transfer", b) then
      case.stopped, case.state = game.tick, "stopped"
      case.places = positions(case)
    end
  elseif case.state == "stopped" and game.tick >= case.stopped + 90 then
    if case.returning then expect(case.name .. ": both trains were cut", #told(case, "train-cut"), 2) end
    if case.told then
      for unit, place in pairs(positions(case)) do
        expect(case.name .. ": nothing moves after the stop", case.places[unit] and case.places[unit].y, place.y)
      end
    end
    check(case)
    -- The connection of the gates.
    expect(case.name .. ": players hear that the gate ran out of energy", #told(case, "gate-out-of-energy"),
      (case.normal or case.cold or case.planned) and 0 or 1)
    if case.reopen then
      case.state = "resting"
    elseif case.resume then
      cars_at(case.b)[1].train.manual_mode = false
      case.state = "resumed"
    else
      case.state = "done"
    end
  elseif case.state == "resumed" then
    local whole = cars_at(case.b)[1].train
    ---@cast whole -nil
    if whole.state == defines.train_state.wait_station then
      expect(case.name .. ": the front half drives on to its stop", whole.station and whole.station.backer_name, case.name .. " far")
      case.state = "done"
    end
  elseif case.state == "resting" then
    if call("state", a).cooldown > 0 or call("state", b).cooldown > 0 or call("state", a).locked or call("state", b).locked then return end
    -- A receiver that has not closed yet opens without another burst.
    if call("state", b).receiving then return end
    case.places = positions(case)
    connect(case.a, case.b)
    case.state = "reopening"
  elseif case.state == "reopening" and call("is_open", a) then
    case.reopened, case.state = game.tick, "reopened"
  elseif case.state == "reopened" and game.tick >= case.reopened + 400 then
    local front, rear = cars_at(case.b), cars_at(case.a)
    expect(case.name .. ": the opening burst clears the wrecks", wrecks(case.a) + wrecks(case.b), 0)
    if case.reopen == "harmless" then
      local now = positions(case)
      expect(case.name .. ": nothing is lost when the gates open again", table_size(now), table_size(case.places))
      for unit, place in pairs(now) do
        expect(case.name .. ": and nothing moves", case.places[unit] and case.places[unit].y, place.y)
      end
    else
      expect(case.name .. ": the burst destroys the end of the front half", #front, case.front - 1)
      expect(case.name .. ": and the front of the rear half", #rear, case.rear - 1)
      expect(case.name .. ": what is out of reach stands still", front[1].train.speed + rear[1].train.speed, 0)
    end
    expect(case.name .. ": the connection stays open", call("is_open", a), true)
    case.state = "done"
  end
end

-- Two gates in a row: the front half is already in the second one when the first runs out of energy, or
-- the second one runs out while the train still comes out of the first.
---@param id string
---@return table
local function chain(id)
  local s, m, t = lab("chain " .. id .. " s"), lab("chain " .. id .. " m"), lab("chain " .. id .. " t")
  local c = {id = id, state = "opening"}
  id = "chain " .. id
  c.a, c.b1 = gate(s, 0, id .. " A", "single"), gate(m, 0, id .. " B1", "single")
  c.b2, c.c = gate(m, loop(m), id .. " B2", "single"), gate(t, 0, id .. " C", "single")
  straight(s, 1, 9, 9 + 7 * CHAIN + 8)
  straight(t, 1, 9, 9 + 7 * CHAIN + 48)
  assert(t.create_entity({name = "train-stop", position = {-1, 7 * CHAIN + 47}, direction = defines.direction.south, force = "player"})).backer_name = id .. " end"
  c.loco = train(s, 1, 12, "LL" .. ("w"):rep(CHAIN - 2), {id .. " A", id .. " B2", id .. " end"})
  c.old_id = c.loco.train.id
  expect("pairing", call("pair", c.a.unit_number, c.b1.unit_number), true)
  expect("pairing", call("pair", c.b2.unit_number, c.c.unit_number), true)
  connect(c.a, c.b1)
  connect(c.b2, c.c)
  return c
end

---@param c table
local function advance_chain(c)
  local a, b2 = c.a.unit_number, c.b2.unit_number
  if c.state == "opening" then
    if call("is_open", a) and call("is_open", b2) then
      if c.id == "driven" then
        c.loco.train.get_schedule().go_to_station(2)
        c.loco.train.manual_mode = true
      else
        c.loco.train.manual_mode = false
      end
      c.state = "crossing"
    end
  elseif c.state == "crossing" and c.id == "busy" then
    -- A locomotive goes into the second gate just before the train gets there.
    local x = c.b2.position.x
    if not c.other then
      local head = carriages(c.b2.surface, {{x - 1, 20}, {x + 1, 70}})[1]
      if head then
        c.other = assert(c.b2.surface.create_entity({name = "locomotive", position = {x, 13}, direction = defines.direction.north, force = "player"}))
        c.other.train.speed = 0.3
      end
      return
    end
    for _, car in pairs(cars_at(c.c)) do
      -- The locomotive is through. Out of the way.
      if not c.gone and #car.train.carriages == 1 and not call("in_rail_transfer", c.c.unit_number) then
        car.destroy()
        c.gone = true
      end
    end
    if not c.gone or call("rail_transfers") > 0 then return end
    local cars = cars_at(c.c)
    if #cars == 0 or #cars_at(c.b2) > 0 then return end
    local blocked = 0
    for _, message in ipairs(storage.told) do
      if message.key == "bte-stargate-notice.train-blocked" and serpent.line(message.args):find("]chain busy B1", 1, true) then blocked = blocked + 1 end
    end
    log("cut run: chain busy " .. #cars .. " carriages arrive")
    expect("busy chain: nothing waits in transit, what has no room is wrecked", #cars < CHAIN, true)
    expect("busy chain: one message about it", blocked, 1)
    expect("busy chain: the rest arrives coupled", #cars[1].train.carriages, #cars)
    expect("busy chain: and drives on", cars[1].train.manual_mode, false)
    c.state = "done"
  elseif c.state == "crossing" then
    if c.id == "driven" and c.loco.valid then c.loco.train.speed = 0.6 end
    if #call("parked", c.c.surface.name) > 1 and #cars_at(c.c) >= (c.id == "driven" and 3 or 0) and #cars_at(c.a) > 2 then
      if c.id == "both" then
        -- Cut through a carriage at A. Fail B2 before the wreck is due at B1.
        if not c.first_cut then
          local lead = next_in(c.a)
          if not lead or lead.bounding_box.left_top.y >= 2 or lead.bounding_box.right_bottom.y < 4.5 then return end
          power(c.a, false)
          c.first_cut = game.tick
          return
        end
        if game.tick < c.first_cut + 10 then return end
      end
      power(c.id == "first" and c.a or c.b2, false)
      c.cut, c.state = game.tick, "cut"
    end
  elseif c.state == "cut" then
    if c.first_cut and game.tick == c.first_cut + 3 then
      expect("first cut destroyed a carriage", wrecks(c.a), 1)
      expect("first receiver closes at once", call("state", c.b1.unit_number).receiving, "closing")
    end
    local left = {}
    for _, g in ipairs({c.a, c.b1, c.c}) do left[#left + 1] = #cars_at(g) end
    local settled = not call("in_rail_transfer", c.c.unit_number) and not call("in_rail_transfer", a)
    if not settled or game.tick < c.cut + 1500 then return end
    log("cut run: chain " .. c.id .. " " .. serpent.line(left) .. " transfers " .. tostring(call("in_rail_transfer", a)))
    -- When the second gate fails, only the driven train already has a front half out of the last one.
    local front = cars_at(c.c)
    expect("chain: a front half is out", #front > 0, c.id == "first" or c.id == "driven")
    if #front > 0 then
      expect("chain: the front half is out and coupled", #front[1].train.carriages, #front)
      expect("chain: in manual mode", front[1].train.manual_mode, true)
      expect("chain: and stands", front[1].train.speed, 0)
      expect("chain: heading for its stop", front[1].train.get_schedule().current, c.id == "driven" and 2 or 3)
      expect("one crossing event for the original train", storage.crossings[c.old_id], 1)
      local y = tail(c.c, front)
      expect("chain: near the last gate (" .. y .. ")", y >= RING and y <= EDGE + REACH, true)
    end
    local found = {}
    for _, message in ipairs(storage.told) do
      if message.key:find("^bte%-stargate%-notice%.train%-cut") and serpent.line(message.args):find("]chain " .. c.id .. " ") then found[#found + 1] = message end
    end
    expect("chain: one message per cut", #found, c.first_cut and 2 or 1)
    if c.first_cut then
      local first = serpent.line(found[1].args)
      linked("first cut", first, c.a)
      linked("first cut", first, c.b2)
    end
    local text = serpent.line(found[#found].args)
    if #front > 0 then linked("chain " .. c.id, text, c.c) end
    linked("chain " .. c.id, text, c.id == "first" and c.a or c.b2)
    if c.id == "first" then
      expect("chain: nothing is left between the gates", left[2], 0)
      expect("chain: what was in transit to the first exit is wrecked there", left[1] + left[3] + wrecks(c.b1), CHAIN)
      expect("chain: the rear half is in manual mode", cars_at(c.a)[1].train.manual_mode, true)
      c.state = "done"
    else
      local rear = cars_at(c.b2)
      expect("the rear still heads for the second gate", rear[1].train.get_schedule().current, 2)
      expect("chain: the rear half stands at the second gate", rear[1].train.speed == 0 and rear[1].train.manual_mode, true)
      -- What finds no room behind it is crushed, like behind any other train that cannot move on.
      expect("chain: the rear half is coupled", #rear[1].train.carriages, #rear)
      expect("chain: what was in transit to the last gate is wrecked there", wrecks(c.c) > 1, true)
      expect("chain: every carriage is accounted for", left[1] + left[2] + left[3] + wrecks(c.b1) + wrecks(c.c), CHAIN)
      expect("chain: nothing is left in transit", call("rail_transfers"), 0)
      expect("chain: only the first cut leaves stock at the first gate", left[1] > 0, c.first_cut ~= nil)
      expect("chain: what had no room is wrecked at the gate it came out of", wrecks(c.b1) > 0, true)
      local blocked = 0
      for _, message in ipairs(storage.told) do
        if message.key == "bte-stargate-notice.train-blocked" and serpent.line(message.args):find("]chain " .. c.id .. " B1", 1, true) then blocked = blocked + 1 end
      end
      -- After a failure of the first gate too, all of that is lost in transit instead.
      expect("chain: messages about it", blocked, c.first_cut and 0 or 1)
      c.state = "done"
    end
  end
end

-- Characters, creatures, and vehicles in transit when a gate fails, or is only switched off.
---@param id string
---@param safe boolean
---@return table
local function crowd(id, safe)
  local s, t = lab("crowd " .. id .. " a"), lab("crowd " .. id .. " b")
  local c = {id = id, safe = safe, state = "opening", travelers = {}}
  c.a, c.b = gate(s, 0, "crowd " .. id .. " A", "single"), gate(t, 0, "crowd " .. id .. " B", "single")
  expect("pairing", call("pair", c.a.unit_number, c.b.unit_number), true)
  connect(c.a, c.b)
  return c
end

---@param c table
local function advance_crowd(c)
  local a, b, s, t = c.a.unit_number, c.b.unit_number, c.a.surface, c.b.surface
  local here = {type = {"character", "car", "unit", "spider-vehicle"}}
  if c.state == "opening" and call("is_open", a) then
    s.create_entity({name = "character", position = {-1.5, 3}, force = "player"})
    s.create_entity({name = "small-biter", position = {0, 3}, force = "enemy"})
    s.create_entity({name = "spidertron", position = {1, 2.5}, force = "player"})
    local car = assert(s.create_entity({name = "car", position = {3, 2.5}, force = "player"}))
    c.driver = assert(s.create_entity({name = "character", position = {12, 12}, force = "player"}))
    car.set_driver(c.driver)
    c.state = "entering"
  elseif c.state == "entering" and s.count_entities_filtered(here) == 0 then
    if c.safe then call("set_enabled", a, false) else power(c.a, false) end
    c.cut, c.state = game.tick, "cut"
  elseif c.state == "cut" then
    local age = game.tick - c.cut
    if age == 5 then
      expect("crowd " .. c.id .. ": the receiving gate waits only after a normal shutdown", call("state", b).receiving, c.safe and "steady" or "closing")
    elseif age == 70 and not c.safe then
      expect("crowd: the ring is empty while they are in transit", call("state", b).receiving, nil)
      expect("crowd: which keeps the gate taken", call("state", b).locked, true)
    elseif age == 400 then
      expect("crowd " .. c.id .. ": who arrives alive", t.count_entities_filtered(here), c.safe and 4 or 0)
      expect("crowd " .. c.id .. ": the driver shares the fate of the car", c.driver.valid, c.safe)
      expect("crowd " .. c.id .. ": nobody comes back", s.count_entities_filtered(here), 0)
      expect("crowd " .. c.id .. ": nobody is left in transit", call("state", a).outgoing or 0, 0)
      expect("crowd " .. c.id .. ": the gate is free again", call("state", b).locked or false, false)
      c.state = "done"
    end
  end
end

-- Runs one step of a case. A failure ends only that case, so one run shows them all.
---@param name string
---@param case {state:string?}
---@param step fun(case:table)
local function attempt(name, case, step)
  local ok, message = pcall(step, case)
  if not ok then
    storage.failures[#storage.failures + 1] = message
    log("cut run: failed in " .. name .. " (" .. case.state .. "): " .. tostring(message))
    case.state = "done"
  end
end

script.on_event("bte-on-stargate-train-crossed", function(event)
  ---@cast event {old_train_id:integer?}
  local id = event.old_train_id
  if id then storage.crossings[id] = (storage.crossings[id] or 0) + 1 end
end)

local function setup()
  storage.crossings = {}
  storage.told, storage.passed, storage.failures = {}, {}, {}
  for _, technology in pairs(game.forces["player"].technologies) do technology.researched = true end
  local deadly = {}
  storage.cases = {}
  for i, plan in ipairs(CASES) do
    local case = plan --[[@as CutCase]]
    storage.passed[case.name] = 0
    if case.reopen == "deadly" then
      deadly[#deadly + 1] = "cut " .. case.name .. " a"
      deadly[#deadly + 1] = "cut " .. case.name .. " b"
    end
    build(case)
    -- Functions cannot be saved.
    local saved = {}
    for key, value in pairs(case) do if type(value) ~= "function" then saved[key] = value end end
    storage.cases[i] = saved
    if snapshots.prefix then break end
  end
  call("harmless_kawoosh", deadly)
  storage.crowds = snapshots.prefix and {} or {crowd("lost", false), crowd("safe", true)}
  storage.chains = snapshots.prefix and {} or {chain("first"), chain("second"), chain("driven"), chain("busy"), chain("both")}
end

script.on_init(function()
  if snapshots.prefix then
    if remote.interfaces["freeplay"] then remote.call("freeplay", "set_skip_intro", true) end
  else
    setup()
  end
end)

-- Save after stripping the test callbacks from storage. Use observed braking, not a fixed tick
-- that might miss the interval after a change to the approach speed.
---@param case CutCase
local function snapshot(case)
  if script.active_mods["zzz-bte-run-stop"] or case.state ~= "cut" then return end
  local speeds = case.speeds
  if not storage.snapshot and #call("parked", case.b.surface.name) > 0 and wrecks(case.a) == 1 then
    storage.snapshot = "pending"
  elseif storage.snapshot == "pending" and #speeds > 1 and speeds[#speeds] > 0 and speeds[#speeds] < speeds[1] * 0.8 then
    storage.snapshot = "braking"
  else
    return
  end
  game.auto_save(snapshots.prefix .. storage.snapshot)
end

script.on_event(defines.events.on_tick, function()
  if storage.done then return end
  if snapshots.prefix then
    for _, player in pairs(game.players) do
      if player.controller_type == defines.controllers.cutscene then player.exit_cutscene() end
    end
    if not storage.cases then setup() end
  end
  storage.start = storage.start or game.tick
  for _, message in ipairs(call("messages")) do storage.told[#storage.told + 1] = message end
  local waiting = {}
  for i, case in ipairs(storage.cases) do
    case.when = CASES[i].when
    if case.state ~= "done" then
      attempt(case.name, case, advance)
      waiting[#waiting + 1] = case.name .. " " .. case.state
    end
    case.when = nil
  end
  if snapshots.prefix then snapshot(storage.cases[1]) end
  for _, c in ipairs(storage.chains) do
    if c.state ~= "done" then
      attempt("chain " .. c.id, c, advance_chain)
      waiting[#waiting + 1] = "chain " .. c.id .. " " .. c.state
    end
  end
  for _, c in ipairs(storage.crowds) do
    if c.state ~= "done" then
      attempt("crowd " .. c.id, c, advance_crowd)
      waiting[#waiting + 1] = "crowd " .. c.id .. " " .. c.state
    end
  end
  if #waiting == 0 then
    -- No stationary half should keep entries in the timed arrival table. Give the last ordinary
    -- arrival its 300 ticks and one station maintenance pass.
    storage.settled = storage.settled or game.tick
    if game.tick < storage.settled + 330 then return end
    storage.done = true
    if #storage.failures > 0 then fail(#storage.failures .. " cases: " .. storage.failures[1]) end
    expect("all timed guards expired while the cut trains stood", call("rail_guards"), 0)
    log("STARGATE_CUT_TEST_PASS: both halves of cut trains stop at their gates, and players are told where")
    if snapshots.prefix then log("STARGATE_CUT_REPLAY_PASS: " .. tostring(storage.snapshot)) end
  elseif game.tick > storage.start + TIMEOUT then
    fail("timed out after " .. #storage.failures .. " failures: " .. table.concat(waiting, ", "))
  end
end)
