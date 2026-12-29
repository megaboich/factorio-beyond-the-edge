-- Shortens the build so the test does not wait the real minute, and gives the construction site one
-- unfiltered spare slot after the bill's, to stand in for a stray stack (say, from another mod changing
-- stack sizes) that the construction must spill rather than lose. Everything else is untouched.
data.raw["mod-data"]["bte-stargate-construction"].data.build_ticks = 240
---@type ContainerPrototype
local site = data.raw.container["bte-stargate-construction-site"]
site.inventory_size = site.inventory_size + 1
-- A small capacitor, so a gate charges in a fraction of a second rather than ten.
-- Its 20 % reserve then carries the upkeep for two seconds, as the real gate's does, so the upkeep
-- shrinks with it.
data.raw["mod-data"]["bte-stargate-power"].data.capacity = 0.3e9
data.raw["mod-data"]["bte-stargate-power"].data.upkeep = 30e6
-- A power source that feeds tertiary consumers such as the gate's capacitor (the vanilla interface
-- is tertiary itself, and tertiary does not feed tertiary).
---@type ElectricEnergyInterfacePrototype
local source = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
source.name = "bte-stargate-test-power"
source.energy_source.usage_priority = "primary-output"
data:extend({source})
-- A machine-like load, to check that a charging gate leaves the factory its power.
---@type ElectricEnergyInterfacePrototype
local load = table.deepcopy(data.raw["electric-energy-interface"]["electric-energy-interface"])
load.name = "bte-stargate-test-load"
load.energy_source.usage_priority = "secondary-input"
data:extend({
  load,
  {
    type = "item-with-tags",
    name = "bte-stargate-test-tagged",
    icon = "__base__/graphics/icons/electronic-circuit.png",
    icon_size = 64,
    stack_size = 1
  }
})
-- Lets the runtime test verify rolling-stock equipment grid conservation across surface cloning.
data.raw.locomotive.locomotive.equipment_grid = data.raw.locomotive.locomotive.equipment_grid or "medium-equipment-grid"
-- A copy of the gate, as a mod with seasons makes: the test replaces each gate's building with it and back.
---@type AssemblingMachinePrototype
local original = data.raw["assembling-machine"]["bte-stargate"]
original.fast_replaceable_group = "bte-stargate-test-swap"
local copy = table.deepcopy(original)
copy.name = "bte-stargate-test-copy"
data:extend({copy})
