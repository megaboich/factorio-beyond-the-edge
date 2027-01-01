-- Walkers choose one of eight headings. Factorio has sixteen directions.
---@type table<integer, defines.direction>
local compass = {
  [0] = defines.direction.north, defines.direction.northeast, defines.direction.east, defines.direction.southeast,
  defines.direction.south, defines.direction.southwest, defines.direction.west, defines.direction.northwest
}
return compass
