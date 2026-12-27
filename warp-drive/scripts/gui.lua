local CircuitGui = require("__bte-warp-drive__/scripts/circuit_gui")
local CircuitPicker = require("__bte-warp-drive__/scripts/circuit_picker")
local CircuitSignals = require("__bte-warp-drive__/scripts/circuit_signals")
local Drive = require("__bte-warp-drive__/scripts/drive")
local Research = require("__bte-warp-drive__/scripts/research")

---@class WarpGuiCallbacks
---@field snapshot fun(record:WarpRecord):WarpSnapshot?
---@field set_mode fun(record:WarpRecord,mode:WarpMode):boolean
---@field engage fun(record:WarpRecord):boolean
---@field disengage fun(record:WarpRecord):boolean
---@field start_detector fun(record:WarpRecord):boolean
---@field stop_detector fun(record:WarpRecord):boolean

---@alias WarpView table<string,LuaGuiElement>

local Gui = {}

local DRIVE_NAME = "bte-warp-drive-controller"
local TITLE_SPRITE = "entity/" .. DRIVE_NAME
local IMPATIENT_SETTING = "bte-warp-drive-severely-impatient"
local GUI_NAME = "bte_warp_drive_window"
local GUI_MODE_SWITCH = "bte_warp_drive_mode_switch"
local GUI_ENGAGE = "bte_warp_drive_engage"
local GUI_DISENGAGE = "bte_warp_drive_disengage"
local GUI_BOOST_START = "bte_warp_drive_boost_start"
local GUI_BOOST_STOP = "bte_warp_drive_boost_stop"
local GUI_READ = "bte_warp_drive_read_use"
local GUI_CLOSE = "bte_warp_drive_close"
local LAYOUT_VERSION = 31
-- The left panel's padding.
local PANEL_MARGIN = 24
---@type CircuitGuiConfig
local CIRCUIT = {prefix = "bte_warp_drive_"}
local PREVIEW_SIZE = 156
-- The header preview is a live camera rather than an entity-preview, because the drive's core
-- animation is drawn as script render objects that an entity-preview never shows. The building's
-- sprite is about 10.2 tiles tall and centred 1.02 tiles above the entity, so the camera aims there
-- and zooms to fit it: 32 px per tile at zoom 1.
local PREVIEW_OFFSET_Y = -1.02
local PREVIEW_ZOOM = PREVIEW_SIZE / (32 * 10.2)
local HEADER_GAP = 12
local ACTION_BUTTON_GAP = 8
local ACTION_BUTTON_HEIGHT = 32
local STATUS_LABEL_WIDTH = 190
local STATUS_GAP = 12
local DENSITY_GRAPH_COLUMNS = 40
-- Column widths are multiples of this, so each is a whole number of pixels at 75%, 125%, and 150% UI scale
-- and the chart stays as wide as its labels.
local DENSITY_GRAPH_BAR_STEP = 4
local DENSITY_GRAPH_PADDING = 4
local DENSITY_GRAPH_HEIGHT = 44
local DENSITY_GRAPH_LINE_THICKNESS = 4
-- Non-linear horizontal axis (u = t^3): places 100k km near 30% width and 500k km right at the
-- midpoint (t = 0.5, u = 1/8), compressing the 1M..4M km tail into the right side of the chart.
local DENSITY_GRAPH_X_EXPONENT = 3
local GRAPH_COLOR_ACTIVE = {1.0, 0.88, 0.25}
local GRAPH_COLOR_PASSED = {0.25, 0.75, 1.0}
local GRAPH_COLOR_AHEAD = {0.32, 0.42, 0.52}
local PAGE_HEIGHT_MIN = 240
local PAGE_HEIGHT_MAX = 590
-- Without the circuit panel, the left one sets the height.
local COMPACT_HEIGHT_MAX = 500
-- Display height left for the body panels after the title, header, and screen margin.
local PAGE_HEIGHT_RESERVED = 290
local DETECTOR_MAX_POWER_WATTS = 1000000000
local TICKS_PER_SECOND = 60
-- The warp engage and disengage conditions, then the Tachyon Science Boost detector's start and
-- stop conditions, share one editor layout (scripts/circuit_gui.lua). CONDITION_ELEMENTS maps the
-- name of each editable element back to its record field.
local WARP_CONDITIONS = {"activate", "deactivate"}
local DETECTOR_CONDITIONS = {"detector_start", "detector_stop"}
local CONDITION_KEYS = {"activate", "deactivate", "detector_start", "detector_stop"}
local CONDITION_PARTS = {use = "enabled", signal = "first_signal", comparator = "comparator",
  second = "second_signal"}
local CONDITION_ELEMENTS = {}
for _, key in ipairs(CONDITION_KEYS) do
  for part, field in pairs(CONDITION_PARTS) do
    CONDITION_ELEMENTS["bte_warp_drive_" .. key .. "_" .. part] = {key = key, part = field}
  end
end
-- The picker of each published reading, by element name.
local OUTPUT_ELEMENTS = {}
for _, key in ipairs(Drive.OUTPUT_KEYS) do
  OUTPUT_ELEMENTS["bte_warp_drive_signal_" .. key] = key
end
local REQUIREMENT_PRESENTATION = {
  pass = {"utility/check_mark_green", "green_label", "label"},
  fail = {"utility/status_not_working", "red_label", "label"},
  warning = {"utility/status_yellow", "orange_label", "label"},
  disabled = {"utility/status_inactive", "grey_label", "grey_label"}
}
local STATUS_ICONS = {
  good = "utility/status_working",
  warning = "utility/status_yellow",
  bad = "utility/status_not_working",
  danger = "utility/danger_icon",
  off = "utility/status_inactive"
}
local STATUS_STYLES = {
  good = "bold_green_label",
  warning = "bold_orange_label",
  bad = "bold_red_label",
  danger = "bold_red_label",
  off = "bold_label"
}

local snapshot_callback
local set_mode_callback
local button_callbacks

---@param config WarpGuiCallbacks
function Gui.configure(config)
  if snapshot_callback or button_callbacks then
    error("Warp Drive GUI callbacks may only be configured once")
  end
  snapshot_callback = assert(config.snapshot)
  set_mode_callback = assert(config.set_mode)
  button_callbacks = {
    [GUI_ENGAGE] = assert(config.engage),
    [GUI_DISENGAGE] = assert(config.disengage),
    [GUI_BOOST_START] = assert(config.start_detector),
    [GUI_BOOST_STOP] = assert(config.stop_detector)
  }
end

---@param value number|string
---@return string
local function bold_number(value)
  return "[font=default-bold]" .. tostring(value) .. "[/font]"
end

---@param joules number
---@return string
local function format_energy(joules)
  if joules >= 1000000000 then
    return bold_number(string.format("%.2f", joules / 1000000000)) .. " GJ"
  end
  if joules >= 1000000 then
    return bold_number(string.format("%.2f", joules / 1000000)) .. " MJ"
  end
  return bold_number(string.format("%.2f", joules / 1000)) .. " kJ"
end

---@param watts number
---@return string
local function format_power(watts)
  if watts >= 1000000000 then
    return bold_number(string.format("%.2f", watts / 1000000000)) .. " GW"
  end
  if watts >= 1000000 then
    return bold_number(string.format("%.2f", watts / 1000000)) .. " MW"
  end
  return bold_number(string.format("%.2f", watts / 1000)) .. " kW"
end

---@param seconds number
---@return LocalisedString
local function format_duration(seconds)
  if seconds < 60 then
    return {"bte-warp-drive.duration-seconds", math.ceil(seconds)}
  end
  if seconds < 3600 then
    return {"bte-warp-drive.duration-minutes-seconds", math.floor(seconds / 60), math.floor(seconds % 60)}
  end
  if seconds < 86400 then
    return {"bte-warp-drive.duration-hours-minutes", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)}
  end
  if seconds < 31536000 then
    return {"bte-warp-drive.duration-days-hours", math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)}
  end
  return {"bte-warp-drive.duration-years-days", math.floor(seconds / 31536000), math.floor(seconds % 31536000 / 86400)}
end

---@param value number|string
---@return string
local function format_km(value)
  local text = string.format("%.0f", value)
  while true do
    local grouped, replaced = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    text = grouped
    if replaced == 0 then
      return text
    end
  end
