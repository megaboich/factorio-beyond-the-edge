---@class StaffedTestTrain : LuaTrain
---@field front_stock LuaEntity
---@field back_stock LuaEntity

---@class GateTrialSpec
---@field id string|integer
---@field manual boolean?
---@field pressure boolean?
---@field wagons integer?
---@field pushed boolean?
---@field closed boolean?
---@field jam boolean?
---@field trackless boolean?
---@field skip boolean?
---@field unpowered boolean?
---@field approach boolean?
---@field pairs integer
---@field one_way boolean?
---@field curve boolean?
---@field trial boolean?

---@class GateTrial
---@field a LuaEntity
---@field b LuaEntity
---@field stop LuaEntity
---@field source LuaSurface?
---@field destination LuaSurface?
---@field stock LuaEntity[]?
---@field drivers LuaEntity[]?
---@field entered table<integer,integer>?
---@field arrived table<integer,integer>?
---@field wrecks integer?
---@field spread boolean?
---@field flames integer?
---@field site LuaSurface?
---@field follower LuaEntity?
---@field triggered integer?
---@field uncrossed boolean?
---@field lapsed string?
---@field cleared integer?
---@field closing integer?
---@field old_wrecks LuaEntity[]?
---@field spider LuaEntity?
---@field unit LuaEntity?
---@field legs GateTrial?
---@field cap LuaEntity?
---@field controls GateTestControls?
---@field inside LuaEntity?
---@field car LuaEntity?
---@field driver LuaEntity?
---@field safe LuaEntity?
---@field exposed LuaEntity?
---@field front LuaEntity?
---@field ghost LuaEntity?
---@field safe_ghost LuaEntity?
---@field aside LuaEntity?
---@field start integer?
---@field burst LuaRenderObject?
---@field south LuaEntity?
---@field north LuaEntity?
---@field reverse LuaEntity?
---@field veil LuaEntity?
---@field own table<integer,string>? What the burst destroys of the gate's own force, by unit number.
---@field lamp Color.struct?
---@field lamp_step number?
---@field tint string?
---@field tint_at integer?
---@field tints string?
---@field crossing integer?
---@field first LuaEntity?
---@field last LuaEntity?
---@field first_at integer?
---@field shocked LuaEntity?
---@field distant LuaEntity?
---@field unharmed LuaEntity?
---@field entering LuaEntity[]?
---@field beside LuaEntity?
---@field arrival integer?
---@field closed boolean?
---@field shut boolean?
---@field finished boolean?

---@class GateChain
---@field case GateTrialSpec
---@field departures LuaEntity[]
---@field surfaces LuaSurface[]
---@field both integer
---@field loco LuaEntity?
---@field rest LuaEntity?

-- Drives the Stargate construction flow in a headless save and fails loudly on the first deviation.
local SITE = "bte-stargate-construction-site"
local ASSEMBLING = "bte-stargate-assembling"
local GATE = "bte-stargate"
local Limbo = require("limbo")
local Receiving = require("receiving")
local Audit = require("audit")

---@param message string
local function fail(message)
  error("STARGATE_TEST_FAIL [" .. (storage.phase or "setup") .. "]: " .. message)
end

