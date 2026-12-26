-- The gate's train station mode (scripts/rail_station.lua): plain vanilla rails laid through the lanes from
-- the gate's south edge to the ring, where they seem to end, hidden rails on behind it, and a hidden train stop beside the departure
-- lane that names the gate in train schedules. Both are placed and removed by the script only.
--
-- The rail is the vanilla straight rail, pictures and all, on the `rail` collision layer alone: the
-- gate's own mask (item, object, ...) would otherwise reject it, while player rails, which also use
-- `rail`, still cannot be built over it and join it at the gate's edge like any other rail.
local rail = table.deepcopy(data.raw["straight-rail"]["straight-rail"])
rail.name = "bte-stargate-rail"
rail.localised_name = {"entity-name.straight-rail"}
rail.flags = {"placeable-neutral", "player-creation", "building-direction-8-way", "not-blueprintable",
  "not-deconstructable", "not-upgradable", "no-copy-paste", "not-in-kill-statistics"}
rail.minable = nil
rail.placeable_by = nil
rail.hidden = true
rail.selectable_in_game = false
rail.allow_copy_paste = false
rail.collision_mask = {layers = {rail = true}}
rail.corpse = nil
rail.fast_replaceable_group = nil
rail.next_upgrade = nil
-- Never drawn: the gate draws its own track (the ground picture, prototypes/entities.lua) on a ramp
-- that the game's rails, below the gate's floor, could not follow. `zero` is under the ground.
rail.pictures.render_layers = {stone_path_lower = "zero", stone_path = "zero", tie = "zero", screw = "zero", metal = "zero"}

-- The same track behind the ring, where trains drive on until each carriage is through the veil and
-- where arrivals appear.
local hidden = table.deepcopy(rail)
hidden.name = "bte-stargate-rail-hidden"
hidden.pictures.render_layers = {stone_path_lower = "zero", stone_path = "zero", tie = "zero", screw = "zero", metal = "zero"}

-- The station: invisible, with no collision box, since it stands inside the gate's machinery. Opening
-- it opens the gate's window instead of its train stop window (scripts/gui.lua).
local stop = table.deepcopy(data.raw["train-stop"]["train-stop"])
stop.name = "bte-stargate-station"
stop.localised_name = {"entity-name.bte-stargate-station"}
stop.flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable",
  "not-upgradable", "no-copy-paste", "not-in-kill-statistics"}
stop.minable = nil
stop.placeable_by = nil
stop.hidden = true
stop.selectable_in_game = false
stop.allow_copy_paste = false
stop.collision_mask = {layers = {}}
stop.fast_replaceable_group = nil
stop.next_upgrade = nil
stop.corpse = nil
stop.animations = util.empty_animation()
stop.top_animations = util.empty_animation()
stop.rail_overlay_animations = util.empty_animation()
stop.light1 = nil
stop.light2 = nil
stop.drawing_boxes = nil
stop.water_reflection = nil
stop.working_sound = nil

-- Hidden signals at the gate's edge (scripts/rail_station.lua): one on the arrival lane, read before a
-- train is sent here, and one on the departure lane for trains heading in, which the gate holds red
-- until it can take a train (and which keeps a single track two-way for the pathfinder). Drawn under the ground, without lights, like the rails.
-- `visible` keeps the vanilla pictures and lights: the entry signal shows players whether the gate
-- is ready for a train.
---@param type string
---@param name string
---@param visible boolean?
---@return RailSignalPrototype|RailChainSignalPrototype
local function hidden_signal(type, name, visible)
  local signal = table.deepcopy(data.raw[type][type])
  signal.name = name
  signal.localised_name = {"entity-name." .. type}
  signal.flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable",
    "not-upgradable", "no-copy-paste", "not-in-kill-statistics"}
  signal.minable = nil
  signal.placeable_by = nil
  signal.hidden = true
  signal.selectable_in_game = false
  signal.allow_copy_paste = false
  -- Signals must collide with signals; `rail` alone does, and keeps the gate's own layers out.
  signal.collision_mask = {layers = {rail = true}}
  signal.fast_replaceable_group = nil
  signal.next_upgrade = nil
  signal.corpse = nil
  signal.dying_explosion = nil
  for _, set in pairs(visible and {} or {signal.ground_picture_set, signal.elevated_picture_set}) do
    set.structure = {layers = {set.structure.layers[1]}}
    set.structure_render_layer = "zero"
    set.rail_piece = nil
    for _, light in pairs(set.lights) do
      light.light.intensity = 0
    end
  end
  ---@cast signal RailSignalPrototype|RailChainSignalPrototype
  return signal
