local CircuitSignals = require("__bte-warp-drive__/scripts/circuit_signals")
local Drive = require("__bte-warp-drive__/scripts/drive")
local Gui = require("__bte-warp-drive__/scripts/gui")
local Research = require("__bte-warp-drive__/scripts/research")
local Warp = require("__bte-warp-drive__/scripts/warp")

local POWER_INTERFACE_NAME = "bte-warp-drive-power-interface"
local SHIP_LOAD_NAME = "bte-warp-drive-test-ship-load"

---@class ConnectedTestPlatform : LuaSpacePlatform
---@field space_connection LuaSpaceConnectionPrototype

---@class ActiveTestDrive : WarpRecord
---@field lightning_bounds WarpBounds

---@param message string
local function fail(message)
  local phase = storage.runtime_test and storage.runtime_test.phase or "initialization"
  error("WARP_TEST_FAIL [" .. phase .. "]: " .. message)
end

local PHASE_DEADLINES = {
  detector_gui = 660,
  practical_transition = 10,
  warp_ramp = 560,
  speed_grace = 620,
  exit_lockout = 610,
  reserve_brownout = 130,
  post_warp_lockout = 950,
  circuit_and_revocation = 30,
  relocation = 30,
  audit_regressions = 130
}

---@param name string
local function set_phase(name)
  storage.runtime_test.phase = name
  storage.runtime_test.started_at = game.tick
  remote.call("aaa-bte-warp-drive-speed-test", "set_phase", name)
end

---@return integer
local function phase_elapsed()
  return game.tick - storage.runtime_test.started_at
end

-- What the drive publishes on the signal `name`, or nil without one. A reading of 0 has no slot.
---@param name string
---@return number?
local function circuit_signal(name)
  local platform = storage.platform
  local output = platform.surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"})[1]
  local section = output and output.get_or_create_control_behavior().get_section(1)
  if section then
    for index = 1, section.filters_count do
      local filter = section.get_slot(index)
      if filter.value and filter.value.name == name then
        return filter.min
      end
    end
  end
end

---@param platform LuaSpacePlatform
---@return LuaEntity[]
local function charge_buffers(platform)
  return platform.surface.find_entities_filtered({name = POWER_INTERFACE_NAME})
end

---@param platform LuaSpacePlatform
---@return LuaEntity
local function charge_buffer(platform)
  return charge_buffers(platform)[1]
end

---@param platform LuaSpacePlatform
---@return number
local function reserve_energy(platform)
  return remote.call("bte-warp-drive-runtime-test", "reserve_energy", platform.index)
end

---@param platform LuaSpacePlatform
---@param energy number
local function set_reserve_energy(platform, energy)
  remote.call("bte-warp-drive-runtime-test", "reserve_energy", platform.index, energy)
end

-- The drive-core overlay animations drawn on `entity`, sorted and comma-joined.
-- The glow overlay's tint; charging and detecting share one neutral sheet, tinted blue or green.
---@param entity LuaEntity
---@return Color?
local function glow_color(entity)
  for _, object in pairs(rendering.get_all_objects("bte-warp-drive")) do
    if object.type == "animation" and object.target.entity == entity and object.animation:sub(-5) == "-glow" then
      return object.color
    end
  end
end

---@param entity LuaEntity
---@return string
local function overlay_names(entity)
  local names = {}
  for _, object in pairs(rendering.get_all_objects("bte-warp-drive")) do
    if object.type == "animation" and object.target.entity == entity then
      names[#names + 1] = object.animation
    end
  end
  table.sort(names)
  return table.concat(names, ",")
end

-- Warp lightning strikes only around the drive: every bolt (25 tiles south of its cloud at the
-- entity position) lands within 10 tiles of it, never in open space.
---@param platform LuaSpacePlatform
local function check_lightning_placement(platform)
  local drive = storage.drive.position
  for _, lightning in pairs(platform.surface.find_entities_filtered({type = "lightning"})) do
    local p = lightning.position
    local dx, dy = p.x - drive.x, p.y + 25 - drive.y
    if lightning.name ~= "bte-warp-drive-lightning" then
      fail("unexpected lightning during warp: " .. lightning.name)
    elseif dx * dx + dy * dy > 10.01 * 10.01 then
      fail(string.format("warp lightning struck away from the drive: x=%s y=%s", p.x, p.y))
    end
  end
end

---@param platform LuaSpacePlatform
---@return integer
local function field_hums(platform)
  return #platform.surface.find_entities_filtered({name = "bte-warp-drive-field-hum"})
end

---@param platform LuaSpacePlatform
---@return WarpSoundState
local function sound_state(platform)
  local sound = remote.call("bte-warp-drive-runtime-test", "sound_state", platform.index)
  ---@cast sound WarpSoundState
  return assert(sound)
end

---@param parent LuaGuiElement
---@param name string
---@return LuaGuiElement?
local function find_gui_element(parent, name)
  if parent.name == name then
    return parent
  end
  for _, child in pairs(parent.children) do
    local result = find_gui_element(child, name)
    if result then
      return result
    end
  end
end

---@param frame LuaGuiElement
---@param record WarpRecord
local function assert_research_gui_snapshot(frame, record)
  local snapshot = Research.snapshot(record)
  local branch = frame and find_gui_element(frame, "bte_warp_drive_research_branch")
  local bonus = frame and find_gui_element(frame, "bte_warp_drive_research_bonus")
  local graph = frame and find_gui_element(frame, "bte_warp_drive_density_graph")
  local graph_pos = frame and find_gui_element(frame, "bte_warp_drive_density_graph_position")
  local bar1 = frame and find_gui_element(frame, "bte_warp_drive_density_bar_1")
  local last_bar = frame and find_gui_element(frame, "bte_warp_drive_density_bar_40")
  if not snapshot or not branch or type(branch.caption) ~= "table"
      or branch.caption[1] ~= "bte-warp-drive.branch-" .. snapshot.branch then
    fail("research GUI branch did not match its module snapshot")
  end
  if not bonus or type(bonus.caption) ~= "table"
      or bonus.caption[1] ~= "bte-warp-drive.research-rate-value"
      ---@cast snapshot -nil
      or bonus.caption[2] ~= string.format("%.2f", snapshot.bonus_rate) then
    fail("research GUI bonus estimate did not match its module snapshot")
  end
  if not graph or not graph.visible or not graph_pos or type(graph_pos.caption) ~= "table"
      or not bar1 or not last_bar
      or #bar1.parent.children < 2 or #last_bar.parent.children < 2 then
    fail("research GUI did not render the final-route tachyon density line chart")
  end
end

-- The drive's own record. This mod's copy of the Drive module has a separate `storage`.
---@param platform LuaSpacePlatform
---@return WarpRecord
local function live_record(platform)
  local record = remote.call("bte-warp-drive-runtime-test", "record", platform.index)
  ---@cast record WarpRecord?
  return assert(record)
end

-- Runs the drive's own window handler, as after a player's edit.
---@param name string
---@param event {name:defines.events?,player_index:integer,element:LuaGuiElement?}
local function gui_event(name, event)
  event.name = event.name or defines.events[name]
  ---@cast event {name:defines.events,player_index:integer,element:LuaGuiElement?,button:defines.mouse_button_type?}
  remote.call("bte-warp-drive-runtime-test", "gui_event", name, event)
end

-- Opens the window of `drive` from a remote view of its platform, as a player does.
---@param player LuaPlayer
---@param drive LuaEntity
---@return LuaGuiElement
local function open_window(player, drive)
  if player.controller_type == defines.controllers.cutscene then
    player.exit_cutscene()
  end
  if player.surface ~= drive.surface or player.controller_type ~= defines.controllers.remote then
    player.set_controller({type = defines.controllers.remote, surface = drive.surface, position = drive.position})
  end
  player.opened = drive
  return player.gui.screen.bte_warp_drive_window
end

local A_SIGNAL = {type = "virtual", name = "signal-A"}
local B_SIGNAL = {type = "virtual", name = "signal-B"}

-- Drive tags with all outputs on and the given conditions, keyed activate, deactivate,
-- detector_start, and detector_stop; omitted conditions are disabled. The outputs use the separate
-- fields of blueprints made before 0.2.1, which the drive must keep reading.
---@param conditions table<string,WarpConditionInput>?
---@return Tags
local function drive_tags(conditions)
  conditions = conditions or {}
  return {
    bte_warp_drive_mode = conditions.mode or "warp",
    bte_warp_drive_activate = conditions.activate or {enabled = false},
    bte_warp_drive_deactivate = conditions.deactivate or {enabled = false},
    bte_warp_drive_detector_start = conditions.detector_start or {enabled = false},
    bte_warp_drive_detector_stop = conditions.detector_stop or {enabled = false},
    bte_warp_drive_output_warp_enabled = true,
    bte_warp_drive_output_warp_signal = {type = "virtual", name = "signal-W"},
    bte_warp_drive_output_distance_enabled = true,
    bte_warp_drive_output_distance_signal = {type = "virtual", name = "signal-D"},
    bte_warp_drive_output_charge_enabled = true,
    bte_warp_drive_output_charge_signal = {type = "virtual", name = "signal-C"},
    bte_warp_drive_output_speed_enabled = true,
    bte_warp_drive_output_speed_signal = {type = "virtual", name = "signal-S"},
    bte_warp_drive_output_tachyon_density_enabled = true,
    bte_warp_drive_output_tachyon_density_signal = {type = "virtual", name = "signal-T"}
  }
end

---@return Tags
local function settings_test_tags()
  return {
    bte_warp_drive_activate = {enabled = true, first_signal = A_SIGNAL, comparator = "≤",
      second_signal = B_SIGNAL, constant = 73},
    bte_warp_drive_deactivate = {enabled = false, first_signal = B_SIGNAL, comparator = "=",
      constant = -5},
    bte_warp_drive_output_warp_enabled = false,
    bte_warp_drive_output_warp_signal = {type = "virtual", name = "signal-Z"},
    bte_warp_drive_output_distance_enabled = true,
    bte_warp_drive_output_distance_signal = {type = "virtual", name = "signal-D"},
    bte_warp_drive_output_charge_enabled = false,
    bte_warp_drive_output_charge_signal = {type = "virtual", name = "signal-C"},
    bte_warp_drive_output_speed_enabled = true,
    bte_warp_drive_output_speed_signal = {type = "virtual", name = "signal-S"},
    bte_warp_drive_output_tachyon_density_enabled = false,
    bte_warp_drive_output_tachyon_density_signal = {type = "virtual", name = "signal-T"}
  }
end

-- Sets the drive's circuit conditions the way a blueprint or settings paste does.
---@param conditions table<string,WarpConditionInput>?
local function configure_conditions(conditions)
  script.raise_script_revive({entity = storage.drive, tags = drive_tags(conditions)})
end

---@param platform LuaSpacePlatform
local function engage(platform)
  if not remote.call("bte-warp-drive-runtime-test", "engage", platform.index) then
    fail("the Engage button was refused although the drive was ready")
  end
end

script.on_init(function()
  if not helpers.is_valid_sprite_path(Gui.TITLE_SPRITE) then
    fail("drive window title sprite " .. Gui.TITLE_SPRITE .. " does not exist")
  end
  storage.runtime_test = {}
  set_phase("detector_gui")

  local force = game.forces["player"]
  local platform = force.create_space_platform({
    name = "Warp runtime test",
    planet = "nauvis",
    starter_pack = "space-platform-starter-pack"
  })
  if not platform then
    fail("platform creation returned nil")
  end
  platform.apply_starter_pack()

  local tiles = {}
  for x = -16, 16 do
    for y = -16, 16 do
      tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}}
    end
  end
  platform.surface.set_tiles(tiles)

  local source = platform.surface.create_entity({
    name = "bte-warp-drive-test-power-source",
    position = {-9, -8},
    force = force
  })
  local source_pole = platform.surface.create_entity({
    name = "substation",
    position = {-7, -5},
    force = force
  })
  local drive_pole = platform.surface.create_entity({
    name = "substation",
    position = {6, 4},
    force = force
  })
  local ship_load = platform.surface.create_entity({
    name = SHIP_LOAD_NAME,
    position = {-4, 0},
    force = force
  })
  if not source or not source_pole or not drive_pole or not ship_load then
    fail("could not create the real electric network for support-power testing")
  end
  ship_load.power_usage = 0
  ship_load.input_flow_limit = 0
  source.power_production = 60e9 / 60
  source.output_flow_limit = 60e9 / 60

  local drive = platform.surface.create_entity({
    name = "bte-warp-drive-controller",
    position = {0, 10},
    force = force,
    raise_built = true
  })
  if not drive then
    fail("drive creation returned nil")
  end
  local duplicate = platform.surface.create_entity({
    name = "bte-warp-drive-controller",
    position = {11, 10},
    force = force,
    raise_built = true
  })
  if duplicate and duplicate.valid then
    fail("duplicate drive survived")
  end
  local refunds = platform.surface.find_entities_filtered({
    type = "item-entity"
  })
  local refunded = false
  for _, item in pairs(refunds) do
    if item.stack and item.stack.valid_for_read and item.stack.name == "bte-warp-drive" then
      refunded = true
      item.destroy()
    end
  end
  if not refunded then
    fail("duplicate drive was not refunded")
  end

  local settings_platform = force.create_space_platform({
    name = "Warp settings paste test",
    planet = "nauvis",
    starter_pack = "space-platform-starter-pack"
  })
  if not settings_platform then
    fail("settings paste platform creation returned nil")
  end
  settings_platform.apply_starter_pack()
  local settings_tiles = {}
  for x = -16, 16 do
    for y = -16, 16 do
      settings_tiles[#settings_tiles + 1] = {
        name = "space-platform-foundation",
        position = {x, y}
      }
    end
  end
  settings_platform.surface.set_tiles(settings_tiles)
  local settings_drive = settings_platform.surface.create_entity({
    name = "bte-warp-drive-controller",
    position = {0, 10},
    force = force,
    raise_built = true
  })
  if not settings_drive then
    fail("settings paste destination creation returned nil")
  end

  platform.space_connection = "solar-system-edge-shattered-planet"
  platform.distance = 0.5
  platform.speed = 50 / 60
  platform.paused = false

  storage.platform = platform
  storage.drive = drive
  storage.power_source = source
  storage.ship_load = ship_load
  storage.settings_drive = settings_drive
  script.raise_script_revive({
    entity = drive,
    tags = settings_test_tags()
  })

  local blueprint_inventory = game.create_inventory(1)
  local blueprint = blueprint_inventory[1]
  if not blueprint.set_stack({name = "blueprint"}) then
    fail("could not create blueprint fixture")
  end
  local mapping = blueprint.create_blueprint({
    surface = platform.surface,
    force = force,
    area = {{-4, 5}, {5, 14}}
  })
  local blueprint_entity
  for entity_number, source_entity in pairs(mapping) do
    if source_entity == drive then
      blueprint_entity = entity_number
      break
    end
  end
  if not blueprint_entity then
    fail("drive was not included in blueprint fixture")
  end
  storage.drives = storage.drives or {}
  local blueprint_record = {}
  ---@cast blueprint_record WarpRecord
  Drive.apply_settings(blueprint_record, settings_test_tags())
  storage.drives[platform.index] = blueprint_record
  Drive.tag_blueprint(blueprint, mapping)
  local blueprint_tags = blueprint.get_blueprint_entity_tags(blueprint_entity)
  if not blueprint_tags or not blueprint_tags.bte_warp_drive_activate
      or blueprint_tags.bte_warp_drive_activate.comparator ~= "≤"
      or blueprint_tags.bte_warp_drive_activate.constant ~= 73
      or blueprint_tags.bte_warp_drive_deactivate.comparator ~= "="
      or blueprint_tags.bte_warp_drive_deactivate.enabled ~= false
      or blueprint_tags.bte_warp_drive_read_on ~= true
      or not blueprint_tags.bte_warp_drive_output_signals
      or blueprint_tags.bte_warp_drive_output_signals.W ~= false
      or blueprint_tags.bte_warp_drive_output_signals.D.name ~= "signal-D"
      or blueprint_tags.bte_warp_drive_output_signals.T ~= false then
    fail("blueprint did not serialize the complete drive configuration")
  end
  local ghosts = blueprint.build_blueprint({
    surface = settings_platform.surface,
    force = force,
    position = {0, -10}
  })
  local blueprint_ghost
  for _, ghost in pairs(ghosts) do
    if ghost.valid and ghost.ghost_name == "bte-warp-drive-controller" then
      blueprint_ghost = ghost
      break
    end
  end
  if not blueprint_ghost or not blueprint_ghost.tags then
    fail("blueprint did not restore drive tags onto a ghost")
  end
  settings_drive.destroy({raise_destroy = true})
  local _, restored_drive = blueprint_ghost.silent_revive({raise_revive = true})
  if not restored_drive or not restored_drive.valid then
    fail("blueprint drive could not be restored")
  end
  storage.settings_drive = restored_drive
  blueprint_inventory.destroy()
