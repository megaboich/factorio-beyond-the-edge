-- Regression checks for the 0.2.0 code audit, numbered as in that audit. Each one first reproduced the reported
-- fault; the step that checks it names the issue.
local Audit = {}
local GATE = "bte-stargate"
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
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 0}, 3)
  s.force_generate_chunk_requests()
  return s
end

---@param s LuaSurface
---@param x number?
---@param force LuaForce?
---@return LuaEntity
local function gate(s, x, force)
  return assert(s.create_entity({name = GATE, position = {x or 0, 0}, force = force or "player", raise_built = true}))
end

---@param g LuaEntity
local function feed(g)
  local s, p = g.surface, g.position
  s.create_entity({name = "substation", position = {p.x + 11, p.y - 6}, force = g.force})
  local supply = s.create_entity({name = "bte-stargate-test-power", position = {p.x + 14, p.y - 6}, force = g.force})
  supply.power_production, supply.electric_buffer_size, supply.energy = 1e9, 1e10, 1e10
end

---@param s LuaSurface
---@return boolean
local function yellow(s)
  local lamps = call("field", s.find_entities_filtered({name = "bte-stargate"})[1].unit_number, "lamps")
  return lamps ~= nil and lamps.tint == "yellow"
end

---@param g LuaEntity
---@return boolean,LocalisedString?
local function station_single(g)
  return call("set_station", g.unit_number, "single")
end

---@param force LuaForce
---@param keys string[]
local function research(force, keys)
  for _, key in ipairs(keys) do force.technologies["bte-stargate-" .. key].researched = true end
end

