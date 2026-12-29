-- The planets that are cold by nature. A mod with seasons can make another planet require heating all
-- year in data-final-fixes and swap buildings for copies that need no heat in summer. The frost on
-- construction sites tells the two apart (scripts/construction.lua).
local cold = {}
for name, planet in pairs(data.raw.planet or {}) do
  if planet.entities_require_heating then cold[name] = true end
end
---@type ModData[]
local planets = {{type = "mod-data", name = "bte-stargate-cold-planets", data = cold}}
data:extend(planets)