end

---@param location LuaSpaceLocationPrototype
---@return LocalisedString
local function location_label(location)
  return {"", string.format("[%s=%s] ", location.type, location.name), location.localised_name}
end

---@param key string
---@param practical boolean?
---@return string
local function condition_locale(key, practical)
  local warp = key == "activate" or key == "deactivate"
  return "bte-warp-drive." .. ((practical or warp) and "" or "research-") .. key:gsub("_", "-") .. "-condition"
end

-- Builders. Every element that rendering touches has a unique name, so the view can index the
-- whole tree by name; see CircuitGui.view.

---@param parent LuaGuiElement
---@param name string
---@param caption LocalisedString
---@return LuaGuiElement
local function add_heading(parent, name, caption)
  local heading = parent.add({type = "label", name = name, caption = caption, style = "heading_2_label"})
  heading.style.top_margin = 4
  heading.style.bottom_margin = 2
  return heading
end

---@param parent LuaGuiElement
---@param name string
---@param caption LocalisedString
---@param width integer
local function add_status_row(parent, name, caption, width)
  local row = parent.add({type = "flow", name = name .. "_row", direction = "horizontal"})
  local label = row.add({type = "label", name = name .. "_label", caption = caption})
  label.style.width = STATUS_LABEL_WIDTH
  label.style.single_line = false
  local value = row.add({type = "label", name = name, caption = ""})
  value.style.width = width - STATUS_LABEL_WIDTH - STATUS_GAP
  value.style.single_line = false
end

---@param parent LuaGuiElement
---@param name string
---@param caption LocalisedString
---@param width integer
local function add_requirement(parent, name, caption, width)
  local row = parent.add({type = "flow", name = name .. "_row", direction = "horizontal"})
  row.style.vertical_align = "center"
  local icon = row.add({type = "sprite", name = name .. "_icon", sprite = "utility/status_inactive"})
  icon.style.size = 18
  icon.style.stretch_image_to_widget_size = true
  local label = row.add({type = "label", name = name .. "_label", caption = caption})
  label.style.width = STATUS_LABEL_WIDTH - 22
  label.style.single_line = false
  local value = row.add({type = "label", name = name, caption = ""})
  value.style.width = width - STATUS_LABEL_WIDTH - STATUS_GAP
  value.style.single_line = false
end

---@param parent LuaGuiElement
---@param name string
---@param style string
---@param width integer
local function add_action_button(parent, name, style, width)
  local button = parent.add({type = "button", name = name, caption = "", style = style})
  -- The two equal columns divide an even number of pixels.
  button.style.width = math.floor((width - ACTION_BUTTON_GAP) / 2)
  button.style.height = ACTION_BUTTON_HEIGHT
  button.style.font = "default-bold"
end

-- Plots the final-stretch tachyon density curve (from Solar System Edge to the deepest destination)
-- as a continuous line chart on a non-linear distance axis (u = t^3), highlighting the platform's
-- current position along the route.
---@param parent LuaGuiElement
---@param width integer
local function add_density_graph(parent, width)
  local bar_width = math.floor((width - 2 * DENSITY_GRAPH_PADDING) / DENSITY_GRAPH_COLUMNS / DENSITY_GRAPH_BAR_STEP) * DENSITY_GRAPH_BAR_STEP
  local container = parent.add({type = "flow", name = "bte_warp_drive_density_graph", direction = "vertical"})
  container.style.bottom_margin = 4
  container.style.vertical_spacing = 2
  add_status_row(container, "bte_warp_drive_density_graph_position", {"bte-warp-drive.density-graph-position"}, width)
  local plot_frame = container.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  plot_frame.style.top_margin = 4
  local bars = plot_frame.add({type = "flow", name = "bte_warp_drive_density_graph_bars", direction = "horizontal"})
  bars.style.horizontal_spacing = 0
  bars.style.padding = DENSITY_GRAPH_PADDING
  local usable_height = DENSITY_GRAPH_HEIGHT - DENSITY_GRAPH_LINE_THICKNESS
  for index = 1, DENSITY_GRAPH_COLUMNS do
    local u0 = ((index - 1) / DENSITY_GRAPH_COLUMNS) ^ DENSITY_GRAPH_X_EXPONENT
    local u1 = (index / DENSITY_GRAPH_COLUMNS) ^ DENSITY_GRAPH_X_EXPONENT
    local y0 = math.floor(Research.final_stretch_density(u0) / 10000 * usable_height + 0.5)
    local y1 = math.floor(Research.final_stretch_density(u1) / 10000 * usable_height + 0.5)
    local y_bottom = math.max(0, math.min(y0, y1))
    local y_top = math.min(DENSITY_GRAPH_HEIGHT, math.max(y0, y1) + DENSITY_GRAPH_LINE_THICKNESS)
    local seg_height = math.max(DENSITY_GRAPH_LINE_THICKNESS, y_top - y_bottom)
    local column = bars.add({type = "flow", direction = "vertical"})
    column.style.width = bar_width
    column.style.height = DENSITY_GRAPH_HEIGHT
    column.style.vertical_spacing = 0
    if y_top < DENSITY_GRAPH_HEIGHT then
      local top = column.add({type = "empty-widget"})
      top.style.width = bar_width
      top.style.height = DENSITY_GRAPH_HEIGHT - y_top
    end
    local bar = column.add({type = "progressbar", name = "bte_warp_drive_density_bar_" .. index, value = 1})
    bar.style.width = bar_width
    bar.style.minimal_width = bar_width
    bar.style.height = seg_height
    bar.style.bar_width = seg_height
    bar.style.color = GRAPH_COLOR_AHEAD
    if y_bottom > 0 then
      local bottom = column.add({type = "empty-widget"})
      bottom.style.width = bar_width
      bottom.style.height = y_bottom
    end
  end

  -- Distances only, at the chart's start, middle, and end. Each bar's tooltip gives the density there.
  local axis = container.add({type = "flow", direction = "horizontal"})
  axis.style.horizontal_spacing = 0
  for _, spot in ipairs({{"start", "left"}, {"middle", "center"}, {"end", "right"}}) do
    local label = axis.add({type = "label", name = "bte_warp_drive_density_graph_" .. spot[1]})
    label.style.width = math.floor((DENSITY_GRAPH_COLUMNS * bar_width + 2 * DENSITY_GRAPH_PADDING) / 3)
    label.style.horizontal_align = spot[2]
    label.style.font_color = {0.6, 0.6, 0.6}
  end
  axis.bte_warp_drive_density_graph_start.caption = {"bte-warp-drive.density-graph-start"}
end

---@param parent LuaGuiElement
---@param name string
---@param keys string[]
---@return LuaGuiElement
local function add_conditions(parent, name, keys)
  local panel = parent.add({type = "flow", name = name, direction = "vertical"})
  panel.style.vertical_spacing = 4
  for _, key in ipairs(keys) do
    local locale = condition_locale(key, true)
    CircuitGui.condition(panel, CIRCUIT, key, {caption = {locale}, tooltip = {locale .. "-tooltip"}})
  end
  return panel
end

---@param player LuaPlayer
local function close_window(player)
  CircuitGui.forget(player.index)
  CircuitPicker.close(player, CIRCUIT)
  local frame = player.gui.screen[GUI_NAME]
  if frame then
    frame.destroy()
  end
end

---@param player LuaPlayer
---@param wired boolean
---@return integer
local function page_height(player, wired)
  local available = player.display_resolution.height / player.display_scale - PAGE_HEIGHT_RESERVED
  return math.max(PAGE_HEIGHT_MIN, math.min(wired and PAGE_HEIGHT_MAX or COMPACT_HEIGHT_MAX, available))
end

---@param player LuaPlayer
local function update_gui_height(player)
  local frame = player.gui.screen[GUI_NAME]
  local body = frame and frame.bte_warp_drive_body
  if body then
    body.style.height = page_height(player, frame.tags.wired == true)
  end
end

local update_gui

