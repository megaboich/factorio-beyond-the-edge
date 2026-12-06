-- The gate's window, which replaces the assembling machine's own GUI: status, name, partner, the
-- on/off switch, station mode, and the circuit enable condition (the engine's own, edited through the
-- control behaviour). One window per player; storage.open_gui[player_index] is the gate it shows.
-- A gate's station is a hidden train stop that trains never stop at, so its train stop window is never
-- shown: opening the station (from the map or a train's schedule) opens this window instead.
local Gate = require("scripts.gate")
local Railway = require("scripts.railway")

local Gui = {}

local GATE = "bte-stargate"
local WINDOW = "bte_stargate_window"
local LAYOUT_VERSION = 2
local COMPARATORS = {">", "<", "=", "≥", "≤", "≠"}
local COMPARATOR_INDEX = {
  [">"] = 1,
  ["<"] = 2,
  ["="] = 3,
  ["≥"] = 4,
  [">="] = 4,
  ["≤"] = 5,
  ["<="] = 5,
  ["≠"] = 6,
  ["!="] = 6
}
local STATION = "bte-stargate-station"
-- The station-mode choices, in the drop-down's order; nil is off.
local MODES = {false, "single", "right", "left"}
-- The window's content width (the preview's), and the width of the fields beside their labels.
local WIDTH = 380
local FIELD_WIDTH = 260
local INT32_MIN = -2147483648
local INT32_MAX = 2147483647

local REQUIRED_ELEMENTS = {
  "bte_stargate_scroll", "bte_stargate_status_light", "bte_stargate_status",
  "bte_stargate_charge_label", "bte_stargate_charge",
  "bte_stargate_power_upkeep", "bte_stargate_power_charging", "bte_stargate_power_leak",
  "bte_stargate_enabled", "bte_stargate_keep_charged",
  "bte_stargate_circuit_label", "bte_stargate_condition",
  "bte_stargate_signal", "bte_stargate_comparator", "bte_stargate_constant",
  "bte_stargate_name", "bte_stargate_partner_label", "bte_stargate_partner",
  "bte_stargate_station_label", "bte_stargate_station"
}

-- The window. Saves from before it stopped attaching to the train stop window may still hold it there.
local function window_of(player)
  return player.gui.screen[WINDOW] or player.gui.relative[WINDOW]
end

function Gui.init_storage()
  storage.open_gui = storage.open_gui or {}
end

local function clamp_constant(text)
  local value = tonumber(text)
  if not value then
    return 0
  end
  return math.max(INT32_MIN, math.min(INT32_MAX, math.floor(value)))
end

local function status(record)
  if not record.enabled then
    return {"bte-stargate-gui.status-off"}, "utility/status_not_working"
  end
  if record.entity.frozen then
    return {"bte-stargate-gui.status-frozen"}, "utility/status_not_working"
  end
  if Gate.starting(record) then
    return {record.discharge_until and "bte-stargate-gui.status-discharging" or "bte-stargate-gui.status-forming"}, "utility/status_yellow"
  end
  if Gate.is_open(record) then
    if Gate.short_of_power(record) then
      return {"bte-stargate-gui.status-draining"}, "utility/status_yellow"
    end
    local partner = Gate.partner(record)
    if record.railway and not (partner and partner.railway) then
      return {partner and "bte-stargate-gui.status-open-no-trains" or "bte-stargate-gui.status-open-unpaired-station"},
        "utility/status_yellow"
    end
    return {partner and "bte-stargate-gui.status-open" or "bte-stargate-gui.status-open-random"}, "utility/status_working"
  end
  if record.open and not Gate.is_open(record) then
    return {"bte-stargate-gui.status-nowhere"}, "utility/status_not_working"
  end
  if not Gate.circuit_allows(record) then
    return {"bte-stargate-gui.status-circuit"}, "utility/status_not_working"
  end
  return {"bte-stargate-gui.status-charging"}, "utility/status_yellow"
end

local function find(element, name)
  if element.name == name then
    return element
  end
  for _, child in pairs(element.children) do
    local found = find(child, name)
    if found then
      return found
    end
  end
end

local function partner_signature(candidates, partner_id)
  local parts = {tostring(partner_id or 0)}
  for i = 1, #candidates do
    local other = candidates[i]
    parts[i + 1] = other.entity.unit_number .. "=" .. other.name
  end
  return table.concat(parts, "\n")
end

