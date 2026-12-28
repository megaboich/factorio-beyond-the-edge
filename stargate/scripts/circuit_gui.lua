-- The circuit network controls of a building's window: the network IDs, the Input and Output
-- sections, conditions, and signal pickers that show the current value in their corner, as a roboport does.
-- stargate/scripts/circuit_gui.lua is the original and warp-drive/scripts/circuit_gui.lua a verbatim
-- copy: mods are packaged alone and cannot share files. Captions, tags, and event handling stay in the
-- window's own module.
local CircuitSignals = require("scripts.circuit_signals")

local CircuitGui = {}

---@param element LuaGuiElement
---@param view table<string,LuaGuiElement>
local function index_elements(element, view)
  if element.name ~= "" then view[element.name] = element end
  for _, child in pairs(element.children) do index_elements(child, view) end
end

-- Each mod has its own storage and one building window per player. Index a frame once.
-- If a child was removed, let the owner rebuild the window from the saved settings.
---@param frame LuaGuiElement
---@param version integer
---@param required string[]
---@return table<string,LuaGuiElement>?
function CircuitGui.view(frame, version, required)
  if frame.tags.layout_version ~= version then return nil end
  local views = storage.circuit_views or {}
  local index = frame.player_index
  local view = views[index]
  if not view or view[frame.name] ~= frame then
    view = {}
    index_elements(frame, view)
    views[index] = view
    storage.circuit_views = views
  end
  for _, name in ipairs(required) do
    local element = view[name]
    if not (element and element.valid) then return nil end
  end
  return view
end

---@param index integer
function CircuitGui.forget(index)
  if storage.circuit_views then storage.circuit_views[index] = nil end
end

-- Element names, all starting with the prefix:
--   body, left_frame, left_scroll, left, and the same for right     the two panels of the window
--   circuit_red, circuit_green                                      the heading
--   input_red, input_green, output_red, output_green                the colors of a section
--   <key>_use, _row, _signal, _count, _comparator                   a condition
--   <key>_second, _second_count                                     its second signal or constant
--   signal_<key>, count_<key>                                       a signal row
---@class CircuitGuiConfig
---@field prefix string Starts every element name. The mod defines the label style `<prefix>count_label`.

---@class CircuitWindowPlace
---@field location GuiLocation.struct
---@field width integer
---@field height integer

---@class CircuitConditionOptions
---@field caption LocalisedString
---@field tooltip LocalisedString?
---@field tags Tags?

---@class CircuitSignalRowOptions
---@field caption LocalisedString
---@field tooltip LocalisedString?
---@field tags Tags?

-- The width of the section, the same in every window.
CircuitGui.WIDTH = 246
-- The window below its header: the building's own controls on the left, the circuit network on the right.
-- The right panel fits the sections and a scrollbar.
CircuitGui.LEFT_WIDTH = 520
local SECTION_WIDTH = CircuitGui.WIDTH + 24
local PANEL_GAP, RIGHT_WIDTH = 8, SECTION_WIDTH + 16
CircuitGui.PAGE_WIDTH = CircuitGui.LEFT_WIDTH + PANEL_GAP + RIGHT_WIDTH
-- The whole window without the circuit network, about half of the right panel narrower. The left panel fills it.
CircuitGui.COMPACT_WIDTH = 680

local COLORS = {"red", "green"}
-- How many signals a network's tooltip lists.
local TOOLTIP_SIGNALS = 30

-- The decider combinator's own row and slots, plain and while the condition is true.
local ROW_STYLES = {[false] = "decider_combinator_condition_frame", [true] = "decider_combinator_fulfilled_condition_frame"}
local SLOT_STYLES = {[false] = "decider_combinator_signal_select_button", [true] = "decider_combinator_fulfilled_signal_select_button"}

-- A signal count as the game prints it on a slot: 1234, 12.3k, 4.5M.
---@param n number
---@return string
function CircuitGui.short_count(n)
  local size = math.abs(n)
  for _, unit in ipairs({{1e9, "G"}, {1e6, "M"}, {1e3, "k"}}) do
    if size >= unit[1] then
      local value = n / unit[1]
      return (math.abs(value) < 10 and string.format("%.1f", value) or tostring(math.floor(value))) .. unit[2]
    end
  end
  return tostring(n)
