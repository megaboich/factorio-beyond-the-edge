-- Clip 2: the player builds a gate, powers it, picks a partner, and walks through.
-- Runs as a list of steps, each waiting for its own condition, so it does not depend on planned
-- ticks. Steps log "DIRECTOR event <name> <tick>"; cut the recording with those.
--
-- The site goes up and to the right of the roboport, outside the base's power, and the rare big
-- electric pole goes on its left, wired to the rail line's big pole at (174, -169).
--
-- The camera is a remote view (moved by teleport, which keeps open windows open) that eases to each step's `focus` (a point, or the character) and
-- `zoom`, like a camera operator. The character keeps walking under it. It hands back to the
-- character's own view before the walk into the gate, whose cutscene expects it.
local compass = require("compass")
---@type string
local CLIP_NAME = require("clip")
local SCENE = require("clips")[CLIP_NAME]
local SITE = SCENE.site
local CENTER = {SITE[1] + 1, SITE[2] + 1}  -- the middle of the ring, one tile southeast of the origin
local POLE = SCENE.pole
local SPEEDUP = SCENE.speedup or 1
local EASE = 0.03

---@param name string
local function log_event(name)
  log("DIRECTOR event " .. name .. " " .. storage.n)
end

---@return LuaPlayer
local function player() return game.players[1] end
---@return LuaEntity
local function character() return player().character end

-- Walks the character towards `to` (straight north with `north`); true once it is there.
---@param to MapPosition
---@param north boolean?
---@return boolean?
local function walk_to(to, north)
  local c = character()
  local dx, dy = to[1] - c.position.x, to[2] - c.position.y
  if dx * dx + dy * dy < 0.04 then
    c.walking_state = {walking = false, direction = defines.direction.north}
    return true
  end
  local index = 0
  if not north then
    -- 8 directions of the 16, north = 0, clockwise.
    index = math.floor(math.atan2(dx, -dy) / (2 * math.pi) * 8 + 0.5) % 8
  end
  c.walking_state = {walking = true, direction = compass[index]}
end

---@param name string
---@return LuaEntity?
local function gate_named(name)
  for _, surface in pairs(game.surfaces) do
    for _, gate in pairs(surface.find_entities_filtered{name = "bte-stargate"}) do
      local state = remote.call("bte-stargate-test", "state", gate.unit_number)
      if state and state.name == name then return gate end
    end
  end
end

---@param name string
---@return LuaEntity?
local function find(name)
  return game.surfaces["nauvis"].find_entities_filtered{name = name, position = SITE, radius = 4}[1]
end

-- Places an item from the character's inventory, with the build sound. By script rather than from
-- the cursor: building from the remote view would only place a ghost.
---@param name string
---@param quality string?
---@param position MapPosition
---@return LuaEntity
local function build(name, quality, position)
  local p, c = player(), character()
  c.get_main_inventory().remove{name = name, quality = quality, count = 1}
  local entity = game.surfaces["nauvis"].create_entity{name = prototypes.item[name].place_result.name,
    quality = quality, position = position, force = p.force, raise_built = true}
  p.play_sound{path = "utility/build_large", position = position}
  return assert(entity)
end

-- Robots fill every filtered slot of the site from the buffer chest: one request per slot.
---@param site LuaEntity
local function request(site)
  local inventory = site.get_inventory(defines.inventory.chest)
  local plans = {}
  for i = 1, #inventory do
    ---@cast inventory -nil
    local filter = inventory.get_filter(i)
    if filter then
      plans[#plans + 1] = {id = {name = filter.name}, items = {in_inventory = {
        {inventory = defines.inventory.chest, stack = i - 1, count = prototypes.item[filter.name].stack_size}}}}
    end
  end
  site.surface.create_entity{name = "item-request-proxy", target = site, modules = plans,
    position = site.position, force = site.force}
end

---@param entity LuaEntity?
local function open_gui(entity)
  local p = player()
  if p.connected and entity then p.opened = entity end
end

local function close_gui()
  local p = player()
  if p.connected then p.opened = nil end
end

