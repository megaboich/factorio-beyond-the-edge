-- Interactions between station layouts, circuits, saved games, and the two ends of a link.
local Review = {}
local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface("bte-review-" .. name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 0}, 3)
  s.force_generate_chunk_requests()
  return s
end

---@param s LuaSurface
---@param x number?
---@return integer
local function gate(s, x)
  x = x or 0
  local g = s.create_entity{name = "bte-stargate", position = {x, 0}, force = "player", raise_built = true}
  s.create_entity{name = "substation", position = {x + 11, -6}, force = "player"}
  local power = s.create_entity{name = "bte-stargate-test-power", position = {x + 14, -6}, force = "player"}
  power.power_production, power.electric_buffer_size, power.energy = 1e9, 1e10, 1e10
  ---@cast g -nil
  return g.unit_number
end

---@param id integer
---@param color defines.wire_connector_id?
---@return LuaLogisticSection?
---@return LuaEntity
local function wire(id, color)
  color = color or RED
  local g = game.get_entity_by_unit_number(id)
  ---@cast g -nil
  local comb = g.surface.create_entity{name = "constant-combinator", position = {-8, color == RED and 5 or 6}, force = "player"}
  ---@cast comb -nil
  comb.get_wire_connector(color, true).connect_to(g.get_wire_connector(color, true), false)
  local behavior = comb.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  return behavior.get_section(1), comb
end

---@param id integer
---@param key string
---@param signal SignalID?
local function output(id, key, signal)
  call("set_circuit", id, "signal", key, signal)
end

---@param id integer
---@param name string
---@param color defines.wire_connector_id?
---@return integer
local function value(id, name, color)
  return game.get_entity_by_unit_number(id).get_signal({type = "virtual", name = "signal-" .. name}, color or RED)
end

---@class TestVirtualSignal : SignalID, SignalFilter.struct

---@param name string
---@return TestVirtualSignal
local function virtual(name)
  return {type = "virtual", name = "signal-" .. name, quality = "normal"}
end

---@param s LuaSurface
---@return integer
local function station(s)
  local id = gate(s)
  assert(call("set_station", id, "single"))
  for y = 9, 83, 2 do
    s.create_entity{name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = "player"}
  end
  return id
end

-- A temporary stop in a player schedule is not a dispatcher assignment either.
---@param entrance LuaSurface
---@param destination LuaSurface
---@param temporary boolean
---@return LuaEntity?
local function send_train(entrance, destination, temporary)
  local stop = destination.create_entity{name = "train-stop", position = {-1, 61}, direction = defines.direction.south, force = "player"}
  stop.backer_name = destination.name .. " unload"
  local station = call("station", entrance)
  local loco = station.surface.create_entity{name = "locomotive", position = {1, 23}, direction = defines.direction.north, force = "player"}
  loco.insert{name = "coal", count = 10}
  local schedule = loco.train.get_schedule()
  schedule.add_record{station = station.backer_name, temporary = temporary, wait_conditions = {{type = "time", ticks = 600}}}
  schedule.add_record{station = assert(stop).backer_name, wait_conditions = {{type = "time", ticks = 6000}}}
  schedule.go_to_station(1)
  loco.train.manual_mode = false
  return stop
end

