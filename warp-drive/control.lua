local Drive = require("scripts.drive")
local Research = require("scripts.research")
local Gui = require("scripts.gui")
local Warp = require("scripts.warp")

local DRIVE_NAME = "bte-warp-drive-controller"
local UPDATE_TICKS = 10
local RESEARCH_UPDATE_TICKS = 60

Gui.configure({
  snapshot = Warp.snapshot,
  set_mode = Warp.set_mode,
  engage = Warp.engage,
  disengage = Warp.disengage,
  start_detector = Warp.start_detector,
  stop_detector = Warp.stop_detector
})

if script.active_mods["bte-warp-drive-runtime-test"] or script.active_mods["bte-warp-drive-gui-test"] then
  remote.add_interface("bte-warp-drive-runtime-test", {
    -- A test mod that requires these modules gets its own `storage`, so it reads records and runs
    -- window handlers through here. The returned record is a copy.
    ---@param platform_index integer
    ---@return WarpRecord?
    record = function(platform_index)
      return Drive.get(platform_index)
    end,
    ---@param name string
    ---@param event WarpGuiEvent
    gui_event = function(name, event)
      Gui.handlers[name](event)
    end,
    ---@param platform_index integer
    ---@param value number?
    ---@return number?
    reserve_energy = function(platform_index, value)
      local record = Drive.get(platform_index)
      if not record then
        return nil
      end
      return Warp.set_test_reserve(record, value)
    end,
    ---@param platform_index integer
    ---@return boolean
    engage = function(platform_index)
      local record = Drive.get(platform_index)
      return record ~= nil and Warp.engage(record)
    end,
    ---@param platform_index integer
    ---@return boolean
    disengage = function(platform_index)
      local record = Drive.get(platform_index)
      return record ~= nil and Warp.disengage(record)
    end,
    ---@param platform_index integer
    ---@return boolean
    start_detector = function(platform_index)
      local record = Drive.get(platform_index)
      return record ~= nil and Warp.start_detector(record)
    end,
    ---@param platform_index integer
    ---@return boolean
    stop_detector = function(platform_index)
      local record = Drive.get(platform_index)
      return record ~= nil and Warp.stop_detector(record)
    end,
    ---@param platform_index integer
    ---@param mode WarpMode
    ---@return boolean
    set_mode = function(platform_index, mode)
      local record = Drive.get(platform_index)
      return record ~= nil and Warp.set_mode(record, mode)
    end,
    ---@param platform_index integer
    ---@return WarpSoundState?
    sound_state = function(platform_index)
      local record = Drive.get(platform_index)
      if not record then
        return nil
      end
      return {
        state = record.state,
        detector_on = record.detector_on,
        cooldown_until = record.cooldown_until,
        last_exit_reason = record.last_exit_reason,
        charge_next_tick = record.charge_sound_next_tick,
        charge_step = record.charge_sound_step,
        warp_next_tick = record.warp_sound_next_tick,
        background_index = record.warp_background_sound_index,
        shockwaves_sent = record.shockwaves_sent,
        shockwaves = record.shockwaves and #record.shockwaves or 0,
        anomalies = record.anomalies and #record.anomalies or 0,
        active = Drive.active_records()[platform_index] ~= nil,
        direct = record.bank and record.bank.direct or nil
      }
    end,
    inject_legacy_travel_map = function()
      storage.travel_map = {
        by_location = {
          nauvis = {
            remaining = {nauvis = 4145000},
            farthest = 4145000,
            unit = 15000,
            deepest_name = "shattered-planet"
          }
        }
      }
    end
  })
end

script.on_init(function()
  Drive.init_storage()
  Research.reset_caches()
  Drive.rebuild()
end)

script.on_configuration_changed(function()
  Drive.init_storage()
  Research.reset_caches()
  Drive.rebuild()
end)

for _, event in pairs({
  defines.events.on_built_entity,
  defines.events.on_robot_built_entity,
  defines.events.on_space_platform_built_entity,
  defines.events.script_raised_built,
  defines.events.script_raised_revive
}) do
  script.on_event(event, function(event_data)
    ---@cast event_data {entity:LuaEntity,tags:Tags?}
    Drive.register_from_event(event_data)
    if event_data.tags then
      Gui.refresh_open_windows()
    end
  end, {{filter = "name", name = DRIVE_NAME}})
end

script.on_event(defines.events.on_entity_cloned, Drive.on_entity_cloned, Drive.CLONED_ENTITY_FILTERS)

for _, event in pairs({
  defines.events.on_pre_player_mined_item,
  defines.events.on_robot_pre_mined,
  defines.events.on_space_platform_pre_mined,
  defines.events.on_entity_died,
  defines.events.script_raised_destroy
}) do
  script.on_event(event, function(event_data)
    ---@cast event_data {entity:LuaEntity}
    Drive.unregister_entity(event_data.entity)
  end, {{filter = "name", name = DRIVE_NAME}})
end

for _, event in pairs({
  defines.events.on_player_built_tile,
  defines.events.on_player_mined_tile,
  defines.events.on_robot_built_tile,
  defines.events.on_robot_mined_tile,
  defines.events.on_space_platform_built_tile,
  defines.events.on_space_platform_mined_tile,
  defines.events.script_raised_set_tiles
}) do
  script.on_event(event, Warp.platform_tiles_changed)
end

script.on_nth_tick(UPDATE_TICKS, function()
  for platform_index, record in pairs(Drive.records()) do
    local ok, platform = Warp.update(record)
    if not ok then
      Drive.remove(platform_index, record)
    elseif platform then
      Drive.update_output_signals(record, platform, Research.tachyon_density)
    end
  end
  Gui.refresh_open_windows(true)
end)

script.on_event(defines.events.on_tick, function()
  local active = Drive.active_records()
  if not next(active) then
    return
  end
  for platform_index, record in pairs(active) do
    if not Warp.tick(record) then
      active[platform_index] = nil
    end
  end
end)

script.on_nth_tick(RESEARCH_UPDATE_TICKS, function()
  Warp.check_power()
  Research.update()
  Gui.refresh_open_windows()
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  Gui.refresh_for_setting(event.setting)
end)

script.on_event(defines.events.on_player_setup_blueprint, function(event)
  local player = game.get_player(event.player_index)
  local blueprint = event.record or event.stack or (player and player.blueprint_to_setup)
  Drive.tag_blueprint(blueprint, event.mapping)
end)

script.on_event(defines.events.on_entity_settings_pasted, function(event)
  if not event.source or not event.source.valid or event.source.name ~= DRIVE_NAME
      or not event.destination or not event.destination.valid or event.destination.name ~= DRIVE_NAME then
    return
  end
  local source_platform = event.source.surface.platform
  local destination_platform = event.destination.surface.platform
  local source_record = source_platform and storage.drives[source_platform.index]
  local destination_record = destination_platform and storage.drives[destination_platform.index]
  if source_record and destination_record then
    Drive.apply_settings(destination_record, Drive.serialize_settings(source_record))
    Gui.refresh_open_windows()
  end
end)
