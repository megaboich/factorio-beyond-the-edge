-- Observe real movement and a passive station across overlapping trips. A separate wired
-- pair checks destination changes, timers, and independent start and stop conditions.
local Receiving = {}

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param surface LuaSurface
---@param name string
---@return LuaRenderObject?
local function effect(surface, name)
  for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
    if object.surface == surface and object.type == "animation" and object.animation == "bte-stargate-" .. name then
      return object
    end
  end
end

---@param surface LuaSurface
---@param x number
---@param y number?
---@return LuaEntity
local function walker(surface, x, y)
  return assert(surface.create_entity({name = "character", position = {x, y}, force = "player"}))
end

---@param layout fun(case:GateTrialSpec):GateTrial
function Receiving.start(layout)
  local test = layout({id = "receive", trial = true, pairs = 1, one_way = true})
  storage.receiving_test = test
  test.legs = layout({id = "legs", trial = true, pairs = 1, one_way = true})
  call("set_keep_charged", test.legs.b.unit_number, true)
  local s = test.b.surface
  -- The burst is deadly only at this pair, so the crossing trials beside it keep their trains.
  call("harmless_kawoosh", {s.name, test.a.surface.name})
  test.cap = s.find_entities_filtered({name = "bte-stargate-capacitor"})[1]
  local pair = layout({id = "controls", trial = true, pairs = 1, one_way = true})
  call("set_enabled", pair.a.unit_number, false)
  call("pair", pair.a.unit_number, nil)
  local surface = pair.a.surface
  local third = surface.create_entity({name = "bte-stargate", position = {30, 0}, force = "player", raise_built = true})
  local comb = surface.create_entity({name = "constant-combinator", position = {-7, 5}, force = "player"})
  local red = defines.wire_connector_id.circuit_red
  ---@cast comb -nil
  ---@cast third -nil
  comb.get_wire_connector(red, true).connect_to(pair.a.get_wire_connector(red, true))
  local a, b = assert(pair.a.unit_number), assert(pair.b.unit_number)
  local behavior = comb.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  local section = assert(behavior.get_section(1))
  -- The destination comes from a chosen signal (Z), once its checkbox is ticked.
  section.set_slot(1, {value = {type = "virtual", name = "signal-Z", quality = "normal"}, min = call("state", b).id})
  call("set_circuit", a, "signal", "G", {type = "virtual", name = "signal-Z"})
  call("set_circuit", a, "address_on", true)
  -- Activity is read on a chosen signal too.
  call("set_circuit", a, "signal", "A", {type = "virtual", name = "signal-W"})
  call("write_condition_values", a, {type = "virtual", name = "signal-X"}, 1, "0", "activate")
  call("write_condition_values", a, {type = "virtual", name = "signal-Y"}, 1, "0", "deactivate")
  -- No burst is deadly here, so its arcs must be harmless too.
  test.unharmed = walker(surface, 3, 4.7)
  test.controls = {a = a, b = b, third = third.unit_number, section = section, wired = pair.a,
    comb = comb, start = game.tick, surface = surface, other = pair.b.surface}
end

---@class GateTestControls
---@field a integer
---@field b integer
---@field third integer
---@field section LuaLogisticSection
---@field wired LuaEntity
---@field comb LuaEntity
---@field start integer
---@field surface LuaSurface
---@field other LuaSurface
---@field finished boolean?
---@field reddened boolean?
---@field opened integer?