---@param player LuaPlayer
---@param record WarpRecord
local function draw_gui(player, record)
  local old = player.gui.screen[GUI_NAME]
  local place = old and old.tags.platform_index == record.platform_index and CircuitGui.placed(old, CIRCUIT) or nil
  close_window(player)
  if not record.entity or not record.entity.valid then
    return
  end
  -- Without a wire, the drive reads and sends nothing, and the window has no circuit panel.
  local wired = Drive.wired(record)
  local page = wired and CircuitGui.PAGE_WIDTH or CircuitGui.COMPACT_WIDTH
  local summary = page - 24 - PREVIEW_SIZE - HEADER_GAP
  local width = (wired and CircuitGui.LEFT_WIDTH or CircuitGui.COMPACT_WIDTH) - PANEL_MARGIN
  local frame = player.gui.screen.add({type = "frame", name = GUI_NAME, direction = "vertical"})
  frame.tags = {platform_index = record.platform_index, layout_version = LAYOUT_VERSION, wired = wired}
  frame.auto_center = true
  local title = frame.add({type = "flow", name = "bte_warp_drive_title", direction = "horizontal"})
  title.style.vertical_align = "center"
  title.drag_target = frame
  title.add({type = "sprite", sprite = TITLE_SPRITE})
  local title_label = title.add({type = "label", caption = {"bte-warp-drive.title"}, style = "frame_title"})
  title_label.style.left_margin = 8
  title_label.ignored_by_interaction = true
  local spacer = title.add({type = "empty-widget", style = "draggable_space_header"})
  spacer.style.horizontally_stretchable = true
  spacer.style.height = 24
  spacer.drag_target = frame
  title.add({type = "sprite-button", name = GUI_CLOSE, sprite = "utility/close", style = "frame_action_button"})

  -- Header: live camera on the left; ship position, mode selector, and active-mode status on the right.
  local header_frame = frame.add({type = "frame", name = "bte_warp_drive_header",
    direction = "horizontal", style = "inside_shallow_frame_with_padding"})
  header_frame.style.width = page
  local header = header_frame.add({type = "flow", direction = "horizontal"})
  header.style.horizontal_spacing = HEADER_GAP
  local preview_frame = header.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  local position = record.entity.position
  local preview = preview_frame.add({type = "camera", name = "bte_warp_drive_preview",
    position = {position.x, position.y + PREVIEW_OFFSET_Y},
    surface_index = record.entity.surface.index, zoom = PREVIEW_ZOOM})
  preview.style.size = PREVIEW_SIZE
  local main = header.add({type = "flow", name = "bte_warp_drive_header_main", direction = "vertical"})
  main.style.width = summary
  main.style.minimal_height = PREVIEW_SIZE
  main.style.vertical_spacing = 2

  -- 1. Operating mode switch bar, styled like Factorio's native entity mode switches.
  local mode_bar = main.add({type = "frame", name = "bte_warp_drive_mode_bar",
    direction = "horizontal", style = "subheader_frame"})
  mode_bar.style.width = summary
  mode_bar.style.top_margin = 0
  mode_bar.style.bottom_margin = 4
  local mode_flow = mode_bar.add({type = "flow", direction = "horizontal"})
  mode_flow.style.vertical_align = "center"
  mode_flow.style.horizontal_spacing = 12
  mode_flow.style.left_padding = 6
  mode_flow.style.right_padding = 6
  local mode_caption = mode_flow.add({type = "label", caption = {"bte-warp-drive.mode-label"},
    style = "subheader_caption_label"})
  mode_caption.style.right_margin = 4
  mode_flow.add({
    type = "switch",
    name = GUI_MODE_SWITCH,
    switch_state = "left",
    left_label_caption = {"bte-warp-drive.mode-warp"},
    right_label_caption = {"bte-warp-drive.mode-detector"},
    left_label_tooltip = {"bte-warp-drive.mode-warp-tooltip"},
    right_label_tooltip = {"bte-warp-drive.mode-detector-tooltip"}
  })

  -- 2. Active mode status headline, detail, and progress bar.
  local status_line = main.add({type = "flow", name = "bte_warp_drive_status_line", direction = "horizontal"})
  status_line.style.vertical_align = "center"
  status_line.style.horizontal_spacing = 8
  local icon = status_line.add({type = "sprite", name = "bte_warp_drive_status_icon", sprite = STATUS_ICONS.off})
  icon.style.size = 20
  icon.style.stretch_image_to_widget_size = true
  local text = status_line.add({type = "label", name = "bte_warp_drive_status_text", style = "bold_label"})
  text.style.font = "default-large-bold"
  local detail = main.add({type = "label", name = "bte_warp_drive_status_detail", caption = ""})
  detail.style.single_line = false
  detail.style.width = summary
  local progress = main.add({type = "progressbar", name = "bte_warp_drive_status_progress", value = 0,
    style = "production_progressbar"})
  progress.style.width = summary

  -- 3. Route, destination, effective speed, and arrival ETA.
  local route_sep = main.add({type = "line"})
  route_sep.style.top_margin = 4
  route_sep.style.bottom_margin = 2
  local route = main.add({type = "label", name = "bte_warp_drive_route", caption = ""})
  route.style.single_line = false
  route.style.width = summary
  main.add({type = "label", name = "bte_warp_drive_travel", caption = ""})
  if not wired then
    CircuitGui.unwired(main, CIRCUIT, {"bte-warp-drive.circuit-unwired"}, {"bte-warp-drive.circuit-unwired-tooltip"})
  end

  -- Body: mode-specific controls and telemetry on the left, the circuit network on the right.
  local left, right = CircuitGui.panels(frame, CIRCUIT, wired)
  left.style.vertical_spacing = 2

  -- Warp mode content.
  local warp = left.add({type = "flow", name = "bte_warp_drive_warp_panel", direction = "vertical"})
  warp.style.vertical_spacing = 2
  local warp_controls = warp.add({type = "flow", name = "bte_warp_drive_warp_controls", direction = "horizontal"})
  warp_controls.style.horizontal_spacing = ACTION_BUTTON_GAP
  warp_controls.style.bottom_margin = 6
  add_action_button(warp_controls, GUI_ENGAGE, "green_button", width)
  add_action_button(warp_controls, GUI_DISENGAGE, "red_button", width)
  local locked = warp.add({type = "label", name = "bte_warp_drive_warp_locked",
    caption = {"bte-warp-drive.mode-experimental-help"}})
  locked.style.single_line = false
  locked.style.width = width
  local requirements = warp.add({type = "flow", name = "bte_warp_drive_requirements", direction = "vertical"})
  add_heading(requirements, "bte_warp_drive_requirements_heading", {"bte-warp-drive.requirements-section"})
  add_requirement(requirements, "bte_warp_drive_requirement_travel", {"bte-warp-drive.requirement-travel-label"}, width)
  add_requirement(requirements, "bte_warp_drive_requirement_clearance", {"bte-warp-drive.requirement-clearance-label"}, width)
  add_requirement(requirements, "bte_warp_drive_requirement_cooldown", {"bte-warp-drive.requirement-cooldown-label"}, width)
  add_requirement(requirements, "bte_warp_drive_requirement_speed", {"bte-warp-drive.requirement-speed-label"}, width)
  local field = warp.add({type = "flow", name = "bte_warp_drive_field", direction = "vertical"})
  field.add({type = "line"}).style.top_margin = 6
  add_heading(field, "bte_warp_drive_field_heading", {"bte-warp-drive.field-section"})
  add_status_row(field, "bte_warp_drive_reserve", {"bte-warp-drive.requirement-charge-label"}, width)
  add_status_row(field, "bte_warp_drive_reserve_detail", "", width)
  add_status_row(field, "bte_warp_drive_charge_eta", {"bte-warp-drive.field-charge-eta-label"}, width)
  add_requirement(field, "bte_warp_drive_requirement_power", {"bte-warp-drive.requirement-power-label"}, width)
  add_requirement(field, "bte_warp_drive_requirement_acceleration", {"bte-warp-drive.requirement-acceleration-label"}, width)
  local field_idle = warp.add({type = "label", name = "bte_warp_drive_field_idle", caption = {"bte-warp-drive.field-idle"}})
  field_idle.style.single_line = false
  field_idle.style.width = width
  field_idle.style.top_margin = 8
  field_idle.style.font_color = {0.6, 0.6, 0.6}

  -- Tachyon detector (science boost) mode content.
  local detector = left.add({type = "flow", name = "bte_warp_drive_detector_panel", direction = "vertical"})
  detector.style.vertical_spacing = 2
  local boost_controls = detector.add({type = "flow", name = "bte_warp_drive_boost_controls", direction = "horizontal"})
  boost_controls.style.horizontal_spacing = ACTION_BUTTON_GAP
  boost_controls.style.bottom_margin = 6
  add_action_button(boost_controls, GUI_BOOST_START, "green_button", width)
  add_action_button(boost_controls, GUI_BOOST_STOP, "red_button", width)
  add_heading(detector, "bte_warp_drive_detector_heading", "")
  add_status_row(detector, "bte_warp_drive_signal_multiplier", {"bte-warp-drive.signal-multiplier"}, width)
  add_density_graph(detector, width)
  local signal = detector.add({type = "flow", name = "bte_warp_drive_signal_section", direction = "vertical"})
  add_status_row(signal, "bte_warp_drive_detector_speed", {"bte-warp-drive.detector-speed"}, width)
  add_status_row(signal, "bte_warp_drive_detector_power_multiplier", {"bte-warp-drive.detector-power-signal"}, width)
  add_status_row(signal, "bte_warp_drive_tachyon_rate", {"bte-warp-drive.tachyon-rate"}, width)
  detector.add({type = "line"}).style.top_margin = 6
  add_heading(detector, "bte_warp_drive_research_heading", "")
  add_status_row(detector, "bte_warp_drive_research_status", {"bte-warp-drive.research-status"}, width)
  add_status_row(detector, "bte_warp_drive_research_branch", {"bte-warp-drive.research-branch"}, width)
  add_status_row(detector, "bte_warp_drive_working_labs", {"bte-warp-drive.working-labs"}, width)
  add_status_row(detector, "bte_warp_drive_research_bonus", {"bte-warp-drive.research-bonus"}, width)
  add_status_row(detector, "bte_warp_drive_research_progress", {"bte-warp-drive.research-progress"}, width)

  -- Right column: the active mode's circuit conditions, followed by the published readings.
  CircuitGui.heading(right, CIRCUIT)
  local input = CircuitGui.section(right, CIRCUIT, "input")
  add_conditions(input, "bte_warp_drive_warp_circuit_panel", WARP_CONDITIONS)
  local warp_circuit_locked = input.add({type = "label", name = "bte_warp_drive_warp_circuit_locked",
    caption = {"bte-warp-drive.circuit-control-locked"}})
  warp_circuit_locked.style.single_line = false
  warp_circuit_locked.style.width = CircuitGui.WIDTH
  add_conditions(input, "bte_warp_drive_detector_circuit_panel", DETECTOR_CONDITIONS)
  local output = CircuitGui.section(right, CIRCUIT, "output")
  CircuitGui.switch(output, GUI_READ, {caption = {"bte-warp-drive.read-use"}, tooltip = {"bte-warp-drive.read-tooltip"}})
  for _, key in ipairs(Drive.OUTPUT_KEYS) do
    CircuitGui.signal_row(output, CIRCUIT, key, {caption = {"bte-warp-drive.output-" .. key},
      tooltip = {"bte-warp-drive.output-" .. key .. "-tooltip"}})
  end

  player.opened = frame
  update_gui_height(player)
  update_gui(player, record)
  if frame.valid then
    CircuitGui.place(player, frame, CIRCUIT, place, PAGE_HEIGHT_RESERVED)
  end