end)

script.on_event(defines.events.on_tick, function()
  local test = storage.runtime_test
  if test and test.stray_tick and game.tick == test.stray_tick + 1 then
    if test.stray_asteroid.valid then
      fail("an asteroid spawned during warp survived into the next tick")
    end
    test.stray_asteroid = nil
    test.stray_tick = nil
  end
end)

script.on_nth_tick(10, function()
  local platform = storage.platform
  local drive = storage.drive
  if not platform or not platform.valid or not drive or not drive.valid then
    fail("test objects became invalid")
  end

  local phase = storage.runtime_test.phase
  if phase == "complete" then
    return
  end
  local elapsed = phase_elapsed()
  local deadline = PHASE_DEADLINES[phase]
  if not deadline then
    fail("unknown runtime test phase")
  elseif elapsed > deadline then
    fail("phase exceeded its " .. deadline .. "-tick deadline")
  end

  -- While the detector converges on spare generation, the accumulators must not carry it: they
  -- charge from the surplus during its backoff and then discharge into it, as into any machine.
  if phase == "detector_gui" and elapsed > 70 and elapsed <= 490 then
    for _, accumulator in pairs(platform.surface.find_entities_filtered({type = "accumulator"})) do
      accumulator.energy = 0
    end
  end

  if phase == "detector_gui" and elapsed == 10 then
    storage.settings_drive.copy_settings(drive, game.players[1])
    script.raise_script_revive({entity = drive, tags = drive_tags()})
    local detector = platform.surface.find_entities_filtered({name = POWER_INTERFACE_NAME})
    if #detector ~= 1 then
      fail("expected one experimental detector")
    end
    local player = game.players[1]
    if player then
      local frame = player.gui.screen.add({type = "frame", name = "bte_warp_drive_scroll_test"})
      local scroll = frame.add({type = "scroll-pane", style = "scroll_pane_in_shallow_frame"})
      scroll.style.maximal_height = math.max(300,
        player.display_resolution.height / player.display_scale - 100)
      local content = scroll.add({type = "flow", direction = "vertical"})
      content.style.width = 512
      local row = content.add({type = "flow", direction = "horizontal"})
      local label = row.add({type = "label", caption = "Progress toward Shattered Planet"})
      label.style.width = 160
      local value = row.add({type = "label", caption = "345,000 km (8%)"})
      value.style.width = 320
      if scroll.type ~= "scroll-pane" or scroll.style.maximal_height < 300
        or content.style.minimal_width ~= 512 or label.style.minimal_width ~= 160
        or value.style.minimal_width ~= 320 then
        fail("bounded content and 33/67 status columns could not be created")
      end
      frame.destroy()
      open_window(player, drive)
    end
  elseif phase == "detector_gui" and elapsed == 20 then
    local player = game.players[1]
    if player and not player.gui.screen.bte_warp_drive_window then
      fail("opening the Warp Drive did not create its GUI")
    end
    if player then
      local frame = player.gui.screen.bte_warp_drive_window
      local mode_switch = find_gui_element(frame, "bte_warp_drive_mode_switch")
      local warp_panel = find_gui_element(frame, "bte_warp_drive_warp_panel")
      local detector_panel = find_gui_element(frame, "bte_warp_drive_detector_panel")
      local status_text = find_gui_element(frame, "bte_warp_drive_status_text")
      local route = find_gui_element(frame, "bte_warp_drive_route")
      local travel = find_gui_element(frame, "bte_warp_drive_travel")
      local warp_locked = find_gui_element(frame, "bte_warp_drive_warp_locked")
      local requirements = find_gui_element(frame, "bte_warp_drive_requirements")
      local circuit_state = find_gui_element(frame, "bte_warp_drive_detector_start_row")
      local activate = find_gui_element(frame, "bte_warp_drive_detector_start_use")
      local deactivate = find_gui_element(frame, "bte_warp_drive_detector_stop_use")
      local warp_activate = find_gui_element(frame, "bte_warp_drive_warp_circuit_panel")
      local start = find_gui_element(frame, "bte_warp_drive_boost_start")
      local stop = find_gui_element(frame, "bte_warp_drive_boost_stop")
      local warp_controls = find_gui_element(frame, "bte_warp_drive_warp_controls")
      local boost_controls = find_gui_element(frame, "bte_warp_drive_boost_controls")
      local warp_output = find_gui_element(frame, "bte_warp_drive_signal_W")
      local distance_output = find_gui_element(frame, "bte_warp_drive_signal_D")
      local charge_output = find_gui_element(frame, "bte_warp_drive_signal_C")
      local speed_output = find_gui_element(frame, "bte_warp_drive_signal_S")
      local density_output = find_gui_element(frame, "bte_warp_drive_signal_T")
      if not mode_switch or mode_switch.switch_state ~= "right" or mode_switch.enabled
        or not detector_panel or not detector_panel.visible
        or not warp_panel or warp_panel.visible
        or not status_text or (status_text.caption[1] ~= "bte-warp-drive.header-detecting"
          and status_text.caption[1] ~= "bte-warp-drive.header-detector-no-power")
        or not route or route.caption[1] ~= "bte-warp-drive.location-transit-distance"
        or not travel or not travel.visible or travel.caption[1] ~= "bte-warp-drive.travel-eta"
        or travel.caption[2][1] ~= "bte-warp-drive.travel-speed"
        or not warp_locked or not warp_locked.visible
        or not requirements or requirements.visible
        or not circuit_state or circuit_state.style.name ~= "decider_combinator_condition_frame"
        or not activate or activate.state
        or type(activate.caption) ~= "table"
        or activate.caption[1] ~= "bte-warp-drive.research-detector-start-condition"
        or not warp_activate or warp_activate.visible
        or not deactivate or deactivate.state
        or type(deactivate.caption) ~= "table"
        or deactivate.caption[1] ~= "bte-warp-drive.research-detector-stop-condition"
        or not start or start.enabled or start.caption[1] ~= "bte-warp-drive.start-detector"
        or not stop or not stop.enabled or stop.caption[1] ~= "bte-warp-drive.stop-detector"
        or not warp_controls or warp_controls.visible
        or not boost_controls or not boost_controls.visible
        or not warp_output or warp_output.parent.visible
        or not distance_output or distance_output.parent.visible
        or not charge_output or charge_output.parent.visible
        or not speed_output or speed_output.parent.visible
        or not density_output or not density_output.parent.visible then
        fail("research GUI did not open in detector mode with research-mode controls")
      end
      local platform_record = live_record(platform)
      ---@cast platform_record -nil
      assert_research_gui_snapshot(frame, platform_record)
      local default_first = find_gui_element(frame, "bte_warp_drive_activate_signal")
      if platform_record.activate.first_signal ~= nil
          or not default_first or default_first.elem_value ~= nil then
        fail("new drive preselected a circuit engagement signal")
      end
      local requirement_rows = {
        "bte_warp_drive_requirement_travel",
        "bte_warp_drive_requirement_clearance", "bte_warp_drive_requirement_cooldown",
        "bte_warp_drive_requirement_speed", "bte_warp_drive_requirement_power",
        "bte_warp_drive_requirement_acceleration"
      }
      for _, requirement_name in pairs(requirement_rows) do
        local row = find_gui_element(frame, requirement_name .. "_row")
        if not row or (row.style.top_margin or 0) ~= 0 or (row.style.bottom_margin or 0) ~= 0 then
          fail("warp checklist rows did not use uniform vertical spacing")
        end
      end
      local density = Research.snapshot(platform_record).density
      if circuit_signal("signal-T") ~= math.floor(density)
          or circuit_signal("signal-W") ~= nil
          or circuit_signal("signal-S") ~= nil
          or circuit_signal("signal-P") ~= nil then
        fail("research circuit outputs did not expose only the configured tachyon density")
      end
      -- Saves written before travel_map carried final_length and edge_depth must rebuild the cache
      -- on demand without requiring on_configuration_changed.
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
      remote.call("bte-warp-drive-runtime-test", "inject_legacy_travel_map")
      if math.abs(Research.tachyon_density(platform) - density) > 1e-6
          or not storage.travel_map.version then
        fail("stale unversioned travel_map cache was not rebuilt on demand")
      end
      local settings_platform = storage.settings_drive.surface.platform
      local settings_lab = settings_platform.surface.create_entity({
        name = "lab",
        position = {-9, -9},
        force = game.forces["player"]
      })
      if not settings_lab then
        fail("could not place laboratory on settings platform for local branch check")
      end
      open_window(player, storage.settings_drive)
      local settings_frame = player.gui.screen.bte_warp_drive_window
      local activate = settings_frame and find_gui_element(settings_frame,
        "bte_warp_drive_activate_use")
      local deactivate = settings_frame and find_gui_element(settings_frame,
        "bte_warp_drive_deactivate_use")
      local first = settings_frame and find_gui_element(settings_frame,
        "bte_warp_drive_activate_signal")
      local comparator = settings_frame and find_gui_element(settings_frame,
        "bte_warp_drive_activate_comparator")
      local second = settings_frame and find_gui_element(settings_frame,
        "bte_warp_drive_activate_second")
      local read = settings_frame and find_gui_element(settings_frame, "bte_warp_drive_read_use")
      local warp_signal = settings_frame and find_gui_element(settings_frame, "bte_warp_drive_signal_W")
      local distance_signal = settings_frame and find_gui_element(settings_frame, "bte_warp_drive_signal_D")
      local settings_record = live_record(settings_platform)
      ---@cast settings_record -nil
      assert_research_gui_snapshot(settings_frame, settings_record)
      if Research.branch(platform.surface) ~= "relay"
          or Research.branch(settings_platform.surface) ~= "local"
          or Research.snapshot(platform_record).lab_count ~= 0 then
        fail("platform without labs did not select relay (counting only planetary labs) or platform with lab did not select local")
      end
      if not activate or not activate.state or not deactivate or deactivate.state
        or not first or first.elem_value.name ~= "signal-A"
        or not comparator or comparator.selected_index ~= 5
        or not second or second.elem_value.name ~= "signal-B"
        or settings_record.activate.constant ~= 73
        or not read or not read.state
        or not warp_signal or warp_signal.elem_value ~= nil
        or not distance_signal or distance_signal.elem_value.name ~= "signal-D" then
        fail("settings paste did not preserve the complete normalized configuration")
      end
      ---@cast read -nil
      ---@cast deactivate -nil
      ---@cast first -nil
      ---@cast warp_signal -nil
      ---@cast comparator -nil
      ---@cast second -nil
      deactivate.state = true
      gui_event("on_gui_checked_state_changed", {
        player_index = player.index,
        element = deactivate
      })
      settings_record = live_record(settings_platform)
      if not settings_record.deactivate.enabled or not settings_record.activate.enabled then
        fail("enabling the deactivate condition changed the activate condition")
      end
      first.elem_value = nil
      gui_event("on_gui_elem_changed", {
        player_index = player.index,
        element = first
      })
      warp_signal.elem_value = {type = "virtual", name = "signal-W"}
      gui_event("on_gui_elem_changed", {
        player_index = player.index,
        element = warp_signal
      })
      settings_record = live_record(settings_platform)
      if settings_record.activate.first_signal ~= nil
          or first.elem_value ~= nil
          or not CircuitSignals.same(warp_signal.elem_value, Drive.output_signal(settings_record, "W")) then
        fail("cleared circuit condition signal was not empty or an output did not take its new signal")
      end
      comparator.selected_index = 6
      gui_event("on_gui_selection_state_changed", {
        player_index = player.index,
        element = comparator
      })
      settings_record = live_record(settings_platform)
      if settings_record.activate.comparator ~= "≠" then
        fail("comparator selection did not map to the stored operator")
      end
      -- The second slot opens the signal or constant dialog over the window.
      gui_event("on_gui_click", {player_index = player.index, element = second})
      local constant = find_gui_element(player.gui.screen.bte_warp_drive_picker, "bte_warp_drive_picker_constant")
      ---@cast constant -nil
      constant.text = "2147483648"
      gui_event("on_picker_event", {name = defines.events.on_gui_confirmed, player_index = player.index, element = constant})
      settings_record = live_record(settings_platform)
      if settings_record.activate.constant ~= 2147483647 or settings_record.activate.second_signal
          or player.gui.screen.bte_warp_drive_picker or not settings_frame.valid then
        fail("circuit constant text was not clamped to int32")
      end
      gui_event("on_gui_click", {player_index = player.index, element = second})
      constant = find_gui_element(player.gui.screen.bte_warp_drive_picker, "bte_warp_drive_picker_constant")
      ---@cast constant -nil
      constant.text = "-2147483649"
      gui_event("on_picker_event", {name = defines.events.on_gui_confirmed, player_index = player.index, element = constant})
      settings_record = live_record(settings_platform)
      if settings_record.activate.constant ~= -2147483648
          or second.tooltip ~= "-2147483648" then
        fail("confirmed circuit constant was not clamped and normalized")
      end
      gui_event("on_display_changed", {player_index = player.index})
      local body = find_gui_element(settings_frame, "bte_warp_drive_body")
      local expected_height = math.max(240, math.min(500,
        player.display_resolution.height / player.display_scale - 290))
      if not body or body.style.minimal_height ~= expected_height then
        fail("display change did not update GUI height")
      end
      local close = assert(find_gui_element(settings_frame, "bte_warp_drive_close"))
      gui_event("on_gui_click", {player_index = player.index, element = close})
      if player.gui.screen.bte_warp_drive_window then
        fail("close handler did not destroy the Warp Drive GUI")
      end
      open_window(player, drive)
      local closed = player.gui.screen.bte_warp_drive_window
      gui_event("on_gui_closed", {player_index = player.index, element = closed})
      if player.gui.screen.bte_warp_drive_window then
        fail("GUI-closed handler did not destroy the Warp Drive GUI")
      end
      open_window(player, drive)
      -- The game raises on_player_changed_surface once this handler returns; checked in the next step.
      player.set_controller({type = defines.controllers.remote, surface = settings_platform.surface})
    end
  elseif phase == "detector_gui" and elapsed == 30 then
    local player = game.players[1]
    if player then
      if player.gui.screen.bte_warp_drive_window then
        fail("leaving the drive's surface did not destroy the Warp Drive GUI")
      end
      local stale = open_window(player, drive)
      local stale_route = stale and find_gui_element(stale, "bte_warp_drive_route")
      if not stale_route then
        fail("could not create the stale GUI fixture")
      end
      ---@cast stale_route -nil
      stale_route.destroy()
    end
    if circuit_signal("signal-D") ~= nil
        or circuit_signal("signal-T") ~= math.floor(Research.tachyon_density(platform)) then
      fail("research mode did not suppress distance while reading tachyon density")
    end
    if not remote.call("bte-warp-drive-runtime-test", "disengage", platform.index)
        or remote.call("bte-warp-drive-runtime-test", "disengage", platform.index) then
      fail("Stop did not switch the running detector off exactly once")
    end
  elseif phase == "detector_gui" and elapsed == 40 then
    local detector = charge_buffer(platform)
    if not detector or detector.input_flow_limit ~= 0 then
      fail("Stop did not disable detector demand")
    end
    -- A start condition without a signal is incomplete and never true.
    configure_conditions({detector_start = {enabled = true, comparator = ">", constant = 0}})
  elseif phase == "detector_gui" and elapsed == 50 then
    local detector = charge_buffer(platform)
    if not detector or detector.input_flow_limit ~= 0 then
      fail("an incomplete start condition did not keep detection off")
    end
    configure_conditions()
    engage(platform)
  elseif phase == "detector_gui" and elapsed == 70 then
    local detector = charge_buffers(platform)
    -- The power bank asks adaptively through a one-tick buffer, emptied every tick.
    if #detector ~= 1 or detector[1].input_flow_limit <= 0 or detector[1].power_usage ~= 0
        or detector[1].electric_buffer_size ~= detector[1].input_flow_limit
        or detector[1].electric_interface_mode ~= defines.electric_interface_mode.secondary_input
        or detector[1].output_flow_limit ~= 0 then
      fail(string.format("experimental detector did not use one steady draw-only power interface: n=%d flow=%s usage=%s buffer=%s mode=%s out=%s",
        #detector, detector[1] and detector[1].input_flow_limit, detector[1] and detector[1].power_usage, detector[1] and detector[1].electric_buffer_size, detector[1] and detector[1].electric_interface_mode, detector[1] and detector[1].output_flow_limit))
    end
    local network = detector[1].electric_network
    local flow = network and network.parent_network.flow_last_tick
    local accumulator_capacity = 0
    for _, accumulator in pairs(platform.surface.find_entities_filtered({type = "accumulator"})) do
      local accumulator_network = accumulator.electric_network
      if accumulator_network and network
          and accumulator_network.parent_network == network.parent_network then
        accumulator_capacity = accumulator_capacity + accumulator.electric_buffer_size
      end
    end
    if not flow or math.abs(flow.accumulator_capacity - accumulator_capacity) > 1 then
      fail(string.format(
        "power interface appeared in accumulator charge: network=%s entities=%s",
        flow and flow.accumulator_capacity or "nil", accumulator_capacity))
    end
    storage.ship_load.power_usage = 200e6 / 60
    storage.ship_load.input_flow_limit = 200e6 / 60
    storage.power_source.power_production = 700e6 / 60
    storage.power_source.output_flow_limit = 700e6 / 60
    -- One tick of output: a larger buffer stores what the detector leaves unused while it backs
    -- off, then releases it all at once.
    storage.power_source.electric_buffer_size = 700e6 / 60
    storage.power_source.energy = 0
    for _, accumulator in pairs(platform.surface.find_entities_filtered({type = "accumulator"})) do
      accumulator.energy = 0
    end
  elseif phase == "detector_gui" and elapsed == 90 then
    local power = charge_buffer(platform)
    local network = power and power.electric_network
    local statistics = network and network.parent_network.statistics
    storage.runtime_test.detector_ship_input = statistics
      and statistics.get_input_count(SHIP_LOAD_NAME) or 0
    storage.runtime_test.detector_ship_input_tick = game.tick
  elseif phase == "detector_gui" and elapsed == 480 then
    local detector = charge_buffer(platform)
    local requested = detector and detector.input_flow_limit * 60 or 0
    local network = detector and detector.electric_network
    local statistics = network and network.parent_network.statistics
    local input = statistics and statistics.get_input_count(SHIP_LOAD_NAME) or 0
    local input_elapsed = game.tick - (storage.runtime_test.detector_ship_input_tick or game.tick)
    local ship_watts = input_elapsed > 0
      and (input - (storage.runtime_test.detector_ship_input or input)) * 60 / input_elapsed or 0
    if requested < 400e6 or requested > 511e6 or ship_watts < 195e6 then
      fail(string.format(
        "experimental detector did not converge on spare generation: request=%s ship=%s",
        requested, ship_watts))
    end
    local overlays = overlay_names(drive)
    if overlays ~= "bte-warp-drive-detecting-glow,bte-warp-drive-detecting-interior" then
      fail("powered tachyon detection did not show the detecting overlays: " .. overlays)
    end
    local color = glow_color(drive)
    if not color or color.g <= color.r or color.g <= color.b then
      fail("tachyon detection glow is not tinted green")
    end
    storage.power_source.power_production = 900e6 / 60
    storage.power_source.output_flow_limit = 900e6 / 60
    storage.power_source.electric_buffer_size = 900e6 / 60
  elseif phase == "detector_gui" and elapsed == 490 then
    local detector = charge_buffer(platform)
    storage.runtime_test.detector_recovery_request = detector and detector.input_flow_limit * 60 or 0
  elseif phase == "detector_gui" and elapsed == 660 then
    -- After its two-second hold the bank climbs into the 200 MW freed above.
    local detector = charge_buffer(platform)
    local requested = detector and detector.input_flow_limit * 60 or 0
    local previous = storage.runtime_test.detector_recovery_request or requested
    if requested < previous + 100e6 or requested > 711e6 then
      fail(string.format(
        "experimental detector did not climb into increased capacity: before=%s after=%s",
        previous, requested))
    end
    storage.ship_load.power_usage = 0
    storage.ship_load.input_flow_limit = 0
    storage.power_source.power_production = 60e9 / 60
    storage.power_source.output_flow_limit = 60e9 / 60
    storage.power_source.electric_buffer_size = 60e9 / 60
    remote.call("bte-warp-drive-runtime-test", "disengage", platform.index)
    game.forces["player"].technologies["bte-practical-warp-drive"].researched = true
    set_phase("practical_transition")
  elseif phase == "practical_transition" and elapsed == 10 then
    local detector = platform.surface.find_entities_filtered({name = POWER_INTERFACE_NAME})
    local charge = charge_buffers(platform)
    if #charge ~= 1 or charge[1].energy > 1 then
      fail("expected one dormant power interface after Practical research completion")
    end
    local required_charge = platform.weight * 100
    if charge[1].type ~= "electric-energy-interface" or charge[1].output_flow_limit ~= 0 then
      fail("power interface exposed the private reserve to the ship network")
    end
    local support = platform.surface.find_entities_filtered({name = "bte-warp-drive-support-load"})
    if #support ~= 0 then
      fail("legacy support interface survived migration")
    end
    local output = platform.surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"})
    if #output ~= 1 then
      fail("expected one circuit output companion")
    end
    local animation = platform.surface.find_entities_filtered({name = "bte-warp-drive-animation"})
    if #animation ~= 1 then
      fail("expected one animation companion")
    end
    script.raise_script_revive({entity = drive, tags = drive_tags()})
    -- Keep unrelated platform accumulators from affecting the controlled generation used by
    -- acceleration assertions. A later test adds an explicit ordinary secondary-input load.
    for _, accumulator in pairs(platform.surface.find_entities_filtered({type = "accumulator"})) do
      accumulator.energy = accumulator.electric_buffer_size
    end
    local asteroid = platform.surface.create_entity({
      name = "small-metallic-asteroid",
      position = {0, -30},
      velocity = {0, 0}
    })
    if not asteroid then
      fail("could not create an asteroid for warp suppression testing")
    end
    storage.runtime_test.warp_asteroid = asteroid
    platform.create_asteroid_chunks({{
      name = "metallic-asteroid-chunk",
      position = {0, -30},
      movement = {0, 0}
    }})
    platform.distance = 0.51
    platform.speed = 50 / 60
    platform.paused = false
    -- Verify operating mode exclusivity: in detector mode warp cannot engage; switching to warp
    -- mode stops the detector and allows engaging.
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "detector") then
      fail("could not switch drive into detector mode")
    end
    if not remote.call("bte-warp-drive-runtime-test", "start_detector", platform.index) then
      fail("could not start detector before mode switch check")
    end
    if remote.call("bte-warp-drive-runtime-test", "engage", platform.index) then
      fail("Engage succeeded while the drive was in detector mode")
    end
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "warp") then
      fail("could not switch drive back into warp mode")
    end
    if charge[1].input_flow_limit ~= 0 then
      fail("switching to warp mode did not clear detector power demand")
    end
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "detector") then
      fail("could not switch drive from warp to detector mode")
    end
    if sound_state(platform).detector_on then
      fail("switching to detector mode left science boost already engaged")
    end
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "warp") then
      fail("could not switch drive back into warp mode")
    end
    -- Engage starts charging at once; a full reserve then enters warp at the next update.
    engage(platform)
    if remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "detector") then
      fail("mode switch succeeded while the drive was charging for warp")
    end
    if sound_state(platform).state ~= "charging" then
      fail("Engage did not start charging immediately")
    end
    set_reserve_energy(platform, required_charge)
    set_phase("warp_ramp")
  elseif phase == "warp_ramp" and elapsed == 10 then
    local support = charge_buffer(platform)
    if not support then
      fail("power interface disappeared on warp entry")
    end
    local charge = charge_buffers(platform)
    local required_charge = platform.weight * 100
    if #charge ~= 1 or math.abs(reserve_energy(platform) - required_charge * 0.2) > 1 then
      fail(string.format(
        "warp entry did not retain 20 % of the activation charge: energy=%s required=%s",
        reserve_energy(platform), required_charge))
    end
    -- The activation shockwave, sent 46 ticks after entry, sweeps asteroids away; until it
    -- reaches them they stay.
    if not storage.runtime_test.warp_asteroid.valid
      or #platform.find_asteroid_chunks_filtered({area = {{-1, -31}, {1, -29}}}) ~= 1 then
      fail("warp entry removed asteroids before the activation shockwave reached them")
    end
    check_lightning_placement(platform)
    local overlays = overlay_names(storage.drive)
    if overlays ~= "bte-warp-drive-warp-glow,bte-warp-drive-warp-interior" then
      fail("warp entry did not switch straight to the warp overlays: " .. overlays)
    end
    -- Warp entry fires all four corner spikes at the column at once (24-tick arcs).
    local arcs = #platform.surface.find_entities_filtered({name = "bte-warp-drive-arc"})
    if arcs < 4 then
      fail("warp entry did not strike from all four spikes: " .. arcs .. " arcs")
    end
    if circuit_signal("signal-W") ~= 1 then
      fail("circuit output did not report active warp")
    end
    local speed = circuit_signal("signal-S")
    if speed ~= 500 then
      fail("circuit speed output was " .. tostring(speed) .. ", expected 500 km/s at Warp-1")
    end
  elseif phase == "warp_ramp" and elapsed >= 20 and elapsed <= 560 then
    if sound_state(platform).shockwaves > 0 then
      storage.runtime_test.shockwave_seen = true
    end
    local swept = storage.runtime_test.warp_asteroid
    if swept and not swept.valid then
      -- Warp entry is at elapsed 10. The rings leave 46 ticks later at the building's 4-tile
      -- edge and grow 2.4 tiles per tick. The asteroid and chunk sit 40 tiles ahead of the
      -- drive, 51.3 tiles along the ring's oval (0.78 deep), so the front reaches them about 20
      -- ticks after that, at elapsed 76.
      if elapsed < 66 or elapsed > 86
          or #platform.find_asteroid_chunks_filtered({area = {{-1, -31}, {1, -29}}}) ~= 0 then
        fail("the activation shockwave did not sweep the asteroid and chunk as it reached them: "
          .. "elapsed " .. elapsed)
      end
      storage.runtime_test.warp_asteroid = nil
    elseif swept and elapsed > 86 then
      fail("the activation shockwave did not sweep the asteroid in its path")
    end
    -- After the sweep, asteroids spawned during warp must go on the next tick, not wait for the
    -- 10-tick update; the on_tick handler checks it.
    if elapsed == 520 then
      storage.runtime_test.stray_asteroid = platform.surface.create_entity({
        name = "small-metallic-asteroid",
        position = {10, -40},
        velocity = {0, 0}
      })
      storage.runtime_test.stray_tick = game.tick
    end
    if elapsed == 200 then
      local overlays = overlay_names(storage.drive)
      if overlays ~= "bte-warp-drive-warp-glow,bte-warp-drive-warp-interior" then
        fail("warp did not keep the warp overlays: " .. overlays)
      end
      if field_hums(platform) ~= 1 then
        fail("warp did not create exactly one positional field hum companion")
      end
      if sound_state(platform).shockwaves_sent ~= 2 then
        fail("warp activation did not send both ship-wide shockwaves")
      end
      if not storage.runtime_test.shockwave_seen or sound_state(platform).shockwaves ~= 0 then
        fail("activation shockwaves were not drawn, or their rings were not cleaned up")
      end
      -- The small test platform's field, 128 tiles beyond it on every side, holds about 64.
      if sound_state(platform).anomalies < 50 then
        fail("warp did not fill the field with background anomalies: "
          .. sound_state(platform).anomalies)
      end
      check_lightning_placement(platform)
      local sound = sound_state(platform)
      if sound.background_index ~= 1
          or sound.warp_next_tick ~= storage.runtime_test.started_at + 310 then
        fail("warp background segment 01 was not scheduled for the end of the 5-second activation")
      end
    elseif elapsed == 560 then
      local sound = sound_state(platform)
      if sound.background_index ~= 2
          or sound.warp_next_tick ~= storage.runtime_test.started_at + 670 then
        fail("activation did not hand off to background segment 01, then schedule segment 02")
      end
    end
    if elapsed == 30 then
      local player = game.players[1]
      if player then
        local frame = player.gui.screen.bte_warp_drive_window
        ---@param name string
        ---@return LocalisedString?
        local function caption(name)
          local element = find_gui_element(frame, name)
          return element and type(element.caption) == "table" and element.caption[1]
        end
        ---@param name string
        ---@return boolean?
        local function visible(name)
          local element = find_gui_element(frame, name)
          return element and element.visible
        end
        local engage_button = find_gui_element(frame, "bte_warp_drive_engage")
        local disengage_button = find_gui_element(frame, "bte_warp_drive_disengage")
        local destination = find_gui_element(frame, "bte_warp_drive_requirement_travel")
        local acceleration_icon = find_gui_element(frame, "bte_warp_drive_requirement_acceleration_icon")
        local density_signal = find_gui_element(frame, "bte_warp_drive_signal_T")
        if caption("bte_warp_drive_status_text") ~= "bte-warp-drive.active-warp-level"
          or caption("bte_warp_drive_status_detail") ~= "bte-warp-drive.header-warp-detail"
          or visible("bte_warp_drive_status_progress")
          or caption("bte_warp_drive_route") ~= "bte-warp-drive.location-transit-distance"
          or caption("bte_warp_drive_travel") ~= "bte-warp-drive.travel-eta"
          or find_gui_element(frame, "bte_warp_drive_travel").caption[2][1]
            ~= "bte-warp-drive.travel-speed-warp"
          or not engage_button or engage_button.enabled
          or engage_button.caption[1] ~= "bte-warp-drive.engage"
          or engage_button.tooltip[1] ~= "bte-warp-drive.engage-blocked-warp"
          or not disengage_button or not disengage_button.enabled
          or disengage_button.caption[1] ~= "bte-warp-drive.disengage"
          or not visible("bte_warp_drive_warp_panel") or visible("bte_warp_drive_detector_panel")
          or visible("bte_warp_drive_warp_locked") or not visible("bte_warp_drive_requirements")
          or not visible("bte_warp_drive_field") or visible("bte_warp_drive_field_idle")
          or caption("bte_warp_drive_reserve") ~= "bte-warp-drive.charge-value"
          or caption("bte_warp_drive_reserve_detail") ~= "bte-warp-drive.field-outage"
          or caption("bte_warp_drive_requirement_acceleration") ~= "bte-warp-drive.ramp-accelerating"
          or not acceleration_icon or acceleration_icon.sprite ~= "utility/check_mark_green"
          or caption("bte_warp_drive_requirement_clearance") ~= "bte-warp-drive.requirement-clearance-clear"
          or caption("bte_warp_drive_requirement_speed") ~= "bte-warp-drive.requirement-speed-value"
          or not destination or not string.find(tostring(destination.caption[2]),
            "[space-location=shattered-planet]", 1, true)
          or caption("bte_warp_drive_activate_use") ~= "bte-warp-drive.activate-condition"
          or caption("bte_warp_drive_deactivate_use") ~= "bte-warp-drive.deactivate-condition"
          or caption("bte_warp_drive_detector_start_use") ~= "bte-warp-drive.detector-start-condition"
          or not visible("bte_warp_drive_boost_controls")
          or not visible("bte_warp_drive_signal_D_row")
          or not density_signal or density_signal.elem_value.name ~= "signal-T" then
          fail("practical GUI did not show warp in the header and the warp field in Warp mode")
        end
      end
    end
    if platform.distance <= 0.51 then
      fail("warp did not advance platform distance")
    end
    local support = charge_buffer(platform)
    if not support then
      fail("support load disappeared during powered acceleration")
    end
    if elapsed == 20 then
      local network = support.electric_network
      local source_network = storage.power_source.electric_network
      if not network or not source_network or network.parent_network ~= source_network.parent_network then
        fail("support load and power source are not on the same electric network")
      end
    end
    if elapsed == 30 then
      -- Warp tags the platform's name; renaming it mid-warp keeps the new name under the tag.
      if not string.match(platform.name,
          "^Warp runtime test %[color=cyan%]WARP%-%d%.%d%[/color%]$") then
        fail("warp did not tag the platform name: " .. platform.name)
      end
      platform.name = "Renamed in warp"
      local speed = circuit_signal("signal-S")
      local charge = charge_buffer(platform)
      local required_charge = platform.weight * 100
      if not speed or speed <= 2500 or speed >= 5000 then
        fail("warp did not begin its timed acceleration after engine speed increased")
      end
      if not charge or reserve_energy(platform) <= required_charge * 0.2
          or reserve_energy(platform) >= required_charge then
        fail(string.format(
          "delivered active power did not begin replenishing the entry reserve: energy=%s required=%s input=%s usage=%s",
          reserve_energy(platform), required_charge,
          charge and charge.input_flow_limit * 60 or "nil",
          charge and charge.power_usage * 60 or "nil"))
      end
      local minimum_watts = platform.weight * 10 * 2
      -- The power bank asks through a one-tick buffer for support, leak, and replenishment.
      if support.input_flow_limit * 60 <= minimum_watts or support.power_usage ~= 0
          or support.electric_buffer_size ~= support.input_flow_limit then
        fail("acceleration did not request support plus reserve replenishment")
      end
    elseif elapsed == 140 then
      local speed = circuit_signal("signal-S")
      if math.abs((speed or 0) - 5000) > 1 then
        fail("circuit speed output was " .. tostring(speed)
          .. ", expected 5000 km/s at Warp-2")
      end
    elseif elapsed == 500 then
      local speed = circuit_signal("signal-S")
      if math.abs((speed or 0) - 12500) > 1 then
        fail("circuit speed output was " .. tostring(speed) .. ", expected 12500 km/s at Warp-5")
      end
    elseif elapsed == 560 then
      local speed = circuit_signal("signal-S")
      local charge = charge_buffer(platform)
      local required_charge = platform.weight * 100
      if math.abs((speed or 0) - 12500) > 1 then
        fail("circuit speed output changed after reaching Warp-5")
      end
      if platform.name ~= "Renamed in warp [color=cyan]WARP-5.0[/color]" then
        fail("the platform name tag did not follow the rename and warp level: " .. platform.name)
      end
      if not charge or math.abs(reserve_energy(platform) - required_charge) > 1 then
        fail("delivered active power did not replenish the warp reserve to full")
      end
      -- With the reserve full, the draw is the Warp-5 support plus the reserve's leak (0.5 W/kg).
      local expected_watts = platform.weight * (10 * 5 + 0.5)
      if math.abs(support.input_flow_limit * 60 - expected_watts) > expected_watts * 0.001 then
        fail(string.format("Warp-5 did not draw five times the mass-scaled Warp-1 power plus the leak: %s, expected %s",
          support.input_flow_limit * 60, expected_watts))
      end
      set_phase("speed_grace")
    end
  elseif phase == "speed_grace" and elapsed == 10 then
    local support = charge_buffer(platform)
    local speed = circuit_signal("signal-S")
    if not support or speed ~= 2000 then
      fail("engine-speed loss did not lower Warp-5 immediately to Warp-2")
    end
    local player = game.players[1]
    if player then
      local frame = player.gui.screen.bte_warp_drive_window
      local acceleration = find_gui_element(frame, "bte_warp_drive_requirement_acceleration")
      local icon = find_gui_element(frame, "bte_warp_drive_requirement_acceleration_icon")
      if not acceleration or type(acceleration.caption) ~= "table"
        or acceleration.caption[1] ~= "bte-warp-drive.ramp-engine-limited"
        or not icon or icon.sprite ~= "utility/status_yellow" then
        fail("engine-limited acceleration was not shown as an orange checklist state")
      end
    end
  elseif phase == "speed_grace" and elapsed == 20 then
    ---@cast platform ConnectedTestPlatform
    local expected_distance = math.ceil((1 - platform.distance) * platform.space_connection.length)
    local distance = circuit_signal("signal-D")
    local detector = circuit_signal("signal-P")
    local density = circuit_signal("signal-T")
    local level = circuit_signal("signal-W")
    if distance ~= expected_distance or detector ~= nil
        or density ~= math.floor(Research.tachyon_density(platform)) or level ~= 2 then
      fail(string.format(
        "configurable outputs were incorrect: D=%s expected=%s P=%s T=%s W=%s",
        tostring(distance), tostring(expected_distance), tostring(detector), tostring(density),
        tostring(level)))
    end
  elseif phase == "speed_grace" and elapsed == 70 then
    local support = charge_buffers(platform)
    if #support ~= 1 or circuit_signal("signal-W") ~= 1 then
      fail("temporary low speed did not retain Warp-1")
    end
    local player = game.players[1]
    if player then
      local frame = player.gui.screen.bte_warp_drive_window
      local speed_icon = find_gui_element(frame, "bte_warp_drive_requirement_speed_icon")
      local speed_label = find_gui_element(frame, "bte_warp_drive_requirement_speed_label")
      local speed = find_gui_element(frame, "bte_warp_drive_requirement_speed")
      local status_icon = find_gui_element(frame, "bte_warp_drive_status_icon")
      local status_text = find_gui_element(frame, "bte_warp_drive_status_text")
      local status_detail = find_gui_element(frame, "bte_warp_drive_status_detail")
      if not speed_icon or speed_icon.sprite ~= "utility/status_yellow"
        or not speed_label or speed_label.style.name ~= "orange_label"
        or not speed or type(speed.caption) ~= "table"
        or speed.caption[1] ~= "bte-warp-drive.requirement-speed-warning"
        or not status_icon or status_icon.sprite ~= "utility/status_yellow"
        or not status_text or status_text.caption[1] ~= "bte-warp-drive.active-warp-level"
        or not status_detail
        or status_detail.caption[1] ~= "bte-warp-drive.requirement-speed-warning" then
        fail("speed-exit grace period was not contained in the orange checklist state")
      end
    end
  elseif phase == "speed_grace" and elapsed == 250 then
    if circuit_signal("signal-W") ~= 1 then
      fail("restored engine speed did not cancel the pending warp exit")
    end
  elseif phase == "speed_grace" and elapsed == 370 then
    if circuit_signal("signal-W") ~= 1 then
      fail("sustained low speed did not retain Warp-1 during the exit countdown")
    end
  elseif phase == "speed_grace" and elapsed == 620 then
    local support = charge_buffers(platform)
    if #support ~= 1 or (circuit_signal("signal-W") or 0) ~= 0 then
      fail("sustained low speed did not exit warp after five seconds")
    end
    local player = game.players[1]
    if player and player.gui.screen.bte_warp_drive_window then
      local frame = player.gui.screen.bte_warp_drive_window
      local status_text = find_gui_element(frame, "bte_warp_drive_status_text")
      local reason = find_gui_element(frame, "bte_warp_drive_status_detail")
      if not status_text or type(status_text.caption) ~= "table"
        or status_text.caption[1] ~= "bte-warp-drive.header-lockout"
        or not reason or type(reason.caption) ~= "table"
        or reason.caption[1] ~= "bte-warp-drive.last-deactivation-reason"
        or type(reason.caption[2]) ~= "table"
        or reason.caption[2][1] ~= "bte-warp-drive.deactivation-reason-insufficient-speed" then
        fail("normal warp exit did not show the inactive status and labeled reason")
      end
    end
    set_phase("exit_lockout")
  elseif phase == "exit_lockout" and elapsed == 10 then
    local power = charge_buffer(platform)
    local network = power and power.electric_network
    local statistics = network and network.parent_network.statistics
    if not power or power.power_usage ~= 0 or power.input_flow_limit ~= 0
        or power.electric_buffer_size ~= 1 then
      fail("inactive drive retained active electrical demand or buffer capacity")
    end
    storage.runtime_test.inactive_power_input = statistics
      and statistics.get_input_count(POWER_INTERFACE_NAME) or 0
    -- Switching to detector mode during lockout lets the Tachyon Science Boost arm and wait out
    -- the lockout.
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "detector") then
      fail("could not switch to detector mode during lockout")
    end
    if not remote.call("bte-warp-drive-runtime-test", "start_detector", platform.index) then
      fail("Start boost was refused")
    end
    local player = game.players[1]
    if player then
      local frame = player.gui.screen.bte_warp_drive_window
      if frame then
        frame.destroy()
      end
      open_window(player, drive)
      local cooldown = find_gui_element(player.gui.screen.bte_warp_drive_window,
        "bte_warp_drive_requirement_cooldown")
      if not cooldown or type(cooldown.caption) ~= "table"
          or cooldown.caption[1] ~= "bte-warp-drive.requirement-cooldown-waiting"
          or tonumber(cooldown.caption[2]) ~= math.ceil(590 / 60) then
        fail("re-entry lockout did not display whole seconds rounded up")
      end
    end
  elseif phase == "exit_lockout" and elapsed == 590 then
    local charge = charge_buffer(platform)
    if not charge then
      fail("charge buffer disappeared during the low-speed exit lockout")
    end
    local network = charge.electric_network
    local statistics = network and network.parent_network.statistics
    local input = statistics and statistics.get_input_count(POWER_INTERFACE_NAME) or 0
    if input - (storage.runtime_test.inactive_power_input or input) > 1 then
      fail("the drive consumed electrical energy during its re-entry lockout")
    end
    if sound_state(platform).active then
      fail("an inactive drive in lockout remained in storage.active_drives")
    end
    if remote.call("bte-warp-drive-runtime-test", "engage", platform.index) then
      fail("Engage was accepted during the re-entry lockout")
    end
    storage.power_source.power_production = 60e9 / 60
    storage.power_source.output_flow_limit = 60e9 / 60
  elseif phase == "exit_lockout" and elapsed == 600 then
    -- A warp exit does not re-engage by itself: the next jump needs Engage again, and with a
    -- full reserve Engage enters warp at once.
    local detector = charge_buffer(platform)
    -- The lockout ends at this update, which re-enables the interface; its power bank applies
    -- the detector's request from the next tick.
    if sound_state(platform).state ~= "idle" or not detector or detector.disabled_by_script then
      fail(string.format("the Tachyon Science Boost did not resume demand once the lockout ended: state=%s flow=%s dbs=%s",
        sound_state(platform).state, detector and detector.input_flow_limit, detector and tostring(detector.disabled_by_script)))
    end
    if not remote.call("bte-warp-drive-runtime-test", "stop_detector", platform.index) then
      fail("Stop boost was refused")
    end
    if not remote.call("bte-warp-drive-runtime-test", "set_mode", platform.index, "warp") then
      fail("could not switch back to warp mode after lockout")
    end
    set_reserve_energy(platform, platform.weight * 100)
    engage(platform)
    if sound_state(platform).state ~= "warp" then
      fail("Engage with a full reserve did not enter warp immediately")
    end
  elseif phase == "exit_lockout" and elapsed == 610 then
    local support = charge_buffer(platform)
    local charge = charge_buffer(platform)
    local required_charge = platform.weight * 100
    if not support or circuit_signal("signal-W") ~= 1 or not charge then
      fail("Engage did not re-enter warp after the low-speed exit lockout")
    end
    set_reserve_energy(platform, required_charge * 0.2)
    local warp_one_watts = platform.weight * 10
    local ship_load_watts = warp_one_watts * 2
    storage.ship_load.power_usage = ship_load_watts / 60
    storage.ship_load.input_flow_limit = ship_load_watts / 60
    local brownout_watts = ship_load_watts + warp_one_watts * 0.5
    storage.power_source.power_production = brownout_watts / 60
    storage.power_source.output_flow_limit = brownout_watts / 60
    storage.power_source.energy = 0
    for _, accumulator in pairs(platform.surface.find_entities_filtered({type = "accumulator"})) do
      accumulator.energy = 0
    end
    set_phase("reserve_brownout")
  elseif phase == "reserve_brownout" and elapsed == 10 then
    local support = charge_buffer(platform)
    local charge = charge_buffer(platform)
    local required_charge = platform.weight * 100
    local speed = circuit_signal("signal-S")
    local network = storage.power_source.electric_network
    local flow = network and network.parent_network.flow_last_tick
    -- In the brownout the drive's power bank backs off within a tick or two, so the rest of the
    -- ship keeps its power while the drive holds warp from its reserve.
    if not flow or flow.secondary_demand_usage < 0.999 then
      fail(string.format(
        "the drive did not back off and leave the ship its power in a brownout: secondary=%s/%s tertiary=%s/%s source=%s/%s load=%s support=%s",
        flow and flow.secondary_demand or "nil",
        flow and flow.secondary_demand_usage or "nil",
        flow and flow.tertiary_demand or "nil",
        flow and flow.tertiary_demand_usage or "nil",
        storage.power_source.power_production,
        storage.power_source.output_flow_limit,
        storage.ship_load.power_usage,
        support and support.power_usage or "nil"))
    end
    if not support or speed ~= 1000 or not charge
        or reserve_energy(platform) <= 0
        or reserve_energy(platform) >= required_charge * 0.2 then
      fail(string.format(
        "shared secondary brownout did not hold warp by draining reserve: speed=%s charge=%s support=%s source=%s/%s secondary=%s/%s tertiary=%s/%s transfer=%s",
        tostring(speed), reserve_energy(platform),
        support and support.power_usage or "nil",
        storage.power_source.power_production, storage.power_source.output_flow_limit,
        flow and flow.secondary_demand or "nil", flow and flow.secondary_demand_usage or "nil",
        flow and flow.tertiary_demand or "nil", flow and flow.tertiary_demand_usage or "nil",
        flow and flow.total_transfer or "nil"))
    end
    storage.ship_load.power_usage = 0
    storage.ship_load.input_flow_limit = 0
    storage.power_source.power_production = 0
    storage.power_source.output_flow_limit = 0
  elseif phase == "reserve_brownout" and elapsed == 40 then
    local support = charge_buffers(platform)
    local charge = charge_buffers(platform)
    local required_charge = platform.weight * 100
    if #support ~= 1 or #charge ~= 1 or reserve_energy(platform) <= 0
      or reserve_energy(platform) >= required_charge then
      fail("complete support-power loss did not begin draining the warp support reserve")
    end
    if circuit_signal("signal-W") ~= 1 or circuit_signal("signal-S") ~= 1000 then
      fail("drive did not maintain its current warp level while reserve power was available")
    end
  elseif phase == "reserve_brownout" and elapsed == 130 then
    local support = charge_buffers(platform)
    local charge = charge_buffers(platform)
    if #support ~= 1 or #charge ~= 1 or reserve_energy(platform) ~= 0 or (circuit_signal("signal-W") or 0) ~= 0 then
      fail("20 % warp support reserve did not deplete after two seconds of outage")
    end
    set_reserve_energy(platform, 1)
    platform.distance = 0.51
    platform.speed = 50 / 60
    set_phase("post_warp_lockout")
  elseif phase == "post_warp_lockout" and elapsed == 10 then
    if platform.name ~= "Renamed in warp" then
      fail("warp exit did not remove the platform name tag: " .. platform.name)
    end
    local support = charge_buffers(platform)
    local charge = charge_buffers(platform)
    if #support ~= 1 or #charge ~= 1 or reserve_energy(platform) ~= 0 then
      fail("post-warp lockout did not keep the reserve empty")
    end
  elseif phase == "post_warp_lockout" and elapsed == 590 then
    local charge = charge_buffers(platform)
    if #charge ~= 1 then
      fail("charge buffer disappeared during the post-warp lockout")
    end
    local charging_watts = platform.weight * 10 * 0.5
    storage.power_source.power_production = charging_watts / 60
    storage.power_source.output_flow_limit = charging_watts / 60
    platform.distance = 0.51
    platform.speed = 49 / 60
    platform.paused = false
  elseif phase == "post_warp_lockout" and elapsed == 600 then
    engage(platform)
    set_reserve_energy(platform, platform.weight * 50)
    local charge = charge_buffers(platform)
    local support = charge_buffer(platform)
    if #charge ~= 1 or reserve_energy(platform) < platform.weight * 50 or not support then
      fail("charging did not begin before the speed interruption")
    end
    local sound = sound_state(platform)
    if not sound.charge_step then
      fail("ready preparation did not begin its audible hum")
    end
    if field_hums(platform) ~= 0 then
      fail("the field hum outlived warp")
    end
    if sound_state(platform).anomalies ~= 0 then
      fail("background anomalies outlived warp")
    end
  elseif phase == "post_warp_lockout" and elapsed == 610 then
    local charge = charge_buffers(platform)
    local support = charge_buffers(platform)
    if #charge ~= 1 or reserve_energy(platform) ~= 0 or #support ~= 1 then
      fail("failed minimum speed did not reset the partial charging reserve")
    end
    local sound = sound_state(platform)
    if sound.state ~= "cooldown"
        or sound.cooldown_until ~= game.tick + 300
        or sound.last_exit_reason ~= "charging-speed-interrupted"
        or sound.charge_step ~= nil or sound.charge_next_tick ~= nil then
      fail(string.format(
        "failed activation lockout mismatch: state=%s deadline=%s expected=%s reason=%s step=%s next=%s",
        tostring(sound.state), tostring(sound.cooldown_until), tostring(game.tick + 300),
        tostring(sound.last_exit_reason), tostring(sound.charge_step),
        tostring(sound.charge_next_tick)))
    end
  elseif phase == "post_warp_lockout" and elapsed == 620 then
    local charge = charge_buffers(platform)
    local power = charge_buffer(platform)
    if #charge ~= 1 or reserve_energy(platform) ~= 0 or not power
        or power.power_usage ~= 0 or power.input_flow_limit ~= 0
        or power.electric_buffer_size ~= 1 or not power.disabled_by_script then
      fail("failed-activation lockout did not keep the reserve and power interface disabled")
    end
  elseif phase == "post_warp_lockout" and elapsed == 900 then
    local sound = sound_state(platform)
    if sound.state ~= "cooldown" or sound.cooldown_until ~= game.tick + 10 then
      fail("failed-activation lockout ended before its existing cooldown deadline")
    end
    -- From here the engage condition, not the button, starts the next jump.
    local input = platform.surface.create_entity({
      name = "constant-combinator",
      position = {7, 8},
      force = game.forces["player"]
    })
    local drive_connector = drive.get_wire_connector(
      defines.wire_connector_id.circuit_green, true)
    local input_connector = input
      and input.get_wire_connector(defines.wire_connector_id.circuit_green, true)
    if not input or not drive_connector or not input_connector
      or not drive_connector.connect_to(input_connector, false) then
      fail("could not create the circuit-condition input")
    end
    local section = input.get_or_create_control_behavior().add_section()
    section.set_slot(1, {value = {type = "virtual", name = "signal-A", quality = "normal"}, min = 1})
    storage.circuit_input = input
    storage.circuit_section = section
    configure_conditions({activate = {enabled = true, first_signal = A_SIGNAL, comparator = ">",
      constant = 0}})
  elseif phase == "post_warp_lockout" and elapsed == 910 then
    local charge = charge_buffers(platform)
    local support = charge_buffer(platform)
    -- Charging begins at this update; the power bank applies its request from the next tick.
    if #charge ~= 1 or reserve_energy(platform) ~= 0 or not support or support.disabled_by_script
      or sound_state(platform).state ~= "charging" then
      fail("a true engage condition did not begin charging once the lockout ended")
    end
    local sound = sound_state(platform)
    if sound.charge_step ~= 1
        or not sound.charge_next_tick
        or sound.charge_next_tick <= game.tick
        or sound.charge_next_tick > game.tick + 30 then
      fail("charging did not start its half-second progress hum scheduler")
    end
  elseif phase == "post_warp_lockout" and elapsed == 920 then
    local player = game.players[1]
    if player and player.gui.screen.bte_warp_drive_window then
      local frame = player.gui.screen.bte_warp_drive_window
      local power = find_gui_element(frame, "bte_warp_drive_requirement_power")
      local power_icon = find_gui_element(frame, "bte_warp_drive_requirement_power_icon")
      local acceleration_row = find_gui_element(frame, "bte_warp_drive_requirement_acceleration_row")
      local status_icon = find_gui_element(frame, "bte_warp_drive_status_icon")
      local status_text = find_gui_element(frame, "bte_warp_drive_status_text")
      local status_detail = find_gui_element(frame, "bte_warp_drive_status_detail")
      local charge_progress = find_gui_element(frame, "bte_warp_drive_status_progress")
      local required_charge = platform.weight * 100
      local charge_ratio = reserve_energy(platform) / required_charge
      local power_text = power and power.caption
      if type(power_text) ~= "string" or not string.find(power_text, "^%[font=default%-bold%][%d.]+%[/font%] [kMG]W$")
        or not power_icon or power_icon.sprite ~= "utility/status_yellow"
        or not acceleration_row or acceleration_row.visible
        or not status_icon or status_icon.sprite ~= "utility/status_yellow"
        or not status_text or status_text.caption[1] ~= "bte-warp-drive.charging-status"
        or not status_detail or status_detail.caption[1] ~= "bte-warp-drive.charging-remaining"
        or not charge_progress or not charge_progress.visible
        or math.abs(charge_progress.value - charge_ratio) > 0.001
        or type(charge_progress.caption) ~= "table"
        or charge_progress.caption[1] ~= "bte-warp-drive.percent-value" then
        fail("GUI did not report charging progress in the top status")
      end
    end
    local charge = charge_buffers(platform)
    local required_charge = platform.weight * 100
    if #charge ~= 1 or reserve_energy(platform) <= 0 or reserve_energy(platform) >= required_charge then
      fail("available ship power did not visibly charge the warp support reserve")
    end
    set_reserve_energy(platform, required_charge)
    storage.power_source.power_production = 60e9 / 60
    storage.power_source.output_flow_limit = 60e9 / 60
  elseif phase == "post_warp_lockout" and elapsed == 930 then
    local support = charge_buffers(platform)
    if #support ~= 1 then
      fail("drive did not re-enter warp after the lockout")
    end
    local sound = sound_state(platform)
    if sound.charge_next_tick ~= nil or sound.charge_step ~= nil
        or sound.background_index ~= 1
        or not sound.warp_next_tick
        or sound.warp_next_tick <= game.tick
        or sound.warp_next_tick > game.tick + 300 then
      fail("warp activation did not replace charging audio and schedule its background handoff")
    end
    -- The disengage condition wins over the still-true engage condition.
    configure_conditions({
      activate = {enabled = true, first_signal = A_SIGNAL, comparator = ">", constant = 0},
      deactivate = {enabled = true, first_signal = A_SIGNAL, comparator = "=", constant = 1}
    })
  elseif phase == "post_warp_lockout" and elapsed == 940 then
    local sound = sound_state(platform)
    if sound.state == "warp" or (circuit_signal("signal-W") or 0) ~= 0
        or sound.last_exit_reason ~= "circuit-deactivate" then
      fail("a true disengage condition did not drop out of warp: state=" .. tostring(sound.state)
        .. " reason=" .. tostring(sound.last_exit_reason))
    end
    configure_conditions()
    game.forces["player"].technologies["bte-practical-warp-drive"].researched = false
    set_phase("circuit_and_revocation")
  elseif phase == "circuit_and_revocation" and elapsed == 10 then
    local support = charge_buffers(platform)
    local charge = charge_buffers(platform)
    if #support ~= 1 or #charge ~= 1 or reserve_energy(platform) ~= 0 then
      fail("power interface was not reconfigured for experimental research")
    end
    if sound_state(platform).detector_on then
      fail("the detector was running before its start condition was set")
    end
    storage.circuit_section.clear_slot(1)
    local player = game.players[1]
    if player then
      open_window(player, drive)
    end
  elseif phase == "circuit_and_revocation" and elapsed == 20 then
    storage.circuit_section.set_slot(1, {
      value = {type = "virtual", name = "signal-A", quality = "normal"},
      min = 7
    })
    storage.circuit_section.set_slot(2, {
      value = {type = "virtual", name = "signal-B", quality = "normal"},
      min = 5
    })
    platform.distance = 0.01
    configure_conditions({detector_start = {enabled = true, first_signal = A_SIGNAL,
      comparator = ">", second_signal = B_SIGNAL}})
  elseif phase == "circuit_and_revocation" and elapsed == 30 then
    if not sound_state(platform).detector_on then
      fail("signal-to-signal start condition A > B did not start the detector")
    end
    local player = game.players[1]
    if player then
      local state = find_gui_element(player.gui.screen.bte_warp_drive_window,
        "bte_warp_drive_detector_start_row")
      if not state or state.style.name ~= "decider_combinator_fulfilled_condition_frame" then
        fail("signal-to-signal circuit condition A > B was not shown as satisfied")
      end
    end
    platform.distance = 0.51
    -- The still-true start condition loses to the stop condition. Keep the window open without
    -- reopening so update_gui must sync the updated constant text in place.
    configure_conditions({
      detector_start = {enabled = true, first_signal = A_SIGNAL, comparator = ">",
        second_signal = B_SIGNAL},
      detector_stop = {enabled = true, first_signal = A_SIGNAL, comparator = "<", constant = 8}
    })
    set_phase("relocation")
  elseif phase == "relocation" and elapsed == 10 then
    if sound_state(platform).detector_on then
      fail("signal-to-constant stop condition A < 8 did not stop the detector")
    end
    local player = game.players[1]
    if player then
      local frame = player.gui.screen.bte_warp_drive_window
      local first = find_gui_element(frame, "bte_warp_drive_detector_stop_signal")
      local comparator = find_gui_element(frame, "bte_warp_drive_detector_stop_comparator")
      local second = find_gui_element(frame, "bte_warp_drive_detector_stop_second")
      local threshold = find_gui_element(frame, "bte_warp_drive_detector_stop_second_count")
      local state = find_gui_element(frame, "bte_warp_drive_detector_stop_row")
      local start = find_gui_element(frame, "bte_warp_drive_boost_start")
      ---@cast first -nil
      ---@cast threshold -nil
      ---@cast start -nil
      ---@cast second -nil
      ---@cast comparator -nil
      if first.elem_value.name ~= "signal-A" or comparator.selected_index ~= 2
        or second.elem_value ~= nil or threshold.caption ~= "8"
        or not state or state.style.name ~= "decider_combinator_fulfilled_condition_frame"
        or start.enabled or start.tooltip[1] ~= "bte-warp-drive.start-detector-blocked-deactivate" then
        fail("signal-to-constant circuit condition A < 8 was not shown as satisfied")
      end
    end
    drive.destroy()
    local orphan = platform.surface.create_entity({
      name = "bte-warp-drive-animation",
      position = {-10, 10},
      force = game.forces["player"],
      snap_to_grid = false
    })
    local duplicate_orphan = platform.surface.create_entity({
      name = "bte-warp-drive-animation",
      position = {-10, 10},
      force = game.forces["player"],
      snap_to_grid = false
    })
    local stray_output = platform.surface.create_entity({
      name = "bte-warp-drive-circuit-output",
      position = {8, 8},
      force = game.forces["player"]
    })
    if not orphan or not duplicate_orphan or not stray_output then
      fail("could not create orphan companion fixtures")
    end
    storage.orphan_animations = {orphan, duplicate_orphan}
    storage.drive = platform.surface.create_entity({
      name = "bte-warp-drive-controller",
      position = {-10, 10},
      force = game.forces["player"],
      raise_built = true
    })
    if not storage.drive then
      fail("replacement drive creation returned nil")
    end
  elseif phase == "relocation" and elapsed == 20 then
    if select(2, string.gsub(overlay_names(storage.drive), "[^,]+", "")) ~= 2 then
      fail("replacement drive did not get exactly one interior and one glow overlay")
    end
    local companion_names = {
      "bte-warp-drive-animation",
      POWER_INTERFACE_NAME,
      "bte-warp-drive-circuit-output"
    }
    for _, name in pairs(companion_names) do
      local companions = platform.surface.find_entities_filtered({name = name})
      if #companions ~= 1 or companions[1].position.x ~= -10 or companions[1].position.y ~= 10 then
        fail(name .. " was not moved with the replacement drive")
      end
    end
    local surviving_orphans = 0
    for _, orphan in pairs(storage.orphan_animations) do
      if orphan.valid then
        surviving_orphans = surviving_orphans + 1
      end
    end
    if surviving_orphans ~= 1 then
      fail("replacement drive did not adopt exactly one existing animation companion")
    end
    local stray_outputs = platform.surface.find_entities_filtered({
      name = "bte-warp-drive-circuit-output",
      position = {8, 8}
    })
    if #stray_outputs ~= 0 then
      fail("orphan circuit output survived companion recovery")
    end
    if not platform.surface.can_place_entity({
      name = "bte-warp-drive-controller",
      position = {0, 10},
      force = game.forces["player"]
    }) then
      fail("hidden companion blocked rebuilding at the old drive position")
    end
  elseif phase == "relocation" and elapsed == 30 then
    set_phase("audit_regressions")
  elseif phase == "audit_regressions" and elapsed == 10 then
    -- 1. Hidden companions forbid copy-paste at runtime.
    for _, comp_name in ipairs({
      "bte-warp-drive-animation",
      "bte-warp-drive-field-hum",
      POWER_INTERFACE_NAME,
      "bte-warp-drive-circuit-output",
      "bte-warp-drive-support-load",
      "bte-warp-drive-detector-load",
      "bte-warp-drive-charge-buffer"
    }) do
      if prototypes.entity[comp_name].allow_copy_paste then
        fail(comp_name .. " unexpectedly allows copy-paste")
      end
    end

    -- 2. Drive.normalize_condition clamps out-of-range int32 constants from tags/blueprints.
    local hi = Drive.normalize_condition({enabled = true, first_signal = A_SIGNAL, constant = 9999999999999})
    local lo = Drive.normalize_condition({enabled = true, first_signal = A_SIGNAL, constant = -9999999999999})
    if hi.constant ~= 2147483647 or lo.constant ~= -2147483648 then
      fail("Drive.normalize_condition did not clamp constant to int32: hi="
        .. tostring(hi.constant) .. " lo=" .. tostring(lo.constant))
    end

    -- 3. Read Signals preserve non-normal quality and item signals with nil type.
    game.forces["player"].technologies["bte-practical-warp-drive"].researched = true
    local tags = drive_tags()
    tags.bte_warp_drive_output_warp_enabled = false
    tags.bte_warp_drive_output_charge_enabled = false
    tags.bte_warp_drive_output_speed_enabled = false
    tags.bte_warp_drive_output_distance_signal = {type = "virtual", name = "signal-D", quality = "legendary"}
    tags.bte_warp_drive_output_tachyon_density_signal = {name = "iron-plate", quality = "uncommon"}
    script.raise_script_revive({entity = storage.drive, tags = tags})
  elseif phase == "audit_regressions" and elapsed == 20 then
    local output = platform.surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"})[1]
    local section = output and output.get_or_create_control_behavior().get_section(1)
    local s1 = section and section.get_slot(1)
    local s2 = section and section.get_slot(2)
    if not s1 or not s1.value or s1.value.name ~= "signal-D" or s1.value.quality ~= "legendary" then
      fail("Read Signals stripped legendary quality from signal-D: " .. serpent.line(s1))
    end
    if not s2 or not s2.value or s2.value.type ~= "item" or s2.value.name ~= "iron-plate"
        or s2.value.quality ~= "uncommon" then
      fail("Read Signals did not preserve uncommon item signal with nil type: " .. serpent.line(s2))
    end
    -- Changing only a signal's quality must update the combinator slot.
    local tags = drive_tags()
    tags.bte_warp_drive_output_warp_enabled = false
    tags.bte_warp_drive_output_charge_enabled = false
    tags.bte_warp_drive_output_speed_enabled = false
    tags.bte_warp_drive_output_distance_signal = {type = "virtual", name = "signal-D", quality = "rare"}
    tags.bte_warp_drive_output_tachyon_density_signal = {name = "iron-plate", quality = "uncommon"}
    script.raise_script_revive({entity = storage.drive, tags = tags})
  elseif phase == "audit_regressions" and elapsed == 30 then
    local output = platform.surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"})[1]
    local section = output and output.get_or_create_control_behavior().get_section(1)
    local s1 = section and section.get_slot(1)
    if not s1 or not s1.value or s1.value.quality ~= "rare" then
      fail("Read Signals diff skipped quality-only signal update: " .. serpent.line(s1))
    end

    -- 4. Tile changes during warp expand bounds in O(1) and defer shrink rescans via bounds_dirty.
    local tile_platform = game.forces["player"].create_space_platform({
      name = "Warp tile bounds test",
      planet = "nauvis",
      starter_pack = "space-platform-starter-pack"
    })
    tile_platform.apply_starter_pack()
    local base_tiles = {}
    for x = -12, 12 do
      for y = -12, 12 do
        base_tiles[#base_tiles + 1] = {name = "space-platform-foundation", position = {x, y}}
      end
    end
    tile_platform.surface.set_tiles(base_tiles)
    local tile_drive = tile_platform.surface.create_entity({
      name = "bte-warp-drive-controller",
      position = {0, 8},
      force = game.forces["player"]
    })
    local local_rec = Drive.register(tile_drive)
    ---@cast local_rec -nil
    tile_platform.space_connection = "solar-system-edge-shattered-planet"
    tile_platform.distance = 0.5
    tile_platform.speed = 60 / 60
    tile_platform.paused = false
    local_rec.direction = 1
    local_rec.power_mode = "practical"
    Warp.set_test_reserve(local_rec, tile_platform.weight * 100)
    Warp.engage(local_rec)
    if local_rec.state ~= "warp" or not local_rec.lightning_bounds
        or local_rec.lightning_bounds.platform_top ~= -12 then
      fail("tile bounds fixture did not enter warp with platform_top=-12")
    end
    ---@cast local_rec ActiveTestDrive
    tile_platform.surface.set_tiles({{name = "space-platform-foundation", position = {0, -24}}})
    Warp.platform_tiles_changed({
      surface_index = tile_platform.surface.index,
      tile = prototypes.tile["space-platform-foundation"],
      tiles = {{position = {x = 0, y = -24}}}
    })
    if local_rec.bounds_dirty or local_rec.lightning_bounds.platform_top ~= -24 then
      fail("foundation build during warp did not expand bounds in place without dirty rescan: top="
        .. tostring(local_rec.lightning_bounds.platform_top) .. " dirty=" .. tostring(local_rec.bounds_dirty))
    end
    tile_platform.surface.set_tiles({{name = "empty-space", position = {0, -24}}})
    Warp.platform_tiles_changed({
      surface_index = tile_platform.surface.index,
      tiles = {{position = {x = 0, y = -24}}}
    })
    if not local_rec.bounds_dirty then
      fail("mining edge foundation during warp rescanned synchronously instead of marking bounds_dirty")
    end
    Warp.update(local_rec)
    if local_rec.bounds_dirty or local_rec.lightning_bounds.platform_top ~= -12 then
      fail("deferred bounds_dirty rescan did not restore platform_top=-12 on Warp.update")
    end
    -- A settings paste reuses the existing publisher. Reviving the destination would clear it first.
    Drive.update_output_signals(local_rec, tile_platform, 42)
    local publisher = assert(local_rec.publisher)
    local density = CircuitSignals.key({type = "virtual", name = "signal-T"})
    if publisher.counts[density] ~= 42 then fail("paste fixture did not publish T") end
    local quiet = Drive.serialize_settings(local_rec)
    quiet.bte_warp_drive_read_on = false
    Drive.apply_settings(local_rec, quiet)
    Drive.update_output_signals(local_rec, tile_platform, 43)
    if next(publisher.counts) or publisher.section.get_slot(5).value then
      fail("pasting disabled readings left stale signals on the drive")
    end
    quiet.bte_warp_drive_read_on = true
    Drive.apply_settings(local_rec, quiet)
    Drive.update_output_signals(local_rec, tile_platform, 44)
    if publisher.counts[density] ~= 44 then fail("readings did not resume after paste") end
    -- The colors travel with copied settings, and older settings without them use both.
    local red_id, green_id = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
    ---@param id defines.wire_connector_id
    ---@return integer
    local function wires(id)
      return local_rec.entity.get_wire_connector(id, true).real_connection_count
    end
    quiet.bte_warp_drive_input_networks = {red = true, green = false}
    quiet.bte_warp_drive_output_networks = {red = false, green = true}
    Drive.apply_settings(local_rec, quiet)
    local copied = Drive.serialize_settings(local_rec)
    if copied.bte_warp_drive_input_networks.green or not copied.bte_warp_drive_input_networks.red
        or copied.bte_warp_drive_output_networks.red or not copied.bte_warp_drive_output_networks.green then
      fail("copied settings lost the wire colors")
    end
    if wires(red_id) ~= 0 or wires(green_id) ~= 1 then
      fail("pasted output colors did not rewire the publisher")
    end
    quiet.bte_warp_drive_input_networks, quiet.bte_warp_drive_output_networks = nil, nil
    Drive.apply_settings(local_rec, quiet)
    if wires(red_id) ~= 1 or wires(green_id) ~= 1 then
      fail("settings without colors did not use both")
    end
    Drive.set_output_signal(local_rec, "T", nil)
    local sampled = false
    Drive.update_output_signals(local_rec, tile_platform, function()
      sampled = true
      return 45
    end)
    if sampled or publisher.values.T or publisher.counts[density] then
      fail("a cleared density output was still sampled or retained")
    end
    Drive.remove(tile_platform.index, local_rec)

    -- 5. /editor clone_area safety: planet clones are removed, duplicate platform clones are rejected,
    -- and valid platform clones register and adopt companions cleanly.
    local nauvis = game.surfaces["nauvis"]
    nauvis.request_to_generate_chunks({0, 0}, 2)
    nauvis.force_generate_chunk_requests()
    platform.surface.clone_area({
      source_area = {{-15, 5}, {-5, 15}},
      destination_area = {{20, 20}, {30, 30}},
      destination_surface = nauvis,
      clone_entities = true
    })
    for _, cname in ipairs({
      "bte-warp-drive-controller",
      "bte-warp-drive-animation",
      POWER_INTERFACE_NAME,
      "bte-warp-drive-circuit-output"
    }) do
      if #nauvis.find_entities_filtered({name = cname, area = {{18, 18}, {32, 32}}}) ~= 0 then
        fail("cloning onto a planet left " .. cname .. " behind")
      end
    end

    local settings_surface = storage.settings_drive.surface
    platform.surface.clone_area({
      source_area = {{-15, 5}, {-5, 15}},
      destination_area = {{-5, 5}, {5, 15}},
      destination_surface = settings_surface,
      clone_entities = true
    })
    if #settings_surface.find_entities_filtered({name = "bte-warp-drive-controller"}) ~= 1
        or #settings_surface.find_entities_filtered({name = "bte-warp-drive-animation", position = {0, 10}}) ~= 0 then
      fail("cloning a second drive onto an occupied platform left duplicate drive or companions")
    end

    storage.settings_drive.destroy({raise_destroy = true})
    platform.surface.clone_area({
      source_area = {{-15, 5}, {-5, 15}},
      destination_area = {{-5, 5}, {5, 15}},
      destination_surface = settings_surface,
      clone_entities = true
    })
    local cloned_drives = settings_surface.find_entities_filtered({name = "bte-warp-drive-controller"})
    if #cloned_drives ~= 1 then
      fail("cloning onto an empty platform did not keep the cloned drive")
    end
    storage.cloned_drive = cloned_drives[1]
  elseif phase == "audit_regressions" and elapsed == 40 then
    local cloned = storage.cloned_drive
    local settings_surface = cloned and cloned.valid and cloned.surface
    if not settings_surface
        or select(2, string.gsub(overlay_names(cloned), "[^,]+", "")) ~= 2
        or #settings_surface.find_entities_filtered({name = "bte-warp-drive-animation"}) ~= 1
        or #settings_surface.find_entities_filtered({name = POWER_INTERFACE_NAME}) ~= 1
        or #settings_surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"}) ~= 1 then
      fail("cloned drive on empty platform was not registered with overlays and single companions")
    end

    -- 6. Live GUI checks (when a client player is present, as in graphics mode):
    --    settings paste updates open constant text immediately, and cutscene entry closes the window.
    local player = game.players[1]
    if player then
      local silent = drive_tags({activate = {enabled = true, first_signal = A_SIGNAL, comparator = ">", constant = 4321}})
      silent.bte_warp_drive_read_on = false
      script.raise_script_revive({entity = cloned, tags = silent})
      -- In remote view the game ignores a switch to the cutscene controller, so this step stands on
      -- the platform.
      player.exit_remote_view()
      player.set_controller({type = defines.controllers.god})
      player.teleport({0, 0}, platform.surface)
      player.opened = storage.drive
      local frame = player.gui.screen.bte_warp_drive_window
      if not frame then
        fail("could not open drive GUI for paste/cutscene regression test")
      end
      if not circuit_signal("iron-plate") then fail("no density reading before paste") end
      storage.drive.copy_settings(cloned, player)
      local act_const = find_gui_element(frame, "bte_warp_drive_activate_second")
      if not act_const or act_const.tooltip ~= "4321" then
        fail("on_entity_settings_pasted did not update open GUI constant: got "
          .. serpent.line(act_const and act_const.tooltip))
      end
      -- The game raises on_player_controller_changed once this handler returns; checked in the next step.
      player.set_controller({
        type = defines.controllers.cutscene,
        waypoints = {{position = {0, 0}, transition_time = 60, time_to_wait = 60}}
      })
    end

    -- 7. A record saved before 0.2.1 had a switch and a signal per output. Outputs that were off become
    -- cleared pickers, and outputs that were on keep their signal. A new drive publishes everything.
    local audit_drive = storage.drive
    local old_record = {activate = {}, output_warp_enabled = false, output_warp_signal = {type = "virtual", name = "signal-W"},
      output_charge_enabled = true, output_charge_signal = {name = "iron-plate"},
      output_speed_enabled = true, output_speed_signal = {name = "bte-removed-item"},
      output_distance_enabled = false, last_signals = {}}
    local upgraded = Drive.normalize_record(old_record, audit_drive, audit_drive.surface.platform)
    if Drive.output_signal(upgraded, "W") or Drive.output_signal(upgraded, "D") or Drive.output_signal(upgraded, "T")
        or Drive.output_signal(upgraded, "S")
        or not CircuitSignals.same(Drive.output_signal(upgraded, "C"), {name = "iron-plate"})
        or old_record.output_warp_enabled ~= nil or old_record.output_charge_signal ~= nil or old_record.last_signals ~= nil
        or not Drive.reads(upgraded) then
      fail("an older record did not keep its output choices: " .. serpent.line(upgraded.output_signals))
    end
    local fresh = Drive.normalize_record({}, audit_drive, audit_drive.surface.platform)
    for _, key in ipairs(Drive.OUTPUT_KEYS) do
      if not CircuitSignals.same(Drive.output_signal(fresh, key), {type = "virtual", name = "signal-" .. key}) then
        fail("a new drive did not publish " .. key .. " on its default signal")
      end
    end
    -- A condition on a removed signal is switched off instead of raising an error on every update.
    local removed = Drive.normalize_condition({enabled = true, first_signal = A_SIGNAL, second_signal = {name = "bte-removed-item"}})
    if removed.enabled or removed.second_signal then
      fail("a condition on a removed signal stayed on")
    end

  elseif phase == "audit_regressions" and elapsed == 50 then
    if game.players[1] and circuit_signal("iron-plate") then fail("settings paste left density on the wire") end
    -- 8. With one wire, a condition on one of the drive's own readings counts it once, although the
    -- drive publishes it on both wire colors.
    local audit_platform = storage.drive.surface.platform
    local p = storage.drive.position
    storage.lamp_wire = assert(storage.drive.surface.create_entity({name = "constant-combinator", position = {p.x + 9, p.y + 9}, force = "player"}))
    for _, id in pairs({defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green}) do
      storage.drive.get_wire_connector(id, true).disconnect_all(defines.wire_origin.player)
    end
    local red = defines.wire_connector_id.circuit_red
    storage.drive.get_wire_connector(red, true).connect_to(storage.lamp_wire.get_wire_connector(red, true), false)
    remote.call("bte-warp-drive-runtime-test", "set_mode", audit_platform.index, "detector")
    storage.own_density = math.floor(Research.tachyon_density(audit_platform))
    local own = drive_tags({detector_stop = {enabled = true,
      first_signal = {type = "virtual", name = "signal-T"}, comparator = ">",
      constant = math.floor(storage.own_density * 1.5)}})
    own.bte_warp_drive_mode = "detector"
    script.raise_script_revive({entity = storage.drive, tags = own})
    remote.call("bte-warp-drive-runtime-test", "stop_detector", audit_platform.index)
  elseif phase == "audit_regressions" and elapsed == 60 then
    local player = game.players[1]
    if player then
      if player.gui.screen.bte_warp_drive_window ~= nil then
        fail("entering cutscene did not close bte_warp_drive_window")
      end
      player.exit_cutscene()
    end
    if circuit_signal("signal-T") ~= storage.own_density
        or not remote.call("bte-warp-drive-runtime-test", "start_detector", platform.index) then
      fail("a condition on the drive's own tachyon density counted the reading twice")
    end
    remote.call("bte-warp-drive-runtime-test", "stop_detector", platform.index)
    local own = drive_tags({detector_stop = {enabled = true,
      first_signal = {type = "virtual", name = "signal-T"}, comparator = ">", constant = 0}})
    own.bte_warp_drive_mode = "detector"
    script.raise_script_revive({entity = storage.drive, tags = own})
  elseif phase == "audit_regressions" and elapsed == 80 then
    -- Its own readings alone do not control the drive: a condition needs a wire. The paste published
    -- the readings again at 70, and the wires carry them a tick later, so this waits for the next step.
    if remote.call("bte-warp-drive-runtime-test", "start_detector", platform.index) then
      fail("a wired drive ignored a condition on its own tachyon density")
    end
    storage.lamp_wire.destroy()
    if not remote.call("bte-warp-drive-runtime-test", "start_detector", platform.index) then
      fail("a condition still held without a wire")
    end
    -- 9. Readings that share a signal are added up.
    local shared = drive_tags()
    shared.bte_warp_drive_output_signals = {W = false, D = {name = "iron-plate"}, C = false, S = false, T = {name = "iron-plate"}}
    script.raise_script_revive({entity = storage.drive, tags = shared})
  elseif phase == "audit_regressions" and elapsed == 100 then
    ---@cast platform ConnectedTestPlatform
    local expected = storage.own_density + math.ceil((1 - platform.distance) * platform.space_connection.length)
    local sum = circuit_signal("iron-plate")
    if not sum or math.abs(sum - expected) > 100 or circuit_signal("signal-S") then
      fail("two readings on one signal gave " .. tostring(sum) .. ", expected about " .. expected)
    end
    -- 10. Without the read switch, the drive publishes nothing.
    local silent = drive_tags()
    silent.bte_warp_drive_read_on = false
    script.raise_script_revive({entity = storage.drive, tags = silent})
  elseif phase == "audit_regressions" and elapsed == 120 then
    local output = platform.surface.find_entities_filtered({name = "bte-warp-drive-circuit-output"})[1]
    local section = output and output.get_or_create_control_behavior().get_section(1)
    for index = 1, section and section.filters_count or 0 do
      if section.get_slot(index).value then
        fail("the drive published a reading while reading was switched off")
      end
    end

    log("WARP_TEST_PASS: detector, duplicate, warp visuals, asteroid suppression, ramp, speed grace, reserve, warnings, lockout, circuit condition, revocation, and relocation paths completed")
    set_phase("complete")
  end
end)
