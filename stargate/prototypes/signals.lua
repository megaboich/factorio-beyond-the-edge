-- An open gate, for circuits, map markers, station names, and chat. The mod's own messages show it before
-- each gate's name (scripts/notices.lua).
---@type VirtualSignalPrototype[]
local signals = {{
  type = "virtual-signal",
  name = "bte-stargate-active",
  icon = "__bte-stargate__/graphics/icons/stargate-active.png",
  subgroup = "pictographs",
  order = "z[bte-stargate-active]"
}}
data:extend(signals)
