-- As another mod would: an item that weighs more for a gate than for a rocket.
data.raw["mod-data"]["bte-stargate-travel-cost"].data.item_weights["copper-plate"] = 3
---@type ElectricEnergyInterfacePrototype
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "bte-stargate-test-power"
source.energy_source.usage_priority = "primary-output"
data:extend({source})
-- Mods with moving planets add hidden variants of a route in other lengths. They must not become
-- shortcuts.
if mods["space-age"] then
  ---@type SpaceConnectionPrototype
  local variant = table.deepcopy(data.raw["space-connection"]["gleba-aquilo"])
  variant.name, variant.length, variant.hidden = "bte-stargate-test-variant", 3000, true
  data:extend({variant})
end
