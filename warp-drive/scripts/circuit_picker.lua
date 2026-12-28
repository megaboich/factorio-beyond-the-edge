-- The dialog that sets the right side of a condition to a signal or a constant with one button, like
-- the game's own "Select a signal" with "Or set a constant". Mods can open only the plain signal picker
-- (choose-elem-button), so this rebuilds the other one from the game's styles and texts.
-- stargate/scripts/circuit_picker.lua is the original and warp-drive/scripts/circuit_picker.lua a
-- verbatim copy: mods are packaged alone and cannot share files.
--
-- The window calls CircuitPicker.open, passes its GUI events to CircuitPicker.handle, and applies the
-- choice that returns. It must leave itself open while CircuitPicker.is_open, because the dialog takes
-- over player.opened.
local CircuitSignals = require("scripts.circuit_signals")

local CircuitPicker = {}

local COLUMNS, SLOT = 10, 40
local TAB_COLUMNS, TAB_HEIGHT = 6, 76
-- Six 75-pixel tabs, as wide as ten slots, a scrollbar, and the padding around them.
local WIDTH = 450
local SCROLLBAR = 12
-- Everything but the tabs and the slots: the title, the quality bar, the constant, and a margin.
local OTHER_HEIGHT = 250
local MIN_ROWS, MAX_ROWS = 4, 10

---@class CircuitPickerEntry
---@field id string
---@field type SignalIDType
---@field name string
---@field sprite string
---@field localised_name LocalisedString

---@class CircuitPickerGroup
---@field name string
---@field localised_name LocalisedString
---@field subgroups CircuitPickerEntry[][]

---@class CircuitPickerNames
---@field names table<string,string> Lower-case translated name by entry ID.
---@field pending table<integer,string> Entry ID by translation request.

-- `context` comes back unchanged from CircuitPicker.open. Exactly one of the others is set.
---@class CircuitPickerChoice
---@field context Tags
---@field signal SignalID?
---@field constant integer?

---@class CircuitPickerTags
---@field context Tags
---@field window string
---@field group string
---@field quality string
---@field current SignalID?

---@alias CircuitPickerEvent {name:defines.events,player_index:integer,element:LuaGuiElement?}