end

---@param parent LuaGuiElement
local function filler(parent)
  parent.add({type = "empty-widget"}).style.horizontally_stretchable = true
end

-- A signal picker with the signal's current value in its corner.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
---@param name string
---@param count_name string
---@param tags Tags?
---@param style string?
---@return LuaGuiElement
local function signal_button(parent, config, name, count_name, tags, style)
  local button = parent.add({type = "choose-elem-button", name = config.prefix .. name, elem_type = "signal", tags = tags,
    style = style})
  local corner = button.add({type = "flow", direction = "vertical", ignored_by_interaction = true})
  -- The button's own padding puts the flow's origin inside its frame; 34 keeps the count on it.
  corner.style.size = 34
  corner.style.horizontal_align = "right"
  corner.style.vertical_align = "bottom"
  corner.add({type = "label", name = config.prefix .. count_name, style = config.prefix .. "count_label",
    ignored_by_interaction = true})
  return button
end

-- One panel of the window, which scrolls by itself. Returns the flow for its content.
---@param body LuaGuiElement
---@param prefix string
---@param width integer
---@param framed boolean
---@return LuaGuiElement
local function panel(body, prefix, width, framed)
  local frame = body.add({type = framed and "frame" or "flow", name = prefix .. "_frame", direction = "vertical",
    style = framed and "inside_shallow_frame" or nil})
  frame.style.width = width
  frame.style.vertically_stretchable = true
  local scroll = frame.add({type = "scroll-pane", name = prefix .. "_scroll", direction = "vertical", style = "naked_scroll_pane"})
  scroll.style.horizontally_stretchable = true
  scroll.style.vertically_stretchable = true
  scroll.horizontal_scroll_policy = "never"
  return scroll.add({type = "flow", name = prefix, direction = "vertical"})
end

-- The two panels below the window's header. Returns the left one for the building's own controls, and
-- the right one for the circuit network, whose sections have their own frames. The window sets the height.
-- Unless `shown`, the right one is hidden, but it exists, so a window can fill it in either case.
---@param window LuaGuiElement
---@param config CircuitGuiConfig
---@param shown boolean
---@return LuaGuiElement,LuaGuiElement
function CircuitGui.panels(window, config, shown)
  local body = window.add({type = "flow", name = config.prefix .. "body", direction = "horizontal"})
  body.style.top_margin = 8
  body.style.horizontal_spacing = PANEL_GAP
  local left = panel(body, config.prefix .. "left", shown and CircuitGui.LEFT_WIDTH or CircuitGui.COMPACT_WIDTH, true)
  left.style.padding = 12
  local right = panel(body, config.prefix .. "right", RIGHT_WIDTH, false)
  right.style.vertical_spacing = 8
  right.style.width = SECTION_WIDTH
  body[config.prefix .. "right_frame"].visible = shown
  return left, right
end

-- The place and size of a window that is about to be rebuilt, for CircuitGui.place. nil while the game
-- still centers the window, which overrides its location.
---@param window LuaGuiElement?
---@param config CircuitGuiConfig
---@return CircuitWindowPlace?
function CircuitGui.placed(window, config)
  local header, body = window and window[config.prefix .. "header"], window and window[config.prefix .. "body"]
  local location = window and window.location
  if not (window and location and header and body) or window.auto_center then return nil end
  ---@cast location GuiLocation.struct
  return {location = location, width = header.style.minimal_width, height = body.style.minimal_height}
end

