-- Winter is Coming with gates on Nauvis and Vulcanus. run-winter-tests.sh runs one case at a time:
--   seasons    every season, with its default settings
--   freezing   its settings with which winter freezes buildings
--   added      it is added to a save with gates
--   broken     a save whose gates an older version of Stargate lost to it
--   uninstalled, removed   it is removed from a save, with and without its own uninstall command
-- The last four start from a save that `on_init` prepared with other mods.
local CASE = require("case")
local GATE, SITE = "bte-stargate", "bte-stargate-construction-site"
local TIMEOUT, FULL = 4000, 10e9

---@param message string
local function fail(message)
  error("STARGATE_WINTER_TEST_FAIL: " .. CASE .. ": " .. message)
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

---@return LuaSurface
local function nauvis() return game.surfaces["nauvis"] end
---@return LuaSurface
local function vulcanus() return game.surfaces["vulcanus"] end

---@param s LuaSurface
---@return LuaEntity[]
local function gates(s)
  local found = {}
  for _, entity in pairs(s.find_entities_filtered({type = "assembling-machine"})) do
    local recipe = entity.prototype.fixed_recipe
    if recipe and recipe.name == "bte-stargate-portal" then found[#found + 1] = entity end
  end
  table.sort(found, function(a, b) return a.position.x < b.position.x end)
  return found
end

---@param s LuaSurface
local function prepare(s)
  s.request_to_generate_chunks({0, 0}, 4)
  s.force_generate_chunk_requests()
  local tiles = {}
  for x = -30, 70 do for y = -30, 30 do tiles[#tiles + 1] = {name = "refined-concrete", position = {x, y}} end end
  s.set_tiles(tiles)
  for _, entity in pairs(s.find_entities_filtered({area = {{-30, -30}, {70, 30}}})) do
    if entity.valid and entity.type ~= "character" then entity.destroy() end
  end
end

---@param s LuaSurface
---@param x number
local function build(s, x)
  -- Returns nil once Winter is Coming replaces the building in its handler of the event.
  s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true})
  s.create_entity({name = "substation", position = {x - 10, -6}, force = "player"})
  local source = assert(s.create_entity({name = "bte-stargate-test-power", position = {x - 12, -6}, force = "player"}))
  source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
end

---@param season string
local function start(season)
  remote.call("winter-is-coming", "start_season", season)
end

---@param from integer
---@param to integer
local function connect(from, to)
  expect("pairing", call("pair", from, to), true)
  call("set_field", from, "cool_until", nil)
  call("set_charge", from, FULL)
  local ok, reason = call("set_enabled", from, true)
  expect("activation " .. serpent.line(reason), ok, true)
  call("set_field", from, "last_shutdown", nil)
end

---@class WinterTest
---@field a integer Found by the first step that needs the gates, like `b`.
---@field b integer
---@field warm integer?
---@field names table<string,boolean>

---@class WinterStep
---@field name string
---@field act fun(d:WinterTest)
---@field ready fun(d:WinterTest):boolean?
---@field check fun(d:WinterTest)?

---@return integer
local function age() return game.tick - storage.since end

---@param ticks integer
---@return fun():boolean
local function after(ticks)
  return function() return age() >= ticks end
end

