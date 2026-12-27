-- Checks the drive window with a real player, which only a graphics run has (BTE_GUI_TEST=1
-- run-runtime-tests.sh). Screenshots of each state go to script-output/warp-drive-gui/.
local WINDOW = "bte_warp_drive_window"

---@param message string
local function fail(message)
  error("WARP_TEST_FAIL [gui]: " .. message)
end

---@param name string
---@return SignalID
local function virtual(name)
  return {type = "virtual", name = "signal-" .. name}
end

script.on_init(function()
  local force = game.forces["player"]
  local platform = assert(force.create_space_platform({name = "Warp GUI test", planet = "nauvis",
    starter_pack = "space-platform-starter-pack"}))
  platform.apply_starter_pack()
  local surface = platform.surface
  local tiles = {}
  for x = -16, 16 do
    for y = -16, 16 do
      tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}}
    end
  end
  surface.set_tiles(tiles)
  local drive = assert(surface.create_entity({name = "bte-warp-drive-controller", position = {0, 10},
    force = force, raise_built = true}))
  local input = assert(surface.create_entity({name = "constant-combinator", position = {7, 8}, force = force}))
  local behavior = input.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  local section = assert(behavior.get_section(1) or behavior.add_section())
  section.set_slot(1, {value = {type = "virtual", name = "signal-A", quality = "normal"}, min = 1200})
  platform.space_connection = "solar-system-edge-shattered-planet"
  platform.distance = 0.4
  platform.paused = false
  storage.platform, storage.drive, storage.input, storage.ticks = platform, drive, input, 0
end)

---@param mode 'warp'|'detector'
---@param own_reading boolean
local function configure(mode, own_reading)
  script.raise_script_revive({entity = storage.drive, tags = {
    bte_warp_drive_mode = mode,
    bte_warp_drive_activate = {enabled = false, first_signal = virtual("A"), comparator = ">", constant = 80},
    bte_warp_drive_deactivate = {enabled = true, first_signal = virtual("A"), second_signal = virtual("B"), comparator = "<"},
    bte_warp_drive_detector_start = {enabled = true, first_signal = virtual(own_reading and "T" or "A"),
      comparator = ">", constant = 6000},
    bte_warp_drive_detector_stop = {enabled = false},
    bte_warp_drive_output_signals = {}
  }})
end

-- Every named element of the open window.
---@return table<string,LuaGuiElement>
local function view()
  local window = game.players[1].gui.screen[WINDOW]
  if not window then
    fail("the drive window is not open")
  end
  local elements = {}
  ---@param element LuaGuiElement
  local function index(element)
    if element.name ~= "" then
      elements[element.name] = element
    end
    for _, child in pairs(element.children) do
      index(child)
    end
  end
  index(window)
  return elements
end

-- Runs the drive's own handler, as after the player changed `element`.
---@param handler string
---@param element LuaGuiElement
local function changed(handler, element)
  remote.call("bte-warp-drive-runtime-test", "gui_event", handler, {name = defines.events[handler], player_index = 1, element = element})
end

-- Does something in the signal or constant dialog. `find` picks the element by its tags or name.
---@param event string
---@param find fun(element:LuaGuiElement):boolean
---@param edit fun(element:LuaGuiElement)?
local function in_dialog(event, find, edit)
  local dialog = game.players[1].gui.screen.bte_warp_drive_picker
  ---@param element LuaGuiElement
  ---@return LuaGuiElement?
  local function search(element)
    if find(element) then
      return element
    end
    for _, child in pairs(element.children) do
      local found = search(child)
      if found then
        return found
      end
    end
  end
  local element = dialog and search(dialog)
  if not element then
    fail("the dialog did not contain the element for " .. event)
  end
  ---@cast element -nil
  if edit then
    edit(element)
  end
  remote.call("bte-warp-drive-runtime-test", "gui_event", event == "on_gui_click" and event or "on_picker_event",
    {name = defines.events[event], player_index = 1, element = element})
end

---@param action string
---@param name string?
---@return fun(element:LuaGuiElement):boolean
local function tagged(action, name)
  return function(element)
    local tags = element.tags
    return tags.circuit_picker == action and (not name or tags.name == name or tags.group == name or tags.quality == name)
  end
end

