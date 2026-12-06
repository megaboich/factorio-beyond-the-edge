local Construction = require("scripts.construction")
local Gate = require("scripts.gate")
local Gui = require("scripts.gui")
local Transfer = require("scripts.transfer")
local Destinations = require("scripts.destinations")
local Railway = require("scripts.railway")
local Routes = require("scripts.routes")
local Ltn = require("scripts.ltn")
local Cybersyn = require("scripts.cybersyn")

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
  Railway.hooks.sent = function(candidates, clone, car, neighbours)
    for i = 1, #ACTIVE_DISPATCHERS do
      if ACTIVE_DISPATCHERS[i].carriage_sent(candidates, clone, car, neighbours) then
        return
      end
    end
  end
  Railway.hooks.arrived = function(train)
    for i = 1, #ACTIVE_DISPATCHERS do
      ACTIVE_DISPATCHERS[i].arrived(train)
    end
  end
end

-- A gate going: active dispatchers hear of it while its entity is still valid, then its rails are cleared.
local function gate_removed(id, record)
  for i = 1, #ACTIVE_DISPATCHERS do
    if ACTIVE_DISPATCHERS[i].gate_removed then
      ACTIVE_DISPATCHERS[i].gate_removed(id)
    end
  end
  Railway.gate_removed(id, record)
end

local UPDATE_TICKS = 30
local SITE = "bte-stargate-construction-site"
local ASSEMBLING = "bte-stargate-assembling"
local GATE = "bte-stargate"
local COMPANIONS = {
  "bte-stargate-side-block", "bte-stargate-cabinet-block", "bte-stargate-rack-block",
  "bte-stargate-body", "bte-stargate-top", "bte-stargate-veil", "bte-stargate-veil-top",
  "bte-stargate-site-frost", "bte-stargate-thermometer", "bte-stargate-capacitor",
  "bte-stargate-rail", "bte-stargate-rail-hidden", "bte-stargate-station",
  "bte-stargate-exit-signal", "bte-stargate-entry-signal", "bte-stargate-entry-control",
  "bte-stargate-tug"
}
local CLONED = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING},
  {filter = "name", name = GATE}
}
for i = 1, #COMPANIONS do
  CLONED[#CLONED + 1] = {filter = "name", name = COMPANIONS[i]}
end
local BUILT = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING},
  {filter = "name", name = GATE}
}
local REMOVED = {
  {filter = "name", name = SITE},
  {filter = "name", name = ASSEMBLING},
  {filter = "name", name = GATE}
}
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
  Transfer.init_storage()
  Railway.rebuild()
  Routes.init_storage()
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
  register_dispatchers()
end)
script.on_configuration_changed(rebuild)
script.on_load(register_dispatchers)

local function built(entity)
  if entity.name == GATE then
    Gate.register(entity)
  elseif entity.name == ASSEMBLING then
    Construction.register_assembling(entity)
  elseif entity.type == "train-stop" then
    Routes.invalidate()
  else
    Construction.register(entity)
  end
end

local function removed(entity)
  if entity.name == GATE then
    Gate.removed(entity, gate_removed)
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
    built(event_data.entity)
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
    removed(event_data.entity)
  end, REMOVED)
end

script.on_event(defines.events.on_entity_cloned, function(event_data)
  local entity = event_data.destination
  if not (entity and entity.valid) then
    return
  end
  local name = entity.name
  if name == GATE or name == SITE or name == ASSEMBLING then
    -- Clear any companions cloned in the same batch before registering fresh ones.
    local p = entity.position
    for _, stray in pairs(entity.surface.find_entities_filtered({
        name = COMPANIONS, area = {{p.x - 6, p.y - 6}, {p.x + 8, p.y + 8}}})) do
      if stray.valid then
        stray.destroy()
      end
    end
    built(entity)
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
end)
-- Gates fed in full run their steady draw without the script (scripts/power_bank.lua, direct mode);
-- this checks the network gave it.
script.on_nth_tick(60, Gate.check_power)
script.on_nth_tick(Gate.TRANSFER_TICKS, function()
  Gate.update(Transfer.start)
  Railway.check()
end)
-- Gates charge every tick. Ripples, arrivals, and the run out of the ring are timed per tick,
-- only while someone travels.
script.on_event(defines.events.on_tick, function()
  Gate.collect()
  if (storage.transfers and next(storage.transfers)) or (storage.exits and next(storage.exits)) then
    Transfer.update()
  end
  if Railway.active() then
    Railway.update()
  end
end)

