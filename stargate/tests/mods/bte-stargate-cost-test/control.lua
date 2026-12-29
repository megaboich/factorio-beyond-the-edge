-- Travel energy cost: what a crossing costs, who pays, and how trains wait at the entry signal without
-- enough energy. Steps run in order, since the setting is shared by every gate. Each step acts, then
-- waits for its `ready`.
local GATE = "bte-stargate"
local TIMEOUT = 1500
-- Cost tests hold a gate at a charge its power supply would otherwise raise; charges here in joules.
local MJ, FULL = 1e6, 10e9

---@param message string
local function fail(message)
  error("STARGATE_COST_TEST_FAIL: " .. message)
end

---@param label string
---@param actual unknown
---@param expected unknown
local function expect(label, actual, expected)
  if actual ~= expected then
    fail(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

---@param label string
---@param actual number?
---@param expected number
---@param tolerance number
local function near(label, actual, expected, tolerance)
  if not actual or math.abs(actual - expected) > tolerance then
    fail(label .. ": expected about " .. expected .. ", got " .. tostring(actual))
  end
end

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param on boolean
local function set(on)
  call("change_setting", "travel-cost", on)
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 64}, 8)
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
---@param station boolean?
---@return LuaEntity
local function gate(s, x, name, station)
  local g = assert(s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true}))
  if station then call("set_station", g.unit_number, "single") end
  call("set_name", g.unit_number, name)
  s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
  local source = assert(s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"}))
  source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
  storage.ids[s.name .. g.position.x] = g.unit_number
  return g
end

-- Fills the sender at once instead of charging for 10 s.
---@param from LuaEntity
---@param to LuaEntity
local function connect(from, to)
  expect("pairing", call("pair", from.unit_number, to.unit_number), true)
  call("set_charge", from.unit_number, FULL)
  expect("activation", call("set_enabled", from.unit_number, true), true)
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

-- A second lane for a stacker: it leaves the track at x 1 to one side and runs south next to it.
-- Returns the lane's x.
---@param s LuaSurface
---@param from integer
---@param to integer
---@return number
local function siding(s, from, to)
  ---@type LuaRailEnd
  local tail
  for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
    local e = assert(s.find_entity("straight-rail", {1, from})).get_rail_end(way)
    if e.location.direction == defines.direction.south then tail = e end
  end
  -- Two curves away from the track, and two back.
  for _, turn in ipairs({1, 1, -1, -1}) do
    local best
    for _, extension in pairs(tail.get_rail_extensions("rail")) do
      if extension.goal.rail_layer == 0 and extension.goal.direction == (tail.location.direction + turn) % 16 then best = extension end
    end
    assert(best, "no curve for the siding")
    local built = assert(s.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"}))
    for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
      local e = built.get_rail_end(way)
      if e.location.direction == best.goal.direction then tail = e end
    end
  end
  local lane = tail.location.position.x
  straight(s, lane, tail.location.position.y + 1, to)
  return lane
end

-- A locomotive (2 t) and `wagons` wagons of iron (5 t each) heading north for the gate at x 0, with the
-- given stops. Its front starts about `y` tiles from the gate.
---@param s LuaSurface
---@param wagons integer
---@param stops string[]
---@param manual boolean?
---@param y number?
---@param x number?
---@return LuaEntity
local function train(s, wagons, stops, manual, y, x)
  x, y = x or 1, y or 31
  local loco = assert(s.create_entity({name = "locomotive", position = {x, y}, direction = defines.direction.north, force = "player"}))
  loco.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  for i = 1, wagons do
    local wagon = assert(s.create_entity({name = "cargo-wagon", position = {x, y + 7 * i}, direction = defines.direction.north, force = "player"}))
    wagon.insert({name = "iron-plate", count = 4000})
  end
  expect("the train is coupled", #loco.train.carriages, wagons + 1)
  local schedule = loco.train.get_schedule()
  for _, station in ipairs(stops) do
    schedule.add_record({station = station, wait_conditions = {{type = "inactivity", ticks = 600}}})
  end
  if manual then loco.train.speed = 0.3 else loco.train.manual_mode = false end
  return loco
end

---@param g LuaEntity
---@param car LuaEntity
---@return number
local function train_cost(g, car)
  local whole = car.train
  ---@cast whole -nil
  local cost = remote.call("bte-stargate", "train_travel_cost", g, whole)
  ---@cast cost -nil
  return cost
end

---@param s LuaSurface
---@param name string|string[]
---@return integer
local function count(s, name)
  return s.count_entities_filtered({name = name})
end
local STOCK = {"locomotive", "cargo-wagon"}
-- The chain signals of the stacker.
local CHAIN_Y = 74.5

---@class CostTest
---@field a LuaEntity
---@field b LuaEntity
---@field s LuaSurface
---@field t LuaSurface
---@field walker LuaEntity
---@field car LuaEntity
---@field passenger LuaEntity
---@field loco LuaEntity
---@field quote number
---@field a2 LuaEntity
---@field b2 LuaEntity
---@field m LuaSurface
---@field n LuaSurface
---@field c LuaEntity
---@field entry LuaEntity
---@field free_run integer
---@field lane number The second lane of the stacker.
---@field chains LuaEntity[]
---@field heavy LuaEntity
---@field left integer
---@field queued LuaEntity
---@field p LuaEntity
---@field q LuaEntity

---@class CostStep
---@field name string
---@field act fun(d:CostTest)
---@field ready fun(d:CostTest):boolean?
---@field check fun(d:CostTest)?
---@field hold number?
---@field held (fun(d:CostTest):LuaEntity)?

---@param d CostTest
---@return LuaEntity
local function first(d) return d.a end
---@param d CostTest
---@return LuaEntity
local function second(d) return d.b2 end

---@param d CostTest
---@return boolean
local function open(d) return call("is_open", d.a.unit_number) end

-- A closed gate opens again once it has cooled down and every crossing is over.
---@param d CostTest
---@return boolean
local function idle(d)
  return call("state", d.a.unit_number).cooldown == 0 and not call("state", d.a.unit_number).locked
end

-- Ticks since the step began.
---@return integer
local function age() return game.tick - storage.since end

-- The energy taken since the step began: every drop between two ticks beyond what the open gate's
-- upkeep can cause. The supply only ever adds.
---@return number
local function spent() return storage.spent end

---@param d CostTest
local function clear(d)
  for _, surface in pairs({d.s, d.t}) do
    for _, car in pairs(surface.find_entities_filtered({name = STOCK})) do car.destroy() end
  end
end

---@param d CostTest
---@return boolean
local function green(d) return call("field", d.a.unit_number, "entry_open") end
---@param d CostTest
---@return number?
local function needed(d)
  local refused = call("field", d.a.unit_number, "refused")
  return refused and refused.cost
end

---@param cars integer
---@return fun(d:CostTest):boolean
local function arrived(cars)
  return function(d) return count(d.t, STOCK) == cars and call("rail_transfers") == 0 end
end

---@param km number?
local function distance(km)
  storage.km = km
  -- Set again, as a gate keeps its factor for a second.
  remote.call("bte-stargate", "set_travel_distance_source", "bte-stargate-cost-test", "away")
end

-- Sends a train of 1.7 GJ at the reference distance to a gate that holds `charge`.
---@param charge number
---@return fun(d:CostTest)
local function approach(charge)
  return function(d)
    distance(15000)
    call("set_charge", d.a.unit_number, charge)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 181)
  end
end

-- Whether the gate has checked the train that reserved its entry signal.
---@param d CostTest
---@return boolean
local function let_through(d) return call("field", d.a.unit_number, "cleared") ~= nil end

-- What the interface reports about gate `g`.
---@param g LuaEntity
---@param force integer?
---@return StargateInfo
local function listed(g, force)
  for _, info in pairs(remote.call("bte-stargate", "get_gates", force)) do
    if info.gate == g then return info end
  end
  error("STARGATE_COST_TEST_FAIL: the gate is not listed")
end

-- The events since the last call, without those of other gates if `about` is given.
---@param event 'changed'|'connection-changed'|'traveler-crossed'|'train-crossed'
---@param about LuaEntity?
---@return StargateEvent[]
local function heard(event, about)
  local found, rest = {}, {}
  for _, entry in ipairs(storage.heard) do
    local of = entry.data.unit_number or entry.data.from_unit_number
    if entry.event == event and (not about or of == storage.ids[about.surface.name .. about.position.x]) then
      found[#found + 1] = entry.data
    else
      rest[#rest + 1] = entry
    end
  end
  storage.heard = rest
  return found
end

-- What happened, in order, such as "opening open".
---@param events StargateEvent[]
---@return string
local function changes(events)
  local list = {}
  for i, event in ipairs(events) do list[i] = event.change .. (event.reason and ":" .. event.reason or "") end
  return table.concat(list, " ")
end

-- The example in docs/mod-interface.md: a list of gates that only events keep up to date.
local function read_all()
  storage.known = {}
  for _, info in pairs(remote.call("bte-stargate", "get_gates")) do storage.known[info.gate.unit_number] = info end
end
---@param g LuaEntity?
---@param unit_number integer
local function read_one(g, unit_number)
  storage.known[unit_number] = g and remote.call("bte-stargate", "get_gate", g)
end

-- Compares that list with the gates themselves. A difference means that an event is missing.
local function compare_known()
  local gates, known = remote.call("bte-stargate", "get_gates"), storage.known
  expect("the number of known gates", table_size(known), #gates)
  for _, info in pairs(gates) do
    local mine = known[info.gate.unit_number]
    expect("a known gate", mine ~= nil, true)
    expect("its known name", mine.name, info.name)
    expect("its known destination", mine.destination, info.destination)
    local a, b = mine.connection or {}, info.connection or {}
    for _, key in pairs({"gate", "direction", "open", "closes_at"}) do expect("its known connection: " .. key, a[key], b[key]) end
  end
end

-- Whether a gate can be activated again.
---@param g LuaEntity
---@return boolean
local function rested(g)
  local state = call("state", g.unit_number)
  return state.cooldown == 0 and not state.locked
end

-- The one traveler or train that has crossed since the last call.
---@param event 'traveler-crossed'|'train-crossed'
---@param from LuaEntity
---@param to LuaEntity
---@return StargateEvent
local function crossed(event, from, to)
  local events = heard(event)
  expect("crossings", #events, 1)
  expect("from", events[1].from, from)
  expect("to", events[1].to, to)
  return events[1]
end

-- Checks both ends of the connection between the gates A and B.
---@param d CostTest
---@param open boolean
---@param from 'sending'|'two-way'
---@param to 'receiving'|'two-way'
local function connected(d, open, from, to)
  for _, side in pairs({{d.a, d.b, from}, {d.b, d.a, to}}) do
    local connection = listed(side[1]).connection
    expect("a connection is listed", connection ~= nil, true)
    ---@cast connection -nil
    expect("the connected gate", connection.gate, side[2])
    expect("the direction", connection.direction, side[3])
    expect("whether it is open", connection.open, open)
  end
end

---@type CostStep[]
local steps = {
  {name = "costs", act = function(d)
    local a = d.a
    local built = heard("changed", a)
    expect("a gate is built and named", changes(built), "built renamed")
    expect("the new gate", built[1].gate, a)
    expect("the new name", built[2].gate_name, "cost A")
    expect("the cost is off by default", settings.global["bte-stargate-travel-cost"].value, false)
    local walker = assert(d.s.create_entity({name = "character", position = {20, 20}, force = "player"}))
    d.walker = walker
    ---@param entity LuaEntity
    ---@return number?
    local function quote(entity) return remote.call("bte-stargate", "travel_cost", a, entity) end
    ---@return number
    local function signal() return call("state", a.unit_number).signals.M end
    expect("no quote without a destination", quote(walker), nil)
    expect("no destination", listed(a).destination, nil)
    expect("pairing", call("pair", a.unit_number, d.b.unit_number), true)
    expect("free while off", quote(walker), 0)
    expect("no cost signal while off", signal(), 0)
    set(true)
    near("a person", quote(walker), 50 * MJ, 1)
    walker.insert({name = "iron-plate", count = 1000})
    near("a person's inventory is free", quote(walker), 50 * MJ, 1)
    walker.clear_items_inside()
    local wagon = assert(d.s.create_entity({name = "cargo-wagon", position = {1, 41}, direction = defines.direction.north, force = "player"}))
    near("an empty wagon", quote(wagon), 100 * MJ, 1)
    wagon.insert({name = "iron-plate", count = 4000})
    near("a full wagon", quote(wagon), 500 * MJ, 1)
    near("a train", train_cost(a, wagon), 500 * MJ, 1)
    wagon.destroy()
    local tanker = assert(d.s.create_entity({name = "fluid-wagon", position = {1, 41}, direction = defines.direction.north, force = "player"}))
    tanker.insert_fluid({name = "water", amount = 50000})
    near("a full fluid wagon", quote(tanker), 600 * MJ, 1)
    tanker.destroy()
    local loco = assert(d.s.create_entity({name = "locomotive", position = {1, 41}, direction = defines.direction.north, force = "player"}))
    loco.insert({name = "coal", count = 150})
    near("a locomotive's fuel is free", quote(loco), 200 * MJ, 1)
    loco.destroy()
    local weights = {car = 1, tank = 2, spidertron = 2, ["small-biter"] = 0.5, ["small-spitter"] = 0.5, ["medium-biter"] = 0.5,
      ["big-biter"] = 1, ["behemoth-biter"] = 1}
    if script.active_mods["space-age"] then
      weights["small-wriggler-pentapod"], weights["medium-wriggler-pentapod"], weights["small-stomper-pentapod"] = 0.5, 1, 1
    end
    for name, tonnes in pairs(weights) do
      local entity = assert(d.s.create_entity({name = name, position = {30, 30}, force = "player"}))
      if entity.type ~= "unit" and entity.type ~= "spider-unit" then entity.insert({name = "iron-plate", count = 1000}) end
      near("a loaded " .. name, quote(entity), tonnes * 100 * MJ, 1)
      entity.destroy()
    end
    expect("the signal, before activation", signal(), 100)
    near("the cost of a tonne", remote.call("bte-stargate", "travel_cost_per_tonne", a), 100 * MJ, 1)
    expect("no quote for another entity", remote.call("bte-stargate", "travel_cost", walker, walker), nil)
    expect("the interface version", remote.call("bte-stargate", "version"), 1)

    -- Gates on one surface ignore a distance source; these two are not on planets, so it decides.
    storage.km = 7500
    remote.call("bte-stargate", "set_travel_distance_source", "bte-stargate-cost-test", "away")
    near("half the distance", quote(walker), 25 * MJ, 1)
    near("the source's quote inside it", storage.inner, 50 * MJ, 1)
    ---@param km number?
    ---@param expected number
    local function at(km, expected)
      distance(km)
      near("a distance of " .. tostring(km), quote(walker), expected, 1)
    end
    at(45000, 150 * MJ)
    at(0, 0)
    at(nil, 50 * MJ)
    at(-1, 50 * MJ)
    at(math.huge, 50 * MJ)
    at(45000, 150 * MJ)
    remote.call("bte-stargate", "remove_travel_distance_source", "another-mod", "away")
    near("only its own mod removes a source", quote(walker), 150 * MJ, 1)
    remote.call("bte-stargate", "remove_travel_distance_source", "bte-stargate-cost-test", "away")
    near("without a source", quote(walker), 50 * MJ, 1)

    if script.active_mods["space-age"] then
      ---@param from string
      ---@param to string
      ---@return number?
      local function between(from, to)
        local x = game.planets[from].create_surface()
        local y = game.planets[to].create_surface()
        for _, s in pairs({x, y}) do
          s.request_to_generate_chunks({0, 0}, 1)
          s.force_generate_chunk_requests()
        end
        local one = assert(x.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
        local two = assert(y.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
        call("pair", one.unit_number, two.unit_number)
        local cost = remote.call("bte-stargate", "travel_cost_per_tonne", one)
        one.destroy({raise_destroy = true})
        two.destroy({raise_destroy = true})
        return cost
      end
      near("neighboring planets", between("vulcanus", "gleba"), 100 * MJ, 1)
      near("the long way to Aquilo", between("vulcanus", "aquilo"), 300 * MJ, 1)
    end
    local player, enemy = game.forces["player"].index, game.forces["enemy"].index
    expect("every gate is listed", #remote.call("bte-stargate", "get_gates"), d.s.count_entities_filtered({name = GATE})
      + d.t.count_entities_filtered({name = GATE}) + 4)
    expect("those of one force", #remote.call("bte-stargate", "get_gates", player), #remote.call("bte-stargate", "get_gates"))
    expect("none of another", #remote.call("bte-stargate", "get_gates", enemy), 0)
    local info = listed(a, player)
    expect("the name", info.name, "cost A")
    expect("the destination", info.destination, d.b)
    expect("no connection yet", info.connection, nil)
    expect("the other gate has no destination of its own", listed(d.b).destination, nil)
    connect(d.a, d.b)
    connected(d, false, "sending", "receiving")
    expect("one gate alone", remote.call("bte-stargate", "get_gate", a).destination, d.b)
    expect("not for another entity", remote.call("bte-stargate", "get_gate", walker), nil)
    -- A handler that removes a gate as soon as it hears of it.
    storage.trap = true
    storage.trapped = assert(d.t.create_entity({name = GATE, position = {40, 0}, force = "player", raise_built = true})).unit_number
    game.forces["player"].technologies["bte-stargate-unlimited"].researched = false
  end, ready = open, check = function(d)
    connected(d, true, "sending", "receiving")
    local closing = listed(d.a).connection.closes_at
    expect("the end of the operating time", closing and closing > game.tick, true)
    game.forces["player"].technologies["bte-stargate-unlimited"].researched = true
    expect("the destination", changes(heard("changed", d.a)), "destination")
    local events = heard("connection-changed")
    expect("the connection opens", changes(events), "opening open")
    expect("from", events[2].from, d.a)
    expect("to", events[2].to, d.b)
    expect("one way", events[2].two_way, false)
    local rest = {}
    for _, event in ipairs(heard("changed")) do
      if event.unit_number == storage.trapped then rest[#rest + 1] = event end
    end
    expect("a gate that a handler removes", changes(rest), "built removed")
    expect("a removed gate has no entity", rest[2].gate, nil)
  end},

  {name = "a traveler pays", act = function(d)
    call("set_charge", d.a.unit_number, 5e9)
    d.walker.teleport({1, 2.5})
  end, ready = function(d) return count(d.t, "character") == 1 end, check = function(d)
    near("taken once from the sender", spent(), 50 * MJ, 25 * MJ)
    local walker = d.t.find_entities_filtered({name = "character"})[1]
    expect("who has crossed", crossed("traveler-crossed", d.a, d.b).entity, walker)
    walker.destroy()
  end},
  {name = "a small biter pays", act = function(d)
    d.s.create_entity({name = "small-biter", position = {1, 2.5}, force = "enemy"})
  end, ready = function(d) return count(d.t, "small-biter") == 1 end, check = function(d)
    near("taken once from the sender", spent(), 50 * MJ, 25 * MJ)
    crossed("traveler-crossed", d.a, d.b)
    d.t.find_entities_filtered({name = "small-biter"})[1].destroy()
  end},
  {name = "someone who cannot pay dies and the gate closes", act = function(d)
    -- Also when the opening burst is harmless.
    call("change_setting", "deadly-kawoosh", false)
    call("set_charge", d.a.unit_number, 20 * MJ)
    d.walker = assert(d.s.create_entity({name = "character", position = {1, 2.5}, force = "player"}))
  end, ready = function(d) return not open(d) and not d.walker.valid end, check = function(d)
    expect("nobody arrives", count(d.t, "character"), 0)
    expect("nobody has crossed", #heard("traveler-crossed"), 0)
    expect("the connection closes", changes(heard("connection-changed")), "closed:travel-energy")
    expect("the gate says why", call("state", d.a.unit_number).last_shutdown.reason, "travel-energy")
    call("change_setting", "deadly-kawoosh", true)
  end},
  {name = "it opens again after a death", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for a vehicle", act = function() end, ready = open},
  {name = "a vehicle that cannot pay dies with everyone in it", act = function(d)
    call("set_charge", d.a.unit_number, 40 * MJ)
    d.car = assert(d.s.create_entity({name = "spidertron", position = {1, 2.5}, force = "player"}))
    d.walker = assert(d.s.create_entity({name = "character", position = {12, 12}, force = "player"}))
    d.car.set_driver(d.walker)
    d.passenger = assert(d.s.create_entity({name = "character", position = {14, 12}, force = "player"}))
    d.car.set_passenger(d.passenger)
    expect("the passenger is in", d.passenger.vehicle, d.car)
  end, ready = function(d)
    return not open(d) and not d.walker.valid and not d.passenger.valid and not d.car.valid
  end, check = function(d)
    expect("nothing arrives", count(d.t, {"character", "spidertron"}), 0)
  end},
  {name = "it opens again", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the next steps", act = function() end, ready = open},

  {name = "a full store drops into adaptive power", act = function(d)
    call("set_charge", d.a.unit_number, FULL)
  end, ready = function(d) return green(d) and call("bank", d.a.unit_number).direct ~= nil end, check = function(d)
    call("spend", d.a.unit_number, 1e9)
    near("leaves the rest", call("charge", d.a.unit_number) * FULL, 9e9, 20 * MJ)
    expect("and it refills from the network", call("bank", d.a.unit_number).direct, nil)
  end},
  {name = "the store refills", act = function() end, ready = function(d)
    return green(d) and call("bank", d.a.unit_number).direct ~= nil
  end},

  {name = "a train enters a full gate", act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 181)
    d.quote = train_cost(d.a, d.loco)
    storage.train = d.loco.train.id
  end, ready = function() return call("rail_transfers") == 1 end, check = function(d) d.free_run = age() end},
  {name = "and pays once", act = function() end, ready = arrived(4), check = function(d)
    local whole = d.t.find_entities_filtered({name = STOCK})[1].train
    ---@cast whole -nil
    expect("it arrives coupled", #whole.carriages, 4)
    local event = crossed("train-crossed", d.a, d.b)
    expect("the train", event.train, whole)
    expect("its id before", event.old_train_id, storage.train)
    clear(d)
  end},
  -- 1.7 GJ for the train.
  {name = "a train enters a gate with just enough", hold = 1.75e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 181)
    near("the train's cost", train_cost(d.a, d.loco), 1.7e9, 1)
  end, ready = function(d)
    expect("the entry signal stays green", age() < 10 or green(d), true)
    expect("the train never stops", d.loco.valid and age() > 10 and d.loco.train.speed == 0, false)
    return call("rail_transfers") == 1
  end, check = function(d)
    log("cost run: full " .. d.free_run .. " ticks, just enough " .. age())
    near("it loses no time", age(), d.free_run, 3)
  end},
  {name = "and arrives", act = function() end, ready = arrived(4), check = clear},

  {name = "an automatic train waits at the signal", hold = 1.6e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 101)
  end, ready = function(d) return needed(d) and age() > 700 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("nothing has crossed", count(d.t, STOCK), 0)
    expect("the train stands whole", d.loco.valid and #d.loco.train.carriages, 4)
    expect("still automatic", d.loco.train.manual_mode, false)
    expect("at a signal", d.loco.train.state, defines.train_state.wait_signal)
    expect("the entry signal is closed", green(d), false)
    near("the gate knows the cost", needed(d), 1.7e9, 1)
  end},
  {name = "and goes once there is enough", act = function(d)
    call("set_charge", d.a.unit_number, 1.8e9)
    storage.charge = 1.8e9
  end, ready = arrived(4), check = function(d)
    near("each carriage has paid", spent(), 1.7e9, 80 * MJ)
    expect("nothing waits any more", needed(d), nil)
    expect("the gate stays open", open(d), true)
    clear(d)
  end},

  -- Someone else uses the energy after the train was let through.
  {name = "a train is let through", act = function(d)
    call("set_charge", d.a.unit_number, 1.8e9)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 101)
  end, ready = function() return call("rail_transfers") == 1 end, check = function(d)
    call("set_charge", d.a.unit_number, 0.3e9)
  end},
  {name = "and loses the wagon in the ring", act = function() end, ready = function(d)
    return not open(d) and count(d.t, STOCK) == 1 and call("rail_transfers") == 0
  end, check = function(d)
    expect("the locomotive has arrived", count(d.t, "locomotive"), 1)
    local left = d.s.find_entities_filtered({name = STOCK})
    expect("one wagon is lost and two stay behind", #left, 2)
    expect("coupled", #left[1].train.carriages, 2)
    expect("in manual mode", left[1].train.manual_mode, true)
    expect("the last connection says why", call("state", d.a.unit_number).last_shutdown.reason, "travel-energy")
    clear(d)
  end},
  {name = "it opens again after the loss", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the train driven by hand", act = function() end, ready = open},

  {name = "a train driven by hand is not stopped", hold = 0.05e9, held = first, act = function(d)
    d.loco = train(d.s, 1, {}, true, 13)
    d.walker = assert(d.s.create_entity({name = "character", position = {12, 12}, force = "player"}))
    d.loco.set_driver(d.walker)
  end, ready = function(d) return not open(d) and call("rail_transfers") == 0 and not d.walker.valid end, check = function(d)
    expect("the wagon stays behind", count(d.s, "cargo-wagon"), 1)
    expect("the locomotive is lost", count(d.s, "locomotive") + count(d.t, "locomotive"), 0)
    clear(d)
  end},
  {name = "it opens again after that", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for a train that is too heavy", act = function() end, ready = open},

  -- 9 times 1.7 GJ is more than any gate stores.
  {name = "a train too heavy for the store never goes", act = function(d)
    distance(135000)
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return needed(d) and age() > 900 end, check = function(d)
    expect("the train waits", d.loco.valid and #d.loco.train.carriages, 4)
    near("for its whole cost", needed(d), 15.3e9, 1)
    clear(d)
  end},
  {name = "the signal opens once it is gone", act = function() end, ready = green},

  -- Planets that move: a train goes once they are close enough.
  {name = "a train waits for a shorter distance", hold = 4e9, held = first, act = function(d)
    distance(45000)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return needed(d) and age() > 500 end, check = function(d)
    near("three times the cost", needed(d), 5.1e9, 1)
    storage.km = 60000
  end},
  {name = "the cost is worked out again every second", hold = 4e9, held = first, act = function() end,
    ready = function() return age() > 62 end, check = function(d)
    near("four times the cost", needed(d), 6.8e9, 1)
    storage.km = 15000
  end},
  {name = "and goes when the planets are close", hold = 4e9, held = first, act = function() end, ready = arrived(4), check = clear},

  -- The distance changes after the signal has let a train through. It pays the rate at the moment it starts
  -- to cross, for every carriage.
  {name = "a train is let through before the planets come closer", act = approach(5e9),
    ready = let_through, check = function() storage.km = 7500 end},
  {name = "and pays the lower cost", act = function() end, ready = arrived(4), check = function(d)
    near("half the cost", spent(), 0.85e9, 80 * MJ)
    clear(d)
  end},
  {name = "a train is let through before the planets move apart", act = approach(5e9),
    ready = let_through, check = function() storage.km = 30000 end},
  {name = "and pays the higher cost", act = function() end, ready = arrived(4), check = function(d)
    near("twice the cost", spent(), 3.4e9, 80 * MJ)
    clear(d)
  end},
  -- It cannot stop any more, so it pays the rate it was let through with.
  {name = "a train with just enough is let through before the planets move apart", act = approach(1.75e9),
    ready = let_through, check = function() distance(30000) end},
  {name = "and loses no wagon before the ring", act = function() end, ready = arrived(4), check = function(d)
    near("the cost at the signal", spent(), 1.7e9, 80 * MJ)
    expect("the gate stays open", open(d), true)
    clear(d)
  end},
  {name = "a train with just enough starts to cross", act = approach(1.75e9),
    ready = function() return call("rail_transfers") == 1 end, check = function(d)
    call("set_charge", d.a.unit_number, 1.72e9)
    storage.charge = 1.72e9
    distance(30000)
  end},
  {name = "and loses no wagon while the planets move apart", act = function() end, ready = arrived(4), check = function(d)
    near("the cost at the start", spent(), 1.7e9, 80 * MJ)
    expect("the gate stays open", open(d), true)
    clear(d)
    remote.call("bte-stargate", "remove_travel_distance_source", "bte-stargate-cost-test", "away")
  end},

  -- Two lanes with chain signals join before the gate. A train that is turned away stops at those, not
  -- at the entry signal, so it does not block the junction.
  {name = "a train leaves a stacker with a full store", act = function(d)
    d.chains = {}
    -- A second chain signal after the junction, and one signal on each side of a joint.
    for _, at in ipairs({{1, CHAIN_Y}, {d.lane, CHAIN_Y + 1}, {1, 25.5}}) do
      d.chains[#d.chains + 1] = assert(d.s.create_entity({name = "rail-chain-signal", position = {at[1] + 1.5, at[2]},
        direction = defines.direction.south, force = "player"}))
    end
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 181)
  end, ready = function() return call("rail_transfers") == 1 end, check = function(d) d.free_run = age() end},
  {name = "and arrives from the stacker", act = function() end, ready = arrived(4), check = clear},
  {name = "a train leaves a stacker with just enough", hold = 1.75e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 181)
  end, ready = function(d)
    expect("the train never stops", d.loco.valid and age() > 10 and d.loco.train.speed == 0, false)
    return call("rail_transfers") == 1
  end, check = function(d)
    log("cost run: stacker, full " .. d.free_run .. " ticks, just enough " .. age())
    near("it loses no time", age(), d.free_run, 3)
  end},
  {name = "and arrives from the stacker too", act = function() end, ready = arrived(4), check = clear},
  {name = "two trains wait in a stacker", hold = 0.3e9, held = first, act = function(d)
    d.loco = train(d.s, 1, {"cost A", "cost far"}, false, 101)
    d.heavy = train(d.s, 3, {"cost A", "cost far"}, false, 101, d.lane)
  end, ready = function(d)
    if age() > 10 and d.heavy.position.y > CHAIN_Y + 12 then
      expect("the other train drives on while the first is turned away", d.heavy.train.speed > 0, true)
    end
    return needed(d) and age() > 600
  end, check = function(d)
    -- They arrive almost together, the light one first.
    near("the gate waits for the first one", needed(d), 0.7e9, 1)
    expect("nothing has crossed", count(d.t, STOCK), 0)
    for _, loco in pairs({d.loco, d.heavy}) do
      expect("waits at its chain signal", loco.train.state, defines.train_state.wait_signal)
      expect("behind it", loco.position.y > CHAIN_Y, true)
    end
  end},
  {name = "enough for the lighter one only", hold = 1e9, held = first, act = function() end,
    ready = function() return age() > 200 end, check = function(d)
    expect("the heavier one still waits whole", d.heavy.valid and #d.heavy.train.carriages, 4)
  end},
  {name = "and one goes", hold = 1.75e9, held = first, act = function() end, ready = function(d)
    return count(d.t, STOCK) > 0 and call("rail_transfers") == 0
  end, check = function(d)
    -- The far station has one block, so the first train has to make room for the other.
    d.left = count(d.s, STOCK)
    expect("the other still waits whole", d.left == 2 or d.left == 4, true)
    for _, car in pairs(d.t.find_entities_filtered({name = STOCK})) do car.destroy() end
  end},
  {name = "then the other", hold = 1.75e9, held = first, act = function() end, ready = function(d)
    return arrived(d.left)(d)
  end, check = function(d)
    clear(d)
    d.chains[#d.chains + 1] = assert(d.s.create_entity({name = "rail-signal", position = {d.lane + 1.5, CHAIN_Y + 41},
      direction = defines.direction.south, force = "player"}))
  end},
  {name = "a light train waits in a stacker", hold = 0.3e9, held = first, act = function(d)
    d.loco = train(d.s, 1, {"cost A", "cost far"}, false, 101)
  end, ready = function(d) return needed(d) and d.loco.train.speed == 0 end, check = function(d)
    near("the gate waits for it", needed(d), 0.7e9, 1)
  end},
  {name = "two more queue in the other lane", hold = 0.3e9, held = first, act = function(d)
    d.heavy = train(d.s, 3, {"cost A", "cost far"}, false, 90, d.lane)
    d.queued = train(d.s, 1, {"cost A", "cost far"}, false, 131, d.lane)
  end, ready = function(d) return age() > 300 and d.heavy.train.speed == 0 and d.queued.train.speed == 0 end, check = function(d)
    expect("the queued train waits at its signal", d.queued.train.state, defines.train_state.wait_signal)
    near("the gate still waits for the light one", needed(d), 0.7e9, 1)
    -- With it gone, the next one tries and is turned away in turn.
    for _, car in pairs(d.loco.train.carriages) do car.destroy() end
  end},
  {name = "the next one is turned away while another stands behind it", hold = 0.3e9, held = first, act = function() end,
    ready = function() return age() > 200 end, check = function(d)
    near("the gate waits for it", needed(d), 1.7e9, 1)
    expect("the queued train still waits at its signal", d.queued.train.state, defines.train_state.wait_signal)
    clear(d)
    for _, signal in pairs(d.chains) do signal.destroy() end
    d.chains = {}
  end},

  -- The chain signal of the heavy train's lane is far back, so it reserves the way first, although the
  -- light train is much closer.
  {name = "a heavy train behind a light one in a longer lane", hold = 1e9, held = first, act = function(d)
    for _, at in ipairs({{1, CHAIN_Y}, {d.lane, 171.5}}) do
      d.chains[#d.chains + 1] = assert(d.s.create_entity({name = "rail-chain-signal", position = {at[1] + 1.5, at[2]},
        direction = defines.direction.south, force = "player"}))
    end
    d.loco = train(d.s, 1, {"cost A", "cost far"}, false, 125)
    d.heavy = train(d.s, 3, {"cost A", "cost far"}, false, 190, d.lane)
  end, ready = function() return age() > 700 end, check = function(d)
    expect("the heavy train does not cross for the price of the light one", d.heavy.valid and d.heavy.surface == d.s, true)
    near("the gate waits for the heavy one", needed(d), 1.7e9, 1)
    clear(d)
    for _, signal in pairs(d.chains) do signal.destroy() end
  end},

  -- The other way round: the heavy train is closer, but the light one has reserved the way.
  {name = "a light train behind a heavy one in a longer lane", hold = 1e9, held = first, act = function(d)
    d.chains = {}
    for _, at in ipairs({{1, CHAIN_Y}, {d.lane, 171.5}}) do
      d.chains[#d.chains + 1] = assert(d.s.create_entity({name = "rail-chain-signal", position = {at[1] + 1.5, at[2]},
        direction = defines.direction.south, force = "player"}))
    end
    d.loco = train(d.s, 1, {"cost A", "cost far"}, false, 190, d.lane)
    d.heavy = train(d.s, 3, {"cost A", "cost far"}, false, 125)
  end, ready = function(d) return age() > 900 and count(d.t, STOCK) == 2 and call("rail_transfers") == 0 end, check = function(d)
    expect("the heavy one waits", d.heavy.valid and #d.heavy.train.carriages, 4)
    clear(d)
    for _, signal in pairs(d.chains) do signal.destroy() end
  end},

  -- A train that already stands at the red signal starts to move as soon as the gate opens.
  {name = "the gate closes", act = function(d) call("set_enabled", d.a.unit_number, false) end, ready = idle},
  {name = "a locomotive waits for the gate to open", act = function(d)
    d.loco = train(d.s, 0, {"cost A", "cost far"})
  end, ready = function(d) return age() > 300 and d.loco.train.speed == 0 end, check = function(d)
    expect("at the signal", d.loco.train.state, defines.train_state.wait_signal)
    storage.stood = d.loco.position.y
    -- The front of a train at the entry signal is in reach of the burst.
    call("change_setting", "deadly-kawoosh", false)
    connect(d.a, d.b)
  end},
  {name = "the gate opens with too little for it", act = function() end, ready = function(d)
    if open(d) then
      call("set_charge", d.a.unit_number, 190 * MJ)
      storage.opened = storage.opened or game.tick
    end
    return storage.opened and game.tick - storage.opened > 300
  end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("nothing has crossed", d.loco.valid and count(d.t, STOCK), 0)
    log("cost run: a standing locomotive rolled " .. storage.stood - d.loco.position.y .. " tiles before it was turned away")
    near("the gate knows the cost", needed(d), 200 * MJ, 1)
    call("change_setting", "deadly-kawoosh", true)
    clear(d)
  end},

  -- A pack arrives in one scan. Each pays, the first that cannot dies, and the rest stay outside.
  {name = "a pack of biters closes the gate", act = function(d)
    call("set_charge", d.a.unit_number, 120 * MJ)
    for i = 0, 5 do
      d.s.create_entity({name = "small-biter", position = {-0.5 + i * 0.6, 2.5}, force = "enemy"})
    end
  end, ready = function(d) return not open(d) and age() > 400 end, check = function(d)
    local over, left = count(d.t, "small-biter"), count(d.s, "small-biter")
    log("cost run: of six biters " .. over .. " crossed and " .. left .. " stayed")
    expect("one died", over + left, 5)
    expect("some crossed", over >= 2, true)
    expect("nothing is left in transit", call("state", d.a.unit_number).outgoing or 0, 0)
    for _, surface in pairs({d.s, d.t}) do
      for _, biter in pairs(surface.find_entities_filtered({name = "small-biter"})) do biter.destroy() end
    end
  end},
  {name = "it opens again after the pack", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the long train", act = function() end, ready = open},

  -- After a normal shutdown, a started train goes on, on what the store has left.
  {name = "the gate is switched off under a train", act = function(d)
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 101)
  end, ready = function() return call("rail_transfers") == 1 end, check = function(d)
    call("set_enabled", d.a.unit_number, false)
  end},
  {name = "and it crosses on the rest", act = function() end, ready = arrived(4), check = function(d)
    near("it has paid", spent(), 1.7e9, 100 * MJ)
    clear(d)
  end},
  {name = "it opens again after the shutdown", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the next shutdown", act = function() end, ready = open},
  {name = "the gate is switched off under a train again", act = function(d)
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 3, {"cost A", "cost far"}, false, 101)
  end, ready = function() return call("rail_transfers") == 1 end, check = function(d)
    call("set_enabled", d.a.unit_number, false)
  end},
  {name = "and it is cut without energy", hold = 0.3e9, held = first, act = function() end, ready = function(d)
    return count(d.t, STOCK) == 1 and call("rail_transfers") == 0
  end, check = function(d)
    expect("one wagon is lost and two stay behind", count(d.s, STOCK), 2)
    clear(d)
  end},

  -- Two-way: each gate pays for what it sends, and either one can close the connection.
  {name = "a two-way connection opens", act = function() end, ready = idle, check = function(d)
    call("set_duplex", d.a.unit_number, true)
    call("set_charge", d.b.unit_number, FULL)
    connect(d.a, d.b)
  end},
  {name = "for travelers both ways", act = function() end, ready = function(d)
    return open(d) and call("is_open", d.b.unit_number)
  end, check = function(d) connected(d, true, "two-way", "two-way") end},
  {name = "the other gate pays for its own traveler", act = function(d)
    call("set_charge", d.a.unit_number, 5e9)
    call("set_charge", d.b.unit_number, 5e9)
    d.t.create_entity({name = "small-biter", position = {1, 2.5}, force = "enemy"})
  end, ready = function(d) return count(d.s, "small-biter") == 1 end, check = function(d)
    near("nothing from this one", spent(), 0, 25 * MJ)
    d.s.find_entities_filtered({name = "small-biter"})[1].destroy()
  end},
  {name = "a train goes in on one side", act = function(d)
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 8, {"cost A", "cost far"}, false, 101)
  end, ready = function(d) return count(d.s, STOCK) <= 6 end, check = function(d)
    call("set_charge", d.b.unit_number, 20 * MJ)
    d.t.create_entity({name = "small-biter", position = {1, 2.5}, force = "enemy"})
  end},
  {name = "and is cut when the other side runs out", act = function() end, ready = function(d)
    return not open(d) and call("rail_transfers") == 0
  end, check = function(d)
    local left, over = count(d.s, STOCK), count(d.t, STOCK)
    log("cost run: two-way cut, " .. left .. " left, " .. over .. " crossed")
    expect("some stay behind", left > 0, true)
    expect("those already through arrive", over >= 2, true)
    expect("at most one is lost", left + over >= 8, true)
    expect("the biter is dead or was run over", count(d.t, "small-biter") + count(d.s, "small-biter"), 0)
    clear(d)
  end},
  {name = "one way again", act = function() end, ready = idle, check = function(d)
    call("set_duplex", d.a.unit_number, false)
    connect(d.a, d.b)
  end},
  {name = "for the long train again", act = function() end, ready = open},

  -- Spidertrons jump in with a train that had just enough.
  {name = "a long train is let through", act = function(d)
    call("set_charge", d.a.unit_number, 4.3e9)
    d.loco = train(d.s, 8, {"cost A", "cost far"}, false, 101)
  end, ready = function(d)
    if call("rail_transfers") == 0 then call("set_charge", d.a.unit_number, 4.3e9) end
    return call("rail_transfers") == 1
  end, check = function(d)
    for i = 0, 4 do
      assert(d.s.create_entity({name = "spidertron", position = {-0.5 + i * 0.6, 2.5}, force = "player"}))
    end
  end},
  {name = "and Spidertrons cost it a wagon", act = function() end, ready = function(d)
    return not open(d) and call("rail_transfers") == 0 and age() > 300
  end, check = function(d)
    local left, over = count(d.s, STOCK), count(d.t, STOCK)
    log("cost run: Spidertrons: " .. left .. " carriages left, " .. over .. " crossed, " .. count(d.t, "spidertron") .. " Spidertrons crossed")
    expect("one carriage is lost", left + over, 8)
    expect("the Spidertrons have crossed", count(d.t, "spidertron"), 5)
    expect("because of the energy", call("state", d.a.unit_number).last_shutdown.reason, "travel-energy")
    for _, car in pairs(d.t.find_entities_filtered({name = "spidertron"})) do car.destroy() end
    clear(d)
  end},
  {name = "it opens again after the Spidertrons", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the power cut", act = function() end, ready = open},
  {name = "another long train is let through", act = function(d)
    d.loco = train(d.s, 8, {"cost A", "cost far"}, false, 101)
  end, ready = function(d)
    if call("rail_transfers") == 0 then call("set_charge", d.a.unit_number, 4.3e9) end
    return call("rail_transfers") == 1
  end, check = function(d)
    local source = d.s.find_entities_filtered({name = "bte-stargate-test-power"})[1]
    source.power_production, source.energy = 0, 0
  end},
  {name = "and a power cut costs it a wagon", act = function() end, ready = function(d)
    return not open(d) and call("rail_transfers") == 0 and age() > 300
  end, check = function(d)
    local left, over = count(d.s, STOCK), count(d.t, STOCK)
    log("cost run: power cut: " .. left .. " carriages left, " .. over .. " crossed, " .. call("state", d.a.unit_number).last_shutdown.reason)
    expect("some stay behind", left > 0, true)
    expect("one carriage is lost", left + over, 8)
    local source = d.s.find_entities_filtered({name = "bte-stargate-test-power"})[1]
    source.power_production, source.energy = 1e9, 1e10
    clear(d)
  end},
  {name = "it opens again with power", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "for the stacker again", act = function() end, ready = open},

  -- A train too heavy for any gate holds up the other lane, even with a full store.
  {name = "a train too heavy blocks a light one", act = function(d)
    d.chains = {}
    for _, at in ipairs({{1, CHAIN_Y}, {d.lane, CHAIN_Y + 1}}) do
      d.chains[#d.chains + 1] = assert(d.s.create_entity({name = "rail-chain-signal", position = {at[1] + 1.5, at[2]},
        direction = defines.direction.south, force = "player"}))
    end
    distance(135000)
    call("set_charge", d.a.unit_number, FULL)
    d.heavy = train(d.s, 3, {"cost A", "cost far"}, false, 101, d.lane)
  end, ready = function(d)
    if needed(d) and not storage.light then
      storage.light = true
      d.loco = train(d.s, 0, {"cost A", "cost far"}, false, 101)
    end
    return storage.light and age() > 900
  end, check = function(d)
    near("the gate waits for the heavy one", needed(d), 15.3e9, 1)
    expect("the light one waits too", d.loco.train.state, defines.train_state.wait_signal)
    expect("although it could be paid for", train_cost(d.a, d.loco) < call("charge", d.a.unit_number) * FULL, true)
    expect("nothing has crossed", count(d.t, STOCK), 0)
    for _, car in pairs(d.heavy.train.carriages) do car.destroy() end
  end},
  {name = "and the light one goes once it is gone", act = function() end, ready = arrived(1), check = function(d)
    clear(d)
    remote.call("bte-stargate", "remove_travel_distance_source", "bte-stargate-cost-test", "away")
  end},

  {name = "a train waits to be sent elsewhere", hold = 0.3e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far", "cost side"}, false, 101)
  end, ready = function(d) return needed(d) and age() > 400 end, check = function(d)
    expect("the signal is closed", green(d), false)
    d.loco.train.get_schedule().go_to_station(3)
  end},
  {name = "and frees the signal", hold = 0.3e9, held = first, act = function() end, ready = function(d)
    return d.loco.train.state == defines.train_state.wait_station
  end, check = function(d)
    expect("nothing is needed", needed(d), nil)
    expect("the signal is open", green(d), true)
    expect("the train is whole", #d.loco.train.carriages, 4)
    clear(d)
    for _, signal in pairs(d.chains) do signal.destroy() end
  end},

  -- How much a gate takes in while a long train crosses.
  {name = "nine carriages cross", act = function(d)
    call("set_charge", d.a.unit_number, 5e9)
    d.loco = train(d.s, 8, {"cost A", "cost far"}, false, 121)
  end, ready = function(d)
    if call("rail_transfers") == 1 and not storage.from then
      storage.from, storage.before = game.tick, call("charge", d.a.unit_number) * FULL
    end
    local tug = d.s.find_entities_filtered({name = "bte-stargate-tug"})[1]
    if tug and #tug.train.carriages > 1 then
      storage.tugged = true
      near("the hidden locomotive is free", train_cost(d.a, tug), 500 * MJ * (#tug.train.carriages - 1), 1)
    end
    return count(d.s, STOCK) == 0
  end, check = function(d)
    expect("a hidden locomotive has pushed", storage.tugged, true)
    local gained = call("charge", d.a.unit_number) * FULL - storage.before + 4.2e9
    log("cost run: nine carriages crossed in " .. game.tick - storage.from .. " ticks, the gate took in " .. gained / 1e9 .. " GJ")
  end},
  {name = "and arrive", act = function() end, ready = arrived(9), check = clear},

  {name = "a train waits again", hold = 0.3e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return needed(d) and age() > 400 end, check = function() set(false) end},
  {name = "and goes when the cost is switched off", hold = 0.3e9, held = first, act = function() end, ready = arrived(4), check = function(d)
    clear(d)
    expect("nothing is needed", needed(d), nil)
    set(true)
    connect(d.a2, d.entry)
  end},

  -- Two gates in a row: the train is still coming out of the first when it reaches the second.
  {name = "chain opens", act = function(d)
    expect("the second hop", call("pair", d.b2.unit_number, d.c.unit_number), true)
    call("set_charge", d.b2.unit_number, FULL)
    expect("opens", call("set_enabled", d.b2.unit_number, true), true)
  end, ready = function(d)
    return call("is_open", d.a2.unit_number) and call("is_open", d.b2.unit_number)
  end},
  {name = "a train coming out of one gate enters the next without waiting", act = function(d)
    call("set_charge", d.a2.unit_number, FULL)
    call("set_charge", d.b2.unit_number, FULL)
    d.loco = train(d.m, 13, {"cost A2", "cost B2", "cost end"})
    storage.train = d.loco.train.id
    heard("train-crossed")
  end, ready = function(d) return count(d.n, STOCK) == 14 and call("rail_transfers") == 0 end, check = function(d)
    expect("coupled", #d.n.find_entities_filtered({name = STOCK})[1].train.carriages, 14)
    -- Once, after the second gate.
    expect("the id before the first gate", crossed("train-crossed", d.b2, d.c).old_train_id, storage.train)
    for _, car in pairs(d.n.find_entities_filtered({name = STOCK})) do car.destroy() end
  end},
  {name = "and is cut there when the energy runs out", hold = 0.3e9, held = second, act = function(d)
    call("set_charge", d.a2.unit_number, FULL)
    d.loco = train(d.m, 13, {"cost A2", "cost B2", "cost end"})
  end, ready = function(d)
    return not call("is_open", d.b2.unit_number) and call("rail_transfers") == 0
  end, check = function(d)
    expect("only the locomotive has reached the end", count(d.n, STOCK), 1)
    log("cost run: chain cut, left " .. count(d.m, STOCK) .. " before and " .. count(d.b2.surface, STOCK) .. " between the gates")
    for _, surface in pairs({d.m, d.n, d.b2.surface}) do
      for _, car in pairs(surface.find_entities_filtered({name = STOCK})) do car.destroy() end
    end
  end},

  -- Events for other mods, on two gates of their own.
  {name = "a connection is switched off before it opens", act = function(d)
    d.p, d.q = gate(lab("cost-p"), 0, "cost P"), gate(lab("cost-q"), 0, "cost Q")
    heard("connection-changed")
    connect(d.p, d.q)
    call("set_enabled", d.p.unit_number, false)
  end, ready = function(d) return age() > 5 and rested(d.p) end, check = function(d)
    expect("it closes without having been open", changes(heard("connection-changed", d.p)), "opening closed:manual")
    connect(d.p, d.q)
  end},
  {name = "a connection for a vehicle", act = function() end, ready = function(d)
    return call("is_open", d.p.unit_number)
  end, check = function(d)
    heard("traveler-crossed")
    d.car = assert(d.p.surface.create_entity({name = "car", position = {1, 2.5}, force = "player"}))
    d.walker = assert(d.p.surface.create_entity({name = "character", position = {12, 12}, force = "player"}))
    d.car.set_driver(d.walker)
  end},
  {name = "a vehicle and its driver raise one event", act = function() end, ready = function(d)
    return count(d.q.surface, "car") == 1
  end, check = function(d)
    expect("the vehicle", crossed("traveler-crossed", d.p, d.q).entity, d.q.surface.find_entities_filtered({name = "car"})[1])
    call("set_enabled", d.p.unit_number, false)
  end},
  {name = "an open connection is switched off", act = function() end, ready = function(d)
    return age() > 5 and rested(d.p)
  end, check = function(d)
    expect("the connection", changes(heard("connection-changed", d.p)), "opening open closed:manual")
    call("set_duplex", d.p.unit_number, true)
    call("set_charge", d.q.unit_number, FULL)
    connect(d.p, d.q)
  end},
  {name = "a two-way connection", act = function() end, ready = function(d)
    return call("is_open", d.q.unit_number)
  end, check = function(d)
    local events = heard("connection-changed", d.p)
    expect("the connection", changes(events), "opening open")
    expect("two ways", events[1].two_way and events[2].two_way, true)
    heard("changed")
    storage.gone = d.q.unit_number
    d.q.destroy({raise_destroy = true})
  end},
  {name = "a connected gate is removed", act = function() end, ready = function(d)
    return age() > 5 and rested(d.p)
  end, check = function(d)
    local events = heard("connection-changed", d.p)
    expect("the connection", changes(events), "closed:lost")
    expect("the gate that is left", events[1].from, d.p)
    expect("the gate that is gone", events[1].to, nil)
    expect("its number", events[1].to_unit_number, storage.gone)
    expect("the other one loses its destination", changes(heard("changed", d.p)), "destination")
    local gone = heard("changed")
    expect("it is removed", changes(gone), "removed")
    expect("by number", gone[1].unit_number, storage.gone)
    expect("by name", gone[1].gate_name, "cost Q")
    call("set_duplex", d.p.unit_number, false)
    d.q = gate(lab("cost-r"), 0, "cost R")
    game.forces["player"].technologies["bte-stargate-unlimited"].researched = false
    connect(d.p, d.q)
  end},
  {name = "a connection with a time limit", act = function() end, ready = function(d)
    return call("is_open", d.p.unit_number)
  end, check = function(d)
    heard("connection-changed")
    call("elapsed", d.p.unit_number, 1e8)
    -- The test moves the start of the connection back, which no event reports.
    storage.blind = true
  end},
  {name = "and reaches it", act = function() end, ready = function(d)
    return age() > 5 and not call("is_open", d.p.unit_number)
  end, check = function(d)
    expect("the connection", changes(heard("connection-changed", d.p)), "closed:timeout")
    storage.blind = nil
    game.forces["player"].technologies["bte-stargate-unlimited"].researched = true
    -- The first gate has to cool down for a minute, so the other one sends.
    d.p, d.q = d.q, d.p
    connect(d.p, d.q)
  end},
  {name = "a connection to a surface", act = function() end, ready = function(d)
    return call("is_open", d.p.unit_number)
  end, check = function(d)
    heard("connection-changed")
    heard("changed")
    storage.gone = d.q.unit_number
    game.delete_surface(d.q.surface)
    -- The surface goes at the end of the tick.
    storage.blind = true
  end},
  {name = "that is deleted", act = function() end, ready = function(d) return age() > 5 and rested(d.p) end, check = function(d)
    storage.blind = nil
    local events = heard("connection-changed", d.p)
    expect("the connection", changes(events), "closed:lost")
    expect("the gate that is gone", events[1].to, nil)
    expect("the other one loses its destination", changes(heard("changed", d.p)), "destination")
    expect("the gate is removed", heard("changed")[1].unit_number, storage.gone)
    storage.gone = d.p.unit_number
    -- Another script removes a gate without telling anyone.
    d.p.destroy()
    storage.blind = true
  end},
  {name = "a gate that disappears silently", act = function() end, ready = function() return age() > 31 end, check = function()
    storage.blind = nil
    local events = heard("changed")
    expect("it is removed", changes(events), "removed")
    expect("the silent one", events[1].unit_number, storage.gone)
  end}
}

remote.add_interface("bte-stargate-cost-test", {
  ---@param crossing {gate:LuaEntity, destination:LuaEntity, distance:number?}
  ---@return number?
  away = function(crossing)
    local walker = storage.data.walker
    if walker.valid then storage.inner = remote.call("bte-stargate", "travel_cost", crossing.gate, walker) end
    return storage.km
  end
})

for _, event in pairs({"changed", "connection-changed", "traveler-crossed", "train-crossed"}) do
  script.on_event("bte-on-stargate-" .. event, function(data)
    ---@cast data StargateEvent
    storage.heard[#storage.heard + 1] = {event = event, data = data}
    if event == "changed" then
      read_one(data.gate, data.unit_number)
    elseif event == "connection-changed" then
      read_one(data.from, data.from_unit_number)
      read_one(data.to, data.to_unit_number)
    end
    if storage.trap and data.change == "built" and data.unit_number == storage.trapped then
      storage.trap = nil
      data.gate.destroy({raise_destroy = true})
      -- What a handler causes is raised one tick later.
      storage.blind = true
    elseif data.change == "removed" and data.unit_number == storage.trapped then
      storage.blind = nil
    end
  end)
end

script.on_init(function()
  storage.heard, storage.ids = {}, {}
  for _, technology in pairs(game.forces["player"].technologies) do technology.researched = true end
  local s, t, m, n = lab("cost-a"), lab("cost-b"), lab("cost-c"), lab("cost-d")
  local d = {s = s, t = t, m = m, n = n}
  -- The steps fill in the travelers and trains.
  ---@cast d CostTest
  d.a, d.b = gate(s, 0, "cost A", true), gate(t, 0, "cost B", true)
  straight(s, 1, 9, 221)
  d.lane = siding(s, 41, 221)
  straight(t, 1, 9, 191)
  assert(t.create_entity({name = "train-stop", position = {-1, 121}, direction = defines.direction.south, force = "player"})).backer_name = "cost far"
  assert(s.create_entity({name = "train-stop", position = {3, 31}, direction = defines.direction.north, force = "player"})).backer_name = "cost side"
  -- The chain: m (A2) to a loop on its own surface (B, then B2), then n (C).
  local mid = lab("cost-mid")
  d.a2 = gate(m, 0, "cost A2", true)
  straight(m, 1, 9, 141)
  d.entry = gate(mid, 0, "cost B1", true)
  d.b2 = gate(mid, loop(mid), "cost B2", true)
  d.c = gate(n, 0, "cost C", true)
  straight(n, 1, 9, 191)
  assert(n.create_entity({name = "train-stop", position = {-1, 151}, direction = defines.direction.south, force = "player"})).backer_name = "cost end"
  storage.data, storage.step = d, 0
  read_all()
end)

-- The game shows a "no path" alert one tick after a train loses its path (graphics probe).
script.on_event(defines.events.on_train_changed_state, function(event)
  if event.train.state == defines.train_state.no_path then storage.lost = {train = event.train, tick = game.tick} end
end)

script.on_event(defines.events.on_tick, function()
  ---@type CostTest
  local d = storage.data
  if storage.done then return end
  if not storage.blind then compare_known() end
  local lost = storage.lost
  if lost and game.tick > lost.tick then
    storage.lost = nil
    if lost.train.valid and lost.train.state == defines.train_state.no_path then
      fail("a train of " .. #lost.train.carriages .. " carriages lost its path")
    end
  end
  if not storage.acting then
    storage.step = storage.step + 1
    local step = steps[storage.step]
    if not step then
      storage.done = true
      log("STARGATE_COST_TEST_PASS: costs, distance sources, travelers, trains at the entry signal, chains, and events")
      return
    end
    storage.acting, storage.since, storage.spent, storage.charge = true, game.tick, 0, nil
    if step.hold then call("set_charge", step.held(d).unit_number, step.hold) end
    step.act(d)
    return
  end
  local step = steps[storage.step]
  if step.hold then
    call("set_charge", step.held(d).unit_number, step.hold)
  else
    local charge = call("charge", d.a.unit_number) * FULL
    -- An open gate's upkeep takes up to 17 MJ a tick from a store that is not refilled yet.
    local drop = (storage.charge or charge) - charge
    if drop > 20 * MJ then storage.spent = storage.spent + drop end
    storage.charge = charge
  end
  if step.ready(d) then
    log("cost step " .. storage.step .. " (" .. step.name .. ") after " .. age() .. " ticks")
    storage.acting = false
    if step.check then step.check(d) end
  elseif age() > TIMEOUT then
    fail(step.name .. ": timed out; gate " .. serpent.line(call("state", d.a.unit_number))
      .. " needs " .. tostring(needed(d)))
  end
end)