end

-- The entry signal's switch: a hidden constant combinator on the same spot, wired to it by script.
-- A signal ignores its circuit condition without a network, so the script cannot close it alone.
local control = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
control.name = "bte-stargate-entry-control"
control.localised_name = {"entity-name.constant-combinator"}
control.flags = {"placeable-neutral", "player-creation", "not-blueprintable", "not-deconstructable",
  "not-upgradable", "no-copy-paste", "not-in-kill-statistics", "not-on-map"}
control.minable = nil
control.placeable_by = nil
control.hidden = true
control.selectable_in_game = false
control.allow_copy_paste = false
control.collision_mask = {layers = {}}
control.fast_replaceable_group = nil
control.next_upgrade = nil
control.corpse = nil
control.dying_explosion = nil
control.sprites = util.empty_sprite()
control.activity_led_sprites = util.empty_sprite()
control.activity_led_light = nil
control.draw_circuit_wires = false

-- The same invisible combinator serves the gate's two script wires, independently of its station.
local output = table.deepcopy(control)
output.name = "bte-stargate-circuit-output"
output.localised_name = {"entity-name.bte-stargate"}
data:extend({output})

-- The tug (scripts/railway.lua): an invisible locomotive coupled to a train part that has no
-- locomotive facing the way it goes, so the game keeps its front and can steer it. Almost no
-- length on the rail (as Space Exploration's space elevator tug), no fuel, and never sent through.
local empty = {filename = "__core__/graphics/empty.png", width = 1, height = 1, direction_count = 1}
local tug = {
  type = "locomotive",
  name = "bte-stargate-tug",
  localised_name = {"entity-name.locomotive"},
  icon = data.raw.locomotive.locomotive.icon,
  flags = {"placeable-neutral", "not-blueprintable", "not-deconstructable", "not-upgradable", "no-copy-paste",
    "not-in-kill-statistics", "not-on-map", "not-repairable", "hide-alt-info", "not-selectable-in-game"},
  hidden = true,
  selectable_in_game = false,
  allow_copy_paste = false,
  collision_box = {{0, -0.25}, {0, 0.25}},
  collision_mask = {layers = {train = true}},
  connection_distance = 0,
  joint_distance = 0.1,
  max_health = 1000,
  weight = 1000,
  max_speed = 2,
  max_power = "10MW",
  reversing_power_modifier = 1,
  braking_force = 10,
  friction_force = 0.5,
  air_resistance = 0,
  energy_per_hit_point = 1,
  energy_source = {type = "void"},
  pictures = {rotated = empty},
  vertical_selection_shift = -0.5,
  allow_manual_color = false
}

-- The fire around an uncontrolled landing is visual. A real fire entity could damage the
-- survivors or ignite a forest beside an otherwise safe landing site.
---@type AnimationPrototype
local flame = require("__base__.prototypes.fire-util").create_fire_pictures({})[1]
flame.type, flame.name = "animation", "bte-stargate-wreck-flame"

-- Invisible barrier placed across a station gate's departure lane whenever it cannot accept a train.
-- Uses its own collision layer (added only to rolling stock in data-final-fixes.lua) so characters,
-- vehicles, units, and rail placement stay completely unaffected.
local train_block = {
  type = "simple-entity-with-owner",
  name = "bte-stargate-train-block",
  localised_name = {"entity-name.bte-stargate"},
  icon = "__bte-stargate__/graphics/icons/stargate.png",
  icon_size = 64,
  flags = {"placeable-neutral", "not-on-map", "not-blueprintable", "not-deconstructable",
    "not-upgradable", "no-copy-paste", "not-in-kill-statistics", "not-repairable",
    "hide-alt-info", "not-selectable-in-game"},
  hidden = true,
  selectable_in_game = false,
  allow_copy_paste = false,
  max_health = 1000000,
  collision_box = {{-0.9, -0.5}, {0.9, 0.5}},
  collision_mask = {layers = {["bte-stargate-train-barrier"] = true}},
  picture = {filename = "__core__/graphics/empty.png", width = 1, height = 1}
}

data:extend({{type = "collision-layer", name = "bte-stargate-train-barrier"}, train_block,
  flame, rail, hidden, stop, hidden_signal("rail-signal", "bte-stargate-exit-signal"),
  hidden_signal("rail-signal", "bte-stargate-entry-signal", true), control, tug})
