-- Other mods can replace a gate's building with a copy of it, as mods with seasons do: Factorio keeps
-- the need for heat on the prototype. The gate has to stay the same gate. Steps run in order. Each one
-- acts, then waits for its `ready`.
local GATE, COPY = "bte-stargate", "bte-stargate-test-copy"
local SITE, ASSEMBLING = "bte-stargate-construction-site", "bte-stargate-assembling"
local TIMEOUT, FULL = 1500, 10e9
local SPACE_AGE = script.active_mods["space-age"] ~= nil
local GREEN = defines.wire_connector_id.circuit_green

---@param message string
local function fail(message)
  error("STARGATE_SWAP_TEST_FAIL: " .. message)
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
  s.request_to_generate_chunks({0, 64}, 6)
  s.force_generate_chunk_requests()
  return s
end

-- Replaces the building the way Winter is Coming 1.10.1 does (winter_entities.lua, to_surface_variant):
-- it announces the old one as destroyed while it still stands, replaces it, and announces the new one,
-- all in one tick. With `silent` nobody is told.
---@param entity LuaEntity
---@param silent boolean?
---@return LuaEntity
local function swap(entity, silent)
  local health, disabled, user = entity.health, entity.disabled_by_script, entity.last_user
  local destructible, minable = entity.destructible, entity.minable_flag
  if not silent then script.raise_script_destroy({entity = entity}) end
  local new = entity.surface.create_entity({name = entity.name == GATE and COPY or GATE, position = entity.position,
    force = entity.force, direction = entity.direction, quality = entity.quality, snap_to_grid = false,
    fast_replace = true, spill = false, create_build_effect_smoke = false, preserve_ghosts_and_corpses = true,
    raise_built = false})
  expect("the building is replaced", new ~= nil and not entity.valid, true)
  ---@cast new -nil
  new.health, new.disabled_by_script, new.last_user = health, disabled, user
  new.destructible, new.minable_flag = destructible, minable
  if not silent then script.raise_script_built({entity = new}) end
  return new
end

---@param s LuaSurface
---@return LuaEntity[]
local function gates(s) return s.find_entities_filtered({name = {GATE, COPY}}) end

