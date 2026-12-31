---@type ElectricEnergyInterfacePrototype
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "bte-stargate-test-power"
source.energy_source.usage_priority = "primary-output"
data:extend({source})

-- A planet has only one surface, and two cases need a gate that can freeze.
if data.raw.planet["aquilo"] then
  local cold = table.deepcopy(data.raw.planet["aquilo"])
  cold.name = "bte-stargate-test-cold"
  cold.localised_name = cold.name
  data:extend({cold})
end
