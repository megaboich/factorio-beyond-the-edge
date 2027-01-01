-- Clip 5: from save "Continents-gates-video-5-start". The character rides the train from Fulgora to
-- Aquilo, gets out, and walks to the LTN combinator of the stone request stop. The combinator's
-- window opens and "requester" is ticked. Once LTN dispatches a train, the camera follows it in its
-- locomotive window until it is back at its depot. Each step logs "DIRECTOR event <name> <tick>".
local compass = require("compass")
---@type string
local CLIP_NAME = require("clip")
local SCENE = require("clips")[CLIP_NAME]

---@param name string
local function log_event(name)
  log("DIRECTOR event " .. name .. " " .. storage.n)
end

---@return LuaPlayer
local function player() return game.players[1] end

---@param to MapPosition
---@return boolean?
local function walk_to(to)
  local c = player().character
  ---@cast c -nil
  local dx, dy = to[1] - c.position.x, to[2] - c.position.y
  if dx * dx + dy * dy < 0.04 then
    c.walking_state = {walking = false, direction = defines.direction.north}
    return true
  end
  local index = math.floor(math.atan2(dx, -dy) / (2 * math.pi) * 8 + 0.5) % 8
  c.walking_state = {walking = true, direction = compass[index]}
end

local function combinator()
  return game.surfaces["aquilo"].find_entities_filtered{name = "ltn-combinator", position = SCENE.combinator, radius = 1}[1]
end

-- Trains whose schedule goes to the request stop.
local function delivering()
  for _, train in pairs(game.train_manager.get_trains{}) do
    for _, record in pairs(train.schedule and train.schedule.records or {}) do
      if record.station == SCENE.stop then return train end
    end
  end
end

