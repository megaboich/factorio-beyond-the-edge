---@alias GateRemovals table<integer,{entity:LuaEntity,unit_number:integer,name:string?}>

-- The settings review: one window listing every Stargate map setting with its Mod settings
-- description, and what applying the chosen values would change in this game.
-- It opens for everyone when a release adds settings, and for one admin when a change made
-- under Mod settings would alter existing gates. Such a change is held back until confirmed.
local util = require("util")
local Gate = require("scripts.gate")
local Railway = require("scripts.railway")
local Progression = require("scripts.progression")

local Review = {}

local WINDOW = "bte_stargate_review_window"
local PREFIX = "bte_stargate_review_"
local SETTINGS = {"deadly-kawoosh", "allow-two-way", "allow-double-track", "allow-multiple-gates", "allow-unlimited", "easy-research",
  "travel-cost"}

---@param key string
---@param ... LocalisedString
---@return LocalisedString
local function text(key, ...)
  return {"bte-stargate-review." .. key, ...}
end

---@param key string
---@return boolean
local function setting(key)
  return settings.global["bte-stargate-" .. key].value == true
end

---@return GateSettings
local function current()
  local states = {}
  for _, key in ipairs(SETTINGS) do states[key] = setting(key) end
  return states
end

-- The values last applied. A change under Mod settings is compared with these.
---@return GateSettings
local function applied()
  storage.applied_settings = storage.applied_settings or current()
  return storage.applied_settings
end

---@param record StargateRecord
---@return boolean?
local function double(record)
  return record.railway and record.railway ~= "single"
end

