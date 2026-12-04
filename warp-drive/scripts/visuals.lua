-- Drive-core overlays: the state-dependent part of the Warp Drive's graphics.
--
-- The controller draws the static hull and the animation companion its status lamps. The field
-- rings and the light from the core, rings, and spikes change with the drive's state, which an
-- entity animation cannot follow, so they are LuaRendering animations on the controller: one
-- interior (normal blending) and one glow (additive) object per state. Each 10-tick update keeps
-- them matching the record; the game destroys them with the controller.
--
-- Sheets and frame counts come from tools/sprites/models/warp-drive.js, where one 16-frame loop
-- lasts 64 ticks (0.25 frames per tick).
local Visuals = {}

local PREFIX = "bte-warp-drive-"
local RENDER_LAYER = "higher-object-under"
local LOOP_SPEED = 0.25
-- Frames and base speed of each state's overlays; a single-frame interior holds still. Charging
-- and tachyon detection share one neutral glow sheet, tinted by `color`.
local STATES = {
  standby = {frames = 16, speed = LOOP_SPEED / 2},
  detecting = {frames = 16, speed = LOOP_SPEED, color = {0.35, 1, 0.5}},
  charging = {frames = 16, speed = LOOP_SPEED, color = {1, 0.4, 0.95}}, -- pink-electric
  -- Warp starts on its first frame at entry: its shock ring reaches the building's edge 46 ticks
  -- in, when scripts/shockwaves.lua sends the ship-wide ring from there. The shared interior plays
  -- at 2x speed, so the rings counter-rotate twice as fast as while charging.
  warp = {frames = 16, speed = LOOP_SPEED, interior_speed = LOOP_SPEED * 2}
}
-- Charging and detecting run from half to double their base speed and brighten as the level rises.
local CHARGING_MIN_SPEED = 0.5
local CHARGING_MAX_SPEED = 2
local CHARGING_MIN_GLOW = 0.7
-- Speed or brightness changes smaller than this are not worth reissuing.
local CHANGE_TOLERANCE = 0.02

local function destroy_objects(record)
  for _, field in pairs({"visual_interior", "visual_glow"}) do
    local object = record[field]
    if object and object.valid then
      object.destroy()
    end
    record[field] = nil
  end
end

--- Removes the overlays and forgets their state, so the next update recreates them; used on
--- removal and after configuration changes, which may replace the animation prototypes.
function Visuals.reset(record)
  if not record then
    return
  end
  destroy_objects(record)
  record.visual_state = nil
  record.visual_speed = nil
  record.visual_glow_level = nil
  record.visual_activation_until = nil -- legacy field from the separate activation overlay
end

local function wanted_state(record)
  if record.state == "warp" then
    return "warp"
  elseif record.state == "charging" or record.state == "detecting" then
    return record.state
  end
  return "standby"
end

-- LuaRendering shows frame (tick * speed + offset) modulo the frame count. Keeping the frame at
-- `tick` where it was when the speed changes avoids a jump.
local function offset_for(frame, speed, frames)
  return (frame - game.tick * speed) % frames
end

local function draw(record, state, suffix, speed, offset, tint)
  local entity = record.entity
  return rendering.draw_animation({
    animation = PREFIX .. state .. "-" .. suffix,
    target = entity,
    surface = entity.surface,
    render_layer = RENDER_LAYER,
    animation_speed = speed,
    animation_offset = offset,
    tint = tint
  })
end

local function glow_tint(state, level)
  local color = STATES[state].color or {1, 1, 1}
  return {r = color[1] * level, g = color[2] * level, b = color[3] * level, a = level}
end

--- Brings the overlays in line with the record's state. `level` (0 to 1) is charging progress,
--- or detector power while researching; it speeds up and brightens the charging or detecting overlay.
function Visuals.update(record, level)
  local entity = record.entity
  if not entity or not entity.valid then
    return
  end
  local previous = record.visual_state
  local state = wanted_state(record)
  local config = STATES[state]
  local speed = config.speed
  local glow_level = 1
  if state == "charging" or state == "detecting" then
    level = math.max(0, math.min(1, level or 0))
    speed = config.speed * (CHARGING_MIN_SPEED + (CHARGING_MAX_SPEED - CHARGING_MIN_SPEED) * level)
    glow_level = CHARGING_MIN_GLOW + (1 - CHARGING_MIN_GLOW) * level
  end

  local valid = record.visual_interior and record.visual_interior.valid
    and record.visual_glow and record.visual_glow.valid
  if state ~= previous or not valid then
    destroy_objects(record)
    -- Warp entry starts warp on its first frame, so its shock ring hands off to the ship-wide
    -- one; other loops start wherever the tick puts them.
    local interior_speed = config.interior_speed or speed
    local entry = state == "warp" and previous ~= nil and previous ~= "warp"
    local offset = entry and offset_for(0, speed, config.frames) or 0
    local interior_offset = entry and offset_for(0, interior_speed, config.frames) or 0
    record.visual_interior = draw(record, state, "interior", interior_speed, interior_offset)
    record.visual_glow = draw(record, state, "glow", speed, offset, glow_tint(state, glow_level))
    record.visual_state = state
    record.visual_speed = speed
    record.visual_glow_level = glow_level
    return
  end
  if math.abs(speed - record.visual_speed) > CHANGE_TOLERANCE * record.visual_speed then
    local glow = record.visual_glow
    local frame = game.tick * glow.animation_speed + glow.animation_offset
    local offset = offset_for(frame, speed, config.frames)
    for _, object in pairs({record.visual_interior, glow}) do
      object.animation_speed = speed
      object.animation_offset = offset
    end
    record.visual_speed = speed
  end
  if math.abs(glow_level - record.visual_glow_level) > CHANGE_TOLERANCE then
    record.visual_glow.color = glow_tint(state, glow_level)
    record.visual_glow_level = glow_level
  end
end

return Visuals