-- Centers a new window on the screen, or a rebuilt one where the old one was. Only the panels change
-- their size. `reserved` is the height of everything else, with a margin.
---@param player LuaPlayer
---@param window LuaGuiElement
---@param config CircuitGuiConfig
---@param old CircuitWindowPlace?
---@param reserved integer
function CircuitGui.place(player, window, config, old, reserved)
  if not old then
    window.force_auto_center()
    return
  end
  window.auto_center = false
  local width = window[config.prefix .. "header"].style.minimal_width
  local height = window[config.prefix .. "body"].style.minimal_height
  local scale, screen = player.display_scale, player.display_resolution
  local x = old.location.x + (old.width - width) * scale / 2
  local y = old.location.y + (old.height - height) * scale / 2
  window.location = {
    x = math.floor(math.max(0, math.min(x, screen.width - width * scale))),
    y = math.floor(math.max(0, math.min(y, screen.height - (height + reserved) * scale)))
  }
end

-- Says in the bottom right corner of the window's header that no wire is connected.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
---@param caption LocalisedString
---@param tooltip LocalisedString
function CircuitGui.unwired(parent, config, caption, tooltip)
  parent.add({type = "empty-widget"}).style.vertically_stretchable = true
  local row = parent.add({type = "flow", name = config.prefix .. "unwired", direction = "horizontal"})
  row.style.vertical_align = "center"
  filler(row)
  local light = row.add({type = "sprite", sprite = "utility/status_not_working", tooltip = tooltip})
  light.style.size = 14
  light.style.stretch_image_to_widget_size = true
  row.add({type = "label", caption = caption, tooltip = tooltip})
end

-- The title, and on the right the connected networks as a radar shows them.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
function CircuitGui.heading(parent, config)
  local title = parent.add({type = "flow", direction = "horizontal"})
  title.style.vertical_align = "center"
  title.style.width = SECTION_WIDTH
  title.style.right_padding = 8
  title.add({type = "label", style = "frame_title", caption = {"gui-control-behavior.circuit-connection"}})
  filler(title)
  for _, color in ipairs(COLORS) do title.add({type = "label", name = config.prefix .. "circuit_" .. color}) end
end

-- The Input or Output section, as in the circuit connection panel of the game's own buildings: a header
-- with a checkbox for each wire color, and the flow for the section's content, which is returned.
-- The checkboxes are tagged `networks = side` and `color`.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
---@param side "input"|"output"
---@return LuaGuiElement
function CircuitGui.section(parent, config, side)
  local frame = parent.add({type = "frame", direction = "vertical", style = "inside_shallow_frame"})
  frame.style.width = SECTION_WIDTH
  local header = frame.add({type = "frame", direction = "horizontal", style = "subheader_frame"})
  header.style.horizontally_stretchable = true
  header.add({type = "label", style = "subheader_caption_label", caption = {"gui-arithmetic." .. side}})
  filler(header)
  for _, color in ipairs(COLORS) do
    header.add({type = "checkbox", name = config.prefix .. side .. "_" .. color, state = true,
      caption = {"gui-network-selector." .. color .. "-label"}, tooltip = {"gui-network-selector." .. color .. "-connected"},
      tags = {networks = side, color = color}}).style.right_margin = 8
  end
  local content = frame.add({type = "flow", direction = "vertical"})
  content.style.padding = {8, 12}
  content.style.vertical_spacing = 4
  return content
end

-- A bold checkbox that switches the rows below it on.
---@param parent LuaGuiElement
---@param name string
---@param options CircuitSignalRowOptions|CircuitConditionOptions
---@return LuaGuiElement
function CircuitGui.switch(parent, name, options)
  local checkbox = parent.add({type = "checkbox", name = name, state = false, caption = options.caption,
    tooltip = options.tooltip, tags = options.tags})
  checkbox.style.font = "default-bold"
  return checkbox
end

-- A label aligned right beside a signal picker, as the roboport's statistics.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
---@param key string
---@param options CircuitSignalRowOptions
---@return LuaGuiElement
function CircuitGui.signal_row(parent, config, key, options)
  local row = parent.add({type = "flow", name = config.prefix .. "signal_" .. key .. "_row", direction = "horizontal"})
  row.style.vertical_align = "center"
  row.style.width = CircuitGui.WIDTH
  filler(row)
  row.add({type = "label", caption = options.caption, tooltip = options.tooltip})
  signal_button(row, config, "signal_" .. key, "count_" .. key, options.tags)
  return row
