-- A stand-in for a large content mod: 24 more item groups, one of them with 300 items, and a fluid, a
-- virtual signal, and a hidden item. The signal or constant dialog must list them without knowing them.
---@type string
local ICON = "__base__/graphics/icons/iron-gear-wheel.png"
for index = 1, 24 do
  local name = "bte-test-group-" .. index
  data:extend({
    {type = "item-group", name = name, order = "zz" .. string.format("%02d", index), icon = ICON, icon_size = 64},
    {type = "item-subgroup", name = name, group = name}
  })
  for item = 1, index == 1 and 300 or 1 do
    data:extend({{type = "item", name = "bte-test-item-" .. index .. "-" .. item, subgroup = name, icon = ICON, stack_size = 50,
      localised_name = "Test widget " .. index .. "-" .. item}})
  end
end
local fluid = table.deepcopy(data.raw.fluid.water)
fluid.name, fluid.subgroup, fluid.localised_name = "bte-test-fluid", "bte-test-group-2", "Test fluid"
data:extend({
  fluid,
  {type = "virtual-signal", name = "bte-test-signal", subgroup = "bte-test-group-2", icon = ICON},
  {type = "item", name = "bte-test-hidden", subgroup = "bte-test-group-2", icon = ICON, stack_size = 50, hidden = true}
})
