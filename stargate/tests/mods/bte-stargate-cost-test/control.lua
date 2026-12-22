-- Travel energy cost: what a crossing costs, who pays, and what happens without enough energy, with
-- the wait setting off (the connection closes and cuts the train) and on (everyone waits). Steps run
-- in order, since the settings are shared by every gate. Each step acts, then waits for its `ready`.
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

---@param key string
---@param value number|boolean
local function set(key, value)
  call("change_setting", "travel-cost" .. key, value)
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 64}, 6)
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

-- A locomotive and `wagons` wagons of iron (5 t each) heading north for the gate at x 0, with the
-- given stops.
---@param s LuaSurface
---@param wagons integer
---@param stops string[]
---@param manual boolean?
---@return LuaEntity
local function train(s, wagons, stops, manual)
  local loco = assert(s.create_entity({name = "locomotive", position = {1, 31}, direction = defines.direction.north, force = "player"}))
  loco.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
  for i = 1, wagons do
    local wagon = assert(s.create_entity({name = "cargo-wagon", position = {1, 31 + 7 * i}, direction = defines.direction.north, force = "player"}))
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

---@class CostTest
---@field a LuaEntity
---@field b LuaEntity
---@field s LuaSurface
---@field t LuaSurface
---@field walker LuaEntity
---@field loco LuaEntity
---@field quote number
---@field a2 LuaEntity
---@field b2 LuaEntity
---@field m LuaSurface
---@field n LuaSurface
---@field c LuaEntity
---@field entry LuaEntity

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