end

-- GUI trees survive save/load and mod updates. Index the window by element name and reject stale
-- or incomplete layouts, so refresh redraws them instead of indexing elements the current code did
-- not create.
local REQUIRED_ELEMENTS = {
  "bte_warp_drive_preview", "bte_warp_drive_status_icon", "bte_warp_drive_status_text",
  "bte_warp_drive_status_detail", "bte_warp_drive_status_progress", "bte_warp_drive_route",
  "bte_warp_drive_travel", "bte_warp_drive_mode_bar", GUI_MODE_SWITCH,
  "bte_warp_drive_body", "bte_warp_drive_warp_panel", "bte_warp_drive_detector_panel",
  "bte_warp_drive_warp_controls", "bte_warp_drive_boost_controls",
  GUI_ENGAGE, GUI_DISENGAGE, GUI_BOOST_START, GUI_BOOST_STOP,
  "bte_warp_drive_warp_locked", "bte_warp_drive_requirements", "bte_warp_drive_field",
  "bte_warp_drive_field_idle", "bte_warp_drive_reserve", "bte_warp_drive_reserve_detail",
  "bte_warp_drive_reserve_detail_label", "bte_warp_drive_charge_eta",
  "bte_warp_drive_warp_circuit_panel", "bte_warp_drive_detector_circuit_panel",
  "bte_warp_drive_warp_circuit_locked",
  GUI_READ,
  "bte_warp_drive_detector_heading", "bte_warp_drive_signal_multiplier",
  "bte_warp_drive_density_graph", "bte_warp_drive_density_graph_position",
  "bte_warp_drive_density_graph_middle", "bte_warp_drive_density_graph_end",
  "bte_warp_drive_density_graph_bars", "bte_warp_drive_signal_section",
  "bte_warp_drive_detector_speed", "bte_warp_drive_detector_power_multiplier",
  "bte_warp_drive_tachyon_rate", "bte_warp_drive_research_heading", "bte_warp_drive_research_status",
  "bte_warp_drive_research_branch", "bte_warp_drive_research_branch_label",
  "bte_warp_drive_working_labs", "bte_warp_drive_research_bonus",
  "bte_warp_drive_research_progress"
}
for _, name in ipairs({"travel", "clearance", "cooldown", "speed", "power", "acceleration"}) do
  local requirement = "bte_warp_drive_requirement_" .. name
  for _, suffix in ipairs({"", "_row", "_icon", "_label"}) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = requirement .. suffix
  end
end
for _, name in ipairs(CircuitGui.network_elements(CIRCUIT)) do
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = name
end
for _, key in ipairs(CONDITION_KEYS) do
  for _, name in ipairs(CircuitGui.condition_elements(CIRCUIT, key)) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = name
  end
end
for _, key in ipairs(Drive.OUTPUT_KEYS) do
  for _, name in ipairs({"signal_" .. key, "count_" .. key, "signal_" .. key .. "_row"}) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_warp_drive_" .. name
  end
end
for index = 1, DENSITY_GRAPH_COLUMNS do
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_warp_drive_density_bar_" .. index
end

-- Rendering.

---@param view WarpView
---@param name string
---@param visible boolean
local function set_row_visible(view, name, visible)
  view[name .. "_row"].visible = visible
end

---@param view WarpView
---@param name string
---@param caption LocalisedString
local function set_status(view, name, caption)
  view[name].caption = caption
end

---@param view WarpView
---@param name string
---@param state string
---@param caption LocalisedString
local function requirement(view, name, state, caption)
  local selected = REQUIREMENT_PRESENTATION[state]
  view[name .. "_icon"].sprite = selected[1]
  -- Assigning a style resets the element's custom size, so the column widths are reapplied.
  local label = view[name .. "_label"]
  label.style = selected[2]
  label.style.width = STATUS_LABEL_WIDTH - 22
  label.style.single_line = false
  local value = view[name]
  local width = value.style.minimal_width
  value.caption = caption
  value.style = selected[3]
  value.style.width = width
  value.style.single_line = false
end

---@param button LuaGuiElement
---@param key string
---@param blocker string?
local function render_button(button, key, blocker)
  button.caption = {"bte-warp-drive." .. key}
  button.enabled = blocker == nil
  button.tooltip = {"bte-warp-drive." .. key .. "-" .. (blocker and "blocked-" .. blocker or "tooltip")}
end

-- The last deactivation reason, or `fallback` (default empty) before the drive's first exit.
---@param record WarpRecord
---@param fallback LocalisedString?
---@return LocalisedString
local function last_reason(record, fallback)
  if not record.last_exit_reason then
    return fallback or ""
  end
  return {"bte-warp-drive.last-deactivation-reason",
    {"bte-warp-drive.deactivation-reason-" .. record.last_exit_reason}}
end