end

-- Assigning a style resets the element's own width.
---@param row LuaGuiElement
---@param lit boolean
local function style_row(row, lit)
  row.style = ROW_STYLES[lit]
  row.style.width = CircuitGui.WIDTH
end

-- A condition: its checkbox, then a row with a signal, a comparator, and a second signal or constant.
-- `options.tags` go on the editable elements, and the checkbox gets `use = key`. The second slot is
-- locked, so that a click opens scripts/circuit_picker.lua instead of the plain signal picker.
---@param parent LuaGuiElement
---@param config CircuitGuiConfig
---@param key string
---@param options CircuitConditionOptions
function CircuitGui.condition(parent, config, key, options)
  local prefix = config.prefix .. key .. "_"
  CircuitGui.switch(parent, prefix .. "use", {caption = options.caption, tooltip = options.tooltip, tags = {use = key}})
  local row = parent.add({type = "frame", name = prefix .. "row", direction = "horizontal"})
  style_row(row, false)
  signal_button(row, config, key .. "_signal", key .. "_count", options.tags, SLOT_STYLES[false]).tooltip = options.tooltip or ""
  row.add({type = "drop-down", name = prefix .. "comparator", items = CircuitSignals.COMPARATORS, selected_index = 1,
    tags = options.tags, style = "circuit_condition_comparator_dropdown"}).style.width = 62
  signal_button(row, config, key .. "_second", key .. "_second_count", options.tags, SLOT_STYLES[false]).locked = true
end