---@param key string
---@return {second_signal:SignalID?,constant:integer?}
local function condition(key)
  return remote.call("bte-warp-drive-runtime-test", "record", storage.platform.index)[key]
end

---@param elements table<string,LuaGuiElement>
---@param expected table<string,string>
local function expect_counts(elements, expected)
  for name, caption in pairs(expected) do
    local count = elements["bte_warp_drive_" .. name]
    if not count or count.caption ~= caption then
      fail(name .. " showed " .. serpent.line(count and count.caption) .. " instead of " .. caption)
    end
  end
end

---@param name string
local function screenshot(name)
  local player = game.players[1]
  game.take_screenshot({player = player, surface = player.surface, position = player.position,
    resolution = player.display_resolution, show_gui = true, path = "warp-drive-gui/" .. name .. ".png"})
end

-- With bte-warp-drive-many-signals-test, on a small screen: everything the mod adds is listed, and the
-- dialog still fits.
local function check_many_signals()
  local player = game.players[1]
  local dialog = player.gui.screen.bte_warp_drive_picker
  local found = {}
  ---@param element LuaGuiElement
  local function index(element)
    if element.name ~= "" then
      found[element.name] = element
    end
    if element.tags.circuit_picker == "signal" then
      found[element.tags.name] = element
    end
    for _, child in pairs(element.children) do
      index(child)
    end
  end
  in_dialog("on_gui_click", tagged("group", "bte-test-group-2"))
  index(dialog)
  if not found["bte-test-item-2-1"] or not found["bte-test-fluid"] or not found["bte-test-signal"] or found["bte-test-hidden"] then
    fail("the dialog did not list exactly the visible signals of another mod")
  end
  if #found.bte_warp_drive_picker_tabs.children < 34 then
    fail("the dialog did not show a tab for every group of another mod")
  end
  local height = player.display_resolution.height / player.display_scale
  -- 230 is the measured height of the title, the quality bar, and the constant.
  local used = found.bte_warp_drive_picker_tabs_scroll.style.minimal_height + found.bte_warp_drive_picker_grid.style.minimal_height + 230
  if height > 850 then
    fail("the small-screen test needs at most 850 pixels of usable height, got " .. height)
  end
  if used > height then
    fail("the dialog needs " .. used .. " of " .. height .. " pixels")
  end
  screenshot("5-many-signals")
end

