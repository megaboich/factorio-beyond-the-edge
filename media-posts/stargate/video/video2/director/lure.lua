-- Clip 7, the biter lure (save "Continents - stargate-trailer3"): the character wakes a nest, runs back
-- past the Nauvis gate as it discharges, so the opening burst kills the leading biters, loops south, and
-- jumps in. The rest follow to Aquilo, where the character flies out to sea and the camera pulls back. The
-- gate opens on the save's own circuit timer, 427 ticks after loading, so the run is timed to it. `settle`
-- delays the gate by that many ticks and starts the count below zero, so every other time stays the same. Clip 7 films
-- the run on Nauvis and 7b on Aquilo, for a split screen (lure_split.py).
---@type string
local CLIP_NAME = require("clip")
local SCENE = require("clips")[CLIP_NAME]
-- Played slowly before the picture starts, so that the recording is running in time.
local SLOW_TICKS, SLOW_SPEED = 60, 0.15

---@class LureLeg
---@field [1] defines.direction
---@field x number?
---@field y number?
---@field ticks integer?
---@field stand boolean?
---@field from integer?

local D = defines.direction
-- Each leg runs in one direction until the character passes `x` or `y`, or for `ticks`. It starts when the
-- last one ends, or at tick `from`.
---@type LureLeg[]
local NAUVIS_LEGS = {
  -- A stroll behind the gate, for subtitles.
  {D.north, y = -112, from = -70}, {D.east, x = 897}, {D.east, ticks = 30, stand = true}, {D.west, x = 879.9},
  {D.south, y = -106},
  -- The lure.
  {D.southwest, x = 859, from = 226}, {D.northeast, y = -98}, {D.east, x = 906}, {D.south, y = -83},
  {D.west, x = 889}, {D.north, y = -103}}
---@type LureLeg[]
-- Biters lose interest beyond about 40 tiles, so the character stays on the island until most are through.
local AQUILO_LEGS = {{D.south, y = 230}, {D.south, ticks = 120, stand = true}, {D.south, y = 249}}

---@param name string
local function log_event(name)
  log("DIRECTOR event " .. name .. " " .. storage.n)
end

---@param leg LureLeg
---@param at MapPosition.struct
---@return boolean
local function leg_done(leg, at)
  if leg.ticks then return storage.n - storage.leg_since >= leg.ticks end
  if leg.x then
    if leg[1] == D.east or leg[1] == D.northeast then return at.x >= leg.x end
    return at.x <= leg.x
  end
  if leg[1] == D.south then return at.y >= leg.y end
  return at.y <= leg.y
end

---@param c LuaEntity
local function walk(c)
  local on_aquilo = c.surface.name == "aquilo"
  if on_aquilo and not storage.landed then
    storage.landed, storage.leg, storage.leg_since = storage.n, 1, nil
    log_event("aquilo")
  end
  if on_aquilo and storage.n < storage.landed + SCENE.look then return end
  local leg = (on_aquilo and AQUILO_LEGS or NAUVIS_LEGS)[storage.leg]
  if not leg or leg.from and storage.n < leg.from then return end
  storage.leg_since = storage.leg_since or storage.n
  local done = leg_done(leg, c.position)
  c.walking_state = {walking = not done and not leg.stand, direction = leg[1]}
  if done then
    log_event((on_aquilo and "aquilo" or "nauvis") .. "_leg_" .. storage.leg)
    storage.leg, storage.leg_since = storage.leg + 1, nil
  end
end

---@class LureCamera
---@field x number
---@field y number
---@field zoom number

---@param t number
---@return number
local function smooth(t)
  t = math.max(0, math.min(1, t))
  return t * t * (3 - 2 * t)
end