---@param c GateTestControls
---@param expect fun(label:string,actual:unknown,expected:unknown)
local function controls(c, expect)
  local t = game.tick - c.start
  ---@param index integer
  ---@param name string
  ---@param value integer?
  local function signal(index, name, value)
    c.section.set_slot(index, {value = {type = "virtual", name = "signal-" .. name, quality = "normal"}, min = value})
  end
  ---@param name string
  ---@return integer
  local function read(name)
    return c.wired.get_signal({type = "virtual", name = "signal-" .. name}, defines.wire_connector_id.circuit_red)
  end
  if t > 470 and t <= 500 then
    -- The held start charges the idle gate. Its bank received nothing while it leaked, which must not
    -- count as a power failure: dark lamps would light up in red instead of turning to it from cyan.
    local lamps = call("field", c.a, "lamps")
    if lamps.tint == "red" and not c.reddened then
      c.reddened = true
      expect("the lamps of an idle gate start to turn red from cyan (" .. lamps.shown[1] .. ")", lamps.shown[1] < 100, true)
    end
    if t == 500 then expect("a charging gate turns red", c.reddened, true) end
  end
  if t < 410 and not c.opened and call("is_open", c.a) then c.opened = t end
  if c.opened and t == c.opened + 6 then expect("A starts at 1", read("W"), 1) end
  if t == 12 then
    expect("G selects by ID", call("state", c.a).partner, c.b)
    expect("G alone leaves the gate idle", call("state", c.a).locked, false)
    expect("D reads 0 before activation", read("D"), 0)
    signal(2, "X", 1)
  elseif t == 27 then
    expect("activation locks the destination during charge", call("state", c.b).locked, true)
    expect("D shows the destination from activation", read("D"), call("state", c.b).id)
    expect("D reads 0 on a one-way receiver", call("state", c.b).signals.D, 0)
    expect("a third gate may select a busy gate", call("pair", c.third, c.b), true)
    expect("the busy gate keeps its own link", call("state", c.a).partner, c.b)
    expect("a third gate cannot activate towards a busy gate", call("set_enabled", c.third, true), false)
    call("pair", c.third, nil)
    signal(1, "Z", call("state", c.third).id)
    c.section.clear_slot(2)
  elseif t == 410 then
    expect("address held until shutdown", call("state", c.a).partner, c.b)
    expect("D keeps the destination while G asks for another", read("D"), call("state", c.b).id)
    expect("A counts the seconds since opening", math.abs(read("W") - (t - c.opened) / 60) <= 1 and read("W") > 1, true)
    expect("shared timer", call("state", c.b).signals.A, call("state", c.a).signals.A)
    expect("default operating limit", call("field", c.a, "link").limit, 300 * 60)
    expect("without a crossing, L counts from the opening", read("W") - read("L") <= 1 and read("L") > 0, true)
    expect("energy in MJ", read("E") > 0 and read("E") <= 300, true)
    signal(2, "X", 1)
    signal(3, "Y", 1)
  elseif t == 420 then
    expect("stop wins", read("W"), 0)
    expect("former partner remembers the circuit stop", call("state", c.b).last_shutdown.reason, "circuit")
    expect("inactive timer", read("L"), 0)
    expect("D reads 0 after closing", read("D"), 0)
    expect("live G applied after shutdown", call("state", c.a).partner, c.third)
    expect("short cooldown only at sender", call("state", c.a).cooldown > 0 and call("state", c.b).cooldown == 0, true)
    expect("C counts the cooldown in seconds", read("C") > 0 and math.abs(read("C") - call("state", c.a).cooldown / 60) <= 1, true)
    c.section.clear_slot(3)
    c.section.clear_slot(2)
    signal(1, "Z", 99999)
  elseif t == 430 then
    expect("an unknown ID clears the destination", call("state", c.a).partner, nil)
    signal(1, "Z", call("state", c.third).id)
  elseif t == 440 then
    expect("a valid ID selects again", call("state", c.a).partner, c.third)
    c.section.clear_slot(1)
  elseif t == 450 then
    expect("no signal clears the destination", call("state", c.a).partner, nil)
    signal(1, "Z", call("state", c.a).id)
    signal(2, "X", 1)
  elseif t == 470 then
    expect("a gate's own ID clears the destination", call("state", c.a).partner, nil)
    expect("a gate without a destination ignores the start signal", call("state", c.a).cooldown == 0 and call("state", c.a).enabled, false)
    signal(1, "Z", call("state", c.third).id)
  elseif t == 740 then
    expect("held X reactivates after cooldown", call("is_open", c.a), true)
    expect("C reads 0 while the gate is open", read("C"), 0)
    c.comb.destroy()
    call("elapsed", c.a, 5400)
    local before = effect(c.surface, "wreck-flame")
    call("set_enabled", c.a, false)
    expect("90 seconds gives nine seconds of cooldown", call("state", c.a).cooldown, 540)
    expect("the next manual stop replaces circuit history", call("state", c.a).last_shutdown.reason, "manual")
    expect("history uses active time only", call("state", c.a).last_shutdown.seconds, 90)
    expect("normal shutdown causes no fire", effect(c.surface, "wreck-flame"), before)
    expect("select two-way for the new pair", call("set_duplex", c.a, true), true)
    expect("duplex selection permits double track", call("set_station", c.a, "right"), true)
    expect("one way rejects double track", call("set_duplex", c.a, false), false)
    expect("remove test track", call("set_station", c.a, nil), true)
    expect("pair the two powered gates for duplex", call("pair", c.a, c.b), true)
    call("set_keep_charged", c.a, true)
  elseif t == 1280 then
    local techs = game.forces["player"].technologies
    for i = 1, 3 do techs["bte-stargate-operating-time-" .. i].researched = true end
    expect("activate after sender cooldown", call("set_enabled", c.a, true), true)
  elseif t == 1288 then
    expect("full bank waits for duplex partner", call("charge", c.a) > 0.99 and call("charge", c.b) < 0.99, true)
  elseif t == 1610 then
    for _, id in ipairs({c.a, c.b}) do
      local console = call("state", id).console
      expect("both two-way consoles are cyan", console ~= nil and console.r < 0.5 and console.g > 0.7 and console.b > 0.9, true)
    end
    expect("D shows the other gate at both ends of a two-way connection",
      call("state", c.a).signals.D == call("state", c.b).id and call("state", c.b).signals.D == call("state", c.a).id, true)
    expect("tier three operating time", call("field", c.a, "link").limit, 2280 * 60)
    call("elapsed", c.a, 136799)
  elseif t == 1611 then
    expect("38 minute cooldown cap at sender", call("state", c.a).cooldown, 3600)
    expect("38 minute cooldown cap at partner", call("state", c.b).cooldown, 3600)
    call("rebuild")
    expect("rebuild retains cooldown", call("state", c.b).cooldown, 3600)
    expect("rebuild retains the timeout reason", call("state", c.b).last_shutdown.reason, "timeout")
    for i = 3, 1, -1 do game.forces["player"].technologies["bte-stargate-operating-time-" .. i].researched = false end
  end
