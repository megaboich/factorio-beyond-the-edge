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
    -- Whatever they carry.
    character = 500,
    car = 1000,
    spidertron = 2000,
    locomotive = 2000,
    -- Empty.
    wagon = 1000,
    -- A biter or any other unit, and one with no more than this much health. Units have no weight.
    creature = 1000,
    small_creature = 500,
    small_creature_health = 100,
    -- Single entities that differ from their kind.
    names = {tank = 2000},
    -- One unit of fluid in a wagon. 10 units of molten iron make a plate of 1 kg.
    fluid = 0.1
  }
}}
data:extend(cost)