-- The one gate on a surface, whatever its building is called now.
---@param s LuaSurface
---@return LuaEntity
local function only(s)
  local found = gates(s)
  expect("gates on " .. s.name, #found, 1)
  return found[1]
end

---@param s LuaSurface
---@param name string
---@param station boolean?
---@return integer
local function gate(s, name, station)
  -- Returns nil if a handler of the event replaces the building.
  s.create_entity({name = GATE, position = {0, 0}, force = "player", raise_built = true})
  local g = only(s)
  local id = g.unit_number
  ---@cast id -nil
  if station then call("set_station", id, "single") end
  call("set_name", id, name)
  s.create_entity({name = "substation", position = {-10, -6}, force = "player"})
  local source = assert(s.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"}))
  source.power_production, source.electric_buffer_size, source.energy = 1e9, 1e10, 1e10
  return id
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

-- Everything of a gate that must not change with its building: its settings, and its hidden parts by
-- their own numbers.
local KEPT = {"unit_number", "id", "name", "partner", "railway", "duplex", "keep_charged", "enabled", "open",
  "read_on", "address_on", "activate_on"}
---@param s LuaSurface
---@param id integer
---@return string
local function snapshot(s, id)
  local parts = {}
  for _, key in ipairs(KEPT) do parts[#parts + 1] = key .. "=" .. serpent.line(call("field", id, key)) end
  parts[#parts + 1] = "activate=" .. serpent.line(call("field", id, "activate"))
  local own = {}
  for _, entity in pairs(s.find_entities_filtered({area = {{-6, -6}, {8, 8}}})) do
    -- The screens and the bar of the control panel come and go with the connection and the charge.
    if entity.name:sub(1, 12) == "bte-stargate" and entity.name ~= GATE and entity.name ~= COPY
        and not entity.name:find("console", 1, true) and not entity.name:find("test", 1, true) then
      own[#own + 1] = entity.name .. "#" .. tostring(entity.unit_number)
    end
  end
  table.sort(own)
  return table.concat(parts, " ") .. " " .. table.concat(own, " ")
end

---@param s LuaSurface
---@return integer
local function parts(s)
  local count = 0
  for _, entity in pairs(s.find_entities_filtered({area = {{-6, -6}, {8, 8}}})) do
    if entity.name:sub(1, 13) == "bte-stargate-" and not entity.name:find("test", 1, true)
        and not entity.name:find("remnants", 1, true) then
      count = count + 1
    end
  end
  return count
end

-- Fills the sender at once instead of charging for 10 s, and skips its cooldown.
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

---@class SwapTest
---@field s LuaSurface
---@field t LuaSurface
---@field a integer
---@field b integer
---@field before string?
---@field link integer?
---@field car LuaEntity
---@field combinator LuaEntity
---@field victim LuaEntity
---@field charge number?
---@field cold LuaSurface?
---@field c integer?
---@field limited LuaSurface?
---@field window LuaGuiElement?

---@class SwapStep
---@field name string
---@field act fun(d:SwapTest)
---@field ready fun(d:SwapTest):boolean?
---@field check fun(d:SwapTest)?

---@return integer
local function age() return game.tick - storage.since end

---@param ticks integer
---@return fun():boolean
local function after(ticks)
  return function() return age() >= ticks end
end

---@param d SwapTest
---@param silent_a boolean?
---@param silent_b boolean?
local function swap_both(d, silent_a, silent_b)
  swap(only(d.s), silent_a)
  swap(only(d.t), silent_b)
end

---@param d SwapTest
---@return boolean
local function open(d) return call("is_open", d.a) end

-- The connection has neither closed nor started again since `connect`.
---@param d SwapTest
local function still_connected(d)
  expect("the connection never closed", serpent.line(call("field", d.a, "last_shutdown")), "nil")
  expect("it is open", open(d), true)
end

---@param surface LuaSurface
---@param id integer
local function found(surface, id)
  local g = only(surface)
  expect("the gate is found by its first number", call("state", id) ~= nil, true)
  expect("and by its building", call("field", g.unit_number, "unit_number"), id)
  local info = remote.call("bte-stargate", "get_gate", g)
  expect("other mods can read it", info ~= nil, true)
  ---@cast info -nil
  expect("with its building of now", info.gate, g)
  expect("and its ID", info.gate_id, call("field", id, "id"))
end

-- The gate that stands here is a new one, with a full set of parts, and nothing of the `old` is left.
---@param s LuaSurface
---@param old {key:integer,id:integer}
---@param force string
local function new_gate(s, old, force)
  local g = only(s)
  expect("the old gate is gone from " .. s.name, call("state", old.key), nil)
  local state = call("state", g.unit_number)
  expect("the new one has its own ID", state ~= nil and state.id ~= old.id, true)
  expect("no destination", state.partner, nil)
  expect("and no tracks", s.count_entities_filtered({name = {"bte-stargate-rail", "bte-stargate-station"}}), 0)
  for name, count in pairs({["side-block"] = 2, ["cabinet-block"] = 1, ["rack-block"] = 1, capacitor = 1, body = 1, top = 1}) do
    expect(name .. " on " .. s.name, s.count_entities_filtered({name = "bte-stargate-" .. name}), count)
    expect(name .. " of its force", s.count_entities_filtered({name = "bte-stargate-" .. name, force = force}), count)
  end
end

-- What happened to gates since the last call, such as "replaced destination".
---@return string
local function heard()
  local list = {}
  for i, event in ipairs(storage.heard) do list[i] = event end
  storage.heard = {}
  return table.concat(list, " ")
end

---@param d SwapTest
---@return LuaCircuitNetwork
local function network(d)
  return assert(d.combinator.get_circuit_network(GREEN), "the player's wire is gone")
end

---@param silent boolean?
---@return SwapStep
local function closed_swap(silent)
  return {name = "a closed gate is replaced" .. (silent and " without a word" or ""), act = function(d)
    heard()
    d.before, d.charge = snapshot(d.s, d.a), call("charge", d.a)
    swap(only(d.s), silent)
    found(d.s, d.a)
  end, ready = after(40), check = function(d)
    found(d.s, d.a)
    expect("the gate is the same", snapshot(d.s, d.a), d.before)
    expect("events", heard(), "replaced:" .. call("field", d.a, "id"))
    local charge = call("charge", d.a)
    if math.abs(charge - d.charge) > 0.1 then fail("the charge went from " .. d.charge .. " to " .. charge) end
    local connector = only(d.s).get_wire_connector(GREEN, false)
    -- The player's wire, and the hidden one that carries the readings.
    expect("wires", connector and connector.real_connection_count, 2)
    expect("the ID is on the wire", network(d).get_signal({type = "virtual", name = "signal-G"}), call("field", d.b, "id"))
    expect("so are the readings", network(d).get_signal({type = "virtual", name = "signal-E"}) > 0, true)
    expect("and they arrive once", network(d).get_signal({type = "virtual", name = "signal-E"}), call("state", d.a).signals.E)
  end}
end

---@type SwapStep[]
local steps = {
  {name = "a gate is replaced while it is built", act = function(d)
    local s = lab("swap-built")
    storage.swapping = true
    local id = gate(s, "swap built")
    storage.swapping = false
    d.c = call("field", id, "unit_number")
    expect("its building is the copy", only(s).name, COPY)
    found(s, d.c)
  end, ready = after(40), check = function(d)
    found(game.surfaces["swap-built"], d.c)
    local id = call("field", d.c, "id")
    local events = heard()
    expect("it is built once and then replaced (" .. events .. ")",
      events:find("built:" .. id .. " replaced:" .. id .. " renamed:" .. id, 1, true) ~= nil, true)
    expect("only once", select(2, events:gsub("built:" .. id, "")), 1)
    expect("gates in the list", #remote.call("bte-stargate", "get_gates"), 3)
  end},
  {name = "a construction site is finished", act = function()
    local s = lab("swap-site")
    storage.swapping = true
    local site = assert(s.create_entity({name = SITE, position = {0, 0}, force = "player", raise_built = true}))
    for _, need in pairs(prototypes.mod_data["bte-stargate-construction"].data.requirements) do
      site.insert({name = need.name, count = need.amount})
    end
  end, ready = function() return #gates(game.surfaces["swap-site"]) == 1 end, check = function()
    local s = game.surfaces["swap-site"]
    expect("its building is the copy", only(s).name, COPY)
    found(s, call("field", only(s).unit_number, "unit_number"))
  end},
  {name = "and stays finished", act = function() storage.swapping = false end, ready = after(660), check = function()
    local s = game.surfaces["swap-site"]
    expect("no building site is left", s.count_entities_filtered({name = {SITE, ASSEMBLING}}), 0)
    only(s)
    for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
      expect("no progress bar is left", object.type == "rectangle", false)
    end
  end},
  {name = "a gate charges and has settings", act = function(d)
    call("pair", d.a, d.b)
    call("set_charge", d.a, FULL / 2)
    call("set_keep_charged", d.a, true)
    call("write_condition_values", d.a, {type = "virtual", name = "signal-S"}, 1, "5", "activate")
    call("set_circuit", d.a, "address_on", true)
    d.combinator = assert(d.s.create_entity({name = "constant-combinator", position = {-9.5, 12.5}, force = "player"}))
    local behavior = d.combinator.get_or_create_control_behavior()
    ---@cast behavior LuaConstantCombinatorControlBehavior
    assert(behavior.get_section(1)).set_slot(1, {value = {type = "virtual", name = "signal-G", quality = "normal"},
      min = call("field", d.b, "id")})
    d.combinator.get_wire_connector(GREEN, true).connect_to(only(d.s).get_wire_connector(GREEN, true), false)
  end, ready = function(d) return call("charge", d.a) > 0.99 end},
  closed_swap(), closed_swap(true), closed_swap(), closed_swap(true),
  {name = "the new building comes before the old one goes", act = function(d)
    heard()
    d.before = snapshot(d.s, d.a)
    local old = only(d.s)
    local new = assert(d.s.create_entity({name = old.name == GATE and COPY or GATE, position = old.position, force = "player",
      raise_built = true}))
    -- The game carries wires over only when it replaces a building itself.
    d.combinator.get_wire_connector(GREEN, true).connect_to(new.get_wire_connector(GREEN, true), false)
    old.destroy({raise_destroy = true})
    expect("the new one stands", new.valid, true)
    found(d.s, d.a)
  end, ready = after(40), check = function(d)
    found(d.s, d.a)
    expect("the gate is the same", snapshot(d.s, d.a), d.before)
    expect("events", heard(), "replaced:" .. call("field", d.a, "id"))
  end},
  {name = "a replacement fails", act = function(d)
    d.before = snapshot(d.s, d.a)
    local g = only(d.s)
    script.raise_script_destroy({entity = g})
    script.raise_script_built({entity = g})
  end, ready = after(40), check = function(d)
    expect("the gate is the same", snapshot(d.s, d.a), d.before)
    script.raise_script_destroy({entity = only(d.s)})
  end},
  {name = "or is given up", act = function() end, ready = after(40), check = function(d)
    expect("the gate is the same", snapshot(d.s, d.a), d.before)
    expect("no events", heard(), "")
    connect(d.a, d.b)
  end},
  {name = "both gates are replaced while they open", act = function() end, ready = function(d)
    return call("field", d.a, "veil_from") ~= nil and call("field", d.b, "veil_from") ~= nil
  end, check = function(d) swap_both(d, false, true) end},
  {name = "the connection opens", act = function() end, ready = open, check = function(d)
    still_connected(d)
    d.link = call("field", d.a, "link").opened
    swap_both(d, true, false)
    still_connected(d)
  end},
  {name = "a car enters", act = function(d)
    d.car = assert(d.s.create_entity({name = "car", position = {1, 2.5}, force = "player"}))
  end, ready = function(d) return (call("field", d.a, "outgoing") or 0) == 1 end, check = function(d)
    swap_both(d)
    storage.crossed = nil
  end},
  {name = "and arrives", act = function() end, ready = function(d)
    return d.t.count_entities_filtered({name = "car"}) == 1
  end, check = function(d)
    still_connected(d)
    expect("it is the same connection", call("field", d.a, "link").opened, d.link)
  end},
  {name = "a train crosses", act = function(d)
    local crossed = storage.crossed
    expect("the crossing names the sending gate", crossed and crossed.from, only(d.s))
    expect("and the receiving gate", crossed.to, only(d.t))
    expect("by ID", crossed.from_gate_id .. ">" .. crossed.to_gate_id, call("field", d.a, "id") .. ">" .. call("field", d.b, "id"))
    for _, car in pairs(d.t.find_entities_filtered({name = "car"})) do car.destroy() end
    local loco = assert(d.s.create_entity({name = "locomotive", position = {1, 31}, direction = defines.direction.north, force = "player"}))
    loco.get_fuel_inventory().insert({name = "nuclear-fuel", count = 3})
    for i = 1, 4 do
      d.s.create_entity({name = "cargo-wagon", position = {1, 31 + 7 * i}, direction = defines.direction.north, force = "player"})
    end
    local schedule = loco.train.get_schedule()
    for _, station in ipairs({"swap A", "swap far"}) do
      schedule.add_record({station = station, wait_conditions = {{type = "inactivity", ticks = 600}}})
    end
    loco.train.manual_mode = false
  end, ready = function(d)
    -- Over and over, on both sides, with and without events.
    if age() % 20 == 0 then
      swap_both(d, age() % 40 == 0, age() % 80 == 0)
      storage.swaps = (storage.swaps or 0) + (call("rail_transfers") > 0 and 1 or 0)
    end
    return d.t.count_entities_filtered({name = {"locomotive", "cargo-wagon"}}) == 5 and call("rail_transfers") == 0
  end, check = function(d)
    if storage.swaps < 5 then fail("only " .. storage.swaps .. " replacements during the crossing") end
    still_connected(d)
    expect("nothing is left behind", d.s.count_entities_filtered({name = {"locomotive", "cargo-wagon"}}), 0)
    expect("nothing was wrecked", d.t.count_entities_filtered({type = "corpse"}), 0)
    local loco = d.t.find_entities_filtered({name = "locomotive"})[1]
    expect("the train is whole", #loco.train.carriages, 5)
    expect("it drives itself", loco.train.manual_mode, false)
    for _, car in pairs(d.t.find_entities_filtered({name = {"locomotive", "cargo-wagon"}})) do car.destroy() end
    expect("deactivation", call("set_enabled", d.a, false), true)
  end},
  {name = "the connection closes", act = function() end, ready = function(d)
    return age() > 70 and not call("state", d.a).locked and call("state", d.b).receiving == nil
  end, check = function(d)
    call("harmless_kawoosh", {d.s.name})
    d.victim = assert(d.s.create_entity({name = "character", position = {1, 6}, force = "player"}))
    connect(d.a, d.b)
  end},
  {name = "the opening burst catches a character", act = function() end, ready = function(d)
    return d.victim.valid and d.victim.character_running_speed_modifier == -1
  end, check = function(d) swap(only(d.s), true) end},
  {name = "and still kills it", act = function() storage.cause = nil end, ready = function(d)
    return not d.victim.valid
  end, check = function(d)
    expect("the gate of now is the cause", storage.cause, only(d.s))
    call("harmless_kawoosh", true)
  end},
  {name = "a gate loses its building for good", act = function(d)
    local s = game.surfaces["swap-built"]
    call("set_enabled", d.a, false)
    call("set_circuit", d.a, "address_on", false)
    call("set_field", d.a, "address", nil)
    call("pair", d.a, d.b)
    call("pair", d.b, d.c)
    swap(only(s))
    storage.gone = call("field", d.c, "id")
    heard()
    only(s).destroy({raise_destroy = true})
  end, ready = after(2), check = function(d)
    expect("it is gone", call("state", d.c), nil)
    expect("with its parts", parts(game.surfaces["swap-built"]), 0)
    expect("the other gate loses its destination", call("field", d.b, "partner"), nil)
    local events = heard()
    expect("it is removed (" .. events .. ")", events:find("removed:" .. storage.gone, 1, true) ~= nil, true)
  end},
  {name = "a replaced gate is destroyed", act = function(d)
    local s = game.surfaces["swap-site"]
    if only(s).name == GATE then swap(only(s)) end
    d.c = call("field", only(s).unit_number, "unit_number")
    only(s).die()
    expect("it is gone at once", call("state", d.c), nil)
    expect("with its parts", parts(s), 0)
  end, ready = after(2)},
  {name = "another force builds a gate in the same place", act = function()
    -- With and without the event for the gate that goes.
    local other = game.create_force("swap-other")
    for _, technology in pairs(other.technologies) do technology.researched = true end
    storage.taken = {}
    for _, name in ipairs({"swap-taken", "swap-taken-silent"}) do
      local s = lab(name)
      local id = gate(s, name, true)
      storage.taken[name] = {key = id, id = call("field", id, "id")}
      only(s).destroy({raise_destroy = name == "swap-taken"})
      s.create_entity({name = GATE, position = {0, 0}, force = other, raise_built = true})
      new_gate(s, storage.taken[name], "swap-other")
    end
  end, ready = after(40), check = function()
    for name, old in pairs(storage.taken) do new_gate(game.surfaces[name], old, "swap-other") end
  end},
  {name = "a gate is cloned over another", act = function()
    local area = {{-9, -9}, {11, 11}}
    local from, to = lab("swap-clone-from"), lab("swap-clone-to")
    gate(from, "swap clone from", true)
    local id = gate(to, "swap clone to", true)
    storage.taken = {["swap-clone-to"] = {key = id, id = call("field", id, "id")}}
    from.clone_area({source_area = area, destination_area = area, destination_surface = to, clear_destination_entities = true})
    new_gate(to, storage.taken["swap-clone-to"], "player")
  end, ready = after(40), check = function()
    new_gate(game.surfaces["swap-clone-to"], storage.taken["swap-clone-to"], "player")
    expect("the cloned gate is untouched", call("field", only(game.surfaces["swap-clone-from"]).unit_number, "name"), "swap clone from")
  end},
  {name = "a planet with room for one gate", act = function(d)
    local s = lab("swap-limited")
    d.limited = s
    local rival = game.create_force("swap-rival")
    -- Two gates from before the limit: a replacement must not count as a new one.
    for _, x in pairs({0, 20}) do
      assert(s.create_entity({name = GATE, position = {x, 0}, force = "player", raise_built = true})).force = rival
    end
    for _, g in pairs(gates(s)) do swap(g) end
    expect("both gates are left", #gates(s), 2)
    s.create_entity({name = SITE, position = {40, 0}, force = rival, raise_built = true})
    expect("a third one is refused", s.count_entities_filtered({name = SITE}), 0)
  end, ready = after(40), check = function(d)
    expect("both gates are left", #gates(d.limited), 2)
    for _, g in pairs(gates(d.limited)) do expect("and work", call("state", g.unit_number) ~= nil, true) end
  end},
  {name = "the mods change", act = function(d)
    local s = d.limited
    ---@cast s -nil
    -- A copy that an earlier version did not recognize: a building without a gate's parts.
    s.create_entity({name = COPY, position = {60, 0}, force = "player"})
    swap(only(d.s), true)
    d.before = snapshot(d.s, d.a)
    local known = #remote.call("bte-stargate", "get_gates")
    call("rebuild")
    expect("only the broken gate is new", #remote.call("bte-stargate", "get_gates"), known + 1)
  end, ready = after(40), check = function(d)
    found(d.s, d.a)
    expect("a known gate keeps its settings", call("field", d.a, "name"), "swap A")
    expect("and its destination", call("field", d.a, "partner"), d.b)
  end}
}

if SPACE_AGE then
  ---@type SwapStep[]
  local cold = {
    {name = "a gate on Aquilo", act = function(d)
      d.cold = game.planets["aquilo"].create_surface()
      local s = game.planets["nauvis"].surface
      for _, surface in pairs({d.cold, s}) do
        ---@cast surface -nil
        surface.request_to_generate_chunks({0, 0}, 3)
        surface.force_generate_chunk_requests()
        local tiles = {}
        for x = -20, 60 do for y = -20, 20 do tiles[#tiles + 1] = {name = "refined-concrete", position = {x, y}} end end
        surface.set_tiles(tiles)
        for _, entity in pairs(surface.find_entities_filtered({area = {{-20, -20}, {60, 20}}})) do
          if entity.valid and entity.type ~= "character" then entity.destroy() end
        end
        surface.create_entity({name = SITE, position = {30, 0}, force = "player", raise_built = true})
      end
      d.c = gate(d.cold, "swap cold")
    end, ready = after(60), check = function(d)
      expect("it is frozen", only(d.cold).frozen, true)
      expect("and knows it", call("field", d.c, "frozen"), true)
      expect("so is a construction site there", d.cold.count_entities_filtered({name = "bte-stargate-site-frost"}), 1)
      -- A finished gate would be replaced with a copy that needs no heat.
      local s = game.planets["nauvis"].surface
      ---@cast s -nil
      expect("but not one on Nauvis", s.count_entities_filtered({name = {"bte-stargate-site-frost", "bte-stargate-thermometer"}}), 0)
      swap(only(d.cold))
    end},
    {name = "it thaws as a copy that needs no heat", act = function() end, ready = after(10), check = function(d)
      expect("it is warm", only(d.cold).frozen, false)
      expect("and knows it", call("field", d.c, "frozen"), false)
      connect(d.c, d.b)
    end},
    {name = "it opens", act = function() end, ready = function(d) return call("is_open", d.c) end, check = function(d)
      -- Frozen in the same moment as its building is replaced.
      swap(only(d.cold))
    end},
    {name = "winter closes the connection", act = function() end, ready = function(d)
      return not call("is_open", d.c)
    end, check = function(d)
      expect("because it froze", call("field", d.c, "last_shutdown").reason, "frozen")
      found(d.cold, d.c)
      swap(only(d.cold))
    end},
    {name = "summer", act = function() end, ready = after(30), check = function(d)
      expect("it is warm again", call("field", d.c, "frozen"), false)
      expect("with its destination", call("field", d.c, "partner"), d.b)
    end}
  }
  for _, step in ipairs(cold) do steps[#steps + 1] = step end
end

-- Only a graphics run has a player.
---@type SwapStep
steps[#steps + 1] = {name = "a player has the window open", act = function(d)
  local player = game.players[1]
  if not player then return end
  call("open_window", 1, d.a)
  d.window = player.gui.screen["bte_stargate_window"]
  expect("the window is open", d.window ~= nil and d.window.valid, true)
  swap(only(d.s))
end, ready = after(40), check = function(d)
  local player = game.players[1]
  if not player then return end
  expect("it stays open", d.window ~= nil and d.window.valid, true)
  expect("for this gate", player.opened, d.window)
  swap(only(d.s), true)
  call("gui_event", "update", {})
  expect("also without events", d.window ~= nil and d.window.valid, true)
  log("STARGATE_SWAP_WINDOW_PASS")
end}

script.on_event(defines.events.script_raised_built, function(event)
  if storage.swapping and event.entity.valid and event.entity.name == GATE then swap(event.entity) end
end)

script.on_event("bte-on-stargate-changed", function(event)
  ---@cast event StargateEvent
  storage.heard[#storage.heard + 1] = event.change .. ":" .. tostring(event.gate_id)
  -- A gate can be gone before its event is raised.
  if not event.gate then expect("only a gate that is gone has no building", call("state", event.unit_number), nil) end
end)

script.on_event("bte-on-stargate-traveler-crossed", function(event)
  ---@cast event StargateEvent
  storage.crossed = {from = event.from, to = event.to, from_gate_id = event.from_gate_id, to_gate_id = event.to_gate_id}
end)

script.on_event(defines.events.on_entity_died, function(event)
  storage.cause = event.cause
end, {{filter = "name", name = "character"}})

script.on_init(function()
  storage.heard = {}
  for _, technology in pairs(game.forces["player"].technologies) do technology.researched = true end
  local s, t = lab("swap-a"), lab("swap-b")
  local d = {s = s, t = t, a = gate(s, "swap A", true), b = gate(t, "swap B", true)}
  straight(s, 1, 9, 91)
  straight(t, 1, 9, 121)
  assert(t.create_entity({name = "train-stop", position = {-1, 91}, direction = defines.direction.south, force = "player"})).backer_name = "swap far"
  -- The steps fill in the travelers.
  ---@cast d SwapTest
  call("harmless_kawoosh", true)
  if remote.interfaces["freeplay"] then remote.call("freeplay", "set_skip_intro", true) end
  storage.data, storage.step = d, 0
end)

script.on_event(defines.events.on_tick, function()
  if storage.done then return end
  for _, player in pairs(game.players) do
    if player.controller_type == defines.controllers.cutscene then player.exit_cutscene() end
  end
  ---@type SwapTest
  local d = storage.data
  if not storage.acting then
    storage.step = storage.step + 1
    local step = steps[storage.step]
    if not step then
      storage.done = true
      log("STARGATE_SWAP_TEST_PASS: gates keep their data, connections, trains, and wires when their building is replaced")
      return
    end
    storage.acting, storage.since = true, game.tick
    step.act(d)
    return
  end
  local step = steps[storage.step]
  if step.ready(d) then
    log("swap step " .. storage.step .. " (" .. step.name .. ") after " .. age() .. " ticks")
    storage.acting = false
    if step.check then step.check(d) end
  elseif age() > TIMEOUT then
    fail(step.name .. ": timed out; gate " .. serpent.line(call("state", d.a)))
  end
end)
