-- Weights for the travel energy cost (scripts/travel_cost.lua), in kilograms. Other mods can change
-- them in data-updates.lua. Items use their own weight, the one rockets use, and vehicles without an
-- entry here use their prototype's.
---@type ModData[]
local weights = {{
  type = "mod-data",
  name = "bte-stargate-travel-cost",
  data = {
    -- By prototype name. The game's tank weighs 20 t, ten times a locomotive.
    entity_weights = {tank = 4000},
    -- By prototype type, for what the game gives no weight or, as for Spidertrons, 1 kg.
    type_weights = {character = 100, unit = 100, ["spider-unit"] = 500, ["spider-vehicle"] = 3000},
    default_weight = 100,
    -- Item names that weigh something else than their prototype says.
    item_weights = {},
    -- One unit of fluid, so a full fluid wagon of 50,000 carries 5 t.
    fluid_weight = 0.1,
    -- The route length that costs the plain rate; the shortest routes in Space Age.
    reference_distance = 15000
  }
}}
data:extend(weights)