---@param root LuaGuiElement
---@param suffix string
---@return LuaGuiElement?
local function find_element(root, suffix)
  if root.name and root.name:sub(-#suffix) == suffix then return root end
  for _, child in pairs(root.children) do
    local found = find_element(child, suffix)
    if found then return found end
  end
end

-- The delivery train, found again by its lead locomotive's name after a gate rebuilds it.
local function tracked()
  local t = storage.train
  if t and t.valid then return t end
  for _, train in pairs(game.train_manager.get_trains{}) do
    for _, loco in pairs(train.locomotives.front_movers) do
      if loco.backer_name == storage.loco_name then
        storage.train = train
        return train
      end
    end
  end
end

local function follow()
  local train = tracked()
  if not train then return end
  local loco = train.locomotives.front_movers[1] or train.front_stock
  local p = player()
  if p.opened ~= loco then
    p.opened = loco
    log("DIRECTOR follow " .. loco.surface.name .. " " .. storage.n)
  end
end

local steps = {
  {until_ = function()
    local p = player()
    local v = p.vehicle
    return p.surface.name == "aquilo" and v and v.train and v.train.state == defines.train_state.wait_station
  end, run = function() log_event("arrived") end},
  {wait = 45, run = function()
    local p = player()
    p.vehicle.set_driver(nil)
    local c = p.character
    ---@cast c -nil
    local spot = c.surface.find_non_colliding_position("character", c.position, 4, 0.25)
    if spot then c.teleport(spot) end
    log("DIRECTOR out at " .. serpent.line(c.position) .. " " .. c.name)
    storage.zoom_to = SCENE.walk_zoom
    log_event("out")
  end},
  {wait = 20},
  {until_ = function() return walk_to(SCENE.stand) end, run = function() log_event("at_combinator") end},
  {wait = SCENE.pause, run = function()
    player().opened = combinator()
    log_event("opened")
  end},
  {wait = SCENE.look, run = function()
    local box = find_element(player().gui.screen, "__requester")
    if box then box.state = true end
    -- A script-set checkbox raises no event: do what LTN Combinator does on the click, which
    -- removes the high "requester off" threshold so LTN's default applies.
    local section = combinator().get_control_behavior().get_section(1)
    for i, f in pairs(section.filters) do
      if f.value and f.value.name == "ltn-requester-threshold" then
        storage.threshold = {slot = i, filter = f}
        section.clear_slot(i)
      end
    end
    log("DIRECTOR checkbox " .. tostring(box ~= nil))
    log_event("requester")
  end},
  {until_ = function() return delivering() end, run = function()
    storage.train = delivering()
    storage.loco_name = (storage.train.locomotives.front_movers[1] or storage.train.front_stock).backer_name
    local records = {}
    for _, r in pairs(storage.train.schedule.records) do records[#records + 1] = tostring(r.station) end
    storage.depot = records[1]
    log("DIRECTOR dispatched " .. storage.train.id .. " '" .. storage.loco_name .. "' on " ..
      storage.train.front_stock.surface.name .. ": " .. table.concat(records, ", "))
    -- One delivery is the story: switch the requester off again. Otherwise the stop keeps asking,
    -- and LTN, with no free train left, beeps an alert ("Skipping item processing") every cycle.
    local t = storage.threshold
    if t then combinator().get_control_behavior().get_section(1).set_slot(t.slot, t.filter) end
    log_event("dispatched")
  end},
  -- The ticked box stays in view a while before the camera goes to the train.
  {wait = SCENE.read, run = function()
    storage.following = true
    follow()
    log_event("follow")
  end},
  -- Back at the depot: no delivery left in its schedule, waiting at a station.
  {until_ = function()
    local train = tracked()
    if not train then return false end
    for _, r in pairs(train.schedule and train.schedule.records or {}) do
      if r.station == SCENE.stop then storage.visited = true return false end
    end
    return storage.visited and train.state == defines.train_state.wait_station
  end, run = function() log_event("depot") end},
  {wait = SCENE.tail, run = function() log_event("end") end},
  {wait = 60, run = function() log("DIRECTOR done") end},
}

---@param p LuaPlayer
local function start(p)
  local v = p.game_view_settings
  for _, key in pairs{"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu", "show_alert_gui",
    "show_quickbar", "show_shortcut_bar", "show_surface_list", "show_tool_bar", "show_hotkey_suggestions",
    "show_pins_gui", "show_map_view_options", "show_crafting_queue", "show_entity_info", "show_entity_tooltip",
    "update_entity_selection"} do v[key] = false end
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = false end
  end
  -- Other LTN request stops have no free train either, and every LTN cycle beeps an alert for them.
  -- Remote view shows the map, not the game, where no radar sees: one radar covers the train's
  -- only blind stretch on Fulgora. A big pole wires it to the line beside the track.
  local f = game.surfaces["fulgora"]
  local pole = f.create_entity{name = "big-electric-pole", position = SCENE.radar_pole, force = p.force, raise_built = true}
  local radar = f.create_entity{name = "radar", position = SCENE.radar, force = p.force, raise_built = true}
  -- Fulgora's lightning would destroy them.
  pole.destructible, radar.destructible = false, false
  log("DIRECTOR radar " .. tostring(radar and serpent.line(radar.position)) .. " powered " ..
    tostring(radar and radar.is_connected_to_electric_network()) .. " pole " .. tostring(pole and pole.valid))
  -- Alerts beep: LTN's (custom, its own setting can only be changed by the player) and
  -- Fulgora's lightning damage. Mute every type for the take.
  for _, alert_type in pairs(defines.alert_type) do p.mute_alert(alert_type) end
  p.zoom = SCENE.zoom
  storage.zoom = SCENE.zoom
  storage.step, storage.since = 1, 1
  log("DIRECTOR ready")
end

script.on_event(defines.events.on_tick, function()
  if storage.clip ~= CLIP_NAME then
    for key in pairs(storage) do storage[key] = nil end
    storage.clip = CLIP_NAME
  end
  storage.n = (storage.n or 0) + 1
  local p = player()
  if storage.n == 1 then start(p) end
  p.clear_console()
  local view = p.game_view_settings
  if view.show_entity_tooltip or view.update_entity_selection then
    view.show_entity_tooltip, view.update_entity_selection = false, false
  end
  p.clear_selected_entity()
  -- The zoom eases to `storage.zoom_to`, like a camera operator.
  storage.zoom = storage.zoom + ((storage.zoom_to or SCENE.zoom) - storage.zoom) * 0.02
  if p.controller_type == defines.controllers.character and not storage.following then p.zoom = storage.zoom end
  if storage.following and storage.n % 10 == 0 then follow() end
  -- The locomotive window puts the map in remote view on the train: keep it close.
  if storage.following and p.controller_type == defines.controllers.remote and p.zoom ~= SCENE.follow_zoom then
    p.zoom = SCENE.follow_zoom
  end
  if storage.n == 2 or storage.n == 900 then
    local f = game.surfaces["fulgora"]
    local blind = {}
    for _, pt in ipairs(SCENE.fulgora_path) do
      local chunk = {math.floor(pt[1] / 32), math.floor(pt[2] / 32)}
      if not p.force.is_chunk_visible(f, chunk) then blind[#blind + 1] = serpent.line(pt) end
    end
    log("DIRECTOR blind at " .. storage.n .. ": " .. table.concat(blind, " "))
  end
  if storage.following then
    local t = tracked()
    if t then
      local key = t.state .. " " .. t.front_stock.surface.name
      if key ~= storage.last_state then
        storage.last_state = key
        local r = t.schedule and t.schedule.records[t.schedule.current]
        log("DIRECTOR state " .. storage.n .. " " .. key .. " " .. tostring(r and r.station))
      end
    end
  end
  if storage.following and storage.n % 60 == 0 then
    local t = tracked()
    if t and t.front_stock.surface.name == "fulgora" then log("DIRECTOR path " .. serpent.line(t.front_stock.position)) end
  end
  if storage.n % 300 == 0 then
    local t = storage.following and tracked()
    log("DIRECTOR debug step " .. storage.step .. " " .. p.surface.name .. (t and (" train " .. t.front_stock.surface.name ..
      " " .. serpent.line(t.front_stock.position) .. " state " .. t.state) or ""))
  end
  local step = steps[storage.step]
  if not step then return end
  if step.wait and storage.n - storage.since < step.wait then return end
  if step.until_ and not step.until_() then return end
  if step.run then step.run() end
  storage.step, storage.since = storage.step + 1, storage.n
end)