-- Steps run in order. A step starts once the one before it finishes, sets the camera (`focus`,
-- `zoom`), then waits `wait` ticks and for `until_` to hold, then runs `run`.
local steps = {
  {focus = "character", zoom = 1.1, wait = 120},
  {focus = "character", zoom = 1.1, until_ = function() return walk_to(SCENE.build_from) end},
  {focus = CENTER, zoom = 1.1, wait = 45, run = function()
    build("bte-stargate-construction-kit", "normal", SITE)
    log_event("placed")
  end},
  -- The site's window: empty slots, a second; the requests, a second; then robots fill it.
  {wait = 60, run = function() open_gui(find("bte-stargate-construction-site")) log_event("inventory") end},
  {wait = 60, run = function()
    request(assert(find("bte-stargate-construction-site")))
    log_event("requested")
  end},
  {focus = SCENE.robots, zoom = 1.1, wait = 60},
  -- The 60 s assembly, played faster.
  {until_ = function() return find("bte-stargate-construction-site") == nil end, run = function()
    close_gui()
    log_event("assembling")
    game.speed = SPEEDUP
  end},
  {focus = CENTER, zoom = 1.1, until_ = function() return find("bte-stargate") ~= nil end, run = function()
    game.speed = 1
    log_event("finished")
  end},
  {wait = 180, run = function() open_gui(find("bte-stargate")) log_event("unpowered") end},
  {zoom = 1.1, wait = 300, run = close_gui},
  {focus = "character", zoom = 1.1, until_ = function() return walk_to(SCENE.pole_from) end},
  {wait = 30, run = function()
    local pole = build("big-electric-pole", "rare", POLE)
    log("DIRECTOR pole " .. pole.electric_network_id .. " neighbours "
      .. #pole.get_wire_connector(defines.wire_connector_id.pole_copper, true).connections)
    log_event("powered")
  end},
  {focus = SCENE.charge_view, zoom = 1.1, wait = 120, run = function() open_gui(find("bte-stargate")) log_event("settings") end},
  -- Hold on the partner list (the video overlay points it out from "highlight"), pick Gleba gate 2,
  -- and hold on the pick.
  {wait = 90, run = function() log_event("highlight") end},
  {wait = 90, run = function()
    local gate, other = find("bte-stargate"), gate_named(SCENE.partner)
    log("DIRECTOR partner " .. tostring(other and other.surface.name))
    assert(other, "Director cannot find " .. SCENE.partner)
    ---@cast gate -nil
    assert(remote.call("bte-stargate-test", "pair", gate.unit_number, other.unit_number), "Director could not select the destination")
    -- The window rebuilds its list after a pick from the window itself; reopen it to show the pick.
    close_gui()
    open_gui(gate)
    log_event("paired")
  end},
  {wait = 180},
  {wait = 60, run = function()
    close_gui()
    log_event("closed")
    local id = find("bte-stargate").unit_number
    assert(remote.call("bte-stargate-test", "set_enabled", id, true), "Director could not activate the pair")
  end},
  {until_ = function()
    local state = remote.call("bte-stargate-test", "state", find("bte-stargate").unit_number)
    assert(state.enabled and storage.n - storage.since < 3600, "Director timed out waiting for the powered pair")
    return state.open
  end, run = function() log_event("charged") end},
  -- Five tiles south of the ring, in line with its middle, then straight north into it.
  {focus = "character", zoom = 1.1, until_ = function() return walk_to(SCENE.walk_from) end},
  {wait = 60, run = function()
    -- Back to the character's own view (the camera is on it already) for the jump's cutscene.
    local p = player()
    if p.controller_type == defines.controllers.remote then p.exit_remote_view() end
    p.zoom = storage.zoom
    storage.cam = nil
    -- The start of the next video: the character in front of the open gate, paired with Gleba.
    if SCENE.save_as then
      game.auto_save(SCENE.save_as)
      log_event("saved")
    end
  end},
  {until_ = function()
    local c = character()
    if not c or c.surface.name ~= "nauvis" then return true end
    walk_to({CENTER[1], CENTER[2] - 10}, true)
  end, run = function() log_event("jumped") end},
  {until_ = function()
    local p = player()
    return p.controller_type == defines.controllers.character and p.character and p.character.surface.name ~= "nauvis"
      and p.character.surface.name ~= "bte-stargate-limbo"
  end, run = function() log_event("arrived") end},
  {wait = 180, run = function() log_event("end") end},
  {wait = 60, run = function() log("DIRECTOR done") end},
}

---@param p LuaPlayer
local function start(p)
  storage.step, storage.since = 1, 1
  -- The hidden-GUI view of the train clips, but the windows the player opens still show.
  local v = p.game_view_settings
  -- No controller GUI: it would frame the remote view with a "Remote view" bar.
  for _, key in pairs{"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu", "show_alert_gui", "show_quickbar",
    "show_shortcut_bar", "show_surface_list", "show_tool_bar", "show_hotkey_suggestions", "show_pins_gui",
    "show_map_view_options", "show_crafting_queue", "show_entity_info"} do v[key] = false end
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = false end
  end
  for _, name in pairs{"nauvis", "gleba"} do
    game.surfaces[name].daytime = 0
    game.surfaces[name].freeze_daytime = true
  end
  -- The base cannot also carry the 1 GW of an open gate: switch off the other gates on Nauvis.
  for _, gate in pairs(game.surfaces["nauvis"].find_entities_filtered{name = "bte-stargate"}) do
    remote.call("bte-stargate-test", "set_enabled", gate.unit_number, false)
    log("DIRECTOR disabled gate at " .. serpent.line(gate.position))
  end
  character().insert{name = "big-electric-pole", quality = "rare", count = 1}
  storage.cam, storage.zoom = character().position, steps[1].zoom
  log("DIRECTOR ready")
end

-- The camera operator: eases the remote view to the current focus and zoom.
---@param p LuaPlayer
local function film(p)
  if not storage.cam then return end
  local aim = storage.focus == "character" and character().position or storage.focus
  if type(aim) == "table" then
    aim = {x = aim.x or aim[1], y = aim.y or aim[2]}
    storage.cam = {x = storage.cam.x + (aim.x - storage.cam.x) * EASE, y = storage.cam.y + (aim.y - storage.cam.y) * EASE}
  end
  storage.zoom = storage.zoom + (storage.target_zoom - storage.zoom) * EASE
  if p.connected then
    if p.controller_type ~= defines.controllers.remote then
      p.set_controller{type = defines.controllers.remote, surface = "nauvis", position = storage.cam}
    else
      p.teleport(storage.cam)
    end
    p.zoom = storage.zoom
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
  local step = steps[storage.step]
  if step and not storage.started then
    storage.started = true
    if step.focus then storage.focus = step.focus end
    storage.target_zoom = step.zoom or storage.target_zoom
  end
  film(p)
  if not step then return end
  local elapsed = storage.n - storage.since
  if step.wait and elapsed < step.wait then return end
  if step.until_ and not step.until_() then return end
  if step.run then step.run() end
  storage.step, storage.since, storage.started = storage.step + 1, storage.n, false
end)
