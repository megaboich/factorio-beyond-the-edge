local Construction = require("scripts.construction")
local Progression = require("scripts.progression")
local Gate = require("scripts.gate")
local Gui = require("scripts.gui")
local Transfer = require("scripts.transfer")
local Destinations = require("scripts.destinations")
local Railway = require("scripts.railway")
local Riders = require("scripts.rail_riders")
local Routes = require("scripts.routes")
local Ltn = require("scripts.ltn")
local Cybersyn = require("scripts.cybersyn")
local Hazards = require("scripts.hazards")
local Review = require("scripts.settings_review")
local TravelCost = require("scripts.travel_cost")
local Events = require("scripts.events")
local Buildings = require("scripts.buildings")
require("scripts.remote_interface")

-- Enrolled logistic-train dispatcher integrations. Adding a new train manager is a matter of adding
-- its adapter module here; inactive mods are filtered out at load so vanilla runs pay zero cost.
local DISPATCHERS = {Cybersyn, Ltn}
local ACTIVE_DISPATCHERS = {}
for _, mod in ipairs(DISPATCHERS) do
  if mod.active then
    ACTIVE_DISPATCHERS[#ACTIVE_DISPATCHERS + 1] = mod
  end
end

if #ACTIVE_DISPATCHERS > 0 then
  ---@param clone LuaEntity
  ---@param car LuaEntity
  ---@param candidates integer[]
  ---@param neighbours LuaEntity[]
  ---@return GateSchedule? recovery Original schedule for stock left behind after a dispatcher takeover.
  Railway.hooks.parked = function(candidates, clone, car, neighbours)
    for i = 1, #ACTIVE_DISPATCHERS do
      local taken, recovery = ACTIVE_DISPATCHERS[i].parked(candidates, clone, car, neighbours)
      if taken then return recovery end
    end
  end
  ---@param car LuaEntity
  ---@param clone LuaEntity
  Railway.hooks.released = function(car, clone)
    for i = 1, #ACTIVE_DISPATCHERS do
      ACTIVE_DISPATCHERS[i].released(car, clone)
    end
  end
  ---@param train LuaTrain
  Railway.hooks.arrived = function(train)
    for i = 1, #ACTIVE_DISPATCHERS do
      ACTIVE_DISPATCHERS[i].arrived(train)
    end
  end
  ---@param ids integer[]
  ---@param train LuaTrain
  Railway.hooks.cut = function(ids, train)
    for i = 1, #ACTIVE_DISPATCHERS do
      ACTIVE_DISPATCHERS[i].cut(ids, train)
    end
  end
end

-- A gate going: active dispatchers hear of it, then its rails are cleared. If a script removed the gate,
-- its entity is no longer valid.
---@param id integer
---@param record StargateRecord
---@param deleting_surface integer?
local function gate_removed(id, record, deleting_surface)
  for i = 1, #ACTIVE_DISPATCHERS do
    if ACTIVE_DISPATCHERS[i].gate_removed then
      ACTIVE_DISPATCHERS[i].gate_removed(id)
    end
  end
  Railway.gate_removed(id, record, deleting_surface)
end

local UPDATE_TICKS = 30
local SITE = "bte-stargate-construction-site"
local ASSEMBLING = "bte-stargate-assembling"
local COMPANIONS = {
  "bte-stargate-side-block", "bte-stargate-cabinet-block", "bte-stargate-rack-block", "bte-stargate-receive-block",
  "bte-stargate-body", "bte-stargate-top", "bte-stargate-devices", "bte-stargate-veil", "bte-stargate-veil-top",
  "bte-stargate-site-frost", "bte-stargate-thermometer", "bte-stargate-capacitor",
  "bte-stargate-rail", "bte-stargate-rail-hidden", "bte-stargate-station",
  "bte-stargate-exit-signal", "bte-stargate-entry-signal", "bte-stargate-entry-control",
  "bte-stargate-train-block", "bte-stargate-tug", "bte-stargate-circuit-output", "bte-stargate-console",
  "bte-stargate-console-incoming", "bte-stargate-console-charge"
}
local CLONED = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING}
}
for i = 1, #COMPANIONS do
  CLONED[#CLONED + 1] = {filter = "name", name = COMPANIONS[i]}
end
local BUILT = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING},
  -- A site's ghost is checked when placed, before a kit is shipped to an occupied planet.
  {filter = "ghost_name", name = SITE}
}
local REMOVED = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING}
}
for _, name in pairs(Buildings.names) do
  for _, filters in pairs({CLONED, BUILT, REMOVED}) do filters[#filters + 1] = {filter = "name", name = name} end
end
if #ACTIVE_DISPATCHERS > 0 then
  BUILT[#BUILT + 1] = {filter = "type", type = "train-stop"}
  REMOVED[#REMOVED + 1] = {filter = "type", type = "train-stop"}
end

local function register_dispatchers()
  for i = 1, #ACTIVE_DISPATCHERS do
    if ACTIVE_DISPATCHERS[i].register then
      ACTIVE_DISPATCHERS[i].register()
    end
  end
end

local function rebuild()
  Construction.rebuild()
  Gate.rebuild(gate_removed)
  Gui.init_storage()
  Transfer.rebuild()
  Railway.rebuild()
  Routes.init_storage()
  Progression.apply_settings()
  Progression.discover()
  TravelCost.rebuild()
  if storage.ltn then
    storage.ltn.links = {}
  end
  if #ACTIVE_DISPATCHERS > 0 then
    local graph = Routes.get(true)
    for i = 1, #ACTIVE_DISPATCHERS do
      ACTIVE_DISPATCHERS[i].init_storage()
      ACTIVE_DISPATCHERS[i].sync(graph, true)
    end
  end
end

script.on_init(function()
  rebuild()
  Review.init()
  register_dispatchers()
end)
script.on_configuration_changed(function()
  rebuild()
  Review.configuration_changed()
end)
script.on_load(register_dispatchers)

---@param entity LuaEntity
---@param event GateBuildEvent?
---@param cloned boolean?
local function built(entity, event, cloned)
  if entity.type == "entity-ghost" then
    Construction.admit(entity, event)
    return
  end
  if Buildings.is_gate[entity.name] then
    -- Another mod replaced the building of a gate. That is no new gate, so no limit applies.
    if not cloned and Gate.adopt(entity) then return end
    Gate.evict(entity, gate_removed)
  end
  if entity.type ~= "train-stop" and not Construction.admit(entity, event) then return end
  if Buildings.is_gate[entity.name] then
    Gate.register(entity)
  elseif entity.name == ASSEMBLING then
    Construction.register_assembling(entity)
  elseif entity.type == "train-stop" then
    Routes.invalidate()
  else
    Construction.register(entity)
  end
end

---@param entity LuaEntity
---@param died boolean?
---@param by_script boolean?
local function removed(entity, died, by_script)
  if Buildings.is_gate[entity.name] then
    if by_script then Gate.detach(entity) else Gate.removed(entity, gate_removed, died) end
  elseif entity.name == SITE or entity.name == ASSEMBLING then
    Construction.removed(entity)
  else
    Routes.invalidate()
  end
end

for _, event in pairs({
  defines.events.on_built_entity,
  defines.events.on_robot_built_entity,
  defines.events.on_space_platform_built_entity,
  defines.events.script_raised_built,
  defines.events.script_raised_revive
}) do
  script.on_event(event, function(event_data)
    ---@cast event_data GateBuildEvent
    built(event_data.entity, event_data)
  end, BUILT)
end

for _, event in pairs({
  defines.events.on_entity_died,
  defines.events.script_raised_destroy,
  defines.events.on_player_mined_entity,
  defines.events.on_robot_mined_entity,
  defines.events.on_space_platform_mined_entity
}) do
  script.on_event(event, function(event_data)
    ---@cast event_data {name:defines.events,entity:LuaEntity}
    removed(event_data.entity, event_data.name == defines.events.on_entity_died,
      event_data.name == defines.events.script_raised_destroy)
  end, REMOVED)
end

script.on_event(defines.events.on_entity_cloned, function(event_data)
  local entity = event_data.destination
  if not (entity and entity.valid) then
    return
  end
  local name = entity.name
  if Buildings.is_gate[name] or name == SITE or name == ASSEMBLING then
    -- Clear any companions cloned in the same batch before registering fresh ones. The search goes by
    -- their boxes, which touch the footprint of a gate right beside them, so check where each one stands.
    local p = entity.position
    for _, stray in pairs(entity.surface.find_entities_filtered({
        name = COMPANIONS, area = {{p.x - 6, p.y - 6}, {p.x + 8, p.y + 8}}})) do
      if stray.valid then
        local at = stray.position
        if math.abs(at.x - p.x - 1) < 7 and math.abs(at.y - p.y - 1) < 7 then stray.destroy() end
      end
    end
    built(entity, nil, true)
  else
    entity.destroy()
  end
end, CLONED)

script.on_nth_tick(UPDATE_TICKS, function()
  Construction.update()
  Gate.prune(gate_removed)
  Railway.maintain()
  if #ACTIVE_DISPATCHERS > 0 then
    local graph = Routes.get()
    for i = 1, #ACTIVE_DISPATCHERS do
      local mod = ACTIVE_DISPATCHERS[i]
      mod.sync(graph)
      if mod.check then
        mod.check()
      end
    end
  end
  Gui.update()
  Review.update()
end)
-- Gates fed in full run their steady draw without the script (scripts/power_bank.lua, direct mode);
-- this checks the network gave it.
script.on_nth_tick(60, function()
  Gate.check_power()
  Progression.discover()
end)
script.on_nth_tick(Gate.TRANSFER_TICKS, function()
  Gate.update(Transfer.start)
  Railway.check()
end)
script.on_nth_tick(Gate.LAMP_TICKS, function()
  if storage.lamp_fades and next(storage.lamp_fades) then Gate.fade_lamps() end
  Gate.show_charges()
end)
-- Gates charge every tick. Ripples, arrivals, and the run out of the ring are timed per tick,
-- only while someone travels. So is the fade of a closing veil, only while one runs.
script.on_event(defines.events.on_tick, function()
  -- First, as nothing else may meet a gate whose building is gone.
  Gate.settle(gate_removed)
  Gate.collect()
  Gate.tick()
  if (storage.transfers and next(storage.transfers)) or (storage.exits and next(storage.exits)) then
    Transfer.update()
  end
  if Railway.active() then
    Railway.update()
  end
  if storage.veil_fades and next(storage.veil_fades) then
    Gate.fade_veils()
  end
  if Hazards.pending() then
    Hazards.update()
  end
  -- Last, as handlers of other mods can change anything.
  Events.raise()
end)

script.on_event({defines.events.on_cutscene_cancelled, defines.events.on_cutscene_finished}, function(event_data)
  ---@cast event_data EventData.on_cutscene_cancelled|EventData.on_cutscene_finished
  if not Riders.reshow(event_data) then
    Transfer.on_cutscene_cancelled(event_data)
  end
end)
script.on_event(defines.events.on_gui_opened, Gui.on_opened)
-- A gate's station renamed (by a mod, or from an old save's train stop window) renames the gate; any train-stop rename can
-- create or resolve a station-name collision with a gate.
script.on_event(defines.events.on_entity_renamed, function(event_data)
  local entity = event_data.entity
  if not entity.valid then
    return
  end
  local record = entity.name == "bte-stargate-station" and Railway.gate_of(entity)
  if record then
    Gate.set_name(record, entity.backer_name)
  elseif entity.type == "train-stop" then
    Routes.invalidate()
  end
end)
script.on_event(defines.events.on_gui_closed, Gui.on_closed)
script.on_event(defines.events.on_gui_click, function(event_data)
  if not Review.on_click(event_data) then Gui.on_click(event_data) end
end)
script.on_event(defines.events.on_gui_text_changed, Gui.on_text_changed)
script.on_event(defines.events.on_gui_confirmed, Gui.on_picker_event)
script.on_event(defines.events.on_gui_value_changed, Gui.on_picker_event)
script.on_event(defines.events.on_string_translated, Gui.on_translated)
script.on_event(defines.events.on_gui_selection_state_changed, Gui.on_selection_changed)
script.on_event(defines.events.on_gui_elem_changed, Gui.on_elem_changed)
script.on_event(defines.events.on_gui_checked_state_changed, function(event_data)
  if not Review.on_checked(event_data) then Gui.on_checked(event_data) end
end)
script.on_event(defines.events.on_runtime_mod_setting_changed, Review.setting_changed)
script.on_event(defines.events.on_gui_switch_state_changed, Gui.on_switch)
script.on_event(defines.events.on_player_changed_surface, Gui.on_surface_changed)
script.on_event(defines.events.on_player_controller_changed, function(event_data)
  Gui.on_controller_changed(event_data)
  if not Riders.reshow(event_data) then
    Transfer.on_controller_changed(event_data)
  end
end)
script.on_event(defines.events.on_pre_player_left_game, Riders.disconnect)
script.on_event(defines.events.on_player_joined_game, function(event_data)
  Riders.reshow(event_data)
  Review.joined(event_data)
end)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, function(event)
  ---@cast event EventData.on_player_display_resolution_changed|EventData.on_player_display_scale_changed
  Gui.on_display_changed(event)
  local player = game.get_player(event.player_index)
  if player then Review.fit(player) end
end)
script.on_event(defines.events.on_research_finished, function(event_data)
  Progression.mirror(event_data)
  Gui.update()
end)
script.on_event(defines.events.on_research_reversed, function(event_data)
  Progression.mirror(event_data)
  Gui.update()
end)
script.on_event(defines.events.on_pre_surface_deleted, function(event_data)
  Construction.surface_deleted(event_data.surface_index)
  Gate.surface_deleted(event_data.surface_index, function(id, record)
    gate_removed(id, record, event_data.surface_index)
  end)
  Destinations.clear_cache()
end)
script.on_event(defines.events.on_force_created, function(event_data)
  Transfer.on_force_created(event_data)
  Progression.apply_settings()
end)
script.on_event(defines.events.on_forces_merging, function(event)
  -- Keep installed station layouts and their controls usable by the surviving force.
  for name, tech in pairs(event.source.technologies) do
    if name:sub(1, 13) == "bte-stargate-" and tech.researched then
      event.destination.technologies[name].researched = true
    end
  end
end)
script.on_event(defines.events.on_surface_deleted, function()
  Destinations.clear_cache()
end)
script.on_event(defines.events.on_forces_merged, function()
  Progression.discover()
  Destinations.clear_cache()
  Routes.invalidate()
end)

-- Lets the headless runtime tests drive what the window does; registered only alongside their helper mods
-- (and the demo video director in media-posts/, which pairs a gate on camera).
if script.active_mods["bte-stargate-runtime-test"] or script.active_mods["bte-stargate-ltn-test"]
  or script.active_mods["bte-stargate-cybersyn-test"] or script.active_mods["bte-stargate-cost-test"]
  or script.active_mods["bte-stargate-swap-test"] or script.active_mods["bte-stargate-winter-test"]
  or script.active_mods["bte-stargate-cut-test"]
  or script.active_mods["bte-video-director"] then
  require("scripts.test_interface")(rebuild)
end