-- The camera is a remote view that moves on its own (`moves` in clips.lua). It holds still, or runs
-- ahead of the character while the last move is a `follow`, and eases from one framing to the next.
---@param p LuaPlayer
---@param c LuaEntity?
local function aim(p, c)
  local move
  for _, m in ipairs(SCENE.moves) do
    if storage.n >= m.from then move = m end
  end
  ---@type LureCamera
  local cam = storage.framing or {x = move.at.x, y = move.at.y, zoom = move.zoom}
  if storage.move ~= move.from then
    storage.move, storage.framed_from = move.from, {x = cam.x, y = cam.y, zoom = cam.zoom}
  end
  local from = storage.framed_from
  local t = smooth((storage.n - move.from) / (move.ticks or 1))
  if move.follow and c then
    local at, last = c.position, storage.last or c.position
    storage.last = at
    local lead = move.follow
    cam.x = cam.x + (at.x + (at.x - last.x) * lead - cam.x) * 0.05 * t
    cam.y = cam.y + (at.y + (at.y - last.y) * lead - cam.y) * 0.05 * t
  elseif move.at then
    cam.x, cam.y = from.x + (move.at.x - from.x) * t, from.y + (move.at.y - from.y) * t
  end
  -- Zoom is a ratio, so it is eased on a logarithmic scale.
  cam.zoom = from.zoom * (move.zoom / from.zoom) ^ t
  storage.framing = cam
  if storage.n % 60 == 0 then
    p.force.chart(SCENE.surface, {{cam.x - 90, cam.y - 60}, {cam.x + 90, cam.y + 60}})
  end
  p.set_controller{type = defines.controllers.remote, surface = SCENE.surface, position = {cam.x, cam.y}}
  p.zoom = cam.zoom
end

-- Tiles to the nearest enemy, for planning the run.
---@param c LuaEntity
---@return number
local function nearest(c)
  local enemy = c.surface.find_nearest_enemy{position = c.position, max_distance = 90}
  if not enemy then return 99 end
  return ((enemy.position.x - c.position.x) ^ 2 + (enemy.position.y - c.position.y) ^ 2) ^ 0.5
end

---@param p LuaPlayer
local function start(p)
  local v = p.game_view_settings
  for _, key in pairs{"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu", "show_alert_gui",
    "show_quickbar", "show_shortcut_bar", "show_surface_list", "show_tool_bar", "show_hotkey_suggestions",
    "show_pins_gui", "show_map_view_options", "show_crafting_queue", "show_entity_info"} do v[key] = false end
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = false end
  end
  for _, alert_type in pairs(defines.alert_type) do p.mute_alert(alert_type) end
  storage.character, storage.leg, storage.dead = p.character, 1, 0
  storage.black = rendering.draw_rectangle{color = {0, 0, 0, 1}, filled = true, left_top = {-100000, -100000},
    right_bottom = {100000, 100000}, surface = SCENE.surface, players = {p}}
  -- The save's armor holds six exoskeletons, which look too fast on camera. This keeps `exoskeletons`.
  local c = p.character
  ---@cast c -nil
  local armor = c.get_inventory(defines.inventory.character_armor)
  ---@cast armor -nil
  local grid = armor[1].grid
  local kept = 0
  for _, equipment in pairs(grid and grid.equipment or {}) do
    if equipment.name == "exoskeleton-equipment" then
      kept = kept + 1
      if grid and kept > SCENE.exoskeletons then grid.take{equipment = equipment} end
    end
  end
  -- A decider combinator opens the gate when the timer's count passes 800. The timer restarts at 1,000.
  for _, decider in pairs(p.surface.find_entities_filtered{type = "decider-combinator", position = p.position, radius = 50}) do
    local behavior = decider.get_control_behavior()
    ---@cast behavior LuaDeciderCombinatorControlBehavior
    local parameters = behavior.parameters
    ---@cast parameters -nil
    for _, condition in pairs(parameters.conditions) do
      if condition.constant == 800 then
        condition.constant = 800 + SCENE.settle
        behavior.parameters = parameters
        log("DIRECTOR timer " .. serpent.line(parameters.conditions))
      end
    end
  end
  -- Both takes set it, so that they play out the same.
  if SCENE.nauvis_daytime then game.surfaces["nauvis"].daytime = SCENE.nauvis_daytime end
  for _, name in pairs{"nauvis", "aquilo"} do
    log("DIRECTOR daytime " .. name .. " " .. game.surfaces[name].daytime .. " darkness " .. game.surfaces[name].darkness)
  end
  for name, setting in pairs(settings.global) do
    if name:find("^bte%-stargate") then log("DIRECTOR setting " .. name .. " " .. tostring(setting.value)) end
  end
  log("DIRECTOR running speed " .. c.character_running_speed)
  game.speed = SLOW_SPEED
  log("DIRECTOR ready")