---@type table<integer,fun()>
local steps = {
  [5] = function()
    local player = game.players[1]
    log("WARP_GUI_HEIGHT: " .. player.display_resolution.height)
    if player.controller_type == defines.controllers.cutscene then
      player.exit_cutscene()
    end
    player.set_controller({type = defines.controllers.editor})
    player.teleport({0, 8}, storage.platform.surface)
    game.tick_paused = false
    configure("detector", true)
  end,
  [30] = function()
    game.players[1].opened = storage.drive
  end,
  [40] = function()
    -- Before Practical research: detector mode on the right side of the switch, tachyon density only.
    local elements = view()
    local mode = elements.bte_warp_drive_mode_switch
    if mode.left_label_caption[1] ~= "bte-warp-drive.mode-warp" or mode.switch_state ~= "right" or mode.enabled then
      fail("warp drive is not the first operating mode")
    end
    if elements.bte_warp_drive_signal_W_row.visible or elements.bte_warp_drive_signal_C_row.visible
        or not elements.bte_warp_drive_signal_T_row.visible then
      fail("the window did not show only the tachyon density before Practical research")
    end
    if not elements.bte_warp_drive_unwired or elements.bte_warp_drive_right_frame.visible
        or elements.bte_warp_drive_detector_start_row.style.name ~= "decider_combinator_condition_frame" then
      fail("a drive without a wire did not say so, or still had circuit conditions")
    end
    screenshot("1-research")
    local window = game.players[1].gui.screen.bte_warp_drive_window
    log("WARP_GUI_CENTERED: " .. serpent.line({window.location, window.auto_center}))
    -- As after dragging the window: the game no longer centers it.
    window.auto_center = false
    window.location = {x = 300, y = 100}
    storage.window_center = 300 + window.bte_warp_drive_header.style.minimal_width * game.players[1].display_scale / 2
  end,
  [41] = function()
    game.forces["player"].technologies["bte-practical-warp-drive"].researched = true
    for _, id in pairs({defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green}) do
      storage.drive.get_wire_connector(id, true).connect_to(storage.input.get_wire_connector(id, true), false)
    end
  end,
  [130] = function()
    screenshot("2-detector")
    local elements = view()
    if elements.bte_warp_drive_unwired or not elements.bte_warp_drive_right_frame.visible then
      fail("connecting a wire did not bring the circuit panel")
    end
    local player = game.players[1]
    local window = player.gui.screen.bte_warp_drive_window
    local center = window.location.x + window.bte_warp_drive_header.style.minimal_width * player.display_scale / 2
    log("WARP_GUI_PLACE: " .. serpent.line({window.location, window.auto_center, center, storage.window_center}))
    if math.abs(center - storage.window_center) > 2 or window.location.y > 100 then
      fail("the window did not stay where the player put it")
    end
    -- The drive publishes its density on both colors, and with both wires the condition counts it twice,
    -- as in the game's own buildings.
    expect_counts(elements, {count_T = "8.7k", detector_start_count = "17k", detector_stop_count = ""})
    if elements.bte_warp_drive_detector_start_row.style.name ~= "decider_combinator_fulfilled_condition_frame"
        or elements.bte_warp_drive_detector_stop_row.style.name ~= "decider_combinator_condition_frame" then
      fail("the row was not green exactly while its condition was true")
    end
    local mode = elements.bte_warp_drive_mode_switch
    if not mode.enabled then
      fail("Practical research did not unlock the operating mode")
    end
    mode.switch_state = "left"
    changed("on_gui_switch_state_changed", mode)
  end,
  [150] = function()
    local elements = view()
    if elements.bte_warp_drive_mode_switch.switch_state ~= "left" or not elements.bte_warp_drive_warp_panel.visible
        or not elements.bte_warp_drive_warp_circuit_panel.visible then
      fail("moving the switch to the left did not select warp drive")
    end
    local label = elements.bte_warp_drive_circuit_green
    local network = storage.drive.get_circuit_network(defines.wire_connector_id.circuit_green)
    if not label.visible or tostring(label.caption[2][2]) ~= tostring(network.network_id)
        or not string.find(tostring(label.tooltip[5]), "[virtual-signal=signal-A] 1.2k", 1, true) then
      fail("a wired drive did not show its networks and their signals")
    end
    -- Both colors bring 1,200 of A. The engage condition is off, so its count is blank.
    expect_counts(elements, {deactivate_count = "2.4k", deactivate_second_count = "0", activate_count = "",
      count_W = "0", count_C = "0", count_D = "2.4M", count_T = "8.7k"})
    expect_counts(elements, {activate_second_count = "80"})
    screenshot("3-warp")
  end,
  [151] = function()
    local elements = view()
    local use = elements.bte_warp_drive_activate_use
    use.state = true
    changed("on_gui_checked_state_changed", use)
    expect_counts(elements, {activate_count = "2.4k"})
    -- Clearing a picker leaves that reading out.
    local density = elements.bte_warp_drive_signal_T
    density.elem_value = nil
    changed("on_gui_elem_changed", density)
    if density.elem_value then
      fail("a cleared output returned to its default signal")
    end
    expect_counts(elements, {count_T = ""})
    -- One input color brings A once.
    local red = elements.bte_warp_drive_input_red
    red.state = false
    changed("on_gui_checked_state_changed", red)
    expect_counts(elements, {activate_count = "1.2k"})
    red.state = true
    changed("on_gui_checked_state_changed", red)
    expect_counts(elements, {activate_count = "2.4k"})
    local green = elements.bte_warp_drive_output_green
    green.state = false
    changed("on_gui_checked_state_changed", green)
  end,
  [152] = function()
    -- Without a wire on the only input color, a condition reads nothing, which is not 0.
    local elements = view()
    local red, id = elements.bte_warp_drive_input_red, defines.wire_connector_id.circuit_green
    local connector, input = storage.drive.get_wire_connector(id, true), storage.input.get_wire_connector(id, true)
    connector.disconnect_from(input)
    red.state = false
    changed("on_gui_checked_state_changed", red)
    expect_counts(elements, {activate_count = "", deactivate_count = "", deactivate_second_count = "", activate_second_count = "80"})
    connector.connect_to(input, false)
    red.state = true
    changed("on_gui_checked_state_changed", red)
  end,
  [170] = function()
    local elements = view()
    if storage.drive.get_signal(virtual("T"), defines.wire_connector_id.circuit_red) ~= 0
        or storage.drive.get_signal(virtual("D"), defines.wire_connector_id.circuit_red) == 0 then
      fail("clearing one output did not remove exactly that signal from the network")
    end
    if storage.drive.get_signal(virtual("D"), defines.wire_connector_id.circuit_green) ~= 0 then
      fail("the drive kept sending on an unticked color")
    end
    local read = elements.bte_warp_drive_read_use
    read.state = false
    changed("on_gui_checked_state_changed", read)
    if elements.bte_warp_drive_signal_D.enabled then
      fail("outputs stayed editable while reading was off")
    end
    expect_counts(elements, {count_D = ""})
  end,
  [190] = function()
    if storage.drive.get_signal(virtual("D"), defines.wire_connector_id.circuit_red) ~= 0 then
      fail("the drive kept publishing after reading was switched off")
    end
    screenshot("4-reading-off")
  end,
  [191] = function()
    game.forces["player"].unlock_quality("uncommon")
    game.forces["player"].unlock_quality("rare")
    changed("on_gui_click", view().bte_warp_drive_deactivate_second)
  end,
  [195] = function()
    -- The dialog is over the window, which stays open below it.
    view()
    screenshot("5-dialog")
    if script.active_mods["bte-warp-drive-many-signals-test"] then
      check_many_signals()
    end
  end,
  [196] = function()
    in_dialog("on_gui_click", tagged("toggle-search"))
  end,
  [215] = function()
    -- Names arrive translated: the prototype of this item is called electronic-circuit.
    in_dialog("on_gui_text_changed", tagged("search"), function(element) element.text = "Electronic Circ" end)
    screenshot("6-search")
  end,
  [220] = function()
    in_dialog("on_gui_click", tagged("quality", "rare"))
    in_dialog("on_gui_click", tagged("signal", "electronic-circuit"))
    local second = condition("deactivate").second_signal
    if not second or second.name ~= "electronic-circuit" or second.type ~= "item" or second.quality ~= "rare" or game.players[1].gui.screen.bte_warp_drive_picker then
      fail("clicking a signal in the dialog did not choose it")
    end
    if game.players[1].opened ~= game.players[1].gui.screen[WINDOW] then
      fail("the window was not the opened one again after the dialog closed")
    end
    changed("on_gui_click", view().bte_warp_drive_activate_second)
    in_dialog("on_gui_value_changed", tagged("slider"), function(element) element.slider_value = 12 end)
    in_dialog("on_gui_click", tagged("set-constant"))
    if condition("activate").constant ~= 20 or condition("activate").second_signal then
      fail("the slider and Set constant did not set 20")
    end
    -- A right click clears the slot.
    remote.call("bte-warp-drive-runtime-test", "gui_event", "on_gui_click", {name = defines.events.on_gui_click, player_index = 1,
      element = view().bte_warp_drive_deactivate_second, button = defines.mouse_button_type.right})
    if condition("deactivate").second_signal or condition("deactivate").constant ~= 0 then
      fail("a right click did not clear the second signal")
    end
    -- Escape closes only the dialog.
    changed("on_gui_click", view().bte_warp_drive_activate_second)
    game.players[1].opened = nil
  end,
  [225] = function()
    view()
    if game.players[1].gui.screen.bte_warp_drive_picker or condition("activate").constant ~= 20 then
      fail("closing the dialog did not leave the window and the condition as they were")
    end
    screenshot("7-chosen")
  end,
  [226] = function()
    view().bte_warp_drive_activate_second.destroy()
  end,
  [240] = function()
    if not view().bte_warp_drive_activate_second or condition("activate").constant ~= 20 then
      fail("an incomplete drive window did not rebuild with its saved condition")
    end
    log("WARP_GUI_PASS")
  end
}

script.on_event(defines.events.on_tick, function()
  storage.ticks = storage.ticks + 1
  -- Hold the platform still enough for fixed expected values.
  storage.platform.distance = 0.4
  local step = steps[storage.ticks]
  if step then
    step()
  end
end)