-- The slider's stops: 0 to 10, then every leading digit up to a billion.
local STOPS = {0}
for power = 0, 8 do
  for digit = 1, 9 do STOPS[#STOPS + 1] = digit * 10 ^ power end
end
STOPS[#STOPS + 1] = 1e9

---@param value number
---@return integer
local function stop_index(value)
  local index = 1
  for i = 1, #STOPS do
    if STOPS[i] <= value then index = i end
  end
  return index
end

---@param prototype LuaPrototypeBase
---@return boolean
local function listed(prototype)
  return not prototype.hidden and not prototype.parameter
end

-- What the dialog offers of each signal type. The wildcards (each, any, every) cannot be compared to.
-- An entity or recipe that looks like an item is left out, as the game does.
---@type {type:SignalIDType,sprite:string,prototypes:LuaCustomTable,listed:fun(prototype:LuaPrototypeBase):boolean}[]
local SOURCES = {
  {type = "item", sprite = "item/", prototypes = prototypes.item, listed = listed},
  {type = "fluid", sprite = "fluid/", prototypes = prototypes.fluid, listed = listed},
  {type = "virtual", sprite = "virtual-signal/", prototypes = prototypes.virtual_signal, listed = function(prototype)
    ---@cast prototype LuaVirtualSignalPrototype
    return listed(prototype) and not prototype.special
  end},
  {type = "recipe", sprite = "recipe/", prototypes = prototypes.recipe, listed = function(prototype)
    ---@cast prototype LuaRecipePrototype
    return listed(prototype) and not prototype.hide_from_signal_gui
  end},
  {type = "entity", sprite = "entity/", prototypes = prototypes.entity, listed = function(prototype)
    ---@cast prototype LuaEntityPrototype
    return listed(prototype) and not prototype.items_to_place_this
  end},
  {type = "space-location", sprite = "space-location/", prototypes = prototypes.space_location, listed = listed},
  {type = "asteroid-chunk", sprite = "asteroid-chunk/", prototypes = prototypes.asteroid_chunk, listed = function(prototype)
    ---@cast prototype LuaAsteroidChunkPrototype
    return listed(prototype) and not prototype.hide_from_signal_gui
  end},
  {type = "quality", sprite = "quality/", prototypes = prototypes.quality, listed = listed}
}

---@param a {order:string,name:string}
---@param b {order:string,name:string}
---@return boolean
local function by_order(a, b)
  if a.order ~= b.order then return a.order < b.order end
  return a.name < b.name
end

-- Every signal by group and subgroup, in the game's order. Built once from the prototypes, which do not
-- change while the script is loaded.
---@type CircuitPickerGroup[]?
local catalog

---@return CircuitPickerGroup[]
local function groups()
  if catalog then return catalog end
  local found = {}
  for rank, source in ipairs(SOURCES) do
    for name, prototype in pairs(source.prototypes) do
      if source.listed(prototype) then
        local group, subgroup = prototype.group, prototype.subgroup
        local g = found[group.name] or {name = group.name, order = group.order, localised_name = group.localised_name, subgroups = {}}
        found[group.name] = g
        local s = g.subgroups[subgroup.name] or {name = subgroup.name, order = subgroup.order}
        g.subgroups[subgroup.name] = s
        s[#s + 1] = {id = source.type .. "/" .. name, type = source.type, name = name, sprite = source.sprite .. name,
          localised_name = prototype.localised_name, order = rank .. prototype.order}
      end
    end
  end
  catalog = {}
  for _, g in pairs(found) do
    local subgroups = {}
    for _, s in pairs(g.subgroups) do
      table.sort(s, by_order)
      subgroups[#subgroups + 1] = s
    end
    table.sort(subgroups, by_order)
    g.subgroups = subgroups
    catalog[#catalog + 1] = g
  end
  table.sort(catalog, by_order)
  return catalog
end

---@param signal SignalID
---@return string?
local function group_of(signal)
  local id = (signal.type or "item") .. "/" .. signal.name
  for _, group in ipairs(groups()) do
    for _, subgroup in ipairs(group.subgroups) do
      for _, entry in ipairs(subgroup) do
        if entry.id == id then return group.name end
      end
    end
  end
end

---@param player LuaPlayer
---@param config CircuitGuiConfig
---@return LuaGuiElement?
local function dialog_of(player, config)
  return player.gui.screen[config.prefix .. "picker"]
end

---@param parent LuaGuiElement
---@param name string
---@return LuaGuiElement?
local function find(parent, name)
  if parent.name == name then return parent end
  for _, child in pairs(parent.children) do
    local result = find(child, name)
    if result then return result end
  end
end

---@param player LuaPlayer
---@param config CircuitGuiConfig
---@return boolean
function CircuitPicker.is_open(player, config)
  return dialog_of(player, config) ~= nil
end

-- Removes the dialog without a choice. The window calls this when it closes itself.
---@param player LuaPlayer
---@param config CircuitGuiConfig
function CircuitPicker.close(player, config)
  local dialog = dialog_of(player, config)
  if dialog then dialog.destroy() end
  if storage.circuit_picker then storage.circuit_picker[player.index] = nil end
end

-- Closes the dialog and gives the window back its place as the opened one.
---@param player LuaPlayer
---@param config CircuitGuiConfig
local function finish(player, config)
  local dialog = dialog_of(player, config)
  local window = dialog and player.gui.screen[dialog.tags.window]
  CircuitPicker.close(player, config)
  if window then player.opened = window end
end

---@param entry CircuitPickerEntry
---@param query string
---@param names CircuitPickerNames?
---@return boolean
local function matches(entry, query, names)
  local name = names and names.names[entry.id] or entry.name:gsub("%-", " ")
  return query == "" or name:find(query, 1, true) ~= nil
end

-- Fills the tabs and the slots of the chosen group. While searching, tabs without a match are disabled,
-- and the first one with a match replaces a chosen one without.
---@param player LuaPlayer
---@param config CircuitGuiConfig
---@param dialog LuaGuiElement
local function render(player, config, dialog)
  local tags = dialog.tags
  ---@cast tags CircuitPickerTags
  local search = find(dialog, config.prefix .. "picker_search")
  ---@cast search -nil
  local names = storage.circuit_picker and storage.circuit_picker[player.index]
  local query = search.visible and search.text:lower() or ""
  local shown, chosen, first = {}, nil, nil
  for _, group in ipairs(groups()) do
    local rows = {}
    for _, subgroup in ipairs(group.subgroups) do
      local row = {}
      for _, entry in ipairs(subgroup) do
        if matches(entry, query, names) then row[#row + 1] = entry end
      end
      if #row > 0 then rows[#rows + 1] = row end
    end
    if #rows > 0 then
      shown[group.name] = rows
      first = first or group.name
      if group.name == tags.group then chosen = group.name end
    end
  end
  chosen = chosen or first
  local tabs = find(dialog, config.prefix .. "picker_tabs")
  ---@cast tabs -nil
  for _, tab in pairs(tabs.children) do
    tab.enabled = shown[tab.tags.group] ~= nil
    tab.toggled = tab.tags.group == chosen
  end
  local grid = find(dialog, config.prefix .. "picker_grid")
  ---@cast grid -nil
  grid.clear()
  local current = tags.current
  local current_id = current and (current.type or "item") .. "/" .. current.name
  for _, row in ipairs(chosen and shown[chosen] or {}) do
    local slots = grid.add({type = "table", column_count = COLUMNS, style = "filter_slot_table"})
    for _, entry in ipairs(row) do
      slots.add({type = "sprite-button", sprite = entry.sprite, style = "slot_button", toggled = entry.id == current_id,
        elem_tooltip = {type = "signal", signal_type = entry.type, name = entry.name},
        tags = {circuit_picker = "signal", type = entry.type, name = entry.name}})
    end
  end
  local qualities = find(dialog, config.prefix .. "picker_qualities")
  for _, button in pairs(qualities and qualities.children or {}) do
    button.toggled = button.tags.quality == tags.quality
  end
end

-- Asks for the names of all signals in the player's language, once per dialog.
---@param player LuaPlayer
local function request_names(player)
  storage.circuit_picker = storage.circuit_picker or {}
  if storage.circuit_picker[player.index] then return end
  local ids, strings = {}, {}
  for _, group in ipairs(groups()) do
    for _, subgroup in ipairs(group.subgroups) do
      for _, entry in ipairs(subgroup) do
        ids[#ids + 1], strings[#strings + 1] = entry.id, entry.localised_name
      end
    end
  end
  local pending = {}
  for index, request in ipairs(player.request_translations(strings) or {}) do pending[request] = ids[index] end
  storage.circuit_picker[player.index] = {names = {}, pending = pending}
end

---@param player LuaPlayer
---@return LuaQualityPrototype[]
local function qualities_of(player)
  local list = {}
  for _, quality in pairs(prototypes.quality) do
    if not quality.hidden and player.force.is_quality_unlocked(quality) then list[#list + 1] = quality end
  end
  table.sort(list, function(a, b) return a.level < b.level end)
  return list
end

---@param dialog LuaGuiElement
---@param config CircuitGuiConfig
local function add_title(dialog, config)
  local title = dialog.add({type = "flow", direction = "horizontal"})
  title.drag_target = dialog
  title.add({type = "label", style = "frame_title", caption = {"gui.select-signal"}, ignored_by_interaction = true})
  local filler = title.add({type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true})
  filler.style.height = 24
  filler.style.horizontally_stretchable = true
  local search = title.add({type = "textfield", name = config.prefix .. "picker_search", style = "search_popup_textfield",
    visible = false, tags = {circuit_picker = "search"}})
  search.style.top_margin = -2
  title.add({type = "sprite-button", style = "frame_action_button", sprite = "utility/search", tooltip = {"gui.search"},
    tags = {circuit_picker = "toggle-search"}})
  title.add({type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"gui.close-instruction"}, tags = {circuit_picker = "close"}})
end

-- Fits the dialog to the screen. Mods can add any number of groups: the slots shrink first, and then the
-- tabs scroll. The half row of slots shows that there are more.
---@param player LuaPlayer
---@return integer width
---@return integer tabs_height
---@return integer slots_height
local function layout(player)
  local free = math.floor(player.display_resolution.height / player.display_scale) - OTHER_HEIGHT
  local wanted = math.ceil(#groups() / TAB_COLUMNS) * TAB_HEIGHT
  local least = MIN_ROWS * SLOT + SLOT / 2
  local tabs = math.max(TAB_HEIGHT, math.min(wanted, math.floor((free - least) / TAB_HEIGHT) * TAB_HEIGHT))
  local rows = math.max(MIN_ROWS, math.min(MAX_ROWS, math.floor((free - tabs - SLOT / 2) / SLOT)))
  return WIDTH + (tabs < wanted and SCROLLBAR or 0), tabs, math.floor(rows * SLOT + SLOT / 2)
end

---@param dialog LuaGuiElement
---@param config CircuitGuiConfig
---@param player LuaPlayer
---@param current SignalID?
local function add_signals(dialog, config, player, current)
  local width, tabs_height, slots_height = layout(player)
  local frame = dialog.add({type = "frame", style = "inside_shallow_frame", direction = "vertical"})
  frame.style.width = width
  local pane = frame.add({type = "scroll-pane", name = config.prefix .. "picker_tabs_scroll", style = "naked_scroll_pane",
    horizontal_scroll_policy = "never"})
  pane.style.height = tabs_height
  local tabs = pane.add({type = "table", name = config.prefix .. "picker_tabs", column_count = TAB_COLUMNS,
    style = "editor_mode_selection_table"})
  for _, group in ipairs(groups()) do
    tabs.add({type = "sprite-button", style = "filter_group_button_tab_slightly_larger", sprite = "item-group/" .. group.name,
      tooltip = group.localised_name, tags = {circuit_picker = "group", group = group.name}})
  end
  local grid = frame.add({type = "scroll-pane", name = config.prefix .. "picker_grid", style = "deep_slots_scroll_pane",
    vertical_scroll_policy = "always", horizontal_scroll_policy = "never"})
  grid.style.width = COLUMNS * SLOT + SCROLLBAR
  grid.style.margin = 12
  grid.style.height = slots_height
  local qualities = qualities_of(player)
  if #qualities < 2 then return end
  local footer = frame.add({type = "frame", style = "subfooter_frame", direction = "horizontal"})
  footer.style.horizontally_stretchable = true
  local row = footer.add({type = "flow", name = config.prefix .. "picker_qualities", direction = "horizontal"})
  row.style.horizontal_spacing = 0
  for _, quality in ipairs(qualities) do
    row.add({type = "sprite-button", style = "tool_button", sprite = "quality/" .. quality.name, tooltip = quality.localised_name,
      tags = {circuit_picker = "quality", quality = quality.name}})
  end
  footer.add({type = "empty-widget"}).style.horizontally_stretchable = true
  -- Applies a new quality to the signal already chosen. Clicking a signal needs no confirmation.
  footer.add({type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/check_mark_white",
    tooltip = {"gui.confirm"}, enabled = current ~= nil, tags = {circuit_picker = "confirm"}})
end

---@param dialog LuaGuiElement
---@param config CircuitGuiConfig
---@param constant integer
local function add_constant(dialog, config, constant)
  local frame = dialog.add({type = "frame", style = "inside_shallow_frame", direction = "vertical"})
  frame.style.horizontally_stretchable = true
  frame.style.top_margin = 8
  local header = frame.add({type = "frame", style = "subheader_frame"})
  header.style.horizontally_stretchable = true
  header.add({type = "label", style = "subheader_caption_label", caption = {"gui.or-set-a-constant"}})
  local row = frame.add({type = "flow", direction = "horizontal"})
  row.style.padding = 12
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 8
  local slider = row.add({type = "slider", name = config.prefix .. "picker_slider", minimum_value = 1, maximum_value = #STOPS,
    value = stop_index(constant), value_step = 1, tags = {circuit_picker = "slider"}})
  slider.style.horizontally_stretchable = true
  row.add({type = "textfield", name = config.prefix .. "picker_constant", style = "wide_slider_value_textfield", numeric = true,
    allow_negative = true, text = tostring(constant), tags = {circuit_picker = "constant"}})
  row.add({type = "button", style = "green_button", caption = {"gui.set-constant"}, tags = {circuit_picker = "set-constant"}})
end

-- Opens the dialog over `window`. `context` identifies what is being edited and returns with the choice.
---@param player LuaPlayer
---@param config CircuitGuiConfig
---@param window LuaGuiElement
---@param context Tags
---@param condition CircuitCondition
function CircuitPicker.open(player, config, window, context, condition)
  CircuitPicker.close(player, config)
  local current = condition.second_signal
  local dialog = player.gui.screen.add({type = "frame", name = config.prefix .. "picker", direction = "vertical"})
  local tags = {context = context, window = window.name, current = current, quality = current and current.quality or "normal",
    group = current and group_of(current) or "signals"}
  ---@cast tags Tags
  dialog.tags = tags
  add_title(dialog, config)
  add_signals(dialog, config, player, current)
  add_constant(dialog, config, condition.constant or 0)
  render(player, config, dialog)
  dialog.force_auto_center()
  player.opened = dialog
end

---@param signal SignalID
---@param quality string
---@return SignalID
local function with_quality(signal, quality)
  return {type = signal.type, name = signal.name, quality = quality ~= "normal" and quality or nil}
end

-- What the player did in the dialog, by the `circuit_picker` tag of the element and the event. Returns
-- a choice to finish with, or nil to stay open.
---@param player LuaPlayer
---@param config CircuitGuiConfig
---@param dialog LuaGuiElement
---@param event CircuitPickerEvent
---@return CircuitPickerChoice?
local function act(player, config, dialog, event)
  local element, tags = event.element, dialog.tags
  ---@cast element -nil
  ---@cast tags CircuitPickerTags
  local action, click = element.tags.circuit_picker, event.name == defines.events.on_gui_click
  local field = find(dialog, config.prefix .. "picker_constant")
  ---@cast field -nil
  if action == "slider" and event.name == defines.events.on_gui_value_changed then
    field.text = string.format("%d", STOPS[math.floor(element.slider_value + 0.5)])
  elseif action == "constant" and event.name == defines.events.on_gui_text_changed then
    find(dialog, config.prefix .. "picker_slider").slider_value = stop_index(CircuitSignals.parse_constant(field.text) or 0)
  elseif action == "constant" and event.name == defines.events.on_gui_confirmed or action == "set-constant" and click then
    return {context = tags.context, constant = CircuitSignals.parse_constant(field.text) or 0}
  elseif action == "search" and event.name == defines.events.on_gui_text_changed then
    render(player, config, dialog)
  elseif not click then
    return
  elseif action == "signal" then
    local signal = element.tags
    ---@cast signal SignalID
    return {context = tags.context, signal = with_quality(signal, tags.quality)}
  elseif action == "confirm" and tags.current then
    return {context = tags.context, signal = with_quality(tags.current, tags.quality)}
  elseif action == "group" or action == "quality" then
    tags[action] = element.tags[action]
    dialog.tags = tags
    render(player, config, dialog)
  elseif action == "toggle-search" then
    local search = find(dialog, config.prefix .. "picker_search")
    ---@cast search -nil
    search.visible = not search.visible
    element.toggled = search.visible
    search.text = ""
    if search.visible then
      request_names(player)
      search.focus()
    end
    render(player, config, dialog)
  end
end

-- Handles a GUI event (click, text, slider, confirm, or close). Returns whether it was the dialog's, and
-- the player's choice once there is one.
---@param event CircuitPickerEvent
---@param config CircuitGuiConfig
---@return boolean,CircuitPickerChoice?
function CircuitPicker.handle(event, config)
  local element = event.element
  local player = game.get_player(event.player_index)
  local dialog = player and dialog_of(player, config)
  if not (player and dialog and element and element.valid) then return false end
  if element == dialog then
    if event.name == defines.events.on_gui_closed then finish(player, config) end
    return true
  end
  if not element.tags.circuit_picker or element.get_mod() ~= script.mod_name then return false end
  if element.tags.circuit_picker == "close" and event.name == defines.events.on_gui_click then
    finish(player, config)
    return true
  end
  local choice = act(player, config, dialog, event)
  if choice then finish(player, config) end
  return true, choice
end

-- Collects the names request_names asked for, and searches again when the last one arrives.
---@param event EventData.on_string_translated
---@param config CircuitGuiConfig
function CircuitPicker.on_translated(event, config)
  local names = storage.circuit_picker and storage.circuit_picker[event.player_index]
  local id = names and names.pending[event.id]
  if not id then return end
  names.pending[event.id] = nil
  if event.translated then names.names[id] = event.result:lower() end
  if next(names.pending) then return end
  local player = game.get_player(event.player_index)
  local dialog = player and dialog_of(player, config)
  if player and dialog then render(player, config, dialog) end
end

return CircuitPicker
