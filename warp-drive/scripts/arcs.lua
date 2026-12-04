-- Warp discharge arcs: short electric arcs from the four corner discharge spikes to the core column
-- while the drive is in warp, drawn as bte-warp-drive-arc beams (the Tesla turret's chain beam
-- without its damage). Each beam removes itself after `duration` ticks, so nothing is stored.
--
-- Points are screen positions relative to the drive, in tiles, taken from
-- tools/sprites/models/warp-drive.js: a point at height h above ground position (x, z) is drawn
-- at (x, z - h * cot 50°). The column is squashed front to back (ROUND_DEPTH 0.78) like the rest
-- of the round core. Targets sit on its rib cage, at the heights of the middle three rings.
local Arcs = {}

local BEAM = "bte-warp-drive-arc"
local COT = 0.8391 -- cot(50°), the sprites' camera elevation

local function screen(x, z, height)
  return {x, z - height * COT}
end

local SPIKE = 2.45
local SPIKE_TIP = 2.39
local COIL_REACH = 1.22
local COILS = {2.14, 2.83, 3.52}
local ROUND_DEPTH = 0.78

-- Each spike and the column points it can reach: front spikes strike its front quarter, back
-- spikes its sides (its back is hidden behind it).
local TARGETS = {}
for _, corner in pairs({{-1, -1}, {1, -1}, {-1, 1}, {1, 1}}) do
  local sx, sz = corner[1], corner[2]
  local targets = {}
  for _, height in pairs(COILS) do
    if sz > 0 then
      local d = COIL_REACH / math.sqrt(2)
      targets[#targets + 1] = screen(sx * d, sz * d * ROUND_DEPTH, height)
    else
      targets[#targets + 1] = screen(sx * COIL_REACH, 0, height)
    end
  end
  TARGETS[#TARGETS + 1] = {spike = screen(sx * SPIKE, sz * SPIKE, SPIKE_TIP), targets = targets}
end

-- Chance per drive update (10 ticks) of a new arc in warp (half that while charging), and how
-- long one lasts.
local ARC_CHANCE = 0.6
local CHARGING_SHARE = 0.5
local MIN_TICKS = 6
local MAX_TICKS = 14

local function strike(entity, ticks, route)
  route = route or TARGETS[math.random(#TARGETS)]
  local target = route.targets[math.random(#route.targets)]
  local origin = entity.position
  local source = {origin.x + route.spike[1], origin.y + route.spike[2]}
  return entity.surface.create_entity({
    name = BEAM,
    position = source,
    source_position = source,
    target_position = {origin.x + target[1], origin.y + target[2]},
    duration = ticks
  })
end

--- Warp entry: all four spikes strike the column at once, as the warp overlay's first frame
--- sends its shock ring out from the core.
function Arcs.burst(record)
  local entity = record.entity
  if not (entity and entity.valid and prototypes.entity[BEAM]) then
    return
  end
  for _, route in pairs(TARGETS) do
    strike(entity, MAX_TICKS + 10, route)
  end
end

--- Called every drive update: may send one arc in warp, or at half the rate while charging.
function Arcs.update(record)
  local entity = record.entity
  local chance = record.state == "warp" and ARC_CHANCE
    or record.state == "charging" and ARC_CHANCE * CHARGING_SHARE or 0
  if chance == 0 or not (entity and entity.valid and prototypes.entity[BEAM]) then
    return
  end
  if math.random() < chance then
    strike(entity, math.random(MIN_TICKS, MAX_TICKS))
  end
end

return Arcs
