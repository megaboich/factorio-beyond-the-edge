-- The building of a finished gate. Other mods can replace it with a copy of its prototype, as mods
-- with seasons do: the need for heat belongs to the prototype and cannot change with the season. A
-- copy keeps the fixed recipe, which no other building has, so the recipe tells a gate, not the name.
--
-- A gate's data stays under the unit number of its first building, which the game never uses again.
-- storage.gate_keys leads from the unit number of a later building to it (docs/architecture.md).
local RECIPE = "bte-stargate-portal"

---@class GateBuildings
---@field names string[] Every building that is a finished gate.
---@field is_gate table<string,boolean>
---@field heatless boolean Whether a copy needs no heat although the gate itself does.
local Buildings = {names = {}, is_gate = {}, heatless = false}

local gate_heat = prototypes.entity["bte-stargate"].heating_energy
for name, prototype in pairs(prototypes.get_entity_filtered({{filter = "type", type = "assembling-machine"}})) do
  local recipe = prototype.fixed_recipe
  if recipe and recipe.name == RECIPE then
    Buildings.names[#Buildings.names + 1] = name
    Buildings.is_gate[name] = true
    if gate_heat > 0 and prototype.heating_energy == 0 then Buildings.heatless = true end
  end
end

-- The key of a gate's data (storage.gates) for its building.
---@param entity LuaEntity
---@return integer
function Buildings.key(entity)
  local unit_number = entity.unit_number
  ---@cast unit_number -nil
  return storage.gate_keys and storage.gate_keys[unit_number] or unit_number
end

-- The gate building that stands exactly at `position`.
---@param surface LuaSurface
---@param position MapPosition.struct
---@return StargateEntity?
function Buildings.at(surface, position)
  for _, entity in pairs(surface.find_entities_filtered({name = Buildings.names, position = position, radius = 1})) do
    local p = entity.position
    if p.x == position.x and p.y == position.y then
      ---@cast entity StargateEntity
      return entity
    end
  end
end

return Buildings