-- The signals on a network as rich text, one per line, for a tooltip. The game's own panel of
-- signals is not available to mods.
---@param network LuaCircuitNetwork
---@return string
local function contents(network)
  local lines, signals = {}, network.signals or {}
  for i = 1, math.min(#signals, TOOLTIP_SIGNALS) do
    local id, count = signals[i].signal, signals[i].count
    local kind = id.type or "item"
    local quality = id.quality and id.quality ~= "normal" and ",quality=" .. id.quality or ""
    lines[i] = "[" .. (kind == "virtual" and "virtual-signal" or kind) .. "=" .. id.name .. quality .. "] " .. CircuitGui.short_count(count)
  end
  if #signals > TOOLTIP_SIGNALS then lines[#lines + 1] = "…" end
  return table.concat(lines, "\n")
end

-- Shows the ID of the network on each connected wire, with its signals in the tooltip.
---@param view table<string,LuaGuiElement>
---@param config CircuitGuiConfig
---@param entity LuaEntity
---@param publisher CircuitPublisher?
function CircuitGui.show_wires(view, config, entity, publisher)
  for _, color in ipairs(COLORS) do
    local label, network = view[config.prefix .. "circuit_" .. color], CircuitSignals.network(entity, publisher, color)
    label.visible = network ~= nil
    if network then
      label.caption = {"", {"gui-control-behavior." .. color .. "-network-id", network.network_id}, " [img=info]"}
      label.tooltip = {"", "[font=default-bold]", {"description." .. color .. "-circuit-network"}, "[/font]\n", contents(network)}
    end
  end
end

-- Shows which colors a section uses.
---@param view table<string,LuaGuiElement>
---@param config CircuitGuiConfig
---@param side "input"|"output"
---@param selection CircuitNetworkSelection?
---@param enabled boolean?
function CircuitGui.show_networks(view, config, side, selection, enabled)
  local chosen = CircuitSignals.select(selection)
  for _, color in ipairs(COLORS) do
    CircuitGui.show_switch(view, config.prefix .. side .. "_" .. color, chosen[color], enabled)
  end
end

---@param view table<string,LuaGuiElement>
---@param name string
---@param on boolean
---@param enabled boolean?
function CircuitGui.show_switch(view, name, on, enabled)
  local checkbox = view[name]
  checkbox.enabled = enabled ~= false
  if checkbox.state ~= on then checkbox.state = on end
end

-- Syncs a signal picker and its corner value, which stays blank without a signal or a value.
---@param button LuaGuiElement
---@param count LuaGuiElement
---@param signal SignalID?
---@param value number?
local function show_picker(button, count, signal, value)
  if not CircuitSignals.same(button.elem_value, signal) then button.elem_value = signal end
  count.caption = signal and value and CircuitGui.short_count(value) or ""
end

---@param view table<string,LuaGuiElement>
---@param config CircuitGuiConfig
---@param key string
---@param signal SignalID?
---@param value number?
---@param enabled boolean
function CircuitGui.show_signal(view, config, key, signal, value, enabled)
  local button = view[config.prefix .. "signal_" .. key]
  button.enabled = enabled
  show_picker(button, view[config.prefix .. "count_" .. key], signal, value)
end

-- Shows the second slot: a signal with its value in the corner, or the constant in the middle.
---@param button LuaGuiElement
---@param count LuaGuiElement
---@param condition CircuitCondition
---@param value number?
local function show_second(button, count, condition, value)
  local signal, constant = condition.second_signal, condition.constant or 0
  show_picker(button, count, signal, value)
  local slot = count.parent
  ---@cast slot -nil
  slot.style.horizontal_align = signal and "right" or "center"
  slot.style.vertical_align = signal and "bottom" or "center"
  count.style.font = signal and "count-font" or "default-large-semibold"
  count.style.font_color = button.enabled and {1, 1, 1} or {0.5, 0.5, 0.5}
  if not signal then count.caption = CircuitGui.short_count(constant) end
  -- The slot rounds large constants.
  button.tooltip = not signal and math.abs(constant) >= 1000 and tostring(constant) or ""
end

-- Syncs a condition. `read` gives a signal's value on the wires, and `on` whether the condition is in
-- use. `enabled` is false while the player may not change it. The row is green while the condition is
-- in use and true. Without a wire on a selected input color, `read` gives nil and the counts stay blank.
---@param view table<string,LuaGuiElement>
---@param config CircuitGuiConfig
---@param key string
---@param condition CircuitCondition
---@param read fun(signal: SignalID): number?
---@param on boolean
---@param enabled boolean
function CircuitGui.show_condition(view, config, key, condition, read, on, enabled)
  local prefix = config.prefix .. key .. "_"
  CircuitGui.show_switch(view, prefix .. "use", on, enabled)
  local editable = enabled and on
  local first, second = condition.first_signal, condition.second_signal
  local row, picker, comparator, other = view[prefix .. "row"], view[prefix .. "signal"], view[prefix .. "comparator"], view[prefix .. "second"]
  picker.enabled, comparator.enabled, other.enabled = editable, editable, editable
  local left = on and first and read(first) or nil
  local right = on and second and read(second) or nil
  local lit = CircuitSignals.matches(condition, left, right)
  if row.style.name ~= ROW_STYLES[lit] then
    style_row(row, lit)
    picker.style, other.style = SLOT_STYLES[lit], SLOT_STYLES[lit]
  end
  show_picker(picker, view[prefix .. "count"], first, left)
  local index = CircuitSignals.COMPARATOR_INDEX[condition.comparator] or 1
  if comparator.selected_index ~= index then comparator.selected_index = index end
  show_second(other, view[prefix .. "second_count"], condition, right)
end

-- The names of the heading's labels and the color checkboxes, for a window's check of its own layout.
---@param config CircuitGuiConfig
---@return string[]
function CircuitGui.network_elements(config)
  local names = {}
  for _, side in ipairs({"circuit", "input", "output"}) do
    for _, color in ipairs(COLORS) do names[#names + 1] = config.prefix .. side .. "_" .. color end
  end
  return names
end

-- The names of a condition's elements, for a window's check of its own layout.
---@param config CircuitGuiConfig
---@param key string
---@return string[]
function CircuitGui.condition_elements(config, key)
  local parts = {"use", "row", "signal", "count", "comparator", "second", "second_count"}
  for i, part in ipairs(parts) do parts[i] = config.prefix .. key .. "_" .. part end
  return parts
end

return CircuitGui
