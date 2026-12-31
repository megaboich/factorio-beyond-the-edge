-- Runs after every mod's data stage, so stack sizes are final: lays out the construction site's
-- slots (one filtered slot per stack of each material), describes the bill of materials in the
-- site's and the kit's tooltips, and publishes the plan to the runtime as a mod-data prototype.
-- The materials come from the bte-stargate-construction-bill mod-data (data.lua), which other mods
-- may have replaced.
local construction = require("prototypes.construction")
local bill = data.raw["mod-data"]["bte-stargate-construction-bill"].data.requirements

---@cast bill {name:string, amount:integer}[]
local item_types = {
  "item", "module", "capsule", "tool", "ammo", "armor", "gun", "repair-tool",
  "item-with-entity-data", "rail-planner", "spidertron-remote", "space-platform-starter-pack"
}

---@param name string
---@return integer
local function stack_size(name)
  for _, type_name in pairs(item_types) do
    local prototype = data.raw[type_name] and data.raw[type_name][name]
    if prototype then
      return prototype.stack_size
    end
  end
  error("bte-stargate: unknown construction material " .. name)
end

local requirements = {}
local description = {"", {"bte-stargate-construction.requirements"}}
local next_slot = 1
for _, requirement in ipairs(bill) do
  -- Rounded up to whole stacks, so each material's slots hold exactly the amount and a delivery
  -- cannot overshoot. The built-in bills are whole stacks already; this covers other mods' bills.
  local stack = stack_size(requirement.name)
  local slots = math.max(1, math.ceil(requirement.amount / stack))
  local amount = slots * stack
  requirements[#requirements + 1] = {
    name = requirement.name, amount = amount, slots = slots, first_slot = next_slot
  }
  next_slot = next_slot + slots
  -- One nested list per material: a localised string takes at most 20 parameters.
  description[#description + 1] = {
    "", "\n[item=" .. requirement.name .. "] ", {"?", {"item-name." .. requirement.name}, {"entity-name." .. requirement.name}, requirement.name}, " × " .. amount
  }
end

local site = data.raw.container["bte-stargate-construction-site"]
site.inventory_size = next_slot - 1
site.localised_description = {"", {"entity-description.bte-stargate-construction-site"}, "\n", description}
data.raw.item["bte-stargate-construction-kit"].localised_description =
  {"", {"item-description.bte-stargate-construction-kit"}, "\n", description}

data:extend({
  {
    type = "mod-data",
    name = "bte-stargate-construction",
    data = {
      build_ticks = construction.build_ticks,
      stages = construction.stages,
      requirements = requirements
    }
  }
})

-- Ground characters, spidertron and pentapod legs, cars and tanks, and ground units collide with
-- the gate's machinery and the temporary barrier across a receiving veil (prototypes/entities.lua).
-- Modded flying vehicles or characters (which drop `player`) stay free.
-- Done last, so prototypes added by other mods are covered too.
local collision_mask_util = require("collision-mask-util")
for _, type_name in pairs({"character", "spider-leg", "car", "unit"}) do
  for _, prototype in pairs(data.raw[type_name] or {}) do
    local mask = collision_mask_util.get_mask(prototype)
    if mask.layers.player then
      mask.layers["bte-stargate-barrier"] = true
      prototype.collision_mask = mask
    end
  end
end

-- Rolling stock collides with the temporary barrier across an unready departure lane
-- (prototypes/rails.lua), leaving characters, vehicles, units, and rail placement unaffected.
for _, type_name in pairs({"locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon", "infinity-cargo-wagon"}) do
  for _, prototype in pairs(data.raw[type_name] or {}) do
    if prototype.name ~= "bte-stargate-tug" then
      local mask = collision_mask_util.get_mask(prototype)
      mask.layers["bte-stargate-train-barrier"] = true
      prototype.collision_mask = mask
    end
  end
end

-- The gate's floor is drawn over ordinary remnants, and the hidden parts a gate places as it opens and
-- closes remove them. These copies are for carriages wrecked on it (remains() in scripts/railway.lua).
for _, type_name in pairs({"locomotive", "cargo-wagon", "fluid-wagon", "artillery-wagon", "infinity-cargo-wagon"}) do
  for name, prototype in pairs(data.raw[type_name] or {}) do
    local remnants = data.raw.corpse[name .. "-remnants"]
    if remnants then
      local wreck = table.deepcopy(remnants)
      wreck.name = "bte-stargate-" .. remnants.name
      wreck.localised_name = remnants.localised_name
        or {"remnant-name", prototype.localised_name or {"entity-name." .. name}}
      wreck.hidden_in_factoriopedia = true
      wreck.final_render_layer = "lower-object"
      wreck.remove_on_entity_placement = false
      data:extend({wreck})
    end
  end
end
