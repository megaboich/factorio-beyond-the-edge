-- The window owns these pickers and their tags. Other choose-element buttons
-- may hold a prototype name rather than a signal.
---@class GateControl : LuaGuiElement
---@field elem_value SignalID?
---@field tags {key:string,signal:string,use:string,networks:"input"|"output",color:"red"|"green",ids:integer[]}

---@alias GateView table<string,LuaGuiElement>

-- Paired gate controls and circuit readbacks. One window per player; storage.open_gui[player_index]
-- is the local gate. All edits go through the same checks as the simulation.
-- A gate's station is a hidden train stop that trains never stop at, so its train stop window is never
-- shown: opening the station (from the map or a train's schedule) opens this window instead.
local Gate = require("scripts.gate")
local Railway = require("scripts.railway")
local Progression = require("scripts.progression")
local Circuits = require("scripts.circuits")
local CircuitSignals = require("scripts.circuit_signals")
local CircuitGui = require("scripts.circuit_gui")
local CircuitPicker = require("scripts.circuit_picker")
local TravelCost = require("scripts.travel_cost")
local Buildings = require("scripts.buildings")

local Gui = {}

local WINDOW = "bte_stargate_window"
local LAYOUT_VERSION = 25
local STATION = "bte-stargate-station"
-- The station-mode choices, in the drop-down's order; nil is off.
local MODES = {false, "single", "right", "left"}
-- The header stays visible when the lower controls need to scroll.
-- The preview is as large as the Warp Drive window's, so both headers have the same height. It shows
-- the gate's 14 tiles and the towers' tops, which reach over the footprint's north edge.
local PREVIEW_SIZE, PREVIEW_TILES, PREVIEW_CENTER_Y = 156, 14.6, 0.7
-- The left panel's padding and a scrollbar.
local PANEL_MARGIN = 36
local LABEL_WIDTH, LABEL_GAP = 102, 8
local BUTTON_GAP = 8
-- The panels' height. The reserved part is the title, the header, and a margin.
local PAGE_HEIGHT_MIN, PAGE_HEIGHT_MAX, PAGE_HEIGHT_RESERVED = 240, 680, 270
-- Without the circuit panel the left one sets the height: its fixed controls, then what else is shown.
local CONTROLS_HEIGHT, HAZARD_HEIGHT, STATION_HEIGHT, TRACKS_HEIGHT, TRAVEL_HEIGHT = 310, 90, 80, 170, 28
local CIRCUIT_WIDTH = CircuitGui.WIDTH
---@type CircuitGuiConfig
local CIRCUIT = {prefix = "bte_stargate_"}

local REQUIRED_ELEMENTS = {
  "bte_stargate_status_light", "bte_stargate_status", "bte_stargate_body",
  "bte_stargate_activate", "bte_stargate_deactivate", "bte_stargate_keep_charged",
  "bte_stargate_direction_label", "bte_stargate_direction",
  "bte_stargate_title", "bte_stargate_time", "bte_stargate_preview",
  "bte_stargate_activity", "bte_stargate_facts_line", "bte_stargate_route_label", "bte_stargate_route", "bte_stargate_transit_label",
  "bte_stargate_transit", "bte_stargate_last_shutdown_label", "bte_stargate_last_shutdown",
  "bte_stargate_partner_notice", "bte_stargate_address", "bte_stargate_right_frame",
  "bte_stargate_circuit_notice",
  "bte_stargate_name", "bte_stargate_partner_label", "bte_stargate_partner", "bte_stargate_partner_id",
  "bte_stargate_name_id", "bte_stargate_address_use", "bte_stargate_read_use", "bte_stargate_signal_G", "bte_stargate_count_G",
  "bte_stargate_station_section", "bte_stargate_station_label", "bte_stargate_station",
  "bte_stargate_hazard_box", "bte_stargate_hazard",
  "bte_stargate_travel_row", "bte_stargate_travel_cost", "bte_stargate_signal_M_row"
}
for _, side in ipairs({"local", "link"}) do
  for _, part in ipairs({"row", "charge", "energy"}) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_" .. side .. "_" .. part
  end
end
for _, name in ipairs(CircuitGui.network_elements(CIRCUIT)) do
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = name
end
local CONDITIONS = {"activate", "deactivate"}
for _, key in ipairs(CONDITIONS) do
  for _, name in ipairs(CircuitGui.condition_elements(CIRCUIT, key)) do
    REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = name
  end
end
for _, key in ipairs(Circuits.keys) do
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_signal_" .. key
  REQUIRED_ELEMENTS[#REQUIRED_ELEMENTS + 1] = "bte_stargate_count_" .. key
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

-- A gate's name as every caption shows it: cyan and bold. The destination drop-down lists plain names.
-- `colour_only` keeps the caption's own font, for the header's large bold line.
---@param r StargateRecord
---@param colour_only boolean?
---@return string
local function label(r, colour_only)
  if colour_only then return "[color=#5ee0ff]" .. r.name .. "[/color]" end
  return "[font=default-bold][color=#5ee0ff]" .. r.name .. "[/color][/font]"
end

-- The name of the force that owns `other`, and whether it is hostile, unless it is `record`'s own.
---@param record StargateRecord
---@param other StargateRecord
---@return string?,boolean?
local function foreign(record, other)
  local mine, theirs = record.entity.force, other.entity.force
  if mine.index == theirs.index then return end
  return theirs.name, mine.is_enemy(theirs) or theirs.is_enemy(mine)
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

-- `name` followed by the force that owns the gate, red if it is hostile, unless it is `record`'s own.
---@param record StargateRecord
---@param other StargateRecord
---@param name string
---@return LocalisedString
local function owned_name(record, other, name)
  local force, hostile = foreign(record, other)
  return force and text("owned-gate", name, force, hostile and "#ff6a5a" or "#8fd18f") or name
end

---@param record StargateRecord
---@return boolean
local function double_mode(record)
  return record.railway == "right" or record.railway == "left"
end

-- Whether the window has the circuit panel. Without a wire, none of its settings has an effect.
---@param record StargateRecord
---@return boolean
local function has_circuits(record)
  return Progression.has(record.entity.force, "circuit-control") and Circuits.wired(record) == true
end

-- The research and the wire that decide which parts the window has. The window is rebuilt when this changes.
---@param record StargateRecord
---@return string
local function features(record)
  local force = record.entity.force
  local circuits = has_circuits(record) and "circuits " or Progression.has(force, "circuit-control") and "unwired " or ""
  return circuits .. (Progression.has(force, "duplex") and "two-way" or "")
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
---@return string,string,LocalisedString
local function status(record, partner, reason)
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
    return "good", "status-receiving", text("receive-" .. phase)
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
    local state, rate = Gate.charge_state(sender)
    if state == "no-surplus" then
      return "bad", "status-no-surplus", text("no-surplus-detail", label(sender), percent)
    end
    if state == "stalled" then
      return "waiting", "status-stalled", text("stalled-detail", label(sender), percent, watts(rate))
    end
    if state == "charging" then
      return "waiting", "status-charging", text("charging-rate", label(sender), percent, watts(rate))
    end
    return "waiting", "status-charging", text("charging-detail", label(sender), percent)
  end
  if Gate.short_of_power(record) or duplex and Gate.short_of_power(partner) then
    return "bad", "low-power", text("status-draining", label(Gate.short_of_power(record) and record or partner))
  end
  if record.railway and not partner.railway then
    return "waiting", "status-open", text("status-open-no-trains")
  end
  local train, joules = Railway.travel_need(record)
  if train == "waits" then
    if joules > Gate.full_charge() then return "bad", "status-open", text("train-too-heavy", energy(joules)) end
    return "waiting", "status-open", text("train-waits", energy(joules))
  elseif train then
    return "good", "status-open", text("train-" .. train, energy(joules))
  end
  if duplex then return "good", "status-open", text("duplex-detail") end
  return "good", "status-open", text("sending-detail")
end

-- The time beside the state, worded by what happens when it runs out.
---@param record StargateRecord
---@param partner StargateRecord?
---@param headline string
---@return LocalisedString?
local function countdown(record, partner, headline)
  local link = record.link
  if link and link.opened then
    local elapsed = math.floor((game.tick - link.opened) / 60)
    if not link.limit then return text("open-for", clock(elapsed)) end
    return text("closes-in", clock(math.max(0, link.limit / 60 - elapsed)))
  elseif record.link and record.link.ignition then
    return text("opens-in", clock(math.ceil(math.max(0, Gate.opening_ticks() - (game.tick - record.link.ignition)) / 60)))
  elseif headline == "status-charging" and partner then
    -- The gate that status() names: the sender, or the emptier of two.
    local sender = record.passive and partner or record
    if record.duplex and Gate.charge(partner) < Gate.charge(record) then sender = partner end
    local _, _, eta = Gate.charge_state(sender)
    if eta and eta <= 3600 then return text("charged-in", clock(eta)) end
  elseif headline == "cooling" then
    local ticks = math.max(Gate.cooldown(record), record.duplex and partner and Gate.cooldown(partner) or 0)
    return text("ready-in", clock(math.ceil(ticks / 60)))
  end
end

-- A row of the header: what it is, and its value.
---@param view GateView
---@param key string
---@param visible boolean
---@param caption LocalisedString
---@param value LocalisedString
local function fact(view, key, visible, caption, value)
  local name, element = view["bte_stargate_" .. key .. "_label"], view["bte_stargate_" .. key]
  name.visible, element.visible = visible, visible
  name.caption, element.caption = caption, value
end

---@param view GateView
---@param record StargateRecord
---@param partner StargateRecord?
---@param reason string?
local function refresh_header(view, record, partner, reason)
  local tone, headline, activity = status(record, partner, reason)
  view.bte_stargate_title.caption = text("title", label(record, true))
  view.bte_stargate_name_id.caption = text("gate-id", record.id)
  view.bte_stargate_status_light.sprite = TONES[tone][1]
  local title = view.bte_stargate_status
  title.caption = text(headline)
  title.style = TONES[tone][2]
  title.style.font = "default-large-bold"
  view.bte_stargate_activity.caption = activity
  view.bte_stargate_time.caption = countdown(record, partner, headline) or ""

  local link = record.link
  local route = link and (link.duplex and "two-way-with" or record.passive and "receiving-from") or "sending-to"
  fact(view, "route", link ~= nil and partner ~= nil, text(route), partner and owned_name(record, partner, label(partner)) or "")
  local traveling = link ~= nil and link.opened ~= nil or (record.inbound or 0) > 0
  local incoming, outgoing = record.inbound or 0, link and partner and partner.inbound or 0
  local traffic = link and link.duplex and "transit-both" or link and not record.passive and "transit-out" or "transit-in"
  fact(view, "transit", traveling, text("in-transit"), text(traffic, incoming, outgoing))
  -- How an earlier connection ended says nothing about the current one.
  local last = not link and record.last_shutdown
  local history = last and text("stop-" .. last.reason) or ""
  if last and last.seconds > 0 then history = text("after", history, clock(last.seconds)) end
  fact(view, "last_shutdown", last ~= nil and last ~= false, text("last-shutdown"), history)
  view.bte_stargate_facts_line.visible = link ~= nil or traveling or record.last_shutdown ~= nil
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

-- Factorio disables a whole drop-down, not individual entries. Mark unavailable gates and those of
-- other forces in the list. They can still be selected; activation waits until a busy one is free.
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
    local force, hostile = foreign(record, other)
    parts[i] = other.unit_number .. (busy[i] and "!" or "=") .. other.name
      .. (force and (hostile and "\t!" or "\t=") .. force or "")
  end
  -- Replacing items closes an expanded picker. Only do it when the visible list changed.
  local sig = table.concat(parts, "\n")
  if dropdown.tags.sig ~= sig then
    local items, ids = {text("no-partner")}, {0}
    for i, other in ipairs(candidates) do
      local caption = owned_name(record, other, other.name)
      items[i + 1] = busy[i] and text("busy-gate", caption) or caption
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
  view.bte_stargate_travel_row.visible, view.bte_stargate_signal_M_row.visible = shown, shown
  if not shown then return end
  view.bte_stargate_travel_cost.caption = partner and text("travel-rate", energy(TravelCost.per_tonne(record, partner)))
    or text("no-partner")
end

-- The panels stretch to the body, so the body needs an exact height: with only a maximum, they collapse.
-- Each panel scrolls by itself when its content is taller.
---@param player LuaPlayer
---@param body LuaGuiElement?
---@param record StargateRecord
local function update_body_height(player, body, record)
  if not body then return end
  local available = math.floor(player.display_resolution.height / player.display_scale - PAGE_HEIGHT_RESERVED)
  local wanted, force = PAGE_HEIGHT_MAX, record.entity.force
  if not has_circuits(record) then
    wanted = CONTROLS_HEIGHT + (settings.global["bte-stargate-deadly-kawoosh"].value and HAZARD_HEIGHT or 0)
      + ((Railway.can_enable(force) or record.railway) and STATION_HEIGHT or 0) + (record.railway and TRACKS_HEIGHT or 0)
      + (TravelCost.enabled() and TRAVEL_HEIGHT or 0)
  end
  body.style.height = math.max(PAGE_HEIGHT_MIN, math.min(PAGE_HEIGHT_MAX, wanted, available))
end

local open

---@param player LuaPlayer
---@param record StargateRecord
local function refresh(player, record)
  local window = window_of(player)
  if not window then
    return
  end
  local view = CircuitGui.view(window, LAYOUT_VERSION, REQUIRED_ELEMENTS)
  if not view or window.tags.railway ~= (record.railway or false) or window.tags.features ~= features(record) then
    open(player, record)
    return
  end
  update_body_height(player, view.bte_stargate_body, record)
  -- Sync controls that may change externally (another player, copy-paste, or partner loss).
  local name = view.bte_stargate_name
  if name.text ~= record.name then
    name.text = record.name
  end
  local force, partner = record.entity.force, Gate.partner(record)
  local locked, reason = Gate.locked(record), Gate.blocked(record)
  local duplex = Progression.has(force, "duplex")
  local signals = Gate.signals(record)
  refresh_header(view, record, partner, reason)
  local can_activate = not reason
  view.bte_stargate_activate.enabled = can_activate
  view.bte_stargate_deactivate.enabled = record.link ~= nil and not record.passive
  view.bte_stargate_deactivate.tooltip = record.passive and record.link and text("receiver-cannot-close") or ""
  view.bte_stargate_direction.switch_state = record.duplex and "right" or "left"
  -- Without two-way travel there is nothing to choose. A gate left two-way after the setting was
  -- turned off can still switch back to one-way.
  local directions = duplex or record.duplex == true
  view.bte_stargate_direction_label.visible, view.bte_stargate_direction.visible = directions, directions
  view.bte_stargate_direction.enabled = not locked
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
  local owner, hostile
  if destination then owner, hostile = foreign(record, destination) end
  if destination and not record.link and Gate.locked(destination) then
    notice.caption, notice.visible = busy_reason(destination), true
  elseif destination and owner then
    -- A warning only: the gate can still activate.
    notice.caption, notice.visible = text(hostile and "hostile-gate" or "other-force-gate", label(destination), owner), true
  else
    notice.visible = false
  end
  view.bte_stargate_hazard_box.visible = can_activate and settings.global["bte-stargate-deadly-kawoosh"].value == true
  local circuits = Progression.has(force, "circuit-control")
  local target = Gate.address(record)
  local busy = target and not (record.link and target == partner) and Gate.locked(target)
  local wired = circuits and Circuits.wired(record)
  CircuitGui.show_wires(view, CIRCUIT, record.entity, record.publisher)
  view.bte_stargate_circuit_notice.visible = busy == true
  ---@cast target -nil
  if busy then view.bte_stargate_circuit_notice.caption = busy_reason(target) end
  CircuitGui.show_networks(view, CIRCUIT, "input", record.input_networks, circuits)
  CircuitGui.show_networks(view, CIRCUIT, "output", record.output_networks, circuits)
  local addressed = Circuits.addressed(record)
  CircuitGui.show_switch(view, "bte_stargate_address_use", addressed, circuits)
  -- Only an ID of no gate is shown. A valid one already shows as the destination, and 0 selects none.
  local invalid = not target and record.address and record.address ~= 0
  view.bte_stargate_address.visible = addressed and invalid and true or false
  view.bte_stargate_address.caption = invalid and {"", "[color=#ff5a4a][font=default-bold]",
    text("invalid-id"), "[/font][/color]"} or ""
  local address = Circuits.signal(record, "G")
  CircuitGui.show_signal(view, CIRCUIT, "G", address, Circuits.input(record, address), circuits and addressed)
  ---@param signal SignalID
  ---@return number?
  local function read(signal) return Circuits.input(record, signal) end
  for _, key in ipairs(CONDITIONS) do
    CircuitGui.show_condition(view, CIRCUIT, key, record[key] or {}, read, Circuits.uses(record, key), circuits)
  end
  local reads = Circuits.reads(record)
  CircuitGui.show_switch(view, "bte_stargate_read_use", reads, circuits)
  for _, key in ipairs(Circuits.keys) do
    CircuitGui.show_signal(view, CIRCUIT, key, Circuits.signal(record, key), reads and signals[key] or nil, circuits and reads)
  end
  -- A choice by hand would last only until the next poll.
  local by_signal = circuits and wired and addressed and record.address ~= nil
  local partner_tip = {"bte-stargate-gui." .. (locked and "transfer-in-progress" or by_signal and "partner-by-signal" or "partner-tooltip")}
  view.bte_stargate_partner.enabled = not (locked or by_signal)
  view.bte_stargate_partner.tooltip = partner_tip
  view.bte_stargate_partner_label.tooltip = partner_tip
  local can_rail = Railway.can_enable(force)
  local layout_locked = Railway.layout_locked(record)
  local station_tip = text(layout_locked and "station-busy" or "station-tooltip")
  view.bte_stargate_station_section.visible = can_rail or record.railway ~= nil
  view.bte_stargate_station.enabled = not layout_locked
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
  CircuitGui.forget(player.index)
  CircuitPicker.close(player, CIRCUIT)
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

-- A camera's zoom counts screen pixels, 32 to a tile, while its size follows the UI scale.
---@param player LuaPlayer
---@return number
local function preview_zoom(player)
  return PREVIEW_SIZE * player.display_scale / (32 * PREVIEW_TILES)
end

---@param player LuaPlayer
---@param window LuaGuiElement
---@param entity LuaEntity
---@param width integer
---@param unwired boolean
local function header(player, window, entity, width, unwired)
  local summary = width - PREVIEW_SIZE - 44
  local frame = window.add({type = "frame", name = "bte_stargate_header", direction = "horizontal",
    style = "inside_shallow_frame_with_padding"})
  frame.style.width = width
  local row = frame.add({type = "flow", direction = "horizontal"})
  row.style.horizontal_spacing = 12
  local preview = row.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  local camera = preview.add({type = "camera", name = "bte_stargate_preview",
    position = {entity.position.x + 1, entity.position.y + PREVIEW_CENTER_Y}, surface_index = entity.surface.index,
    zoom = preview_zoom(player)})
  camera.style.size = PREVIEW_SIZE
  local main = row.add({type = "flow", direction = "vertical"})
  main.style.width = summary
  main.style.minimal_height = PREVIEW_SIZE
  main.style.vertical_spacing = 4
  local status_row = main.add({type = "flow", direction = "horizontal"})
  status_row.style.vertical_align = "center"
  local light = status_row.add({type = "sprite", name = "bte_stargate_status_light"})
  light.style.size = 20
  light.style.stretch_image_to_widget_size = true
  status_row.add({type = "label", name = "bte_stargate_status"})
  status_row.add({type = "empty-widget"}).style.horizontally_stretchable = true
  status_row.add({type = "label", name = "bte_stargate_time", style = "bold_label"})
  detail(main, "activity", summary)
  main.add({type = "line", name = "bte_stargate_facts_line"})
  local facts = main.add({type = "table", column_count = 2})
  facts.style.horizontal_spacing = 12
  facts.style.vertical_spacing = 4
  for _, key in ipairs({"route", "transit", "last_shutdown"}) do
    facts.add({type = "label", name = "bte_stargate_" .. key .. "_label"}).style.font_color = {0.7, 0.7, 0.7}
    detail(facts, key, summary - 120)
  end
  if unwired then CircuitGui.unwired(main, CIRCUIT, text("unwired"), text("unwired-tip")) end
end

---@param parent LuaGuiElement
---@param width integer
local function energy_panel(parent, width)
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
    row.add({type = "progressbar", name = prefix .. "charge", style = "production_progressbar"}).style.width = width
  end
  local travel = parent.add({type = "flow", name = "bte_stargate_travel_row", direction = "horizontal"})
  travel.add({type = "label", caption = {"", text("travel-cost"), " [img=info]"}, tooltip = text("travel-tooltip")})
  travel.add({type = "empty-widget"}).style.horizontally_stretchable = true
  travel.add({type = "label", name = "bte_stargate_travel_cost", style = "bold_label", tooltip = text("travel-tooltip")})
end

-- Selector and, in station mode, the chosen layout drawn from above with which way trains
-- run on each track. The window is rebuilt when the mode changes (open() / refresh()).
---@param parent LuaGuiElement
---@param record StargateRecord
---@param width integer
local function station_panel(parent, record, width)
  parent = parent.add({type = "flow", name = "bte_stargate_station_section", direction = "vertical"})
  parent.style.vertical_spacing = 6
  parent.add({type = "line"})
  heading(parent, "station")
  local row = parent.add({type = "flow", direction = "horizontal"})
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = LABEL_GAP
  row.add({type = "label", name = "bte_stargate_station_label", caption = text("station-layout"),
    tooltip = text("station-tooltip")}).style.width = LABEL_WIDTH
  local mode = 1
  for index, value in ipairs(MODES) do
    if value == (record.railway or false) then mode = index end
  end
  row.add({type = "drop-down", name = "bte_stargate_station", selected_index = mode,
    tooltip = text("station-tooltip"), items = {text("station-off"), text("station-single"),
      text("station-right"), text("station-left")}}).style.width = width - LABEL_WIDTH - LABEL_GAP
  if not record.railway then return end
  local layout = parent.add({type = "flow", name = "bte_stargate_layout", direction = "horizontal"})
  layout.style.horizontal_spacing = 8
  layout.style.vertical_align = "center"
  local frame = layout.add({type = "frame", style = "deep_frame_in_shallow_frame"})
  frame.add({type = "sprite", sprite = "bte-stargate-station-" .. record.railway})
  local one_way = record.railway == "single" and not record.duplex and not Progression.has(record.entity.force, "duplex")
  local explanation = layout.add({type = "label",
    caption = text("station-" .. record.railway .. (one_way and "-one-way" or "") .. "-explanation")})
  explanation.style.single_line = false
  explanation.style.maximal_width = width - 150 - 10
end

---@param panel LuaGuiElement
local function circuit_panel(panel)
  CircuitGui.heading(panel, CIRCUIT)
  local notice = detail(panel, "circuit_notice", CIRCUIT_WIDTH)
  notice.style.font_color = {1, 0.72, 0.4}
  notice.visible = false
  local input = CircuitGui.section(panel, CIRCUIT, "input")
  CircuitGui.switch(input, "bte_stargate_address_use",
    {caption = text("address-use"), tooltip = text("address-tip"), tags = {use = "address"}})
  local address_row = CircuitGui.signal_row(input, CIRCUIT, "G", {caption = text("address-signal"), tags = {signal = "G"}})
  address_row.style.left_padding = 28
  local resolved = input.add({type = "flow", direction = "horizontal"})
  resolved.style.width = CIRCUIT_WIDTH
  resolved.add({type = "empty-widget"}).style.horizontally_stretchable = true
  resolved.add({type = "label", name = "bte_stargate_address"})
  input.add({type = "line"})
  for _, key in ipairs(CONDITIONS) do
    CircuitGui.condition(input, CIRCUIT, key, {caption = text(key .. "-if"), tooltip = text(key .. "-tip"), tags = {key = key}})
  end
  local output = CircuitGui.section(panel, CIRCUIT, "output")
  CircuitGui.switch(output, "bte_stargate_read_use",
    {caption = text("read-use"), tooltip = text("read-tip"), tags = {use = "read"}})
  for _, key in ipairs(Circuits.keys) do
    CircuitGui.signal_row(output, CIRCUIT, key, {caption = text("output-" .. key), tags = {signal = key}})
  end
end

---@param player LuaPlayer
---@param record StargateRecord
open = function(player, record)
  local entity = record.entity
  local place = storage.open_gui[player.index] == record.unit_number and CircuitGui.placed(window_of(player), CIRCUIT) or nil
  close(player)
  -- Without Circuit control or a wire, the gate reads and writes nothing, and the window has no circuit panel.
  local circuits = has_circuits(record)
  local width = circuits and CircuitGui.PAGE_WIDTH or CircuitGui.COMPACT_WIDTH
  local content = (circuits and CircuitGui.LEFT_WIDTH or CircuitGui.COMPACT_WIDTH) - PANEL_MARGIN
  local field = content - LABEL_WIDTH - LABEL_GAP
  local window = player.gui.screen.add({type = "frame", name = WINDOW, direction = "vertical"})
  window.tags = {layout_version = LAYOUT_VERSION, railway = record.railway or false, features = features(record)}
  local titlebar = window.add({type = "flow", direction = "horizontal"})
  titlebar.drag_target = window
  titlebar.add({type = "label", name = "bte_stargate_title", style = "frame_title",
    ignored_by_interaction = true}).style.maximal_width = width - 60
  local filler = titlebar.add({type = "empty-widget", style = "draggable_space_header",
    ignored_by_interaction = true})
  filler.style.height = 24
  filler.style.horizontally_stretchable = true
  titlebar.add({type = "sprite-button", name = "bte_stargate_close", style = "frame_action_button",
    sprite = "utility/close", tooltip = {"gui.close-instruction"}})

  header(player, window, entity, width, not circuits and Progression.has(entity.force, "circuit-control"))
  local inner, right = CircuitGui.panels(window, CIRCUIT, circuits)
  inner.style.vertical_spacing = 6
  inner.style.width = content + 24
  circuit_panel(right)
  heading(inner, "operation")
  local actions = inner.add({type = "flow", direction = "horizontal"})
  actions.style.horizontal_spacing = BUTTON_GAP
  for _, key in ipairs(CONDITIONS) do
    local button = actions.add({type = "button", name = "bte_stargate_" .. key, caption = {"bte-stargate-gui." .. key},
      style = key == "activate" and "green_button" or "red_button"})
    button.style.width = math.floor((content - BUTTON_GAP) / 2)
    button.style.height = 32
    button.style.font = "default-bold"
  end
  local hazard_box = inner.add({type = "frame", name = "bte_stargate_hazard_box",
    direction = "vertical", style = "deep_frame_in_shallow_frame"})
  hazard_box.style.width = content
  hazard_box.style.top_margin = 2
  -- Without resize_to_sprite = false and stretch_image_to_widget_size, a sprite draws at its raw
  -- pixel width and stops short of the frame edge when custom-ui-scale > 1.
  local top_stripe = hazard_box.add({type = "sprite", sprite = "bte-stargate-hazard-stripe",
    resize_to_sprite = false})
  top_stripe.style.width = content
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
  local warning_text = detail(warning_copy, "hazard", content - 64)
  warning_text.caption = text("hazard-tip")
  warning_text.style.font_color = {0.9, 0.87, 0.8}
  local bottom_stripe = hazard_box.add({type = "sprite", sprite = "bte-stargate-hazard-stripe",
    resize_to_sprite = false})
  bottom_stripe.style.width = content
  bottom_stripe.style.height = 6
  bottom_stripe.style.stretch_image_to_widget_size = true
  local grid = inner.add({type = "table", column_count = 2})
  grid.style.vertical_spacing = 6
  grid.style.horizontal_spacing = LABEL_GAP
  grid.style.top_margin = 8
  local notice = detail(inner, "partner_notice", content)
  notice.style.font_color = {1, 0.72, 0.4}
  notice.visible = false
  inner.add({type = "line"})
  energy_panel(inner, content)
  grid.add({type = "label", caption = {"bte-stargate-gui.name"}}).style.width = LABEL_WIDTH
  local name_cell = grid.add({type = "flow", direction = "horizontal"})
  name_cell.style.vertical_align = "center"
  name_cell.style.width = field
  name_cell.add({type = "textfield", name = "bte_stargate_name", text = record.name}).style.width = field - 70
  name_cell.add({type = "empty-widget"}).style.horizontally_stretchable = true
  name_cell.add({type = "label", name = "bte_stargate_name_id", style = "bold_label"})
  grid.add({type = "label", name = "bte_stargate_direction_label", caption = text("direction"), tooltip = text("direction-tip")})
  grid.add({type = "switch", name = "bte_stargate_direction", left_label_caption = text("one"),
    right_label_caption = text("two"), switch_state = "left"})
  grid.add({type = "label", name = "bte_stargate_partner_label", caption = {"bte-stargate-gui.partner"},
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  local cell = grid.add({type = "flow", direction = "horizontal"})
  cell.style.vertical_align = "center"
  cell.style.width = field
  local partner = cell.add({type = "drop-down", name = "bte_stargate_partner",
    tooltip = {"bte-stargate-gui.partner-tooltip"}})
  partner.style.width = field - 70
  cell.add({type = "empty-widget"}).style.horizontally_stretchable = true
  cell.add({type = "label", name = "bte_stargate_partner_id", style = "bold_label"})
  station_panel(inner, record, content)

  storage.open_gui[player.index] = record.unit_number
  player.opened = window
  refresh(player, record)
  if window.valid then CircuitGui.place(player, window, CIRCUIT, place, PAGE_HEIGHT_RESERVED) end
end

---@param player_index integer
---@return StargateRecord?
local function shown(player_index)
  local id = storage.open_gui[player_index]
  return id and Gate.get(id)
end

-- Changes one field of the gate's activation or deactivation condition.
---@param record StargateRecord
---@param key string
---@param field "first_signal"|"second_signal"|"comparator"|"constant"
---@param value SignalID|string|integer|nil
function Gui.set_condition(record, key, field, value)
  if not Progression.has(record.entity.force, "circuit-control") then return end
  record[key] = record[key] or {comparator = CircuitSignals.COMPARATORS[1], constant = 0}
  record[key][field] = value
end

-- Switches the gate's activation or deactivation condition on or off, keeping its settings.
---@param record StargateRecord
---@param key string?
---@param on boolean
function Gui.use_condition(record, key, on)
  if not Progression.has(record.entity.force, "circuit-control") then return end
  record[key .. "_on"] = on == true
end

-- Passes an event to the signal or constant dialog, and applies the player's choice.
---@param event CircuitPickerEvent
---@return boolean
local function picker_event(event)
  local handled, choice = CircuitPicker.handle(event, CIRCUIT)
  local record = choice and shown(event.player_index)
  if choice and record then
    local key = choice.context.key
    ---@cast key string
    Gui.set_condition(record, key, "second_signal", choice.signal)
    if choice.constant then Gui.set_condition(record, key, "constant", choice.constant) end
    refresh(game.players[event.player_index], record)
  end
  return handled
end

---@param element LuaGuiElement
---@return boolean?
local function owned(element)
  return element and element.valid and element.get_mod() == "bte-stargate"
end

---@param event {entity:LuaEntity?,player_index:integer}
function Gui.on_opened(event)
  local entity = event.entity
  if not (entity and entity.valid and (Buildings.is_gate[entity.name] or entity.name == STATION)) then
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
  if picker_event(event) then return end
  local player = game.players[event.player_index]
  -- The signal or constant dialog took over player.opened; the window stays below it.
  if CircuitPicker.is_open(player, CIRCUIT) then return end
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
  local record = window and shown(event.player_index)
  if window and record then
    update_body_height(player, find(window, "bte_stargate_body"), record)
    local preview = find(window, "bte_stargate_preview")
    if preview then preview.zoom = preview_zoom(player) end
    window.force_auto_center()
  end
end

---@param event EventData.on_gui_click
function Gui.on_click(event)
  if not owned(event.element) or picker_event(event) then return end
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
  elseif record and event.element.tags.key and name == "bte_stargate_" .. event.element.tags.key .. "_second" then
    local key = event.element.tags.key
    ---@cast key string
    if event.button == defines.mouse_button_type.right then
      Gui.set_condition(record, key, "second_signal", nil)
      Gui.set_condition(record, key, "constant", 0)
      refresh(player, record)
    else
      local window = window_of(player)
      ---@cast window -nil
      CircuitPicker.open(player, CIRCUIT, window, {key = key}, record[key] or {})
    end
  end
end

---@param event EventData.on_gui_text_changed
function Gui.on_text_changed(event)
  if picker_event(event) then return end
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if not record then
    return
  end
  if element.name == "bte_stargate_name" then
    Gate.set_name(record, element.text)
  end
end

---@param event EventData.on_gui_confirmed|EventData.on_gui_value_changed
function Gui.on_picker_event(event)
  picker_event(event)
end

---@param event EventData.on_string_translated
function Gui.on_translated(event)
  CircuitPicker.on_translated(event, CIRCUIT)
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
    local key = element.tags.key
    ---@cast key string
    Gui.set_condition(record, key, "comparator", CircuitSignals.COMPARATORS[element.selected_index])
    refresh(player, record)
  end
end

---@param event EventData.on_gui_elem_changed
function Gui.on_elem_changed(event)
  local element = event.element
  ---@cast element GateControl
  local record = owned(element) and shown(event.player_index)
  if record and element.tags.key then
    local key, signal = element.tags.key, element.elem_value
    ---@cast key string
    ---@cast signal SignalID?
    Gui.set_condition(record, key, "first_signal", signal)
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
  elseif element.tags.networks then
    local tags = element.tags
    if circuits then Circuits.set_network(record, tags.networks, tags.color, element.state) end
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
        CircuitGui.forget(index)
        storage.open_gui[index] = nil
      end
    else
      refresh(player, record)
    end
  end
end

return Gui