-- Header headline, detail line, and progress bar when Warp drive mode is selected.
---@param record WarpRecord
---@param snapshot WarpSnapshot
---@return string,LocalisedString,LocalisedString,number?,LocalisedString?
local function warp_header_status(record, snapshot)
  if not snapshot.practical then
    return "off", {"bte-warp-drive.header-warp-locked-title"}, {"bte-warp-drive.header-warp-locked"}
  end
  if record.warp_warning == "power" then
    return "danger", {"bte-warp-drive.header-reserve-draining"}, {"bte-warp-drive.warning-power"},
      snapshot.charge_ratio, {"bte-warp-drive.percent-value", math.floor(snapshot.charge_ratio * 100)}
  elseif record.state == "warp" then
    local detail = record.speed_exit_at
      and {"bte-warp-drive.requirement-speed-warning", string.format("%.1f", snapshot.speed),
        string.format("%.1f", math.max(0, record.speed_exit_at - game.tick) / TICKS_PER_SECOND)}
      or {"bte-warp-drive.header-warp-detail", string.format("%.2f", snapshot.warp_boost)}
    return record.speed_exit_at and "warning" or "good",
      {"bte-warp-drive.active-warp-level", string.format("%.1f", record.warp_level or 1)}, detail
  elseif record.state == "charging" then
    return "warning", {"bte-warp-drive.charging-status"},
      {"bte-warp-drive.charging-remaining",
        format_energy(math.max(0, snapshot.required_charge - snapshot.stored_charge))},
      snapshot.charge_ratio, {"bte-warp-drive.percent-value", math.floor(snapshot.charge_ratio * 100)}
  end
  local blocker = snapshot.engage_blocker
  if not blocker then
    local detail = record.activate.enabled and snapshot.activate_active
      and {"bte-warp-drive.header-engaging-by-condition"}
      or last_reason(record, {"bte-warp-drive.header-ready-hint"})
    return "good", {"bte-warp-drive.header-ready"}, detail
  elseif blocker == "cooldown" then
    return "warning", {"bte-warp-drive.header-lockout", math.ceil(snapshot.cooldown_seconds)},
      last_reason(record)
  elseif blocker == "speed" then
    return "bad", {"bte-warp-drive.header-blocked-speed", string.format("%.1f", snapshot.speed)},
      last_reason(record)
  elseif blocker == "clearance" and snapshot.closest_endpoint then
    return "bad", {"bte-warp-drive.header-blocked-clearance",
      format_km(snapshot.endpoint_distance_km), location_label(snapshot.closest_endpoint)},
      last_reason(record)
  end
  return "bad", {"bte-warp-drive.header-blocked-" .. blocker}, last_reason(record)
end

-- Header headline, detail line, and progress bar when Tachyon detector (science boost) mode is selected.
---@param record WarpRecord
---@param snapshot WarpSnapshot
---@param research_snapshot WarpResearchSnapshot
---@return string,LocalisedString,LocalisedString,number?,LocalisedString?
local function detector_header_status(record, snapshot, research_snapshot)
  local power = record.detector_power or 0
  local power_ratio = math.min(1, power / DETECTOR_MAX_POWER_WATTS)
  local power_caption = {"bte-warp-drive.power-value", format_power(power),
    format_power(DETECTOR_MAX_POWER_WATTS), math.floor(power_ratio * 100)}
  local density_detail = {"bte-warp-drive.header-detector-density-detail",
    string.format("%.1f", research_snapshot.density), format_km(research_snapshot.maximum_density)}
  if not snapshot.practical then
    if not record.detector_on then
      return "off", {"bte-warp-drive.header-detector-off"}, density_detail
    end
    if (record.detector_power_ratio or 0) <= 0.01 then
      return "warning", {"bte-warp-drive.header-detector-no-power"}, density_detail,
        power_ratio, power_caption
    end
    if research_snapshot.researching_practical then
      local bonus = string.format("%.2f", research_snapshot.bonus_rate)
      local progress_pct = string.format("%.4f", research_snapshot.progress * 100)
      local detail = research_snapshot.total_rate > 0
        and {"bte-warp-drive.header-detector-research-eta-detail", bonus, progress_pct,
          format_duration(research_snapshot.remaining_units / research_snapshot.total_rate)}
        or {"bte-warp-drive.header-detector-research-detail", bonus, progress_pct}
      return "good", {"bte-warp-drive.header-detecting"}, detail, power_ratio, power_caption
    end
    return "warning", {"bte-warp-drive.header-detecting"},
      {"bte-warp-drive.research-status-inactive"}, power_ratio, power_caption
  end
  if not record.detector_on then
    return "off", {"bte-warp-drive.header-boost-off"}, density_detail
  end
  if snapshot.detector_paused then
    return "warning", {"bte-warp-drive.boost-status-paused"},
      {"bte-warp-drive.header-boost-paused-detail"}
  end
  if (record.detector_power_ratio or 0) <= 0.01 then
    return "warning", {"bte-warp-drive.header-boost-no-power"}, density_detail,
      power_ratio, power_caption
  end
  local boost = research_snapshot.science_boost
  local combined = research_snapshot.combined_science_boost
  local research = research_snapshot.research
  local detail
  if research then
    local research_label = {"", "[technology=" .. research.name .. "] ", research.localised_name}
    if math.abs(combined - boost) > 1e-4 then
      detail = {"bte-warp-drive.header-boost-research-combined-detail", research_label,
        string.format("%.1f", combined * 100), string.format("%.2f", 1 + combined)}
    else
      detail = {"bte-warp-drive.header-boost-research-detail", research_label}
    end
  else
    detail = {"bte-warp-drive.header-boost-no-research"}
  end
  return "good", {"bte-warp-drive.header-boosting-research",
    string.format("%.1f", boost * 100), string.format("%.2f", 1 + boost)},
    detail, power_ratio, power_caption
end

-- Effective speed, in cyan only while warp boosts it, and the arrival estimate at that speed.
---@param travel LuaGuiElement
---@param record WarpRecord
---@param snapshot WarpSnapshot
local function render_travel(travel, record, snapshot)
  travel.visible = snapshot.route_from ~= nil
  if not travel.visible then
    return
  end
  local speed = snapshot.effective_speed
  local shown = {"bte-warp-drive.travel-speed" .. (record.state == "warp" and "-warp" or ""),
    format_km(speed)}
  if snapshot.travel_active and speed > 0 then
    travel.caption = {"bte-warp-drive.travel-eta", shown, format_duration(snapshot.remaining_km / speed)}
  else
    travel.caption = {"bte-warp-drive.travel-stopped", shown}
  end
end

---@param view WarpView
---@param record WarpRecord
---@param snapshot WarpSnapshot
---@param research_snapshot WarpResearchSnapshot|false|nil
---@param mode WarpMode
local function render_header(view, record, snapshot, research_snapshot, mode)
  local route = view.bte_warp_drive_route
  if snapshot.location then
    route.caption = {"bte-warp-drive.location-parked", location_label(snapshot.location)}
  elseif snapshot.route_from then
    route.caption = {"bte-warp-drive.location-transit-distance", location_label(snapshot.route_from),
      location_label(snapshot.route_to), format_km(snapshot.remaining_km)}
  else
    route.caption = {"bte-warp-drive.location-unknown"}
  end
  render_travel(view.bte_warp_drive_travel, record, snapshot)
  local mode_switch = view[GUI_MODE_SWITCH]
  mode_switch.switch_state = mode == "warp" and "left" or "right"
  mode_switch.enabled = snapshot.mode_switch_blocker == nil
  mode_switch.tooltip = snapshot.mode_switch_blocker
    and {"bte-warp-drive.mode-switch-" .. snapshot.mode_switch_blocker} or ""

  local tone, text, detail, progress, progress_caption
  if mode == "warp" then
    tone, text, detail, progress, progress_caption = warp_header_status(record, snapshot)
  elseif research_snapshot then
    tone, text, detail, progress, progress_caption =
      detector_header_status(record, snapshot, research_snapshot)
  else
    return
  end
  view.bte_warp_drive_status_icon.sprite = STATUS_ICONS[tone]
  view.bte_warp_drive_status_text.caption = text
  view.bte_warp_drive_status_text.style = STATUS_STYLES[tone]
  view.bte_warp_drive_status_text.style.font = "default-large-bold"
  view.bte_warp_drive_status_detail.caption = detail
  view.bte_warp_drive_status_progress.visible = progress ~= nil
  if progress then
    view.bte_warp_drive_status_progress.value = progress
    ---@cast progress_caption -nil
    view.bte_warp_drive_status_progress.caption = progress_caption
  end
