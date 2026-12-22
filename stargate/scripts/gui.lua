-- The window owns these pickers and their tags. Other choose-element buttons
-- may hold a prototype name rather than a signal.
---@class GateControl : LuaGuiElement
---@field elem_value SignalID?
---@field tags {key:string,signal:string,use:string,ids:integer[]}

---@alias GateView table<string,LuaGuiElement>

-- Paired gate controls and circuit readbacks. One window per player; storage.open_gui[player_index]
-- is the local gate. All edits go through the same checks as the simulation.
-- A gate's station is a hidden train stop that trains never stop at, so its train stop window is never
-- shown: opening the station (from the map or a train's schedule) opens this window instead.
local Gate = require("scripts.gate")
local Railway = require("scripts.railway")
local Progression = require("scripts.progression")
local Circuits = require("scripts.circuits")
local TravelCost = require("scripts.travel_cost")

local Gui = {}

local GATE = "bte-stargate"
local WINDOW = "bte_stargate_window"
local LAYOUT_VERSION = 14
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
-- The header stays visible when the lower controls need to scroll.
local PREVIEW_SIZE, HEADER_WIDTH = 176, 686
local SUMMARY_WIDTH = HEADER_WIDTH - PREVIEW_SIZE - 44
local WIDTH = 380
local FIELD_WIDTH = 260
local CIRCUIT_WIDTH = 246
local INT32_MIN = -2147483648
local INT32_MAX = 2147483647

local REQUIRED_ELEMENTS = {
  "bte_stargate_scroll", "bte_stargate_status_light", "bte_stargate_status",
  "bte_stargate_activate", "bte_stargate_deactivate", "bte_stargate_keep_charged", "bte_stargate_direction",
  "bte_stargate_title", "bte_stargate_time", "bte_stargate_progress", "bte_stargate_preview",
  "bte_stargate_activity", "bte_stargate_route", "bte_stargate_last_shutdown",
  "bte_stargate_partner_notice", "bte_stargate_address", "bte_stargate_circuit_status", "bte_stargate_circuit_body",
  "bte_stargate_circuit_light", "bte_stargate_circuit_notice",
  "bte_stargate_name", "bte_stargate_partner_label", "bte_stargate_partner", "bte_stargate_partner_id",
  "bte_stargate_name_id", "bte_stargate_address_use", "bte_stargate_read_use", "bte_stargate_signal_G", "bte_stargate_count_G",
  "bte_stargate_station_label", "bte_stargate_station",
  "bte_stargate_hazard_box", "bte_stargate_hazard",
  "bte_stargate_travel_row", "bte_stargate_travel_cost"
}
for _, side in ipairs({"local", "link"}) do
  for _, part in ipairs({"row", "charge", "energy"}) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_" .. side .. "_" .. part
  end
end
local CONDITIONS = {"activate", "deactivate"}
for _, key in ipairs(CONDITIONS) do
  for _, part in ipairs({"use", "signal", "comparator", "constant"}) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_" .. key .. "_" .. part
  end
end
for _, key in ipairs(Circuits.keys) do
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_signal_" .. key
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_count_" .. key
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_output_" .. key
end

-- The window. Saves from before it stopped attaching to the train stop window may still hold it there.
---@param player LuaPlayer
---@return LuaGuiElement?
local function window_of(player)
  return player.gui.screen[WINDOW] or player.gui.relative[WINDOW]
end

function Gui.init_storage()
  storage.open_gui = storage.open_gui or {}
end

---@param text string
---@return integer
local function clamp_constant(text)
  local value = tonumber(text)
  if not value then
    return 0
  end
  return math.max(INT32_MIN, math.min(INT32_MAX, math.floor(value)))
end

-- A gate's name as every caption shows it: cyan and bold. The destination drop-down lists plain names.
-- `colour_only` keeps the caption's own font, for the header's large bold line.
---@param r StargateRecord
---@param colour_only boolean?
---@return string
local function label(r, colour_only)
  if colour_only then return "[color=#5ee0ff]" .. r.name .. "[/color]" end
  return "[font=default-bold][color=#5ee0ff]" .. r.name .. "[/color][/font]"
end

-- A signal count as the game prints it on a slot: 1234, 12.3k, 4.5M.
---@param n number
---@return string?
local function short_count(n)
  local size = math.abs(n)
  if size < 1000 then return tostring(n) end
  for _, unit in ipairs({{1e9, "G"}, {1e6, "M"}, {1e3, "k"}}) do
    if size >= unit[1] then
      local value = n / unit[1]
      return (math.abs(value) < 10 and string.format("%.1f", value) or tostring(math.floor(value))) .. unit[2]
    end
  end
end

---@param seconds number
---@return string
local function clock(seconds)
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

---@param key string?
---@param ... Any?
---@return LocalisedString
local function text(key, ...)
  return {"bte-stargate-gui." .. key, ...}
end

---@param record StargateRecord
---@return boolean
local function double_mode(record)
  return record.railway == "right" or record.railway == "left"
end

local TONES = {
  good = {"utility/status_working", "bold_green_label"},
  waiting = {"utility/status_yellow", "bold_orange_label"},
  bad = {"utility/status_not_working", "bold_red_label"},
  idle = {"utility/status_inactive", "bold_label"}
}

-- `value` watts as the game writes power: three significant figures and an SI prefix.
local PREFIXES = {"", "k", "M", "G", "T"}
---@param value number
---@return LocalisedString
local function watts(value)
  local index = 1
  while value >= 999.5 and index < #PREFIXES do
    value, index = value / 1000, index + 1
  end
  local digits = (value >= 99.95 or value < 0.005) and 0 or value >= 9.995 and 1 or 2
  return {"bte-stargate-gui.watts", string.format("%." .. digits .. "f", value), PREFIXES[index]}
end

-- `joules` as the game writes energy.
---@param joules number
---@return LocalisedString
local function energy(joules)
  local amount = watts(joules)
  ---@cast amount LocalisedString[]
  return {"bte-stargate-gui.joules", amount[2], amount[3]}
end

---@param record StargateRecord
---@param partner StargateRecord?
---@param reason string?
---@param signals table<string,number>
---@return string,string,LocalisedString
local function status(record, partner, reason, signals)
  if not record.link then
    if record.receiving or Gate.locked(record) or (storage.veil_fades or {})[record.unit_number] then
      return "waiting", "closing", text(Gate.locked(record) and "finishing" or "veil-closing")
    end
    if reason == "cooling" or Gate.cooldown(record) > 0 then
      return "waiting", "cooling", text("cooling-detail")
    end
    if reason == "status-frozen" then
      ---@cast partner -nil
      return "bad", "status-off", text("frozen-gate", label(record.entity.frozen and record or partner))
    end
    if reason == "status-no-power" or not partner then
      local missing = Gate.power_blocker(record, record.duplex and partner or nil)
      if missing then return "bad", "status-no-power", text("no-power-detail", label(missing)) end
    end
    if reason then return "idle", "status-off", text(reason) end
    return "good", "status-ready", text("ready-detail")
  end
  if not partner then return "bad", "closing", text("need-partner") end
  if record.passive and record.link.opened then
    local phase = record.ignite_at and "pending" or record.receiving or "standby"
    return "good", "status-receiving", text("receive-" .. phase, signals.I)
  end
  local sender = record.passive and partner or record
  local duplex = record.link.duplex
  if not record.link.opened then
    if Gate.starting(sender) then
      return "waiting", "opening", text(sender.discharge_until and "discharging" or "forming", label(sender))
    end
    local missing = Gate.power_blocker(sender, duplex and partner or nil)
    if missing then return "bad", "status-no-power", text("no-power-detail", label(missing)) end
    if duplex and Gate.charge(partner) < Gate.charge(record) then sender = partner end
    local percent = math.floor(Gate.charge(sender) * 100)
    local state, rate, eta = Gate.charge_state(sender)
    if state == "no-surplus" then
      return "bad", "status-no-surplus", text("no-surplus-detail", label(sender), percent)
    end
    if state == "stalled" then
      return "waiting", "status-stalled", text("stalled-detail", label(sender), percent, watts(rate))
    end
    if state == "charging" and eta and eta <= 3600 then
      return "waiting", "status-charging", text("charging-rate", label(sender), percent, watts(rate), clock(eta))
    end
    if state == "charging" then
      return "waiting", "status-charging", text("charging-rate-slow", label(sender), percent, watts(rate))
    end
    return "waiting", "status-charging", text("charging-detail", label(sender), percent)
  end
  if Gate.short_of_power(record) or duplex and Gate.short_of_power(partner) then
    return "bad", "low-power", text("status-draining", label(Gate.short_of_power(record) and record or partner))
  end
  if record.railway and not partner.railway then
    return "waiting", "status-open", text("status-open-no-trains")
  end
  local needed = record.energy_needed
  if needed then
    local limit = Gate.travel_limit()
    return needed > limit and "bad" or "waiting", "status-open",
      text(needed > limit and "train-too-heavy" or "train-waits", energy(needed), energy(limit))
  end
  if duplex then return "good", "status-open", text("duplex-detail", signals.I, partner.inbound or 0) end
  return "good", "status-open", text("sending-detail", record.inbound or 0, partner.inbound or 0)
end

---@param view GateView
---@param record StargateRecord
---@param partner StargateRecord?
---@param reason string?
---@param signals table<string,number>
local function refresh_header(view, record, partner, reason, signals)
  local tone, headline, activity = status(record, partner, reason, signals)
  view.bte_stargate_title.caption = text("title", label(record, true))
  view.bte_stargate_name_id.caption = text("gate-id", record.id)
  view.bte_stargate_status_light.sprite = TONES[tone][1]
  local title = view.bte_stargate_status
  title.caption = text(headline)
  title.style = TONES[tone][2]
  title.style.font = "default-large-bold"
  view.bte_stargate_activity.caption = activity
  local route = not record.link and "paired" or record.link.duplex and "two-way-link" or record.passive and "from" or "to"
  view.bte_stargate_route.caption = partner and text(route, label(partner)) or text("unpaired")
  local last = record.last_shutdown
  local history = last and text("stop-" .. last.reason) or text("no-history")
  if last and last.seconds > 0 then history = text("after", history, clock(last.seconds)) end
  view.bte_stargate_last_shutdown.caption = text("last-shutdown", history)

  local progress, time
  if signals.A == 1 then
    if signals.R < 0 then time = text("unlimited", clock(signals.T))
    else
      progress = signals.T / (signals.T + signals.R)
      time = text("remaining", clock(signals.R))
    end
  elseif record.link and partner then
    if record.link.ignition then
      local duration = Gate.opening_ticks()
      local elapsed = game.tick - record.link.ignition
      progress = math.min(1, elapsed / duration)
      time = text("remaining", clock(math.ceil(math.max(0, duration - elapsed) / 60)))
    else
      local sender = record.passive and partner or record
      progress = math.min(Gate.charge(sender), record.link.duplex and Gate.charge(partner) or 1)
    end
  else
    local waiting = record.duplex and partner and Gate.cooldown(partner) > Gate.cooldown(record) and partner or record
    local ticks = Gate.cooldown(waiting)
    if ticks > 0 then
      progress = 1 - ticks / waiting.cooldown
      time = text("cooldown", clock(math.ceil(ticks / 60)))
    end
  end
  view.bte_stargate_progress.visible = progress ~= nil
  if progress then view.bte_stargate_progress.value = progress end
  view.bte_stargate_time.caption = time or ""
end

---@param element LuaGuiElement
---@param name string
---@return LuaGuiElement?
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

---@param target StargateRecord
---@return LocalisedString
local function busy_reason(target)
  local partner = Gate.partner(target)
  if target.link and partner then return text("busy-with", label(target), label(partner)) end
  return text("busy-crossing", label(target))
end

-- Factorio disables a whole drop-down, not individual entries. Mark unavailable gates
-- in the list. They can still be selected; activation waits until they are free.
---@param dropdown LuaGuiElement
---@param record StargateRecord
local function fill_partners(dropdown, record)
  local candidates = Gate.candidates(record)
  local parts, busy = {}, {}
  local selected = 1
  for i = 1, #candidates do
    local other = candidates[i]
    if other.unit_number == record.partner then selected = i + 1 end
    if Gate.locked(other) and not (record.link and Gate.partner(record) == other) then busy[i] = true end
    parts[i] = other.unit_number .. (busy[i] and "!" or "=") .. other.name
  end
  -- Replacing items closes an expanded picker. Only do it when the visible list changed.
  local sig = table.concat(parts, "\n")
  if dropdown.tags.sig ~= sig then
    local items, ids = {text("no-partner")}, {0}
    for i, other in ipairs(candidates) do
      items[i + 1] = busy[i] and text("busy-gate", other.name) or other.name
      ids[i + 1] = other.unit_number
    end
    dropdown.items = items
    dropdown.tags = {ids = ids, sig = sig}
  end
  if dropdown.selected_index ~= selected then dropdown.selected_index = selected end
end

---@param view GateView
---@param side string
---@param record StargateRecord?
local function endpoint(view, side, record)
  local prefix = "bte_stargate_" .. side .. "_"
  view[prefix .. "row"].visible = record ~= nil
  if not record then return end
  local bar, energy = view[prefix .. "charge"], view[prefix .. "energy"]
  local charge, flow = Gate.charge(record), Gate.power_flow(record)
  bar.value = charge
  energy.caption = text("energy-mj", Gate.signals(record).E)
  local planet = record.surface.planet
  local location = planet and planet.prototype.localised_name or record.surface.localised_name
  local gate = location and text("location", label(record), location) or label(record)
  local tip = text("energy-tooltip", gate, math.floor(charge * 100 + 0.5), watts(flow.upkeep),
    watts(flow.charging), watts(flow.leak))
  bar.tooltip, energy.tooltip = tip, tip
end

-- What sending costs from here to the current destination, while the map setting is on.
---@param view GateView
---@param record StargateRecord
---@param partner StargateRecord?
local function travel_cost(view, record, partner)
  local shown = TravelCost.enabled()
  view.bte_stargate_travel_row.visible = shown
  for _, key in ipairs(Circuits.cost_keys) do view["bte_stargate_output_" .. key].visible = shown end
  if not shown then return end
  local label = view.bte_stargate_travel_cost
  if not partner then
    label.caption, label.tooltip = text("travel-unknown"), text("need-partner")
    return
  end
  local rates = TravelCost.rates(record, partner)
  label.caption = text("travel-rate", energy(rates.tonne))
  label.tooltip = text("travel-tooltip", energy(rates.person), energy(rates.wagon),
    text(TravelCost.waits() and "travel-waits" or "travel-risk"))
end

---@param element LuaGuiElement
---@param view GateView
local function index_elements(element, view)
  if element.name ~= "" then
    view[element.name] = element
  end
  for _, child in pairs(element.children) do
    index_elements(child, view)
  end
end

---@param window LuaGuiElement
---@return GateView?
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

---@param a SignalID|PrototypeWithQuality|string|nil
---@param b SignalID?
---@return boolean
local function signals_equal(a, b)
  ---@cast a SignalID?
  if (a == nil) ~= (b == nil) then
    return false
  end
  if not a then
    return true
  end
  ---@cast b -nil
  return (a.type or "item") == (b.type or "item") and a.name == b.name and (a.quality or "normal") == (b.quality or "normal")
end

---@param player LuaPlayer
---@param scroll LuaGuiElement?
local function update_scroll_height(player, scroll)
  if scroll and scroll.valid then
    scroll.style.maximal_height = math.max(200, math.floor(player.display_resolution.height / player.display_scale - PREVIEW_SIZE - 136))
  end
end

local open

-- Syncs a signal picker of the read or address rows and its corner value (blank without one).
---@param view GateView
---@param key string?
---@param signal SignalID?
---@param value number?
local function show_signal(view, key, signal, value)
  local button = view["bte_stargate_signal_" .. key]
  if not signals_equal(button.elem_value, signal) then button.elem_value = signal end
  view["bte_stargate_count_" .. key].caption = signal and value and short_count(value) or ""
end

---@param player LuaPlayer
---@param record StargateRecord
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
  local force, partner = record.entity.force, Gate.partner(record)
  local locked, reason = Gate.locked(record), Gate.blocked(record)
  local duplex = Progression.has(force, "duplex")
  local signals = Gate.signals(record)
  refresh_header(view, record, partner, reason, signals)
  local can_activate = not reason
  view.bte_stargate_activate.enabled = can_activate
  view.bte_stargate_deactivate.enabled = record.link ~= nil and not record.passive
  view.bte_stargate_deactivate.tooltip = record.passive and record.link and text("receiver-cannot-close") or ""
  view.bte_stargate_direction.switch_state = record.duplex and "right" or "left"
  -- A gate left two-way after the setting was turned off can still switch back to one-way.
  view.bte_stargate_direction.enabled = not locked and (duplex or record.duplex == true)
  view.bte_stargate_direction.tooltip = {duplex and "bte-stargate-gui.direction-tip" or "bte-stargate-gui.need-duplex"}
  endpoint(view, "local", record)
  -- The other gate's bank matters only when it sends too.
  local sends_back = record.link and record.link.duplex or not record.link and record.duplex
  endpoint(view, "link", sends_back and partner or nil)
  travel_cost(view, record, partner)
  if view.bte_stargate_keep_charged.state ~= (record.keep_charged == true) then
    view.bte_stargate_keep_charged.state = record.keep_charged == true
  end
  fill_partners(view.bte_stargate_partner, record)
  local selected = Gate.selected(record)
  view.bte_stargate_partner_id.caption = selected and text("gate-id", selected.id) or ""
  local notice = view.bte_stargate_partner_notice
  -- The selected destination's own connection, while it keeps this gate from activating.
  local destination = Gate.selected(record)
  if destination and not record.link and Gate.locked(destination) then
    notice.caption, notice.visible = busy_reason(destination), true
  else
    notice.visible = false
  end
  view.bte_stargate_hazard_box.visible = can_activate and settings.global["bte-stargate-deadly-kawoosh"].value == true
  local circuits = Progression.has(force, "circuit-control")
  view.bte_stargate_circuit_body.visible = circuits
  local target = Gate.address(record)
  local busy = target and not (record.link and target == partner) and Gate.locked(target)
  local wired = circuits and Circuits.wired(record)
  view.bte_stargate_circuit_status.caption = text(not circuits and "locked" or wired and "wired" or "unwired")
  view.bte_stargate_circuit_status.tooltip = not circuits and text("need-circuit") or ""
  view.bte_stargate_circuit_light.sprite = wired and "utility/status_working" or "utility/status_inactive"
  view.bte_stargate_circuit_notice.visible = busy == true
  ---@cast target -nil
  if busy then view.bte_stargate_circuit_notice.caption = busy_reason(target) end
  local addressed = Circuits.addressed(record)
  view.bte_stargate_address_use.enabled = circuits
  if view.bte_stargate_address_use.state ~= addressed then view.bte_stargate_address_use.state = addressed end
  view.bte_stargate_signal_G.enabled = circuits and addressed
  -- Only a signal naming no gate is shown; a valid one already shows as the destination.
  local invalid = not target and record.address and record.address ~= 0
  view.bte_stargate_address.visible = addressed and invalid and true or false
  view.bte_stargate_address.caption = invalid and {"", "[color=#ff5a4a][font=default-bold]",
    text("invalid-id"), "[/font][/color]"} or ""
  show_signal(view, "G", Circuits.signal(record, "G"), Circuits.input(record, Circuits.signal(record, "G")))
  for _, key in ipairs(CONDITIONS) do
    local prefix = "bte_stargate_" .. key .. "_"
    local picker, comparator, field = view[prefix .. "signal"], view[prefix .. "comparator"], view[prefix .. "constant"]
    local condition = record[key] or {}
    local use = view[prefix .. "use"]
    local on = Circuits.uses(record, key)
    use.enabled = circuits
    if use.state ~= on then use.state = on end
    picker.enabled, comparator.enabled, field.enabled = circuits and on, circuits and on, circuits and on
    if not signals_equal(picker.elem_value, condition.first_signal) then picker.elem_value = condition.first_signal end
    view[prefix .. "count"].caption = on and condition.first_signal and short_count(Circuits.input(record, condition.first_signal) or 0) or ""
    local index = COMPARATOR_INDEX[condition.comparator] or 1
    if comparator.selected_index ~= index then comparator.selected_index = index end
    if clamp_constant(field.text) ~= (condition.constant or 0) then field.text = tostring(condition.constant or 0) end
  end
  local reads = Circuits.reads(record)
  view.bte_stargate_read_use.enabled = circuits
  if view.bte_stargate_read_use.state ~= reads then view.bte_stargate_read_use.state = reads end
  for _, key in ipairs(Circuits.keys) do
    view["bte_stargate_signal_" .. key].enabled = circuits and reads
    show_signal(view, key, Circuits.signal(record, key), reads and signals[key] or nil)
  end
  local partner_tip = {"bte-stargate-gui." .. (locked and "transfer-in-progress" or "partner-tooltip")}
  view.bte_stargate_partner.enabled = not locked
  view.bte_stargate_partner.tooltip = partner_tip
  view.bte_stargate_partner_label.tooltip = partner_tip
  local can_rail = Railway.can_enable(force)
  local layout_locked = Railway.layout_locked(record)
  local station_tip = text(layout_locked and "station-busy" or can_rail and "station-tooltip" or "station-locked-tooltip")
  view.bte_stargate_station.enabled = not layout_locked and (can_rail or record.railway ~= nil)
  view.bte_stargate_station.tooltip = station_tip
  view.bte_stargate_station_label.tooltip = station_tip
  local station = view.bte_stargate_station
  -- A double-track layout waiting to be downgraded (Review.update) keeps its entry until it goes.
  local count = (double_mode(record) or record.duplex and Progression.has(force, "double-track")) and 4 or 2
  if #station.items ~= count then
    local items = {{"bte-stargate-gui.station-off"}, {"bte-stargate-gui.station-single"}}
    if count == 4 then items[3], items[4] = {"bte-stargate-gui.station-right"}, {"bte-stargate-gui.station-left"} end
    station.items = items
    for i, mode in ipairs(MODES) do
      if mode == (record.railway or false) and i <= count then station.selected_index = i end
    end
  end
end

---@param player LuaPlayer
local function close(player)
  for _, root in pairs({player.gui.screen, player.gui.relative}) do
    if root[WINDOW] then
      root[WINDOW].destroy()
    end
  end
  storage.open_gui[player.index] = nil
end

---@param parent LuaGuiElement
---@param key string?
local function heading(parent, key)
  parent.add({type = "label", style = "heading_2_label", caption = {"bte-stargate-gui." .. key}})
end

---@param parent LuaGuiElement
---@param name string
---@param width integer
---@return LuaGuiElement
local function detail(parent, name, width)
  local text = parent.add({type = "label", name = "bte_stargate_" .. name})
  text.style.single_line = false
  text.style.maximal_width = width
  return text
end

---@param window LuaGuiElement
---@param entity LuaEntity
local function header(window, entity)
  local frame = window.add({type = "frame", name = "bte_stargate_header", direction = "horizontal",
    style = "inside_shallow_frame_with_padding"})
  frame.style.width = HEADER_WIDTH
  local row = frame.add({type = "flow", direction = "horizontal"})
  row.style.horizontal_spacing = 12
  local preview = row.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  local camera = preview.add({type = "camera", name = "bte_stargate_preview",
    position = {entity.position.x + 1, entity.position.y + 1}, surface_index = entity.surface.index,
    zoom = PREVIEW_SIZE / (32 * 18)})
  camera.style.size = PREVIEW_SIZE
  local main = row.add({type = "flow", direction = "vertical"})
  main.style.width = SUMMARY_WIDTH
  main.style.vertical_spacing = 4
  local status_row = main.add({type = "flow", direction = "horizontal"})
  status_row.style.vertical_align = "center"
  local light = status_row.add({type = "sprite", name = "bte_stargate_status_light"})
  light.style.size = 20
  light.style.stretch_image_to_widget_size = true
  status_row.add({type = "label", name = "bte_stargate_status"})
  status_row.add({type = "empty-widget"}).style.horizontally_stretchable = true
  status_row.add({type = "label", name = "bte_stargate_time", style = "bold_label"})
  detail(main, "activity", SUMMARY_WIDTH)
  main.add({type = "progressbar", name = "bte_stargate_progress", style = "production_progressbar",
    tooltip = text("progress-tooltip")}).style.width = SUMMARY_WIDTH
  main.add({type = "line"})
  detail(main, "route", SUMMARY_WIDTH)
  detail(main, "last_shutdown", SUMMARY_WIDTH).style.font_color = {0.8, 0.8, 0.8}
end

---@param parent LuaGuiElement
local function energy_panel(parent)
  heading(parent, "stored-energy")
  parent.add({type = "checkbox", name = "bte_stargate_keep_charged", state = false,
    caption = text("keep-charged"), tooltip = text("keep-charged-tooltip")})
  for _, side in ipairs({"local", "link"}) do
    local prefix = "bte_stargate_" .. side .. "_"
    local row = parent.add({type = "flow", name = prefix .. "row", direction = "vertical"})
    row.style.vertical_spacing = 2
    local labels = row.add({type = "flow", direction = "horizontal"})
    labels.add({type = "label", caption = text(side == "local" and "this-gate" or "other-gate"),
      tooltip = text("charge-tooltip")})
    labels.add({type = "empty-widget"}).style.horizontally_stretchable = true
    labels.add({type = "label", name = prefix .. "energy", style = "bold_label"})
    row.add({type = "progressbar", name = prefix .. "charge", style = "production_progressbar"}).style.width = WIDTH - 4
  end
  local travel = parent.add({type = "flow", name = "bte_stargate_travel_row", direction = "horizontal"})
  travel.add({type = "label", caption = text("travel-cost")})
  travel.add({type = "empty-widget"}).style.horizontally_stretchable = true
  travel.add({type = "label", name = "bte_stargate_travel_cost", style = "bold_label"})
end

-- Selector and, in station mode, the chosen layout drawn from above with which way trains
-- run on each track. The window is rebuilt when the mode changes (open() / refresh()).
---@param parent LuaGuiElement
---@param record StargateRecord
local function station_panel(parent, record)
  heading(parent, "station")
  local row = parent.add({type = "flow", direction = "horizontal"})
  row.style.vertical_align = "center"
  row.add({type = "label", name = "bte_stargate_station_label", caption = text("station-layout"),
    tooltip = text("station-tooltip")}).style.width = WIDTH - FIELD_WIDTH - 12
  local mode = 1
  for index, value in ipairs(MODES) do
    if value == (record.railway or false) then mode = index end
  end
  row.add({type = "drop-down", name = "bte_stargate_station", selected_index = mode,
    tooltip = text("station-tooltip"), items = {text("station-off"), text("station-single"),
      text("station-right"), text("station-left")}}).style.width = FIELD_WIDTH
  if not record.railway then return end
  local layout = parent.add({type = "flow", name = "bte_stargate_layout", direction = "horizontal"})
  layout.style.horizontal_spacing = 8
  layout.style.vertical_align = "center"
  local frame = layout.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  frame.add({type = "sprite", sprite = "bte-stargate-station-" .. record.railway})
  local explanation = layout.add({type = "label", caption = text("station-" .. record.railway .. "-explanation")})
  explanation.style.single_line = false
  explanation.style.maximal_width = WIDTH - 150 - 10
end

-- A signal picker with the signal's current value in its corner, as on a roboport.
---@param parent LuaGuiElement
---@param name string
---@param count_name string?
---@param tags Tags?
---@return LuaGuiElement
local function signal_button(parent, name, count_name, tags)
  local button = parent.add({type = "choose-elem-button", name = name, elem_type = "signal", tags = tags})
  local corner = button.add({type = "flow", direction = "vertical", ignored_by_interaction = true})
  -- The button's own padding puts the flow's origin inside its frame; 34 keeps the count on it.
  corner.style.size = 34
  corner.style.horizontal_align = "right"
  corner.style.vertical_align = "bottom"
  corner.add({type = "label", name = count_name, style = "bte_stargate_count_label", ignored_by_interaction = true})
  return button
end

-- A label aligned right beside a signal picker, as the roboport's statistics.
---@param parent LuaGuiElement
---@param key string?
---@param caption LocalisedString
---@param tags Tags?
---@return LuaGuiElement
local function signal_row(parent, key, caption, tags)
  local row = parent.add({type = "flow", name = "bte_stargate_output_" .. key, direction = "horizontal"})
  row.style.vertical_align = "center"
  row.style.width = CIRCUIT_WIDTH
  row.add({type = "empty-widget"}).style.horizontally_stretchable = true
  row.add({type = "label", caption = caption})
  signal_button(row, "bte_stargate_signal_" .. key, "bte_stargate_count_" .. key, tags)
  return row
end

---@param parent LuaGuiElement
---@return LuaGuiElement
local function circuit_panel(parent)
  local panel = parent.add({type = "flow", direction = "vertical"})
  panel.style.width = CIRCUIT_WIDTH
  panel.style.vertical_spacing = 8
  local title = panel.add({type = "flow", direction = "horizontal"})
  title.style.vertical_align = "center"
  heading(title, "circuit")
  title.add({type = "empty-widget"}).style.horizontally_stretchable = true
  local light = title.add({type = "sprite", name = "bte_stargate_circuit_light"})
  light.style.size = 14
  light.style.stretch_image_to_widget_size = true
  title.add({type = "label", name = "bte_stargate_circuit_status"})
  local notice = detail(panel, "circuit_notice", CIRCUIT_WIDTH)
  notice.style.font_color = {1, 0.72, 0.4}
  notice.visible = false
  -- Hidden until Circuit control is researched: an unresearched gate reads and writes nothing.
  local body = panel.add({type = "flow", name = "bte_stargate_circuit_body", direction = "vertical"})
  body.style.vertical_spacing = 8
  panel = body
  local address = panel.add({type = "checkbox", name = "bte_stargate_address_use", state = false,
    caption = text("address-use"), tooltip = text("address-tip"), tags = {use = "address"}})
  address.style.font = "default-bold"
  local address_row = signal_row(panel, "G", text("address-signal"), {signal = "G"})
  address_row.style.left_padding, address_row.style.width = 28, CIRCUIT_WIDTH
  local resolved = panel.add({type = "flow", direction = "horizontal"})
  resolved.style.width = CIRCUIT_WIDTH
  resolved.add({type = "empty-widget"}).style.horizontally_stretchable = true
  resolved.add({type = "label", name = "bte_stargate_address"})
  panel.add({type = "line"})
  for _, key in ipairs(CONDITIONS) do
    local prefix = "bte_stargate_" .. key .. "_"
    local tip = {"bte-stargate-gui." .. key .. "-tip"}
    panel.add({type = "checkbox", name = prefix .. "use", state = false,
      caption = {"bte-stargate-gui." .. key .. "-if"}, tooltip = tip, tags = {use = key}}).style.font = "default-bold"
    local row = panel.add({type = "flow", direction = "horizontal"})
    row.style.vertical_align = "center"
    row.style.left_padding = 28
    signal_button(row, prefix .. "signal", prefix .. "count", {key = key}).tooltip = tip
    row.add({type = "drop-down", name = prefix .. "comparator", items = COMPARATORS, selected_index = 1,
      tags = {key = key}, style = "circuit_condition_comparator_dropdown"}).style.width = 62
    row.add({type = "textfield", name = prefix .. "constant", text = "0", numeric = true, allow_negative = true,
      tags = {key = key}}).style.width = 80
  end
  panel.add({type = "line"})
  local read = panel.add({type = "checkbox", name = "bte_stargate_read_use", state = true,
    caption = text("read-use"), tooltip = text("read-tip"), tags = {use = "read"}})
  read.style.font = "default-bold"
  for _, key in ipairs(Circuits.keys) do
    signal_row(panel, key, {"bte-stargate-gui.output-" .. key}, {signal = key})
  end
  return panel
end

---@param player LuaPlayer
---@param record StargateRecord
open = function(player, record)
  close(player)
  local entity = record.entity
  local window = player.gui.screen.add({type = "frame", name = WINDOW, direction = "vertical"})
  window.tags = {layout_version = LAYOUT_VERSION, railway = record.railway or false}
  local titlebar = window.add({type = "flow", direction = "horizontal"})
  titlebar.drag_target = window
  titlebar.add({type = "label", name = "bte_stargate_title", style = "frame_title",
    ignored_by_interaction = true}).style.maximal_width = 650
  local filler = titlebar.add({type = "empty-widget", style = "draggable_space_header",
    ignored_by_interaction = true})
  filler.style.height = 24
  filler.style.horizontally_stretchable = true
  titlebar.add({type = "sprite-button", name = "bte_stargate_close", style = "frame_action_button",
    sprite = "utility/close", tooltip = {"gui.close-instruction"}})

  header(window, entity)
  local shallow = window.add({type = "frame", style = "inside_shallow_frame", direction = "vertical"})
  shallow.style.width = HEADER_WIDTH
  shallow.style.top_margin = 4
  local scroll = shallow.add({type = "scroll-pane", name = "bte_stargate_scroll",
    direction = "vertical", style = "naked_scroll_pane"})
  scroll.horizontal_scroll_policy = "never"
  update_scroll_height(player, scroll)
  local content = scroll.add({type = "flow", direction = "vertical"})
  content.style.padding = 12
  local columns = content.add({type = "flow", direction = "horizontal"})
  columns.style.horizontal_spacing = 12
  local inner = columns.add({type = "flow", direction = "vertical"})
  inner.style.width = WIDTH
  inner.style.vertical_spacing = 6
  columns.add({type = "line", direction = "vertical"})
  circuit_panel(columns)
  heading(inner, "operation")
  local actions = inner.add({type = "flow", direction = "horizontal"})
  for _, key in ipairs(CONDITIONS) do
    actions.add({type = "button", name = "bte_stargate_" .. key, caption = {"bte-stargate-gui." .. key},
      style = key == "activate" and "green_button" or "red_button"}).style.width = 184
  end
  local hazard_box = inner.add({type = "frame", name = "bte_stargate_hazard_box",
    direction = "vertical", style = "deep_frame_in_shallow_frame"})
  hazard_box.style.width = 376
  hazard_box.style.top_margin = 2
  -- Without resize_to_sprite = false and stretch_image_to_widget_size, a sprite draws at its raw
  -- pixel width and stops short of the frame edge when custom-ui-scale > 1.
  local top_stripe = hazard_box.add({type = "sprite", sprite = "bte-stargate-hazard-stripe",
    resize_to_sprite = false})
  top_stripe.style.width = 376
  top_stripe.style.height = 6
  top_stripe.style.stretch_image_to_widget_size = true
  local warning = hazard_box.add({type = "flow", direction = "horizontal"})
  warning.style.vertical_align = "center"
  warning.style.horizontal_spacing = 10
  warning.style.top_padding = 6
  warning.style.bottom_padding = 6
  warning.style.left_padding = 10
  warning.style.right_padding = 10
  local danger = warning.add({type = "sprite", sprite = "utility/warning_icon"})
  danger.style.size = 32
  danger.style.stretch_image_to_widget_size = true
  local warning_copy = warning.add({type = "flow", direction = "vertical"})
  warning_copy.style.vertical_spacing = 2
  local warning_title = warning_copy.add({type = "label", name = "bte_stargate_hazard_title",
    caption = text("hazard-title")})
  warning_title.style.font = "default-bold"
  warning_title.style.font_color = {0.98, 0.78, 0.14}
  local warning_text = detail(warning_copy, "hazard", 312)
  warning_text.caption = text("hazard-tip")
  warning_text.style.font_color = {0.9, 0.87, 0.8}
  local bottom_stripe = hazard_box.add({type = "sprite", sprite = "bte-stargate-hazard-stripe",
    resize_to_sprite = false})
  bottom_stripe.style.width = 376
  bottom_stripe.style.height = 6
  bottom_stripe.style.stretch_image_to_widget_size = true
  local grid = inner.add({type = "table", column_count = 2})
  grid.style.vertical_spacing = 6
  grid.style.top_margin = 8
  local notice = detail(inner, "partner_notice", WIDTH)
  notice.style.font_color = {1, 0.72, 0.4}
  notice.visible = false
  inner.add({type = "line"})
  energy_panel(inner)
  grid.add({type = "label", caption = {"bte-stargate-gui.name"}})
  local name_cell = grid.add({type = "flow", direction = "horizontal"})
  name_cell.style.vertical_align = "center"
  name_cell.style.width = FIELD_WIDTH
  name_cell.add({type = "textfield", name = "bte_stargate_name", text = record.name}).style.width = FIELD_WIDTH - 70
  name_cell.add({type = "empty-widget"}).style.horizontally_stretchable = true
  name_cell.add({type = "label", name = "bte_stargate_name_id", style = "bold_label"})
  grid.add({type = "label", caption = text("direction"), tooltip = text("direction-tip")})
  grid.add({type = "switch", name = "bte_stargate_direction", left_label_caption = text("one"),
    right_label_caption = text("two"), switch_state = "left"})
  grid.add({type = "label", name = "bte_stargate_partner_label", caption = {"bte-stargate-gui.partner"},
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  local cell = grid.add({type = "flow", direction = "horizontal"})
  cell.style.vertical_align = "center"
  cell.style.width = FIELD_WIDTH
  local partner = cell.add({type = "drop-down", name = "bte_stargate_partner",
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  partner.style.width = FIELD_WIDTH - 70
  cell.add({type = "empty-widget"}).style.horizontally_stretchable = true
  cell.add({type = "label", name = "bte_stargate_partner_id", style = "bold_label"})
  inner.add({type = "line"})
  station_panel(inner, record)

  storage.open_gui[player.index] = entity.unit_number
  window.force_auto_center()
  player.opened = window
  refresh(player, record)
end

---@param player_index integer
---@return StargateRecord?
local function shown(player_index)
  local id = storage.open_gui[player_index]
  return id and Gate.get(id)
end

-- Writes the circuit condition from a signal, comparator index, and constant text.
---@param record StargateRecord
---@param signal SignalID?
---@param comparator_index integer
---@param constant_text string
---@param key string?
function Gui.write_condition_values(record, signal, comparator_index, constant_text, key)
  if not Progression.has(record.entity.force, "circuit-control") then return end
  record[key or "activate"] = {
    first_signal = signal,
    comparator = COMPARATORS[comparator_index] or "<",
    constant = clamp_constant(constant_text)
  }
end

-- Switches the gate's activation or deactivation condition on or off, keeping its settings.
---@param record StargateRecord
---@param key string?
---@param on boolean
function Gui.use_condition(record, key, on)
  if not Progression.has(record.entity.force, "circuit-control") then return end
  record[key .. "_on"] = on == true
end

-- Writes the circuit condition from the window's signal, comparator, and constant.
---@param window LuaGuiElement?
---@param record StargateRecord
---@param key string?
local function write_condition(window, record, key)
  local prefix = "bte_stargate_" .. key .. "_"
  ---@cast window -nil
  local picker = find(window, prefix .. "signal")
  ---@cast picker GateControl
  Gui.write_condition_values(
    record,
    picker.elem_value,
    find(window, prefix .. "comparator").selected_index,
    find(window, prefix .. "constant").text, key
  )
end

---@param element LuaGuiElement
---@return boolean?
local function owned(element)
  return element and element.valid and element.get_mod() == "bte-stargate"
end

---@param event {entity:LuaEntity?,player_index:integer}
function Gui.on_opened(event)
  local entity = event.entity
  if not (entity and entity.valid and (entity.name == GATE or entity.name == STATION)) then
    return
  end
  local player = game.players[event.player_index]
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

---@param event EventData.on_gui_closed
function Gui.on_closed(event)
  local player = game.players[event.player_index]
  if event.element and event.element.valid and event.element.name == WINDOW then
    close(player)
  elseif event.entity and event.entity.valid and event.entity.name == STATION and player.gui.relative[WINDOW] then
    close(player)
  end
end

---@param event EventData.on_player_changed_surface
function Gui.on_surface_changed(event)
  local player = game.players[event.player_index]
  if not (player and window_of(player)) then
    return
  end
  local record = shown(event.player_index)
  if not record or player.surface_index ~= record.entity.surface_index then
    close(player)
  end
end

---@param event EventData.on_player_controller_changed
function Gui.on_controller_changed(event)
  local player = game.players[event.player_index]
  if player and player.controller_type == defines.controllers.cutscene and window_of(player) then
    close(player)
  end
end

---@param event EventData.on_player_display_resolution_changed|EventData.on_player_display_scale_changed
function Gui.on_display_changed(event)
  local player = game.players[event.player_index]
  local window = player and window_of(player)
  if window then
    update_scroll_height(player, find(window, "bte_stargate_scroll"))
    window.force_auto_center()
  end
end

---@param event EventData.on_gui_click
function Gui.on_click(event)
  if not owned(event.element) then return end
  local player = game.players[event.player_index]
  local record = shown(event.player_index)
  local name = event.element.name
  if name == "bte_stargate_close" then
    close(player)
    player.opened = nil
  elseif record and (name == "bte_stargate_activate" or name == "bte_stargate_deactivate") then
    local ok, reason = Gate.set_enabled(record, name == "bte_stargate_activate")
    ---@cast reason -nil
    if not ok then player.create_local_flying_text({text = reason, create_at_cursor = true}) end
    Gui.update()
  end
end

---@param event EventData.on_gui_text_changed
function Gui.on_text_changed(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  if element.name == "bte_stargate_name" then
    Gate.set_name(record, element.text)
  elseif element.tags.key then
    write_condition(window_of(game.players[event.player_index]), record, element.tags.key)
  end
end

---@param event EventData.on_gui_confirmed
function Gui.on_confirmed(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if record and element.tags.key then
    local clamped = clamp_constant(element.text)
    element.text = tostring(clamped)
    write_condition(window_of(game.players[event.player_index]), record, element.tags.key)
  end
end

---@param event EventData.on_gui_selection_state_changed
function Gui.on_selection_changed(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  local player = game.players[event.player_index]
  if element.name == "bte_stargate_partner" then
    local id = element.tags.ids[element.selected_index]
    local target = id ~= 0 and Gate.get(id) or nil
    -- A disappearing destination must never be mistaken for the explicit None item.
    local ok, reason
    if id == 0 or target then ok, reason = Gate.pair(record, target) end
    if not ok then
      player.create_local_flying_text({text = reason or text("invalid"), create_at_cursor = true})
      player.play_sound({path = "utility/cannot_build"})
    end
    refresh(player, record)
  elseif element.name == "bte_stargate_station" then
    local ok, reason = Railway.set_mode(record, MODES[element.selected_index] or nil)
    if ok then
      open(player, record)
    else
      ---@cast reason -nil
      player.create_local_flying_text({text = reason, create_at_cursor = true})
      player.play_sound({path = "utility/cannot_build"})
      for index, value in ipairs(MODES) do
        if value == (record.railway or false) then
          element.selected_index = index
        end
      end
    end
  elseif element.tags.key then
    write_condition(window_of(player), record, element.tags.key)
  end
end

---@param event EventData.on_gui_elem_changed
function Gui.on_elem_changed(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if record and element.tags.key then
    write_condition(window_of(game.players[event.player_index]), record, element.tags.key)
  elseif record and element.tags.signal and Progression.has(record.entity.force, "circuit-control") then
    Circuits.set_signal(record, element.tags.signal, element.elem_value)
  end
  -- Show the new signal's count at once rather than on the next periodic refresh.
  if record then refresh(game.players[event.player_index], record) end
end

---@param event EventData.on_gui_checked_state_changed
---@return nil
function Gui.on_checked(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  local player = game.players[event.player_index]
  local circuits = Progression.has(record.entity.force, "circuit-control")
  if element.name == "bte_stargate_keep_charged" then
    Gate.set_keep_charged(record, element.state)
  elseif element.tags.use == "address" then
    if circuits then record.address_on = element.state end
  elseif element.tags.use == "read" then
    if not circuits then return refresh(player, record) end
    record.read_on = element.state
  elseif element.tags.use then
    Gui.use_condition(record, element.tags.use, element.state)
  end
  refresh(player, record)
end

---@param event EventData.on_gui_switch_state_changed
function Gui.on_switch(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if record and element.name == "bte_stargate_direction" then
    local ok, reason = Gate.direction(record, element.switch_state == "right")
    ---@cast reason -nil
    if not ok then game.players[event.player_index].create_local_flying_text({text = reason, create_at_cursor = true}) end
    refresh(game.players[event.player_index], record)
  end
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
