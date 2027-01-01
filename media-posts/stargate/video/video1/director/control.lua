-- Films one clip of clips.lua (picked by clip.lua, written by record.sh). Every take starts the
-- same way from the save: on tick 1 the train is sent to its first stop, so the game plays out
-- identically and clips filmed in separate takes match tick for tick (Factorio is deterministic).
-- A black frame covers everything outside the clip, so the recording can be cut exactly.
--
-- Events of the trip, logged as "DIRECTOR event <name> <tick>" and copied into clips.lua by hand:
--   sent       the lead locomotive goes into the Nauvis gate
--   gone       the last carriage has gone in
--   arrived    the whole train is out on Vulcanus
--   stopped    it stops at its station there
--   loaded     it leaves the station
--   back       the lead locomotive goes into the Vulcanus gate
--   back_gone  the last carriage has gone in
local CLIPS = require("clips")
local CLIP = CLIPS[require("clip")]
-- Clips with a `scene` play out a scripted scene of their own instead of the train trip.
if CLIP.scene then
  require(CLIP.scene)
  return
end

---@param from MapPosition.struct
---@param to MapPosition.struct
---@param rate number
---@return MapPosition.struct
local function ease_to(from, to, rate)
  return {x = from.x + (to.x - from.x) * rate, y = from.y + (to.y - from.y) * rate}
end

---@param p LuaPlayer
---@param surface LuaSurface|string
---@param on boolean
local function blackout(p, surface, on)
  if storage.black and (not on or storage.black_surface ~= surface) then
    storage.black.destroy()
    storage.black = nil
  end
  if on and not storage.black then
    storage.black = rendering.draw_rectangle{color = {0, 0, 0, 1}, filled = true,
      left_top = {-100000, -100000}, right_bottom = {100000, 100000}, surface = surface, players = {p}}
    storage.black_surface = surface
  end
end

---@param p LuaPlayer
local function hide_gui(p)
  local v = p.game_view_settings
  for _, key in pairs{"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu",
    "show_alert_gui", "show_quickbar", "show_shortcut_bar", "show_surface_list", "show_tool_bar",
    "show_hotkey_suggestions", "show_entity_tooltip", "update_entity_selection", "show_pins_gui",
    "show_map_view_options", "show_crafting_queue"} do v[key] = false end
  -- No alt-mode icons: they cover the wagons.
  v.show_entity_info = false
  p.clear_selected_entity()
  -- Mod buttons (Helmod, LTN Manager) sit in the top GUI, outside the game view settings.
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do
      child.visible = false
    end
  end
end

---@param name string
local function event(name)
  if not storage.events[name] then
    storage.events[name] = storage.n
    log("DIRECTOR event " .. name .. " " .. storage.n)
  end
end

-- The far end of `loco`'s train: the carriage that goes into a gate last.
---@param loco LuaEntity
---@return LuaEntity?
local function tail_of(loco)
  local train = loco.train
  ---@cast train -nil
  return train.front_stock == loco and train.back_stock or train.front_stock
end

-- Follows the train through its trip, raising the events above.
local function track()
  local ev, loco = storage.events, storage.loco
  if loco and loco.valid then
    if ev.sent and not ev.stopped and loco.train.state == defines.train_state.wait_station then
      event("stopped")
      local t = loco.train
      ---@cast t -nil
      log("DIRECTOR at " .. tostring(t.station and t.station.backer_name) .. " fluid " .. t.get_fluid_count() .. " " .. serpent.line(loco.position))
      storage.tail = tail_of(loco)
    elseif ev.stopped and not ev.loaded and loco.train.state == defines.train_state.on_the_path then
      event("loaded")
      log("DIRECTOR left with " .. loco.train.get_fluid_count() .. " fluid")
    end
  elseif not ev.sent then
    event("sent")
  elseif not ev.arrived_lead then
    -- Its clone, the first carriage out of the partner gate.
    local a = CLIP.arrive
    storage.loco = game.surfaces[a.surface].find_entities_filtered{type = "locomotive", position = a.exit, radius = 12}[1]
    ev.arrived_lead = storage.n
  elseif ev.loaded then
    event("back")
  end
  -- Filling up takes over 20 s; a second at the station is enough to see it stop, so the director
  -- fills the wagons and the train leaves as soon as its "full" condition is met.
  if ev.stopped and not ev.loaded and storage.n == ev.stopped + 60 and loco and loco.valid then
    for _, wagon in pairs(loco.train.fluid_wagons) do
      wagon.insert_fluid({name = "molten-iron", amount = wagon.prototype.fluid_capacity})
    end
  end
  local tail = storage.tail
  if tail and not tail.valid then
    storage.tail = nil
    event(ev.loaded and "back_gone" or "gone")
  end
  if ev.gone and not ev.arrived and storage.loco and storage.loco.valid
    and #storage.loco.train.carriages == storage.cars then
    event("arrived")
  end
end

-- The shot for now: the last in CLIP.shots whose `at` event has happened.
local function current_shot()
  local chosen
  for _, shot in ipairs(CLIP.shots) do
    if not shot.at or storage.events[shot.at] then
      chosen = shot
    end
  end
  return chosen
end