---@param strict fun(label:string,actual:unknown,expected:unknown)
---@return GateTestStep[]
function Audit.steps(strict)
  local a = {}
  local capacity = prototypes.mod_data["bte-stargate-power"].data.capacity
  -- Every check runs, so one run shows all the faults; the last step fails if any did.
  local failures = 0
  ---@param label string
  ---@param actual unknown
  ---@param expected unknown
  local function expect(label, actual, expected)
    if actual ~= expected then
      failures = failures + 1
      log("AUDIT_FAIL " .. label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
  end
  return {
    -- 1.2 and 2.4.1: a one-way connection cancelled while its veils form.
    {5, function()
      storage.audit = a
      research(game.forces["player"], {"experimental-gates", "duplex", "double-track", "rail-transit", "circuit-control",
        "multiple-gates"})
      a.sa, a.sb = lab("bte-audit-form-a"), lab("bte-audit-form-b")
      a.ga, a.gb = gate(a.sa), gate(a.sb)
      feed(a.ga)
      call("harmless_kawoosh", {a.sa.name, a.sb.name})
      a.caught = a.sb.create_entity({name = "character", position = {1, 3}, force = "player"})
      a.rider = a.sb.create_entity({name = "character", position = {-1, 6}, force = "player"})
      a.car = a.sb.create_entity({name = "car", position = {-1, 6}, force = "player"})
      a.car.set_passenger(a.rider)
      call("pair", a.ga.unit_number, a.gb.unit_number)
      call("set_charge", a.ga.unit_number, 1e15)
      expect("audit: the pair activates", call("set_enabled", a.ga.unit_number, true), true)
    end},
    {1, function()
      expect("audit: the receiver forms", call("field", a.gb.unit_number, "receiving"), "forming")
    end, ready = function()
      return call("field", a.gb.unit_number, "receiving") == "forming"
    end},
    {20, function()
      expect("2.4.3: a held passenger leaves the vehicle", a.rider.valid and a.rider.vehicle, nil)
      call("set_enabled", a.ga.unit_number, false)
    end},
    {5, function()
      expect("1.2: a receiver cancelled while forming stops forming", call("field", a.gb.unit_number, "veil_from"), nil)
    end},
    {300, function()
      expect("1.2: a receiver cancelled while forming keeps no formation", call("field", a.gb.unit_number, "veil_from"), nil)
      expect("1.2: and stops receiving", call("field", a.gb.unit_number, "receiving"), nil)
      expect("1.2: and its lamps leave yellow", yellow(a.sb), false)
      expect("2.4.1: a burst cancelled before it strikes kills no one", a.caught.valid, true)
      expect("2.4.1: and releases the held", a.caught.valid and a.caught.character_running_speed_modifier, 0)
      -- The receiver can start another opening before the first strike's deadline.
      a.other = gate(a.sa, 36)
      call("pair", a.other.unit_number, a.gb.unit_number)
      a.bystander = assert(a.sb.create_entity({name = "character", position = {1, 7}, force = "player"}))
      a.bystander.character_running_speed_modifier = 0.25
      call("set_charge", a.ga.unit_number, capacity)
      assert(call("set_enabled", a.ga.unit_number, true))
    end},
    {1, function()
      expect("the first burst holds the character", a.bystander.character_running_speed_modifier, -1)
      assert(call("set_enabled", a.ga.unit_number, false))
      expect("canceling releases the character immediately", a.bystander.character_running_speed_modifier, 0.25)
      call("set_charge", a.other.unit_number, capacity)
      assert(call("set_enabled", a.other.unit_number, true))
    end, ready = function() return call("field", a.gb.unit_number, "receiving") == "forming" end},
    {60, function()
      expect("the receiver starts its second burst", call("field", a.gb.unit_number, "receiving"), "forming")
    end},
    {63, function()
      expect("a canceled strike cannot kill during the next burst", a.bystander.valid, true)
    end},
    {1, function()
      expect("the second strike kills on its own deadline", a.bystander.valid, false)
      call("harmless_kawoosh", true)
      for _, s in pairs({a.sa, a.sb}) do game.delete_surface(s) end
    end},

    -- 1.3: the gate's own readings, read back with both wire colours attached.
    {5, function()
      a.sc = lab("bte-audit-wires")
      a.gc = gate(a.sc)
      feed(a.gc)
      for i, id in ipairs({RED, GREEN}) do
        local pole = a.sc.create_entity({name = "medium-electric-pole", position = {-10, i * 2}, force = "player"})
        ---@cast pole -nil
        a.gc.get_wire_connector(id, true).connect_to(pole.get_wire_connector(id, true), false)
      end
      call("set_charge", a.gc.unit_number, 2e9)
    end},
    {120, function()
      local own = call("state", a.gc.unit_number).signals.E
      expect("1.3: the gate has energy to read", own > 0, true)
      expect("1.3: with red and green wired, the input counts the gate's own reading twice, as in the game's own buildings",
        call("circuit_input", a.gc.unit_number, {type = "virtual", name = "signal-E"}), 2 * own)
      -- 2.3.1: a reading on a signal of another quality keeps that quality.
      if prototypes.quality["rare"] then
        call("set_circuit", a.gc.unit_number, "signal", "E", {type = "virtual", name = "signal-E", quality = "rare"})
      end
      -- 2.3.2: a 0.1 save's native condition on a special signal is not carried over.
      local behavior = a.gc.get_or_create_control_behavior()
      ---@cast behavior LuaAssemblingMachineControlBehavior
      behavior.circuit_enable_disable = true
      behavior.circuit_condition = {first_signal = {type = "virtual", name = "signal-anything"}, comparator = ">", constant = 0}
      call("set_field", a.gc.unit_number, "activate", nil)
      local migrated = call("circuits_init", a.gc.unit_number)
      expect("2.3.2: a special signal is not migrated", migrated.activate, nil)
    end},
    {10, function()
      if prototypes.quality["rare"] then
        local output = a.sc.find_entities_filtered({name = "bte-stargate-circuit-output"})[1]
        local behavior = output.get_control_behavior()
        ---@cast behavior LuaConstantCombinatorControlBehavior
        local slot = behavior.get_section(1).get_slot(1)
        expect("2.3.1: the published reading keeps its quality", slot.value and slot.value.quality, "rare")
      end
      call("set_charge", a.gc.unit_number, 0)
    end},
    {9, function()
      expect("empty passive gate releases its publisher", a.sc.count_entities_filtered({name = "bte-stargate-circuit-output"}), 0)
      call("set_field", a.gc.unit_number, "cool_until", game.tick + 55)
    end},
    {9, function()
      expect("cooldown wakes a passive gate", a.gc.get_signal({type = "virtual", name = "signal-C"}, RED), 1)
      call("set_field", a.gc.unit_number, "cool_until", game.tick)
      call("write_condition_values", a.gc.unit_number, {type = "virtual", name = "signal-X"}, 3, "0", "deactivate")
    end},
    {9, function()
      expect("an empty gate still checks active inputs", call("field", a.gc.unit_number, "stop"), true)
      call("set_circuit", a.gc.unit_number, "deactivate_on", false)
    end},
    {9, function()
      expect("disabling the condition clears a true stop", call("field", a.gc.unit_number, "stop"), nil)
      expect("expired cooldown clears the wire", a.gc.get_signal({type = "virtual", name = "signal-C"}, RED), 0)
      expect("the gate sleeps again", a.sc.count_entities_filtered({name = "bte-stargate-circuit-output"}), 0)
      call("set_circuit", a.gc.unit_number, "signal", "E", {type = "virtual", name = "signal-E"})
      call("set_charge", a.gc.unit_number, 100e6)
    end},
    {9, function()
      expect("charge wakes the publisher after a remap", a.gc.get_signal({type = "virtual", name = "signal-E"}, GREEN) > 0, true)
      game.delete_surface(a.sc)
    end},

    -- 1.4: pairing with a double-track gate.
    {5, function()
      a.sd, a.se, a.sf = lab("bte-audit-pair-a"), lab("bte-audit-pair-b"), lab("bte-audit-pair-c")
      a.gd, a.ge, a.gf = gate(a.sd), gate(a.se), gate(a.sf)
      call("set_duplex", a.ge.unit_number, true)
      expect("audit: a double-track gate", call("set_station", a.ge.unit_number, "right"), true)
      -- A layout rebuild repairs missing pictures without replacing the station or its interlock.
      local station = call("station", a.ge.unit_number)
      local block = call("field", a.ge.unit_number, "train_block")
      local upper = call("field", a.ge.unit_number, "top")
      upper.destroy()
      call("rebuild")
      expect("rebuild restores exactly one arch", a.se.count_entities_filtered({name = "bte-stargate-top"}), 1)
      expect("rebuild retains the station", call("station", a.ge.unit_number), station)
      expect("rebuild retains the closed departure barrier", call("field", a.ge.unit_number, "train_block"), block)
      expect("rebuild keeps both lanes", a.se.count_entities_filtered({name = "bte-stargate-rail"}), 6)
      call("pair", a.gd.unit_number, a.ge.unit_number)
      call("pair", a.gd.unit_number, a.gf.unit_number)
      expect("1.4: a dialer leaving a double-track gate returns to one-way", call("state", a.gd.unit_number).duplex, false)
      call("set_setting", "allow-two-way", false)
      call("pair", a.gd.unit_number, a.ge.unit_number)
      expect("1.4: pairing never turns on two-way travel that is not allowed", call("state", a.gd.unit_number).duplex, false)
      call("set_setting", "allow-two-way", true)
      call("set_setting", "allow-double-track", true)
    end},

    -- 2.1.4: an unpaired two-way gate is listed as a change.
    {5, function()
      call("pair", a.gd.unit_number, nil)
      call("set_duplex", a.gd.unit_number, true)
      local found = false
      for _, line in ipairs(call("review_changes", {["allow-two-way"] = false})) do
        if line[1] == "bte-stargate-review.change-one-way" then found = true end
      end
      expect("2.1.4: an unpaired two-way gate counts as a change", found, true)
      for _, s in pairs({a.sd, a.se, a.sf}) do game.delete_surface(s) end
    end},

    -- 1.5: cloning a linked gate leaves none of its control panel lights behind, and a gate right beside
    -- the clone keeps its pictures. The companions' boxes are as wide as the gate, so they touch the clone's.
    {5, function()
      a.sg, a.sh = lab("bte-audit-clone-a"), lab("bte-audit-clone-b")
      a.gg, a.gh = gate(a.sg), gate(a.sh)
      a.gn = assert(a.sg.create_entity({name = GATE, position = {14, 50}, force = "player", raise_built = true}))
      feed(a.gg)
      call("pair", a.gg.unit_number, a.gh.unit_number)
      call("set_enabled", a.gg.unit_number, true)
      call("set_field", a.gg.unit_number, "inbound", 1)
      call("set_charge", a.gn.unit_number, capacity / 2)
    end},
    {10, function()
      for _, light in ipairs({"", "-incoming", "-charge"}) do
        expect("audit: the gate to clone has its console" .. light,
          a.sg.count_entities_filtered({name = "bte-stargate-console" .. light, position = {1, 3}, radius = 1}), 1)
      end
      a.sg.clone_area({source_area = {{-6, -6}, {8, 8}}, destination_area = {{-6, 44}, {8, 58}}, clear_destination_entities = false})
      for _, key in ipairs({"body", "top", "devices", "console_charge"}) do
        local picture = call("field", a.gn.unit_number, key)
        expect("a gate beside a clone keeps its " .. key, picture ~= nil and picture.valid, true)
      end
    end},
    {5, function()
      for _, light in ipairs({"", "-incoming", "-charge"}) do
        expect("1.5: a cloned unlinked gate has no stray console" .. light,
          a.sg.count_entities_filtered({name = "bte-stargate-console" .. light, position = {1, 53}, radius = 1}), 0)
      end
      expect("audit: the clone is a gate", a.sg.count_entities_filtered({name = GATE, position = {0, 50}, radius = 1}), 1)
      expect("audit: the clone has one body", a.sg.count_entities_filtered({name = "bte-stargate-body", position = {1, 53}, radius = 1}), 1)
      for _, s in pairs({a.sg, a.sh}) do game.delete_surface(s) end
    end},

    -- The charge strip on the control panel: no power, no connection, and not switched on.
    {5, function()
      a.sp = lab("bte-audit-charge")
      a.gp = gate(a.sp)
    end},
    {12, function()
      local state = call("state", a.gp.unit_number)
      expect("an empty gate shows no charge", state.console_charge, nil)
      expect("an unlinked gate shows no role", state.console, nil)
      expect("nothing on its way, no arrival light", state.console_incoming, false)
      call("set_charge", a.gp.unit_number, capacity * 0.06)
    end},
    {6, function()
      local strip = call("state", a.gp.unit_number).console_charge
      expect("a nearly empty bank lights one red step", strip and strip.step == 1 and strip.color.r > 0.9 and strip.color.g < 0.3, true)
      call("set_charge", a.gp.unit_number, capacity * 0.54)
    end},
    {6, function()
      local strip = call("state", a.gp.unit_number).console_charge
      expect("half a bank lights half the strip in yellow", strip and strip.step == 10 and strip.color.r > 0.9 and strip.color.g > 0.6, true)
      call("field", a.gp.unit_number, "console_charge").destroy()
      call("rebuild")
    end},
    {6, function()
      local strip = call("state", a.gp.unit_number).console_charge
      expect("rebuild restores a lost strip", strip and strip.step, 10)
      call("set_charge", a.gp.unit_number, capacity * 0.99)
    end},
    {6, function()
      expect("only a full bank fills the strip", call("state", a.gp.unit_number).console_charge.step, 19)
      call("set_charge", a.gp.unit_number, capacity)
    end},
    {6, function()
      local strip = call("state", a.gp.unit_number).console_charge
      expect("a full bank fills the strip in green", strip and strip.step == 20 and strip.color.g > 0.9 and strip.color.r < 0.5, true)
      call("set_keep_charged", a.gp.unit_number, false)
    end},
    {900, function()
      -- 15 s of leakage leaves about 93 %. The gate sleeps, so only the strip's own pass sees it.
      expect("the strip follows the leak of a sleeping gate", call("state", a.gp.unit_number).console_charge.step, 18)
      call("set_charge", a.gp.unit_number, 0)
    end},
    {6, function()
      expect("an emptied bank turns the strip off", call("state", a.gp.unit_number).console_charge, nil)
      expect("the strip leaves nothing behind", a.sp.count_entities_filtered({name = "bte-stargate-console-charge"}), 0)
      game.delete_surface(a.sp)
    end},

    -- 2.2: a station gate that selected nothing routes back through the station gate that selected it.
    {5, function()
      a.routes = {}
      local back = lab("bte-audit-route-hub")
      local hub = gate(back)
      station_single(hub)
      a.routes[#a.routes + 1] = back
      -- Foot gates first, so a scan in any order meets one before the station.
      for i = 1, 4 do
        local s = lab("bte-audit-route-foot-" .. i)
        call("pair", gate(s).unit_number, hub.unit_number)
        a.routes[#a.routes + 1] = s
      end
      local s = lab("bte-audit-route-station")
      local far = gate(s)
      station_single(far)
      call("pair", far.unit_number, hub.unit_number)
      a.routes[#a.routes + 1] = s
      local hub_id, far_id = call("state", hub.unit_number).id, call("state", far.unit_number).id
      local function routed()
        for _, link in ipairs(call("route_links")) do
          if link == hub_id .. ">" .. far_id then return true end
        end
        return false
      end
      expect("2.2: a one-way station gives its destination no way back", routed(), false)
      call("set_duplex", far.unit_number, true)
      expect("2.2: the hub routes back through the two-way station gate that selected it", routed(), true)
      for _, r in pairs(a.routes) do game.delete_surface(r) end
    end},

    -- 2.1.2: construction sites count as gates when only one gate per planet is allowed.
    {5, function()
      a.si = lab("bte-audit-sites")
      gate(a.si, 0)
      a.site = a.si.create_entity({name = "bte-stargate-construction-site", position = {40, 0}, force = "player", raise_built = true})
      expect("audit: a second site is allowed with multiple gates", a.site ~= nil and a.site.valid, true)
      call("set_setting", "allow-multiple-gates", false)
      expect("2.1.2: one gate per planet removes the extra construction site", a.site.valid, false)
      call("set_setting", "allow-multiple-gates", true)
      game.delete_surface(a.si)
    end},

    -- 2.5: a site's ghost on an occupied planet is refused when placed, before a kit is sent.
    {5, function()
      local tech = game.forces["player"].technologies["bte-stargate-multiple-gates"]
      tech.researched = false
      local s = lab("bte-audit-ghost")
      gate(s, 0)
      local ghost = s.create_entity({name = "entity-ghost", inner_name = "bte-stargate-construction-site",
        position = {40, 0}, force = "player", raise_built = true})
      expect("2.5: a site's ghost on an occupied planet is removed", ghost ~= nil and ghost.valid, false)
      tech.researched = true
      game.delete_surface(s)
    end},

    -- 2.1.1: a single-world force without multiple-gates research cannot place a second gate.
    {5, function()
      local force = game.forces["bte-audit"] or game.create_force("bte-audit")
      research(force, {"experimental-gates"})
      a.sj = lab("bte-audit-one-world")
      a.first = gate(a.sj, 0, force)
      a.second = a.sj.create_entity({name = GATE, position = {40, 0}, force = force, raise_built = true})
      expect("2.1.1: a single-world force needs research for a second gate",
        a.first.valid and (a.second == nil or not a.second.valid), true)
      game.delete_surface(a.sj)
    end},
    -- Train barrier: an unready station gate (paired with a non-station gate) stops manual trains
    -- in front of the veil with no damage while leaving foot travel unaffected; once the partner
    -- enables station mode and the gate opens, the barrier clears and the waiting train enters.
    {5, function()
      a.tba, a.tbb = lab("bte-audit-tbarrier-a"), lab("bte-audit-tbarrier-b")
      local ga, gb = gate(a.tba, 0), gate(a.tbb, 0)
      feed(ga)
      call("set_keep_charged", gb.unit_number, true)
      station_single(ga)
      call("pair", ga.unit_number, gb.unit_number)
      for y = 9, 31, 2 do
        a.tba.create_entity({name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = "player"})
        a.tbb.create_entity({name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = "player"})
      end
      local loco = assert(a.tba.create_entity({name = "locomotive", position = {1, 25}, direction = defines.direction.north, force = "player"}))
      loco.insert({name = "nuclear-fuel", count = 2})
      loco.train.manual_mode = true
      loco.train.speed = 1.0
      a.driver = assert(a.tba.create_entity({name = "character", position = {4, 25}, force = "player"}))
      loco.set_driver(a.driver)
      a.tba_gate, a.tbb_gate, a.tba_loco = ga, gb, loco
      expect("train barrier placed on unready station gate",
        a.tba.count_entities_filtered({name = "bte-stargate-train-block", position = {1, 3.5}}), 1)
    end},
    {60, function()
      local loco = a.tba_loco
      expect("manual train stopped before veil with no damage",
        loco.valid and loco.train.speed == 0 and loco.bounding_box.left_top.y >= 3.0 and loco.health == loco.max_health, true)
      expect("character ignores train barrier",
        a.tba.can_place_entity({name = "character", position = {1, 3.5}, force = "player"}), true)
      station_single(a.tbb_gate)
      call("set_enabled", a.tba_gate.unit_number, true)
    end},
    {1, function()
      expect("waiting manual train admitted once partner became a station", a.tba_loco.valid, false)
      expect("the locomotive is still in transit", #call("parked", a.tba.name), 1)
      a.opposing = assert(a.tbb.create_entity({name = "locomotive", position = {1, 25}, direction = defines.direction.north, force = "player"}))
      a.opposing.train.manual_mode = true
      a.opposing.train.speed = 1
    end, ready = function() return not a.tba_loco.valid end},
    {60, function()
      expect("a manual train stops outside the receiving ring while the first carriage is in limbo",
        a.opposing.train.speed == 0 and a.opposing.bounding_box.left_top.y >= 3, true)
      a.sleep_tick = call("bank", a.tbb_gate.unit_number).tick
    end},
    {12, function()
      expect("an off-grid receiver with keep charged leaves its empty bank asleep",
        call("bank", a.tbb_gate.unit_number).tick, a.sleep_tick)
      feed(a.tbb_gate)
    end},
    {131, function()
      expect("power returning wakes a receiver with keep charged", call("charge", a.tbb_gate.unit_number) > 0.99, true)
      expect("the barrier stays up through the last tick of limbo", a.tbb.count_entities_filtered({name = "bte-stargate-train-block"}), 1)
    end},
    {1, function()
      call("messages")
      expect("the barrier clears at tick 204 even with a manual locomotive against it",
        a.tbb.count_entities_filtered({name = "bte-stargate-train-block"}), 0)
      expect("an obstructed exit cannot keep the train in limbo", #call("parked", a.tba.name), 0)
      local arrived = a.driver.vehicle
      expect("the locomotive emerges on schedule with its driver seated",
        arrived ~= nil and arrived.surface == a.tbb and math.abs(arrived.train.speed) > 0, true)
      expect("the arriving locomotive starts separate from the obstruction",
        arrived ~= nil and a.opposing.valid and arrived.train ~= a.opposing.train, true)
      a.arrived = arrived
    end},
    {60, function()
      expect("the emerging train hits the manual locomotive",
        not a.opposing.valid or a.opposing.health < a.opposing.max_health, true)
      expect("the locomotive trapped in the ring is wrecked", a.arrived ~= nil and not a.arrived.valid, true)
      expect("the collision leaves no pending transfer", call("rail_transfers"), 0)
      local sent = call("messages")
      expect("the force is told once about the crash", #sent == 1 and sent[1].force .. " " .. sent[1].key, "player bte-stargate-notice.train-blocked")
      for _, loco in ipairs(a.tbb.find_entities_filtered({type = "locomotive"})) do loco.destroy() end
    end},
    {10, function()
      expect("the receiving barrier returns after the track clears", a.tbb.count_entities_filtered({name = "bte-stargate-train-block"}), 1)
      expect("train barrier cleared once ready",
        a.tba.count_entities_filtered({name = "bte-stargate-train-block", position = {1, 3.5}}), 0)
      -- A wagon arriving first normally gets a tug to follow its schedule. The tug
      -- must not join it to an opposing train before the collision.
      local stop = assert(a.tbb.create_entity({name = "train-stop", position = {-1, 25}, direction = defines.direction.south, force = "player"}))
      a.front = assert(a.tba.create_entity({name = "cargo-wagon", position = {1, 16}, direction = defines.direction.north, force = "player"}))
      local loco = assert(a.tba.create_entity({name = "locomotive", position = {1, 23}, direction = defines.direction.north, force = "player"}))
      loco.insert({name = "nuclear-fuel", count = 1})
      local schedule = loco.train.get_schedule()
      schedule.add_record({station = call("station", a.tba_gate.unit_number).backer_name, wait_conditions = {}})
      schedule.add_record({station = stop.backer_name, wait_conditions = {{type = "time", ticks = 300}}})
      schedule.go_to_station(1)
      loco.train.manual_mode = false
    end},
    {1, function()
      a.opposing = assert(a.tbb.create_entity({name = "locomotive", position = {1, 25}, direction = defines.direction.north, force = "player"}))
      a.opposing.train.manual_mode = true
      a.opposing.train.speed = 1
    end, ready = function() return not a.front.valid end},
    {204, function()
      local wagon = a.tbb.find_entities_filtered({type = "cargo-wagon"})[1]
      expect("a pushed wagon emerges on time without coupling to the obstruction",
        wagon ~= nil and a.opposing.valid and wagon.train ~= a.opposing.train and math.abs(wagon.train.speed) > 0, true)
    end},
    {120, function()
      expect("a pushed train clears limbo after impact", call("rail_transfers"), 0)
      expect("no arrival tug is left at the collision", a.tbb.count_entities_filtered({name = "bte-stargate-tug"}), 0)
      game.delete_surface(a.tba)
      game.delete_surface(a.tbb)
    end},
    -- A disconnected sender cannot hold a full charge while the other end charges.
    {5, function()
      local sa, sb = lab("bte-audit-offgrid-a"), lab("bte-audit-offgrid-b")
      local ga, gb = gate(sa), gate(sb)
      call("pair", ga.unit_number, gb.unit_number)
      expect("off-grid sender at 0 MJ cannot activate", call("set_enabled", ga.unit_number, true), false)
      feed(ga)
      call("set_duplex", ga.unit_number, true)
      expect("two-way gate with off-grid partner at 0 MJ cannot activate", call("set_enabled", ga.unit_number, true), false)
      call("set_charge", gb.unit_number, capacity)
      expect("a full disconnected partner cannot wait for the sender to charge", call("set_enabled", ga.unit_number, true), false)
      call("set_enabled", ga.unit_number, false)
      call("set_charge", ga.unit_number, capacity)
      expect("two full gates can activate with a disconnected partner", call("set_enabled", ga.unit_number, true), true)
      call("set_enabled", ga.unit_number, false)
      call("set_duplex", ga.unit_number, false)
      call("set_charge", gb.unit_number, 0)
      expect("one-way gate with off-grid receiver can activate", call("set_enabled", ga.unit_number, true), true)
      call("set_enabled", ga.unit_number, false)
      game.delete_surface(sa)
      game.delete_surface(sb)
    end},
    {5, function()
      local sa, sb = lab("bte-audit-full-offgrid-a"), lab("bte-audit-full-offgrid-b")
      local ga, gb = gate(sa), gate(sb)
      call("pair", ga.unit_number, gb.unit_number)
      call("set_charge", ga.unit_number, capacity)
      expect("off-grid sender with full charge can activate", call("set_enabled", ga.unit_number, true), true)
      call("set_enabled", ga.unit_number, false)
      call("set_duplex", ga.unit_number, true)
      call("set_charge", ga.unit_number, 0)
      feed(ga)
      sb.create_entity({name = "substation", position = {-10, -6}, force = "player"})
      expect("two connected gates can start with one grid down", call("set_enabled", ga.unit_number, true), true)
      a.duplex_a, a.duplex_b = ga, gb
    end},
    {80, function()
      expect("the powered sender stays full while its partner waits for generation",
        call("charge", a.duplex_a.unit_number) > 0.99 and call("charge", a.duplex_b.unit_number) == 0, true)
      feed(a.duplex_b)
    end},
    {350, function()
      expect("both gates open when the other grid recovers",
        call("is_open", a.duplex_a.unit_number) and call("is_open", a.duplex_b.unit_number), true)
      game.delete_surface(a.duplex_a.surface)
      game.delete_surface(a.duplex_b.surface)
    end},
    -- Charging states: pending before the first charging tick, no-surplus on a dead grid,
    -- stalled when supply does not exceed leakage, and charging with net rate and ETA otherwise.
    {5, function()
      local sd1, sd2 = lab("bte-audit-dead-a"), lab("bte-audit-dead-b")
      local ss1, ss2 = lab("bte-audit-stalled-a"), lab("bte-audit-stalled-b")
      local sc1, sc2 = lab("bte-audit-charge-a"), lab("bte-audit-charge-b")
      local gd1, gd2 = gate(sd1), gate(sd2)
      local gs1, gs2 = gate(ss1), gate(ss2)
      local gc1, gc2 = gate(sc1), gate(sc2)
      sd1.create_entity({name = "substation", position = {-10, -6}, force = "player"})
      ss1.create_entity({name = "substation", position = {-10, -6}, force = "player"})
      local weak = ss1.create_entity({name = "bte-stargate-test-power", position = {-12, -6}, force = "player"})
      -- This suite uses a 300 MJ bank, leaking 750 kW at half charge.
      weak.power_production, weak.electric_buffer_size, weak.energy = 300e3 / 60, 300e3 / 60, 0
      call("set_charge", gs1.unit_number, capacity / 2)
      feed(gc1)
      call("pair", gd1.unit_number, gd2.unit_number)
      call("pair", gs1.unit_number, gs2.unit_number)
      call("pair", gc1.unit_number, gc2.unit_number)
      expect("dead-grid gate activates to wait for power", call("set_enabled", gd1.unit_number, true), true)
      expect("freshly activated gate starts pending before first power tick",
        call("charge_state", gd1.unit_number).state, "pending")
      expect("stalled-grid gate activates", call("set_enabled", gs1.unit_number, true), true)
      expect("charging gate activates", call("set_enabled", gc1.unit_number, true), true)
      a.cs_surfs = {sd1, sd2, ss1, ss2, sc1, sc2}
      a.gd1, a.gs1, a.gc1 = gd1, gs1, gc1
    end},
    {15, function()
      expect("dead-grid gate reports no-surplus", call("charge_state", a.gd1.unit_number).state, "no-surplus")
      local stalled = call("charge_state", a.gs1.unit_number)
      expect("underpowered gate below leak reports stalled", stalled.state, "stalled")
      expect("the stalled bank never started discharging", call("field", a.gs1.unit_number, "discharge_until"), nil)
      local leak = call("charge", a.gs1.unit_number) * capacity * 0.005
      expect("stalled state reports the full leak, including the unfunded part", math.abs(stalled.rate - leak) < 1, true)
      local charging = call("charge_state", a.gc1.unit_number)
      expect("powered gate reports charging", charging.state, "charging")
      expect("charging state reports positive net rate and ETA",
        charging.rate > 0 and charging.eta ~= nil and charging.eta > 0, true)
      call("set_charge", a.gs1.unit_number, 0)
    end},
    {15, function()
      local slow = call("charge_state", a.gs1.unit_number)
      expect("a weak supply can charge an empty bank", slow.state == "charging" and slow.rate > 0, true)
      expect("a supply below full-bank leakage gives no ETA", slow.eta, nil)
      for _, s in ipairs(a.cs_surfs) do game.delete_surface(s) end
    end},
    {5, function()
      storage.audit = nil
      strict("audit checks that failed (see AUDIT_FAIL)", failures, 0)
    end},
  }
end

return Audit