---@param expect fun(label:string,actual:unknown,expected:unknown)
---@return GateTestStep[]
function Review.steps(expect)
  local a, b, c, x, y, z, victim, stop, green_input
  local spared, wagon, grazed, clear, near, dry, beside, parts
  ---@type string[]
  local remains
  -- What the burst left on surface x, by name and position.
  ---@return string[]
  local function rubble()
    local list = {}
    for _, corpse in pairs(x.find_entities_filtered{type = "corpse"}) do
      list[#list + 1] = corpse.name .. " " .. serpent.line(corpse.position)
    end
    table.sort(list)
    return list
  end
  return {
    {1, function()
      for _, key in ipairs({"experimental-gates", "multiple-gates", "circuit-control", "duplex", "rail-transit", "double-track"}) do
        game.forces["player"].technologies["bte-stargate-" .. key].researched = true
      end
      call("harmless_kawoosh", true)
    end},
    {1, function()
      x, y, z = lab("a"), lab("b"), lab("c")
      a, b, c = station(x), station(y), station(z)
      call("pair", b, a)
      local function returns_to_b()
        local edge = call("state", a).id .. ">" .. call("state", b).id
        for _, link in ipairs(call("route_links")) do if link == edge then return true end end
        return false
      end
      expect("one-way has no return", returns_to_b(), false)
      call("set_duplex", b, true)
      expect("duplex invalidates a warm route cache", returns_to_b(), true)
      call("pair", c, a)
      call("set_duplex", c, true)
      expect("dispatcher graph uses the lower address for a return link", returns_to_b(), true)
      call("set_duplex", b, false)
      expect("one-way removes the cached return", returns_to_b(), false)
      call("set_duplex", c, false)
      call("set_duplex", b, true)
      call("set_station", b, "left")
      call("pair", a, b)
      call("set_station", a, "right")
      call("pair", a, c)
      expect("local double track still needs duplex after retarget", call("state", a).duplex, true)
      call("set_field", a, "duplex", false)
      expect("an inconsistent saved local double track cannot dial one way", call("set_enabled", a, true), false)
      call("set_enabled", a, false)
      call("set_duplex", a, true)
      call("set_setting", "allow-double-track", false)
      expect("downgraded layout", call("state", b).railway, "single")
      expect("track downgrade preserves direction", call("state", b).duplex, true)
      call("set_setting", "allow-double-track", true)
      call("set_duplex", b, true)
      call("pair", c, b)
      call("set_duplex", a, false)
      assert(call("set_enabled", b, true))
    end},
    {400, function()
      expect("A has C selected while B has opened a two-way connection", call("state", a).partner, c)
      stop = send_train(a, y, false)
    end},
    {850, function()
      local loco = y.find_entities_filtered{name = "locomotive"}[1]
      expect("ordinary train takes the open link to B and continues to its next stop", loco and loco.train.station, stop)
      if loco then loco.destroy() end
      call("set_enabled", b, false)
      assert(call("pair", a, nil))
      assert(call("pair", c, a))
      assert(call("set_duplex", c, true))
    end},
    {140, function() assert(call("set_enabled", c, true)) end},
    {400, function()
      expect("A has no destination selected", call("state", a).partner, nil)
      expect("B has a lower ID than the connected gate C", call("state", b).id < call("state", c).id, true)
      stop = send_train(a, z, true)
    end},
    {850, function()
      local loco = z.find_entities_filtered{name = "locomotive"}[1]
      expect("temporary gate stop uses the live connection regardless of IDs", loco and loco.train.station, stop)
      for _, s in pairs({x, y, z}) do game.delete_surface(s) end
    end},
    -- The colors of the Input and Output sections. X is 3 on red and 5 on green, and G is B's ID on red only.
    {1, function()
      x = lab("networks")
      a, b = gate(x), gate(x, 30)
      local red = assert(wire(a))
      red.set_slot(1, {value = virtual("X"), min = 3})
      red.set_slot(2, {value = virtual("G"), min = call("state", b).id})
      local green
      green, green_input = wire(a, GREEN)
      assert(green).set_slot(1, {value = virtual("X"), min = 5})
      call("set_charge", a, 1e8)
      call("write_condition_values", a, virtual("X"), 3, "3", "deactivate")
    end},
    {10, function()
      expect("both input colors add up", call("circuit_input", a, virtual("X")), 8)
      expect("readings go out on both colors", value(a, "E") > 0 and value(a, "E"), value(a, "E", GREEN))
      expect("a reading on both colors counts twice, as in the game's own buildings", call("circuit_input", a, virtual("E")), 2 * value(a, "E"))
      expect("X = 3 is false for the sum", call("field", a, "stop"), false)
      call("set_network", a, "output", "red", false)
    end},
    {10, function()
      expect("no reading on red", value(a, "E"), 0)
      expect("readings stay on green", value(a, "E", GREEN) > 0, true)
      expect("a reading on one color counts once", call("circuit_input", a, virtual("E")), value(a, "E", GREEN))
      expect("the player's red wire still works", call("circuit_input", a, virtual("X")), 8)
      call("set_network", a, "input", "green", false)
      call("set_circuit", a, "address_on", true)
    end},
    {10, function()
      expect("red input alone", call("circuit_input", a, virtual("X")), 3)
      expect("green readings stay out of the red input", call("circuit_input", a, virtual("E")), 0)
      expect("conditions follow the input color", call("field", a, "stop"), true)
      expect("so does the destination", call("state", a).partner, b)
      call("rebuild")
    end},
    {10, function()
      expect("a rebuild keeps the output color", value(a, "E") == 0 and value(a, "E", GREEN) > 0, true)
      expect("a rebuild keeps the input color", call("circuit_input", a, virtual("X")), 3)
      call("set_circuit", a, "read_on", false)
    end},
    {10, function() call("set_circuit", a, "read_on", true) end},
    {10, function()
      expect("a new publisher uses the output color", value(a, "E") == 0 and value(a, "E", GREEN) > 0, true)
      call("set_network", a, "input", "red", false)
      call("set_network", a, "input", "green", true)
      call("set_network", a, "output", "red", true)
      call("set_network", a, "output", "green", false)
    end},
    {10, function()
      expect("green input alone", call("circuit_input", a, virtual("X")), 5)
      expect("readings moved to red", value(a, "E") > 0 and value(a, "E", GREEN), 0)
      green_input.destroy()
    end},
    {10, function()
      expect("an input color without a wire reads nothing", call("circuit_input", a, virtual("X")), nil)
      expect("and its conditions are off", call("field", a, "stop"), nil)
      expect("readings still go out on red", value(a, "E") > 0, true)
      call("set_network", a, "output", "red", false)
      call("set_network", a, "input", "green", false)
    end},
    {10, function()
      expect("no output color, no readings", value(a, "E") + value(a, "E", GREEN), 0)
      expect("no input color, no input", call("circuit_input", a, virtual("X")), nil)
      game.delete_surface(x)
    end},
    {1, function()
      x = lab("migration")
      a, b, c = gate(x), gate(x, 30), gate(x, 60)
      wire(a).set_slot(1, {value = virtual("G"), min = call("state", c).id})
      call("force_legacy_state", a, b)
      call("set_charge", a, 1e8)
      call("set_field", a, "address_on", nil)
      call("set_field", a, "read_on", nil)
      local behavior = game.get_entity_by_unit_number(a).get_or_create_control_behavior()
      ---@cast behavior LuaAssemblingMachineControlBehavior
      behavior.circuit_enable_disable = true
      behavior.circuit_condition = {first_signal = virtual("G"), comparator = ">", constant = 0}
      call("rebuild")
    end},
    {30, function()
      expect("0.1 enable G does not retarget", call("state", a).partner, b)
      expect("0.1 enable G still activates", call("state", a).enabled, true)
      expect("0.1 wiring receives no new E signal", call("state", a).signals.E > 0 and value(a, "E"), 0)
      game.delete_surface(x)
    end},
    {1, function()
      x = lab("station")
      a, b = gate(x), gate(x, 32)
      wire(a)
      call("pair", a, b)
      call("set_field", a, "cool_until", game.tick + 3600)
      output(a, "C", virtual("Q"))
      call("set_station", a, "single")
    end},
    {10, function()
      expect("station activation keeps output mapping", value(a, "Q") >= 59, true)
      -- Simulate an early 0.2 save with rail entities and picker values in the same table.
      local mixed = call("field", a, "rail_signals")
      mixed.G, mixed.E = virtual("Z"), false
      call("set_field", a, "signals", mixed)
      call("set_field", a, "rail_signals", nil)
      call("set_charge", a, 1e8)
      output(a, "C", virtual("W"))
      call("rebuild")
    end},
    {10, function()
      expect("station rebuild keeps output mapping", value(a, "W") >= 59, true)
      expect("old keyed selection survives", call("field", a, "circuit_signals").G.name, "signal-Z")
      expect("an explicit clear stays silent", value(a, "E"), 0)
      expect("rebuild drops the old signal", value(a, "Q"), 0)
      call("set_circuit", a, "read_on", false)
    end},
    {10, function()
      expect("readouts off removes private combinator", x.count_entities_filtered{name = "bte-stargate-circuit-output"}, 0)
      call("set_circuit", a, "read_on", true)
      output(a, "E", nil)
      expect("cleared signal survives station teardown", call("set_station", a, nil), true)
      expect("rail signals removed", x.count_entities_filtered{type = "rail-signal"}, 0)
      output(a, "E", virtual("W"))
    end},
    {10, function()
      local readings = call("state", a).signals
      expect("two readings sharing W are summed", readings.E > 1 and readings.C > 1
        and math.abs(value(a, "W") - readings.E - readings.C) <= 1, true)
      output(a, "C", nil)
      game.get_entity_by_unit_number(a).die()
      expect("destroying a gate clears its publisher", x.count_entities_filtered{name = "bte-stargate-circuit-output"}, 0)
      game.delete_surface(x)
    end},
    {1, function()
      x = lab("missing-signals")
      a = gate(x)
      wire(a)
      call("write_condition_values", a, {name = "bte-removed-item"}, 1, "0", "activate")
      call("write_condition_values", a, {name = "iron-plate", quality = "bte-removed-quality"}, 1, "0", "deactivate")
      output(a, "G", {type = "virtual", name = "bte-removed-signal"})
      output(a, "E", {type = "fluid", name = "bte-removed-fluid"})
      call("set_field", a, "address_on", true)
      call("set_charge", a, 1e8)
      call("rebuild")
    end},
    {10, function()
      expect("missing item condition disabled", call("field", a, "activate_on"), false)
      expect("missing quality condition disabled", call("field", a, "deactivate_on"), false)
      expect("missing address stays cleared", call("field", a, "address"), nil)
      expect("missing output does not fall back to E", value(a, "E"), 0)
      game.delete_surface(x)
    end},
    {1, function()
      x, y = lab("strike"), lab("other")
      a, b = gate(x), gate(y)
      victim = x.create_entity{name = "character", position = {1, 6}, force = "player"}
      victim.character_running_speed_modifier = 0.25
      call("harmless_kawoosh", {x.name, y.name})
      call("pair", a, b)
      assert(call("set_enabled", a, true))
    end},
    {1, function()
      expect("victim held at ignition", victim.character_running_speed_modifier, -1)
      game.get_entity_by_unit_number(a).die()
    end, ready = function() return call("field", a, "veil_from") ~= nil end},
    {70, function()
      expect("destroyed gate cancels the strike and restores speed", victim.valid and victim.character_running_speed_modifier, 0.25)
      game.delete_surface(x)
      game.delete_surface(y)
    end},
    -- The burst destroys whatever it touches. The gate is centered on (1, 1), so it ends at y = 8 and the burst
    -- at y = 12. At x the nose of a waiting train reaches into it. At y a chain signal on the fourth tile holds
    -- the train further back.
    {1, function()
      x, y = lab("queue"), lab("queue-exit")
      a, b = station(x), station(y)
      call("harmless_kawoosh", {x.name, y.name})
      call("pair", a, b)
      y.create_entity{name = "rail-chain-signal", position = {2.5, 11.5}, direction = defines.direction.south, force = "player"}
      ---@param s LuaSurface
      ---@param id integer
      ---@return LuaEntity
      local function waiting(s, id)
        s.create_entity{name = "cargo-wagon", position = {1, 30}, direction = defines.direction.north, force = "player"}
        local loco = assert(s.create_entity{name = "locomotive", position = {1, 23}, direction = defines.direction.north, force = "player"})
        loco.insert{name = "coal", count = 10}
        loco.train.get_schedule().add_record{station = call("station", id).backer_name, wait_conditions = {{type = "time", ticks = 6000}}}
        loco.train.manual_mode = false
        return loco
      end
      victim, spared = waiting(x, a), waiting(y, b)
      wagon = victim.train.carriages[2]
      -- Turned vehicles beside the corner of the burst: one touches it, and only the upright box around the other does.
      ---@param dx number
      ---@param dy number
      ---@param orientation number
      ---@return LuaEntity
      local function tank(dx, dy, orientation)
        local vehicle = assert(x.create_entity{name = "tank", position = {dx, dy}, force = "player"})
        vehicle.orientation = orientation
        return vehicle
      end
      grazed, clear = tank(-2.35, 11.35, 0.875), tank(5.1, 12.1, 0.125)
      -- On the gate, but beside the foam or behind it. The last one is at the gate's front corner.
      dry = {tank(-5, 7, 0), tank(1, -4, 0), tank(-6.5, 8.6, 0.125)}
      -- Its remains lie partly under the parts that the gate places as it opens.
      near = tank(-3.25, 8.95, 0.2)
      -- A gate right beside it shares its edge.
      beside = assert(x.create_entity{name = "bte-stargate", position = {-14, 0}, force = "player", raise_built = true})
      parts = x.count_entities_filtered{area = {{-19.9, -5.9}, {-6.1, 7.9}}}
    end},
    {400, function()
      expect("a train waits at the entry signal", victim.valid and victim.train.state, defines.train_state.wait_signal)
      expect("only its nose is in the burst", victim.position.y >= 12 and victim.bounding_box.left_top.y < 12, true)
      expect("a train waits at a chain signal", spared.valid and spared.train.state, defines.train_state.wait_signal)
      assert(call("set_enabled", a, true))
    end},
    {1, function()
      expect("nothing is destroyed before the burst strikes", victim.valid and grazed.valid, true)
    end, ready = function() return call("field", a, "veil_from") ~= nil end},
    {70, function()
      expect("the burst destroys a locomotive that it touches", victim.valid, false)
      expect("and spares the wagon behind it", wagon.valid and wagon.health == wagon.max_health, true)
      expect("a chain signal keeps a train clear of the burst", spared.valid and spared.health == spared.max_health, true)
      expect("the burst destroys a turned vehicle that it touches", grazed.valid, false)
      expect("and spares a turned vehicle beside it", clear.valid, true)
      for i, vehicle in ipairs(dry) do
        expect("the burst spares what the foam does not reach, " .. i, vehicle.valid and vehicle.health == vehicle.max_health, true)
      end
      expect("the burst destroys a tank at the front of the gate", near.valid, false)
      remains = rubble()
      expect("and leaves the remains of all three", #remains, 3)
      expect("the burst spares the gate next door", beside.valid and beside.health == beside.max_health, true)
      expect("and all of its parts", x.count_entities_filtered{area = {{-19.9, -5.9}, {-6.1, 7.9}}}, parts)
    end},
    {60, function()
      expect("the remains stay when the gate opens", table.concat(rubble(), " "), table.concat(remains, " "))
      call("set_enabled", a, false)
    end, ready = function() return call("is_open", a) end},
    {120, function()
      expect("and when it closes", table.concat(rubble(), " "), table.concat(remains, " "))
      for _, id in pairs({a, b}) do
        call("set_field", id, "cooldown", nil)
        call("set_field", id, "cool_until", nil)
      end
      assert(call("set_enabled", a, true))
    end},
    {1, function()
      expect("and until the next burst strikes", #rubble(), 3)
    end, ready = function() return call("field", a, "veil_from") ~= nil end},
    {70, function()
      expect("the next burst clears them", #rubble(), 0)
      call("harmless_kawoosh", true)
      game.delete_surface(x)
      game.delete_surface(y)
    end},
    -- In a save from before the setting existed, every opening has been harmless so far.
    {1, function()
      expect("the update turns the burst off in an older save", call("update_settings", nil)["deadly-kawoosh"], false)
      expect("and leaves the other settings alone", settings.global["bte-stargate-allow-two-way"].value, true)
      expect("canceling the review keeps it off", call("review_cancel") and settings.global["bte-stargate-deadly-kawoosh"].value, false)
      call("set_setting", "deadly-kawoosh", true)
      expect("a later update keeps the chosen value", call("update_settings", {["deadly-kawoosh"] = true})["deadly-kawoosh"], true)
      call("review_cancel")
    end}
  }
end

return Review
