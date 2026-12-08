-- Warp discharge arcs: short electric arcs from the four corner discharge spikes to the core column
-- while the drive is charging or in warp, drawn as bte-warp-drive-arc beams (the Tesla turret's chain beam
-- without its damage). Each beam removes itself after `duration` ticks, so only spike timing is stored.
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

-- Chance per drive update (10 ticks) of a new arc in warp, and how long one lasts.
local ARC_CHANCE = 0.6
local MIN_TICKS = 6
local MAX_TICKS = 14

-- While charging, strikes follow the Stargate's charge choreography: the mean gap between strikes
-- shrinks with the square of the missing charge, from 90 ticks when empty to 4.5 ticks when full
-- (over two strikes per 10-tick update). Each strike flashes for CHARGE_FLASH_TICKS with a zap.
local CHARGE_GAP_FULL = 4.5
local CHARGE_GAP_EMPTY = 90
local CHARGE_FLASH_TICKS = 10
local UPDATE_TICKS = 10
local ZAP = "bte-warp-drive-charge-zap"

local function strike(entity, ticks, route, target)
  route = route or TARGETS[math.random(#TARGETS)]
  target = target or route.targets[math.random(#route.targets)]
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

-- A spike that has just discharged needs time to build up again, so pick a spike whose last arc has
-- ended, and never the previous spike while another is free. With every spike busy, the one that
-- fired longest ago strikes. Each spike also avoids repeating its previous column point.
-- record.arc_spike_ready holds, per spike, the tick its last arc ends.
local function pick(record, ticks)
  local now = game.tick
  local ready = record.arc_spike_ready or {}
  local free, oldest = {}, nil
  for i = 1, #TARGETS do
    local at = ready[i] or 0
    if at <= now and i ~= record.last_arc_spike then free[#free + 1] = i end
    if i ~= record.last_arc_spike and (not oldest or at < (ready[oldest] or 0)) then oldest = i end
  end
  local index = #free > 0 and free[math.random(#free)] or oldest
  local route = TARGETS[index]
  local last, count = (record.arc_spike_target or {})[index], #route.targets
  local choice = math.random(last and count - 1 or count)
  if last and choice >= last then choice = choice + 1 end
  local last_targets = record.arc_spike_target or {}
  last_targets[index] = choice
  ready[index] = now + ticks
  record.arc_spike_ready, record.arc_spike_target, record.last_arc_spike = ready, last_targets, index
  return route, route.targets[choice]
end

-- A single bolt from a spike to the column, with a zap and a short blue flash whose strength
-- follows the charge.
local function charge_strike(record, entity, fill)
  local route, target = pick(record, CHARGE_FLASH_TICKS)
  local origin, surface = entity.position, entity.surface
  local x, y = origin.x + route.spike[1], origin.y + route.spike[2]
  strike(entity, CHARGE_FLASH_TICKS, route, target)
  rendering.draw_light({sprite = "utility/light_medium", surface = surface,
    target = {x + (target[1] - route.spike[1]) / 2, y + (target[2] - route.spike[2]) / 2}, scale = 2 + 1.5 * fill, intensity = 0.15 + 0.25 * fill,
    color = {0.32, 0.75, 1}, time_to_live = CHARGE_FLASH_TICKS})
  if helpers.is_valid_sound_path(ZAP) then
    surface.play_sound({path = ZAP, position = {x, y}, volume_modifier = 0.45 + 0.55 * fill})
  end
end

-- Schedules strikes ahead of the drive's 10-tick update, so near full charge several land in one
-- update. Stochastic rounding keeps the mean gap exact despite whole-tick scheduling.
local function update_charging(record, entity, fill)
  local now = game.tick
  local next_tick = record.next_charge_arc_tick or now
  local strikes = 0
  while next_tick < now + UPDATE_TICKS and strikes < 3 do
    charge_strike(record, entity, fill)
    strikes = strikes + 1
    local mean = CHARGE_GAP_FULL + (CHARGE_GAP_EMPTY - CHARGE_GAP_FULL) * (1 - fill) ^ 2
    local gap = mean + (2 * math.random() - 1) * math.min(mean * 0.45, mean - 3)
    next_tick = math.max(next_tick, now) + math.floor(gap + math.random())
  end
  record.next_charge_arc_tick = next_tick
end

--- Warp entry: all four spikes strike the column at once, as the warp overlay's first frame
--- sends its shock ring out from the core.
function Arcs.burst(record)
  local entity = record.entity
  if not (entity and entity.valid and prototypes.entity[BEAM]) then
    return
  end
  local ready = {}
  for i, route in pairs(TARGETS) do
    strike(entity, MAX_TICKS + 10, route)
    ready[i] = game.tick + MAX_TICKS + 10
  end
  record.arc_spike_ready = ready
end

--- Called every drive update: may send one arc in warp; while charging, strikes grow more frequent
--- and brighter as `fill` (the charge fraction) rises.
function Arcs.update(record, fill)
  local entity = record.entity
  if record.state ~= "charging" then
    record.next_charge_arc_tick = nil
  end
  if not (entity and entity.valid and prototypes.entity[BEAM]) then
    return
  end
  if record.state == "charging" then
    update_charging(record, entity, math.max(0, math.min(1, fill or 0)))
  elseif record.state == "warp" and math.random() < ARC_CHANCE then
    local ticks = math.random(MIN_TICKS, MAX_TICKS)
    strike(entity, ticks, pick(record, ticks))
  end
end

return Arcs