---@type CostStep[]
local steps = {
  {name = "costs", act = function(d)
    local a = d.a
    expect("the cost is off by default", settings.global["bte-stargate-travel-cost"].value, 0)
    expect("waiting is off by default", settings.global["bte-stargate-travel-cost-wait"].value, false)
    local walker = assert(d.s.create_entity({name = "character", position = {20, 20}, force = "player"}))
    d.walker = walker
    ---@param entity LuaEntity
    ---@return number?
    local function quote(entity) return remote.call("bte-stargate", "travel_cost", a, entity) end
    expect("no quote without a destination", quote(walker), nil)
    expect("pairing", call("pair", a.unit_number, d.b.unit_number), true)
    expect("free while off", quote(walker), 0)
    local signals = call("state", a.unit_number).signals
    expect("no cost signals while off", signals.P + signals.W + signals.M, 0)
    set("", 100)
    near("a person", quote(walker), 10 * MJ, 1)
    walker.insert({name = "iron-plate", count = 1000})
    near("a person with a tonne of iron", quote(walker), 110 * MJ, 1)
    walker.clear_items_inside()
    walker.insert({name = "copper-plate", count = 100})
    near("another mod's item weight", quote(walker), 40 * MJ, 1)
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
    for name, weight in pairs({car = 0.7, tank = 4, spidertron = 3, ["small-biter"] = 0.1}) do
      local entity = assert(d.s.create_entity({name = name, position = {30, 30}, force = "player"}))
      near("an empty " .. name, quote(entity), weight * 100 * MJ, 1)
      entity.destroy()
    end
    signals = call("state", a.unit_number).signals
    expect("the signals", signals.P .. " " .. signals.W .. " " .. signals.M, "10 100 100")
    local rates = assert(remote.call("bte-stargate", "travel_rates", a))
    near("the rates", rates.person + rates.wagon + rates.tonne, 210 * MJ, 1)
    expect("no quote for another entity", remote.call("bte-stargate", "travel_cost", walker, walker), nil)
    expect("the interface version", remote.call("bte-stargate", "version"), 1)

    -- Modifiers multiply, are kept once, and are ignored when they answer nonsense.
    remote.call("bte-stargate", "add_travel_cost_modifier", "bte-stargate-cost-test", "triple")
    remote.call("bte-stargate", "add_travel_cost_modifier", "bte-stargate-cost-test", "triple")
    near("a modifier", quote(walker), 30 * MJ, 1)
    expect("the modifier's quote inside it", storage.inner, 10 * MJ)
    remote.call("bte-stargate", "add_travel_cost_modifier", "bte-stargate-cost-test", "nonsense")
    remote.call("bte-stargate", "add_travel_cost_modifier", "bte-stargate-cost-test", "missing")
    near("a modifier without a usable answer", quote(walker), 30 * MJ, 1)
    for _, method in pairs({"triple", "nonsense", "missing"}) do
      remote.call("bte-stargate", "remove_travel_cost_modifier", "bte-stargate-cost-test", method)
    end
    near("without modifiers", quote(walker), 10 * MJ, 1)

    -- A distance from another mod replaces the gate's own and is not rounded up to the plain rate.
    storage.km = 7500
    remote.call("bte-stargate", "set_travel_distance_source", "bte-stargate-cost-test", "away")
    near("half the distance", quote(walker), 5 * MJ, 1)
    near("the source's quote inside it", storage.inner, 10 * MJ, 1)
    ---@param km number?
    ---@param expected number
    local function at(km, expected)
      storage.km = km
      -- Set again, as a gate keeps its factor for a second.
      remote.call("bte-stargate", "set_travel_distance_source", "bte-stargate-cost-test", "away")
      near("a distance of " .. tostring(km), quote(walker), expected, 1)
    end
    at(45000, 30 * MJ)
    at(0, 0)
    at(nil, 10 * MJ)
    at(-1, 10 * MJ)
    at(math.huge, 10 * MJ)
    storage.km = 45000
    set("-distance", false)
    near("a distance source with distance switched off", quote(walker), 10 * MJ, 1)
    set("-distance", true)
    remote.call("bte-stargate", "remove_travel_distance_source", "another-mod", "away")
    near("only its own mod removes a source", quote(walker), 30 * MJ, 1)
    remote.call("bte-stargate", "remove_travel_distance_source", "bte-stargate-cost-test", "away")
    near("without a source", quote(walker), 10 * MJ, 1)

    if script.active_mods["space-age"] then
      ---@param from string
      ---@param to string
      ---@return number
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
        local cost = remote.call("bte-stargate", "travel_rates", one).tonne
        set("-distance", false)
        near("distance switched off", remote.call("bte-stargate", "travel_rates", one).tonne, 100 * MJ, 1)
        set("-distance", true)
        one.destroy({raise_destroy = true})
        two.destroy({raise_destroy = true})
        return cost
      end
      near("neighboring planets", between("vulcanus", "gleba"), 100 * MJ, 1)
      near("the long way to Aquilo", between("vulcanus", "aquilo"), 300 * MJ, 1)
    end
    connect(d.a, d.b)
  end, ready = open},

  {name = "a traveler pays", act = function(d)
    call("set_charge", d.a.unit_number, 5e9)
    d.walker.insert({name = "iron-plate", count = 2000})
    d.quote = assert(remote.call("bte-stargate", "travel_cost", d.a, d.walker))
    d.walker.teleport({1, 2.5})
  end, ready = function(d) return count(d.t, "character") == 1 end, check = function(d)
    near("taken once from the sender", spent(), d.quote, 25 * MJ)
    expect("the connection stays open", open(d), true)
    d.t.find_entities_filtered({name = "character"})[1].destroy()
  end},

  {name = "a full store drops into adaptive power", act = function(d)
    call("set_charge", d.a.unit_number, FULL)
  end, ready = function(d) return call("bank", d.a.unit_number).direct ~= nil end, check = function(d)
    expect("spending from it", call("spend", d.a.unit_number, 1e9), true)
    near("leaves the rest", call("charge", d.a.unit_number) * FULL, 9e9, 20 * MJ)
    expect("and it refills from the network", call("bank", d.a.unit_number).direct, nil)
  end},
  {name = "the store refills", act = function() end, ready = function(d)
    return call("bank", d.a.unit_number).direct ~= nil
  end, check = function(d) expect("still open", open(d), true) end},

  {name = "a train pays carriage by carriage", act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
    d.quote = train_cost(d.a, d.loco)
    call("set_charge", d.a.unit_number, 8e9)
  end, ready = function(d) return count(d.t, STOCK) == 4 and call("rail_transfers") == 0 end, check = function(d)
    near("the whole train was paid for once", spent(), d.quote, 60 * MJ)
    local cars = d.t.find_entities_filtered({name = STOCK})
    expect("it arrives coupled", #cars[1].train.carriages, 4)
    for _, car in pairs(cars) do car.destroy() end
  end},

  -- The locomotive and first wagon cost about 0.7 GJ. The second wagon needs 0.5 GJ more.
  {name = "running out cuts the train", act = function(d)
    d.loco = train(d.s, 4, {"cost A", "cost far"})
  end, ready = function(d)
    if not storage.low and call("rail_transfers") == 1 then
      storage.low = true
      call("set_charge", d.a.unit_number, 0.85e9)
    end
    return storage.low and not call("state", d.a.unit_number).open and call("rail_transfers") == 0
  end, check = function(d)
    expect("the reason", call("state", d.a.unit_number).last_shutdown.reason, "travel-energy")
    expect("the paid part arrives", count(d.t, STOCK), 2)
    expect("the unpaid wagon is lost, the rest stays", count(d.s, STOCK), 2)
    local rest = d.s.find_entities_filtered({name = STOCK})[1]
    expect("still coupled", #rest.train.carriages, 2)
    expect("and standing", rest.train.speed, 0)
    for _, s in pairs({d.s, d.t}) do
      for _, car in pairs(s.find_entities_filtered({name = STOCK})) do car.destroy() end
    end
  end},

  {name = "reopening", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "open again", act = function() end, ready = open},
  {name = "an unaffordable traveler closes the gate", act = function(d)
    d.walker = assert(d.s.create_entity({name = "character", position = {1, 9}, force = "player"}))
    d.walker.insert({name = "iron-plate", count = 2000})
    call("set_charge", d.a.unit_number, 0.1e9)
    d.walker.teleport({1, 2.5})
  end, ready = function(d) return not open(d) end, check = function(d)
    expect("the reason", call("state", d.a.unit_number).last_shutdown.reason, "travel-energy")
    expect("the traveler stays", d.walker.valid and d.walker.surface == d.s, true)
    expect("nobody arrives", count(d.t, "character"), 0)
    d.walker.teleport({20, 20})
    set("-wait", true)
  end},

  {name = "cooling down", act = function() end, ready = idle, check = function(d) connect(d.a, d.b) end},
  {name = "open to wait", act = function() end, ready = open},
  {name = "a traveler waits", hold = 1.1e9, held = first, act = function(d)
    d.walker.teleport({1, 2.5})
  end, ready = function() return age() > 120 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("the traveler has not left", d.walker.valid and d.walker.surface == d.s, true)
  end},
  {name = "and crosses with enough energy", hold = 1.3e9, held = first,
    act = function() end, ready = function(d) return count(d.t, "character") == 1 end, check = function(d)
      d.t.find_entities_filtered({name = "character"})[1].destroy()
    end},

  -- 0.2 GJ for the locomotive and 1.5 GJ for the wagons, and 1 GJ kept back.
  {name = "an automatic train waits", hold = 2.5e9, held = first, act = function(d)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return call("field", d.a.unit_number, "energy_needed") and age() > 500 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("nothing has crossed", count(d.t, STOCK), 0)
    expect("the train stands whole", d.loco.valid and #d.loco.train.carriages, 4)
    expect("the entry signal is closed", call("field", d.a.unit_number, "entry_open"), false)
    d.quote = train_cost(d.a, d.loco)
  end},
  {name = "and goes once there is enough", act = function(d)
    call("set_charge", d.a.unit_number, 2.9e9)
    storage.charge = 2.9e9
  end, ready = function(d) return count(d.t, STOCK) == 4 and call("rail_transfers") == 0 end, check = function(d)
    near("paid once, in advance", spent(), d.quote, 60 * MJ)
    expect("nothing waits any more", call("field", d.a.unit_number, "energy_needed"), nil)
    expect("the gate stays open", open(d), true)
    for _, car in pairs(d.t.find_entities_filtered({name = STOCK})) do car.destroy() end
  end},

  {name = "a train driven by hand waits", hold = 1.2e9, held = first, act = function(d)
    d.loco = train(d.s, 1, {}, true)
  end, ready = function() return age() > 300 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("it stands before the ring", d.loco.valid and d.loco.surface == d.s and #d.loco.train.carriages == 2, true)
    for _, car in pairs(d.s.find_entities_filtered({name = STOCK})) do car.destroy() end
  end},

  {name = "a train too heavy for any gate", act = function(d)
    set("", 10000)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return call("field", d.a.unit_number, "energy_needed") and age() > 500 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("the train waits", d.loco.valid and #d.loco.train.carriages, 4)
    set("", 0)
  end},
  {name = "goes when the cost is switched off", act = function() end, ready = function(d)
    return count(d.t, STOCK) == 4 and call("rail_transfers") == 0
  end, check = function(d)
    set("", 100)
    for _, car in pairs(d.t.find_entities_filtered({name = STOCK})) do car.destroy() end
  end},

  -- Planets that move: a train too heavy for the distance goes once the planets are close enough.
  {name = "a train waits for a shorter distance", act = function(d)
    storage.km = 1500000
    remote.call("bte-stargate", "set_travel_distance_source", "bte-stargate-cost-test", "away")
    call("set_charge", d.a.unit_number, FULL)
    d.loco = train(d.s, 3, {"cost A", "cost far"})
  end, ready = function(d) return call("field", d.a.unit_number, "energy_needed") and age() > 500 end, check = function(d)
    expect("the gate stays open", open(d), true)
    expect("the train waits", d.loco.valid and #d.loco.train.carriages, 4)
    storage.km = 15000
  end},
  {name = "and goes when the planets are close", act = function() end, ready = function(d)
    return count(d.t, STOCK) == 4 and call("rail_transfers") == 0
  end, check = function(d)
    remote.call("bte-stargate", "remove_travel_distance_source", "bte-stargate-cost-test", "away")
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
  {name = "a train coming out of one gate waits at the next", hold = 2e9, held = second, act = function(d)
    call("set_charge", d.a2.unit_number, FULL)
    d.loco = train(d.m, 13, {"cost A2", "cost B2", "cost end"})
  end, ready = function(d) return call("field", d.b2.unit_number, "energy_needed") and age() > 900 end, check = function(d)
    expect("some of it is still in transit", call("rail_transfers"), 1)
    expect("the second gate stays open", call("is_open", d.b2.unit_number), true)
    expect("nothing has reached the end", count(d.n, STOCK), 0)
    -- 200 MJ for the locomotive, 500 for each of 13 wagons, and the fuel.
    near("the whole train is counted", call("field", d.b2.unit_number, "energy_needed"), 6.7e9, 0.1e9)
  end},
  {name = "and arrives whole", act = function(d) call("set_charge", d.b2.unit_number, 9e9) end, ready = function(d)
    return count(d.n, STOCK) == 14 and call("rail_transfers") == 0
  end, check = function(d)
    expect("coupled", #d.n.find_entities_filtered({name = STOCK})[1].train.carriages, 14)
  end}
}

remote.add_interface("bte-stargate-cost-test", {
  ---@param crossing {gate:LuaEntity, destination:LuaEntity, distance:number?}
  ---@return number
  triple = function(crossing)
    expect("a modifier gets both gates", crossing.gate.name .. crossing.destination.name, GATE .. GATE)
    storage.inner = remote.call("bte-stargate", "travel_cost", crossing.gate, storage.data.walker)
    return 3
  end,
  ---@param crossing {gate:LuaEntity, destination:LuaEntity, distance:number?}
  ---@return number?
  away = function(crossing)
    local walker = storage.data.walker
    if walker.valid then storage.inner = remote.call("bte-stargate", "travel_cost", crossing.gate, walker) end
    return storage.km
  end,
  ---@return number
  nonsense = function() return -1 end
})

script.on_init(function()
  for _, technology in pairs(game.forces["player"].technologies) do technology.researched = true end
  local s, t, m, n = lab("cost-a"), lab("cost-b"), lab("cost-c"), lab("cost-d")
  local d = {s = s, t = t, m = m, n = n}
  -- The steps fill in the travelers and trains.
  ---@cast d CostTest
  d.a, d.b = gate(s, 0, "cost A", true), gate(t, 0, "cost B", true)
  straight(s, 1, 9, 101)
  straight(t, 1, 9, 191)
  assert(t.create_entity({name = "train-stop", position = {-1, 121}, direction = defines.direction.south, force = "player"})).backer_name = "cost far"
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
end)

script.on_event(defines.events.on_tick, function()
  ---@type CostTest
  local d = storage.data
  if storage.done then return end
  if not storage.acting then
    storage.step = storage.step + 1
    local step = steps[storage.step]
    if not step then
      storage.done = true
      log("STARGATE_COST_TEST_PASS: costs, modifiers, distance sources, travelers, cut trains, waiting, and chains")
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
      .. " needs " .. tostring(call("field", d.a.unit_number, "energy_needed")))
  end
end)