end

---@param view WarpView
---@param record WarpRecord
---@param snapshot WarpSnapshot
local function render_warp(view, record, snapshot)
  local practical = snapshot.practical
  local engaged = record.state == "warp" or record.state == "charging"
  view.bte_warp_drive_warp_controls.visible = practical
  if practical then
    render_button(view[GUI_ENGAGE], "engage", snapshot.engage_blocker)
    render_button(view[GUI_DISENGAGE], "disengage", snapshot.disengage_blocker)
  end
  view.bte_warp_drive_warp_locked.visible = not practical
  view.bte_warp_drive_requirements.visible = practical
  view.bte_warp_drive_field.visible = practical and engaged
  view.bte_warp_drive_field_idle.visible = practical and not engaged
  if not practical then
    return
  end
  requirement(view, "bte_warp_drive_requirement_travel",
    snapshot.travel_active and snapshot.destination and "pass" or "fail",
    snapshot.destination and location_label(snapshot.destination)
      or {"bte-warp-drive.requirement-travel-inactive"})
  requirement(view, "bte_warp_drive_requirement_clearance", snapshot.clearance and "pass" or "fail",
    snapshot.clearance and {"bte-warp-drive.requirement-clearance-clear"}
      or (snapshot.closest_endpoint and snapshot.endpoint_blocked
        and {"bte-warp-drive.requirement-clearance-blocked",
          format_km(snapshot.endpoint_distance_km), location_label(snapshot.closest_endpoint)}
        or {"bte-warp-drive.requirement-clearance-unavailable"}))
  requirement(view, "bte_warp_drive_requirement_cooldown", snapshot.cooldown_ready and "pass" or "fail",
    snapshot.cooldown_ready and {"bte-warp-drive.requirement-cooldown-ready"}
      or {"bte-warp-drive.requirement-cooldown-waiting", math.ceil(snapshot.cooldown_seconds)})
  local speed_state = snapshot.speed_ready and "pass"
    or (record.state == "warp" and record.speed_exit_at and "warning" or "fail")
  requirement(view, "bte_warp_drive_requirement_speed", speed_state, speed_state == "warning"
    and {"bte-warp-drive.requirement-speed-warning", string.format("%.1f", snapshot.speed),
      string.format("%.1f", math.max(0, record.speed_exit_at - game.tick) / TICKS_PER_SECOND)}
    or {"bte-warp-drive.requirement-speed-value", string.format("%.1f", snapshot.speed)})
  if not engaged then
    return
  end
  -- The header already shows the headline (charge percentage, energy still needed, or warp level,
  -- boost and speed); these rows add the figures behind it.
  local charging = record.state == "charging"
  local delivered = record.support_power or 0
  set_status(view, "bte_warp_drive_reserve", {"bte-warp-drive.charge-value",
    format_energy(snapshot.stored_charge), format_energy(snapshot.required_charge),
    math.floor(snapshot.charge_ratio * 100)})
  if charging then
    view.bte_warp_drive_reserve_detail_label.caption = {"bte-warp-drive.field-reserve-size-label"}
    set_status(view, "bte_warp_drive_reserve_detail", {"bte-warp-drive.field-reserve-size",
      format_km(snapshot.mass_kg / 1000)})
  else
    view.bte_warp_drive_reserve_detail_label.caption = {"bte-warp-drive.field-outage-label"}
    set_status(view, "bte_warp_drive_reserve_detail", {"bte-warp-drive.field-outage",
      string.format("%.1f", snapshot.outage_seconds)})
  end
  set_row_visible(view, "bte_warp_drive_charge_eta", charging)
  if charging then
    local missing = math.max(0, snapshot.required_charge - snapshot.stored_charge)
    set_status(view, "bte_warp_drive_charge_eta", delivered > 0
      and format_duration(missing / delivered) or {"bte-warp-drive.field-charge-eta-waiting"})
  end
  requirement(view, "bte_warp_drive_requirement_power",
    (charging or record.warp_ramp_state == "stabilizing") and "warning"
      or (snapshot.power_ready and "pass" or "fail"),
    format_power(delivered))
  local ramp_state = record.warp_ramp_state or "inactive"
  set_row_visible(view, "bte_warp_drive_requirement_acceleration", record.state == "warp")
  requirement(view, "bte_warp_drive_requirement_acceleration",
    ramp_state == "accelerating" and "pass" or (ramp_state == "reserve" and "fail" or "warning"),
    {"bte-warp-drive.ramp-" .. ramp_state})
end

---@param snapshot WarpSnapshot
---@param research_snapshot WarpResearchSnapshot
---@return LocalisedString
local function detector_help(snapshot, research_snapshot)
  local best = research_snapshot.deepest_location
  local best_name = best and location_label(best) or {"bte-warp-drive.location-unknown"}
  local stem = snapshot.practical and "boost-help-" or "detector-help-"
  return {"bte-warp-drive." .. stem .. (research_snapshot.branch or "unknown"),
    {"", "[font=default-bold]", best_name, "[/font]"},
    string.format("%.0f", research_snapshot.maximum_density)}
end

---@param view WarpView
---@param snapshot WarpSnapshot
local function render_detector_buttons(view, snapshot)
  local practical = snapshot.practical
  view.bte_warp_drive_boost_controls.visible = true
  render_button(view[GUI_BOOST_START], practical and "boost-start" or "start-detector",
    snapshot.detector_start_blocker)
  render_button(view[GUI_BOOST_STOP], practical and "boost-stop" or "stop-detector",
    snapshot.detector_stop_blocker)
end

