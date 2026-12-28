-- The travel energy cost (scripts/travel_cost.lua). Other mods can change these in data-updates.lua.
-- Weights are in kilograms. Items in wagons use their own weight, the one rockets use.
---@type ModData[]
local cost = {{
  type = "mod-data",
  name = "bte-stargate-travel-cost",
  data = {
    -- Joules for one tonne over the reference distance.
    energy_per_tonne = 100e6,
    -- The longest route, in kilometers, at that rate: the shortest routes in Space Age. Longer ones cost
    -- more in proportion.
    reference_distance = 15000,
    -- A character, and a car, tank, or Spidertron, whatever they carry.
    character = 500,
    vehicle = 1000,
    -- A biter or any other unit, whatever its size.
    creature = 1000,
    -- A locomotive or an empty wagon.
    carriage = 1000,
    -- One unit of fluid in a wagon. 10 units of molten iron make a plate of 1 kg.
    fluid = 0.1
  }
}}
data:extend(cost)