---@param label string
---@param actual unknown
---@param expected unknown
local function expect(label, actual, expected)
  if actual ~= expected then
    fail(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
  end
end

-- The power-sharing case (see its steps).
SHARE = {supply = 400e6, load = 300e6, gates = 3}
SHARE_TICKS = 900
-- The factory beside the direct-mode gates.
DIRECT_LOAD = 300e6
-- How long the factory is judged once direct gates are found short of power. The step that checks
-- waits 90 ticks after the cut, and the shortage is found within 60, so the window always fits.
-- The factory dips for about five ticks while the gates back off (seen: 0.91, 0.59, 0.73, 0.89,
-- 0.94, then full), so it is judged by when it recovers and by the energy lost, not by an average
-- that would depend on the window's length.
DIRECT_JUDGE_TICKS = 30
DIRECT_RECOVER_TICKS = 10
-- At most this many ticks of the factory's full draw may be lost in the dip (about 0.94 seen).
DIRECT_MAX_LOST_TICKS = 1.5

-- How much longer than its ticks a step with a `ready` check may wait for it.
STEP_GRACE_TICKS = 900

local function surface()
  return game.surfaces["nauvis"]
end

-- Exercise the runtime selector with a beam sink: only the first source and
-- final target matter, not the three random bends between them. Switch layouts
-- and interrupt charging without giving either endpoint an extra firing turn.
local arcs = require("__bte-stargate__/scripts/charge_arcs")
local function check_arc_cooldown()
  local first, last, segments, sounds, origin
  local record = {cx = 0, cy = 0, entity = {surface = surface()}, surface = {play_sound = function(spec)
    expect("bolt plays the amplified accumulator zap", spec.path, "bte-stargate-charge-zap")
    sounds, origin = sounds + 1, serpent.line(spec.position)
  end, create_entity = function(spec)
    segments = segments + 1
    first = first or serpent.line(spec.source_position)
    last = serpent.line(spec.target_position)
    return {valid = false}
  end}}
  -- This test double supplies only the surface calls used by the arc renderer.
  ---@cast record StargateRecord
  local used = {}
  for strike = 1, 150 do
    first, last, segments, sounds = nil, nil, 0, 0
    record.railway = ({"single", "right", "left"})[strike % 4]
    if strike % 7 == 0 then arcs.stop(record) end
    arcs.update(record, strike * 120, 0.9)
    expect("charge does not stall while locks cool down", segments, 4)
    expect("one snap per whole bolt", sounds, 1)
    expect("snap comes from the source lock", origin, first)
    for _, tip in ipairs({first, last}) do
      expect("neither end of a strike was used in the last two flashes", strike - (used[tip] or -2) > 2, true)
      used[tip] = strike
    end
  end
  arcs.stop(record)
end

---@param x number
---@return LuaEntity
local function build_site(x)
  local site = surface().create_entity({name = SITE, position = {x, 0}, force = "player", raise_built = true})
  if not site then
    fail("could not place a construction site at x=" .. x)
  end
  return assert(site)
end

-- The mod's render objects of one type ("rectangle") or showing one animation.
-- How many gates have lit lamps that show this color, or turn to it.
---@param tint string
---@return integer
local function lit_gates(tint)
  local count = 0
  for _, gate in pairs(game.surfaces["nauvis"].find_entities_filtered({name = "bte-stargate"})) do
    local lamps = remote.call("bte-stargate-test", "field", gate.unit_number, "lamps")
    if lamps and lamps.lit and lamps.tint == tint then count = count + 1 end
  end
  return count
end
---@return integer
local function red_bodies() return lit_gates("red") end

-- How many gate bodies stand unlit, with no power reaching them (the third picture of each layout).
local function dark_bodies()
  local count = 0
  for _, body in pairs(game.surfaces["nauvis"].find_entities_filtered({name = "bte-stargate-body"})) do
    if body.graphics_variation % 3 == 0 then
      count = count + 1
    end
  end
  return count
end

---@return integer
local function yellow_bodies() return lit_gates("yellow") end

---@param kind string
---@return integer
local function drawn(kind)
  local count = 0
  for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
    if object.type == kind or (object.type == "animation" and object.animation == kind)
        or (object.type == "sprite" and object.sprite == kind) then
      count = count + 1
    end
  end
  return count
end

-- on_tick reads the animation before the game advances it for display. The last advance
-- before expiry must leave it on the dim final frame, not back on the bright first one.
---@param object LuaRenderObject
---@param frames integer
local function check_splash_end(object, frames)
  local last = object.animation_frame + object.animation_speed * object.time_to_live
  expect(object.animation .. " fades without looping", math.floor(last + 1e-6), frames - 1)
end

---@param name string
---@return LuaEntity[]
local function entities(name)
  return surface().find_entities_filtered({name = name})
end

---@param item string?
---@return integer
local function ground_count(item)
  local total = 0
  for _, entity in pairs(surface().find_entities_filtered({name = "item-on-ground"})) do
    if entity.stack.name == item then
      total = total + entity.stack.count
    end
  end
  return total
end

-- The suite runs with Space Age and in the base game alone (BTE_VANILLA=1); Space Age-only checks
-- (Aquilo frost, pentapods, zero gravity) keep their steps, so timing stays the same, but do nothing.
local SPACE_AGE = script.active_mods["space-age"] ~= nil

-- The bill's bulk materials in slot order, each a whole number of stacks, then one spare slot.
local BILL = SPACE_AGE and {
  {"tungsten-plate", 250, 1, 5}, {"holmium-plate", 300, 6, 8}, {"superconductor", 200, 9, 9},
  {"supercapacitor", 200, 10, 11}
} or {
  {"steel-plate", 500, 1, 5}, {"low-density-structure", 200, 6, 9}, {"processing-unit", 200, 10, 11},
  {"accumulator", 100, 12, 13}
}
local TIMED = BILL[#BILL]
local SPARE = TIMED[4] + 1
local BULK = BILL[1][1]
-- A quality above normal, when the Quality mod is on.
local RARE = script.active_mods["quality"] and "rare" or "normal"
-- A spider-unit enemy, which only Space Age has.
local STRAFER = SPACE_AGE and "small-strafer-pentapod" or nil

-- Switching gates off while a long train is partway through: it still arrives in one piece. Each
-- case names the gates switched off and how many carriages have come out by then (0: as the
-- transfer starts; on_tick), and optionally a train driven by hand at that speed into the gate.
local MID_CASES = {
  {gates = {"a"}, at = 0, wagons = 8, from = 600},
  {gates = {"a"}, at = 3, wagons = 8, from = 600},
  {gates = {"a"}, at = 0, wagons = 8, from = 600, manual = 1.38},
  {gates = {"b"}, at = 2},
  {gates = {"a", "b"}, at = 3},
  -- No gate switched off: the train from a save that came out with its last two wagons loose. Its
  -- part already out, lighter than the whole train, drives itself away faster than the rest is fed.
  {gates = {}, at = 0, wagons = 6, from = 600, fuel = "rocket-fuel"},
}

---@param case {gates:string[],at:integer,from:number?,wagons:integer?,manual:number?,fuel:string?,cargo:string?}
local function start_mid(case)
  local fast = storage.fast
  remote.call("bte-stargate-test", "set_enabled", fast.a.unit_number, true)
  remote.call("bte-stargate-test", "set_enabled", fast.b.unit_number, true)
  fast.entry, fast.top, fast.close, fast.loco, fast.mid = nil, 0, false, fast.train(case.from or 370, nil, case.wagons or 4, case.cargo, case.fuel), case
  if case.manual then
    fast.loco.train.manual_mode = true
    fast.loco.train.speed = case.manual
  end
end

local function check_mid()
  local fast = storage.fast
  local cars = fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
  local case = serpent.line(fast.mid) .. " switched off"
  expect(case .. ": switched off partway through", fast.mid_closed, true)
  local whole = 1 + (fast.mid.wagons or 4)
  expect(case .. ": it arrives whole", #cars, whole)
  expect(case .. ": and coupled", cars[1] and #cars[1].train.carriages, whole)
  expect(case .. ": every carriage appears behind the veil (" .. tostring(fast.outside) .. ")", (fast.outside or 0) <= 3 + 0.5, true)
  for _, car in pairs(cars) do
    car.destroy()
  end
  fast.mid, fast.mid_closed, fast.seen, fast.outside = nil, nil, nil, nil
end

-- A long train through gates in a row: A to B, then B's track loops round into C, paired with D, and
-- so on for `pairs` pairs. Its head reaches each next gate while its tail is still coming out of the
-- one before. Cases: a locomotive leading; one pushing from the rear (`pushed`), so no locomotive
-- faces out ahead when the head reaches the next gate; a train driven by hand (`manual`); one whose
-- next stop is not the gate its track leads into (`skip`); and one meeting a closed gate (`closed`,
-- also in automatic mode further below). The last two jam (`jam`): what was still coming out of the gate before is wrecked. With `approach`
-- no gate comes before: the train runs south and round the U-turn into the first gate, its tail still
-- further north than its head (a save: it was taken only once almost stopped at the station).
---@type GateTrialSpec[]
local CHAIN_CASES = {
  {id = 1, pairs = 4, wagons = 30},
  {id = 2, pairs = 2, wagons = 14, pushed = true},
  {id = 3, pairs = 2, wagons = 14, manual = true},
  {id = 4, pairs = 2, wagons = 14, skip = true, jam = true},
  {id = 5, pairs = 2, wagons = 14, manual = true, closed = true, jam = true},
  {id = 6, pairs = 1, wagons = 20, approach = true},
  {id = 7, pairs = 3, wagons = 60, manual = true, pressure = true},
}

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param gate LuaEntity
---@return LuaEntity?
local function feed(gate)
  local s, p = gate.surface, gate.position
  s.create_entity({name = "substation", position = {p.x + 11, p.y - 6}, force = "player"})
  local supply = s.create_entity({name = "bte-stargate-test-power", position = {p.x + 14, p.y - 6}, force = "player"})
  supply.power_production, supply.electric_buffer_size, supply.energy = 1e9, 1e10, 1e10
  return supply
end

---@param g LuaEntity
---@param mode string?
---@return boolean,LocalisedString?
local function station(g, mode)
  if mode ~= "single" then call("set_duplex", g.unit_number, true) end
  return call("set_station", g.unit_number, mode)
end

---@param a LuaEntity
---@param b LuaEntity
---@param duplex boolean?
local function connect(a, b, duplex)
  expect("pair available", call("pair", a.unit_number, b.unit_number), true)
  if duplex then expect("enable duplex", call("set_duplex", a.unit_number, true), true) end
  expect("activate pair", call("set_enabled", a.unit_number, true), true)
end

---@param case GateTrialSpec
---@return GateTrial?
local function start_chain(case)
  ---@param name string
  ---@param y number?
  ---@param radius integer?
  ---@return LuaSurface
  local function lab(name, y, radius)
    local s = game.create_surface(name)
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({0, y}, radius)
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
  ---@return LuaEntity
  local function gate(s, x, mode)
    local g = assert(s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true}))
    station(g, case.one_way and "single" or mode)
    return g
  end
  ---@param s LuaSurface
  ---@param x number
  local function power(s, x)
    s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
    local source = s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
  end
  -- From the end of the track out of the gate at x 0, a U-turn: always the rail planner's sharpest
  -- turn to the east until the track heads north again, then north to a gate's edge. Returns that
  -- gate's x.
  ---@param s LuaSurface
  ---@return number
  local function loop(s)
    local end_y = case.curve and 9 or 21
    straight(s, 3, 9, end_y)
    local rail = assert(s.find_entity("straight-rail", {3, end_y}))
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
    straight(s, lane, case.curve and -121 or 9, tail.location.position.y - 1)
    -- The next gate's departure lane, on its right, is the new northbound track.
    return lane - 3
  end
  local length = case.pressure and 561 or case.trial and 121 or 401
  local surfaces = {lab("bte-test-chain-" .. case.id .. "-1", case.approach and 0 or length / 2, math.ceil(length / 64) + 1)}
  local first
  if case.approach then
    straight(surfaces[1], 3, -201, 7)
    local x = loop(surfaces[1])
    first = gate(surfaces[1], x, "right")
    power(surfaces[1], x + 22)
  else
    straight(surfaces[1], case.one_way and 1 or 3, 9, length)
    first = gate(surfaces[1], 0, "right")
    power(surfaces[1], 0)
  end
  local departures, previous = {first}, first
  for k = 2, case.pairs + 1 do
    local s = lab("bte-test-chain-" .. case.id .. "-" .. k, case.curve and 0 or 100, case.pressure and 15 or 6)
    surfaces[k] = s
    local arrival = gate(s, 0, not (case.trackless and k > case.pairs) and "left" or nil)
    if not case.unpowered then power(s, 0) end
    connect(previous, arrival)
    if case.trial then
      local x = case.curve and loop(s) + 5 or case.one_way and -1 or 1
      if not case.curve then straight(s, case.one_way and 1 or 3, 9, length) end
      local stop = s.create_entity({name = "train-stop", position = {x, case.curve and -81 or 111},
        direction = case.curve and defines.direction.north or defines.direction.south, force = "player"})
      stop.backer_name = s.name .. "-far"
      return {a = first, b = arrival, stop = assert(stop)}
    elseif k <= case.pairs then
      local x = loop(s)
      previous = gate(s, x, "right")
      power(s, x + 22)
      departures[#departures + 1] = previous
    else
      straight(s, 3, 9, length)
      s.create_entity({name = "train-stop", position = {1, length - 10}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-chain-far"
    end
  end
  storage.chain = {surfaces = surfaces, both = 0, case = case, departures = departures}
end

-- Releases the chain's train once every gate it goes through is open: fresh gates charge first, and a
-- train driven by hand is taken only by an open gate.
---@param chain GateChain
local function chain_train(chain)
  local case, surfaces, departures = chain.case, chain.surfaces, chain.departures
  for _, g in pairs(departures) do
    if not remote.call("bte-stargate-test", "is_open", g.unit_number) then
      return
    end
  end
  -- The locomotive leads, or with `pushed` pushes from the rear, facing the same way.
  local loco_at = case.pushed and case.wagons or 0
  local loco
  for k = 0, case.wagons do
    local car = surfaces[1].create_entity({name = k == loco_at and "locomotive" or "cargo-wagon",
      position = case.approach and {3, -50 - 7 * k} or {3, 90 + 7 * k},
      direction = case.approach and defines.direction.south or defines.direction.north, force = "player"})
    if k == loco_at then
      loco = car
    end
    -- The last wagon, which goes in last.
    chain.rest = car
  end
  ---@cast loco -nil
  loco.insert({name = "nuclear-fuel", count = 2})
  local schedule = loco.train.get_schedule()
  local stops = case.skip and {departures[1]} or departures
  for _, g in pairs(stops) do
    schedule.add_record({station = remote.call("bte-stargate-test", "station", g.unit_number).backer_name, wait_conditions = {}})
  end
  schedule.add_record({station = "bte-test-chain-far", wait_conditions = {{type = "time", ticks = 6000}}})
  schedule.go_to_station(1)
  loco.train.manual_mode = false
  if case.manual then
    loco.train.manual_mode = true
  end
  if case.closed then
    remote.call("bte-stargate-test", "set_enabled", departures[2].unit_number, false)
  end
  chain.loco = loco

end

local function check_chain()
  local chain = storage.chain
  storage.chain = nil
  local case = chain.case
  if case.pressure then remote.call("bte-stargate-test", "hog_slots", nil) end
  local stock = {type = {"locomotive", "cargo-wagon"}}
  local counts = {}
  for k, s in pairs(chain.surfaces) do
    counts[k] = s.count_entities_filtered(stock)
  end
  local last = chain.surfaces[#chain.surfaces]
  local cars = last.find_entities_filtered(stock)
  local name = "chain " .. case.id .. ": "
  log("STARGATE_TEST_INFO: " .. name .. "carriages per surface " .. serpent.line(counts) .. ", most transfers at once "
    .. chain.both .. ", still running " .. remote.call("bte-stargate-test", "rail_transfers"))
  expect(name .. "no transfer is left running", remote.call("bte-stargate-test", "rail_transfers"), 0)
  expect(name .. "nothing is left at the first gate", counts[1], 0)
  if case.jam then
    -- The next gate cannot take it: what was still coming out of the gate before is wrecked.
    expect(name .. "it stops at the next gate", counts[#counts], 0)
    expect(name .. "and some of it is wrecked", counts[2] < case.wagons + 1, true)
  else
    local whole = case.wagons + 1
    expect(name .. "it arrives whole through " .. case.pairs .. " gate pairs in a row", #cars, whole)
    expect(name .. "and coupled", cars[1] and #cars[1].train.carriages, whole)
    if case.approach then
      expect(name .. "it goes in at speed (" .. chain.entry .. "), not after braking almost to a stop", chain.entry > 0.15, true)
      -- A train of one locomotive and 20 wagons on nuclear fuel gains about 0.0008 a tick; the
      -- locomotive alone, once out, several times that.
      expect(name .. "it gains speed going in as the whole train would (" .. tostring(chain.gain) .. "), not as its locomotive alone",
        (chain.gain or 1) < 0.0015, true)
    else
      expect(name .. "its head went on through the next gate while its tail still came out of the one before",
        chain.both >= (case.pressure and 3 or math.min(case.pairs, 2)), true)
    end
    if not case.manual then
      local stop = cars[1] and (cars[1].train.station or cars[1].train.path_end_stop)
      expect(name .. "and it drives on to its stop", stop and stop.backer_name, "bte-test-chain-far")
    end
  end
  for _, s in pairs(chain.surfaces) do
    game.delete_surface(s)
  end
end

local ARTIFACTS = "bte-stargate-ancient-artifacts"
-- Sets the force's recorded total of what leads to the artifacts: scrap on Fulgora, or stone.
---@param force string
---@param count integer
local function set_mined(force, count)
  local where = SPACE_AGE and assert(game.planets["fulgora"].surface) or surface()
  game.forces[force].get_item_production_statistics(where).set_input_count(SPACE_AGE and "scrap" or "stone", count)
end

-- Each step runs once, `delay` ticks after the previous one; the mod checks its sites every 30 ticks.
-- The build lasts 240 ticks (helper data-final-fixes.lua) over six pictures, one every 40 ticks;
-- on_tick records each picture shown (storage.stages_seen).
local steps = {
  {1, function()
    surface().request_to_generate_chunks({30, 0}, 3)
    surface().force_generate_chunk_requests()
    for _, entity in pairs(surface().find_entities_filtered({area = {{-12, -12}, {70, 12}}})) do
      if entity.type ~= "character" then
        entity.destroy()
      end
    end
    local tiles = {}
    for x = -12, 70 do
      for y = -12, 12 do
        tiles[#tiles + 1] = {name = "concrete", position = {x, y}}
      end
    end
    surface().set_tiles(tiles)
    if SPACE_AGE then game.planets["fulgora"].create_surface() end
    set_mined("player", 9999)
    storage.site = build_site(0)
    local rival = game.create_force("bte-test-rival")
    local veteran = game.create_force("bte-test-veteran")
    veteran.technologies["bte-stargate-experimental-gates"].researched = true
    set_mined("bte-test-rival", 10000)
    call("rebuild")
    expect("adoption credits mining already recorded in the save", rival.technologies[ARTIFACTS].researched, true)
    expect("the artifacts alone do not unlock the kit", rival.recipes["bte-stargate-construction-kit"].enabled, false)
    expect("another force's discovery is not shared", game.forces["player"].technologies[ARTIFACTS].researched, false)
    expect("a force with the decryption gets the artifacts", veteran.technologies[ARTIFACTS].researched, true)
    game.merge_forces(veteran, "neutral")
    surface().create_entity({name = SITE, position = {20, 0}, force = rival, raise_built = true})
    expect("site reserves the slot against other forces", #entities(SITE), 1)
    local inventory = assert(storage.site.get_inventory(defines.inventory.chest))
    expect("slots (the bill, then 1 spare)", #inventory, SPARE)
    for _, material in pairs(BILL) do
      expect(material[1] .. " first slot filter", inventory.get_filter(material[3]).name, material[1])
      expect(material[1] .. " last slot filter", inventory.get_filter(material[4]).name, material[1])
    end
    expect("the spare slot is unfiltered", inventory.get_filter(SPARE), nil)
  end},

  -- A delivery cannot overshoot: every material's slots hold exactly its amount.
  {5, function()
    local site = storage.site
    -- The stray stack takes the spare slot first, so it cannot absorb any overshoot below.
    expect("a stray stack fits in the spare slot", site.insert({name = "iron-plate", count = 10}), 10)
    expect("only that one stray stack fits", site.insert({name = "copper-plate", count = 10}), 0)
    for _, material in pairs(BILL) do
      if material ~= TIMED then
        expect(material[1] .. " takes exactly the bill", site.insert({name = material[1], count = material[2] * 2}), material[2])
      end
    end
    site.health = site.max_health * 0.5
  end},

  {70, function()
    expect("9999 mined is not enough", game.forces["player"].technologies[ARTIFACTS].researched, false)
    set_mined("player", 10000)
    expect("an incomplete site waits", storage.site.valid, true)
    expect("an incomplete site builds nothing", #entities(ASSEMBLING) + #entities(GATE), 0)
    expect("the last material takes exactly the bill", storage.site.insert({name = TIMED[1], count = TIMED[2] * 2}), TIMED[2])
  end},

  {40, function()
    expect("the site is consumed", storage.site.valid, false)
    expect("no construction site remains", #entities(SITE), 0)
    local assembling = entities(ASSEMBLING)
    expect("one gate is under construction", #assembling, 1)
    expect("assembling position", assembling[1].position.x .. "," .. assembling[1].position.y, "0,0")
    expect("assembling gate cannot be mined", assembling[1].prototype.mineable_properties.minable, false)
    expect("health fraction carries over", math.abs(assembling[1].get_health_ratio() - 0.5) < 0.01, true)
    expect("first phase keeps the construction site picture", assembling[1].graphics_variation, 1)
    expect("the delivery is consumed, not spilled", ground_count(BULK), 0)
    expect("the stray stack is spilled", ground_count("iron-plate"), 10)
    expect("progress bar drawn", drawn("rectangle"), 2)
  end},

  {110, function()
    local force = game.forces["player"]
    expect("10000 mined finds the artifacts", force.technologies[ARTIFACTS].researched, true)
    expect("the kit waits for the decryption", force.recipes["bte-stargate-construction-kit"].enabled, false)
    force.technologies["bte-stargate-experimental-gates"].researched = true
    expect("the decryption unlocks the kit", force.recipes["bte-stargate-construction-kit"].enabled, true)
    expect("still under construction", #entities(ASSEMBLING), 1)
    expect("no gate yet", #entities(GATE), 0)
  end},

  {80, function()
    expect("still under construction", #entities(ASSEMBLING), 1)
    expect("still no gate", #entities(GATE), 0)
  end},

  {80, function()
    local seen = {}
    for stage in pairs(storage.stages_seen or {}) do
      seen[#seen + 1] = stage
    end
    table.sort(seen)
    expect("the assembling gate shows its six pictures in turn", table.concat(seen, ","), "1,2,3,4,5,6")
    expect("construction is over", #entities(ASSEMBLING), 0)
    local gates = entities(GATE)
    expect("one gate stands", #gates, 1)
    expect("gate position", gates[1].position.x .. "," .. gates[1].position.y, "0,0")
    expect("gate cannot be mined", gates[1].prototype.mineable_properties.minable, false)
    expect("health fraction carries over", math.abs(gates[1].get_health_ratio() - 0.5) < 0.01, true)
    expect("progress bar removed", drawn("rectangle"), 0)
    expect("the finished gate off the grid stands unlit", dark_bodies() .. " dark, " .. red_bodies() .. " red", "1 dark, 0 red")
    expect("global gate IDs begin at one", call("state", gates[1].unit_number).id, 1)
    surface().create_entity({name = SITE, position = {20, 0}, force = "player", raise_built = true})
    expect("second site is blocked without research", #entities(SITE), 0)
    if not SPACE_AGE then
      local world = game.create_surface("bte-test-second-world")
      world.generate_with_lab_tiles = true
      world.request_to_generate_chunks({0, 0}, 1)
      world.force_generate_chunk_requests()
      local first = assert(world.create_entity({name = SITE, position = {0, 0}, force = "player", raise_built = true}))
      expect("site on second world", first.valid, true)
      first.destroy({raise_destroy = true})
      local second = assert(world.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
      expect("IDs advance across surfaces", call("state", second.unit_number).id, 2)
      game.delete_surface(world)
    end
    game.forces["player"].technologies["bte-stargate-multiple-gates"].researched = true
    surface().create_entity({name = SITE, position = {20, 0}, force = "bte-test-rival", raise_built = true})
    expect("rival does not inherit owner's research", #entities(SITE), 0)
    gates[1].die()
    local freed = surface().create_entity({name = SITE, position = {20, 0}, force = "bte-test-rival", raise_built = true})
    expect("destruction frees a slot", freed and freed.valid, true)
    freed.destroy({raise_destroy = true})
    expect("a destroyed gate leaves no kit", ground_count("bte-stargate-construction-kit"), 0)
  end},

  -- The rails' 2x2 grid. The origin snaps to even coordinates, the building's centre is one tile
  -- south-east of it (boxes 14 wide from origin-6 to origin+8), so its edges are on rail cell edges and
  -- its rail beds, two tiles either side of the centre, are on rail positions. create_entity snaps by default.
  {5, function()
    local gate = surface().create_entity({name = GATE, position = {41, 3}, force = "player"})
    expect("a gate is placed", gate ~= nil, true)
    local x, y = gate.position.x, gate.position.y
    expect("the origin snaps to even coordinates", x % 2 == 0 and y % 2 == 0, true)
    expect("the gate snapped to the expected origin", x .. "," .. y, "42,4")
    for _, bed in pairs({-2, 2}) do
      expect("rail beds are on odd (rail) coordinates", (x + 1 + bed) % 2 == 1 and (y + 1) % 2 == 1, true)
    end
    ---@param rail_x number
    ---@param rail_y number
    ---@return boolean
    local function can_rail(rail_x, rail_y)
      return surface().can_place_entity({name = "straight-rail", position = {rail_x, rail_y}, direction = defines.direction.north, force = "player"})
    end
    -- The box runs x from origin-6 to origin+8 and y likewise: rails fit flush against it, not overlapping.
    expect("a rail fits flush against the east edge", can_rail(x + 9, y + 1), true)
    expect("a rail cannot overlap the east edge", can_rail(x + 7, y + 1), false)
    expect("a rail fits flush against the west edge", can_rail(x - 7, y + 1), true)
    expect("a rail cannot overlap the west edge", can_rail(x - 5, y + 1), false)
    expect("a rail fits flush against the north edge", can_rail(x + 1, y - 7), true)
    expect("a rail cannot overlap the north edge", can_rail(x + 1, y - 5), false)
    gate.destroy()
  end},

  -- Pairing, power, the on/off switch, the circuit condition, and player transfer. Gates A and B stand
  -- side by side at x 0 and 20 (origins), A powered by an electric energy interface on a substation.
  {5, function()
    local a = surface().create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
    local b = surface().create_entity({name = GATE, position = {20, 0}, force = "player", raise_built = true})
    expect("two gates placed", a ~= nil and b ~= nil, true)
    storage.a, storage.b = a, b
    local names = remote.call("bte-stargate-test", "state", a.unit_number)
    expect("a new gate gets a name", type(names.name) == "string" and #names.name > 0, true)
    local b_name = remote.call("bte-stargate-test", "state", b.unit_number).name
    expect("it is named after its planet (" .. names.name .. ")", names.name:match("^Nauvis gate %d+$") ~= nil, true)
    expect("gates on one planet get different numbers", b_name ~= names.name and b_name:match("^Nauvis gate %d+$") ~= nil, true)
    expect("an unpowered gate is silent", a.disabled_by_script, true)
    ---@param gate LuaEntity
    ---@param name string
    ---@return integer
    local function barriers(gate, name)
      local c = {x = gate.position.x + 1, y = gate.position.y + 1}
      return #surface().find_entities_filtered({name = name, area = {{c.x - 7, c.y - 7}, {c.x + 7, c.y + 7}}})
    end
    expect("uncharged gates off the grid stand unlit", dark_bodies() .. " dark, " .. red_bodies() .. " red", "2 dark, 0 red")
    -- A's centre is (1, 1) and its ring's plane y 3. Only the machinery is blocked.
    expect("blocks cover the west and east machinery", barriers(a, "bte-stargate-side-block"), 2)
    expect("a block covers the control cabinet", barriers(a, "bte-stargate-cabinet-block"), 1)
    expect("a block covers the capacitor rack", barriers(a, "bte-stargate-rack-block"), 1)
    local body = surface().find_entities_filtered({name = "bte-stargate-body"})
    expect("each gate has a body on its ring's line", #body == 2 and body[1].position.y == 3, true)
    expect("each gate draws its upper arc over spidertrons", #surface().find_entities_filtered({name = "bte-stargate-top"}), 2)
    local devices = surface().find_entities_filtered({name = "bte-stargate-devices"})
    expect("each gate's corner devices stand at its north edge", #devices == 2 and devices[1].position.y == -5.5, true)
    ---@param x number
    ---@param y number?
    ---@return boolean
    local function stands(x, y)
      local found = surface().find_non_colliding_position("character", {x, y}, 0.3, 0.05)
      return found ~= nil
    end
    expect("a character can stand behind the ring", stands(1, -2), true)
    expect("a character can stand in a closed gate's portal", stands(1, 3), true)
    expect("a character can stand at the lane's edge in the ring", stands(3.7, 3), true)
    expect("nobody stands in the capacitor banks", stands(6.5, -2), false)
    expect("nobody stands in a tower", stands(6.5, 3), false)
    expect("a car can stand behind the ring", surface().can_place_entity({name = "car", position = {1, -3}, force = "player"}), true)
    expect("a tank can stand in the lane through the ring", surface().can_place_entity({name = "tank", position = {1, 3}, force = "player"}), true)
    expect("a tank cannot stand in a tower", surface().can_place_entity({name = "tank", position = {6.5, 3}, force = "player"}), false)
    expect("a biter can stand in the lane through the ring", surface().can_place_entity({name = "small-biter", position = {1, 3}, force = "enemy"}), true)
    expect("a biter cannot stand in a tower", surface().can_place_entity({name = "small-biter", position = {6.5, 3}, force = "enemy"}), false)
    surface().create_entity({name = "substation", position = {-8, -6}, force = "player"})
    local source = surface().create_entity({name = "bte-stargate-test-power", position = {-10, -6}, force = "player"})
    source.power_production = 1e9
    source.electric_buffer_size = 1e10
    source.energy = 1e10
    storage.source = source
    expect("address is never reused", names.id, SPACE_AGE and 2 or 3)
    expect("unpaired gate refuses activation", call("set_enabled", a.unit_number, true), false)
    expect("station mode is locked before Stargate rail transit", remote.call("bte-stargate-test", "can_station", "player"), false)
    expect("duplex starts locked", call("set_duplex", a.unit_number, true), false)
    expect("set_station() refuses while locked", remote.call("bte-stargate-test", "set_station", a.unit_number, "single"), false)
    game.forces["player"].technologies["bte-stargate-experimental-gates"].researched = true
    connect(a, b)
    expect("a linked receiver cannot change its destination", call("pair", b.unit_number, a.unit_number), false)
    storage.safe = surface().create_entity({name = "character", position = {1, -4.25}, force = "player"})
    storage.exposed = surface().create_entity({name = "character", position = {2, -3.75}, force = "player"})
    -- The gate is centered at (1, 1). Check both sides of the steps in the rounded front.
    ---@param name string
    ---@param x number
    ---@param y number?
    ---@return LuaEntity?
    local function put(name, x, y) return surface().create_entity({name = name, position = {x, y}, force = "player"}) end
    storage.plume = {lamp = put("small-lamp", 1.5, 5.5), combinator = put("constant-combinator", -1.5, 5.5),
      shoulder = put("wooden-chest", -1.5, 8.5), side = put("wooden-chest", -2.5, 8.5),
      edge = put("wooden-chest", 3.5, 10.5), beyond = put("wooden-chest", 4.5, 10.5),
      tip = put("wooden-chest", 2.5, 11.5), end_row = put("wooden-chest", 0.5, 12.5),
      left = put("wooden-chest", -1.5, 11.5), right = put("wooden-chest", 3.5, 11.5)}
  end},

  {9, function()
    storage.opening_arc_probe = {early = 0, late = 0, discharge = 0}
    check_arc_cooldown()
    expect("the gate starts humming while it charges", storage.a.disabled_by_script, false)
    expect("the powered gate arcs across its closed ring while charging",
      surface().count_entities_filtered({type = "beam", area = {{-6,-6},{8,10}}}) > 0, true)
    expect("the unpowered partner does not arc",
      surface().count_entities_filtered({type = "beam", area = {{14,-6},{28,10}}}), 0)
  end},
  {41, function()
    local a = storage.a
    expect("a full bank must finish discharging before travel", remote.call("bte-stargate-test", "is_open", a.unit_number), false)
    local q = remote.call("bte-stargate-test", "charge", a.unit_number)
    expect("the ignition cost is paid gradually (" .. q .. ")", q > 0.4 and q < 0.9, true)
    expect("a discharging gate shows yellow lamps", yellow_bodies(), 1)
  end},
  {30, function()
    -- The first traveller in a save from before rail parking finds the smaller surface.
    local limbo = game.create_surface("bte-stargate-limbo", {width = 512, height = 512})
    limbo.generate_with_lab_tiles, limbo.always_day = true, true
  end},

  {220, function()
    local probe = storage.opening_arc_probe
    expect("the discharge strikes across the ring (" .. probe.discharge .. " arc segment ticks)", probe.discharge > 0, true)
    expect("no arcs while the veil forms", probe.early + probe.late, 0)
    expect("the settled veil has no arcs", surface().count_entities_filtered({name = "bte-stargate-charge-arc"}), 0)
    storage.opening_arc_probe = nil
    expect("rear two rows survive", storage.safe.valid, true)
    expect("behind the ring is lethal past the safe strip", storage.exposed.valid, false)
    storage.safe.destroy()
    -- From here on the burst is harmless, except in the tests about it. The crossing tests
    -- place travelers in its path while the gates open.
    call("harmless_kawoosh", true)
    local plume = storage.plume
    expect("lamps and combinators on the platform survive the burst", plume.lamp.valid and plume.combinator.valid, true)
    expect("the burst starts 6 tiles wide", not plume.shoulder.valid and plume.side.valid, true)
    expect("the third row is still 6 tiles wide", not plume.edge.valid and plume.beyond.valid, true)
    expect("the fourth row narrows to 4 tiles", not plume.tip.valid and plume.left.valid and plume.right.valid, true)
    expect("the fifth row in front of the gate is safe", plume.end_row.valid, true)
    for _, entity in pairs(plume) do
      if entity.valid then entity.destroy() end
    end
    storage.plume = nil
    for _, biter in pairs(surface().find_entities_filtered({name = "small-biter"})) do
      biter.destroy()
    end
    storage.pioneer = surface().create_entity({name = "character", position = {1, 3}, force = "player"})
  end},

  {100, function()
    expect("pioneer waits in limbo mid-jump", storage.pioneer.valid and storage.pioneer.surface.name, "bte-stargate-limbo")
    local limbo = storage.pioneer.surface
    local size = limbo.map_gen_settings
    expect("old limbo expanded for parking", size.width == 2048 and size.height == 2048, true)
    expect("limbo hidden from existing forces", game.forces["player"].get_surface_hidden(limbo), true)
    local newcomer = game.create_force("bte-test-limbo-newcomer")
    expect("limbo hidden from new forces", newcomer.get_surface_hidden(limbo), true)
    expect("one incoming traveller", call("state", storage.b.unit_number).signals.I, 1)
    call("set_enabled", storage.a.unit_number, false)
    expect("pair remains locked in limbo", call("pair", storage.a.unit_number, nil), false)
    expect("only sender cools down", call("state", storage.b.unit_number).cooldown, 0)
  end},

  {460, function()
    local pioneer = storage.pioneer
    storage.pioneer = nil
    expect("pioneer arrives at the selected gate after shutdown", pioneer.valid and pioneer.position.x > 15, true)
    pioneer.destroy()
    expect("station mode still waits for Stargate rail transit", remote.call("bte-stargate-test", "can_station", "player"), false)
    game.forces["player"].technologies["bte-stargate-rail-transit"].researched = true
    for _, key in ipairs({"circuit-control", "duplex", "double-track"}) do
      game.forces["player"].technologies["bte-stargate-" .. key].researched = true
    end
    expect("double tracks require two-way mode", call("set_station", storage.a.unit_number, "right"), false)
    expect("Stargate rail transit unlocks station mode", remote.call("bte-stargate-test", "can_station", "player"), true)
    local a, b = storage.a, storage.b
    remote.call("bte-stargate-test", "set_enabled", a.unit_number, false)
    remote.call("bte-stargate-test", "take_charge", a.unit_number)
    remote.call("bte-stargate-test", "set_enabled", a.unit_number, true)
    expect("pair() succeeds once unlocked", remote.call("bte-stargate-test", "pair", a.unit_number, b.unit_number), true)
    expect("selecting a destination leaves the other gate's selection alone", remote.call("bte-stargate-test", "state", b.unit_number).partner, nil)
    expect("a paired gate stays closed until charged", remote.call("bte-stargate-test", "is_open", a.unit_number), false)
    expect("each gate has a capacitor", #surface().find_entities_filtered({name = "bte-stargate-capacitor"}), 2)
  end},
  {6, function()
    expect("a powered gate short of charge shows red lights, its partner off the grid stands unlit",
      dark_bodies() .. " dark, " .. red_bodies() .. " red", "1 dark, 1 red")
    expect("the gates draw no power icons", drawn("utility/electricity_icon_unplugged") .. " " .. drawn("utility/electricity_icon"), "0 0")
  end},
  {294, function()
    local a, b = storage.a, storage.b
    expect("the charged gate is open", a.status, defines.entity_status.working)
    local capacitor = surface().find_entities_filtered({name = "bte-stargate-capacitor", position = {1, 1}})[1]
    expect("the capacitor never holds more than a few ticks of charge", capacitor.electric_buffer_size <= 1e9 / 60 * 3 + 1, true)
    expect("the capacitor draws as an ordinary consumer", capacitor.electric_interface_mode, defines.electric_interface_mode.secondary_input)
    expect("an unpowered gate does not charge", remote.call("bte-stargate-test", "charge", b.unit_number), 0)
    expect("the unpowered receiver hums with its open veil", b.status, defines.entity_status.working)
    expect("a receiving gate draws no power icon", drawn("utility/electricity_icon_unplugged") + drawn("utility/electricity_icon"), 0)
    expect("the unpowered receiver holds a receive-only veil", call("state", b.unit_number).receiving, "steady")
    expect("the open gate reports open", remote.call("bte-stargate-test", "is_open", a.unit_number), true)
    expect("a sending gate cannot add a station mid-connection", call("set_station", a.unit_number, "single"), false)
    expect("a receiver stays locked between arrivals", call("set_station", b.unit_number, "single"), false)
    -- The veil forms over 192 ticks before its companions take over.
    local veils = #surface().find_entities_filtered({name = {"bte-stargate-veil", "bte-stargate-veil-top"}})
    expect("both gates show their veil or their kawoosh", veils >= 4 or drawn("bte-stargate-kawoosh") == 2, true)
    -- The opening stops as the veil companions take over, so the two never draw together.
    expect("the veil and the kawoosh never overlap", veils >= 2 and drawn("bte-stargate-kawoosh") > 0, false)
    expect("both halves finish together", drawn("bte-stargate-kawoosh-back"), drawn("bte-stargate-kawoosh"))
    -- Headless runs have no player, so check where the portal sends a character rather than moving one.
    -- A's centre is (1, 1) and its ring two tiles south; B's centre is (21, 1).
    local to = assert(remote.call("bte-stargate-test", "destination", a.unit_number, 1, 3))
    expect("the portal sends to the partner's surface", to and to.surface, "nauvis")
    -- The receiver's veil is already open and barred, so arrivals step out past its south edge.
    expect("the portal sends past the receiving barrier (" .. serpent.line(to) .. ")", math.abs(to.x - 21) < 2 and math.abs(to.y - 4.75) < 0.2, true)
    expect("beside the portal sends nowhere", remote.call("bte-stargate-test", "destination", a.unit_number, 1, 5), nil)
    expect("well behind the ring sends nowhere", remote.call("bte-stargate-test", "destination", a.unit_number, 1, 1.9), nil)
    expect("just behind the ring sends too", remote.call("bte-stargate-test", "destination", a.unit_number, 1, 2.1) ~= nil, true)
    expect("the ring's edge by the side block sends too", remote.call("bte-stargate-test", "destination", a.unit_number, 3.9, 3) ~= nil, true)
    expect("off the portal's width sends nowhere", remote.call("bte-stargate-test", "destination", a.unit_number, 6, 3), nil)
    expect("receiver cannot change direction", call("set_duplex", b.unit_number, true), false)
  end},

  {10, function()
    expect("a switched-off receiving gate still receives", remote.call("bte-stargate-test", "is_open", storage.a.unit_number), true)
    local a = storage.a
    remote.call("bte-stargate-test", "set_enabled", a.unit_number, false)
    expect("switching off disables the gate", a.disabled_by_script, true)
    expect("cooldown prevents immediate restart", call("set_enabled", a.unit_number, true), false)
    call("write_condition_values", a.unit_number, {type = "virtual", name = "signal-X"}, 1, "0")
    local combinator = surface().create_entity({name = "constant-combinator", position = {-7, 6}, force = "player"})
    storage.combinator = combinator
    local wire = combinator.get_wire_connector(defines.wire_connector_id.circuit_red, true)
    expect("the combinator wires to the gate", wire.connect_to(a.get_wire_connector(defines.wire_connector_id.circuit_red, true)), true)
  end},

  {30, function()
    local a = storage.a
    expect("an idle gate waits for the activation condition", remote.call("bte-stargate-test", "is_open", a.unit_number), false)
    -- The veil dissolves: its own layers, still rippling, fade out with its light over 60 ticks.
    -- The receiver closes with its sender.
    expect("both ends fade their veil's back", drawn("bte-stargate-veil-fade-back"), 2)
    expect("both ends fade their veil's front", drawn("bte-stargate-veil-fade-front"), 2)
    local tint = 1
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-veil-fade-front" then tint = object.color.a end
    end
    expect("the fading veil is partly faded (" .. tint .. ")", tint < 1 and tint > 0, true)
    expect("the closed gate's veil is gone", #surface().find_entities_filtered({name = "bte-stargate-veil", position = {a.position.x + 1, a.position.y + 3}, radius = 0.5}), 0)
    storage.closed_charge = remote.call("bte-stargate-test", "charge", a.unit_number)
  end},

  {30, function()
    local a = storage.a
    -- The leak is 0.5 % of the charge a second: half a second loses 0.25 % of what it held.
    local lost = storage.closed_charge - remote.call("bte-stargate-test", "charge", a.unit_number)
    local expected = storage.closed_charge * (1 - math.exp(-0.0025))
    expect("a closed gate stops charging and leaks 0.5 % of its charge a second (" .. lost .. ")",
      storage.closed_charge > 0.01 and math.abs(lost - expected) < expected * 0.05, true)
    remote.call("bte-stargate-test", "set_keep_charged", a.unit_number, true)
  end},

  {30, function()
    local a = storage.a
    local charge = remote.call("bte-stargate-test", "charge", a.unit_number)
    expect("a closed gate set to keep charged tops up (" .. charge .. ")", charge > 0.99, true)
    expect("keeping a disengaged gate charged is silent", a.disabled_by_script, true)
    expect("the faded veil is gone", drawn("bte-stargate-veil-fade-back") + drawn("bte-stargate-veil-fade-front"), 0)
    remote.call("bte-stargate-test", "set_keep_charged", a.unit_number, false)
    local section = storage.combinator.get_or_create_control_behavior().get_section(1)
    section.set_slot(1, {value = {type = "virtual", name = "signal-X", quality = "normal"}, min = 1})
  end},

  {30, function()
    local a, b = storage.a, storage.b
    expect("re-enabling a precharged gate still delays transit", remote.call("bte-stargate-test", "is_open", a.unit_number), false)
    expect("a precharged gate hums during discharge", a.status, defines.entity_status.working)
    local charge = remote.call("bte-stargate-test", "charge", a.unit_number)
    expect("precharged gate spends about half its ignition cost in half a second (" .. charge .. ")", charge > 0.55 and charge < 0.75, true)
    storage.combinator.destroy()
  end},
  {100, function()
    -- The veil reaches y 5 over the middle of the apron. Check actual entry, not just the
    -- destination helper: the scan can reject a character inside the search area.
    storage.traveller = surface().create_entity({name = "character", position = {3.7, 4.1}, force = "player"})
    storage.bystander = surface().create_entity({name = "character", position = {2, 4.6}, force = "player"})
    expect("waiting traveller stays on the apron during formation", storage.traveller.surface.name, "nauvis")
    expect("both veils form before passage", drawn("bte-stargate-kawoosh"), 2)
    expect("the back of each forming veil plays with its burst", drawn("bte-stargate-kawoosh-back"), 2)
  end},
  -- The kawoosh forms the veil over 192 ticks.
  {132, function()
    local traveller = storage.traveller
    expect("the front of the portal takes a character even near the side", traveller.surface.name, "bte-stargate-limbo")
    expect("an arrival at an open receiver starts no second burst", drawn("bte-stargate-kawoosh"), 0)
    expect("a character just outside the portal stays on the apron", storage.bystander.surface.name, "nauvis")
    storage.bystander.destroy()
    expect("no ripple animation plays over the veil", drawn("bte-stargate-passage"), 0)
    -- Beside the eastern tower the rim curves up to y 4.25. The flash and light should sit
    -- inside that arc, rather than spilling over the bottom edge at the character's feet.
    local flash, light
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-traveller-splash" then
        check_splash_end(object, 12)
        flash = object.target.position
      end
      if object.type == "light" and object.sprite == "bte-stargate-traveller-tall" then light = object.target.position end
    end
    expect("the flash follows the curved rim at the side (" .. serpent.line(flash) .. ")",
      flash and math.abs(flash.x - 3.7) < 0.01 and flash.y > 2.5 and flash.y < 2.9, true)
    ---@cast flash -nil
    expect("the light and flash coincide", light and light.x == flash.x and light.y == flash.y, true)
  end},

  {142, function()
    local traveller = storage.traveller
    expect("arriving, the traveller is still out of the world", traveller.surface.name, "bte-stargate-limbo")
    local tall = 0
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "light" and object.sprite == "bte-stargate-traveller-tall" then
        expect("the character's oval light is about 6.4 tiles tall", math.abs(4 * object.scale - 6.4) < 0.1, true)
        tall = tall + 1
      end
    end
    expect("a tall glow the shape of a person shines where the traveller steps out", tall, 1)
  end},

  {60, function()
    local traveller = storage.traveller
    expect("the traveller arrives on the partner's surface", traveller.surface.name, "nauvis")
    expect("both veil layers cover the unpowered receiver on arrival", surface().count_entities_filtered({
      name = {"bte-stargate-veil", "bte-stargate-veil-top"}, position = {21, 3}, radius = 1}), 2)
    expect("the receiving veil cannot send", remote.call("bte-stargate-test", "is_open", storage.b.unit_number), false)
    local p = traveller.position
    -- It went in 2.7 tiles east of the centre, on its right, and comes out on its right, facing south.
    expect("the traveller arrives in front of the receiving veil (" .. serpent.line(p) .. ")", math.abs(p.x - 18.3) < 0.1 and p.y > 4.5 and p.y < 9, true)
  end},

  {80, function()
    local p = storage.traveller.position
    expect("the traveller runs 6.5 tiles from the lip and stops (" .. serpent.line(p) .. ")", p.y > 11 and p.y < 11.8, true)
    storage.traveller.destroy()
    for _, x in pairs({-1.2, 1, 3}) do
      surface().create_entity({name = "small-biter", position = {x, 3.5}, force = "player"})
    end
  end},

  -- B's centre is 20 tiles east of A's. The pack went in at -2.2, 0, and 2 from the centre. It has had about 8 ticks to walk south.
  {212, function()
    local pack = surface().find_entities_filtered({name = "small-biter", area = {{15, 3}, {27, 12}}})
    local columns = {}
    for i, unit in pairs(pack) do columns[i] = unit.position.x - 20 end
    table.sort(columns)
    expect("a pack comes out mirrored, as far apart as it went in (" .. serpent.line(columns) .. ")", #columns == 3 and math.abs(columns[1] + 1) < 0.4
      and math.abs(columns[2] - 1) < 0.4 and math.abs(columns[3] - 3.2) < 0.4, true)
    for _, unit in pairs(pack) do unit.destroy() end
  end},

  -- Vehicles and enemies, A to B on one surface. Every traveller triggers by its centre: a car hugging
  -- the east side block (x 3.2, side at 3.9 against the block at 4.0) goes; one parked just behind the
  -- zone (centre 1.8, bumper reaching 2.8 inside 2.0..4.5) stays. An enemy biter and a pentapod
  -- strafer (a spider-unit) in the portal go too, as clones.
  {5, function()
    storage.car = surface().create_entity({name = "car", position = {3.2, 3}, force = "player"})
    storage.parked = surface().create_entity({name = "car", position = {1, 1.8}, force = "player"})
    storage.car.insert({name = "coal", count = 7})
    surface().create_entity({name = "small-biter", position = {3, 3.5}, force = "enemy"})
    if STRAFER then
      surface().create_entity({name = STRAFER, position = {-1, 3.5}, force = "enemy"})
    end
  end},

  {10, function()
    expect("a car hugging the side block in the zone is in transit", storage.car.surface.name, "bte-stargate-limbo")
    expect("the car and enemies reuse the veil without replaying ignition", drawn("bte-stargate-kawoosh"), 0)
    expect("a car whose centre is outside the zone stays", storage.parked.surface.name, "nauvis")
    expect("a vehicle waits inactive", storage.car.active, false)
    local limbo = assert(game.get_surface("bte-stargate-limbo"))
    expect("the biter waits in limbo", limbo.count_entities_filtered({name = "small-biter"}), 1)
    if STRAFER then
      expect("the strafer waits in limbo", limbo.count_entities_filtered({name = STRAFER}), 1)
    end
    expect("the biter has left the portal", surface().count_entities_filtered({name = "small-biter", area = {{-6, -6}, {8, 8}}}), 0)
    for _, unit in pairs(limbo.find_entities_filtered({type = {"unit", "spider-unit"}})) do
      expect("units wait inactive", unit.active, false)
    end
  end},

  {30, function()
    local car = storage.car
    local p = car.position
    -- B's ring is at y 3; the car's box (1 tile from its centre) arrives clear of the zone's front, 4.5.
    -- It went in at the east side, so it comes out at the west side (x 19), next to the biter.
    expect("the car arrives in the partner's portal (" .. serpent.line(p) .. ")", math.abs(p.x - 19) < 1 and p.y > 2 and p.y < 12, true)
    expect("the car faces south", car.orientation, 0.5)
    expect("the car is active again", car.active, true)
    expect("the car keeps its fuel", car.get_item_count("coal"), 7)
    storage.car_arrival = p.y
  end, ready = function()
    -- Checked on the tick the car comes out: the gate may still be opening when it is placed,
    -- depending on the tick this part of the suite starts on.
    return storage.car.surface.name == "nauvis" and storage.car.position.x > 10
  end},

  {1, function()
    local stuck = {}
    for _, e in pairs(game.get_surface("bte-stargate-limbo").find_entities_filtered({type = {"car", "unit", "spider-unit"}})) do
      stuck[#stuck + 1] = e.name .. "@" .. serpent.line(e.position)
    end
    expect("limbo is empty (" .. table.concat(stuck, " ") .. ")", #stuck, 0)
    local near_b = {{15, 3}, {27, 16}}
    expect("the biter arrives in front of the partner", surface().count_entities_filtered({name = "small-biter", area = near_b}), 1)
    if STRAFER then
      expect("the strafer arrives in front of the partner", surface().count_entities_filtered({name = STRAFER, area = near_b}), 1)
    end
    -- Units are not held after arriving, so left alone they can wander back into an open gate.
    for _, unit in pairs(surface().find_entities_filtered({type = {"unit", "spider-unit"}})) do
      unit.destroy()
    end
  end, ready = function()
    -- Each enemy is frozen on the tick it stands in front of the partner: free, it could fight, die
    -- (a strafer leaves wrigglers), or walk back into an open gate, depending on timing.
    local near_b = {{15, 3}, {27, 16}}
    storage.unit_arrived = storage.unit_arrived or {}
    for _, unit in pairs(surface().find_entities_filtered({name = {"small-biter", STRAFER}, area = near_b})) do
      unit.disabled_by_script = true
      storage.unit_arrived[unit.name] = true
    end
    return game.get_surface("bte-stargate-limbo").count_entities_filtered({type = {"car", "unit", "spider-unit"}}) == 0
      and storage.unit_arrived["small-biter"] and (not STRAFER or storage.unit_arrived[STRAFER])
  end},

  {60, function()
    local p = storage.car.position
    expect("the car drives out of the ring (" .. serpent.line(p) .. ")", p.y > storage.car_arrival + 4, true)
    for _, entity in pairs(surface().find_entities_filtered({name = {"car", "small-biter", STRAFER}})) do
      entity.destroy()
    end
    -- Across surfaces: gate C on another surface, a tank with a driver and a passenger, and a
    -- spidertron with a driver and an old autopilot target.
    local far = game.create_surface("bte-test-far")
    far.generate_with_lab_tiles = true
    far.request_to_generate_chunks({0, 0}, 2)
    far.force_generate_chunk_requests()
    storage.c = far.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
    call("set_enabled", storage.a.unit_number, false)
    call("pair", storage.a.unit_number, storage.c.unit_number)
  end},
  {130, function()
    call("set_enabled", storage.a.unit_number, true)
  end},
  {300, function()
    local tank = surface().create_entity({name = "tank", position = {2.5, 3}, force = "player"})
    tank.insert({name = "coal", count = 9})
    storage.tank, storage.driver, storage.passenger = tank,
      surface().create_entity({name = "character", position = {8, 8}, force = "player"}),
      surface().create_entity({name = "character", position = {9, 8}, force = "player"})
    tank.set_driver(storage.driver)
    tank.set_passenger(storage.passenger)
    local spider = surface().create_entity({name = "spidertron", position = {-0.5, 3}, force = "player"})
    storage.pilot = surface().create_entity({name = "character", position = {10, 8}, force = "player"})
    spider.set_driver(storage.pilot)
    storage.spider = spider
  end},

  {212, function()
    local tank, spider = storage.tank, storage.spider
    expect("the tank crosses to the partner's surface", tank.surface.name, "bte-test-far")
    expect("its driver stays seated", tank.get_driver(), storage.driver)
    expect("its passenger stays seated", tank.get_passenger(), storage.passenger)
    expect("the crew is on the new surface", storage.driver.surface.name .. storage.passenger.surface.name, "bte-test-farbte-test-far")
    expect("the tank keeps its fuel", tank.get_item_count("coal"), 9)
    expect("the tank arrives in C's portal (" .. serpent.line(tank.position) .. ")", math.abs(tank.position.x - 1) < 2.5 and tank.position.y > 2, true)
    expect("the spidertron crosses too", spider.surface.name, "bte-test-far")
    expect("its driver stays seated", spider.get_driver(), storage.pilot)
    local flashes = 0
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-traveller-splash" then
        expect("a vehicle casts a round flash", object.x_scale, object.y_scale)
        check_splash_end(object, 12)
        flashes = flashes + 1
      end
    end
    expect("one flash each for the tank and Spidertron, including their crew", flashes, 2)
    local goal = spider.autopilot_destinations[1]
    expect("the spidertron walks 6.5 tiles south (" .. serpent.line(goal) .. ")",
      goal ~= nil and math.abs(goal.y - spider.position.y) <= 6.51 and goal.y > spider.position.y + 3, true)
    -- The hold after arriving covers only that traveller at that gate, until a second after it leaves the portal.
    local c_id = storage.c.unit_number
    local held = storage.c.surface.create_entity({name = "spidertron", position = {20, 20}, force = "player"})
    remote.call("bte-stargate-test", "mark_arrived", held, c_id)
    remote.call("bte-stargate-test", "mark_arrived", tank, c_id)
    expect("an arriving spidertron is not sent straight back through its gate", remote.call("bte-stargate-test", "can_enter", held, c_id), false)
    expect("it may enter another gate", remote.call("bte-stargate-test", "can_enter", held, storage.a.unit_number), true)
    local other = assert(storage.c.surface.create_entity({name = "spidertron", position = {30, 20}, force = "player"}))
    expect("another spidertron may enter that gate", remote.call("bte-stargate-test", "can_enter", other, c_id), true)
    other.destroy()
    expect("an arriving tank is held at that gate too", remote.call("bte-stargate-test", "can_enter", tank, c_id), false)
    storage.held_spider, storage.held_gate = held, c_id
    -- Any surface with a gate counts as visited, planet or not; the transit limbo never does.
    local listed = table.concat(remote.call("bte-stargate-test", "destinations", "player"), " ")
    expect("a surface without a planet is a destination (" .. listed .. ")", listed:find("bte-test-far", 1, true) ~= nil, true)
    expect("the limbo is not a destination", listed:find("bte-stargate-limbo", 1, true), nil)
    -- On a bounded surface the search stays inside the map: chunks past the edge are never charted,
    -- so once every chunk inside is charted there is nowhere unexplored left, and the traveller lands
    -- on the charted chunk farthest from spawn. A 64x64 room is the four chunks around 0,0; spawn is
    -- in chunk 0,0, so the farthest is -1,-1.
    local room = game.create_surface("bte-test-room", {width = 64, height = 64})
    room.generate_with_lab_tiles = true
    room.request_to_generate_chunks({0, 0}, 1)
    room.force_generate_chunk_requests()
    local spot = remote.call("bte-stargate-test", "random_location", "player", "bte-test-room", nil, {{-1, -1}, {-1, 0}, {0, -1}})
    expect("it lands in the one uncharted chunk inside the edge (" .. serpent.line(spot) .. ")",
      spot ~= nil and spot.x >= 0 and spot.x < 32 and spot.y >= 0 and spot.y < 32, true)
    local far = remote.call("bte-stargate-test", "random_location", "player", "bte-test-room", nil, {{-1, -1}, {-1, 0}, {0, -1}, {0, 0}})
    expect("a fully charted surface lands in its farthest chunk (" .. serpent.line(far) .. ")",
      far ~= nil and far.x >= -32 and far.x < 0 and far.y >= -32 and far.y < 0, true)
    expect("no chunk past the edge is a candidate",
      remote.call("bte-stargate-test", "uncharted_candidates", "player", "bte-test-room", {{-1, -1}, {-1, 0}, {0, -1}, {0, 0}}), 0)
    game.delete_surface(room)
    for _, entity in pairs({tank, spider, storage.driver, storage.passenger, storage.pilot}) do
      entity.destroy()
    end
    -- Sites cannot be built on zero-gravity surfaces, and a scripted zero-gravity gate refuses cars.
    local zero = game.create_surface("bte-test-zero-g")
    zero.generate_with_lab_tiles = true
    zero.request_to_generate_chunks({0, 0}, 2)
    zero.force_generate_chunk_requests()
    expect("construction site can be built on a planet",
      surface().can_place_entity({name = SITE, position = {60, 0}, force = "player", build_check_type = defines.build_check_type.manual}), true)
    if SPACE_AGE then
      zero.set_property("gravity", 0)
      expect("construction site cannot be built without gravity",
        zero.can_place_entity({name = SITE, position = {0, 0}, force = "player", build_check_type = defines.build_check_type.manual}), false)
    end
    storage.z = zero.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
    call("set_enabled", storage.a.unit_number, false)
  end},
  {60, function()
    connect(storage.a, storage.z)
  end},
  {300, function()
    -- Without Space Age there is no gravity condition, and the car would really travel.
    if SPACE_AGE then
      storage.car = surface().create_entity({name = "car", position = {1, 3}, force = "player"})
    end
  end},

  {20, function()
    if SPACE_AGE then
      expect("a car is refused by a surface without gravity", storage.car.surface.name, "nauvis")
      expect("a refused car does not start a receiving burst", drawn("bte-stargate-kawoosh"), 0)
      storage.car.destroy()
    end
    storage.c.destroy()
    storage.z.destroy({raise_destroy = true})
  end},
  -- A gate that a script destroys is removed at the start of the next tick.
  {2, function()
    remote.call("bte-stargate-test", "pair", storage.a.unit_number, storage.b.unit_number)
    local a, b = storage.a, storage.b
    b.die()
    local flames = 0
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-wreck-flame" then flames = flames + 1 end
    end
    expect("a destroyed closed gate leaves its footprint in flames", flames, 25)
    expect("losing the partner unpairs", remote.call("bte-stargate-test", "state", a.unit_number).partner, nil)
    -- With no partner it leads to the unexplored chunk closest to the spawn of a visited world.
    -- Headless runs do not chart, so the charted-spawn choice is untested here; the landing spot is.
    local to = remote.call("bte-stargate-test", "random_location", "player", "nauvis")
    local chunk = to and {x = math.floor(to.x / 32), y = math.floor(to.y / 32)}
    expect("a random destination is an unexplored chunk", chunk ~= nil and not game.forces["player"].is_chunk_charted(surface(), chunk), true)
    expect("it is the one nearest the spawn", chunk and math.abs(chunk.x) <= 1 and math.abs(chunk.y) <= 1, true)
    expect("an unpaired gate falls silent", a.disabled_by_script, true)
    a.destroy()
  end},

  {31, function()
    -- A traveller's glow and splash fade on their own, whatever happens to the gate.
    local left = {}
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      local glow = (object.type == "light" and object.sprite:find("^bte%-stargate%-traveller"))
        or (object.type == "animation" and object.animation == "bte-stargate-traveller-splash")
        -- The wreck's flames burn on for several seconds.
        or (object.type == "animation" and object.animation == "bte-stargate-wreck-flame")
        or (object.type == "light" and object.sprite == "utility/light_medium")
      if not glow then left[#left + 1] = object.type end
    end
    expect("gone gates leave no lights (" .. table.concat(left, " ") .. ")", #left, 0)
    expect("gone gates leave no barriers", #surface().find_entities_filtered({name = {"bte-stargate-capacitor", "bte-stargate-body", "bte-stargate-top", "bte-stargate-devices", "bte-stargate-veil", "bte-stargate-veil-top", "bte-stargate-side-block", "bte-stargate-cabinet-block", "bte-stargate-rack-block", "bte-stargate-receive-block"}}), 0)
  end},

  -- Gates charging beside a factory share its spare power: SHARE gates on a SUPPLY network with a
  -- LOAD (a machine-priority consumer). Their stores are emptied every tick so they keep asking.
  -- Over the last two thirds of SHARE_TICKS the factory must keep nearly all its power and the gates
  -- together take most of the spare. The case is the hardest modelled one: three gates and a 300 MW
  -- factory with 100 MW spare.
  {5, function()
    surface().create_entity({name = "substation", position = {52, 34}, force = "player"})
    local source = surface().create_entity({name = "bte-stargate-test-power", position = {50, 34}, force = "player"})
    source.power_production = SHARE.supply / 60
    source.electric_buffer_size = SHARE.supply / 60
    local load = surface().create_entity({name = "bte-stargate-test-load", position = {50, 36}, force = "player"})
    load.power_production = 0
    load.power_usage = SHARE.load / 60
    load.electric_buffer_size = SHARE.load / 60
    local gates = {}
    for index = 1, SHARE.gates do
      local gate = surface().create_entity({name = GATE, position = {44 + 16 * index, 40}, force = "player", raise_built = true})
      surface().create_entity({name = "substation", position = {44 + 16 * index - 8, 34}, force = "player"})
      -- Switched off so it never opens, but kept charging.
      remote.call("bte-stargate-test", "set_enabled", gate.unit_number, false)
      remote.call("bte-stargate-test", "set_keep_charged", gate.unit_number, true)
      gates[index] = gate
    end
    storage.share = {gates = gates, load = load, start = game.tick, fed = 0, got = 0, n = 0}
  end},

  {SHARE_TICKS, function()
    local share = storage.share
    local fed, used = share.fed / share.n, share.got / share.n * 60 / (SHARE.supply - SHARE.load)
    log(string.format("SHARE supply %d load %d gates %d: factory fed %.4f, lost %.1f MJ, gates use %.2f of spare",
      SHARE.supply / 1e6, SHARE.load / 1e6, SHARE.gates, fed, share.lost / 1e6, used))
    expect("the factory keeps its power beside charging gates (" .. fed .. ")", fed > 0.995, true)
    expect("the gates take most of the spare power (" .. used .. ")", used > 0.6 and used < 1.01, true)
    for _, gate in pairs(share.gates) do
      gate.destroy()
    end
    storage.share = nil
  end},

  -- Direct mode (scripts/power_bank.lua): two paired, open gates beside a 300 MW factory on a 3 GW
  -- supply hand their steady draw to the engine once full and fed for five seconds, and stay so;
  -- cutting the supply below the total sends them back to the adaptive request within a check, and
  -- the factory keeps its power.
  {5, function()
    local s = game.create_surface("bte-test-direct")
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({0, 0}, 3)
    s.force_generate_chunk_requests()
    s.create_entity({name = "substation", position = {-8, -6}, force = "player"})
    s.create_entity({name = "substation", position = {8, -6}, force = "player"})
    local source = s.create_entity({name = "bte-stargate-test-power", position = {0, -10}, force = "player"})
    source.power_production, source.electric_buffer_size = 3e9 / 60, 3e9 / 60
    local load = s.create_entity({name = "bte-stargate-test-load", position = {0, -8}, force = "player"})
    load.power_production, load.power_usage, load.electric_buffer_size = 0, DIRECT_LOAD / 60, DIRECT_LOAD / 60
    local a = assert(s.create_entity({name = GATE, position = {-8, 0}, force = "player", raise_built = true}))
    local b = assert(s.create_entity({name = GATE, position = {8, 0}, force = "player", raise_built = true}))
    connect(a, b, true)
    -- A surface with a global electric network (like a space platform) has no poles at all.
    local sg = game.create_surface("bte-test-direct-global")
    assert(sg)
    sg.generate_with_lab_tiles = true
    sg.request_to_generate_chunks({0, 0}, 2)
    sg.force_generate_chunk_requests()
    sg.create_global_electric_network()
    local gsource = sg.create_entity({name = "bte-stargate-test-power", position = {0, -10}, force = "player"})
    gsource.power_production, gsource.electric_buffer_size = 1e9 / 60, 1e9 / 60
    local ga = assert(sg.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    connect(ga, assert(sg.create_entity({name = GATE, position = {24, 0}, force = "player", raise_built = true})))
    local idle = assert(s.create_entity({name = GATE, position = {24, 0}, force = "player", raise_built = true}))
    remote.call("bte-stargate-test", "set_charge", idle.unit_number, 0.15e9)
    remote.call("bte-stargate-test", "set_enabled", idle.unit_number, false)
    storage.direct = {gates = {a, b, ga}, idle = idle, source = source, gsource = gsource, load = load, lost = 0, n = 0}
  end},
  {600, function()
    local direct = storage.direct
    for _, gate in pairs(direct.gates) do
      expect("an open gate fed in full goes direct", remote.call("bte-stargate-test", "bank", gate.unit_number).direct ~= nil, true)
      -- The window's figures: the test's 30 MW upkeep and the full 0.3 GJ store's 1.5 MW leak, and
      -- nothing left to charge.
      local flow = remote.call("bte-stargate-test", "power_flow", gate.unit_number)
      expect("the window shows the upkeep (" .. flow.upkeep .. ")", math.abs(flow.upkeep - 30e6) < 1e3, true)
      expect("the window shows the leak (" .. flow.leak .. ")", math.abs(flow.leak - 1.5e6) < 1e3, true)
      expect("the window shows no charging (" .. flow.charging .. ")", flow.charging < 1e3, true)
    end
    expect("direct and decaying switched-off gates leave the per-tick active set",
      remote.call("bte-stargate-test", "active_gates"), 0)
    local idle_charge = remote.call("bte-stargate-test", "charge", direct.idle.unit_number)
    local expected_idle = 0.5 * math.exp(-0.005 * 10)
    expect("a switched-off gate decays analytically while asleep (" .. idle_charge .. ")",
      math.abs(idle_charge - expected_idle) < 0.002, true)
    -- The factory and the gates' upkeep (about 66 MW with the test's figures) on 330 MW.
    direct.source.power_production, direct.source.electric_buffer_size = 330e6 / 60, 330e6 / 60
    direct.gsource.power_production, direct.gsource.electric_buffer_size = 10e6 / 60, 10e6 / 60
    direct.cut, direct.cut_tick = true, game.tick
  end},
  {90, function()
    local direct = storage.direct
    for _, gate in pairs(direct.gates) do
      local bank = remote.call("bte-stargate-test", "bank", gate.unit_number)
      expect("a direct gate short of power returns to the adaptive request", bank.direct, nil)
      expect("its shortfall comes out of the store", bank.charge < 0.3e9 * 0.999, true)
    end
    expect("gates short of power rejoin the per-tick active set", remote.call("bte-stargate-test", "active_gates"), #direct.gates)
    expect("the factory is judged over the whole window", direct.n, DIRECT_JUDGE_TICKS)
    expect("the factory is fully fed again soon after the gates back off (short until +" .. tostring(direct.last_short) .. ")",
      (direct.last_short or 0) < DIRECT_RECOVER_TICKS, true)
    expect("the factory loses little while the gates back off (" .. direct.lost .. " ticks of its draw)",
      direct.lost < DIRECT_MAX_LOST_TICKS, true)
    for _, gate in pairs(direct.gates) do
      gate.destroy()
    end
    direct.idle.destroy()
    storage.direct = nil
  end, ready = function()
    -- The check that finds the shortage can come more than 60 ticks after the cut.
    return storage.direct.n >= DIRECT_JUDGE_TICKS
  end},

  -- A train sent towards a partner with no track beyond its own: the locomotive comes out and stops
  -- at the partner's edge; the wagon behind it, not yet out of the ring, and the last wagon are
  -- smashed, and the last one's driver lands beside the arrival lane, towards the gate's centre.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 0}, 3)
      s.force_generate_chunk_requests()
      return s
    end
    local ca, cb = lab("bte-test-crash-a"), lab("bte-test-crash-b")
    local a = assert(ca.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local b = assert(cb.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    ca.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local source = ca.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    feed(b)
    station(a, "right")
    station(b, "left")
    connect(a, b)
    for y = 9, 41, 2 do
      ca.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
    end
    ca.create_entity({name = "locomotive", position = {3, 22}, direction = defines.direction.north, force = "player"})
    ca.create_entity({name = "cargo-wagon", position = {3, 29}, direction = defines.direction.north, force = "player"})
    local wagon = assert(ca.create_entity({name = "cargo-wagon", position = {3, 36}, direction = defines.direction.north, force = "player"}))
    storage.crash_driver = ca.create_entity({name = "character", position = {6, 36}, force = "player"})
    wagon.set_driver(storage.crash_driver)
    storage.crash = {ca = ca, cb = cb}
    -- A second pair at x 40 with four tiles of track beyond the partner's edge: the locomotive gets
    -- out, and the one wagon behind it, sent with room to spare, stops before it has emerged and is
    -- crushed with nothing left to send.
    local a2 = assert(ca.create_entity({name = GATE, position = {40, 0}, force = "player", raise_built = true}))
    local b2 = assert(cb.create_entity({name = GATE, position = {40, 0}, force = "player", raise_built = true}))
    ca.create_entity({name = "substation", position = {30, -6}, force = "player"})
    local source2 = ca.create_entity({name = "bte-stargate-test-power", position = {28, -6}, force = "player"})
    source2.power_production, source2.electric_buffer_size, source2.energy = 1e9, 1e10, 1e10
    feed(b2)
    station(a2, "right")
    station(b2, "left")
    connect(a2, b2)
    for y = 9, 41, 2 do
      ca.create_entity({name = "straight-rail", position = {43, y}, direction = defines.direction.north, force = "player"})
    end
    for y = 9, 11, 2 do
      cb.create_entity({name = "straight-rail", position = {43, y}, direction = defines.direction.north, force = "player"})
    end
    ca.create_entity({name = "locomotive", position = {43, 22}, direction = defines.direction.north, force = "player"})
    ca.create_entity({name = "cargo-wagon", position = {43, 29}, direction = defines.direction.north, force = "player"})
  end},
  {200, function()
    local cars = storage.crash.ca.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
    local where = {}
    for _, car in pairs(cars) do
      where[#where + 1] = car.name .. "@" .. car.position.y .. "/" .. #car.train.carriages
    end
    expect("the crash trains are whole before they go (" .. table.concat(where, " ") .. ")", #cars, 5)
    local trains = {}
    for _, car in pairs(cars) do
      trains[car.train.id] = car.train
    end
    for _, train in pairs(trains) do
      train.manual_mode = true
      train.speed = (train.front_stock.position.y < train.back_stock.position.y and 1 or -1) * 0.3
    end
  end},
  {700, function()
    local crash = storage.crash
    local STOCK = {"locomotive", "cargo-wagon"}
    expect("the whole train left", crash.ca.count_entities_filtered({type = STOCK}), 0)
    local first, second = {{-8, -8}, {10, 40}}, {{32, -8}, {50, 40}}
    expect("the locomotive came through", crash.cb.count_entities_filtered({type = "locomotive", area = first}), 1)
    expect("no wagon survives", crash.cb.count_entities_filtered({type = "cargo-wagon", area = first}), 0)
    expect("both left remnants", crash.cb.count_entities_filtered({name = "bte-stargate-cargo-wagon-remnants", area = first}), 2)
    local loco = crash.cb.find_entities_filtered({type = "locomotive", area = second})[1]
    expect("the second locomotive got out", loco and loco.position.y > 3, true)
    local w = crash.cb.find_entities_filtered({type = "cargo-wagon", area = second})[1]
    expect("its wagon, the last one sent, was crushed in the ring (" .. (w and w.position.y or "-") .. ", loco " .. (loco and loco.position.y or "-") .. ")", crash.cb.count_entities_filtered({type = "cargo-wagon", area = second}), 0)
    expect("and left remnants", crash.cb.count_entities_filtered({name = "bte-stargate-cargo-wagon-remnants", area = second}), 1)
    local driver = assert(storage.crash_driver)
    expect("the wagon's driver was thrown clear at the partner", driver.valid and driver.surface.name, "bte-test-crash-b")
    -- The partner is a left-hand gate: its arrival lane is at x 3, the centre at x 1.
    expect("between the tracks (" .. serpent.line(driver.position) .. ")", math.abs(driver.position.x - 2) < 1 and driver.position.y > 3, true)
    expect("no transfer is left running", remote.call("bte-stargate-test", "rail_transfers"), 0)
    storage.crash, storage.crash_driver = nil, nil
  end},

  -- The stop at the edge: an automatic train inside a gate whose partner cannot take it (not paired
  -- yet) stops at the edge, held in manual mode, instead of driving on into the ring; once paired it
  -- is sent, arriving in automatic mode. Then a train driven by hand into a closed gate is not taken.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 0}, 3)
      s.force_generate_chunk_requests()
      return s
    end
    local ha, hb = lab("bte-test-hold-a"), lab("bte-test-hold-b")
    local a = assert(ha.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local b = assert(hb.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    ha.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local source = ha.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    feed(b)
    station(a, "right")
    station(b, "left")
    for y = 9, 41, 2 do
      ha.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      hb.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
    end
    hb.create_entity({name = "train-stop", position = {1, 31}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-hold-far"
    -- Inside the gate's block, just short of the edge.
    local loco = assert(ha.create_entity({name = "locomotive", position = {3, 12}, direction = defines.direction.north, force = "player"}))
    loco.insert({name = "coal", count = 20})
    local schedule = loco.train.get_schedule()
    schedule.add_record({station = remote.call("bte-stargate-test", "station", a.unit_number).backer_name, wait_conditions = {}})
    schedule.add_record({station = "bte-test-hold-far", wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.go_to_station(1)
    loco.train.manual_mode = false
    storage.hold = {ha = ha, hb = hb, a = a, b = b, loco = loco}
  end},
  {120, function()
    local hold = storage.hold
    expect("an automatic train at a gate with no partner is stopped at the edge",
      hold.loco.valid and hold.loco.train.manual_mode and hold.loco.train.speed == 0
      and hold.loco.bounding_box.left_top.y > 6.5, true)
    -- Limbo full: no parking slot for its one carriage.
    hold.slots = remote.call("bte-stargate-test", "free_slots")
    storage.total_slots = hold.slots
    remote.call("bte-stargate-test", "hog_slots", 0)
    connect(hold.a, hold.b)
  end},
  {300, function()
    local hold = storage.hold
    expect("limbo has room for thousands of carriages (" .. hold.slots .. ")", hold.slots > 10000, true)
    expect("with no parking slot in limbo the train is not taken", hold.loco.valid and hold.loco.surface == hold.ha
      and remote.call("bte-stargate-test", "rail_transfers"), 0)
    expect("reservation does not count as inbound", call("state", hold.b.unit_number).signals.I, 0)
    local entry = hold.ha.find_entities_filtered({name = "bte-stargate-entry-signal"})[1]
    expect("and the gate's entry signal stays red", entry and entry.signal_state, defines.signal_state.closed)
    remote.call("bte-stargate-test", "hog_slots", nil)
  end},
  -- The settings review: its preview of changes, a held-back change from Mod settings, then each
  -- setting applied to a two-way double-track pair given its research by the 0.1 migration.
  {5, function()
    local force = game.create_force("bte-test-update")
    local s = game.create_surface("bte-test-update")
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({0, 0}, 3)
    s.force_generate_chunk_requests()
    force.technologies["bte-stargate-experimental-gates"].researched = true
    force.technologies["bte-stargate-rail-transit"].researched = true
    force.technologies["bte-stargate-multiple-gates"].researched = true
    local a = assert(s.create_entity({name = GATE, position = {0, 0}, force = force, raise_built = true}))
    local b = assert(s.create_entity({name = GATE, position = {40, 0}, force = force, raise_built = true}))
    call("force_legacy_state", a.unit_number, b.unit_number, "right")
    call("rebuild")
    expect("the migration grants unlimited operation", force.technologies["bte-stargate-unlimited"].researched, true)
    station(b, "left")
    expect("legacy pair runs two-way", call("state", a.unit_number).duplex, true)
    local c = s.create_entity({name = GATE, position = {80, 0}, force = force, raise_built = true})
    expect("current settings change nothing", #call("review_changes", {}), 0)
    local preview = call("review_changes", {["allow-two-way"] = false, ["allow-multiple-gates"] = false})
    ---@param key string
    ---@return boolean
    local function has(key)
      for _, line in ipairs(preview) do if line[1] == "bte-stargate-review.change-" .. key then return true end end
      return false
    end
    expect("the review warns of hidden research, removed gates, and one-way pairs",
      has("research") and has("destroy") and has("one-way") and has("single"), true)
    call("change_setting", "allow-two-way", false)
    expect("a change that alters gates is held back", settings.global["bte-stargate-allow-two-way"].value, true)
    expect("and the research stays", force.technologies["bte-stargate-duplex"].enabled, true)
    expect("cancel drops the held change", call("review_cancel"), true)
    expect("and keeps the applied value", settings.global["bte-stargate-allow-two-way"].value, true)
    call("change_setting", "deadly-kawoosh", false)
    expect("a harmless change applies at once", settings.global["bte-stargate-deadly-kawoosh"].value, false)
    call("set_setting", "deadly-kawoosh", true)
    call("set_setting", "allow-two-way", false)
    expect("disallowing two-way hides its research", force.technologies["bte-stargate-duplex"].enabled, false)
    expect("hiding research preserves completed progress", force.technologies["bte-stargate-duplex"].researched, true)
    storage.legacy = {force = force, a = a, b = b, c = c, s = s}
  end},
  {30, function()
    local legacy = storage.legacy
    expect("one-way switches stations to single track", call("state", legacy.a.unit_number).railway, "single")
    expect("and the pair to one-way", call("state", legacy.a.unit_number).duplex, false)
    expect("the partner follows", call("state", legacy.b.unit_number).railway, "single")
    call("set_setting", "allow-two-way", true)
    expect("turning it off cancels pending downgrades elsewhere", call("downgrades"), 0)
    expect("the research returns with the setting", legacy.force.technologies["bte-stargate-duplex"].enabled, true)
    call("set_setting", "allow-multiple-gates", false)
    expect("one gate per planet keeps the oldest", legacy.a.valid and not legacy.b.valid and not legacy.c.valid, true)
    local flames = 0
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-wreck-flame" and object.surface == legacy.s then
        flames = flames + 1
      end
    end
    expect("gates removed by the review burn", flames, 50)
    call("set_setting", "allow-multiple-gates", true)
    game.delete_surface(legacy.s)
    storage.legacy = nil
  end},
  {400, function()
    local hold = storage.hold
    local arrived = hold.hb.find_entities_filtered({type = "locomotive"})[1]
    expect("the held train is sent once the gate is paired", arrived ~= nil and not hold.loco.valid, true)
    expect("every parking slot is free again", remote.call("bte-stargate-test", "free_slots"), hold.slots)
    expect("and arrives in automatic mode", arrived and arrived.train.manual_mode, false)
    arrived.destroy()
    remote.call("bte-stargate-test", "set_enabled", hold.a.unit_number, false)
    hold.loco = hold.ha.create_entity({name = "locomotive", position = {3, 20}, direction = defines.direction.north, force = "player"})
    hold.loco.train.manual_mode = true
    hold.loco.train.speed = (math.cos(hold.loco.orientation * 2 * math.pi) > 0 and 1 or -1) * 0.2
  end, ready = function()
    -- Each carriage waits in limbo between the gates before it comes out.
    return remote.call("bte-stargate-test", "rail_transfers") == 0
      and storage.hold.hb.count_entities_filtered({type = "locomotive"}) > 0
  end},
  {200, function()
    local hold = storage.hold
    expect("a train driven by hand into a closed gate is not taken", hold.loco.valid
      and hold.hb.count_entities_filtered({type = "locomotive"}), 0)
    storage.hold = nil
  end},

  -- Speed: an automatic train from far off, heading for the gate's station behind the ring, still
  -- crosses the edge at speed, gathers speed through the ring, and arrives coupled, at that speed.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 340}, 11)
      s.force_generate_chunk_requests()
      return s
    end
    local fa, fb = lab("bte-test-fast-a"), lab("bte-test-fast-b")
    local a = assert(fa.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local b = assert(fb.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    fa.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local source = fa.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    feed(b)
    station(a, "right")
    station(b, "left")
    connect(a, b)
    for y = 9, 681, 2 do
      fa.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      fb.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
    end
    fb.create_entity({name = "train-stop", position = {1, 391}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-fast-far"
    -- `pushed`: the locomotive at the rear, so the train comes out of the partner wagons first.
    ---@param y number?
    ---@param destination string?
    ---@param wagons integer?
    ---@param cargo string?
    ---@param fuel string?
    ---@param pushed boolean?
    ---@return LuaEntity?
    local function train(y, destination, wagons, cargo, fuel, pushed)
      local loco_y = pushed and y + 7 * (wagons or 2) or y
      local loco = assert(fa.create_entity({name = "locomotive", position = {3, loco_y}, direction = defines.direction.north, force = "player"}))
      for k = 1, wagons or 2 do
        local wagon = assert(fa.create_entity({name = "cargo-wagon", position = {3, y + 7 * (pushed and k - 1 or k)}, direction = defines.direction.north, force = "player"}))
        if cargo then
          wagon.insert({name = cargo, count = 10000})
        end
      end
      loco.insert({name = fuel or "nuclear-fuel", count = 2})
      local schedule = loco.train.get_schedule()
      schedule.add_record({station = remote.call("bte-stargate-test", "station", a.unit_number).backer_name, wait_conditions = {}})
      schedule.add_record({station = destination or "bte-test-fast-far", wait_conditions = {{type = "time", ticks = 6000}}})
      schedule.go_to_station(1)
      loco.train.manual_mode = false
      return loco
    end
    storage.fast = {fa = fa, fb = fb, a = a, b = b, train = train, loco = train(370), top = 0}
  end},
  {900, function()
    local fast = storage.fast
    expect("a train heading for the gate's station crosses the edge at speed", (fast.entry or 0) > 0.25, true)
    expect("it gathers speed through the ring and leaves at least as fast", (fast.top or 0) >= (fast.entry or 1), true)
    expect("its locomotive comes out at the speed it went in, not standing", (fast.first or 0) >= (fast.entry or 1), true)
    local arrived = fast.fb.find_entities_filtered({type = "locomotive"})[1]
    expect("and arrives coupled", arrived and #arrived.train.carriages, 3)
    log("STARGATE_TEST_INFO: edge speed " .. tostring(fast.entry) .. ", first out " .. tostring(fast.first) .. ", out " .. tostring(fast.top))
    for _, car in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
      car.destroy()
    end
    -- Commitment: the gate closes once the next train, 30 tiles out, has reserved its way through the
    -- green signal. This reservation must not count as acceptance.
    fast.entry, fast.top, fast.loco, fast.close = nil, 0, fast.train(370), true
  end},
  {900, function()
    local fast = storage.fast
    expect("the gate closed once a train had reserved its way through the entry signal", fast.closed and fast.reserved, true)
    expect("reservation alone does not admit a train", fast.fb.count_entities_filtered({type = "locomotive"}) == 0
      and fast.fa.count_entities_filtered({type = "locomotive"}) == 1, true)
    for _, car in pairs(fast.fa.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
      car.destroy()
    end
    start_mid(MID_CASES[1])
  end},
  {1500, function() check_mid() start_mid(MID_CASES[2]) end},
  {1500, function() check_mid() start_mid(MID_CASES[3]) end},
  {1500, function() check_mid() start_mid(MID_CASES[4]) end},
  {1500, function() check_mid() start_mid(MID_CASES[5]) end},
  {1500, function() check_mid() start_mid(MID_CASES[6]) end},
  {1500, function()
    check_mid()
    local fast = storage.fast
    -- A red signal 50 tiles beyond the partner, a wagon standing behind it: the fast arrival drives
    -- itself, automatic while still arriving, and stops at the signal.
    fast.fb.create_entity({name = "rail-signal", position = {1.5, 59.5}, direction = defines.direction.north, force = "player"})
    fast.blocker = fast.fb.create_entity({name = "cargo-wagon", position = {3, 80}, direction = defines.direction.north, force = "player"})
    remote.call("bte-stargate-test", "set_enabled", fast.a.unit_number, true)
    remote.call("bte-stargate-test", "set_enabled", fast.b.unit_number, true)
    fast.entry, fast.top, fast.close, fast.loco, fast.auto = nil, 0, false, fast.train(370), nil
  end},
  {900, function()
    local fast = storage.fast
    local arrived = fast.fb.find_entities_filtered({type = "locomotive"})[1]
    log("STARGATE_TEST_INFO: red signal: edge " .. tostring(fast.entry) .. ", auto while arriving " .. tostring(fast.auto)
      .. ", loco " .. tostring(arrived and arrived.position.y) .. " cars " .. tostring(arrived and #arrived.train.carriages)
      .. " blocker health " .. tostring(fast.blocker.valid and fast.blocker.health) .. " state " .. tostring(arrived and arrived.train.state))
    expect("an arriving train drives itself while its carriages still come through", fast.auto, true)
    expect("and stops at a red signal beyond the partner", arrived and arrived.train.carriages[1].valid
      and arrived.position.y < 59.5 and fast.blocker.valid and fast.blocker.health == fast.blocker.max_health, true)
    for _, car in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
      car.destroy()
    end
    fast.fb.find_entity("rail-signal", {1.5, 59.5}).destroy()
    -- A branch right after the partner: a curve off the straight track to a parallel one with T1 on
    -- it. The arriving train must take the curve, as its path says, rather than run on straight.
    for _, r in pairs({{"curved-rail-a", 3, 44, defines.direction.southwest}, {"half-diagonal-rail", 1, 49, defines.direction.northeast}, {"half-diagonal-rail", -1, 53, defines.direction.northeast},
        {"curved-rail-a", -3, 58, defines.direction.northeast}}) do
      fast.fb.create_entity({name = r[1], position = {r[2], r[3]}, direction = r[4], force = "player"})
    end
    for y = 61, 101, 2 do
      fast.fb.create_entity({name = "straight-rail", position = {-3, y}, direction = defines.direction.north, force = "player"})
    end
    fast.fb.create_entity({name = "train-stop", position = {-5, 95}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-fast-t1"
    fast.entry, fast.top, fast.auto, fast.loco = nil, 0, nil, fast.train(370, "bte-test-fast-t1")
  end},
  {900, function()
    local fast = storage.fast
    local arrived = fast.fb.find_entities_filtered({type = "locomotive"})[1]
    log("STARGATE_TEST_INFO: branch: loco " .. tostring(arrived and serpent.line(arrived.position)) .. " state "
      .. tostring(arrived and arrived.train.state) .. " cars " .. tostring(arrived and #arrived.train.carriages))
    expect("an arriving train takes the branch its path needs", arrived and arrived.position.x < 0
      and arrived.train.state == defines.train_state.wait_station and #arrived.train.carriages, 3)
    expect("the wagons left going in keep a locomotive facing in, a tug", fast.rear_tug == true and not fast.bare, true)
    for _, car in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
      car.destroy()
    end
    -- The same branch for a train pushed by its rear locomotive: its six wagons come out first, and
    -- reach the branch before the locomotive is through.
    fast.entry, fast.top, fast.auto, fast.loco = nil, 0, nil, fast.train(370, "bte-test-fast-t1", 6, nil, nil, true)
  end, ready = function()
    -- Its carriages wait in limbo before they come out, so it reaches T1 later than it went in.
    local arrived = storage.fast.fb.find_entities_filtered({type = "locomotive"})[1]
    return arrived ~= nil and arrived.train.state == defines.train_state.wait_station
  end},
  {1200, function()
    local fast = storage.fast
    local cars = fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
    local arrived = fast.fb.find_entities_filtered({name = "locomotive"})[1]
    local lead
    for _, car in pairs(arrived and arrived.train.carriages or {}) do
      if not lead or car.position.y > lead.position.y then
        lead = car
      end
    end
    log("STARGATE_TEST_INFO: pushed branch: " .. #cars .. " cars, loco " .. tostring(arrived and serpent.line(arrived.position))
      .. " state " .. tostring(arrived and arrived.train.state))
    expect("a train pushed out wagons first takes the branch its path needs", arrived and lead and lead.position.x < 0
      and arrived.train.state == defines.train_state.wait_station and #arrived.train.carriages, 7)
    expect("no tug is left behind", fast.fb.count_entities_filtered({name = "bte-stargate-tug"})
      + fast.fa.count_entities_filtered({name = "bte-stargate-tug"}), 0)
    for _, car in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
      car.destroy()
    end
    -- Too little room: a red signal 6 tiles beyond the partner, shorter than the train, a wagon
    -- standing right behind it. The train is pushed out until each carriage is out of the ring, so its
    -- front survives and the carriages still to come are wrecked, not the locomotive.
    fast.fb.create_entity({name = "rail-signal", position = {1.5, 13.5}, direction = defines.direction.north, force = "player"})
    fast.fb.create_entity({name = "cargo-wagon", position = {3, 18}, direction = defines.direction.north, force = "player"})
    fast.entry, fast.top, fast.auto, fast.loco = nil, 0, nil, fast.train(370)
  end, ready = function()
    local arrived = storage.fast.fb.find_entities_filtered({name = "locomotive"})[1]
    return arrived ~= nil and arrived.train.state == defines.train_state.wait_station
  end},
  {900, function()
    local fast = storage.fast
    local arrived = fast.fb.find_entities_filtered({type = "locomotive"})[1]
    log("STARGATE_TEST_INFO: short block: loco " .. tostring(arrived and serpent.line(arrived.position)) .. " cars "
      .. tostring(arrived and #arrived.train.carriages) .. " remnants " .. fast.fb.count_entities_filtered({name = "bte-stargate-cargo-wagon-remnants"}))
    expect("with too little room the locomotive comes out and survives", arrived ~= nil and not fast.loco.valid, true)
    expect("and the rear is wrecked", fast.fb.count_entities_filtered({name = "bte-stargate-cargo-wagon-remnants"}) >= 1, true)
    -- From the ring on: a surviving wagon can stand with its rear just out of the ring (y 3 to 9),
    -- depending on the tick the push stopped, and would hold the next train at the entry signal.
    for _, e in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon", "rail-signal", "cargo-wagon-remnants", "locomotive-remnants"},
        area = {{-10, -8}, {10, 60}}})) do
      e.destroy()
    end
    -- Broken track 16 tiles beyond the partner: the train has no path, and is pushed out to the
    -- rails' end rather than stopping in the ring, so its front survives.
    for _, y in pairs({25, 27}) do
      fast.fb.find_entity("straight-rail", {3, y}).destroy()
    end
    fast.entry, fast.top, fast.auto, fast.loco = nil, 0, nil, fast.train(370)
  end},
  {900, function()
    local fast = storage.fast
    local arrived = fast.fb.find_entities_filtered({type = "locomotive"})[1]
    log("STARGATE_TEST_INFO: broken track: loco " .. tostring(arrived and serpent.line(arrived.position)) .. " cars "
      .. tostring(arrived and #arrived.train.carriages) .. " sent " .. tostring(fast.loco.valid and serpent.line({fast.loco.surface.name, fast.loco.position, fast.loco.train.state})))
    expect("with the track broken beyond the partner the locomotive is pushed out and survives",
      arrived ~= nil and arrived.position.y > 12 and not fast.loco.valid, true)
    -- Supersonic trains (5 tiles/tick, strong brakes, empty gate wait condition) with a curve
    -- immediately outside the partner's exit: three offsets a tick apart so at least one crosses the
    -- edge and finishes its 0-tick stop between two 3-tick Railway.check calls, and every arrival must
    -- stay coupled round the immediate curve.
    for _, s in ipairs({fast.fa, fast.fb}) do
      s.request_to_generate_chunks({120, 120}, 10)
      s.force_generate_chunk_requests()
    end
    fast.super = {}
    for idx = 1, 3 do
      local gx = 60 * idx
      local sa = assert(fast.fa.create_entity({name = GATE, position = {gx, 0}, force = "player", raise_built = true}))
      local sb = assert(fast.fb.create_entity({name = GATE, position = {gx, 0}, force = "player", raise_built = true}))
      fast.fa.create_entity({name = "substation", position = {gx - 10, -6}, force = "player"})
      local sp = fast.fa.create_entity({name = "bte-stargate-test-power", position = {gx - 12, -6}, force = "player"})
      sp.power_production, sp.electric_buffer_size, sp.energy = 1e9, 1e10, 1e10
      feed(sb)
      station(sa, "right")
      station(sb, "left")
      connect(sa, sb)
      local lx = gx + 3
      for y = 9, 451, 2 do
        fast.fa.create_entity({name = "straight-rail", position = {lx, y}, direction = defines.direction.north, force = "player"})
      end
      -- Sharp 180-degree curve starting immediately outside the arrival gate's edge (y = 9).
      fast.fb.create_entity({name = "straight-rail", position = {lx, 9}, direction = defines.direction.north, force = "player"})
      local crail = assert(fast.fb.find_entity("straight-rail", {lx, 9}))
      local ctail
      for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
        local e = crail.get_rail_end(way)
        if e.location.direction == defines.direction.south then
          ctail = e
        end
      end
      for _ = 1, 40 do
        local dir = ctail.location.direction
        if dir == defines.direction.north then
          break
        end
        local best, turn
        for _, ext in pairs(ctail.get_rail_extensions("rail")) do
          local t = (dir - ext.goal.direction) % 16
          if ext.goal.rail_layer == 0 and t > 0 and t < 8 and (not turn or t < turn) then
            best, turn = ext, t
          end
        end
        local built = assert(fast.fb.create_entity({name = best.name, position = best.position, direction = best.direction, force = "player"}))
        for _, way in pairs({defines.rail_direction.front, defines.rail_direction.back}) do
          local e = built.get_rail_end(way)
          local at = e.location.position
          if e.location.direction == best.goal.direction and math.abs(at.x - best.goal.position.x) < 0.01
            and math.abs(at.y - best.goal.position.y) < 0.01 then
            ctail = e
          end
        end
      end
      local ret_x = ctail.location.position.x
      for y = -121, ctail.location.position.y - 1, 2 do
        fast.fb.create_entity({name = "straight-rail", position = {ret_x, y}, direction = defines.direction.north, force = "player"})
      end
      local stop_name = "bte-test-super-far-" .. idx
      fast.fb.create_entity({name = "train-stop", position = {ret_x + 2, -81}, direction = defines.direction.north, force = "player"}).backer_name = stop_name
      local sloco = assert(fast.fa.create_entity({name = "bte-stargate-test-supersonic-locomotive", position = {lx, 360 + idx * 5}, direction = defines.direction.north, force = "player"}))
      for w = 1, 4 do
        fast.fa.create_entity({name = "cargo-wagon", position = {lx, 360 + idx * 5 + 7 * w}, direction = defines.direction.north, force = "player"})
      end
      sloco.insert({name = "bte-stargate-test-hyperfuel", count = 2})
      local sched = sloco.train.get_schedule()
      sched.add_record({station = remote.call("bte-stargate-test", "station", sa.unit_number).backer_name, wait_conditions = {}})
      sched.add_record({station = stop_name, wait_conditions = {{type = "time", ticks = 6000}}})
      sched.go_to_station(1)
      sloco.train.manual_mode = true
      fast.super[idx] = {sa = sa, sb = sb, loco = sloco, stop_name = stop_name}
    end
  end},
  {90, function()
    for idx, item in ipairs(storage.fast.super) do
      if idx == 3 then
        -- Driven manually into the open gate at 4.5 tiles/tick (~970 km/h).
        item.loco.train.manual_mode = true
        item.manual = true
      else
        item.loco.train.manual_mode = false
      end
    end
  end},
  {450, function()
    local fast = storage.fast
    for idx, item in ipairs(fast.super) do
      local gx = 60 * idx
      local left = fast.fa.count_entities_filtered({type = {"locomotive", "cargo-wagon"}, area = {{gx - 10, -10}, {gx + 15, 470}}})
      expect("supersonic train " .. idx .. " left sender completely", left, 0)
      local arrived = fast.fb.find_entities_filtered({name = "bte-stargate-test-supersonic-locomotive", area = {{gx - 10, -140}, {gx + 40, 60}}})[1]
      expect("supersonic train " .. idx .. " arrived whole and coupled across immediate exit curve",
        arrived ~= nil and #arrived.train.carriages, 5)
      if not item.manual then
        expect("supersonic train " .. idx .. " reached its destination stop",
          arrived and arrived.train.station and arrived.train.station.backer_name, item.stop_name)
      end
    end
    storage.fast = nil
  end, ready = function()
    if remote.call("bte-stargate-test", "rail_transfers") ~= 0 then return false end
    local fast = storage.fast
    for idx, item in ipairs(fast.super) do
      if not item.manual then
        local gx = 60 * idx
        local arrived = fast.fb.find_entities_filtered({name = "bte-stargate-test-supersonic-locomotive", area = {{gx - 10, -140}, {gx + 40, 60}}})[1]
        if arrived and (arrived.train.state == defines.train_state.on_the_path
            or arrived.train.state == defines.train_state.arrive_station) then return false end
      end
    end
    return true
  end},

  -- Station mode: gate R1 on one surface sends a train to R2 on another. R1 departs on its right lane
  -- (x 3) and R2 receives on its left-mode arrival lane (also x 3); vanilla rails lead south from both.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 0}, 3)
      s.force_generate_chunk_requests()
      return s
    end
    local ra, rb = lab("bte-test-rail-a"), lab("bte-test-rail-b")
    local g1 = assert(ra.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local g2 = assert(rb.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    ra.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local source = ra.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    expect("station mode switches on", station(g1, "right"), true)
    station(g2, "left")
    expect("two lanes of three rails", #ra.find_entities_filtered({name = "bte-stargate-rail"}), 6)
    ---@param surface LuaSurface
    ---@return integer
    local function layout(surface)
      return surface.find_entities_filtered({name = "bte-stargate-body", area = {{-8, -8}, {10, 10}}})[1].graphics_variation
    end
    expect("idle two-track station shows the right chevrons", layout(ra), 7)
    expect("left layout has its own chevrons, unlit off the grid", layout(rb), 12)
    expect("four hidden pieces per lane reach the north edge", #ra.find_entities_filtered({name = "bte-stargate-rail-hidden"}), 8)
    local station = remote.call("bte-stargate-test", "station", g1.unit_number)
    expect("the station is named after the gate", station.backer_name, remote.call("bte-stargate-test", "state", g1.unit_number).name)
    expect("the stop connects to the last departure rail inside the footprint", station.connected_rail and serpent.line(station.connected_rail.position), "{x = 3, y = -5}")
    remote.call("bte-stargate-test", "pair", g1.unit_number, g2.unit_number)
    feed(g2)
    -- Off at first, so the train waits at the station; and laid out as an earlier version would be.
    remote.call("bte-stargate-test", "set_enabled", g1.unit_number, false)
    storage.old_station_id = station.unit_number
    remote.call("bte-stargate-test", "forget_layout", g1.unit_number)
    expect("an old layout has no hidden rails", #ra.find_entities_filtered({name = "bte-stargate-rail-hidden"}), 0)
    for _, s in pairs({ra, rb}) do
      for _, x in pairs({-1, 3}) do
        for y = 9, 71, 2 do
          s.create_entity({name = "straight-rail", position = {x, y}, direction = defines.direction.north, force = "player"})
        end
      end
    end
    -- The train's next stop, on R2's surface beside its arrival lane, for southbound trains.
    rb.create_entity({name = "train-stop", position = {1, 61}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-far"
    local loco = assert(ra.create_entity({name = "locomotive", position = {3, 30}, direction = defines.direction.north, force = "player"}))
    local cargo = assert(ra.create_entity({name = "cargo-wagon", position = {3, 37}, direction = defines.direction.north, force = "player"}))
    local tank = assert(ra.create_entity({name = "fluid-wagon", position = {3, 44}, direction = defines.direction.north, force = "player"}))
    loco.insert({name = "coal", count = 50})
    cargo.insert({name = "iron-plate", count = 100})
    tank.insert_fluid({name = "water", amount = 1000})
    storage.rail_driver = ra.create_entity({name = "character", position = {6, 30}, force = "player"})
    loco.set_driver(storage.rail_driver)
    local schedule = loco.train.get_schedule()
    schedule.group = "bte-test-group"
    schedule.add_record({station = station.backer_name, wait_conditions = {{type = "time", ticks = 30}}})
    schedule.add_record({station = "bte-test-far", wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.go_to_station(1)
    storage.g1, storage.g2, storage.ra, storage.rb = g1, g2, ra, rb
    storage.rail_watch = {deepest = math.huge, first_arrival_rear = nil}
    -- One track both ways: S1 and S2 at x 40, their lane at x 41. A train with no schedule, pushed in
    -- by hand, arrives in manual mode and rolls out.
    local s1 = assert(ra.create_entity({name = GATE, position = {40, 0}, force = "player", raise_built = true}))
    local s2 = assert(rb.create_entity({name = GATE, position = {40, 0}, force = "player", raise_built = true}))
    ra.create_entity({name = "substation", position = {30, -6}, force = "player"})
    local source2 = ra.create_entity({name = "bte-stargate-test-power", position = {28, -6}, force = "player"})
    source2.power_production, source2.electric_buffer_size, source2.energy = 1e9, 1e10, 1e10
    remote.call("bte-stargate-test", "set_station", s1.unit_number, "single")
    remote.call("bte-stargate-test", "set_station", s2.unit_number, "single")
    connect(s1, s2)
    for _, s in pairs({ra, rb}) do
      for y = 9, 71, 2 do
        s.create_entity({name = "straight-rail", position = {41, y}, direction = defines.direction.north, force = "player"})
      end
    end
    local pushed = assert(ra.create_entity({name = "cargo-wagon", position = {41, 20}, direction = defines.direction.south, force = "player"}))
    ra.create_entity({name = "locomotive", position = {41, 27}, direction = defines.direction.north, force = "player"})
    storage.pushed, storage.s1, storage.s2 = pushed.train, s1, s2
  end},

  {200, function()
    -- Pushed towards the ring (north) once the gates have charged.
    local train = storage.pushed
    train.manual_mode = true
    ---@cast train StaffedTestTrain
    train.speed = (train.front_stock.position.y < train.back_stock.position.y and 1 or -1) * 0.3
    expect("an old layout gets its hidden rails back", #storage.ra.find_entities_filtered({name = "bte-stargate-rail-hidden", area = {{-8, -8}, {10, 10}}}), 8)
    local station = remote.call("bte-stargate-test", "station", storage.g1.unit_number)
    expect("and its station moves to the last rail", station.connected_rail and station.connected_rail.position.y, -5)
    expect("the upgrade preserves the train stop", station.unit_number, storage.old_station_id)
    local waiting = storage.ra.find_entities_filtered({name = "locomotive", area = {{2, 0}, {4, 80}}})[1]
    -- At the gate's entry signal, red while the gate cannot send: still heading for the station, so
    -- it never looks for a path beyond the gate.
    expect("a train waits at the closed entry signal while the gate is off", waiting and waiting.train.state, defines.train_state.wait_signal)
    expect("in automatic mode", waiting and waiting.train.manual_mode, false)
    expect("with its front just outside the gate's edge (" .. tostring(waiting and waiting.bounding_box.left_top.y) .. ")",
      waiting and waiting.bounding_box.left_top.y > 8 and waiting.bounding_box.left_top.y < 9.5, true)
    remote.call("bte-stargate-test", "set_enabled", storage.g1.unit_number, true)
    -- A wagon on R1's arrival lane, inside the gate.
    local parked = assert(storage.ra.create_entity({name = "cargo-wagon", position = {-1, 4}, direction = defines.direction.north, force = "player"}))
    expect("a station gate with a train on its rails keeps its mode", remote.call("bte-stargate-test", "set_station", storage.g1.unit_number, nil), false)
    parked.destroy()
    -- Each station has an exit signal on its arrival lane and an entry signal on its departure lane;
    -- a wagon on the track out of R2 holds R1's train at R1's entry signal.
    for _, s in pairs({storage.ra, storage.rb}) do
      for _, signal in pairs(s.find_entities_filtered({name = {"bte-stargate-exit-signal", "bte-stargate-entry-signal"}})) do
        expect("the gate's signal is on its rail", #signal.get_connected_rails(), 1)
      end
    end
    expect("every station gate has an exit and an entry signal",
      storage.rb.count_entities_filtered({name = {"bte-stargate-exit-signal", "bte-stargate-entry-signal"}}), 4)
    expect("each entry signal has its switch, wired to it",
      #storage.rb.find_entities_filtered({name = "bte-stargate-entry-control"})[1].get_wire_connector(defines.wire_connector_id.circuit_red, false).connections, 1)
    storage.rail_blocker = storage.rb.create_entity({name = "cargo-wagon", position = {3, 40}, direction = defines.direction.north, force = "player"})
  end, ready = function()
    -- The automatic train has come to a stop at the closed gate's entry signal.
    local waiting = storage.ra.find_entities_filtered({name = "locomotive", area = {{2, 0}, {4, 80}}})[1]
    return waiting ~= nil and waiting.train.state == defines.train_state.wait_signal
  end},

  {120, function()
    local exit = storage.rb.find_entities_filtered({name = "bte-stargate-exit-signal", area = {{-8, 0}, {10, 10}}})[1]
    expect("the exit signal reads the blocked track", exit.signal_state, defines.signal_state.closed)
    local waiting = storage.ra.find_entities_filtered({name = "locomotive", area = {{2, 0}, {4, 80}}})[1]
    expect("a train waits at the entry signal while the way out of the partner is blocked",
      waiting and waiting.train.state, defines.train_state.wait_signal)
    storage.rail_blocker.destroy()
    -- The blocker was seen as an arrival.
    storage.rail_watch.first_arrival_rear = nil
  end},

  {75, function()
    local waiting = storage.ra.find_entities_filtered({name = "locomotive", area = {{2, 0}, {4, 80}}})[1]
    expect("even with the partner exit clear a train waits for veil formation",
      waiting and waiting.train.state, defines.train_state.wait_signal)
  end},
  {745, function()
    local ra, rb = storage.ra, storage.rb
    local watch = storage.rail_watch
    storage.rail_watch = nil
    -- R1's ring plane is y 3: a vanilla carriage is 4.8 to 5.2 long, so its front gets past y -1.
    expect("carriages drive in behind the veil before vanishing (" .. watch.deepest .. ")", watch.deepest < -1, true)
    expect("arrivals appear behind the partner's veil (" .. tostring(watch.first_arrival_rear) .. ")",
      watch.first_arrival_rear ~= nil and watch.first_arrival_rear <= 3, true)
    expect("each carriage splashes on both gates (" .. tostring(watch.splashes) .. " at once)", (watch.splashes or 0) >= 2, true)
    -- The driver rides the first carriage.
    expect("the first carriage and its driver wait in limbo as long as a traveller on foot (" .. tostring(watch.driver_waited) .. " ticks)",
      (watch.driver_waited or 0) >= 204 and watch.driver_waited <= 205, true)
    expect("the whole train has left", ra.count_entities_filtered({type = {"locomotive", "cargo-wagon", "fluid-wagon"}, area = {{-5, 0}, {8, 80}}}), 0)
    local cars = rb.find_entities_filtered({type = {"locomotive", "cargo-wagon", "fluid-wagon"}, area = {{-5, 0}, {8, 80}}})
    expect("the train arrives on the partner's surface", #cars, 3)
    local train = assert(cars[1].train)
    expect("its carriages are coupled again", #train.carriages, 3)
    expect("it keeps its cargo", train.get_item_count("iron-plate"), 100)
    expect("it keeps its fluid", math.floor(train.get_fluid_count("water")), 1000)
    local loco = train.locomotives.front_movers[1] or train.locomotives.back_movers[1]
    expect("the locomotive faces away from the ring", loco.orientation, 0.5)
    expect("its driver came along", loco.get_driver() == storage.rail_driver and storage.rail_driver.surface.name, "bte-test-rail-b")
    expect("it runs automatically again", train.manual_mode, false)
    local stop = train.station or train.path_end_stop
    expect("it went on to its next stop", stop and stop.backer_name, "bte-test-far")
    expect("the schedule moved past the gate", train.get_schedule().current, 2)
    expect("it stays in its group", train.get_schedule().group, "bte-test-group")
    local pushed = rb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}, area = {{39, 0}, {43, 80}}})
    expect("the pushed train arrives through the single track", #pushed, 2)
    expect("still coupled", #pushed[1].train.carriages, 2)
    expect("in manual mode", pushed[1].train.manual_mode, true)
    expect("rolled out and not sent back (" .. serpent.line(pushed[1].position) .. ")", pushed[1].position.y > 12, true)
    expect("nothing is left at the sending single track", ra.count_entities_filtered({type = {"locomotive", "cargo-wagon"}, area = {{39, 0}, {43, 80}}}), 0)
    storage.s1.destroy()
    storage.s2.destroy()
    expect("an empty active duplex station keeps its tracks", call("set_station", storage.g1.unit_number, nil), false)
    call("set_enabled", storage.g1.unit_number, false)
    expect("an empty station can change during cooldown", call("set_station", storage.g1.unit_number, nil), true)
    local body = ra.find_entities_filtered({name = "bte-stargate-body", area = {{-8, -8}, {10, 10}}})[1]
    expect("its base shows no rails", body.graphics_variation <= 3, true)
    expect("its rails are gone", ra.count_entities_filtered({name = {"bte-stargate-rail", "bte-stargate-rail-hidden", "bte-stargate-station"}, area = {{-8, -8}, {10, 10}}}), 0)
    storage.g1.destroy()
    storage.g2.destroy()
  end},

  {31, function()
    expect("a gone station gate leaves no rails", storage.rb.count_entities_filtered({name = {"bte-stargate-rail", "bte-stargate-rail-hidden", "bte-stargate-station"}}), 0)
  end},

  -- A train coming straight back: a locomotive at each end, scheduled from A through the single-track
  -- B and back to A. Coming out of B it reverses and drives back in at once; it must be taken as it
  -- reaches the ring, not stand there with no path while its carriages count as just arrived.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 100}, 5)
      s.force_generate_chunk_requests()
      return s
    end
    local la, lb = lab("bte-test-loop-a"), lab("bte-test-loop-b")
    local a = assert(la.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local b = assert(lb.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    for _, s in pairs({la, lb}) do
      s.create_entity({name = "substation", position = {-10, -6}, force = "player"})
      local source = s.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
      source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    end
    station(a, "right")
    station(b, "single")
    connect(a, b)
    for y = 9, 201, 2 do
      la.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      lb.create_entity({name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = "player"})
    end
    local loco = la.create_entity({name = "locomotive", position = {3, 100}, direction = defines.direction.north, force = "player"})
    la.create_entity({name = "cargo-wagon", position = {3, 107}, direction = defines.direction.north, force = "player"})
    local back = assert(la.create_entity({name = "locomotive", position = {3, 114}, direction = defines.direction.south, force = "player"}))
    ---@cast loco -nil
    loco.insert({name = "nuclear-fuel", count = 2})
    back.insert({name = "nuclear-fuel", count = 2})
    local schedule = loco.train.get_schedule()
    for _, gate in pairs({a, b, a}) do
      schedule.add_record({station = remote.call("bte-stargate-test", "station", gate.unit_number).backer_name, wait_conditions = {}})
    end
    schedule.go_to_station(1)
    loco.train.manual_mode = false
    storage.loop = {la = la, lb = lb, loco = loco, back = back, transfers = 0, stood = 0, last = 0}
  end},
  {1800, function()
    local loop = storage.loop
    storage.loop = nil
    expect("the train came back through B (" .. loop.transfers .. " transfers)", loop.transfers >= 2, true)
    expect("it did not stand at B's ring before going back in (" .. loop.stood .. " ticks)", loop.stood <= 10, true)
    -- Only the locomotive facing into the gate pulls (0.0034 on nuclear fuel, not 0.0068 for both).
    expect("a double-headed train pulls with its forward locomotive only (" .. tostring(loop.gain) .. ")",
      (loop.gain or 1) > 0.001 and (loop.gain or 1) < 0.004, true)
  end},

  {5, function() start_chain(CHAIN_CASES[1]) end},
  {4900, function() check_chain() start_chain(CHAIN_CASES[2]) end},
  {3100, function() check_chain() start_chain(CHAIN_CASES[3]) end},
  {3100, function() check_chain() start_chain(CHAIN_CASES[4]) end},
  {3100, function() check_chain() start_chain(CHAIN_CASES[5]) end},
  {3100, function() check_chain() start_chain(CHAIN_CASES[6]) end},
  {3100, function() check_chain() start_chain(CHAIN_CASES[7]) end},
  {3400, function() check_chain() Limbo.start(start_chain) Receiving.start(start_chain) end},
  {2000, function() Limbo.check(expect) Receiving.check(expect) call("harmless_kawoosh", true) end},

  -- Destroying a station gate mid-transfer: carriages caught on its own rails are wrecked with their
  -- driver thrown clear, while carriages still outside the sender keep their schedules and automatic
  -- mode, and those already in limbo still come out at the partner and drive on; expired rail_guard
  -- entries are pruned.
  {5, function()
    ---@param name string
    ---@return LuaSurface
    local function lab(name)
      local s = game.create_surface(name)
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 40}, 4)
      s.force_generate_chunk_requests()
      return s
    end
    local da, db = lab("bte-test-abort-a"), lab("bte-test-abort-b")
    local a = assert(da.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local b = assert(db.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    da.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local source = da.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
    feed(b)
    station(a, "right")
    station(b, "left")
    connect(a, b)
    for _, s in pairs({da, db}) do
      for y = 9, 121, 2 do
        s.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      end
    end
    db.create_entity({name = "train-stop", position = {1, 101}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-abort-far"
    da.create_entity({name = "train-stop", position = {1, 101}, direction = defines.direction.south, force = "player"}).backer_name = "bte-test-abort-back"
    local front = assert(da.create_entity({name = "locomotive", position = {3, 30}, direction = defines.direction.north, force = "player"}))
    da.create_entity({name = "cargo-wagon", position = {3, 37}, direction = defines.direction.north, force = "player"})
    local mid = assert(da.create_entity({name = "cargo-wagon", position = {3, 44}, direction = defines.direction.north, force = "player"}))
    da.create_entity({name = "cargo-wagon", position = {3, 51}, direction = defines.direction.north, force = "player"})
    local rear = assert(da.create_entity({name = "locomotive", position = {3, 58}, direction = defines.direction.south, force = "player"}))
    front.insert({name = "coal", count = 20})
    rear.insert({name = "coal", count = 20})
    local driver = da.create_entity({name = "character", position = {6, 44}, force = "player"})
    mid.set_driver(driver)
    local schedule = front.train.get_schedule()
    schedule.add_record({station = remote.call("bte-stargate-test", "station", a.unit_number).backer_name, wait_conditions = {}})
    schedule.add_record({station = "bte-test-abort-far", wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.add_record({station = "bte-test-abort-back", wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.go_to_station(1)
    front.train.manual_mode = false
    storage.abort = {da = da, db = db, a = a, rear = rear, driver = driver, mid = mid}
  end},
  {650, function()
    local abort = storage.abort
    storage.abort = nil
    expect("the gate died mid-transfer", abort.killed, true)
    expect("no transfer is left running after gate death", remote.call("bte-stargate-test", "rail_transfers"), 0)
    expect("the dead gate leaves no rails or station",
      abort.da.count_entities_filtered({name = {"bte-stargate-rail", "bte-stargate-rail-hidden", "bte-stargate-station",
        "bte-stargate-entry-signal", "bte-stargate-exit-signal"}}), 0)
    expect("a driver on the dead gate's rails survives", abort.driver.valid and abort.driver.surface == abort.da, true)
    expect("carriages outside the dead gate survive in automatic mode",
      abort.rear.valid and abort.rear.train.manual_mode == false, true)
    local arrived = abort.db.find_entities_filtered({type = "locomotive"})[1]
    expect("carriages already in limbo come out at the partner with their schedule in automatic mode",
      arrived ~= nil and arrived.train.manual_mode == false, true)
    expect("sender destruction does not end the push behind the veil", arrived.bounding_box.left_top.y >= 2.5, true)
    local guards = remote.call("bte-stargate-test", "rail_guards")
    expect("expired rail_guard entries from earlier trains are pruned (" .. guards .. ")", guards <= 5, true)
    game.delete_surface(abort.da)
    game.delete_surface(abort.db)
    -- Characters and vehicles still use station-mode gates, and come out as far from the middle as they
    -- went in, even on the rails. A wagon parked there stops them.
    local ws = game.create_surface("bte-test-walkway")
    ws.generate_with_lab_tiles = true
    ws.request_to_generate_chunks({0, 0}, 3)
    ws.force_generate_chunk_requests()
    ws.create_entity({name = "substation", position = {-10, 0}, force = "player"})
    ws.create_entity({name = "substation", position = {-10, 12}, force = "player"})
    ws.create_entity({name = "substation", position = {-10, 22}, force = "player"})
    local wp = ws.create_entity({name = "bte-stargate-test-power", position = {-14, 0}, force = "player"})
    wp.power_production, wp.electric_buffer_size, wp.energy = 2e9, 1e10, 1e10
    local g_single_src = assert(ws.create_entity({name = GATE, position = {-24, 0}, force = "player", raise_built = true}))
    local g_single_dst = assert(ws.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local g_double_src = assert(ws.create_entity({name = GATE, position = {-24, 24}, force = "player", raise_built = true}))
    local g_double_dst = assert(ws.create_entity({name = GATE, position = {24, 0}, force = "player", raise_built = true}))
    remote.call("bte-stargate-test", "set_station", g_single_src.unit_number, "single")
    remote.call("bte-stargate-test", "set_station", g_single_dst.unit_number, "single")
    connect(g_single_src, g_single_dst)
    feed(g_double_dst)
    station(g_double_src, "right")
    station(g_double_dst, "right")
    connect(g_double_src, g_double_dst)
    for y = 9, 13, 2 do
      ws.create_entity({name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = "player"})
      ws.create_entity({name = "straight-rail", position = {23, y}, direction = defines.direction.north, force = "player"})
      ws.create_entity({name = "straight-rail", position = {27, y}, direction = defines.direction.north, force = "player"})
    end
    ws.create_entity({name = "cargo-wagon", position = {23, 7}, direction = defines.direction.north, force = "player"})
    ws.create_entity({name = "cargo-wagon", position = {27, 7}, direction = defines.direction.north, force = "player"})
    storage.walkway = {ws = ws, g_single_src = g_single_src, g_double_src = g_double_src}
  end, ready = function()
    return storage.abort.killed and remote.call("bte-stargate-test", "rail_transfers") == 0
  end},
  {330, function()
    local w = storage.walkway
    w.walker = w.ws.create_entity({name = "character", position = {-23, 3}, force = "player"})
    w.tank = w.ws.create_entity({name = "tank", position = {-23, 27}, force = "player"})
    w.tank.insert({name = "coal", count = 5})
    w.side_walker = w.ws.create_entity({name = "character", position = {-21, 3}, force = "player"})
    w.blocked_walker = w.ws.create_entity({name = "character", position = {-21, 27}, force = "player"})
  end},
  {660, function()
    local w = storage.walkway
    storage.walkway = nil
    -- Single-track destination centre is (1, 1), with its rail at x = 1.
    expect("character arrives on a single-track station's rail and walks south (" .. serpent.line(w.walker.position) .. ")",
      w.walker.surface == w.ws and math.abs(w.walker.position.x - 1) < 0.3 and w.walker.position.y > 9.5, true)
    -- It entered 2 tiles east of the centre, so it comes out 2 tiles west.
    expect("character keeps its distance from a single-track station's rail (" .. serpent.line(w.side_walker.position) .. ")",
      w.side_walker.surface == w.ws and math.abs(w.side_walker.position.x + 1) < 0.3 and w.side_walker.position.y > 9.5, true)
    -- Double-track destination centre is (25, 1): rails are at x = 23 and 27, so the centre x = 25 is clear.
    expect("tank arrives between a double-track station's rails and drives south (" .. serpent.line(w.tank.position) .. ")",
      w.tank.surface == w.ws and math.abs(w.tank.position.x - 25) < 0.3 and w.tank.position.y > 9.5, true)
    expect("an empty tank rolls to a stop about 30 tiles from the ring (" .. w.tank.position.y .. ")",
      w.tank.speed == 0 and math.abs(w.tank.position.y - 33) < 3, true)
    -- It entered 2 tiles east of the centre, so it comes out 2 tiles west, on the arrival rail, where a
    -- wagon stands. The wagon on the departure rail has left through the gate.
    expect("character comes out on the rail and stops at the parked wagon (" .. serpent.line(w.blocked_walker.position) .. ")",
      w.blocked_walker.surface == w.ws and math.abs(w.blocked_walker.position.x - 23) < 0.3 and w.blocked_walker.position.y > 3
        and w.blocked_walker.position.y < 5, true)
    game.delete_surface(w.ws)
  end},

  -- Solid-ground random destinations (skipping 100 % water chunks), legacy 0.1.0 save migration,
  -- force merges & pairs whose forces diverge, surface deletion mid-limbo, blocked arrivals,
  -- station train limits, mid-transfer pair refusal, and full character + train cargo conservation.
  {5, function()
    -- Cover chunk (0, 0) on Nauvis with water so Destinations.location must skip it for solid ground.
    local water_tiles, lab_tiles = {}, {}
    for x = 0, 31 do
      for y = 0, 31 do
        water_tiles[#water_tiles + 1] = {name = "water", position = {x, y}}
        lab_tiles[#lab_tiles + 1] = {name = "lab-dark-1", position = {x, y}}
      end
    end
    surface().set_tiles(water_tiles)
    for _, proto in ipairs({"character", "tank", "spidertron"}) do
      local pos = remote.call("bte-stargate-test", "random_location", "player", "nauvis", proto)
      expect(proto .. " skips an all-water chunk", pos ~= nil and not (pos.x >= 0 and pos.x < 32 and pos.y >= 0 and pos.y < 32), true)
      if pos then
        local tile = surface().get_tile(math.floor(pos.x), math.floor(pos.y))
        expect(proto .. " lands on non-water ground", not tile.collides_with("water_tile"), true)
      end
    end
    surface().set_tiles(lab_tiles)

    -- Legacy 0.1.0 save-upgrade migration & force merges.
    local legacy_force = game.create_force("bte-test-legacy")
    legacy_force.technologies["bte-stargate-multiple-gates"].researched = true
    local merged_force = game.create_force("bte-test-merged")
    local fs = game.create_surface("bte-test-forces")
    fs.generate_with_lab_tiles = true
    fs.request_to_generate_chunks({0, 0}, 2)
    fs.force_generate_chunk_requests()
    local fg1 = assert(fs.create_entity({name = GATE, position = {0, 0}, force = legacy_force, raise_built = true}))
    local fg2 = assert(fs.create_entity({name = GATE, position = {20, 0}, force = legacy_force, raise_built = true}))
    remote.call("bte-stargate-test", "force_legacy_state", fg1.unit_number, fg2.unit_number, "single")
    remote.call("bte-stargate-test", "rebuild")
    for _, tech_name in ipairs({"bte-stargate-experimental-gates",
        "bte-stargate-rail-transit"}) do
      expect("legacy save migration unlocks " .. tech_name, legacy_force.technologies[tech_name].researched, true)
    end
    merged_force.technologies["bte-stargate-experimental-gates"].researched = true
    game.merge_forces(legacy_force, merged_force)

    -- Surface deletion while a site, a gate, and a character in limbo reference that surface.
    local ds = game.create_surface("bte-test-delete")
    ds.generate_with_lab_tiles = true
    ds.request_to_generate_chunks({0, 0}, 2)
    ds.force_generate_chunk_requests()
    ds.create_entity({name = SITE, position = {-24, 0}, force = "player", raise_built = true})
    ds.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    local dp = ds.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    dp.power_production, dp.electric_buffer_size, dp.energy = 1e9, 1e10, 1e10
    local dg = assert(ds.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local nauvis_anchor = surface().create_entity({name = GATE, position = {80, 80}, force = "player", raise_built = true})
    connect(dg, nauvis_anchor)
    storage.debt = {fs = fs, fg1 = fg1, fg2 = fg2, merged = merged_force, ds = ds, dg = dg, anchor = nauvis_anchor}
  end},

  {320, function()
    local debt = storage.debt
    expect("force merge preserves station research", debt.merged.technologies["bte-stargate-rail-transit"].researched, true)
    -- A pair whose gates come to belong to different forces stays paired.
    debt.fg2.force = game.forces["enemy"]
    debt.dchar = debt.ds.create_entity({name = "character", position = {1, 3}, force = "player"})
  end},

  {15, function()
    local debt = storage.debt
    expect("traveller entered limbo before origin surface deletion",
      debt.dchar.valid and debt.dchar.surface.name, "bte-stargate-limbo")
    game.delete_surface(debt.ds)
  end},

  {330, function()
    local debt = storage.debt
    expect("a pair survives a change of force", remote.call("bte-stargate-test", "state", debt.fg1.unit_number).partner, debt.fg2.unit_number)
    game.delete_surface(debt.fs)
    expect("traveller from a deleted surface recovers safely onto a valid surface",
      debt.dchar.valid and debt.dchar.surface.valid and debt.dchar.surface.name ~= "bte-stargate-limbo", true)
    debt.dchar.destroy()
    debt.anchor.destroy()

    -- Blocked arrivals, character conservation, trains_limit, mid-transfer pair refusal,
    -- and industrial train conservation.
    local ca_s = game.create_surface("bte-test-cons-a")
    local cb_s = game.create_surface("bte-test-cons-b")
    for _, s in ipairs({ca_s, cb_s}) do
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 40}, 4)
      s.force_generate_chunk_requests()
      s.create_entity({name = "substation", position = {-10, -6}, force = "player"})
      local p = s.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
      p.power_production, p.electric_buffer_size, p.energy = 2e9, 1e10, 1e10
    end
    local ca = assert(ca_s.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local cb = assert(cb_s.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local cc = ca_s.create_entity({name = GATE, position = {30, 0}, force = "player", raise_built = true})
    connect(ca, cb)
    -- Surround cb outside its (-6,-6)..(8,8) footprint with water and wall off its open lanes so
    -- Gate.arrival(cb) finds no non-colliding spot while cb itself stays intact.
    local flood, walls = {}, {}
    for x = -28, 30 do
      for y = -28, 36 do
        if x < -6 or x > 8 or y < -6 or y > 8 then
          flood[#flood + 1] = {name = "water", position = {x, y}}
        end
      end
    end
    cb_s.set_tiles(flood)
    for x = -6, 8, 2 do
      for y = -6, 8, 2 do
        local w = cb_s.create_entity({name = "tank", position = {x, y}, force = "player"})
        if w then
          w.destructible = false
          w.disabled_by_script = true
          walls[#walls + 1] = w
        end
      end
    end
    debt.ca_s, debt.cb_s, debt.ca, debt.cb, debt.cc, debt.walls = ca_s, cb_s, ca, cb, cc, walls
  end},

  {320, function()
    local debt = storage.debt
    debt.blocked_tank = debt.ca_s.create_entity({name = "tank", position = {1, 3}, force = "player"})
    debt.crash = {}
  end},

  {350, function()
    local debt = storage.debt
    expect("a blocked arrival neither returns nor survives a crash into something indestructible",
      debt.blocked_tank.valid or #debt.ca_s.find_entities_filtered({name = "tank"}) > 0, false)
    expect("its loss is credited so that the game raises the alert", (debt.crash.silent or 0) == 0 and debt.crash.alerting, 1)
    debt.crash = {}
    -- Now everything in the way is about to break.
    for _, w in ipairs(debt.walls) do w.destructible, w.health = true, 10 end
    debt.blocked_tank = debt.ca_s.create_entity({name = "tank", position = {1, 3}, force = "player"})
    debt.blocked_character = debt.ca_s.create_entity({name = "character", position = {-1.5, 3}, force = "player"})
  end},

  {209, function()
    local debt = storage.debt
    local tank, standing = debt.blocked_tank, 0
    for _, w in ipairs(debt.walls) do if w.valid then standing = standing + 1 end end
    expect("a tank breaks what it comes out onto and drives into, and no more (" .. standing .. " of " .. #debt.walls .. " left)",
      standing < #debt.walls and standing >= #debt.walls - 12, true)
    -- Those it drives into afterwards are the game's own collisions, which it credits to the driver's force.
    expect("what it comes out onto raises the alert", (debt.crash.alerting or 0) > 0, true)
    debt.crash = nil
    expect("and survives, damaged, where it came out", tank.valid and tank.surface == debt.cb_s
      and math.abs(tank.position.x - 1) < 0.2 and tank.position.y < 8 and tank.health > 1000, true)
    tank.destroy()
    if debt.blocked_character.valid then debt.blocked_character.destroy() end
    -- Restore solid ground on cb_s, then test rich character conservation + industrial train conservation.
    for _, w in ipairs(debt.walls) do
      if w.valid then
        w.destroy()
      end
    end
    local dry = {}
    for x = -28, 30 do
      for y = -28, 36 do
        if x < -6 or x > 8 or y < -6 or y > 8 then
          dry[#dry + 1] = {name = "lab-dark-1", position = {x, y}}
        end
      end
    end
    debt.cb_s.set_tiles(dry)
    feed(debt.cb)

    local rich = debt.ca_s.create_entity({name = "character", position = {1, 10}, force = "player"})
    rich.health = 137
    local armor_inv = rich.get_inventory(defines.inventory.character_armor)
    armor_inv.insert({name = "power-armor-mk2", count = 1})
    local grid = armor_inv[1].grid
    local shield_eq = grid.put({name = "energy-shield-equipment"})
    local batt_eq = grid.put({name = "battery-equipment"})
    shield_eq.shield = shield_eq.max_shield
    shield_eq.energy = shield_eq.max_energy
    batt_eq.energy = 1234567
    local main_inv = rich.get_main_inventory()
    main_inv.insert({name = "iron-plate", count = 17, quality = RARE})
    if SPACE_AGE then
      main_inv.insert({name = "yumako", count = 1})
      main_inv.find_item_stack("yumako").spoil_percent = 0.5
    end
    main_inv.insert({name = "bte-stargate-test-tagged", count = 1})
    main_inv.find_item_stack("bte-stargate-test-tagged").tags = {expedition = "chulak", hop = 7}
    main_inv.insert({name = "firearm-magazine", count = 1})
    main_inv.find_item_stack("firearm-magazine").ammo = 4
    main_inv.insert({name = "repair-pack", count = 1})
    main_inv.find_item_stack("repair-pack").durability = 111
    rich.teleport({1, 3})
    debt.rich = rich
  end},

  {360, function()
    local debt = storage.debt
    local rich = debt.rich
    expect("character arrives on partner surface", rich.valid and rich.surface == debt.cb_s, true)
    expect("character partial health preserved (not reset to 250)", rich.health >= 137 and rich.health < 200, true)
    local grid = rich.get_inventory(defines.inventory.character_armor)[1].grid
    expect("character armor shield HP preserved", grid.shield == grid.max_shield and grid.shield > 0, true)
    expect("character armor battery energy preserved", math.abs(grid.available_in_batteries - 1234567) < 100, true)
    local inv = rich.get_main_inventory()
    expect("character rare item preserved", inv.get_item_count({name = "iron-plate", quality = RARE}), 17)
    if SPACE_AGE then
      local ystack = inv.find_item_stack("yumako")
      expect("character item spoilage preserved", ystack ~= nil and math.abs(ystack.spoil_percent - 0.5) < 0.05, true)
    end
    local tstack = inv.find_item_stack("bte-stargate-test-tagged")
    expect("character item tags preserved", tstack ~= nil and tstack.tags.expedition == "chulak" and tstack.tags.hop == 7, true)
    local astack = inv.find_item_stack("firearm-magazine")
    expect("character partial magazine preserved", astack ~= nil and astack.ammo == 4, true)
    local rstack = inv.find_item_stack("repair-pack")
    expect("character tool durability preserved", rstack ~= nil and math.abs(rstack.durability - 111) < 0.01, true)
    rich.destroy()
    call("set_enabled", debt.ca.unit_number, false)
    expect("enable two-way on both stations", call("set_duplex", debt.ca.unit_number, true), true)
    expect("each gate keeps its own direction", call("set_duplex", debt.cb.unit_number, true), true)
  end},
  {270, function()
    local debt = storage.debt
    -- Switch ca and cb to station mode, test trains_limit = 0, mid-transfer pair refusal, and full train conservation.
    expect("ca enters station mode", remote.call("bte-stargate-test", "set_station", debt.ca.unit_number, "right"), true)
    expect("cb enters station mode", remote.call("bte-stargate-test", "set_station", debt.cb.unit_number, "left"), true)
    call("set_enabled", debt.ca.unit_number, true)
    for _, s in ipairs({debt.ca_s, debt.cb_s}) do
      for y = 9, 121, 2 do
        s.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      end
    end
    local temp_stop = debt.cb_s.create_entity({name = "train-stop", position = {1, 71}, direction = defines.direction.south, force = "player"})
    temp_stop.backer_name = "bte-test-temp-stop"
    local final_stop = debt.cb_s.create_entity({name = "train-stop", position = {1, 105}, direction = defines.direction.south, force = "player"})
    final_stop.backer_name = "bte-test-final-stop"
    local src_rail = debt.ca_s.find_entities_filtered({name = "straight-rail", position = {3, 115}})[1]

    local gate_stop = remote.call("bte-stargate-test", "station", debt.ca.unit_number)
    gate_stop.trains_limit = 0

    local loco = debt.ca_s.create_entity({name = "locomotive", position = {3, 30}, direction = defines.direction.north, force = "player", quality = RARE})
    local cargo = debt.ca_s.create_entity({name = "cargo-wagon", position = {3, 37}, direction = defines.direction.north, force = "player", quality = RARE})
    local fluid = debt.ca_s.create_entity({name = "fluid-wagon", position = {3, 44}, direction = defines.direction.north, force = "player"})
    local arty = debt.ca_s.create_entity({name = "artillery-wagon", position = {3, 51}, direction = defines.direction.north, force = "player"})

    loco.insert({name = "nuclear-fuel", count = 1})
    loco.burner.currently_burning = "nuclear-fuel"
    loco.burner.remaining_burning_fuel = 5e8
    local lgrid = loco.grid
    local lshield = lgrid.put({name = "energy-shield-equipment"})
    local lbatt = lgrid.put({name = "battery-equipment"})
    lshield.shield = lshield.max_shield
    lshield.energy = lshield.max_energy
    lbatt.energy = 555555

    local cinv = cargo.get_inventory(defines.inventory.cargo_wagon)
    cinv.set_bar(8)
    cinv.set_filter(1, "iron-plate")
    cinv.insert({name = "iron-plate", count = 25, quality = RARE})
    if SPACE_AGE then
      cinv.insert({name = "yumako", count = 1})
      cinv.find_item_stack("yumako").spoil_percent = 0.5
    end
    cinv.insert({name = "bte-stargate-test-tagged", count = 1})
    cinv.find_item_stack("bte-stargate-test-tagged").tags = {cargo = "naquadah", lot = 9}
    cinv.insert({name = "firearm-magazine", count = 1})
    cinv.find_item_stack("firearm-magazine").ammo = 3
    cinv.insert({name = "repair-pack", count = 1})
    cinv.find_item_stack("repair-pack").durability = 99

    fluid.insert_fluid({name = "steam", amount = 12500, temperature = 500})
    arty.get_inventory(defines.inventory.artillery_wagon_ammo).insert({name = "artillery-shell", count = 5})

    local sched = loco.train.get_schedule()
    sched.add_record({station = gate_stop.backer_name, wait_conditions = {}})
    sched.add_record({station = "bte-test-temp-stop", temporary = true, wait_conditions = {{type = "time", ticks = 6000}}})
    sched.add_record({station = "bte-test-final-stop", wait_conditions = {{type = "time", ticks = 6000}}})
    sched.add_record({rail = src_rail, wait_conditions = {{type = "time", ticks = 60}}})
    sched.go_to_station(1)
    loco.train.manual_mode = false
    debt.gate_stop, debt.loco = gate_stop, loco
  end},

  {25, function()
    local debt = storage.debt
    expect("trains_limit = 0 holds automatic train in destination_full",
      debt.loco.valid and debt.loco.train.state, defines.train_state.destination_full)
    debt.gate_stop.trains_limit = 1
    debt.watch_pair = true
  end},

  {320, function()
    local debt = storage.debt
    storage.debt = nil
    expect("unpairing is refused mid-train-transfer", debt.mid_unpair, false)
    expect("re-pairing partner is refused mid-train-transfer", debt.mid_repair, false)
    expect("active pairing stayed intact across refused mid-transfer edits",
      remote.call("bte-stargate-test", "state", debt.ca.unit_number).partner, debt.cb.unit_number)

    local loco = debt.cb_s.find_entities_filtered({type = "locomotive"})[1]
    local cargo = debt.cb_s.find_entities_filtered({type = "cargo-wagon"})[1]
    local fluid = debt.cb_s.find_entities_filtered({type = "fluid-wagon"})[1]
    local arty = debt.cb_s.find_entities_filtered({type = "artillery-wagon"})[1]
    expect("all 4 industrial carriages arrived coupled",
      loco ~= nil and cargo ~= nil and fluid ~= nil and arty ~= nil and #loco.train.carriages == 4, true)
    expect("locomotive rare quality preserved", loco.quality.name, RARE)
    expect("locomotive burner fuel progress preserved",
      loco.burner.currently_burning ~= nil and loco.burner.remaining_burning_fuel > 1e8, true)
    expect("locomotive equipment shield & battery preserved",
      loco.grid.shield == loco.grid.max_shield and loco.grid.shield > 0 and math.abs(loco.grid.available_in_batteries - 555555) < 100, true)

    expect("cargo wagon rare quality preserved", cargo.quality.name, RARE)
    local cinv = cargo.get_inventory(defines.inventory.cargo_wagon)
    expect("cargo wagon inventory bar preserved", cinv.get_bar(), 8)
    local filt = cinv.get_filter(1)
    expect("cargo wagon slot filter preserved", filt and filt.name, "iron-plate")
    expect("cargo wagon rare stack preserved", cinv.get_item_count({name = "iron-plate", quality = RARE}), 25)
    if SPACE_AGE then
      local cy = cinv.find_item_stack("yumako")
      expect("cargo wagon spoilage preserved", cy ~= nil and math.abs(cy.spoil_percent - 0.5) < 0.05, true)
    end
    local ct = cinv.find_item_stack("bte-stargate-test-tagged")
    expect("cargo wagon item tags preserved", ct ~= nil and ct.tags.cargo == "naquadah" and ct.tags.lot == 9, true)
    local ca_ammo = cinv.find_item_stack("firearm-magazine")
    expect("cargo wagon partial ammo preserved", ca_ammo ~= nil and ca_ammo.ammo == 3, true)
    local cr = cinv.find_item_stack("repair-pack")
    expect("cargo wagon tool durability preserved", cr ~= nil and math.abs(cr.durability - 99) < 0.01, true)

    local steam = fluid.get_fluid(1)
    expect("fluid wagon amount and 500C temperature preserved",
      steam ~= nil and steam.name == "steam" and math.abs(steam.amount - 12500) < 1 and math.abs(steam.temperature - 500) < 0.5, true)
    expect("artillery wagon shells preserved",
      arty.get_inventory(defines.inventory.artillery_wagon_ammo).get_item_count("artillery-shell"), 5)

    local records = loco.train.get_schedule().get_records()
    local saw_temp, saw_rail = false, false
    for _, rec in ipairs(records or {}) do
      if rec.station == "bte-test-temp-stop" and rec.temporary then
        saw_temp = true
      end
      if rec.rail ~= nil then
        saw_rail = true
      end
    end
    expect("temporary schedule stop preserved across clone", saw_temp, true)
    expect("source-surface rail schedule record dropped", saw_rail, false)

    game.delete_surface(debt.ca_s)
    game.delete_surface(debt.cb_s)
  end, ready = function()
    return remote.call("bte-stargate-test", "rail_transfers") == 0
  end},

  -- Frost on Aquilo: an unheated gate freezes (no charge, iced base and arch), and a site
  -- shows its frozen picture through its thermometer while it keeps working; heat pipes thaw both.
  {5, function()
    if not SPACE_AGE then
      return
    end
    local fs = game.planets["aquilo"].create_surface()
    fs.request_to_generate_chunks({0, 0}, 3)
    fs.force_generate_chunk_requests()
    local tiles = {}
    for x = -64, 32 do
      for y = -24, 24 do
        tiles[#tiles + 1] = {name = "lab-dark-1", position = {x, y}}
      end
    end
    fs.set_tiles(tiles)
    fs.create_entity({name = "substation", position = {-10, -10}, force = "player"})
    local power = fs.create_entity({name = "bte-stargate-test-power", position = {-12, -10}, force = "player"})
    power.power_production, power.electric_buffer_size, power.energy = 1e9, 1e10, 1e10
    local gate = fs.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
    call("set_keep_charged", gate.unit_number, true)
    local site = fs.create_entity({name = SITE, position = {-40, 0}, force = "player", raise_built = true})
    storage.frost = {fs = fs, gate = gate, site = site}
  end},

  {120, function()
    local f = storage.frost
    if not f then
      return
    end
    expect("a frozen gate does not charge", call("charge", f.gate.unit_number), 0)
    call("set_charge", f.gate.unit_number, 5e9)
  end},

  {6, function()
    local f = storage.frost
    if not f then
      return
    end
    expect("a frozen gate hides its charge", call("state", f.gate.unit_number).console_charge, nil)
    ---@param name string
    ---@return integer
    local count = function(name) return #f.fs.find_entities_filtered({name = name}) end
    expect("an unheated gate on Aquilo is frozen", f.gate.frozen, true)
    expect("a frozen gate stays closed", f.gate.disabled_by_script, true)
    local body = f.fs.find_entities_filtered({name = "bte-stargate-body"})[1]
    local top = f.fs.find_entities_filtered({name = "bte-stargate-top"})[1]
    expect("a frozen gate shows its frozen building", body and body.graphics_variation, 2)
    expect("a frozen gate shows its frozen arc", top and top.graphics_variation, 2)
    local devices = f.fs.find_entities_filtered({name = "bte-stargate-devices"})[1]
    expect("a frozen gate shows its frozen corner devices", devices and devices.graphics_variation, 2)
    expect("a cold site gets a thermometer", count("bte-stargate-thermometer"), 1)
    expect("a cold site shows its frozen picture", count("bte-stargate-site-frost"), 1)
    expect("a cold site still takes its materials",
      f.site.get_inventory(defines.inventory.chest).insert({name = "tungsten-plate", count = 50}), 50)
    -- Heat lines along the gate's east edge (its footprint ends at x 7.9) and the site's (-32.1).
    for _, x in ipairs({8.5, -31.5}) do
      local source = f.fs.create_entity({name = "heat-interface", position = {x, -7.5}, force = "player"})
      source.set_heat_setting({temperature = 1000, mode = "at-least"})
      for y = -6.5, 8.5 do
        f.fs.create_entity({name = "heat-pipe", position = {x, y}, force = "player"})
      end
    end
  end},

  {600, function()
    local f = storage.frost
    if not f then
      return
    end
    storage.frost = nil
    ---@param name string
    ---@return integer
    local count = function(name) return #f.fs.find_entities_filtered({name = name}) end
    expect("a heated gate thaws", f.gate.frozen, false)
    expect("a thawed gate shows its charge", call("state", f.gate.unit_number).console_charge ~= nil, true)
    expect("a thawed gate charges", remote.call("bte-stargate-test", "charge", f.gate.unit_number) > 0, true)
    local body = f.fs.find_entities_filtered({name = "bte-stargate-body"})[1]
    expect("a thawed gate shows its lit building", body and body.graphics_variation, 1)
    expect("a heated site loses its frozen picture", count("bte-stargate-site-frost"), 0)
    f.site.destroy({raise_destroy = true})
  end},

  {40, function()
    local fs = game.get_surface("aquilo")
    if not fs then
      return
    end
    expect("a removed site takes its thermometer with it", #fs.find_entities_filtered({name = "bte-stargate-thermometer"}), 0)
    game.delete_surface(fs)
  end},
  -- Mining a half-filled site returns the kit and everything delivered, and builds nothing.
  {5, function()
    local half = build_site(20)
    half.insert({name = BULK, count = 100})
    local bag = game.create_inventory(10)
    half.mine({inventory = bag})
    expect("mined site returns its kit", bag.get_item_count("bte-stargate-construction-kit"), 1)
    expect("mined site returns its delivery", bag.get_item_count(BULK), 100)
    bag.destroy()
    expect("mining builds nothing", #entities(ASSEMBLING) + #entities(GATE), 0)
    -- Checked here, long after the spidertron was held, so no earlier step's timing moves.
    expect("a spidertron's hold ends after one second", remote.call("bte-stargate-test", "can_enter", storage.held_spider, storage.held_gate), true)
    storage.held_spider.destroy()
    -- A gate on a network with no generation receives nothing and stands unlit; with generation it
    -- charges with red lights.
    local dead = game.create_surface("bte-test-dead-grid")
    assert(dead)
    dead.generate_with_lab_tiles = true
    dead.request_to_generate_chunks({0, 0}, 2)
    dead.force_generate_chunk_requests()
    dead.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    storage.dead_gate = dead.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
    connect(storage.dead_gate, assert(dead.create_entity({name = GATE, position = {24, 0}, force = "player", raise_built = true})))
  end},
  {10, function()
    local dead = game.surfaces["bte-test-dead-grid"]
    local function body() return dead.find_entities_filtered({name = "bte-stargate-body"})[1].graphics_variation end
    expect("a gate on a network with no generation stands unlit", body(), 3)
    local source = dead.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
  end},
  {10, function()
    local dead = game.surfaces["bte-test-dead-grid"]
    expect("once power arrives it charges with red lights",
      dead.find_entities_filtered({name = "bte-stargate-body"})[1].graphics_variation == 1
        and call("field", storage.dead_gate.unit_number, "lamps").tint, "red")
    game.delete_surface(dead)

    -- 1. Off-grid enabled and keep-charged gates leave the per-tick active set, decay analytically,
    -- and wake automatically as soon as an electric network reaches them.
    local og = game.create_surface("bte-test-offgrid-sleep")
    assert(og)
    og.generate_with_lab_tiles = true
    og.request_to_generate_chunks({0, 0}, 3)
    og.force_generate_chunk_requests()
    local og1 = assert(og.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local og2 = assert(og.create_entity({name = GATE, position = {24, 0}, force = "player", raise_built = true}))
    remote.call("bte-stargate-test", "set_charge", og1.unit_number, 0.15e9)
    remote.call("bte-stargate-test", "set_enabled", og2.unit_number, false)
    local og1_pole = assert(og.create_entity({name = "substation", position = {-10, -6}, force = "player"}))
    connect(og1, assert(og.create_entity({name = GATE, position = {48, 0}, force = "player", raise_built = true})))
    og1_pole.destroy()
    remote.call("bte-stargate-test", "set_keep_charged", og2.unit_number, true)
    -- Clean up any leftover gates on earlier test surfaces so active_gates counts only ours.
    for _, s in pairs(game.surfaces) do
      if s ~= og and s.name ~= "nauvis" and s.name ~= "bte-stargate-limbo" then
        for _, g in pairs(s.find_entities_filtered({name = GATE})) do
          g.destroy({raise_destroy = true})
        end
      end
    end
    storage.reg = {og = og, og1 = og1, og2 = og2}
  end},

  {60, function()
    local reg = storage.reg
    expect("off-grid enabled and keep-charged gates leave the per-tick active set",
      remote.call("bte-stargate-test", "active_gates"), 0)
    local expected_og = 0.5 * math.exp(-0.005 * 1)
    local actual_og = remote.call("bte-stargate-test", "charge", reg.og1.unit_number)
    expect("an off-grid enabled gate decays analytically while asleep (" .. actual_og .. ")",
      math.abs(actual_og - expected_og) < 0.003, true)
    -- Connecting power wakes both off-grid gates within one 3-tick poll.
    reg.og.create_entity({name = "substation", position = {-10, -6}, force = "player"})
    reg.og.create_entity({name = "substation", position = {14, -6}, force = "player"})
    local p1 = reg.og.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
    local p2 = reg.og.create_entity({name = "bte-stargate-test-power", position = {12, -6}, force = "player"})
    p1.power_production, p1.electric_buffer_size, p1.energy = 1e9, 1e10, 1e10
    p2.power_production, p2.electric_buffer_size, p2.energy = 1e9, 1e10, 1e10
    reg.og1_before = actual_og
  end},

  {12, function()
    local reg = storage.reg
    expect("connecting power wakes an off-grid enabled gate",
      remote.call("bte-stargate-test", "charge", reg.og1.unit_number) > reg.og1_before, true)
    expect("connecting power wakes an off-grid keep-charged gate",
      remote.call("bte-stargate-test", "charge", reg.og2.unit_number) > 0, true)

    -- 2. GUI circuit constant int32 clamping & no-copy-paste gate flags.
    remote.call("bte-stargate-test", "write_condition_values", reg.og1.unit_number,
      {type = "virtual", name = "signal-A"}, 1, "9999999999")
    expect("huge positive circuit constant clamps to int32 max",
      call("state", reg.og1.unit_number).activate.constant, 2147483647)
    remote.call("bte-stargate-test", "write_condition_values", reg.og1.unit_number,
      {type = "virtual", name = "signal-A"}, 2, "-9999999999")
    expect("huge negative circuit constant clamps to int32 min",
      call("state", reg.og1.unit_number).activate.constant, -2147483648)
    expect("finished gate forbids copy-paste", prototypes.entity[GATE].allow_copy_paste, false)
    expect("assembling gate forbids copy-paste", prototypes.entity[ASSEMBLING].allow_copy_paste, false)
    game.delete_surface(reg.og)

    -- 3. Immediate cleanup of assembling progress bar, Aquilo site frost & thermometer, and cold_key rebuild race.
    local cs = game.create_surface("bte-test-cleanup")
    cs.generate_with_lab_tiles = true
    cs.request_to_generate_chunks({0, 0}, 3)
    cs.force_generate_chunk_requests()
    local build_site_ent = assert(cs.create_entity({name = SITE, position = {0, 0}, force = "player", raise_built = true}))
    local inv = assert(build_site_ent.get_inventory(defines.inventory.chest))
    for slot = 1, #inv do
      local f = inv.get_filter(slot)
      ---@cast f {name:string}?
      if f then
        inv[slot].set_stack({name = f.name, count = prototypes.item[f.name].stack_size})
      end
    end
    reg.cs = cs
    if SPACE_AGE then
      local aq = game.planets["aquilo"].create_surface()
      aq.request_to_generate_chunks({0, 0}, 3)
      aq.force_generate_chunk_requests()
      local tiles = {}
      for x = -48, 48 do
        for y = -20, 20 do
          tiles[#tiles + 1] = {name = "lab-dark-1", position = {x, y}}
        end
      end
      aq.set_tiles(tiles)
      reg.aq = aq
      reg.aq_s1 = aq.create_entity({name = SITE, position = {0, 0}, force = "player", raise_built = true})
      reg.aq_s2 = aq.create_entity({name = SITE, position = {24, 0}, force = "player", raise_built = true})
    end
  end},

  {120, function()
    local reg = storage.reg
    local asm = reg.cs.find_entities_filtered({name = ASSEMBLING})[1]
    expect("filled site switched to assembling gate", asm ~= nil, true)
    ---@param surf LuaSurface
    ---@return integer
    local function count_rects(surf)
      local n = 0
      for _, obj in pairs(rendering.get_all_objects("bte-stargate")) do
        if obj.valid and obj.type == "rectangle" and obj.surface == surf then
          n = n + 1
        end
      end
      return n
    end
    expect("assembling gate drew two progress-bar rectangles", count_rects(reg.cs), 2)
    asm.destroy({raise_destroy = true})
    expect("destroying assembling gate removes progress-bar rectangles on the same tick", count_rects(reg.cs), 0)
    game.delete_surface(reg.cs)

    if SPACE_AGE and reg.aq then
      local aq = reg.aq
      expect("both cold Aquilo sites froze", #aq.find_entities_filtered({name = "bte-stargate-site-frost"}), 2)
      reg.aq_s1.destroy({raise_destroy = true})
      expect("destroying cold site removes its frost overlay on the same tick",
        #aq.find_entities_filtered({name = "bte-stargate-site-frost"}), 1)
      expect("destroying cold site removes its thermometer on the same tick",
        #aq.find_entities_filtered({name = "bte-stargate-thermometer"}), 1)
      -- Silent destroy + immediate rebuild at the exact same footprint before the 30-tick sweep:
      reg.aq_s2.destroy()
      reg.aq_s2_rebuilt = aq.create_entity({name = SITE, position = {24, 0}, force = "player", raise_built = true})
    end
  end},

  {35, function()
    local reg = storage.reg
    if SPACE_AGE and reg.aq then
      expect("rebuilt cold site keeps its thermometer and frost across delayed cleanup",
        #reg.aq.find_entities_filtered({name = "bte-stargate-thermometer"}) == 1
          and #reg.aq.find_entities_filtered({name = "bte-stargate-site-frost"}) == 1, true)
      game.delete_surface(reg.aq)
    end

    -- 4. Train Group with temporary stops (interrupts), dead-partner signal guard, clone_area, and chained foot run_out.
    local s1 = game.create_surface("bte-test-reg-a")
    local s2 = game.create_surface("bte-test-reg-b")
    for _, s in ipairs({s1, s2}) do
      s.generate_with_lab_tiles = true
      s.request_to_generate_chunks({0, 40}, 6)
      s.force_generate_chunk_requests()
      s.create_entity({name = "substation", position = {-8, 0}, force = "player"})
      local p = s.create_entity({name = "bte-stargate-test-power", position = {-10, 0}, force = "player"})
      p.power_production, p.electric_buffer_size, p.energy = 10e9, 10e9, 10e9
    end
    local ga = assert(s1.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    local gb = assert(s2.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true}))
    station(ga, "right")
    station(gb, "left")
    connect(ga, gb)
    for y = 9, 89, 2 do
      s1.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
      s2.create_entity({name = "straight-rail", position = {3, y}, direction = defines.direction.north, force = "player"})
    end
    s1.create_entity({name = "train-stop", position = {5, 85}, direction = defines.direction.north, force = "player"}).backer_name = "bte-reg-mine"
    s2.create_entity({name = "train-stop", position = {1, 85}, direction = defines.direction.south, force = "player"}).backer_name = "bte-reg-smelter"

    local loco = s1.create_entity({name = "locomotive", position = {3, 24}, direction = defines.direction.north, force = "player"})
    ---@cast loco -nil
    loco.insert({name = "nuclear-fuel", count = 2})
    for w = 1, 3 do
      s1.create_entity({name = "cargo-wagon", position = {3, 24 + w * 7}, direction = defines.direction.north, force = "player"})
    end
    local sched = loco.train.get_schedule()
    sched.group = "bte-reg-interrupt-group"
    sched.set_records({{station = "bte-reg-mine", wait_conditions = {{type = "time", ticks = 60000}}}})
    sched.set_interrupts({{name = "Deliver", conditions = {{type = "full"}}, targets = {{station = "bte-reg-smelter"}}}})
    local ga_stop = remote.call("bte-stargate-test", "station", ga.unit_number).backer_name
    sched.add_record({station = ga_stop, temporary = true, wait_conditions = {{type = "time", ticks = 600}}, index = {schedule_index = 2}})
    sched.add_record({station = "bte-reg-smelter", temporary = true, wait_conditions = {{type = "time", ticks = 60000}}, index = {schedule_index = 3}})
    sched.go_to_station(2)
    loco.train.manual_mode = false

    -- Chained foot jump setup: pa -> pb, with open pc -> pd in the way. The gates overlap, as built by a
    -- script, so that the 6.5-tile run out of pb (from y 4.75) ends in pc's portal (y 9 to 11.5).
    local pa = assert(s1.create_entity({name = GATE, position = {-36, 0}, force = "player", raise_built = true}))
    local pb = assert(s2.create_entity({name = GATE, position = {-36, 0}, force = "player", raise_built = true}))
    local pc = assert(s2.create_entity({name = GATE, position = {-36, 7}, force = "player", raise_built = true}))
    local pd = assert(s1.create_entity({name = GATE, position = {-36, 30}, force = "player", raise_built = true}))
    s1.create_entity({name = "substation", position = {-44, 0}, force = "player"})
    local pp1 = s1.create_entity({name = "bte-stargate-test-power", position = {-46, 0}, force = "player"})
    pp1.power_production, pp1.electric_buffer_size, pp1.energy = 10e9, 10e9, 10e9
    s2.create_entity({name = "substation", position = {-44, 14}, force = "player"})
    local pp2 = s2.create_entity({name = "bte-stargate-test-power", position = {-46, 14}, force = "player"})
    pp2.power_production, pp2.electric_buffer_size, pp2.energy = 10e9, 10e9, 10e9
    connect(pa, pb)
    connect(pc, pd)
    reg.s1, reg.s2, reg.ga, reg.gb, reg.pa, reg.pb, reg.pc, reg.pd = s1, s2, ga, gb, pa, pb, pc, pd
  end},

  {712, function()
    local reg = storage.reg
    local arrived = reg.s2.find_entities_filtered({type = "locomotive", area = {{-5, 0}, {10, 95}}})[1]
    expect("grouped interrupt train arrived coupled", arrived ~= nil and #arrived.train.carriages, 4)
    local sch = arrived.train.get_schedule()
    expect("grouped interrupt train stays in its group", sch.group, "bte-reg-interrupt-group")
    expect("grouped interrupt train keeps its interrupt", #(sch.get_interrupts() or {}), 1)
    expect("grouped interrupt train removes gate temp stop without duplicating remaining temp stops",
      sch.get_record_count(), 2)
    local r2 = sch.get_record({schedule_index = 2})
    expect("grouped interrupt train heads to its single remaining temp stop",
      r2 and r2.station == "bte-reg-smelter" and r2.temporary == true and sch.current == 2, true)
    for _, car in pairs(arrived.train.carriages) do
      car.destroy()
    end

    -- Clone area over station gate ga + a construction site:
    local src_site = reg.s1.create_entity({name = SITE, position = {24, 0}, force = "player", raise_built = true})
    reg.s1.clone_area({
      source_area = {{-8, -8}, {36, 10}},
      destination_area = {{52, -8}, {96, 10}},
      destination_surface = reg.s1,
      clone_entities = true
    })
    local cloned_gate = reg.s1.find_entities_filtered({name = GATE, area = {{52, -8}, {72, 10}}})[1]
    local cloned_site = reg.s1.find_entities_filtered({name = SITE, area = {{74, -8}, {96, 10}}})[1]
    expect("cloned gate is registered automatically",
      cloned_gate ~= nil and remote.call("bte-stargate-test", "state", cloned_gate.unit_number) ~= nil, true)
    expect("cloned gate has exactly one body and capacitor and no duplicate station",
      #reg.s1.find_entities_filtered({name = "bte-stargate-body", area = {{52, -8}, {72, 10}}}) == 1
        and #reg.s1.find_entities_filtered({name = "bte-stargate-capacitor", area = {{52, -8}, {72, 10}}}) == 1
        and #reg.s1.find_entities_filtered({name = "bte-stargate-station", area = {{52, -8}, {72, 10}}}) == 0, true)
    expect("cloned construction site has filtered slots",
      cloned_site ~= nil and cloned_site.get_inventory(defines.inventory.chest).get_filter(1) ~= nil, true)
    src_site.destroy({raise_destroy = true})

    -- Start chained walker into pa -> pb -> run_out into pc!
    reg.chain_walker = reg.s1.create_entity({name = "character", position = {-35, 3}, force = "player"})
  end, ready = function()
    local arrived = storage.reg.s2.find_entities_filtered({type = "locomotive", area = {{-5, 0}, {10, 95}}})[1]
    return arrived ~= nil and #arrived.train.carriages == 4 and remote.call("bte-stargate-test", "rail_transfers") == 0
  end},

  {6, function()
    local reg = storage.reg
    -- Dead-partner signal guard: ga is open and empty exit on gb makes entry signal green; silent gb.destroy() must close it.
    local entry_sig = reg.s1.find_entities_filtered({name = "bte-stargate-entry-signal", area = {{-5, 0}, {10, 10}}})[1]
    expect("entry signal is green before partner dies", entry_sig.signal_state, defines.signal_state.open)
    reg.gb.destroy()
  end},

  {6, function()
    local reg = storage.reg
    local entry_ctrl = reg.s1.find_entities_filtered({name = "bte-stargate-entry-control", area = {{-5, 0}, {10, 10}}})[1]
    expect("entry control closes immediately on next check when partner was destroyed without event",
      entry_ctrl.get_control_behavior().enabled, true)
  end},

  {210, function()
    local reg = storage.reg
    local w = reg.chain_walker
    expect("chained walker entered second limbo transit from run_out (" .. serpent.line(w.valid and w.position) .. ")", w.valid and w.surface.name, "bte-stargate-limbo")
    expect("active run_out exit was cleared when entering second gate", remote.call("bte-stargate-test", "exits"), 0)
    expect("chained walker stays stationary at limbo origin (" .. serpent.line(w.position) .. ")",
      math.abs(w.position.x) < 0.01 and math.abs(w.position.y) < 0.01, true)
  end, ready = function()
    local w = storage.reg and storage.reg.chain_walker
    return w ~= nil and w.valid and w.surface.name == "bte-stargate-limbo"
  end},

  {210, function()
    local reg = storage.reg
    local w = reg.chain_walker
    expect("chained walker completes second jump onto pd surface ("
      .. tostring(w.valid and w.surface.name) .. " " .. serpent.line(w.valid and w.position) .. ")",
      w.valid and w.surface == reg.s1 and w.position.y > 33, true)
    w.destroy()
    game.delete_surface(reg.s1)
    game.delete_surface(reg.s2)
    storage.reg = nil
    expect("no parking slot in limbo is left taken after every train test", remote.call("bte-stargate-test", "rail_transfers") == 0
      and remote.call("bte-stargate-test", "free_slots"), storage.total_slots)
  end, ready = function()
    local w = storage.reg and storage.reg.chain_walker
    return w ~= nil and w.valid and w.surface == storage.reg.s1
  end},
}
for _, step in ipairs(Audit.steps(expect)) do steps[#steps + 1] = step end
for _, step in ipairs(require("rivals").steps(expect)) do steps[#steps + 1] = step end
for _, step in ipairs(require("review").steps(expect)) do steps[#steps + 1] = step end
for _, step in ipairs(require("easy").steps(expect)) do steps[#steps + 1] = step end
-- The scheduled second gate closes after dispatch. An automatic train jams there like one driven by hand.
steps[#steps + 1] = {5, function()
  call("messages")
  start_chain({id = "closed", pairs = 2, wagons = 14, closed = true, jam = true})
end}
steps[#steps + 1] = {2000, function()
  local chain = storage.chain
  local stock = {type = {"locomotive", "cargo-wagon"}}
  local rest = chain.surfaces[2].find_entities_filtered(stock)
  chain.rest = #rest
  expect("closed chain: some of it is out", #rest > 0 and #rest < 15, true)
  expect("closed chain: what is out stays coupled", #rest[1].train.carriages, #rest)
  expect("closed chain: nothing waits in transit", call("rail_transfers"), 0)
  expect("closed chain: nothing is left at the first gate", chain.surfaces[1].count_entities_filtered(stock), 0)
  local sent = call("messages")
  expect("closed chain: one message", #sent == 1 and sent[1].key, "bte-stargate-notice.train-blocked")
  expect("closed chain: the gate opens again", call("set_enabled", chain.departures[2].unit_number, true), true)
end}
steps[#steps + 1] = {2250, function()
  local chain = storage.chain
  storage.chain = nil
  local cars = chain.surfaces[3].find_entities_filtered({type = {"locomotive", "cargo-wagon"}})
  expect("closed chain: what was out goes through once the gate opens", #cars, chain.rest)
  expect("closed chain: coupled", #cars[1].train.carriages, chain.rest)
  local stop = cars[1].train.station or cars[1].train.path_end_stop
  expect("closed chain: and drives on to its stop", stop and stop.backer_name, "bte-test-chain-far")
  for _, s in pairs(chain.surfaces) do game.delete_surface(s) end
end}
-- An automatic train that spans two gate pairs, the last of which ends at a gate without tracks. It is
-- already crossing, so the red signal does not stop it.
steps[#steps + 1] = {5, function()
  call("messages")
  start_chain({id = "trackless", pairs = 2, wagons = 14, trackless = true})
end}
steps[#steps + 1] = {2250, function()
  local chain = storage.chain
  storage.chain = nil
  expect("trackless chain: both transfers ran at once", chain.both >= 2, true)
  expect("trackless chain: no transfer is left running", call("rail_transfers"), 0)
  for k, s in ipairs(chain.surfaces) do
    expect("trackless chain: no carriage is left on surface " .. k, s.count_entities_filtered({type = {"locomotive", "cargo-wagon"}}), 0)
  end
  expect("trackless chain: every carriage is wrecked at the last gate", chain.surfaces[3].count_entities_filtered({type = "corpse",
    name = {"locomotive-remnants", "cargo-wagon-remnants"}}), 15)
  local sent = call("messages")
  expect("trackless chain: one message", #sent == 1 and sent[1].key, "bte-stargate-notice.train-derailed")
end}
steps[#steps + 1] = {5, function()
    log("STARGATE_TEST_PASS: filters, exact slots, completion, staged build, replacement, grid snapping, gate pairing, power, circuit, transfer, vehicle and enemy transfer, train transfer, and mining paths completed")
end}

script.on_event(defines.events.on_entity_died, Receiving.died)
script.on_event(defines.events.on_tick, function()
  if not storage.deadly_checked then
    storage.deadly_checked = true
    expect("the opening burst is deadly in a new game", settings.global["bte-stargate-deadly-kawoosh"].value, true)
  end
  -- The graphics run has a player and exercises real controller changes. The headless base has none.
  if game.players[1] then
    Limbo.player_tick(game.players[1], start_chain, expect)
    return
  end
  if storage.limbo_trials then Limbo.tick() end
  if storage.receiving_test then Receiving.tick(expect) end
  local probe = storage.opening_arc_probe
  if probe then
    -- Headless runs have no audio. The machine must work without a break to keep its loop playing.
    expect("the hum continues from charge through the open veil", storage.a.status, defines.entity_status.working)
  end
  if probe and probe.start and game.tick - probe.start < 201 then
    expect("the open gate shows no red from formation through settled upkeep, its partner off the grid opens with it",
      dark_bodies() .. " dark, " .. red_bodies() .. " red", "0 dark, 0 red")
    local elapsed = game.tick - probe.start
    -- Yellow while the veil forms; aqua once it settles (the gate is polled every 3 ticks).
    -- The kawoosh forms the veil over 192 ticks.
    if elapsed < 187 then
      expect("both ends of a one-way link show yellow lamps while forming at tick " .. elapsed, yellow_bodies(), 2)
    elseif elapsed > 198 then
      expect("a settled gate shows aqua lamps at tick " .. elapsed, yellow_bodies(), 0)
    end
    if elapsed == 48 or elapsed == 154 or elapsed == 183 or elapsed == 197 then
      local intensity
      for _, light in pairs(rendering.get_all_objects("bte-stargate")) do
        -- The veil's own light, not a traveller's passage light (also scale 5).
        if light.type == "light" and light.scale == 5 and math.abs(light.color.r - 0.2) < 0.01 then intensity = light.intensity end
      end
      expect("veil glow builds, crests and settles at tick " .. elapsed .. " (" .. tostring(intensity) .. ")", intensity ~= nil and
        (elapsed == 48 and intensity > 0 and intensity < 0.3 or elapsed == 154 and intensity > 0.65
          or elapsed >= 183 and math.abs(intensity - 0.55) < 0.001), true)
    end
  end
  -- Before the kawoosh, while the lamps are yellow: the discharge.
  if probe and not probe.start and yellow_bodies() == 1 then
    probe.discharge = probe.discharge + surface().count_entities_filtered({name = "bte-stargate-charge-arc", area = {{-6,-6},{8,10}}})
  end
  if probe and drawn("bte-stargate-kawoosh") > 0 then
    if not probe.start then
      -- A one-way receiver forms its veil on the same tick as its sender.
      expect("both gates start the kawoosh together", drawn("bte-stargate-kawoosh") .. " " .. drawn("bte-stargate-kawoosh-back"), "2 2")
      local sender, receiver = call("state", storage.a.unit_number), call("state", storage.b.unit_number)
      expect("the receiver forms its veil with the sender", receiver.receiving, "forming")
      expect("the sending console is green", sender.console and sender.console.g > 0.9 and sender.console.r < 0.5, true)
      expect("the receiving console is red", receiver.console and receiver.console.r > 0.9 and receiver.console.g < 0.5, true)
    end
    probe.start = probe.start or game.tick
    local elapsed = game.tick - probe.start
    local window = elapsed < 60 and "early" or elapsed < 120 and "late"
    if window then
      probe[window] = probe[window] + surface().count_entities_filtered({name = "bte-stargate-charge-arc", area = {{-6,-6},{8,10}}})
    end
  end
  local fast = storage.fast
  if fast and fast.super then
    for _, item in ipairs(fast.super) do
      if item.manual and item.loco.valid and item.loco.surface == fast.fa and item.loco.position.y > 9 then
        item.loco.train.speed = 6.5
      end
    end
  end
  if fast and fast.loco then
    if fast.loco.valid and not fast.entry then
      if remote.call("bte-stargate-test", "rail_transfers") > 0 then
        fast.entry = fast.speed
      end
      fast.speed = math.abs(fast.loco.train.speed)
      if fast.close and not fast.closed and fast.loco.bounding_box.left_top.y < 40 then
        local entry = fast.fa.find_entities_filtered({name = "bte-stargate-entry-signal"})[1]
        fast.reserved = entry and entry.signal_state == defines.signal_state.reserved
        remote.call("bte-stargate-test", "set_enabled", fast.a.unit_number, false)
        fast.closed = true
      end
    end
    if fast.mid then
      -- Each carriage's first position on the partner: its rear must still be behind the veil (the
      -- ring's plane, y 3, give or take a tick's travel, 0.5), or the rest of the train fell behind
      -- the part already out.
      fast.seen = fast.seen or {}
      for _, car in pairs(fast.fb.find_entities_filtered({type = {"locomotive", "cargo-wagon"}})) do
        if not fast.seen[car.unit_number] then
          fast.seen[car.unit_number] = true
          fast.outside = math.max(fast.outside or -math.huge, car.bounding_box.right_bottom.y)
        end
      end
    end
    if fast.mid and fast.mid.manual and fast.loco.valid and fast.loco.surface == fast.fa
      and remote.call("bte-stargate-test", "rail_transfers") == 0 then
      fast.loco.train.speed = fast.mid.manual
    end
    if fast.mid and not fast.mid_closed and (fast.mid.near and fast.loco.valid and fast.loco.surface == fast.fa and fast.loco.position.y < fast.mid.near
      or fast.mid.at == 0 and remote.call("bte-stargate-test", "rail_transfers") > 0
      or fast.mid.at > 0 and fast.fb.count_entities_filtered({type = {"locomotive", "cargo-wagon"}}) >= fast.mid.at) then
      for _, gate in pairs(fast.mid.gates) do
        remote.call("bte-stargate-test", "set_enabled", fast[gate].unit_number, false)
      end
      fast.mid_closed = true
    end
    -- Wagons still going in once their locomotive has gone: they must keep one facing in, the tug.
    if remote.call("bte-stargate-test", "rail_transfers") > 0 then
      for _, wagon in pairs(fast.fa.find_entities_filtered({type = "cargo-wagon", area = {{0, -10}, {6, 30}}})) do
        local locos = wagon.train.locomotives
        if #locos.front_movers + #locos.back_movers == 0 then
          fast.bare = true
        elseif fast.fa.count_entities_filtered({name = "bte-stargate-tug"}) > 0 then
          fast.rear_tug = true
        end
      end
    end
    for _, loco in pairs(fast.fb.find_entities_filtered({type = "locomotive"})) do
      fast.top = math.max(fast.top, math.abs(loco.train.speed))
      fast.first = fast.first or math.abs(loco.train.speed)
      if remote.call("bte-stargate-test", "rail_transfers") > 0 then
        fast.auto = fast.auto or not loco.train.manual_mode
      end
    end
  end
  local chain = storage.chain
  if chain and not chain.loco then
    chain_train(chain)
  end
  if chain and chain.loco then
    local running = remote.call("bte-stargate-test", "rail_transfers")
    chain.both = math.max(chain.both or 0, running)
    if chain.case.pressure and chain.both >= 3 then
      -- Competing trains take all capacity that was not reserved when the third gate accepted it.
      remote.call("bte-stargate-test", "hog_slots", 0)
    end
    if running == 0 and chain.loco.valid and chain.loco.surface == chain.surfaces[1] then
      chain.entry = math.abs(chain.loco.train.speed)
    end
    -- The most the part still going in gains in a tick, once its locomotive is out.
    if chain.case.approach and running > 0 and not (chain.loco.valid and chain.loco.surface == chain.surfaces[1]) then
      local rest = chain.rest.valid and chain.rest.surface == chain.surfaces[1] and chain.rest
      local speed = rest and rest.train and math.abs(rest.train.speed)
      if speed and chain.rest_speed then
        chain.gain = math.max(chain.gain or 0, speed - chain.rest_speed)
      end
      chain.rest_speed = speed
    end
    -- A train driven by hand: held at speed towards the first gate, as by a player, until it is taken.
    if chain.case.manual and running == 0 and chain.loco.valid and chain.loco.surface == chain.surfaces[1] then
      chain.loco.train.speed = chain.case.pressure and 0.35 or 0.5
    end
  end
  local loop = storage.loop
  if loop then
    local running = remote.call("bte-stargate-test", "rail_transfers")
    if running > 0 and loop.last == 0 then
      loop.transfers = loop.transfers + 1
    end
    loop.last = running
    if running > 0 and loop.transfers == 1 and not (loop.loco.valid and loop.loco.surface == loop.la) then
      local back = loop.back.valid and loop.back.surface == loop.la and loop.back
      local speed = back and back.train and math.abs(back.train.speed)
      if speed and loop.rest_speed then
        loop.gain = math.max(loop.gain or 0, speed - loop.rest_speed)
      end
      loop.rest_speed = speed
    end
    -- A train standing on B's lane at the ring, with nothing going through.
    if running == 0 and loop.transfers == 1 then
      for _, car in pairs(loop.lb.find_entities_filtered({type = "locomotive", area = {{0, -6}, {2, 12}}})) do
        if car.train.speed == 0 then
          loop.stood = loop.stood + 1
          break
        end
      end
    end
  end
  local abort = storage.abort
  if abort and not abort.killed and abort.a.valid then
    -- The front is already in limbo, the driver's wagon on the gate's rails, the rear outside.
    if abort.mid.valid and abort.mid.surface == abort.da and abort.mid.position.y < 8
      and abort.rear.valid and abort.rear.position.y > 12 then
      abort.a.die()
      abort.killed = true
    end
  end
  local debt = storage.debt
  if debt and debt.watch_pair and debt.mid_unpair == nil and remote.call("bte-stargate-test", "rail_transfers") > 0 then
    debt.mid_unpair = remote.call("bte-stargate-test", "pair", debt.ca.unit_number, nil)
    debt.mid_repair = remote.call("bte-stargate-test", "pair", debt.cb.unit_number, debt.cc.unit_number)
  end
  local watch = storage.rail_watch
  if watch then
    for _, car in pairs(storage.ra.find_entities_filtered({type = {"locomotive", "cargo-wagon", "fluid-wagon"}, area = {{2, -10}, {4, 80}}})) do
      watch.deepest = math.min(watch.deepest, car.bounding_box.left_top.y)
    end
    local splashes = 0
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      if object.type == "animation" and object.animation == "bte-stargate-splash" then
        if object.time_to_live == 1 then check_splash_end(object, 16) end
        splashes = splashes + 1
      end
    end
    watch.splashes = math.max(watch.splashes or 0, splashes)
    if not watch.first_arrival_rear then
      local arrived = storage.rb.find_entities_filtered({type = {"locomotive", "cargo-wagon", "fluid-wagon"}, area = {{2, -10}, {4, 80}}})[1]
      watch.first_arrival_rear = arrived and arrived.bounding_box.right_bottom.y
    end
    local driver = storage.rail_driver
    if driver and driver.valid and driver.surface.name == "bte-stargate-limbo" then
      watch.driver_waited = (watch.driver_waited or 0) + 1
    end
  end
  local share = storage.share
  if share then
    local got = 0
    for _, gate in pairs(share.gates) do
      got = got + remote.call("bte-stargate-test", "take_charge", gate.unit_number)
    end
    if game.tick - share.start > SHARE_TICKS / 3 then
      local fed = share.load.energy / share.load.electric_buffer_size
      share.fed, share.got, share.n = share.fed + fed, share.got + got, share.n + 1
      share.lost = (share.lost or 0) + (1 - fed) * SHARE.load / 60
    end
  end
  local direct = storage.direct
  -- Up to a second can pass before the once-a-second check finds the shortage (when depends on the
  -- tick this case starts on). The factory is judged over a fixed DIRECT_JUDGE_TICKS from then,
  -- including the few ticks the adaptive request takes to back off, so the result does not depend
  -- on how earlier steps shift the start.
  if direct and direct.cut and not remote.call("bte-stargate-test", "bank", direct.gates[1].unit_number).direct
    and not remote.call("bte-stargate-test", "bank", direct.gates[2].unit_number).direct then
    direct.found = direct.found or game.tick
    if game.tick - direct.found < DIRECT_JUDGE_TICKS then
      local fed = direct.load.energy / direct.load.electric_buffer_size
      direct.lost = direct.lost + (1 - fed)
      if fed < 0.999 then
        direct.last_short = game.tick - direct.found
      end
      direct.n = direct.n + 1
    end
  end
  for _, entity in pairs(surface().find_entities_filtered({name = ASSEMBLING})) do
    storage.stages_seen = storage.stages_seen or {}
    storage.stages_seen[entity.graphics_variation] = true
  end
  storage.step = storage.step or 1
  storage.next_tick = storage.next_tick or game.tick + steps[1][1]
  local step = steps[storage.step]
  -- A step runs once its ticks have passed and, if it has a `ready` check, once that holds (or
  -- STEP_GRACE_TICKS later, when its own expectations report what is wrong). Waiting for the state a
  -- step checks keeps it independent of how long earlier steps took.
  if step and game.tick >= storage.next_tick and step.ready and not step.ready()
      and game.tick < storage.next_tick + STEP_GRACE_TICKS then
    return
  end
  if step and game.tick >= storage.next_tick then
    storage.phase = "step " .. storage.step
    step[2]()
    storage.step = storage.step + 1
    local following = steps[storage.step]
    storage.next_tick = game.tick + (following and following[1] or 0)
  end
end)
