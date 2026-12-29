-- What a mod with seasons does: a copy of the gate that needs no heat, on a planet that this stage
-- makes cold for good. The mod then swaps buildings instead of changing the planet (control.lua).
---@type AssemblingMachinePrototype
local gate = data.raw["assembling-machine"]["bte-stargate"]
gate.fast_replaceable_group = "bte-stargate-test-swap"
local copy = table.deepcopy(gate)
copy.name = "bte-stargate-test-copy"
copy.localised_name = {"entity-name.bte-stargate"}
if feature_flags["freezing"] then
  copy.heating_energy = "0W"
  data.raw.planet["nauvis"].entities_require_heating = true
end
---@type ElectricEnergyInterfacePrototype
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "bte-stargate-test-power"
source.energy_source.usage_priority = "primary-output"
data:extend({copy, source})
data.raw["mod-data"]["bte-stargate-construction"].data.build_ticks = 240