end

-- Spider legs can step over the whole block. Approach on autopilot from one side and command
-- a pentapod from the other. The receiver cannot start or stop the link itself.
---@param pair GateTrial
---@param t integer
---@param expect fun(label:string,actual:unknown,expected:unknown)
local function check_legs(pair, t, expect)
  local s, id = pair.b.surface, pair.b.unit_number
  if t == 2 then
    expect("the receiver opens with its sender", call("state", id).receiving ~= nil, true)
    expect("a receiving gate cannot activate", call("set_enabled", id, true), false)
    expect("a receiving gate cannot close the connection", call("set_enabled", id, false), false)
    expect("the connection survives the receiver's attempt", call("state", id).locked, true)
  elseif t == 75 then
    pair.spider = s.create_entity({name = "spidertron", position = {1, 14}, force = "player"})
    pair.spider.autopilot_destination = {1, -20}
    if script.active_mods["space-age"] then
      pair.unit = s.create_entity({name = "small-strafer-pentapod", position = {1, -10}, force = "player"})
      pair.unit.commandable.set_command({type = defines.command.go_to_location, destination = {1, 20}, radius = 1,
        distraction = defines.distraction.none})
    end
  elseif t == 230 then
    expect("the keep-charged test is still receiving", call("state", id).receiving, "steady")
    local flow = call("power_flow", id)
    expect("a receiving gate with keep charged keeps its buffer full", call("charge", id) > 0.99, true)
    expect("a receiving gate with keep charged draws no upkeep", flow.upkeep, 0)
    expect("a receiving gate with keep charged covers leakage", flow.leak > 0, true)
    expect("an approaching Spidertron cannot step over the receiving veil", pair.spider.position.y >= 4.5, true)
    pair.spider.destroy()
    if pair.unit then
      expect("a pentapod cannot pass from behind the receiving veil", pair.unit.position.y <= 2, true)
      pair.unit.destroy()
    end
    call("set_enabled", pair.a.unit_number, false)
  elseif t == 232 then
    expect("the receiver closes with its sender", effect(s, "veil-fade-front") ~= nil, true)
    expect("a closing receiving veil protects the station", call("set_station", id, nil), false)
  elseif t == 320 then
    expect("the receiver can change layout after the veil clears", call("set_station", id, nil), true)
    pair.spider = s.create_entity({name = "spidertron", position = {1, 14}, force = "player"})
    pair.spider.autopilot_destination = {1, -20}
  elseif t == 470 then
    expect("the Spidertron can cross once the receiving veil is gone", pair.spider.position.y < 2, true)
  end
end