---@param view WarpView
---@param record WarpRecord
---@param snapshot WarpSnapshot
---@param research_snapshot WarpResearchSnapshot
local function render_detector(view, record, snapshot, research_snapshot)
  local practical = snapshot.practical
  local help = detector_help(snapshot, research_snapshot)
  view.bte_warp_drive_detector_heading.caption = {"", {"bte-warp-drive.detector-section"}, " [img=info]"}
  view.bte_warp_drive_detector_heading.tooltip = help
  local power = record.detector_power or 0
  set_status(view, "bte_warp_drive_signal_multiplier", {"bte-warp-drive.boost-density-value",
    string.format("%.1f", research_snapshot.density), format_km(research_snapshot.maximum_density)})
  local final_length = research_snapshot.final_length or 0
  local final_distance = research_snapshot.final_distance or 0
  local on_final_stretch = research_snapshot.on_final_stretch == true and final_length > 0
  local active_col
  if on_final_stretch then
    local u = math.max(0, math.min(1, final_distance / final_length))
    local t = u ^ (1 / DENSITY_GRAPH_X_EXPONENT)
    active_col = math.max(1, math.min(DENSITY_GRAPH_COLUMNS,
      math.floor(t * DENSITY_GRAPH_COLUMNS) + 1))
    view.bte_warp_drive_density_graph_position.caption = {"bte-warp-drive.density-graph-position-value",
      format_km(final_distance)}
  else
    view.bte_warp_drive_density_graph_position.caption = {"bte-warp-drive.density-graph-not-reached"}
  end
  local length = final_length > 0 and final_length or 4000000
  view.bte_warp_drive_density_graph_middle.caption = {"bte-warp-drive.density-graph-distance",
    format_km(math.floor(0.5 ^ DENSITY_GRAPH_X_EXPONENT * length + 0.5))}
  view.bte_warp_drive_density_graph_end.caption = {"bte-warp-drive.density-graph-distance", format_km(length)}
  for index = 1, DENSITY_GRAPH_COLUMNS do
    local bar = view["bte_warp_drive_density_bar_" .. index]
    local fraction = ((index - 0.5) / DENSITY_GRAPH_COLUMNS) ^ DENSITY_GRAPH_X_EXPONENT
    local sample_km = math.floor(fraction * length + 0.5)
    local sample_density = Research.final_stretch_density(fraction)
    if active_col and index == active_col then
      bar.style.color = GRAPH_COLOR_ACTIVE
      bar.tooltip = {"bte-warp-drive.density-graph-bar-current-tooltip",
        format_km(final_distance), string.format("%.0f", research_snapshot.density)}
    elseif active_col and index < active_col then
      bar.style.color = GRAPH_COLOR_PASSED
      bar.tooltip = {"bte-warp-drive.density-graph-bar-tooltip",
        format_km(sample_km), string.format("%.0f", sample_density)}
    else
      bar.style.color = GRAPH_COLOR_AHEAD
      bar.tooltip = {"bte-warp-drive.density-graph-bar-tooltip",
        format_km(sample_km), string.format("%.0f", sample_density)}
    end
  end
  view.bte_warp_drive_signal_section.visible = true
  set_status(view, "bte_warp_drive_detector_speed", {"bte-warp-drive.detector-speed-value",
    string.format("%.2f", research_snapshot.detector_speed),
    string.format("%.2f", research_snapshot.detector_speed_factor)})
  set_status(view, "bte_warp_drive_detector_power_multiplier", {"bte-warp-drive.detector-power-signal-value",
    string.format("%.2f", research_snapshot.power_ratio), format_power(power)})
  set_status(view, "bte_warp_drive_tachyon_rate", {"bte-warp-drive.tachyon-value",
    string.format("%.2f", research_snapshot.detector_signal)})

  view.bte_warp_drive_research_heading.caption = {"", {"bte-warp-drive."
    .. (practical and "boost-section" or "research-section")}, " [img=info]"}
  view.bte_warp_drive_research_heading.tooltip = help
  local researching_practical = research_snapshot.researching_practical
  -- After Practical Warp Drive, this drive's boost and the active research are already shown in
  -- the header, so those two rows are only shown during Practical Warp Drive research.
  set_row_visible(view, "bte_warp_drive_research_status", not practical and not researching_practical)
  set_row_visible(view, "bte_warp_drive_research_progress", not practical and researching_practical)
  if not practical then
    view.bte_warp_drive_research_status_label.caption = {"bte-warp-drive.research-status"}
    set_status(view, "bte_warp_drive_research_status", {"bte-warp-drive.research-status-inactive"})
    view.bte_warp_drive_research_progress_label.caption = {"bte-warp-drive.research-progress"}
    local progress_pct = string.format("%.4f", research_snapshot.progress * 100)
    set_status(view, "bte_warp_drive_research_progress", research_snapshot.total_rate > 0
      and {"bte-warp-drive.research-progress-eta-value", progress_pct,
        format_duration(research_snapshot.remaining_units / research_snapshot.total_rate)}
      or {"bte-warp-drive.percent-value", progress_pct})
  end
  view.bte_warp_drive_research_branch_label.caption = {"bte-warp-drive.research-branch"}
  set_status(view, "bte_warp_drive_research_branch", {"bte-warp-drive.branch-"
    .. (research_snapshot.branch or "unknown")})
  if not practical and researching_practical and research_snapshot.lab_count > 0 then
    set_status(view, "bte_warp_drive_working_labs", {"bte-warp-drive.working-labs-value",
      research_snapshot.lab_count, string.format("%.4f", research_snapshot.average_lab_rate)})
  else
    set_status(view, "bte_warp_drive_working_labs", bold_number(research_snapshot.lab_count))
  end
  set_status(view, "bte_warp_drive_research_bonus", {"bte-warp-drive.research-rate-value",
    string.format("%.2f", practical and research_snapshot.science_boost_rate or research_snapshot.bonus_rate)})
end

---@param view WarpView
---@param record WarpRecord
---@param snapshot WarpSnapshot
---@param mode WarpMode
local function render_circuit(view, record, snapshot, mode)
  local practical = snapshot.practical
  CircuitGui.show_wires(view, CIRCUIT, record.entity, record.publisher)
  CircuitGui.show_networks(view, CIRCUIT, "input", record.input_networks)
  CircuitGui.show_networks(view, CIRCUIT, "output", record.output_networks)
  view.bte_warp_drive_warp_circuit_panel.visible = mode == "warp" and practical
  view.bte_warp_drive_warp_circuit_locked.visible = mode == "warp" and not practical
  view.bte_warp_drive_detector_circuit_panel.visible = mode == "detector"
  ---@param signal SignalID
  ---@return integer?
  local function read(signal)
    return Drive.input(record, signal)
  end
  for _, key in ipairs(CONDITION_KEYS) do
    local prefix = "bte_warp_drive_" .. key
    local condition = record[key]
    CircuitGui.show_condition(view, CIRCUIT, key, condition, read, condition.enabled, true)
    -- The detector's conditions are named after the science boost once Practical research is done.
    local locale = condition_locale(key, practical)
    local checkbox = view[prefix .. "_use"]
    checkbox.caption = {locale}
    for _, part in ipairs({"_use", "_signal"}) do
      view[prefix .. part].tooltip = {locale .. "-tooltip"}
    end
  end
  local reads = Drive.reads(record)
  CircuitGui.show_switch(view, GUI_READ, reads)
  -- The values last sent, so the window always matches the wires.
  local values = record.publisher and record.publisher.values or {}
  for _, key in ipairs(Drive.OUTPUT_KEYS) do
    view["bte_warp_drive_signal_" .. key .. "_row"].visible = practical or key == "T"
    CircuitGui.show_signal(view, CIRCUIT, key, Drive.output_signal(record, key), reads and values[key] or nil, reads)
  end
end

-- `fast` refreshes run every 10-tick drive update, so signals and lights follow the wires. They skip the
-- detector figures, which scan every laboratory the force owns; the regular once-a-second
-- refresh keeps detector mode current.
---@param player LuaPlayer
---@param record WarpRecord
---@param fast boolean?
update_gui = function(player, record, fast)
  local frame = player.gui.screen[GUI_NAME]
  if not frame or not record.entity or not record.entity.valid then
    close_window(player)
    return
  end
  local platform = record.entity.surface.platform
  if not platform then
    close_window(player)
    return
  end
  local view = CircuitGui.view(frame, LAYOUT_VERSION, REQUIRED_ELEMENTS)
  if not view or frame.tags.wired ~= Drive.wired(record) then
    draw_gui(player, record)
    return
  end
  local snapshot = snapshot_callback and snapshot_callback(record)
  local research_snapshot = not fast and Research.snapshot(record)
  if not snapshot or not (fast or research_snapshot) then
    close_window(player)
    return
  end
  local mode = snapshot.mode
  view.bte_warp_drive_warp_panel.visible = mode == "warp"
  view.bte_warp_drive_detector_panel.visible = mode == "detector"
  render_header(view, record, snapshot, research_snapshot, mode)
  render_warp(view, record, snapshot)
  render_detector_buttons(view, snapshot)
  if not fast then
    ---@cast research_snapshot -false, -nil
    render_detector(view, record, snapshot, research_snapshot)
  end
  render_circuit(view, record, snapshot, mode)
end

--- Refreshes every open drive window. With `fast`, their research figures are skipped; see
-- update_gui.
---@param fast boolean?
function Gui.refresh_open_windows(fast)
  for _, player in pairs(game.connected_players) do
    local frame = player.gui.screen[GUI_NAME]
    if frame then
      local record = Drive.get(frame.tags.platform_index)
      if not record then
        close_window(player)
      else
        update_gui(player, record, fast)
      end
    end
  end
end

---@param setting string
function Gui.refresh_for_setting(setting)
  if setting == IMPATIENT_SETTING then
    Gui.refresh_open_windows()
  end
end

---@param element LuaGuiElement
---@return WarpRecord?
local function gui_record(element)
  local frame = element
  while frame and frame.name ~= GUI_NAME do
    frame = frame.parent
  end
  return frame and Drive.get(frame.tags.platform_index)
end

---@param player_index integer
---@param record WarpRecord
local function refresh(player_index, record)
  if snapshot_callback then
    update_gui(game.players[player_index], record)
  end
end

-- The record field an activate or deactivate condition element edits, or nil for other elements.
---@param record WarpRecord
---@param element LuaGuiElement
---@param part string?
---@return WarpCondition?,string?
local function condition_field(record, element, part)
  local field = CONDITION_ELEMENTS[element.name]
  if field and (not part or field.part == part) then
    return record[field.key], field.part
  end
end

---@alias WarpGuiEvent {name:defines.events, player_index:integer, element:LuaGuiElement, button:defines.mouse_button_type?}
local handlers = {}

