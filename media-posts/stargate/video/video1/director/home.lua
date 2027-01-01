-- Clip 6, the end: from save "Continents-gates-video-6-start". The character, in mech armor, crosses
-- to the Aquilo -> Fulgora gate while it charges, stops in front of it facing the camera, and walks
-- through to Fulgora once it is open. Each step logs "DIRECTOR event <name> <tick>".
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

-- Walks the character towards `to` (straight north with `north`); true once it is there.
---@param to MapPosition
---@param north boolean?
---@return boolean?
local function walk_to(to, north)
  local c = player().character
  ---@cast c -nil
  local dx, dy = to[1] - c.position.x, to[2] - c.position.y
  if dx * dx + dy * dy < 0.04 then
    c.walking_state = {walking = false, direction = defines.direction.north}
    return true
  end
  local index = north and 0 or math.floor(math.atan2(dx, -dy) / (2 * math.pi) * 8 + 0.5) % 8
  c.walking_state = {walking = true, direction = compass[index]}
end

local function gate()
  return game.surfaces["aquilo"].find_entities_filtered{name = "bte-stargate", position = SCENE.gate, radius = 1}[1]
end

local function gate_open()
  return remote.call("bte-stargate-test", "state", gate().unit_number).open
end

local steps = {
  {wait = 60, run = function() log_event("off") end},
  -- Two straight legs (north-east, then east) instead of steering, which switched between two of
  -- the eight walking directions and shook the character and camera. The last fraction of a tile
  -- is a teleport, too small to see.
  {until_ = function()
    local c = player().character
    ---@cast c -nil
    if c.position.y > SCENE.stand[2] then
      c.walking_state = {walking = true, direction = defines.direction.northeast}
      return false
    end
    if c.position.x < SCENE.stand[1] then
      c.walking_state = {walking = true, direction = defines.direction.east}
      return false
    end
    c.teleport(SCENE.stand)
    return true
  end, run = function()
    -- Facing the camera: one tick of walking south, then stop.
    player().character.walking_state = {walking = true, direction = defines.direction.south}
    log("DIRECTOR open on arrival " .. tostring(gate_open()))
    storage.zoom_to = SCENE.gate_zoom
    log_event("landed")
  end},
  {wait = 1, run = function()
    player().character.walking_state = {walking = false, direction = defines.direction.south}
  end},
  {until_ = function() return gate_open() end, run = function() log_event("open") end},
  {wait = SCENE.pause, run = function() log_event("go") end},
  {until_ = function()
    local p = player()
    if p.surface.name ~= "aquilo" or not p.character then return true end
    walk_to({SCENE.stand[1], SCENE.gate[2]}, true)
  end, run = function() log_event("jumped") end},
  {until_ = function()
    local p = player()
    return p.controller_type == defines.controllers.character and p.surface.name == "fulgora"
  end, run = function() log_event("fulgora") end},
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
  for _, alert_type in pairs(defines.alert_type) do p.mute_alert(alert_type) end
  local s = remote.call("bte-stargate-test", "state", gate().unit_number)
  log("DIRECTOR gate enabled " .. tostring(s.enabled) .. " open " .. tostring(s.open) .. " armor " ..
    tostring(p.character and p.character.get_inventory(defines.inventory.character_armor)[1].valid_for_read and
    p.character.get_inventory(defines.inventory.character_armor)[1].name))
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
  if p.controller_type == defines.controllers.character then p.zoom = storage.zoom end
  local step = steps[storage.step]
  if not step then return end
  if step.wait and storage.n - storage.since < step.wait then return end
  if step.until_ and not step.until_() then return end
  if step.run then step.run() end
  storage.step, storage.since = storage.step + 1, storage.n
end)