---@param d WinterTest
---@param count integer
local function healthy(d, count)
  expect("gates on Nauvis", #gates(nauvis()), count)
  for _, g in pairs(gates(nauvis())) do
    expect("a gate works", call("state", g.unit_number) ~= nil, true)
    d.names[g.name] = true
  end
  expect("known gates", #remote.call("bte-stargate", "get_gates"), count + 1)
  expect("bodies on Nauvis", nauvis().count_entities_filtered({name = "bte-stargate-body"}), count)
end

---@param d WinterTest
local function send_car(d)
  assert(nauvis().create_entity({name = "car", position = {1, 2.5}, force = "player"}))
end

---@param d WinterTest
---@return boolean
local function car_arrived(d)
  local car = vulcanus().find_entities_filtered({name = "car"})[1]
  if car then car.destroy() end
  return car ~= nil
end

---@param first boolean? Finds the gates first, in a save from another run.
---@return WinterStep[]
local function connection_steps(first)
  return {
    {name = "the gates connect", act = function(d)
      if first then
        d.a, d.b = call("field", gates(nauvis())[1].unit_number, "unit_number"), call("field", gates(vulcanus())[1].unit_number, "unit_number")
      end
      call("harmless_kawoosh", true)
      connect(d.a, d.b)
    end, ready = function(d) return call("is_open", d.a) end},
    {name = "a car crosses", act = send_car, ready = car_arrived}
  }
end

---@type table<string,fun():WinterStep[]>
local cases = {}

function cases.seasons()
  local steps = connection_steps(true)
  steps[#steps + 1] = {name = "a site is placed", act = function()
    nauvis().create_entity({name = SITE, position = {50, 0}, force = "player", raise_built = true})
  end, ready = after(60), check = function(d)
    healthy(d, 2)
    local frost = nauvis().count_entities_filtered({name = {"bte-stargate-site-frost", "bte-stargate-thermometer"}})
    expect("no frost on the site", frost, 0)
  end}
  for _, season in ipairs({"winter1", "winter2", "winter3", "summer"}) do
    steps[#steps + 1] = {name = "the front of " .. season, act = function() start(season) end, ready = function()
      return remote.call("winter-is-coming", "is_winter_at_origin", "nauvis") == (season ~= "summer") and age() > 400
    end, check = function(d)
      healthy(d, 2)
      for _, g in pairs(gates(nauvis())) do expect("the gate is not frozen", g.frozen, false) end
      expect("the connection never closed", serpent.line(call("field", d.a, "last_shutdown")), "nil")
      expect("it is open", call("is_open", d.a), true)
    end}
    steps[#steps + 1] = {name = "a car crosses in " .. season, act = send_car, ready = car_arrived}
  end
  steps[#steps + 1] = {name = "the building was replaced", act = function(d)
    expect("the gate of the game is gone", d.names[GATE], nil)
  end, ready = after(1)}
  return steps
end

function cases.freezing()
  local steps = connection_steps(true)
  ---@type WinterStep[]
  local more = {
    {name = "winter freezes the gate", act = function(d)
      healthy(d, 2)
      -- The second gate stands in the heat.
      local g = gates(nauvis())[2]
      d.warm = call("field", g.unit_number, "unit_number")
      local box = g.bounding_box
      local count = 0
      for x = box.left_top.x - 0.5, box.right_bottom.x + 0.5 do
        local heater = nauvis().create_entity({name = "heat-interface", position = {x, box.right_bottom.y + 0.5}, force = "player"})
        if heater then
          count = count + 1
          heater.set_heat_setting({mode = "exactly", temperature = 500})
        end
      end
      if count == 0 then fail("no heater fits") end
      start("winter1")
    end, ready = function(d) return not call("is_open", d.a) end, check = function(d)
      expect("because it froze", call("field", d.a, "last_shutdown").reason, "frozen")
      healthy(d, 2)
      expect("the building is frozen", gates(nauvis())[1].frozen, true)
      expect("the heated one is not", gates(nauvis())[2].frozen, false)
      expect("it knows", call("field", d.warm, "frozen"), false)
    end},
    {name = "it stays frozen", act = function() end, ready = after(300), check = function(d)
      expect("the gate is frozen", call("field", d.a, "frozen"), true)
      expect("the destination is kept", call("field", d.a, "partner"), d.b)
      connect(d.warm, d.b)
    end},
    {name = "the heated gate opens", act = function() end, ready = function(d) return call("is_open", d.warm) end, check = function(d)
      call("set_enabled", d.warm, false)
      start("summer")
    end},
    {name = "summer thaws it", act = function() end, ready = function(d)
      return call("field", d.a, "frozen") == false and call("state", d.b).receiving == nil and age() > 700
    end, check = function(d) healthy(d, 2) end}
  }
  for _, step in ipairs(more) do steps[#steps + 1] = step end
  for _, step in ipairs(connection_steps()) do steps[#steps + 1] = step end
  return steps
end

-- The gates of a prepared save, before anything else happens to them.
---@param kept boolean Whether the gate on Nauvis is still the one that was built.
---@param first_season string?
---@return WinterStep[]
local function save_steps(kept, first_season)
  local steps = {{name = "the save is loaded", act = function() end, ready = after(60), check = function(d)
    healthy(d, 2)
    local a, b = gates(nauvis())[1].unit_number, gates(vulcanus())[1].unit_number
    if kept then
      expect("the gate has its name", call("field", a, "name"), "Winter A")
      expect("and its destination", call("field", a, "partner"), call("field", b, "unit_number"))
      expect("and is the destination", call("field", b, "partner"), call("field", a, "unit_number"))
    end
  end}}
  for _, step in ipairs(connection_steps(true)) do steps[#steps + 1] = step end
  if first_season then
    steps[#steps + 1] = {name = "winter comes", act = function() start(first_season) end, ready = after(500), check = function(d)
      healthy(d, 2)
      expect("the connection is open", call("is_open", d.a), true)
    end}
    steps[#steps + 1] = {name = "a car crosses in winter", act = send_car, ready = car_arrived}
  end
  return steps
end

function cases.added() return save_steps(true, "winter1") end
function cases.broken() return save_steps(false, "winter1") end
function cases.uninstalled() return save_steps(true) end

function cases.removed()
  return {{name = "the save is loaded", act = function() end, ready = after(60), check = function()
    -- The game deletes buildings whose prototype is gone. Nothing of the gate may stay behind.
    expect("gates on Nauvis", #gates(nauvis()), 0)
    expect("known gates", #remote.call("bte-stargate", "get_gates"), 1)
    for _, entity in pairs(nauvis().find_entities_filtered({area = {{-30, -30}, {70, 30}}})) do
      if entity.name:sub(1, 13) == "bte-stargate-" and entity.name ~= "bte-stargate-test-power" then
        fail(entity.name .. " is left behind")
      end
    end
    expect("the other gate has no destination", call("field", gates(vulcanus())[1].unit_number, "partner"), nil)
  end}}
end

local steps = cases[CASE]()

script.on_init(function()
  if remote.interfaces["freeplay"] then remote.call("freeplay", "set_skip_intro", true) end
  for _, technology in pairs(game.forces["player"].technologies) do technology.researched = true end
  game.map_settings.enemy_expansion.enabled = false
  game.planets["vulcanus"].create_surface()
  prepare(nauvis())
  prepare(vulcanus())
  build(nauvis(), 0)
  build(nauvis(), 25)
  build(vulcanus(), 0)
  if remote.interfaces["bte-stargate-test"] and CASE ~= "broken" then
    local a, b = gates(nauvis())[1].unit_number, gates(vulcanus())[1].unit_number
    call("set_name", a, "Winter A")
    expect("pairing", call("pair", a, b), true)
    expect("pairing", call("pair", b, a), true)
  end
  if CASE == "broken" then
    for _, g in pairs(gates(nauvis())) do expect("the gate is broken", g.name ~= GATE, true) end
  end
  if CASE == "uninstalled" then
    local ok, reason = remote.call("bte-winter-uninstall", "run")
    expect("uninstall: " .. tostring(reason), ok, true)
  end
  storage.data, storage.step = {a = 0, b = 0, names = {}}, 0
end)

script.on_event(defines.events.on_tick, function()
  if storage.done then return end
  ---@type WinterTest
  local d = storage.data
  if not storage.acting then
    storage.step = storage.step + 1
    local step = steps[storage.step]
    if not step then
      storage.done = true
      log("STARGATE_WINTER_TEST_PASS: " .. CASE)
      return
    end
    storage.acting, storage.since = true, game.tick
    step.act(d)
    return
  end
  local step = steps[storage.step]
  if step.ready(d) then
    log("winter step " .. storage.step .. " (" .. step.name .. ") after " .. age() .. " ticks")
    storage.acting = false
    if step.check then step.check(d) end
  elseif age() > TIMEOUT then
    fail(step.name .. ": timed out; gate " .. serpent.line(call("state", d.a)))
  end
end)
