-- Invisible power for the demo scenes: one pole covering a whole scene and one energy
-- interface beside it, both with empty sprites, so no substations or wires show on film.
local empty = {filename = "__core__/graphics/empty.png", size = 1}

local pole = table.deepcopy(data.raw["electric-pole"]["substation"])
pole.name = "bte-video-pole"
pole.pictures = {layers = {{filename = "__core__/graphics/empty.png", size = 1, direction_count = 1}}}
pole.connection_points = {{wire = {}, shadow = {}}}
pole.supply_area_distance = 64
pole.maximum_wire_distance = 64
pole.water_reflection = nil
pole.radius_visualisation_picture = nil
pole.collision_mask = {layers = {}}
pole.selectable_in_game = false
pole.flags = {"placeable-neutral", "not-on-map"}
pole.minable = nil
pole.next_upgrade = nil
pole.fast_replaceable_group = nil

local eei = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
eei.name = "bte-video-power"
eei.picture = empty
eei.pictures, eei.animation, eei.animations = nil, nil, nil
eei.collision_mask = {layers = {}}
eei.selectable_in_game = false
eei.flags = {"placeable-neutral", "not-on-map"}
eei.minable = nil
eei.water_reflection = nil

data:extend{pole, eei}
