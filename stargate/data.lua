require("prototypes.items")
require("prototypes.entities")
require("prototypes.rails")
require("prototypes.recipes")
require("prototypes.technologies")
require("prototypes.gui")
require("prototypes.signals")
require("prototypes.travel_cost")
require("prototypes.events")
require("prototypes.cybersyn")

-- The construction site's bill of materials, published so other mods (overhauls) can replace it in
-- their data or data-updates stage: data.raw["mod-data"]["bte-stargate-construction-bill"].data.requirements,
-- a list of {name = <item>, amount = <count>}. data-final-fixes.lua lays out the site from it.
---@type ModData[]
local bills = {{
  type = "mod-data",
  name = "bte-stargate-construction-bill",
  data = {requirements = require("prototypes.construction").requirements}
}}
data:extend(bills)
