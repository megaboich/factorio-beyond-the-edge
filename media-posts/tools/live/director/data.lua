-- A Spidertron's speed cannot be written by a script. This item in its equipment grid slows it down evenly, so that
-- a camera can follow it.
---@type MovementBonusEquipmentPrototype
local brake = {
  type = "movement-bonus-equipment",
  name = "bte-video-brake",
  sprite = {filename = "__core__/graphics/empty.png", size = 1},
  shape = {width = 1, height = 1, type = "full"},
  energy_source = {type = "electric", usage_priority = "secondary-input"},
  energy_consumption = "1W",
  movement_bonus = -0.5,
  take_result = "exoskeleton-equipment",
  categories = {"armor"},
}
data:extend({brake})
