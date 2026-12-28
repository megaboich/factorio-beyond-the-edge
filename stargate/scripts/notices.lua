-- Chat messages about what happens at gates while nobody is looking. Factorio raises no alert for a
-- train that a script destroys or a gate that another force opens, and alerts only the owner of a
-- destroyed gate.
local Notices = {}

---@type PrintSettings
local STYLE = {color = {1, 0.72, 0.4}}

-- A gate's name in a message: the open gate's icon, then the name in the cyan of the gate window. The
-- `virtual-signal` tag would also print the signal's name in chat; `img` shows only the picture.
---@param name string
---@return string
function Notices.gate(name)
  return "[img=virtual-signal/bte-stargate-active] [color=#5ee0ff]" .. name .. "[/color]"
end

-- A map link to `position`, for use inside a message.
---@param surface LuaSurface
---@param position MapPosition.struct
---@return string
function Notices.place(surface, position)
  return string.format("[gps=%d,%d,%s]", math.floor(position.x), math.floor(position.y), surface.name)
end

-- Shows a message once to each of `forces`. A force removed since is skipped.
---@param forces (LuaForce?)[]
---@param key string
---@param ... LocalisedString
function Notices.send(forces, key, ...)
  local told = {}
  for _, force in pairs(forces) do
    if force.valid and not told[force.index] then
      told[force.index] = true
      force.print({"bte-stargate-notice." .. key, ...}, STYLE)
    end
  end
end

return Notices