-- Passes an event to the signal or constant dialog, and applies the player's choice.
---@param event CircuitPickerEvent
---@return boolean
local function picker_event(event)
  local handled, choice = CircuitPicker.handle(event, CIRCUIT)
  local frame = choice and game.players[event.player_index].gui.screen[GUI_NAME]
  local record = frame and Drive.get(frame.tags.platform_index)
  if choice and record then
    local condition = record[choice.context.key]
    condition.second_signal = choice.signal
    condition.constant = choice.constant or condition.constant
    refresh(event.player_index, record)
  end
  return handled
end

---@param event EventData.on_gui_opened
function handlers.on_gui_opened(event)
  local entity = event.entity
  if not entity or entity.name ~= DRIVE_NAME then
    return
  end
  local player = game.players[event.player_index]
  -- Clear the native combinator GUI before drawing ours; doing this before the cursor check
  -- preserves Factorio's wire and planner interactions without exposing internal slots.
  player.opened = nil
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read then
    return
  end
  local platform = entity.surface.platform
  local record = platform and Drive.get(platform.index)
  if record then
    draw_gui(player, record)
  end
end

---@param event EventData.CustomInputEvent
function handlers.on_custom_open(event)
  local player = game.players[event.player_index]
  local entity = player and player.selected
  if not entity or not entity.valid or entity.name ~= DRIVE_NAME then
    return
  end
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read then
    return
  end
  local platform = entity.surface.platform
  local record = platform and Drive.get(platform.index)
  if record then
    player.opened = nil
    draw_gui(player, record)
  end
end

---@param event WarpGuiEvent
function handlers.on_gui_click(event)
  local element = event.element
  if not element or not element.valid or picker_event(event) then
    return
  end
  local button = button_callbacks and button_callbacks[element.name]
  if button then
    local record = gui_record(element)
    if record then
      button(record)
      refresh(event.player_index, record)
    end
    return
  end
  local field = CONDITION_ELEMENTS[element.name]
  local record = field and field.part == "second_signal" and gui_record(element)
  if record then
    local condition = record[field.key]
    if event.button == defines.mouse_button_type.right then
      condition.second_signal, condition.constant = nil, 0
      refresh(event.player_index, record)
    else
      local player = game.players[event.player_index]
      CircuitPicker.open(player, CIRCUIT, player.gui.screen[GUI_NAME], {key = field.key}, condition)
    end
    return
  end
  if element.name ~= GUI_CLOSE then
    return
  end
  local player = game.players[event.player_index]
  player.opened = nil
  close_window(player)
end

---@param event EventData.on_gui_switch_state_changed
function handlers.on_gui_switch_state_changed(event)
  local element = event.element
  if not element or not element.valid or element.name ~= GUI_MODE_SWITCH then
    return
  end
  local record = gui_record(element)
  if not record or not set_mode_callback then
    return
  end
  set_mode_callback(record, element.switch_state == "left" and "warp" or "detector")
  refresh(event.player_index, record)
end

---@param event WarpGuiEvent
function handlers.on_gui_checked_state_changed(event)
  local element = event.element
  if not element or not element.valid then
    return
  end
  local record = gui_record(element)
  if not record then
    return
  end
  local condition = condition_field(record, element, "enabled")
  local tags = element.tags
  if element.name == GUI_READ then
    record.read_on = element.state
  elseif tags.networks then
    ---@cast tags {networks:"input"|"output",color:"red"|"green"}
    Drive.set_network(record, tags.networks, tags.color, element.state)
  elseif condition then
    condition.enabled = element.state
  else
    return
  end
  refresh(event.player_index, record)
end

---@param event WarpGuiEvent
function handlers.on_gui_elem_changed(event)
  local element = event.element
  if not element or not element.valid then
    return
  end
  local record = gui_record(element)
  if not record then
    return
  end
  local output = OUTPUT_ELEMENTS[element.name]
  local condition, part = condition_field(record, element)
  if output then
    local signal = element.elem_value
    ---@cast signal SignalID?
    Drive.set_output_signal(record, output, signal)
  elseif condition and part == "first_signal" then
    condition[part] = element.elem_value
  else
    return
  end
  refresh(event.player_index, record)
end

---@param event WarpGuiEvent
function handlers.on_gui_selection_state_changed(event)
  local element = event.element
  if not element or not element.valid then
    return
  end
  local record = gui_record(element)
  local condition = record and condition_field(record, element, "comparator")
  if condition then
    condition.comparator = CircuitSignals.COMPARATORS[element.selected_index] or ">"
    ---@cast record -nil
    refresh(event.player_index, record)
  end
end

-- The text fields and the slider are all in the signal or constant dialog.
---@param event WarpGuiEvent
function handlers.on_picker_event(event)
  picker_event(event)
end

---@param event EventData.on_string_translated
function handlers.on_string_translated(event)
  CircuitPicker.on_translated(event, CIRCUIT)
end

---@param event {player_index:integer}
function handlers.on_display_changed(event)
  local player = game.players[event.player_index]
  if player and player.gui.screen[GUI_NAME] then
    update_gui_height(player)
    player.gui.screen[GUI_NAME].force_auto_center()
  end
end

---@param event CircuitPickerEvent
function handlers.on_gui_closed(event)
  if picker_event(event) then
    return
  end
  local player = game.players[event.player_index]
  local frame = player.gui.screen[GUI_NAME]
  -- The signal or constant dialog took over player.opened; the window stays below it.
  if frame and event.element == frame and not CircuitPicker.is_open(player, CIRCUIT) then
    close_window(player)
  end
end

-- Vanilla entity dialogs close when the player switches surfaces; custom screen frames do not,
-- so close the window when the player leaves this drive's surface.
---@param event {player_index:integer}
function handlers.on_player_changed_surface(event)
  local player = game.players[event.player_index]
  local frame = player and player.gui.screen[GUI_NAME]
  if not frame then
    return
  end
  local record = Drive.get(frame.tags.platform_index)
  if not record or not record.entity or not record.entity.valid
      or player.surface_index ~= record.entity.surface_index then
    close_window(player)
  end
end

-- Entering a cutscene clears player.opened to nil without firing on_gui_closed, which would leave
-- the custom screen frame stuck over Space Age victory or Stargate transit cutscenes.
---@param event EventData.on_player_controller_changed
function handlers.on_player_controller_changed(event)
  local player = game.players[event.player_index]
  if player and player.controller_type == defines.controllers.cutscene then
    close_window(player)
  end
end

Gui.handlers = handlers
-- Exposed so the runtime tests, which run without a player to open the window, can validate it.
Gui.TITLE_SPRITE = TITLE_SPRITE

-- Integration test mods require this module to call its helpers directly. Only the owning mod
-- may register the event handlers, because Factorio permits one handler per event per mod.
if script.mod_name == "bte-warp-drive" then
  script.on_event(defines.events.on_player_removed, function(event)
    CircuitGui.forget(event.player_index)
  end)
  script.on_event(defines.events.on_gui_opened, handlers.on_gui_opened)
  script.on_event("bte-warp-drive-open", handlers.on_custom_open)
  script.on_event(defines.events.on_gui_click, handlers.on_gui_click)
  script.on_event(defines.events.on_gui_checked_state_changed,
    handlers.on_gui_checked_state_changed)
  script.on_event(defines.events.on_gui_switch_state_changed,
    handlers.on_gui_switch_state_changed)
  script.on_event(defines.events.on_gui_elem_changed, handlers.on_gui_elem_changed)
  script.on_event(defines.events.on_gui_selection_state_changed,
    handlers.on_gui_selection_state_changed)
  script.on_event(defines.events.on_gui_text_changed, handlers.on_picker_event)
  script.on_event(defines.events.on_gui_confirmed, handlers.on_picker_event)
  script.on_event(defines.events.on_gui_value_changed, handlers.on_picker_event)
  script.on_event(defines.events.on_string_translated, handlers.on_string_translated)
  script.on_event(defines.events.on_player_display_resolution_changed,
    handlers.on_display_changed)
  script.on_event(defines.events.on_player_display_scale_changed,
    handlers.on_display_changed)
  script.on_event(defines.events.on_gui_closed, handlers.on_gui_closed)
  script.on_event(defines.events.on_player_changed_surface, handlers.on_player_changed_surface)
  script.on_event(defines.events.on_player_controller_changed, handlers.on_player_controller_changed)
end

return Gui