script.on_event({defines.events.on_cutscene_cancelled, defines.events.on_cutscene_finished}, Transfer.on_cutscene_cancelled)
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
script.on_event(defines.events.on_gui_click, Gui.on_click)
script.on_event(defines.events.on_gui_text_changed, Gui.on_text_changed)
script.on_event(defines.events.on_gui_confirmed, Gui.on_confirmed)
script.on_event(defines.events.on_gui_selection_state_changed, Gui.on_selection_changed)
script.on_event(defines.events.on_gui_elem_changed, Gui.on_elem_changed)
script.on_event(defines.events.on_gui_checked_state_changed, Gui.on_checked)
script.on_event(defines.events.on_player_changed_surface, Gui.on_surface_changed)
script.on_event(defines.events.on_player_controller_changed, function(event_data)
  Gui.on_controller_changed(event_data)
  Transfer.on_controller_changed(event_data)
end)
script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, Gui.on_display_changed)
script.on_event(defines.events.on_research_finished, function()
  Gui.update()
end)
script.on_event(defines.events.on_pre_surface_deleted, function(event_data)
  Construction.surface_deleted(event_data.surface_index)
  Gate.surface_deleted(event_data.surface_index, gate_removed)
  Destinations.clear_cache()
end)
script.on_event(defines.events.on_surface_deleted, function()
  Destinations.clear_cache()
end)
script.on_event(defines.events.on_forces_merging, function(event_data)
  Gate.forces_merging(event_data.source, event_data.destination)
  Destinations.clear_cache()
  Routes.invalidate()
end)