end

script.on_event(defines.events.on_entity_died, function(event)
  storage.dead = (storage.dead or 0) + 1
  if event.entity.type == "character" then log_event("PLAYER_DIED") end
end, {{filter = "type", type = "unit"}, {filter = "type", type = "character"}})

-- Biters that crowd around a gate bite it, and its health bar would stay in the picture. Healing it in the same
-- tick keeps the bar away and, unlike an indestructible gate, leaves the biters' behavior as it is.
script.on_event(defines.events.on_entity_damaged, function(event)
  local entity = event.entity
  if entity.name:find("^bte%-stargate") and entity.health > 0 then
    storage.bites = (storage.bites or 0) + 1
    entity.health = entity.max_health
  end
end)

script.on_event(defines.events.on_tick, function()
  storage.n = (storage.n or -SCENE.settle) + 1
  local n = storage.n
  local p = game.players[1]
  if n == 1 - SCENE.settle then start(p) end
  if n == SLOW_TICKS - SCENE.settle then game.speed = 1 end
  if n == SCENE.start then
    storage.black.destroy()
    log_event("start")
  end
  p.clear_console()
  -- An updated save opens the window that reviews the Stargate settings. Closing it can turn the deadly burst off.
  for _, window in pairs(p.gui.screen.children) do window.visible = false end
  local view = p.game_view_settings
  view.show_entity_tooltip, view.update_entity_selection = false, false
  p.clear_selected_entity()
  -- The crossing gives the player another character, and remote view leaves it behind on its own.
  local c = p.character or storage.character
  if c and not c.valid then c = nil end
  storage.character = c
  if c then walk(c) end
  aim(p, c)
  if n % 30 == 0 or n == 487 or n == 551 or n == 556 then
    local aquilo = game.surfaces["aquilo"]
    log("DIRECTOR state " .. n .. " " .. (c and (c.surface.name .. " " .. serpent.line(c.position) .. " nearest " ..
      math.floor(nearest(c)) .. " health " ..
      math.floor(c.health)) or "no character") .. " dead " .. storage.dead .. " bites " .. (storage.bites or 0) .. " on aquilo " ..
      aquilo.count_entities_filtered{type = "unit"} .. " south " ..
      aquilo.count_entities_filtered{type = "unit", area = {{-120, 210}, {0, 300}}} .. " controller " .. p.controller_type .. " sees aquilo gate " ..
      tostring(p.force.is_chunk_visible(aquilo, {-3, 5})) .. " nauvis gate " .. tostring(p.force.is_chunk_visible("nauvis", {27, -4})))
  end
  local photos = SCENE.photos
  if photos and n >= photos.first and n <= photos.last and (n - photos.first) % photos.every == 0 then
    game.take_screenshot{surface = SCENE.surface, position = photos.at, zoom = photos.zoom, resolution = photos.size,
      path = "bte-photos/burst-" .. n .. ".png", show_entity_info = false, hide_clouds = true, force_render = true}
  end
  if n == SCENE.stop then log_event("end") end
  if n == SCENE.stop + 60 then log("DIRECTOR done") end
end)