-- Where the camera aims: just ahead of the locomotive, or the shot's hold point while it holds.
---@param shot GateShot
---@return MapPosition.struct?
local function target(shot)
  local loco = storage.loco
  if not (loco and loco.valid and loco.surface.name == shot.surface) or shot.hold_only then
    return shot.hold
  end
  ---@cast shot GateShot
  local p = loco.position
  local last = storage.last or p
  local vx, vy = p.x - last.x, p.y - last.y
  storage.last = p
  local since = storage.n - (shot.at and storage.events[shot.at] or 0)
  if shot.hold_ticks and since < shot.hold_ticks then
    return shot.hold
  end
  if shot.hold_within and (p.x - shot.hold.x) ^ 2 + (p.y - shot.hold.y) ^ 2 < shot.hold_within ^ 2 then
    return shot.hold
  end
  return {x = p.x + vx * (shot.lead or 20), y = p.y + vy * (shot.lead or 20)}
end

script.on_event(defines.events.on_tick, function()
  storage.n = (storage.n or 0) + 1
  local p = game.players[1]
  if not p then return end
  local n = storage.n
  if n == 1 then
    storage.events = {}
    hide_gui(p)
    -- Vehicles left standing on the tracks get run over in every take; clear them off for filming.
    local rails = {"straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail"}
    for _, name in pairs{"nauvis", "vulcanus"} do
      local surface = game.surfaces[name]
      for _, car in pairs(surface.find_entities_filtered{type = "car"}) do
        if surface.count_entities_filtered{type = rails, area = car.bounding_box} > 0 then
          log("DIRECTOR removed " .. car.name .. " on the tracks at " .. name .. " " .. serpent.line(car.position))
          car.destroy()
        end
      end
    end
    -- Daylight on every planet the clips show: Vulcanus is near black at night.
    for _, name in pairs{"nauvis", "vulcanus"} do
      game.surfaces[name].daytime = 0
      game.surfaces[name].freeze_daytime = true
    end
    local train = game.train_manager.get_train_by_id(CLIP.train)
    -- Empty (its fluid wagons arrive full of molten iron), so it stops to fill up at its export
    -- station on Vulcanus instead of going straight back through the gate.
    ---@cast train -nil
    for _, wagon in pairs(train.fluid_wagons) do
      wagon.clear_fluid_inside()
    end
    train.manual_mode = false
    train.get_schedule().go_to_station(CLIP.record)
    storage.loco = train.locomotives.front_movers[1]
    storage.tail = tail_of(storage.loco)
    storage.cars = #train.carriages
    log("DIRECTOR ready")
  end
  -- A second train, sent so that it comes out of the gate while the first goes back in.
  local second = CLIP.second
  if second and n == second.at then
    local train = game.train_manager.get_train_by_id(second.train)
    ---@cast train -nil
    for _, wagon in pairs(train.fluid_wagons) do
      wagon.clear_fluid_inside()
    end
    train.manual_mode = false
    train.get_schedule().go_to_station(second.record)
    storage.second = train.locomotives.front_movers[1]
    log("DIRECTOR second train dispatched " .. n)
  end
  if storage.second and not storage.second.valid then
    storage.second = nil
    event("second_sent")
  end
  -- Every locomotive that goes into a watched gate, for timing clips (`./record.sh plan`).
  storage.watched = storage.watched or {}
  for _, gate in pairs(CLIP.watch or {}) do
    for _, loco in pairs(game.surfaces[gate.surface].find_entities_filtered{type = "locomotive", position = gate.at, radius = 14}) do
      storage.watched[loco.unit_number] = {loco = loco, surface = gate.surface, train = loco.train.id}
    end
  end
  for id, w in pairs(storage.watched) do
    if not w.loco.valid then
      storage.watched[id] = nil
      log("DIRECTOR into " .. w.surface .. " gate: train " .. w.train .. " locomotive " .. id .. " at " .. n)
    end
  end
  -- Other mods' chat messages (LTN deliveries) would show over the picture.
  p.clear_console()
  track()
  local shot = current_shot()
  if storage.shot ~= shot then
    -- Same surface: carry the camera on, so switching shots does not jump.
    if not storage.shot or storage.shot.surface ~= shot.surface then
      storage.cam = nil
    end
    storage.shot, storage.last = shot, nil
  end
  local aim = assert(target(shot))
  -- After a hold, ease in slowly over `glide` ticks rather than snapping onto the train.
  local rate = shot.ease or 0.06
  if shot.hold_ticks then
    local since = n - (shot.at and storage.events[shot.at] or 0)
    rate = rate * math.max(0, math.min(1, (since - shot.hold_ticks) / (shot.glide or 1))) ^ 2
  end
  storage.cam = storage.cam and ease_to(storage.cam, aim, rate) or aim
  p.set_controller{type = defines.controllers.remote, surface = shot.surface, position = storage.cam}
  p.zoom = shot.zoom
  -- The clip runs between two planned event ticks (clips.lua), each with an offset.
  local first = CLIP.ticks[CLIP.start[1]] + CLIP.start[2]
  local last = CLIP.ticks[CLIP.stop[1]] + CLIP.stop[2]
  blackout(p, shot.surface, n < first or n > last)
  if n == first then log("DIRECTOR start " .. n) end
  if n == last + 60 then log("DIRECTOR done") end
end)
