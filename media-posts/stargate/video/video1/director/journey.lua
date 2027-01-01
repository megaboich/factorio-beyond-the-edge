-- Clip 3: from the end of clip 2 (save "Continents-gates-video-3-start"). The character walks
-- into Nauvis gate 1 to Gleba, drives the car there back through Gleba gate 2 to Nauvis, changes
-- to the Spidertron, and walks it into the Nauvis-Fulgora gate as a train goes through beside it.
-- Steps wait for their own conditions; each logs "DIRECTOR event <name> <tick>".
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

---@param name string
---@return LuaEntity?
local function gate_named(name)
  for _, surface in pairs(game.surfaces) do
    for _, gate in pairs(surface.find_entities_filtered{name = "bte-stargate"}) do
      if remote.call("bte-stargate-test", "state", gate.unit_number).name == name then return gate end
    end
  end
end

-- The character, wherever the player is (in a vehicle or a cutscene too).
---@return LuaEntity
local function character()
  local p = player()
  return assert(p.character or p.cutscene_character)
end

-- Back in control on `surface` after a jump: the cutscene is over.
---@param surface string
---@return boolean?
local function landed(surface)
  local p = player()
  return p.controller_type == defines.controllers.character and p.character and p.character.surface.name == surface
end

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

-- Steers the car through `points` in turn at `speed` tiles per tick, easing the wheel so it turns
-- smoothly. Returns true once it has passed the last point.
---@param car LuaEntity
---@param points MapPosition[]
---@param speed number
---@return boolean?
local function drive(car, points, speed)
  local target = points[storage.waypoint or 1]
  if not target then
    car.riding_state = {acceleration = defines.riding.acceleration.braking, direction = defines.riding.direction.straight}
    return car.speed == 0
  end
  local dx, dy = target[1] - car.position.x, target[2] - car.position.y
  if dx * dx + dy * dy < 4 then
    storage.waypoint = (storage.waypoint or 1) + 1
    return false
  end
  -- Orientation: 0 is north, turning clockwise to 1.
  local want = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
  local turn = (want - car.orientation + 0.5) % 1 - 0.5
  local direction = defines.riding.direction.straight
  if turn > 0.01 then direction = defines.riding.direction.right
  elseif turn < -0.01 then direction = defines.riding.direction.left end
  ---@type defines.riding.acceleration
  local acceleration = defines.riding.acceleration.nothing
  if car.speed < speed then acceleration = defines.riding.acceleration.accelerating
  elseif car.speed > speed * 1.2 then acceleration = defines.riding.acceleration.braking end
  car.riding_state = {acceleration = acceleration, direction = direction}
end

