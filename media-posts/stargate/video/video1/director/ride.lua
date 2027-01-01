-- Clip 4: from save "Continents-gates-video-4-start". The Spidertron walks into the Nauvis-Fulgora
-- gate, walks on Fulgora to the waiting yellow train, and the character boards its middle wagon.
-- The train then drives through the Fulgora -> Aquilo gate. Each step logs "DIRECTOR event <name> <tick>".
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

local function train() return game.train_manager.get_train_by_id(SCENE.train) end

-- Back in control on `surface` after a jump: the cutscene is over.
---@param surface string
---@return boolean?
local function landed(surface)
  local p = player()
  return p.controller_type == defines.controllers.character and p.surface.name == surface
end

-- Walks the character towards `to`; true once it is there.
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

---@param spider LuaEntity
---@return boolean?
local function stopped(spider)
  return #spider.autopilot_destinations == 0 and spider.speed < 0.01
end

local steps = {
  {wait = 30, run = function()
    for _, point in ipairs(SCENE.nauvis_route) do player().vehicle.add_autopilot_destination(point) end
    log_event("spider_off")
  end},
  {until_ = function() return player().surface.name ~= "nauvis" or not player().vehicle end,
    run = function() log_event("jumped") end},
  {until_ = function() return landed("fulgora") and player().vehicle end, run = function()
    log("DIRECTOR spider at " .. serpent.line(player().vehicle.position))
    log_event("fulgora")
  end},
  {wait = SCENE.look, run = function()
    for _, point in ipairs(SCENE.fulgora_route) do player().vehicle.add_autopilot_destination(point) end
    log_event("to_train")
  end},
  {until_ = function() return stopped(player().vehicle) end, run = function() log_event("at_train") end},
  {wait = 30, run = function()
    local spider = player().vehicle
    ---@cast spider -nil
    spider.set_driver(nil)
    local c = player().character
    ---@cast c -nil
    local spot = c.surface.find_non_colliding_position("character", SCENE.step_out, 4, 0.25)
    if spot then c.teleport(spot) end
    log_event("out")
  end},
  {wait = 20},
  {until_ = function() return walk_to(SCENE.door) end},
  {wait = 20, run = function()
    local wagon = train().carriages[SCENE.wagon]
    wagon.set_driver(player().character)
    storage.zoom_to = SCENE.train_zoom
    log_event("boarded")
  end},
  {wait = SCENE.before_go, run = function()
    train().go_to_station(SCENE.record)
    log_event("train_off")
  end},
  {until_ = function() return player().surface.name ~= "fulgora" end, run = function() log_event("aquilo_jump") end},
  {until_ = function() return landed("aquilo") end, run = function() log_event("aquilo") end},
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
  -- The save's own time of day is kept: the ride across Fulgora is at night, so the gates glow.
  -- The yellow train waits at its stop until the character is aboard.
  local t = train()
  t.manual_mode = true
  for i, car in ipairs(t.carriages) do
    log("DIRECTOR car " .. i .. " " .. car.name .. " " .. serpent.line(car.position) .. " o " .. car.orientation)
  end
  p.zoom = SCENE.zoom
  storage.zoom = SCENE.zoom
  storage.step, storage.since = 1, 1
  log("DIRECTOR ready")
end

script.on_event(defines.events.on_tick, function()
  -- A save made by another clip's take still holds that take's state: start afresh.
  if storage.clip ~= CLIP_NAME then
    for key in pairs(storage) do storage[key] = nil end
    storage.clip = CLIP_NAME
  end
  storage.n = (storage.n or 0) + 1
  local p = player()
  if storage.n == 1 then start(p) end
  p.clear_console()
  -- The panel for the entity under the mouse would flash up; a cutscene can bring it back.
  local view = p.game_view_settings
  if view.show_entity_tooltip or view.update_entity_selection then
    view.show_entity_tooltip, view.update_entity_selection = false, false
  end
  p.clear_selected_entity()
  -- The zoom eases to `storage.zoom_to`, like a camera operator.
  storage.zoom = storage.zoom + ((storage.zoom_to or SCENE.zoom) - storage.zoom) * 0.02
  if p.controller_type == defines.controllers.character then p.zoom = storage.zoom end
  if storage.n % 60 == 0 then
    local e = p.vehicle or p.character
    log("DIRECTOR debug step " .. storage.step .. " " .. p.surface.name .. " " .. tostring(e and serpent.line(e.position)))
  end
  local step = steps[storage.step]
  if not step then return end
  if step.wait and storage.n - storage.since < step.wait then return end
  if step.until_ and not step.until_() then return end
  if step.run then step.run() end
  storage.step, storage.since = storage.step + 1, storage.n
end)