-- The color of a gate's lamps now, on all three pictures, or nil while they are dark or frozen.
---@param surface LuaSurface
---@param expect fun(label:string,actual:unknown,expected:unknown)
---@return Color.struct?
local function lamp(surface, expect)
  local found
  for _, name in ipairs({"body", "top", "devices"}) do
    local picture = surface.find_entities_filtered({name = "bte-stargate-" .. name})[1]
    if picture.graphics_variation % 3 ~= 1 then return nil end
    local color = picture.color
    ---@cast color Color.struct
    if found and (color.r ~= found.r or color.g ~= found.g or color.b ~= found.b) then
      expect("the lamps of every picture share one color", name, "body")
    end
    found = found or color
  end
  return found
end

-- The lamps of the sending gate go from red over yellow to cyan, each change over a second.
---@param test GateTrial
---@param expect fun(label:string,actual:unknown,expected:unknown)
local function watch_lamps(test, expect)
  local color = lamp(test.a.surface, expect)
  local last, tint = test.lamp, color and call("field", test.a.unit_number, "lamps").tint
  test.lamp = color
  if not (color and last) then return end
  local step = math.max(math.abs(color.r - last.r), math.abs(color.g - last.g), math.abs(color.b - last.b))
  test.lamp_step = math.max(test.lamp_step or 0, step)
  if tint ~= test.tint then
    test.tint, test.tint_at = tint, game.tick
    test.tints = (test.tints or "") .. tint .. " "
  end
  local age = game.tick - test.tint_at
  if tint == "cyan" and test.tints:find("yellow") and (age == 30 or age == 66) then
    local between = color.r > 0.25 and color.r < 0.95
    expect("yellow lamps are still turning after half a second, and cyan soon after one, at tick " .. age, between, age == 30)
    if age == 66 then
      expect("the lamps went from red over yellow to cyan", test.tints:find("red yellow cyan", 1, true) ~= nil, true)
      expect("no lamp jumped in color (" .. test.lamp_step .. ")", test.lamp_step > 0 and test.lamp_step < 0.12, true)
    end
  end
end

-- Factorio raises its red alert for a loss unless the victim's own force did it. Headless runs have
-- no player to read alerts from, so check whom each kill is credited to; the rider test reads them.
---@param event EventData.on_entity_died
function Receiving.died(event)
  local test, entity = storage.receiving_test, event.entity
  local crash = storage.debt and storage.debt.crash
  if crash and entity.surface == storage.debt.cb_s then
    local side = event.force == entity.force and "silent" or "alerting"
    crash[side] = (crash[side] or 0) + 1
  end
  if not (test and test.own and entity.unit_number and test.own[entity.unit_number]) then return end
  if event.force ~= entity.force and event.cause and event.cause.name == "bte-stargate" then
    test.own[entity.unit_number] = nil
  end
end