-- Fills the partner selector: "none" and every other gate of the force, by name.
local function fill_partners(dropdown, record, candidates, sig)
  candidates = candidates or Gate.candidates(record)
  sig = sig or partner_signature(candidates, record.partner)
  local items, ids, selected = {{"bte-stargate-gui.no-partner"}}, {0}, 1
  for i = 1, #candidates do
    local other = candidates[i]
    items[#items + 1] = other.name
    ids[#ids + 1] = other.entity.unit_number
    if other.entity.unit_number == record.partner then
      selected = #ids
    end
  end
  dropdown.items = items
  dropdown.selected_index = selected
  dropdown.tags = {ids = ids, sig = sig}
end

-- `value` watts as the game writes power: three significant figures and an SI prefix.
local PREFIXES = {"", "k", "M", "G", "T"}
local function watts(value)
  local index = 1
  while value >= 999.5 and index < #PREFIXES do
    value, index = value / 1000, index + 1
  end
  local digits = (value >= 99.95 or value < 0.005) and 0 or value >= 9.995 and 1 or 2
  return {"bte-stargate-gui.watts", string.format("%." .. digits .. "f", value), PREFIXES[index]}
end

local function index_elements(element, view)
  if element.name ~= "" then
    view[element.name] = element
  end
  for _, child in pairs(element.children) do
    index_elements(child, view)
  end
end

local function view_from_frame(window)
  if not window or window.tags.layout_version ~= LAYOUT_VERSION then
    return nil
  end
  local view = {}
  index_elements(window, view)
  for i = 1, #REQUIRED_ELEMENTS do
    if not view[REQUIRED_ELEMENTS[i]] then
      return nil
    end
  end
  return view
end

local function signals_equal(a, b)
  if (a == nil) ~= (b == nil) then
    return false
  end
  if not a then
    return true
  end
  return (a.type or "item") == (b.type or "item") and a.name == b.name and (a.quality or "normal") == (b.quality or "normal")
end

local function update_scroll_height(player, scroll)
  if scroll and scroll.valid then
    scroll.style.maximal_height = math.max(300, math.floor(player.display_resolution.height / player.display_scale - 96))
  end
end

local open

local function refresh(player, record)
  local window = window_of(player)
  if not window then
    return
  end
  local view = view_from_frame(window)
  if not view or window.tags.railway ~= (record.railway or false) then
    open(player, record)
    return
  end
  update_scroll_height(player, view.bte_stargate_scroll)
  -- Sync controls that may change externally (another player, copy-paste, or partner loss).
  local name = view.bte_stargate_name
  if name.text ~= record.name then
    name.text = record.name
  end
  if view.bte_stargate_enabled.state ~= (record.enabled == true) then
    view.bte_stargate_enabled.state = record.enabled == true
  end
  if view.bte_stargate_keep_charged.state ~= (record.keep_charged == true) then
    view.bte_stargate_keep_charged.state = record.keep_charged == true
  end
  -- Refill the partner drop-down only when the candidate list or pairing changed, so an open
  -- drop-down never closes under the player's cursor during steady refreshes.
  local candidates = Gate.candidates(record)
  local sig = partner_signature(candidates, record.partner)
  if view.bte_stargate_partner.tags.sig ~= sig then
    fill_partners(view.bte_stargate_partner, record, candidates, sig)
  end
  local behavior = record.entity.get_control_behavior()
  local condition = behavior and behavior.circuit_enable_disable and behavior.circuit_condition or {}
  if not signals_equal(view.bte_stargate_signal.elem_value, condition.first_signal) then
    view.bte_stargate_signal.elem_value = condition.first_signal
  end
  local comparator = COMPARATOR_INDEX[condition.comparator] or 1
  if view.bte_stargate_comparator.selected_index ~= comparator then
    view.bte_stargate_comparator.selected_index = comparator
  end
  local wanted_constant = condition.constant or 0
  if clamp_constant(view.bte_stargate_constant.text) ~= wanted_constant then
    view.bte_stargate_constant.text = tostring(wanted_constant)
  end
  local caption, sprite = status(record)
  view.bte_stargate_status.caption = caption
  view.bte_stargate_status_light.sprite = sprite
  local charge = Gate.charge(record)
  view.bte_stargate_charge.value = charge
  view.bte_stargate_charge_label.caption = {"bte-stargate-gui.charge", math.floor(charge * 100 + 0.5)}
  local flow = Gate.power_flow(record)
  for _, key in pairs({"upkeep", "charging", "leak"}) do
    view["bte_stargate_power_" .. key].caption = watts(flow[key])
  end
  local force = record.entity.force
  local can_pair = Gate.can_pair(force)
  local partner_tip = {"bte-stargate-gui." .. (can_pair and "partner-tooltip" or "partner-locked-tooltip")}
  view.bte_stargate_partner.enabled = can_pair or record.partner ~= nil
  view.bte_stargate_partner.tooltip = partner_tip
  view.bte_stargate_partner_label.tooltip = partner_tip
  local can_rail = Railway.can_enable(force)
  local station_tip = {"bte-stargate-gui." .. (can_rail and "station-tooltip" or "station-locked-tooltip")}
  view.bte_stargate_station.enabled = can_rail or record.railway ~= nil
  view.bte_stargate_station.tooltip = station_tip
  view.bte_stargate_station_label.tooltip = station_tip
  local wired = Gate.wired(record)
  view.bte_stargate_circuit_label.visible = wired
  view.bte_stargate_condition.visible = wired
end

local function close(player)
  for _, root in pairs({player.gui.screen, player.gui.relative}) do
    if root[WINDOW] then
      root[WINDOW].destroy()
    end
  end
  storage.open_gui[player.index] = nil
end

open = function(player, record)
  close(player)
  local entity = record.entity
  local window = player.gui.screen.add({type = "frame", name = WINDOW, direction = "vertical"})
  window.tags = {layout_version = LAYOUT_VERSION, railway = record.railway or false}
  local titlebar = window.add({type = "flow", direction = "horizontal"})
  titlebar.drag_target = window
  titlebar.add({type = "label", caption = {"entity-name.bte-stargate"}, style = "frame_title", ignored_by_interaction = true})
  local filler = titlebar.add({type = "empty-widget", style = "draggable_space_header",
    ignored_by_interaction = true})
  filler.style.height = 24
  filler.style.horizontally_stretchable = true
  titlebar.add({type = "sprite-button", name = "bte_stargate_close", style = "frame_action_button",
    sprite = "utility/close", tooltip = {"gui.close-instruction"}})

  local shallow = window.add({type = "frame", style = "inside_shallow_frame", direction = "vertical"})
  local scroll = shallow.add({type = "scroll-pane", name = "bte_stargate_scroll",
    direction = "vertical", style = "naked_scroll_pane"})
  scroll.horizontal_scroll_policy = "never"
  update_scroll_height(player, scroll)
  local inner = scroll.add({type = "flow", direction = "vertical"})
  inner.style.padding = 12

  local status_row = inner.add({type = "flow", direction = "horizontal"})
  status_row.style.vertical_align = "center"
  status_row.add({type = "sprite", name = "bte_stargate_status_light"})
  local status_label = status_row.add({type = "label", name = "bte_stargate_status"})
  -- Long statuses wrap rather than widen the window past the preview.
  status_label.style.single_line = false
  status_label.style.maximal_width = WIDTH - 24
  -- The charge as a label beside the bar: a progress bar's own caption does not fit inside it.
  local charge_row = inner.add({type = "flow", direction = "horizontal"})
  charge_row.style.vertical_align = "center"
  charge_row.style.top_margin = 4
  charge_row.add({type = "label", name = "bte_stargate_charge_label", tooltip = {"bte-stargate-gui.charge-tooltip"}})
  local bar = charge_row.add({type = "progressbar", name = "bte_stargate_charge", tooltip = {"bte-stargate-gui.charge-tooltip"}})
  bar.style.horizontally_stretchable = true
  -- What the gate takes from the network, by use (Gate.power_flow), filled in by refresh().
  local power = inner.add({type = "flow", direction = "vertical"})
  power.style.top_margin = 6
  power.style.bottom_margin = 6
  power.style.vertical_spacing = 2
  for _, key in pairs({"upkeep", "charging", "leak"}) do
    local tooltip = {"bte-stargate-gui.power-" .. key .. "-tooltip"}
    local row = power.add({type = "flow", direction = "horizontal"})
    row.add({type = "label", caption = {"bte-stargate-gui.power-" .. key}, tooltip = tooltip})
    row.add({type = "empty-widget"}).style.horizontally_stretchable = true
    row.add({type = "label", name = "bte_stargate_power_" .. key, tooltip = tooltip})
  end
  -- The window is as wide as the preview.
  local preview = inner.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  local camera = preview.add({type = "camera", position = {entity.position.x + 1, entity.position.y + 1},
    surface_index = entity.surface.index, zoom = 0.35})
  camera.style.width = WIDTH
  camera.style.minimal_height = 220

  -- One switch, as on a vanilla inserter: the circuit condition (bte_stargate_condition, in the
  -- grid below) shows only while a wire is connected (refresh()) and applies once it names a signal.
  local switches = inner.add({type = "flow", direction = "vertical"})
  switches.style.top_margin = 8
  switches.add({type = "checkbox", name = "bte_stargate_enabled", state = record.enabled,
    caption = {"bte-stargate-gui.enabled"}, tooltip = {"bte-stargate-gui.enabled-tooltip"}})
  switches.add({type = "checkbox", name = "bte_stargate_keep_charged", state = record.keep_charged == true,
    caption = {"bte-stargate-gui.keep-charged"}, tooltip = {"bte-stargate-gui.keep-charged-tooltip"}})

  local grid = inner.add({type = "table", column_count = 2})
  grid.style.vertical_spacing = 8
  grid.style.top_margin = 8
  -- get_control_behavior avoids creating an empty control behaviour on every gate whose window is
  -- opened, so unwired gates return nil immediately in Gate.circuit_allows.
  local behavior = entity.get_control_behavior()
  local condition = behavior and behavior.circuit_enable_disable and behavior.circuit_condition or {}
  grid.add({type = "label", name = "bte_stargate_circuit_label", caption = {"bte-stargate-gui.circuit"},
    tooltip = {"bte-stargate-gui.circuit-tooltip"}})
  local row = grid.add({type = "flow", name = "bte_stargate_condition", direction = "horizontal"})
  row.style.vertical_align = "center"
  row.add({type = "choose-elem-button", name = "bte_stargate_signal", elem_type = "signal",
    signal = condition.first_signal, tooltip = {"bte-stargate-gui.circuit-tooltip"}})
  local comparator = COMPARATOR_INDEX[condition.comparator] or 1
  local comparators = row.add({type = "drop-down", name = "bte_stargate_comparator", items = COMPARATORS,
    selected_index = comparator, style = "circuit_condition_comparator_dropdown"})
  comparators.style.width = 64
  local constant = row.add({type = "textfield", name = "bte_stargate_constant", text = tostring(condition.constant or 0),
    numeric = true, allow_negative = true})
  constant.style.width = 80
  grid.add({type = "label", caption = {"bte-stargate-gui.name"}})
  local name = grid.add({type = "textfield", name = "bte_stargate_name", text = record.name})
  name.style.width = FIELD_WIDTH
  grid.add({type = "label", name = "bte_stargate_partner_label", caption = {"bte-stargate-gui.partner"},
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  local partner = grid.add({type = "drop-down", name = "bte_stargate_partner",
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  partner.style.width = FIELD_WIDTH
  grid.add({type = "label", name = "bte_stargate_station_label", caption = {"bte-stargate-gui.station"},
    tooltip = {"bte-stargate-gui.station-tooltip"}})
  local mode = 1
  for index, value in ipairs(MODES) do
    if value == (record.railway or false) then
      mode = index
    end
  end
  local modes = grid.add({type = "drop-down", name = "bte_stargate_station", selected_index = mode,
    tooltip = {"bte-stargate-gui.station-tooltip"}, items = {
      {"bte-stargate-gui.station-off"}, {"bte-stargate-gui.station-single"},
      {"bte-stargate-gui.station-right"}, {"bte-stargate-gui.station-left"}
    }})
  modes.style.width = FIELD_WIDTH
  -- The chosen layout drawn from above, with which way trains run on each track. The window is
  -- rebuilt when the mode changes (open() / refresh()).
  if record.railway then
    local layout = inner.add({type = "flow", name = "bte_stargate_layout", direction = "horizontal"})
    layout.style.top_margin = 8
    layout.style.horizontal_spacing = 8
    layout.style.vertical_align = "center"
    local frame = layout.add({type = "frame", style = "deep_frame_in_shallow_frame"})
    frame.add({type = "sprite", sprite = "bte-stargate-station-" .. record.railway})
    local text = layout.add({type = "label", caption = {"bte-stargate-gui.station-" .. record.railway .. "-explanation"}})
    text.style.single_line = false
    text.style.maximal_width = WIDTH - 112 - 20
  end

  fill_partners(partner, record)
  storage.open_gui[player.index] = entity.unit_number
  window.force_auto_center()
  player.opened = window
  refresh(player, record)
end

local function shown(player_index)
  local id = storage.open_gui[player_index]
  return id and Gate.get(id)
end

-- Writes the circuit condition from a signal, comparator index, and constant text.
function Gui.write_condition_values(record, signal, comparator_index, constant_text)
  local behavior = record.entity.get_or_create_control_behavior()
  -- The condition applies once it names a signal; clearing the signal sets the gate free of the wire.
  behavior.circuit_enable_disable = signal ~= nil
  behavior.circuit_condition = {
    first_signal = signal,
    comparator = COMPARATORS[comparator_index] or "<",
    constant = clamp_constant(constant_text)
  }
  Gate.refresh(record)
end

-- Writes the circuit condition from the window's signal, comparator, and constant.
local function write_condition(window, record)
  Gui.write_condition_values(
    record,
    find(window, "bte_stargate_signal").elem_value,
    find(window, "bte_stargate_comparator").selected_index,
    find(window, "bte_stargate_constant").text
  )
end

local function owned(element)
  return element and element.valid and element.get_mod() == "bte-stargate"
end

function Gui.on_opened(event)
  local entity = event.entity
  if not (entity and entity.valid and (entity.name == GATE or entity.name == STATION)) then
    return
  end
  local player = game.get_player(event.player_index)
  -- Clear the native assembling-machine or train-stop GUI before checking cursor tools, so
  -- internal slots never flash while wires and planners keep working normally.
  player.opened = nil
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read then
    return
  end
  local record = entity.name == STATION and Railway.gate_of(entity) or Gate.get(entity.unit_number)
  if record then
    open(player, record)
  end
end

function Gui.on_closed(event)
  local player = game.get_player(event.player_index)
  if event.element and event.element.valid and event.element.name == WINDOW then
    close(player)
  elseif event.entity and event.entity.valid and event.entity.name == STATION and player.gui.relative[WINDOW] then
    close(player)
  end
end

function Gui.on_surface_changed(event)
  local player = game.get_player(event.player_index)
  if not (player and window_of(player)) then
    return
  end
  local record = shown(event.player_index)
  if not record or player.surface_index ~= record.entity.surface_index then
    close(player)
  end
end

function Gui.on_controller_changed(event)
  local player = game.get_player(event.player_index)
  if player and player.controller_type == defines.controllers.cutscene and window_of(player) then
    close(player)
  end
end

function Gui.on_display_changed(event)
  local player = game.get_player(event.player_index)
  local window = player and window_of(player)
  if window then
    update_scroll_height(player, find(window, "bte_stargate_scroll"))
    window.force_auto_center()
  end
end

function Gui.on_click(event)
  if owned(event.element) and event.element.name == "bte_stargate_close" then
    local player = game.get_player(event.player_index)
    close(player)
    player.opened = nil
  end
end

function Gui.on_text_changed(event)
  local element = event.element
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  if element.name == "bte_stargate_name" then
    Gate.set_name(record, element.text)
  elseif element.name == "bte_stargate_constant" then
    write_condition(window_of(game.get_player(event.player_index)), record)
  end
end

function Gui.on_confirmed(event)
  local element = event.element
  local record = owned(element) and shown(event.player_index)
  if record and element.name == "bte_stargate_constant" then
    local clamped = clamp_constant(element.text)
    element.text = tostring(clamped)
    write_condition(window_of(game.get_player(event.player_index)), record)
  end
end

function Gui.on_selection_changed(event)
  local element = event.element
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  local player = game.get_player(event.player_index)
  if element.name == "bte_stargate_partner" then
    local id = element.tags.ids[element.selected_index]
    local ok, reason = Gate.pair(record, id ~= 0 and Gate.get(id) or nil)
    if not ok and reason then
      player.create_local_flying_text({text = reason, create_at_cursor = true})
      player.play_sound({path = "utility/cannot_build"})
    end
    fill_partners(element, record)
    refresh(player, record)
  elseif element.name == "bte_stargate_station" then
    local ok, reason = Railway.set_mode(record, MODES[element.selected_index] or nil)
    if ok then
      open(player, record)
    else
      player.create_local_flying_text({text = reason, create_at_cursor = true})
      player.play_sound({path = "utility/cannot_build"})
      for index, value in ipairs(MODES) do
        if value == (record.railway or false) then
          element.selected_index = index
        end
      end
    end
  elseif element.name == "bte_stargate_comparator" then
    write_condition(window_of(player), record)
  end
end

function Gui.on_elem_changed(event)
  local element = event.element
  local record = owned(element) and shown(event.player_index)
  if record and element.name == "bte_stargate_signal" then
    write_condition(window_of(game.get_player(event.player_index)), record)
  end
end

function Gui.on_checked(event)
  local element = event.element
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  local player = game.get_player(event.player_index)
  if element.name == "bte_stargate_enabled" then
    Gate.set_enabled(record, element.state)
  elseif element.name == "bte_stargate_keep_charged" then
    Gate.set_keep_charged(record, element.state)
  end
  refresh(player, record)
end

-- Keeps open windows' status current, and closes those whose gate is gone.
function Gui.update()
  for index in pairs(storage.open_gui) do
    local player = game.get_player(index)
    local record = shown(index)
    if not (player and record) then
      if player then
        close(player)
      else
        storage.open_gui[index] = nil
      end
    else
      refresh(player, record)
    end
  end
end

return Gui