local steps = {
  {wait = 60},
  -- Into Nauvis gate 1, straight north from where clip 2 left the character.
  {until_ = function()
    local c = player().character
    if not c or c.surface.name ~= "nauvis" then return true end
    walk_to({c.position.x, -160}, true)
  end, run = function() log_event("jumped") end},
  {until_ = function() return landed("gleba") end, run = function() log_event("gleba") end},
  {wait = 60},
  {until_ = function() return walk_to(SCENE.car_side) end},
  {wait = 20, run = function()
    local car = player().surface.find_entities_filtered{name = "car", position = SCENE.car, radius = 3}[1]
    car.set_driver(player().character)
    storage.waypoint = nil
    log_event("in_car")
  end},
  {wait = 30},
  -- Round to the south of Gleba gate 2, then straight north through its middle.
  {until_ = function()
    local car = player().vehicle
    if not car or car.surface.name ~= "gleba" then return true end
    drive(car, SCENE.car_route, SCENE.car_speed)
  end, run = function()
    log("DIRECTOR trees lost on Gleba " .. storage.trees - game.surfaces["gleba"].count_entities_filtered{type = "tree", area = SCENE.tree_box})
    log_event("car_jumped")
  end},
  {until_ = function()
    local p = player()
    return p.controller_type == defines.controllers.character and p.vehicle and p.vehicle.surface.name == "nauvis"
  end, run = function() storage.waypoint = nil log_event("nauvis") end},
  -- Out of the gate's mouth, then stop.
  {until_ = function() return drive(player().vehicle, SCENE.car_out, SCENE.car_speed) end, run = function() log_event("parked") end},
  {wait = 60, run = function()
    local car = player().vehicle
    ---@cast car -nil
    car.set_driver(nil)
    -- Stepping out can leave the character overlapping the car, stuck: move it clear, beside the car.
    local c = player().character
    ---@cast c -nil
    local spot = c.surface.find_non_colliding_position("character", {car.position.x - 2, car.position.y}, 4, 0.25)
    if spot then c.teleport(spot) end
    log_event("out_of_car")
  end},
  {wait = 30},
  {until_ = function() return walk_to(SCENE.spider_side) end},
  {wait = 20, run = function()
    local spider = game.surfaces["nauvis"].find_entities_filtered{name = "spidertron", position = SCENE.spider, radius = 3}[1]
    spider.set_driver(player().character)
    storage.zoom_to = SCENE.spider_zoom
    log_event("in_spider")
  end},
  -- The Nauvis-Fulgora gate was switched off for clip 2; it must be open before the Spidertron sets off.
  -- The Spidertron stops beside the waiting train (the pause for a caption on the red signal).
  {until_ = function()
    return remote.call("bte-stargate-test", "state", gate_named("Nauvis-Fulgora").unit_number).open
  end, run = function()
    local spider = player().vehicle
    ---@cast spider -nil
    for _, point in ipairs(SCENE.spider_route) do spider.add_autopilot_destination(point) end
    log_event("spider_off")
  end},
  {until_ = function()
    local spider = player().vehicle
    ---@cast spider -nil
    return #spider.autopilot_destinations == 0 and spider.speed < 0.01
  end, run = function()
    local train = game.train_manager.get_train_by_id(SCENE.train)
    ---@cast train -nil
    log("DIRECTOR train state " .. train.state .. " " .. serpent.line(train.front_stock.position))
    storage.zoom_to = SCENE.zoom
    log_event("waiting")
  end},
  -- The exit track clears: the signal turns green and the train sets off.
  {wait = SCENE.pause, run = function()
    storage.blocker.destroy()
    log_event("green")
  end},
  {wait = SCENE.spider_delay, run = function()
    player().vehicle.add_autopilot_destination(SCENE.fulgora_gate)
    log_event("spider_go")
  end},
  {until_ = function() return landed("fulgora") end, run = function() log_event("fulgora") end},
  {wait = 180, run = function() log_event("end") end},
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
  for _, name in pairs{"nauvis", "gleba", "fulgora"} do
    game.surfaces[name].daytime = 0
    game.surfaces[name].freeze_daytime = true
  end
  -- Switched off for clip 2 so the new gate got the base's power; it charges while the car travels.
  remote.call("bte-stargate-test", "set_enabled", gate_named("Nauvis-Fulgora").unit_number, true)
  -- The train waits at the gate's red entry signal: a wagon stands on the Fulgora gate's exit
  -- track, so the gate does not let it in until the director removes it.
  game.train_manager.get_train_by_id(SCENE.train).manual_mode = false
  local fulgora = game.surfaces["fulgora"]
  local b = SCENE.blocker
  storage.blocker = fulgora.create_entity{name = "cargo-wagon", position = b.position, orientation = b.orientation,
    force = p.force}
  log("DIRECTOR blocker " .. tostring(storage.blocker and serpent.line(storage.blocker.position)))
  storage.trees = game.surfaces["gleba"].count_entities_filtered{type = "tree", area = SCENE.tree_box}
  p.zoom = SCENE.zoom
  storage.zoom = SCENE.zoom
  storage.step, storage.since = 1, 1
  log("DIRECTOR ready")
end

-- Every locomotive that goes into the Nauvis-Fulgora gate, to time the train against the Spidertron.
local function watch()
  local g = SCENE.fulgora_gate
  storage.watched = storage.watched or {}
  for _, loco in pairs(game.surfaces["nauvis"].find_entities_filtered{type = "locomotive", position = g, radius = 14}) do
    storage.watched[loco.unit_number] = loco
  end
  for id, loco in pairs(storage.watched) do
    if not loco.valid then
      storage.watched[id] = nil
      log("DIRECTOR locomotive into the Fulgora gate at " .. storage.n)
    end
  end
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
  -- The zoom eases to the current step's (`storage.zoom_to`), like a camera operator.
  storage.zoom = storage.zoom + ((storage.zoom_to or SCENE.zoom) - storage.zoom) * 0.02
  if p.controller_type == defines.controllers.character then p.zoom = storage.zoom end
  watch()
  if storage.spider_seen and not storage.spider_gone and not player().vehicle then
    storage.spider_gone = true
    log_event("spider_jumped")
  end
  if player().vehicle and player().vehicle.name == "spidertron" then storage.spider_seen = true end
  local step = steps[storage.step]
  if not step then return end
  if step.wait and storage.n - storage.since < step.wait then return end
  if step.until_ and not step.until_() then return end
  if step.run then step.run() end
  storage.step, storage.since = storage.step + 1, storage.n
end)