-- The receiver forms its veil on the same tick as its sender, and the burst there catches whatever
-- stands in front of it. t counts from that tick.
---@param expect fun(label:string,actual:unknown,expected:unknown)
function Receiving.tick(expect)
  local test = storage.receiving_test
  controls(test.controls, expect)
  local id, s = test.b.unit_number, test.b.surface
  if not test.last then watch_lamps(test, expect) end
  if not test.inside then
    test.inside = walker(s, 1, 3)
    test.car = s.create_entity({name = "car", position = {-0.5, 7}, force = "player"})
    test.driver = walker(s, -3, 7)
    -- Creatures beside the sending gate's ring while it charges and discharges, in and out of the arcs' reach.
    test.shocked, test.distant = walker(test.a.surface, 1, 4.7), walker(test.a.surface, 1, 5.4)
    test.car.set_driver(test.driver)
    test.safe = walker(s, 2, -5)
    test.own = {[test.car.unit_number] = "car"}
    test.exposed = s.create_entity({name = "cargo-wagon", position = {1, 7}, direction = defines.direction.north, force = "player"})
    test.front = s.create_entity({name = "wooden-chest", position = {1.5, 11.5}, force = "player"})
    test.own[test.exposed.unit_number], test.own[test.front.unit_number] = "cargo-wagon", "wooden-chest"
    test.ghost = s.create_entity({name = "entity-ghost", inner_name = "wooden-chest", position = {-1.5, 10.5}, force = "player"})
    test.safe_ghost = s.create_entity({name = "entity-ghost", inner_name = "wooden-chest", position = {-2.5, 10.5}, force = "player"})
    test.aside = s.create_entity({name = "wooden-chest", position = {6.5, 10.5}, force = "player"})
  elseif not test.start then
    if not effect(s, "kawoosh") then
      expect("no burst before the sender's", effect(test.a.surface, "kawoosh"), nil)
      return
    end
    test.start = game.tick
    expect("arcs hurt a character beside the ring", test.shocked.valid and test.shocked.health < test.shocked.max_health, true)
    expect("arcs do not reach beyond 2 tiles", test.distant.health, test.distant.max_health)
    test.distant.destroy()
    expect("arcs are harmless without the deadly burst", test.unharmed.health, test.unharmed.max_health)
    test.unharmed.destroy()
    expect("both ends burst on the same tick", effect(test.a.surface, "kawoosh") ~= nil, true)
    test.burst = effect(s, "kawoosh")
    expect("the column has not struck at ignition", test.front.valid and test.car.valid and test.exposed.valid, true)
    expect("caught people are held until the column strikes", test.driver.valid and test.inside.valid
      and test.inside.character_running_speed_modifier == -1, true)
    local sender, receiver = call("state", test.a.unit_number), call("state", id)
    expect("the sending console is green", sender.console ~= nil and sender.console.g > 0.9 and sender.console.r < 0.5, true)
    expect("the receiving console is red", receiver.console ~= nil and receiver.console.r > 0.9 and receiver.console.g < 0.5, true)
  else
    local t = game.tick - test.start
    check_legs(test.legs, t, expect)
    if not test.closed and test.south then
      expect("the receiver cannot send", call("is_open", id), false)
      expect("the receiving station draws nothing without keep charged", test.cap.input_flow_limit == 0 and test.cap.power_usage == 0, true)
      test.south.walking_state = {walking = true, direction = defines.direction.north}
      test.north.walking_state = {walking = true, direction = defines.direction.south}
    end
    -- The sending gate has no barrier. Whatever enters its ring before it opens dies at once.
    if t == 10 or t == 120 then
      local a = test.a.surface
      test.entering = {a.create_entity({name = "small-biter", position = {2.5, 3}, force = "enemy"}), walker(a, -0.5, 3.5),
        a.create_entity({name = "car", position = {1, 2.5}, force = "player"})}
      test.beside = a.create_entity({name = "small-biter", position = {1, -1}, force = "enemy"})
      test.beside.disabled_by_script = true
    elseif t == 12 or t == 122 then
      for _, entity in pairs(test.entering) do
        expect("the forming ring kills what enters it at tick " .. t, entity.valid, false)
      end
      expect("the forming ring leaves no ghosts", test.a.surface.count_entities_filtered({type = "entity-ghost"}), 0)
      expect("the forming ring spares what stands behind it", test.beside.valid, true)
      test.beside.destroy()
    end
    if t == 63 then
      expect("nothing is destroyed before the column strikes", test.front.valid and test.car.valid, true)
    elseif t == 64 then
      expect("the burst reaches 4 tiles out of the front", test.front.valid, false)
      expect("a ghost beside the rounded front survives", test.safe_ghost.valid, true)
      test.safe_ghost.destroy()
      expect("the burst leaves no ghosts to rebuild in its path", test.ghost.valid
        or s.count_entities_filtered({type = "entity-ghost", area = {{-6, -4}, {8, 12}}}), 0)
      expect("a building beyond the side of the burst survives", test.aside.valid, true)
      test.aside.destroy()
      expect("burst destroys exposed vehicles", not test.car.valid, true)
      expect("caught people die when the column strikes", test.inside.valid or test.driver.valid, false)
      expect("every loss of the gate's own force raises an alert", serpent.line(test.own), "{}")
      expect("burst spares rear strip and rails", test.safe.valid and not test.exposed.valid and call("station", id).valid, true)
      test.south, test.north = walker(s, 3.5, 7), walker(s, -1.5, -1)
      local loco = s.create_entity({name = "locomotive", position = {1, 7.5}, direction = defines.direction.north, force = "player"})
      ---@cast loco -nil
      loco.insert({name = "coal", count = 10})
      local schedule = loco.train.get_schedule()
      schedule.add_record({station = call("station", id).backer_name, wait_conditions = {}})
      schedule.add_record({station = "bte-test-wait-across", wait_conditions = {}})
      schedule.go_to_station(1)
      loco.train.manual_mode = false
      test.reverse = loco
    elseif t == 124 then
      expect("the south approach stops at the edge of the portal", test.south.position.y >= 4.5 and test.south.position.y < 5, true)
      expect("the north approach stops at the edge of the portal", test.north.position.y <= 2 and test.north.position.y > 1.5, true)
      expect("a reserved train cannot leave a receiving gate", test.reverse.valid and test.reverse.train.manual_mode and test.reverse.train.speed == 0, true)
    elseif t == 193 then
      test.veil = s.find_entity("bte-stargate-veil-top", {1, 3})
      expect("the receiving burst gives way to the veil", test.veil ~= nil and not test.burst.valid, true)
      expect("the sender opens as the receiver settles", call("is_open", test.a.unit_number), true)
      test.first = walker(test.a.surface, 1, 3)
    end
    if test.first and not test.first_at and test.first.surface.name == "bte-stargate-limbo" then
      test.crossing = (test.crossing or 0) + 1
      if test.crossing == 10 then
        expect("the receiving console signals the arrival", call("state", id).console_incoming, true)
        expect("the sending console does not", call("state", test.a.unit_number).console_incoming, false)
      end
    end
    if test.first_at and game.tick - test.first_at == 10 then
      expect("the signal ends with the arrival", call("state", id).console_incoming, false)
      expect("the console keeps its color", call("state", id).console ~= nil, true)
    end
    if test.first and not test.first_at and test.first.surface == s then
      test.first_at = game.tick
      expect("the first arrival is clear of the barrier", test.first.position.y > 4.5, true)
      expect("an arrival at an open receiver starts no second burst", effect(s, "kawoosh"), nil)
    end
    if test.first_at and game.tick - test.first_at == 300 then
      expect("a linked receiver keeps its veil between arrivals", test.veil.valid and call("state", id).receiving, "steady")
      local flow = call("power_flow", id)
      expect("receiving without keep charged has no power cost", flow.charging + flow.upkeep + flow.leak, 0)
      expect("the passive receiver without keep charged never charged", call("charge", id), 0)
      test.last = walker(test.a.surface, 1, 3)
    end
    if test.last and not test.shut and test.last.surface.name == "bte-stargate-limbo" then
      test.shut = true
      call("set_enabled", test.a.unit_number, false)
      expect("traffic on the way holds the veil after shutdown", test.veil.valid and call("state", id).receiving, "steady")
    end
    if test.arrival or (test.last and test.last.surface == s) then
      test.arrival = test.arrival or game.tick
      local age = game.tick - test.arrival
      if age == 179 then
        expect("the veil lasts three seconds after the last arrival", test.veil.valid, true)
      elseif age == 181 then
        expect("both halves dissolve after three seconds", not test.veil.valid and effect(s, "veil-fade-front") ~= nil
          and effect(s, "veil-fade-back") ~= nil, true)
        expect("the console stays red while the veil fades", call("state", id).console ~= nil, true)
      elseif age == 239 then
        expect("the fading ring is still solid", test.south.position.y >= 4.5 and test.north.position.y <= 2, true)
        test.closed = true
      elseif age == 245 then
        expect("the shutdown removes the fade and barrier", not effect(s, "veil-fade-front") and
          s.count_entities_filtered({name = "bte-stargate-receive-block"}) == 0, true)
        expect("the console clears with the veil", call("state", id).console, nil)
        expect("a released receiver with keep charged stays charged", call("charge", test.legs.b.unit_number) > 0.99, true)
        expect("the held train still needs a powered gate", test.reverse.valid and test.reverse.train.speed == 0, true)
        test.reverse.destroy()
        expect("the receiver kept its own destination", call("state", id).partner, nil)
        call("pair", id, test.a.unit_number)
        call("set_enabled", id, true)
      elseif age == 565 then
        expect("normal activation works after shutdown", call("is_open", id), true)
        test.finished = true
      end
    end
  end
end

---@param expect fun(label:string,actual:unknown,expected:unknown)
function Receiving.check(expect)
  local test = storage.receiving_test
  game.delete_surface(test.controls.surface)
  game.delete_surface(test.controls.other)
  expect("the receiver finishes a full cycle", test.finished, true)
  game.delete_surface(test.a.surface)
  game.delete_surface(test.b.surface)
  game.delete_surface(test.legs.a.surface)
  game.delete_surface(test.legs.b.surface)
  storage.receiving_test = nil
end

return Receiving
