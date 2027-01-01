-- Simultaneous crossings on independent pairs. Observe the real clones rather than the transfer's
-- bookkeeping, so a detached wagon, duplicate, early release, or second trip cannot pass silently.
---@class GateTestPicker : LuaGuiElement
---@field tags {ids:integer[]}

local Limbo = {}
local STOCK = {name = {"locomotive", "cargo-wagon"}}

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param layout fun(case:GateTrialSpec):GateTrial
function Limbo.start(layout)
  storage.before_trials = call("free_slots")
  storage.limbo_trials = {}
  for name, count in pairs({curve = 3, slow = 11, sender = 1, lost = 1, receiver = 3, deleted = 2,
      split = 4, gap = 4, timeout = 4, both = 3, reverse = 3, accepted = 2, refused = 2}) do
    local one_way = name == "slow" or name == "deleted" or name == "accepted" or name == "refused"
    local trial = layout({id = name, pairs = 1, trial = true, curve = name == "curve", one_way = one_way})
    local s = trial.a.surface
    trial.source, trial.destination = s, trial.b.surface
    trial.stock, trial.drivers, trial.entered, trial.arrived = {}, {}, {}, {}
    if name == "slow" then
      -- Behind the ring, where the carriages appear.
      trial.unit = trial.destination.create_entity({name = "character", position = {1, -1.5}, force = "player"})
    end
    for i = 1, count do
      local y = 15 + 7 * (i - 1)
      local car = s.create_entity({name = i == 1 and "locomotive" or "cargo-wagon", position = {one_way and 1 or 3, y},
        direction = defines.direction.north, force = "player"})
      trial.stock[i] = car
      ---@cast car -nil
      car.insert({name = i == 1 and "coal" or "iron-plate", count = 20})
      if name == "lost" or name == "deleted" or (name == "receiver" or name == "both" or name == "reverse") and i ~= 2 then
        local driver = s.create_entity({name = "character", position = {6, y}, force = "player"})
        car.set_driver(driver)
        trial.drivers[#trial.drivers + 1] = driver
      end
    end
    local train = trial.stock[1].train
    ---@cast train -nil
    local schedule = train.get_schedule()
    schedule.add_record({station = call("station", trial.a.unit_number).backer_name, wait_conditions = {}})
    schedule.add_record({station = trial.stop.backer_name, wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.go_to_station(1)
    train.manual_mode = false
    if name == "accepted" then
      trial.follower = assert(s.create_entity({name = "locomotive", position = {1, 36}, direction = defines.direction.north,
        force = "player"}))
      trial.follower.insert({name = "coal", count = 20})
      local behind = trial.follower.train
      ---@cast behind -nil
      behind.get_schedule().set_records(assert(schedule.get_records()))
      behind.manual_mode = false
    end
    storage.limbo_trials[name] = trial
  end
end

---@param trial GateTrial
local function observe_site(trial)
  local driver = trial.drivers[1]
  if not driver.valid or driver.surface.name == "bte-stargate-limbo" then return end
  local surface, point = driver.surface, driver.position
  local area = {{point.x - 22, point.y - 22}, {point.x + 22, point.y + 22}}
  local wrecks = surface.find_entities_filtered({name = {"locomotive-remnants", "cargo-wagon-remnants"}, area = area})
  trial.wrecks = 0
  trial.spread = false
  for _, wreck in pairs(wrecks) do
    local dx, dy = wreck.position.x - point.x, wreck.position.y - point.y
    local previous = false
    for _, old in ipairs(trial.old_wrecks) do
      if old == wreck then previous = true break end
    end
    if not previous then
      trial.wrecks = trial.wrecks + 1
      if dx * dx + dy * dy >= 9 then trial.spread = true end
    end
  end
  trial.flames = 0
  for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
    if object.type == "animation" and object.animation == "bte-stargate-wreck-flame" and object.surface == surface then
      trial.flames = trial.flames + 1
    end
  end
  trial.site = surface
end

-- Ends the connection between the acceptance of a train and its first carriage passing the ring, by
-- deactivation ("accepted") or power loss ("refused"), then watches the receiver until it closes.
---@param name string
---@param trial GateTrial
local function interrupt_accepted(name, trial)
  local a, b = trial.a.unit_number, trial.b.unit_number
  if not trial.triggered then
    if not call("in_rail_transfer", a) then return end
    trial.triggered = game.tick
    trial.uncrossed = trial.stock[1].valid and #call("parked", trial.source.name) == 0
    trial.veil = trial.destination.find_entity("bte-stargate-veil-top", {1, 3})
    if name == "accepted" then
      call("set_enabled", a, false)
    else
      trial.source.find_entities_filtered({name = "bte-stargate-test-power"})[1].destroy()
      trial.source.find_entities_filtered({name = "bte-stargate-capacitor"})[1].energy = 0
      call("take_charge", a)
    end
  end
  local receiving = call("state", b).receiving
  if call("in_rail_transfer", b) then
    trial.cleared = game.tick
    if receiving ~= "steady" then trial.lapsed = trial.lapsed or receiving or "closed" end
  elseif receiving == "closing" then
    trial.closing = trial.closing or game.tick
  end
end

function Limbo.tick()
  for name, trial in pairs(storage.limbo_trials) do
    local interrupted = name == "accepted" or name == "refused"
    if interrupted then interrupt_accepted(name, trial) end
    local next_in = trial.stock[#trial.entered + 1]
    if next_in and not next_in.valid then trial.entered[#trial.entered + 1] = game.tick end
    if not interrupted and not trial.triggered and #trial.entered > 0 then
      local parked = call("parked", trial.source.name)
      if name == "split" or name == "gap" or name == "timeout" then
        local front = trial.stock[2]
        if name == "timeout" then
          call("elapsed", trial.a.unit_number, 17999)
          trial.triggered = game.tick
        elseif front.valid and (name == "gap" or front.bounding_box.left_top.y < 2.5) then
          -- Fail the opposite end for a straddling carriage. Fail the sender in the gap.
          local gate = name == "gap" and trial.a or trial.b
          gate.surface.find_entities_filtered({name = "bte-stargate-test-power"})[1].destroy()
          gate.surface.find_entities_filtered({name = "bte-stargate-capacitor"})[1].energy = 0
          call("take_charge", gate.unit_number)
          trial.triggered = game.tick
        end
      elseif name == "slow" then
        if call("state", trial.b.unit_number).signals.I ~= #parked then trial.miscount = true end
        if not trial.opening then
          for _, object in pairs(rendering.get_all_objects("bte-stargate")) do
            if object.surface == trial.destination and object.type == "animation" and object.animation == "bte-stargate-kawoosh" then
              trial.opening = game.tick - trial.entered[1]
            end
          end
        end
        for _, car in pairs(parked) do
          if car.train.speed ~= 0 then trial.moved = true end
        end
        if trial.count and #parked > 0 and not trial.legacy_free then
          -- The queue now has a hole at its head, parked stock, and outstanding reservations.
          trial.legacy_free = call("free_slots")
          call("legacy_parking")
        elseif trial.legacy_free then
          trial.upgraded = trial.legacy_free == call("free_slots")
          call("rebuild")
          trial.rebuilt = trial.legacy_free == call("free_slots")
          trial.triggered = game.tick
        end
      elseif name == "curve" or name == "sender" then
        if name == "curve" then
          trial.two_way = call("is_open", trial.b.unit_number) and trial.destination.count_entities_filtered({name = "bte-stargate-receive-block"}) == 0
        else
          -- Deactivation must preserve the inbound veil, including after losing the sender.
          trial.veil = trial.destination.find_entity("bte-stargate-veil-top", {1, 3})
          call("set_enabled", trial.b.unit_number, false)
        end
        trial.stop.destroy()
        if name == "sender" then trial.a.die() end
        trial.triggered = game.tick
      elseif name == "lost" then
        parked[1].destroy({raise_destroy = true})
        trial.triggered = game.tick
      elseif #parked == #trial.stock then
        -- Independent emergency landings can choose the same chunk. Count only this collapse.
        trial.old_wrecks = {}
        for _, world in pairs(game.surfaces) do
          for _, wreck in pairs(world.find_entities_filtered({name = {"locomotive-remnants", "cargo-wagon-remnants"}})) do
            trial.old_wrecks[#trial.old_wrecks + 1] = wreck
          end
        end
        if name == "both" then trial.a.die() end
        if name == "deleted" then game.delete_surface(trial.destination) else trial.b.die() end
        if name == "receiver" then
          trial.burning = 0
          for _, fx in pairs(rendering.get_all_objects("bte-stargate")) do
            if fx.surface == trial.destination and fx.type == "animation" and fx.animation == "bte-stargate-wreck-flame" then
              trial.burning = trial.burning + 1
            end
          end
        end
        if name == "reverse" then trial.a.die() end
        if name ~= "deleted" then observe_site(trial) end
        trial.triggered = game.tick
      end
    end
    if name == "curve" or name == "slow" then
      for _, car in pairs(trial.destination.find_entities_filtered(STOCK)) do
        if not trial.arrived[car.unit_number] then
          if name == "slow" and (trial.destination.count_entities_filtered({name = {"bte-stargate-veil", "bte-stargate-veil-top"}}) ~= 2
              or call("is_open", trial.b.unit_number)) then trial.uncovered = true end
          trial.arrived[car.unit_number] = true
          trial.count = (trial.count or 0) + 1
          trial.max_wait = math.max(trial.max_wait or 0, game.tick - trial.entered[trial.count])
          trial.min_wait = math.min(trial.min_wait or math.huge, game.tick - trial.entered[trial.count])
          trial.max_y = math.max(trial.max_y or -math.huge, car.bounding_box.right_bottom.y)
        end
      end
    elseif name == "sender" and trial.triggered and trial.covered == nil and trial.destination.count_entities_filtered(STOCK) > 0 then
      trial.covered = trial.veil and trial.veil.valid and not call("is_open", trial.b.unit_number)
    elseif (name == "receiver" or name == "deleted") and trial.triggered and not trial.site then
      observe_site(trial)
    end
  end
end

---@param expect fun(label:string,actual:unknown,expected:unknown)
function Limbo.check(expect)
  local trials = storage.limbo_trials
  expect("an open gate burns across the wreckage", trials.receiver.burning >= 20, true)
  for _, name in pairs({"split", "gap", "timeout"}) do
    local trial = trials[name]
    expect(name .. ": connection closes at both ends", not call("is_open", trial.a.unit_number)
      and not call("is_open", trial.b.unit_number), true)
    expect(name .. ": the front in transit arrives only after a planned shutdown", trial.destination.count_entities_filtered(STOCK), name == "timeout" and 4 or 0)
    expect(name .. ": uncrossed rear", trial.source.count_entities_filtered(STOCK), name == "timeout" and 0 or name == "gap" and 3 or 2)
    if name ~= "timeout" then
      expect(name .. ": both ends report the power failure", call("state", trial.a.unit_number).last_shutdown.reason == "power"
        and call("state", trial.b.unit_number).last_shutdown.reason == "power", true)
      expect(name .. ": rear is stopped", trial.stock[4].train.speed, 0)
      expect(name .. ": lose only a straddling carriage", trial.stock[2].valid, name == "gap")
    end
  end
  for _, name in ipairs({"accepted", "refused"}) do
    local trial = trials[name]
    local crosses = name == "accepted"
    expect(name .. ": the connection ends before the first carriage crosses", trial.uncrossed, true)
    expect(name .. ": the receiver stays open for the accepted train", trial.lapsed, nil)
    expect(name .. ": carriages at the receiver", trial.destination.count_entities_filtered(STOCK), crosses and 2 or 0)
    expect(name .. ": stock left at the sender", trial.source.count_entities_filtered(STOCK), crosses and 1 or 2)
    local wait = (trial.closing or 0) - trial.cleared
    expect(name .. ": the receiver closes " .. (crosses and "3 s after the last carriage" or "at once") .. " (" .. wait .. ")",
      math.abs(wait - (crosses and 180 or 0)) <= 2, true)
    expect(name .. ": both gates are free again", call("state", trial.a.unit_number).locked or call("state", trial.b.unit_number).locked, false)
    expect(name .. ": no veil or barrier remains", trial.destination.count_entities_filtered({
      name = {"bte-stargate-veil", "bte-stargate-veil-top", "bte-stargate-receive-block"}}), 0)
  end
  expect("accepted: the train behind stays at the sender", trials.accepted.follower.valid
    and not call("in_rail_transfer", trials.accepted.a.unit_number), true)
  for _, name in ipairs({"curve", "slow"}) do
    local trial = trials[name]
    local loco = trial.destination.find_entities_filtered({name = "locomotive"})[1]
    expect(name .. ": all carriages stay coupled", loco and #loco.train.carriages, #trial.stock)
    expect(name .. ": every carriage emerges behind the veil (" .. tostring(trial.max_y) .. ")", trial.max_y <= 3.5, true)
    expect(name .. ": earliest release", trial.min_wait, 204)
    expect(name .. ": latest release, allowing one tick for rail rounding (" .. trial.max_wait .. ")", trial.max_wait <= 205, true)
  end
  expect("the train runs over whoever stands where it appears", trials.slow.unit.valid, false)
  expect("parked stock stands still", trials.slow.moved, nil)
  expect("a train into an open receiver starts no second burst", trials.slow.opening, nil)
  expect("I counts parked carriages, not reservations", trials.slow.miscount, nil)
  expect("every carriage emerges through a receiving veil", trials.slow.uncovered, nil)
  expect("the receiving veil stays after the train clears while the link holds", trials.slow.destination.count_entities_filtered({
    name = {"bte-stargate-veil", "bte-stargate-veil-top", "bte-stargate-receive-block"}}), 3)
  expect("already open gates keep two-way travel", trials.curve.two_way, true)
  expect("disengaging with a train inbound keeps the same veil", trials.sender.covered, true)
  expect("legacy reservations upgrade without losing capacity", trials.slow.upgraded, true)
  expect("a rebuild mid-transfer keeps the same capacity", trials.slow.rebuilt, true)
  local loco = trials.sender.destination.find_entities_filtered({name = "locomotive"})[1]
  expect("last locomotive clears the ring even after sender loss and no path", loco and loco.bounding_box.left_top.y >= 2.5, true)
  local lost = trials.lost.drivers[1]
  expect("a destroyed parking clone's driver stays at the receiver", lost.valid and lost.surface, trials.lost.destination)
  for _, name in ipairs({"receiver", "deleted", "both", "reverse"}) do
    local trial = trials[name]
    expect(name .. ": one wreck per carriage at the landing", trial.wrecks, #trial.stock)
    expect(name .. ": wreckage is scattered around the riders", trial.spread, true)
    expect(name .. ": burning wrecks", trial.flames and trial.flames >= #trial.stock, true)
    local first = trial.drivers[1]
    for _, driver in pairs(trial.drivers) do
      expect(name .. ": riders survive together on foot", driver.valid and driver.surface == trial.site and not driver.vehicle
        and driver.health == driver.max_health and math.abs(driver.position.x - first.position.x) < 8
        and math.abs(driver.position.y - first.position.y) < 8, true)
    end
  end
  expect("all transfers finished", call("rail_transfers"), 0)
  expect("all slots returned", call("free_slots"), storage.before_trials)
  expect("no rolling stock left in limbo", game.get_surface("bte-stargate-limbo").count_entities_filtered(STOCK), 0)
  for _, trial in pairs(trials) do
    for _, driver in pairs(trial.drivers) do if driver.valid then driver.destroy() end end
    game.delete_surface(trial.source)
    if trial.destination.valid then game.delete_surface(trial.destination) end
  end
  storage.limbo_trials, storage.before_trials = nil, nil
end

---@param root LuaGuiElement
---@param name string
---@return LuaGuiElement?
local function element(root, name)
  if root.name == name then return root end
  for _, child in pairs(root.children) do
    local found = element(child, name)
    if found then return found end
  end
end

-- Optional graphics run with a real player. Bare characters cannot reproduce the ghost controller
-- left by a skipped cross-surface cutscene, or the return from remote view during the wait.
-- The circuit section of an open gate window: two signals in a condition, the green row, and the signal or
-- constant dialog. `lone.gate` gets A = 7 and B = 5.
---@param player LuaPlayer
---@param lone table
---@param expect fun(label:string,actual:unknown,expected:unknown)
local function circuit_window(player, lone, expect)
  local id = lone.gate.unit_number
  local since = game.tick - lone.waiting
  ---@param name string
  ---@return SignalID
  local function letter(name) return {type = "virtual", name = "signal-" .. name} end
  if since == 6 then
    local p = lone.gate.position
    local input = assert(lone.gate.surface.create_entity({name = "constant-combinator", position = {p.x + 8, p.y + 8}, force = "player"}))
    local behavior = input.get_or_create_control_behavior()
    ---@cast behavior LuaConstantCombinatorControlBehavior
    local section = assert(behavior.get_section(1) or behavior.add_section())
    section.set_slot(1, {value = {type = "virtual", name = "signal-A", quality = "normal"}, min = 7})
    section.set_slot(2, {value = {type = "virtual", name = "signal-B", quality = "normal"}, min = 5})
    local red = defines.wire_connector_id.circuit_red
    lone.gate.get_wire_connector(red, true).connect_to(input.get_wire_connector(red, true))
    lone.input = input
    call("write_condition_values", id, letter("A"), 2, "6", "activate")
    call("write_condition_values", id, letter("A"), 1, "9", "deactivate")
    call("set_circuit", id, "address_on", true)
    return
  end
  local window = player.gui.screen.bte_stargate_window
  local second = element(window, "bte_stargate_deactivate_second")
  ---@param name string
  ---@param target LuaGuiElement?
  ---@param kind defines.events
  ---@param button defines.mouse_button_type?
  local function event(name, target, kind, button)
    call("gui_event", name, {name = kind, player_index = player.index, element = target, button = button})
  end
  ---@param key string
  ---@return string
  local function row(key) return element(window, "bte_stargate_" .. key .. "_row").style.name end
  if since == 40 then
    -- Without an exact height the panels collapse to nothing.
    expect("the panels have a height", element(window, "bte_stargate_body").style.minimal_height >= 240, true)
    local picker = assert(element(window, "bte_stargate_partner"))
    expect("a destination set by signal cannot be chosen by hand", picker.enabled, false)
    expect("and its tooltip says why", picker.tooltip[1], "bte-stargate-gui.partner-by-signal")
    expect("the cooldown is among the readings", element(window, "bte_stargate_signal_C") ~= nil, true)
    expect("A < 6 is false", row("activate"), "decider_combinator_condition_frame")
    expect("A > 9 is false", row("deactivate"), "decider_combinator_condition_frame")
    expect("the constant is in the slot", element(window, "bte_stargate_deactivate_second_count").caption, "9")
    event("on_click", second, defines.events.on_gui_click)
    local dialog = player.gui.screen.bte_stargate_picker
    ---@param parent LuaGuiElement
    ---@return LuaGuiElement?
    local function slot(parent)
      if parent.tags.circuit_picker == "signal" and parent.tags.name == "signal-B" then return parent end
      for _, child in pairs(parent.children) do
        local found = slot(child)
        if found then return found end
      end
    end
    event("on_click", slot(dialog), defines.events.on_gui_click)
    expect("the dialog closes after a choice", player.gui.screen.bte_stargate_picker, nil)
    expect("the gate window stays open", window.valid and player.opened == window, true)
    expect("the condition compares two signals", call("state", id).deactivate.second_signal.name, "signal-B")
    expect("A > B turns the row green", row("deactivate"), "decider_combinator_fulfilled_condition_frame")
    expect("and shows B", element(window, "bte_stargate_deactivate_second_count").caption, "5")
  elseif since == 41 then
    game.take_screenshot({player = player, surface = player.surface, position = player.position,
      resolution = player.display_resolution, show_gui = true, path = "stargate-gui/circuit.png"})
  elseif since == 60 then
    expect("the gate obeys the second signal", call("field", id, "stop"), true)
    event("on_click", second, defines.events.on_gui_click, defines.mouse_button_type.right)
    expect("a right click clears the second signal", call("state", id).deactivate.second_signal, nil)
    event("on_click", second, defines.events.on_gui_click)
    local field = element(player.gui.screen.bte_stargate_picker, "bte_stargate_picker_constant")
    ---@cast field -nil
    field.text = "99999999999"
    event("on_picker_event", field, defines.events.on_gui_confirmed)
    expect("a huge constant clamps to int32", call("state", id).deactivate.constant, 2147483647)
    -- The colors in the section headers.
    for _, side in ipairs({"input", "output"}) do
      local box = assert(element(window, "bte_stargate_" .. side .. "_red"))
      expect(side .. " starts on both colors", box.state and element(window, "bte_stargate_" .. side .. "_green").state, true)
      box.state = false
      event("on_checked", box, defines.events.on_gui_checked_state_changed)
      expect("unticking red saves the " .. side .. " colors", serpent.line(call("field", id, side .. "_networks")), "{green = true, red = false}")
    end
    expect("a condition without its color shows no value", row("activate"), "decider_combinator_condition_frame")
    call("set_circuit", id, "activate_on", false)
    call("set_circuit", id, "deactivate_on", false)
    lone.input.destroy()
  end
end

-- The window has only the parts whose research is done and allowed. Returns true once everything is
-- researched again and the full window is back.
---@param player LuaPlayer
---@param lone table
---@param expect fun(label:string,actual:unknown,expected:unknown)
---@return boolean
local function basic_window(player, lone, expect)
  local techs, id = player.force.technologies, lone.gate.unit_number
  ---@param label string
  ---@param direction boolean
  ---@param station boolean
  ---@param circuits boolean
  ---@param unwired boolean
  local function parts(label, direction, station, circuits, unwired)
    local window = assert(player.gui.screen.bte_stargate_window)
    expect(label .. ": direction", element(window, "bte_stargate_direction").visible, direction)
    expect(label .. ": direction label", element(window, "bte_stargate_direction_label").visible, direction)
    expect(label .. ": train station", element(window, "bte_stargate_station_section").visible, station)
    expect(label .. ": circuit network", element(window, "bte_stargate_right_frame").visible, circuits)
    expect(label .. ": circuit not connected", element(window, "bte_stargate_unwired") ~= nil, unwired)
  end
  ---@param name string
  local function shot(name)
    game.take_screenshot({player = player, surface = player.surface, position = player.position,
      resolution = player.display_resolution, show_gui = true, path = "stargate-gui/" .. name .. ".png"})
  end
  local step = (lone.step or 0) + 1
  lone.step = step
  if step == 1 then
    parts("everything researched, no wire", true, true, false, true)
    shot("unwired")
  elseif step == 2 then
    -- An open window follows research at once.
    for _, key in ipairs({"duplex", "rail-transit", "circuit-control"}) do techs["bte-stargate-" .. key].researched = false end
  elseif step == 4 then
    parts("nothing researched", false, false, false, false)
    shot("basic")
  elseif step == 6 then
    techs["bte-stargate-rail-transit"].researched = true
    expect("a one-way station is available", call("set_station", id, "single"), true)
  elseif step == 8 then
    call("open_window", player.index, id)
    parts("only trains researched", false, true, false, false)
    local layout = assert(element(player.gui.screen.bte_stargate_window, "bte_stargate_layout"))
    expect("the layout text does not mention two-way mode", layout.children[2].caption[1],
      "bte-stargate-gui.station-single-one-way-explanation")
  elseif step == 9 then
    shot("one-way-station")
    local p, red = lone.gate.position, defines.wire_connector_id.circuit_red
    lone.wire = assert(lone.gate.surface.create_entity({name = "constant-combinator", position = {p.x + 8, p.y + 10}, force = "player"}))
    lone.gate.get_wire_connector(red, true).connect_to(lone.wire.get_wire_connector(red, true))
  elseif step == 11 then
    call("set_station", id, nil)
    call("open_window", player.index, id)
    parts("a wire without research", false, true, false, false)
    for _, key in ipairs({"duplex", "circuit-control"}) do techs["bte-stargate-" .. key].researched = true end
    call("open_window", player.index, id)
    parts("researched and wired", true, true, true, false)
    lone.wire.destroy()
    -- Any control refreshes the window, which drops the panel with the wire.
    call("gui_event", "on_checked", {name = defines.events.on_gui_checked_state_changed, player_index = player.index,
      element = element(assert(player.gui.screen.bte_stargate_window), "bte_stargate_keep_charged")})
    parts("the wire removed", true, true, false, true)
  end
  return step == 11
end

-- A gate of another force is listed with its owner. Selecting it warns, but does not prevent activation.
---@param player LuaPlayer
---@param expect fun(label:string,actual:unknown,expected:unknown)
local function rival_gate(player, expect)
  local rival = game.create_force("bte-window-rival")
  ---@param force LuaForce
  ---@return LuaEntity
  local function build(force)
    local s = game.create_surface("bte-window-" .. force.name)
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({0, 0}, 1)
    s.force_generate_chunk_requests()
    s.create_entity({name = "substation", position = {11, -6}, force = force})
    local supply = s.create_entity({name = "bte-stargate-test-power", position = {14, -6}, force = force})
    supply.power_production, supply.electric_buffer_size, supply.energy = 1e9, 1e10, 1e10
    return assert(s.create_entity({name = "bte-stargate", position = {0, 0}, force = force, raise_built = true}))
  end
  local own, theirs = build(player.force --[[@as LuaForce]]), build(rival)
  call("open_window", player.index, own.unit_number)
  local window = player.gui.screen.bte_stargate_window
  local picker = assert(element(window, "bte_stargate_partner"))
  ---@cast picker GateTestPicker
  for i, id in ipairs(picker.tags.ids) do
    if id == theirs.unit_number then picker.selected_index = i end
  end
  local item = picker.get_item(picker.selected_index)
  expect("a gate of another force is listed with its owner", item[1] == "bte-stargate-gui.owned-gate" and item[3], rival.name)
  call("selection_changed", {element = picker, player_index = player.index})
  local note = assert(element(window, "bte_stargate_partner_notice"))
  expect("selecting a hostile gate warns", note.visible and note.caption[1], "bte-stargate-gui.hostile-gate")
  expect("and it can still be activated", element(window, "bte_stargate_activate").enabled, true)
  for _, pair in pairs({{rival, player.force}, {player.force, rival}}) do pair[1].set_cease_fire(pair[2], true) end
  call("open_window", player.index, own.unit_number)
  note = assert(element(player.gui.screen.bte_stargate_window, "bte_stargate_partner_notice"))
  expect("a gate under a cease-fire is not called hostile", note.visible and note.caption[1], "bte-stargate-gui.other-force-gate")
  player.opened = nil
  game.delete_surface(own.surface)
  game.delete_surface(theirs.surface)
end

---@param player LuaPlayer
---@param layout fun(case:GateTrialSpec):GateTrial
---@param expect fun(label:string,actual:unknown,expected:unknown)
function Limbo.player_tick(player, layout, expect)
  local test = storage.rider_test
  local lone = storage.no_power
  if lone and game.tick == lone.at then
    -- A character can open only an entity in reach.
    player.character.teleport({lone.gate.position.x, lone.gate.position.y + 9})
    player.opened = lone.gate
  elseif lone and not lone.basic and game.tick >= lone.at + 5 then
    lone.basic = basic_window(player, lone, expect)
  elseif lone and lone.basic and not lone.waiting then
    -- The window fills its status on its next refresh.
    local window = player.gui.screen.bte_stargate_window
    expect("a gate off the grid reports no power", window and element(window, "bte_stargate_status").caption[1],
      "bte-stargate-gui.status-no-power")
    player.opened = nil
    local id = lone.gate.unit_number
    call("pair", id, lone.partner.unit_number)
    call("set_charge", id, prototypes.mod_data["bte-stargate-power"].data.capacity)
    call("open_window", player.index, id)
    window = player.gui.screen.bte_stargate_window
    expect("a full off-grid sender reports ready when activation is available",
      element(window, "bte_stargate_activate").enabled and element(window, "bte_stargate_status").caption[1],
      "bte-stargate-gui.status-ready")
    player.opened = nil
    game.delete_surface(lone.partner.surface)
    -- Audit 1.1: a double-track gate waiting for its downgrade after double tracks were turned off.
    call("set_duplex", id, true)
    call("set_station", id, "right")
    call("set_setting", "allow-double-track", false)
    call("set_field", id, "railway", "right")
    player.opened = lone.gate
    lone.waiting = game.tick
  end
  if lone and lone.waiting and game.tick > lone.waiting + 5 then circuit_window(player, lone, expect) end
  if lone and lone.waiting and game.tick == lone.waiting + 5 then
    local window = player.gui.screen.bte_stargate_window
    local layout = window and element(window, "bte_stargate_station")
    expect("1.1: a double-track gate opens while double tracks are off", layout ~= nil, true)
    expect("1.1: and shows its layout", layout and layout.selected_index, 3)
  elseif lone and lone.waiting and game.tick == lone.waiting + 61 then
    player.opened = nil
    call("set_field", lone.gate.unit_number, "railway", "single")
    call("set_setting", "allow-double-track", true)
    lone.gate.destroy({raise_destroy = true})
    player.force.technologies["bte-stargate-multiple-gates"].researched = false
    storage.no_power = nil
  end
  if not test then
    if player.controller_type == defines.controllers.cutscene then player.exit_cutscene() end
    if not player.character then player.create_character() end
    for _, tech in ipairs({"experimental-gates", "duplex", "double-track", "rail-transit", "circuit-control"}) do
      player.force.technologies["bte-stargate-" .. tech].researched = true
    end
    -- The settings review opens for an admin when a change under Mod settings would alter gates.
    -- Headless runs have no player, so only this run builds the window.
    local before = settings.global["bte-stargate-allow-two-way"].value
    call("change_setting", "allow-two-way", not before)
    local review = player.gui.screen.bte_stargate_review_window
    expect("a held-back setting change opens the review", review ~= nil, true)
    local scroll = element(review, "bte_stargate_review_scroll")
    expect("only the settings scroll", scroll ~= nil and element(scroll, "bte_stargate_review_allow-two-way") ~= nil
      and element(scroll, "bte_stargate_review_status_icon") == nil, true)
    expect("the review offers Cancel beside Apply", element(review, "bte_stargate_review_cancel") ~= nil
      and element(review, "bte_stargate_review_apply") ~= nil, true)
    call("review_gui", player.index, "bte_stargate_review_cancel")
    expect("Cancel closes the review", player.gui.screen.bte_stargate_review_window, nil)
    expect("and keeps the applied value", settings.global["bte-stargate-allow-two-way"].value, before)
    -- Audit 2.1.3: a harmless change made while a held change waits shows in the open review.
    call("change_setting", "allow-two-way", not before)
    local deadly = settings.global["bte-stargate-deadly-kawoosh"].value
    call("change_setting", "deadly-kawoosh", not deadly)
    local box = element(player.gui.screen.bte_stargate_review_window, "bte_stargate_review_deadly-kawoosh")
    expect("2.1.3: the open review ticks a setting changed at once", box and box.state, not deadly)
    call("review_gui", player.index, "bte_stargate_review_cancel")
    call("set_setting", "deadly-kawoosh", deadly)
    call("show_review", player.index)
    expect("the review opens on request", player.gui.screen.bte_stargate_review_window ~= nil, true)
    call("review_gui", player.index, "bte_stargate_review_cancel")
    player.force.technologies["bte-stargate-multiple-gates"].researched = true
    -- Another player replaces an extra gate between preview and Apply. The count is unchanged.
    local site = game.create_surface("bte-review-replacement")
    site.generate_with_lab_tiles = true
    site.request_to_generate_chunks({0, 0}, 3)
    site.force_generate_chunk_requests()
    ---@param x number
    ---@return LuaEntity?
    local function build(x)
      return site.create_entity{name = "bte-stargate", position = {x, 0}, force = player.force, raise_built = true}
    end
    build(0)
    build(24)
    local old = assert(build(48))
    call("show_review", player.index)
    call("review_gui", player.index, "bte_stargate_review_allow-multiple-gates", false)
    old.destroy{raise_destroy = true}
    -- In another place: one built here in the same tick would count as the same gate.
    local replacement = assert(build(72))
    call("review_gui", player.index, "bte_stargate_review_apply")
    expect("a changed removal set requires review even with the same count", replacement.valid and
      player.gui.screen.bte_stargate_review_window ~= nil, true)
    call("review_gui", player.index, "bte_stargate_review_cancel")
    -- A lone gate with no pole in reach says so.
    -- The player can open only a gate on its own surface, beside the base save's own gate.
    local world = player.surface
    local spot = world.find_non_colliding_position("bte-stargate", {player.position.x + 9, player.position.y}, 40, 2)
    ---@cast spot -nil
    local lone = world.create_entity({name = "bte-stargate", position = spot, force = player.force, raise_built = true})
    expect("the lone gate is built", lone ~= nil, true)
    storage.no_power = {gate = lone, partner = replacement, at = game.tick + 5}
    test = {character = player.character, pairs = {}, round = 1, capacity = call("free_slots")}
    storage.rider_test = test
    for i = 1, 3 do test.pairs[i] = layout({id = "rider" .. i, trial = true, pairs = 1, one_way = i == 1, unpowered = i == 1}) end
    -- In front of a gate about to open, for the alert when the burst destroys it.
    test.loss = test.pairs[1].a.surface.create_entity({name = "wooden-chest", position = {-1.5, 10.5}, force = player.force})
  end
  if test.loss and not test.loss.valid then
    local alerts = player.get_alerts({type = defines.alert_type.entity_destroyed, surface = test.pairs[1].a.surface})
    expect("the burst's loss raises the red alert", alerts[test.pairs[1].a.surface.index] ~= nil, true)
    test.loss, test.alerted = nil, true
  end
  local pair, ch = test.pairs[test.round], assert(test.character)
  if test.round == 4 then
    -- The first receiver is unpowered and its previous veil has faded. Check the actual
    -- controller surfaces and the character separately, including a skipped shot on foot.
    pair = test.pairs[1]
    if not test.walk then
      ch.teleport({1, 3}, pair.a.surface)
      test.walk = true
    elseif not test.entry then
      if ch.surface.name == "bte-stargate-limbo" then test.entry = game.tick - 1 end
    else
      local age = game.tick - test.entry
      if age == 80 then expect("the camera stays at the sender for the first half", player.surface, pair.a.surface)
      elseif age == 90 then player.exit_cutscene()
      elseif age == 203 then expect("skip cannot release a traveller early", ch.surface.name, "bte-stargate-limbo")
      elseif age == 204 then expect("traveller emerges after 204 ticks", ch.surface, pair.b.surface)
      elseif age == 400 then
        expect("on foot in control after the jump", player.character, ch)
        call("set_enabled", pair.a.unit_number, false)
        player.opened = pair.b
      elseif age == 405 then
        local window = player.gui.screen.bte_stargate_window
        local picker = element(window, "bte_stargate_partner")
        ---@cast picker GateTestPicker
        local previous = picker.selected_index
        local target = test.pairs[2].a.unit_number
        for i, id in ipairs(picker.tags.ids) do
          if id == target then picker.selected_index = i end
        end
        expect("a gate reserved by a different pair is labelled busy", picker.get_item(picker.selected_index)[1],
          "bte-stargate-gui.busy-gate")
        call("selection_changed", {element = picker, player_index = player.index})
        local note = element(window, "bte_stargate_partner_notice")
        ---@cast note -nil
        expect("busy choice explains the other pairing", note.visible and note.caption[1], "bte-stargate-gui.busy-with")
        expect("a busy gate can be selected", picker.selected_index ~= previous, true)
        expect("and becomes the destination", call("state", pair.b.unit_number).partner, target)
        call("set_enabled", target, false)
        call("set_name", target, "000 renamed gate")
        element(window, "bte_stargate_status").destroy()
      elseif age == 445 then
        local window = player.gui.screen.bte_stargate_window
        expect("an incomplete gate window rebuilds", element(window, "bte_stargate_status") ~= nil, true)
        local picker = assert(element(window, "bte_stargate_partner"))
        expect("renaming a destination updates its position", picker.selected_index, 2)
        expect("and keeps it selected", picker.get_item(2), "000 renamed gate")
        expect("availability refresh clears the busy notice", element(window, "bte_stargate_partner_notice").visible, false)
        rival_gate(player, expect)
        call("open_window", player.index, pair.b.unit_number)
        window = player.gui.screen.bte_stargate_window
        -- Last, as it closes every two-way pair.
        expect("two-way travel offers a direction", element(window, "bte_stargate_direction").visible, true)
        call("set_setting", "allow-two-way", false)
        call("open_window", player.index, pair.a.unit_number)
        window = player.gui.screen.bte_stargate_window
        expect("turning two-way travel off hides the direction", element(window, "bte_stargate_direction").visible, false)
        expect("and keeps the train station", element(window, "bte_stargate_station_section").visible, true)
        call("set_setting", "allow-two-way", true)
        player.opened = nil
        test.round = 5
        expect("the alert check ran", test.alerted, true)
        log("STARGATE_RIDER_PASS: skip, remote return, emergency landing, and unpowered arrival")
      end
    end
    return
  end
  if not pair then return end
  local replay = Limbo.save_prefix and script.active_mods["zzz-bte-run-stop"]
  if replay and test.round > 1 then return end
  if not test.loco then
    if not call("is_open", pair.a.unit_number) then return end
    if ch.vehicle then ch.vehicle.set_driver(nil) end
    local source = pair.a.surface
    ch.teleport({5, 18}, source)
    local lane = test.round == 1 and 1 or 3
    local loco = source.create_entity({name = "locomotive", position = {lane, 18}, direction = defines.direction.north, force = player.force})
    for i = 1, 3 do
      source.create_entity({name = "cargo-wagon", position = {lane, 18 + 7 * i}, direction = defines.direction.north, force = player.force})
    end
    loco.insert({name = "nuclear-fuel", count = 2})
    loco.set_driver(ch)
    local schedule = loco.train.get_schedule()
    schedule.add_record({station = call("station", pair.a.unit_number).backer_name, wait_conditions = {}})
    schedule.add_record({station = pair.stop.backer_name, wait_conditions = {{type = "time", ticks = 6000}}})
    schedule.go_to_station(1)
    loco.train.manual_mode = false
    test.loco = loco
    if test.round == 2 then player.set_controller({type = defines.controllers.remote, surface = source, position = {1, 5}}) end
  elseif not test.loco.valid then
    test.entered = test.entered or game.tick
    local elapsed = game.tick - test.entered
    if Limbo.save_prefix and not replay and test.round == 1 and (elapsed == 6 or elapsed == 115 or elapsed == 214) then
      local parked = #call("parked", pair.a.surface.name)
      expect("snapshot covers entry, full parking, or partial arrival", parked, elapsed == 6 and 1 or elapsed == 115 and 4 or 3)
      test.snapshot = elapsed
      game.auto_save(Limbo.save_prefix .. elapsed)
    end
    if elapsed == 101 and test.round == 3 then
      expect("duplex camera stays at the sender before halfway", player.surface, pair.a.surface)
    elseif elapsed == 102 and test.round == 3 then
      expect("duplex camera cuts exactly halfway", player.surface, pair.b.surface)
    elseif elapsed == 15 then
      if test.round == 1 then
        player.exit_cutscene()
      elseif test.round == 2 then
        expect("entry while looking remotely leaves the camera alone", player.controller_type, defines.controllers.remote)
        player.teleport(ch.position, ch.surface)
        player.set_controller({type = defines.controllers.character, character = ch})
      end
    elseif elapsed == 20 or elapsed == 103 then
      expect("rider stays parked", ch.surface.name, "bte-stargate-limbo")
      expect("rider watches a gate", player.controller_type, defines.controllers.cutscene)
      expect("skip and remote return show the exit", player.surface, test.round == 3 and elapsed == 20 and pair.a.surface or pair.b.surface)
    elseif elapsed == 55 and test.round == 1 then
      -- Exercise both handlers with a real character. This does not disconnect the local player.
      call("rider_disconnect", {player_index = player.index, name = defines.events.on_pre_player_left_game})
      expect("logout ends the cutscene and reattaches the character", player.character, ch)
      expect("logout does not release the rider", ch.surface.name, "bte-stargate-limbo")
      call("rider_reconnect", {player_index = player.index, name = defines.events.on_player_joined_game})
      expect("rejoining resumes the arrival shot", player.controller_type == defines.controllers.cutscene and player.surface == pair.b.surface, true)
    elseif elapsed == 125 and test.round == 3 then
      pair.b.die()
    elseif elapsed == 207 and test.round == 1 then
      player.opened = pair.b
    elseif elapsed == 210 and test.round == 1 then
      local window = player.gui.screen.bte_stargate_window
      local header = assert(element(window, "bte_stargate_header"))
      expect("header camera shows the local gate", element(header, "bte_stargate_preview").surface_index, pair.b.surface.index)
      local preview = assert(element(header, "bte_stargate_preview"))
      local tiles = preview.style.minimal_width * player.display_scale / (32 * preview.zoom)
      expect("the preview shows only the building at any UI scale (" .. tiles .. " tiles)", tiles > 14 and tiles < 15, true)
      expect("header identifies the receiver by its circuit address", tonumber(element(window, "bte_stargate_name_id").caption[2]),
        call("state", pair.b.unit_number).id)
      expect("header distinguishes a steady receiving veil", element(header, "bte_stargate_activity").caption[1],
        "bte-stargate-gui.receive-steady")
      expect("the receiver reports its direction", window and element(window, "bte_stargate_status").caption[1],
        "bte-stargate-gui.status-receiving")
      expect("the receiver cannot engage for departure", element(window, "bte_stargate_activate").enabled, false)
      expect("the blast warning hides while Activate is disabled", element(window, "bte_stargate_hazard_box").visible, false)
      expect("a receiving station cannot change layout", element(window, "bte_stargate_station").enabled, false)
      local sender = call("state", pair.a.unit_number)
      expect("the header says what it receives from", element(header, "bte_stargate_route_label").caption[1],
        "bte-stargate-gui.receiving-from")
      expect("the header counts down to the shutdown", element(header, "bte_stargate_time").caption[1],
        "bte-stargate-gui.closes-in")
      expect("an earlier shutdown is hidden while connected", element(header, "bte_stargate_last_shutdown").visible, false)
      expect("route names the sender in cyan bold", element(header, "bte_stargate_route").caption,
        "[font=default-bold][color=#5ee0ff]" .. sender.name .. "[/color][/font]")
      player.opened = nil
    elseif elapsed == 312 then
      expect("rider has character control", player.controller_type, defines.controllers.character)
      expect("original character is restored", player.character, ch)
      expect("the camera follows the character out of limbo", player.surface == ch.surface and ch.surface.name ~= "bte-stargate-limbo", true)
      if test.round == 1 then
        expect("the receiving veil survives reload", pair.b.surface.count_entities_filtered({name = "bte-stargate-veil-top"}), 1)
        expect("the receiver still cannot send", call("is_open", pair.b.unit_number), false)
      end
      expect("rider is seated only after a normal arrival", ch.vehicle ~= nil, test.round ~= 3)
      if test.round ~= 3 then
        expect("the rider's whole train arrives at the partner", ch.vehicle and ch.vehicle.surface == pair.b.surface and ch.vehicle.train and #ch.vehicle.train.carriages, 4)
      end
      expect("all rider transfers finished", call("rail_transfers"), 0)
      expect("all rider slots returned", call("free_slots"), test.capacity)
      if replay then log("STARGATE_RIDER_REPLAY_PASS: " .. test.snapshot) end
      test.round, test.entered, test.loco = test.round + 1, nil, nil
    end
  end
end

return Limbo
