local Wrecks = {}

-- The explosion and the remnants of a carriage called `name`. On a gate's floor, they need a copy of the
-- remnants that is drawn above it (data-final-fixes.lua).
---@param surface LuaSurface
---@param name string
---@param position MapPosition
---@param on_gate boolean?
---@param direction defines.direction?
local function remains(surface, name, position, on_gate, direction)
  local explosion = name .. "-explosion"
  surface.create_entity({name = prototypes.entity[explosion] and explosion or "big-explosion", position = position})
  local prefix = on_gate and "bte-stargate-" or ""
  local remnants = prefix .. name .. "-remnants"
  if not prototypes.entity[remnants] then remnants = prefix .. "cargo-wagon-remnants" end
  surface.create_entity({name = remnants, position = position, direction = direction or defines.direction.south})
end

-- Use the same explosion and remnants for a local collision and a remote crash landing.
---@param surface LuaSurface
---@param car LuaEntity
---@param position MapPosition
---@param on_gate boolean?
---@param direction defines.direction?
function Wrecks.debris(surface, car, position, on_gate, direction)
  remains(surface, car.name, position, on_gate, direction)
  car.destroy({raise_destroy = true})
end

-- A fire on a wreck. Flames and lights expire on their own and cannot hurt riders or start a forest fire.
---@param surface LuaSurface
---@param position MapPosition
---@param ticks integer
local function flame(surface, position, ticks)
  rendering.draw_animation({animation = "bte-stargate-wreck-flame", surface = surface, target = position,
    render_layer = "explosion", animation_offset = math.random(0, 89), time_to_live = ticks})
  rendering.draw_light({sprite = "utility/light_medium", surface = surface, target = position, scale = 2,
    color = {1, 0.4, 0.08}, intensity = 0.8, time_to_live = ticks})
end

-- The carriage called `name` blows up and burns: one that a failing gate cut through, at both gates, or one
-- that was in transit then.
---@param surface LuaSurface
---@param name string
---@param position MapPosition.struct
---@param direction defines.direction?
function Wrecks.blow_up(surface, name, position, direction)
  remains(surface, name, position, true, direction)
  surface.create_entity({name = "massive-explosion", position = position})
  for _, offset in ipairs({{-0.6, -2}, {0.5, 0}, {-0.3, 2}}) do
    local at = {x = position.x + offset[1], y = position.y + offset[2]}
    surface.create_entity({name = "big-explosion", position = at})
    flame(surface, at, math.random(600, 900))
  end
end

-- Wrecks `car` at `pos` and leaves it burning.
---@param surface LuaSurface
---@param car LuaEntity
---@param pos MapPosition
---@param direction defines.direction
function Wrecks.burn(surface, car, pos, direction)
  Wrecks.debris(surface, car, pos, false, direction)
  flame(surface, pos, math.random(300, 540))
end

return Wrecks