-- Lets the headless runtime tests drive what the window does; registered only alongside their helper mods
-- (and the demo video director in media-posts/, which pairs a gate on camera).
if script.active_mods["bte-stargate-runtime-test"] or script.active_mods["bte-stargate-ltn-test"]
  or script.active_mods["bte-stargate-cybersyn-test"] or script.active_mods["bte-video-director"] then
  -- A chunk list ({{x, y}, ...}) as a "charted" check for Destinations, or nil.
  local function charted_set(charted)
    if not charted then
      return nil
    end
    local set = {}
    for _, chunk in pairs(charted) do
      set[chunk[1] .. "," .. chunk[2]] = true
    end
    return function(_, chunk) return set[chunk.x .. "," .. chunk.y] == true end
  end

  remote.add_interface("bte-stargate-test", {
    set_name = function(id, name)
      Gate.set_name(Gate.get(id), name)
    end,
    -- The gate networks Cybersyn 2 sees, as surface name to the name of its network's first surface.
    -- The trains Cybersyn 2 has handed over that are still on their way, or were lost.
    cybersyn_records = function()
      local count = 0
      local cs = storage.cybersyn
      for _, list in pairs({cs and cs.trains or {}, cs and cs.moving or {}, cs and cs.failed or {}}) do
        for _ in pairs(list) do
          count = count + 1
        end
      end
      return count
    end,
    cybersyn_networks = function()
      local result = {}
      for surface, root in pairs(storage.cybersyn and storage.cybersyn.networks or {}) do
        result[game.get_surface(surface).name] = game.get_surface(root).name
      end
      return result
    end,
    ltn_links = function()
      return table_size(storage.ltn and storage.ltn.links or {})
    end,
    ltn_records = function()
      local ltn = storage.ltn
      return table_size(ltn and ltn.homes or {}) + table_size(ltn and ltn.moving or {})
    end,
    state = function(id)
      local record = Gate.get(id)
      return record and {name = record.name, partner = record.partner, enabled = record.enabled, open = record.open}
    end,
    pair = function(a, b)
      return Gate.pair(Gate.get(a), b and Gate.get(b))
    end,
    can_pair = function(force)
      return Gate.can_pair(game.forces[force])
    end,
    can_station = function(force)
      return Railway.can_enable(game.forces[force])
    end,
    rebuild = rebuild,
    force_legacy_state = function(a, b, mode)
      local ra, rb = Gate.get(a), b and Gate.get(b) or nil
      if ra and rb then
        ra.partner, rb.partner = b, a
      end
      if ra and mode then
        ra.railway = mode
      end
    end,
    set_enabled = function(id, enabled)
      Gate.set_enabled(Gate.get(id), enabled)
    end,
    set_keep_charged = function(id, keep)
      Gate.set_keep_charged(Gate.get(id), keep)
    end,
    rail_transfers = function()
      return #storage.rail_transfers
    end,
    rail_guards = function()
      return table_size(storage.rail_guard or {})
    end,
    active_gates = function()
      return table_size(storage.active_gates or {})
    end,
    exits = function()
      return table_size(storage.exits or {})
    end,
    keep_charged = function(id)
      local record = Gate.get(id)
      return record and record.keep_charged == true
    end,
    write_condition_values = function(id, signal, comparator_index, constant_text)
      Gui.write_condition_values(Gate.get(id), signal, comparator_index, constant_text)
    end,
    set_station = function(id, mode)
      return Railway.set_mode(Gate.get(id), mode)
    end,
    -- Makes a station gate look built by an earlier layout: no hidden rails, the station at the ring.
    forget_layout = function(id)
      local record = Gate.get(id)
      for _, rail in pairs(record.rails) do
        if rail.valid and rail.name == "bte-stargate-rail-hidden" then
          rail.destroy()
        end
      end
      record.station.teleport({record.station.position.x, record.station.position.y - 4})
      record.rail_layout = nil
    end,
    station = function(id)
      return Railway.station(Gate.get(id))
    end,
    can_enter = function(entity, id)
      return Transfer.can_enter(entity, {entity = {unit_number = id}})
    end,
    mark_arrived = function(entity, id)
      Transfer.mark_arrived(entity, Gate.get(id).entity)
    end,
    is_open = function(id)
      return Gate.is_open(Gate.get(id))
    end,
    circuit_allows = function(id)
      return Gate.circuit_allows(Gate.get(id))
    end,
    charge = function(id)
      return Gate.charge(Gate.get(id))
    end,
    -- Empties the store and returns what arrived from the network in the last update.
    take_charge = function(id)
      return Gate.take_charge(Gate.get(id))
    end,
    set_charge = function(id, joules)
      local store = Gate.get(id).bank
      store.charge = joules
      store.decay_from = nil
    end,
    bank = function(id)
      return Gate.get(id).bank
    end,
    power_flow = function(id)
      return Gate.power_flow(Gate.get(id))
    end,
    destinations = function(force)
      local names = {}
      for _, surface in pairs(Destinations.surfaces(game.forces[force])) do
        names[#names + 1] = surface.name
      end
      return names
    end,
    -- `charted`, if given, lists the chunks to treat as charted ({{x, y}, ...}); headless runs never chart.
    uncharted_candidates = function(force, surface, charted)
      return Destinations.candidate_count(game.forces[force], game.get_surface(surface), charted_set(charted))
    end,
    random_location = function(force, surface, name, charted)
      local position = Destinations.location(game.forces[force], game.get_surface(surface), name, charted_set(charted))
      return position and {x = position.x or position[1], y = position.y or position[2]}
    end,
    destination = function(id, x, y)
      local surface, position = Gate.destination(Gate.get(id), {x = x, y = y})
      return surface and {surface = surface.name, x = position.x or position[1], y = position.y or position[2]}
    end
  })
end
