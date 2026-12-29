---@type ElectricEnergyInterfacePrototype
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "bte-stargate-test-power"
source.energy_source.usage_priority = "primary-output"
data:extend({source})