-- The gates that one gate per planet would destroy: all but the lowest ID on each surface,
-- whatever its force, then every construction site and assembling gate beyond that. Each entry is
-- keyed by unit number; sites carry only their entity.
local SITES = {"bte-stargate-construction-site", "bte-stargate-assembling"}
---@return GateRemovals
local function extra_gates()
  local by_surface, extra = {}, {}
  local list = {}
  for _, record in pairs(storage.gates or {}) do
    if record.entity.valid then list[#list + 1] = record end
  end
  table.sort(list, function(a, b) return (a.id or 0) < (b.id or 0) end)
  for _, record in ipairs(list) do
    local index = record.entity.surface_index
    by_surface[index] = by_surface[index] or {}
    table.insert(by_surface[index], record)
  end
  for _, surface in pairs(game.surfaces) do
    local sites = surface.find_entities_filtered({name = SITES})
    table.sort(sites, function(a, b) return a.unit_number < b.unit_number end)
    for _, site in ipairs(sites) do
      by_surface[surface.index] = by_surface[surface.index] or {}
      table.insert(by_surface[surface.index], {entity = site, unit_number = site.unit_number})
    end
  end
  for _, entries in pairs(by_surface) do
    for i = 2, #entries do
      extra[entries[i].unit_number or entries[i].entity.unit_number] = entries[i]
    end
  end
  return extra
end

---@param states GateSettings
---@return GateRemovals
local function removals(states)
  return Progression.banned("multiple-gates", states) and extra_gates() or {}
end

-- Store only stable identities in GUI tags. A site can finish or another player can replace
-- a gate while the review is open, even when the number shown in the preview stays the same.
---@param extra GateRemovals
---@return string
local function removal_signature(extra)
  local ids = {}
  for id in pairs(extra) do ids[#ids + 1] = id end
  table.sort(ids)
  return table.concat(ids, ",")
end

-- What applying these setting values would change in this game, as warning lines.
-- An empty list means nothing existing changes.
---@param states GateSettings
---@param extra GateRemovals?
---@return LocalisedString[]
local function changes(states, extra)
  local before = applied()
  ---@type LocalisedString[]
  local lines = {}
  ---@param key string
  ---@return boolean
  local function lost(key)
    return Progression.banned(key, states) and not Progression.banned(key, before)
  end
  -- Research already completed by any force that would be hidden.
  for _, key in ipairs({"duplex", "double-track", "multiple-gates", "unlimited"}) do
    if lost(key) then
      for _, force in pairs(game.forces) do
        if force.technologies["bte-stargate-" .. key].researched then
          lines[#lines + 1] = text("change-research", {"technology-name.bte-stargate-" .. key})
          break
        end
      end
    end
  end
  extra = extra or removals(states)
  local two_way, doubles, unlimited = 0, 0, 0
  local no_duplex, no_double = Progression.banned("duplex", states), Progression.banned("double-track", states)
  for id, record in pairs(storage.gates or {}) do
    if record.entity.valid and not extra[id] then
      if no_duplex and record.duplex and not (record.partner and extra[record.partner]) then two_way = two_way + 1 end
      if no_double and double(record) then doubles = doubles + 1 end
      if Progression.banned("unlimited", states) and record.link and record.link.opened
          and not record.link.limit and record.link.from == id then unlimited = unlimited + 1 end
    end
  end
  local destroyed = table_size(extra)
  if destroyed > 0 then lines[#lines + 1] = text("change-destroy", destroyed) end
  if two_way > 0 then lines[#lines + 1] = text("change-one-way", two_way) end
  if doubles > 0 then lines[#lines + 1] = text("change-single", doubles) end
  if unlimited > 0 then lines[#lines + 1] = text("change-limit", unlimited) end
  return lines
end

Review.changes = changes

---@param element LuaGuiElement
---@param name string
---@return LuaGuiElement?
local function find(element, name)
  if element.name == name then return element end
  for _, child in pairs(element.children) do
    local found = find(child, name)
    if found then return found end
  end
end

---@param window LuaGuiElement
---@return GateSettings
local function states_of(window)
  local states = {}
  for _, key in ipairs(SETTINGS) do states[key] = find(window, PREFIX .. key).state end
  return states
end

---@param parent LuaGuiElement
---@param caption LocalisedString
---@param width integer?
---@return LuaGuiElement
local function para(parent, caption, width)
  local label = parent.add({type = "label", caption = caption})
  label.style.single_line = false
  label.style.maximal_width = width or 520
  return label
end

---@param window LuaGuiElement
function Review.refresh(window)
  local states = states_of(window)
  local extra = removals(states)
  window.tags = {removals = removal_signature(extra)}
  local lines = changes(states, extra)
  local ok = #lines == 0
  find(window, PREFIX .. "status_icon").sprite = ok and "utility/status_working" or "utility/status_yellow"
  local box = find(window, PREFIX .. "status_lines")
  ---@cast box -nil
  box.clear()
  if ok then
    lines = {text("no-changes")}
  else
    local heading = para(box, text("changes"), 490)
    heading.style.font = "default-bold"
    heading.style.font_color = {1, 0.65, 0.25}
  end
  for _, caption in ipairs(lines) do
    local label = para(box, ok and caption or {"", "•  ", caption}, 490)
    label.style.font = "default-bold"
    label.style.font_color = ok and {0.45, 0.9, 0.45} or {1, 0.65, 0.25}
  end
end

---@param player LuaPlayer
local function close(player)
  local window = player.gui.screen[WINDOW]
  if window then window.destroy() end
end

-- Caps the settings list's height at the screen's, less the title bar, the fixed intro and
-- status above and below it, the buttons, and the frame padding.
---@param player LuaPlayer
---@param scroll LuaGuiElement?
function Review.fit(player, scroll)
  scroll = scroll or (player.gui.screen[WINDOW] and player.gui.screen[WINDOW].children[1].children[1][PREFIX .. "scroll"])
  if scroll and scroll.valid then
    scroll.style.maximal_height = math.max(160, math.floor(player.display_resolution.height / player.display_scale - 340))
  end
end

-- states: the values to show, which may differ from the current settings (a held-back change).
---@param player LuaPlayer
---@param states GateSettings
local function show(player, states)
  close(player)
  local admin = player.admin
  local window = player.gui.screen.add({type = "frame", name = WINDOW, direction = "vertical", caption = text("title")})
  local inner = window.add({type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"})
  -- A frame has no vertical spacing of its own; the flow inside it does.
  local frame = inner.add({type = "flow", direction = "vertical"})
  frame.style.vertical_spacing = 10
  para(frame, text("intro"))
  frame.add({type = "line"})
  -- Only the settings scroll, when the window does not fit: a small screen or a large UI scale.
  -- The intro, the status, and the buttons stay in view.
  local scroll = frame.add({type = "scroll-pane", name = PREFIX .. "scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space"})
  Review.fit(player, scroll)
  local body = scroll.add({type = "flow", direction = "vertical"})
  body.style.vertical_spacing = 10
  body.style.width = 540
  for i, key in ipairs(SETTINGS) do
    if i > 1 then body.add({type = "line"}) end
    local row = body.add({type = "flow", direction = "vertical"})
    row.style.vertical_spacing = 2
    local box = row.add({type = "checkbox", name = PREFIX .. key, state = states[key], enabled = admin,
      caption = {"mod-setting-name.bte-stargate-" .. key}})
    box.style.font = "default-bold"
    local details = row.add({type = "flow", direction = "vertical"})
    details.style.left_padding = 28
    para(details, {"mod-setting-description.bte-stargate-" .. key}, 500)
  end
  frame.add({type = "line"})
  local status = frame.add({type = "flow", direction = "horizontal"})
  status.style.horizontal_spacing = 6
  local icon = status.add({type = "sprite", name = PREFIX .. "status_icon"})
  icon.style.size = 20
  icon.style.stretch_image_to_widget_size = true
  local lines = status.add({type = "flow", name = PREFIX .. "status_lines", direction = "vertical"})
  lines.style.vertical_spacing = 2
  if not admin then para(frame, text("admin-only")).style.font_color = {1, 0.72, 0.4} end
  Review.refresh(window)

  local actions = window.add({type = "flow", direction = "horizontal"})
  actions.style.top_padding = 8
  actions.style.horizontal_spacing = 8
  actions.style.horizontally_stretchable = true
  actions.style.horizontal_align = "center"
  if admin then
    actions.add({type = "button", name = PREFIX .. "cancel", style = "dialog_button", caption = text("cancel")})
  end
  actions.add({type = "button", name = PREFIX .. (admin and "apply" or "close"), style = "confirm_button",
    caption = text(admin and "apply" or "close")})
  window.force_auto_center()
end

Review.show = show

-- Bring gates in line with the research they may use: destroy extra gates, close two-way
-- connections now, give unlimited connections a limit, and queue layout and direction changes
-- until each pair is idle, because a layout cannot change under a crossing (Railway.layout_locked).
---@param confirmed GateRemovals?
function Review.enforce(confirmed)
  Progression.apply_settings()
  storage.downgrades = storage.downgrades or {}
  if Progression.banned("multiple-gates") then
    for _, record in pairs(confirmed or extra_gates()) do
      if record.entity.valid then record.entity.die() end
    end
  end
  for _, record in pairs(storage.gates or {}) do
    local force = record.entity.valid and record.entity.force
    if force then
      local duplex, double_track = Progression.has(force, "duplex"), Progression.has(force, "double-track")
      if record.link and record.link.duplex and not duplex then Gate.set_enabled(record, false) end
      if record.link and record.link.opened and not record.link.limit then
        record.link.limit = Progression.limit(force)
      end
      if (record.duplex and not duplex) or (double(record) and not double_track) then
        storage.downgrades[record.unit_number] = true
      end
    end
  end
  Review.update()
end

function Review.update()
  if not (storage.downgrades and next(storage.downgrades)) then return end
  for id in pairs(storage.downgrades) do
    local record = Gate.get(id)
    local force = record and record.entity.force
    -- Permissions can change again while waiting for the last train to clear.
    ---@cast force -nil
    local change_direction = record and record.duplex and not Progression.has(force, "duplex")
    local change_layout = record and double(record) and not Progression.has(force, "double-track")
    if not change_direction and not change_layout then
      storage.downgrades[id] = nil
    elseif record and not Railway.layout_locked(record) then
      if (not change_layout or Railway.set_mode(record, "single"))
          and (not change_direction or Gate.direction(record, false)) then
        storage.downgrades[id] = nil
      end
    end
  end
end

-- Write the values, then enforce once with all of them in place.
---@param states GateSettings
---@param confirmed GateRemovals?
function Review.apply(states, confirmed)
  storage.review_writing = true
  for _, key in ipairs(SETTINGS) do
    if states[key] ~= setting(key) then settings.global["bte-stargate-" .. key] = {value = states[key]} end
  end
  storage.review_writing = nil
  storage.applied_settings = current()
  storage.review_pending, storage.review_held = nil, nil
  Review.enforce(confirmed)
end

function Review.init()
  storage.reviewed_settings = {}
  for _, key in ipairs(SETTINGS) do storage.reviewed_settings[key] = true end
  storage.applied_settings = current()
end

-- Discard the review: settings keep the values last applied, and the held change is dropped.
function Review.cancel()
  storage.review_writing = true
  for key, value in pairs(applied()) do
    if setting(key) ~= value then settings.global["bte-stargate-" .. key] = {value = value} end
  end
  storage.review_writing = nil
  storage.review_pending, storage.review_held = nil, nil
end

-- A release that adds settings opens the review for everyone, until an admin applies it.
-- The values shown are the current ones, so features in use start ticked.
function Review.configuration_changed()
  local seen = storage.reviewed_settings or {}
  local new
  for _, key in ipairs(SETTINGS) do
    if not seen[key] then new = true end
  end
  -- On by default, but openings were harmless in saves from before 0.2.0. There it stays off until an
  -- admin turns it on.
  if not seen["deadly-kawoosh"] then
    storage.review_writing = true
    settings.global["bte-stargate-deadly-kawoosh"] = {value = false}
    storage.review_writing = nil
  end
  applied()
  if not new then return end
  storage.reviewed_settings = {}
  for _, key in ipairs(SETTINGS) do storage.reviewed_settings[key] = true end
  storage.review_pending = true
  for _, player in pairs(game.connected_players) do show(player, current()) end
end

---@param event EventData.on_player_joined_game
function Review.joined(event)
  if storage.review_pending then show(game.players[event.player_index], current()) end
end

-- A change under Mod settings. One that alters existing gates is reverted and shown to the
-- admin who made it, to confirm. Any other change applies at once.
---@param event EventData.on_runtime_mod_setting_changed
function Review.setting_changed(event)
  if storage.review_writing or not event.setting:find("^bte%-stargate%-") then return end
  local key = event.setting:sub(#"bte-stargate-" + 1)
  -- Several settings can change in one visit to Mod settings. Collect them into one review.
  local value = setting(key)
  local alone = util.table.deepcopy(applied())
  alone[key] = value
  local wanted = storage.review_held or util.table.deepcopy(applied())
  wanted[key] = value
  if #changes(alone) == 0 then
    -- Applies at once. A review still open for other settings keeps its own values.
    storage.applied_settings = alone
    if storage.review_held then storage.review_held = wanted end
    -- An open review shows this setting too. Tick its box to match, or Apply would undo the change.
    for _, player in pairs(game.players) do
      local window = player.gui.screen[WINDOW]
      local box = window and find(window, PREFIX .. key)
      if box then
        box.state = value
        Review.refresh(window)
      end
    end
    Review.enforce()
    return
  end
  storage.review_held = wanted
  storage.review_writing = true
  settings.global[event.setting] = {value = applied()[key]}
  storage.review_writing = nil
  local player = event.player_index and game.get_player(event.player_index)
  if player then
    show(player, wanted)
  else
    for _, admin in pairs(game.connected_players) do
      if admin.admin then show(admin, wanted) end
    end
  end
end

---@param event {player_index:integer,element:LuaGuiElement}
---@return boolean
function Review.on_click(event)
  local element = event.element
  if not (element.valid and element.name:find("^" .. PREFIX)) then return false end
  local player = game.players[event.player_index]
  local window = player.gui.screen[WINDOW]
  if element.name == PREFIX .. "close" then
    close(player)
  elseif element.name == PREFIX .. "cancel" and player.admin then
    Review.cancel()
    for _, other in pairs(game.connected_players) do close(other) end
  elseif element.name == PREFIX .. "apply" and player.admin and window then
    local states = states_of(window)
    local extra = removals(states)
    if window.tags.removals ~= removal_signature(extra) then
      Review.refresh(window)
      player.print(text("preview-changed"))
      return true
    end
    local removed = table_size(extra)
    Review.apply(states, extra)
    for _, other in pairs(game.connected_players) do
      close(other)
      other.print(text(removed > 0 and "applied-removed" or "applied", player.name, removed))
    end
  end
  return true
end

---@param event {player_index:integer,element:LuaGuiElement}
---@return boolean
function Review.on_checked(event)
  local element = event.element
  if not (element.valid and element.name:find("^" .. PREFIX)) then return false end
  local window = game.get_player(event.player_index).gui.screen[WINDOW]
  if window then Review.refresh(window) end
  return true
end

return Review
