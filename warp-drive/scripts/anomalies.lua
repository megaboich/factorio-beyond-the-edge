-- Subspace anomalies: large pastel clouds drifting continuously past the ship while warp holds.
--
-- Every anomaly drifts continuously from bounds.top to bounds.bottom across one unified field.
-- While north of `platform_top - FRONT_CLEARANCE` (covering the asteroid spawn line at
-- `platform_top - 72`), it draws with normal alpha blending (`bte-warp-drive-anomaly-front`) on
-- "explosion" (above asteroids, below "projectile" streaks and "smoke" shockwaves) so engine-
-- spawned asteroids are veiled instead of backlit. As it crosses south toward the ship, its
-- LuaRenderObject switches in place (same position, shape, scale, orientation, and colour) to
-- additive `bte-warp-drive-anomaly` on "under-tiles" so it glides seamlessly beneath the deck.
--
-- Each anomaly is one LuaRendering animation from the 6-shape warp-field anomaly sheet. Movement
-- is staggered across odd and even ticks (30 Hz per cloud, flat per-tick cost) and posing is
-- staggered across alternating 10-tick updates (3 Hz fade/hue, 1 Hz scale/spin) so large ships
-- stay light on UPS. State lives in record.anomalies; each render object also expires on its own
-- shortly after its anomaly would end.
local Anomalies = {}

local ANIMATION = "bte-warp-drive-anomaly"
local FRONT_ANIMATION = "bte-warp-drive-anomaly-front"
-- Frames of the anomaly sheet (tools/sprites/models/warp-field.js), each a separate shape.
local SHAPES = 6
local LAYER = "under-tiles"
-- Above asteroids and objects, below subspace streaks ("projectile") and shockwaves ("smoke").
local FRONT_LAYER = "explosion"
-- Distance north of the platform's leading edge where drifting clouds switch from foreground
-- ("explosion", normal blend) to background ("under-tiles", additive blend) before reaching the
-- deck, while staying well south of the asteroid spawn line (~72 tiles north of platform_top).
local FRONT_CLEARANCE = 34
local EDGE_FADE = 18
local FALLBACK_MARGIN = 128
local TILES_PER_ANOMALY = 36 * 36
-- Very large ships cap here.
local MAX_ANOMALIES = 250
local LIFE_MIN = 30 * 60
local LIFE_MAX = 60 * 60
-- Fraction of its life an anomaly spends fading in, and again fading out.
local FADE = 0.3
local FIELD_FADE_TICKS = 120
-- Downward speed in tiles per tick at Warp-1 (20x slower than WARP_STREAK_SPEED = 0.555 in
-- scripts/warp.lua), scaled linearly with the current warp level.
local SOUTH_SPEED = 0.555 / 20
-- Small organic wander in tiles per tick around the main southward flow.
local DRIFT = 0.005
-- Scale of the sheet's roughly 5-tile shapes: anomalies span about 30 to 60 tiles.
local SCALE_MIN = 6
local SCALE_MAX = 11
-- Turns per tick, at most one turn in about seven minutes.
local SPIN = 1 / 25000
local SATURATION = 0.45
local BRIGHTNESS = 0.55

local function smoothstep(x)
  x = math.max(0, math.min(1, x))
  return x * x * (3 - 2 * x)
end

local function between(low, high)
  return low + math.random() * (high - low)
end

-- Reused scratch tables so per-tick movement and 10-tick posing allocate nothing.
local TARGET = {0, 0}
local COLOR = {0, 0, 0, 0}

-- A pastel colour of `hue` (0 to 1, wrapping), premultiplied by `alpha`.
local function pastel(hue, alpha)
  local h = (hue % 1) * 6
  local i = math.floor(h)
  local f = h - i
  local p, q, t = 1 - SATURATION, 1 - SATURATION * f, 1 - SATURATION * (1 - f)
  local r, g, b
  if i == 0 then r, g, b = 1, t, p
  elseif i == 1 then r, g, b = q, 1, p
  elseif i == 2 then r, g, b = p, 1, t
  elseif i == 3 then r, g, b = p, q, 1
  elseif i == 4 then r, g, b = t, p, 1
  else r, g, b = 1, p, q end
  COLOR[1], COLOR[2], COLOR[3], COLOR[4] = r * alpha, g * alpha, b * alpha, alpha
  return COLOR
end

-- Upgrades legacy dual-layer anomaly records from older saves by dropping the second layer.
local function upgrade_anomaly(anomaly)
  local layers = anomaly.layers
  if layers then
    local l1, l2 = layers[1], layers[2]
    anomaly.s1, anomaly.t1, anomaly.sp1, anomaly.obj1 = l1.stretch, l1.turn, l1.spin, l1.object
    if l2 and l2.object and l2.object.valid then
      l2.object.destroy()
    end
    anomaly.layers = nil
  elseif anomaly.obj2 then
    if anomaly.obj2.valid then
      anomaly.obj2.destroy()
    end
    anomaly.obj2 = nil
  end
end

local function destroy_anomaly(anomaly)
  if anomaly.layers or anomaly.obj2 then
    upgrade_anomaly(anomaly)
  end
  if anomaly.obj1 and anomaly.obj1.valid then
    anomaly.obj1.destroy()
  end
end

local function split_line(bounds)
  local platform_top = bounds.platform_top or (bounds.top + FALLBACK_MARGIN)
  return math.max(bounds.top, math.min(bounds.bottom, platform_top - FRONT_CLEARANCE))
end

-- Smoothly fades clouds near the far outer top and bottom bounds so vertical wrapping is invisible.
local function edge_fade(y, bounds)
  if not bounds then
    return 1
  end
  return smoothstep((y - bounds.top) / EDGE_FADE) * smoothstep((bounds.bottom - y) / EDGE_FADE)
end

-- Draws one anomaly at a random place in `bounds`. The first fill starts each part-way through
-- its life (`pre_aged`), so they do not all fade in and out together.
local function spawn(surface, bounds, pre_aged)
  local life = math.random(LIFE_MIN, LIFE_MAX)
  local age = pre_aged and math.random(0, life - 1) or 0
  local angle = math.random() * 2 * math.pi
  local speed = DRIFT * math.sqrt(math.random())
  local x = between(bounds.left, bounds.right)
  local y = between(bounds.top, bounds.bottom)
  local front = y <= split_line(bounds)
  local shape = math.random(SHAPES)
  local ttl = life - age + FIELD_FADE_TICKS
  return {
    born = game.tick - age,
    life = life,
    front = front,
    x = x,
    y = y,
    vx = speed * math.cos(angle),
    vy = SOUTH_SPEED + speed * math.sin(angle),
    scale_from = between(SCALE_MIN, SCALE_MAX),
    scale_to = between(SCALE_MIN, SCALE_MAX),
    hue_from = math.random(),
    hue_shift = between(-0.25, 0.25),
    s1 = between(0.75, 1.3),
    t1 = math.random(),
    sp1 = between(-SPIN, SPIN),
    obj1 = rendering.draw_animation({
      animation = front and FRONT_ANIMATION or ANIMATION,
      animation_speed = 0,
      animation_offset = shape - 1,
      surface = surface,
      target = {x, y},
      render_layer = front and FRONT_LAYER or LAYER,
      tint = {0, 0, 0, 0},
      time_to_live = ttl
    })
  }
end

-- Scales, turns, recolours, and fades one anomaly for `now`. Positions are already updated by
-- Anomalies.tick; slow sub-degree spin and scale changes update every 60 ticks.
local function pose(anomaly, field, now, bounds)
  local age = now - anomaly.born
  local progress = age / anomaly.life
  local fade = smoothstep(progress / FADE) * smoothstep((1 - progress) / FADE)
    * edge_fade(anomaly.y, bounds) * field * BRIGHTNESS
  local hue = anomaly.hue_from + anomaly.hue_shift * progress
  local obj1 = anomaly.obj1
  if not anomaly.posed_at or now - anomaly.posed_at >= 60 then
    anomaly.posed_at = now
    local scale = anomaly.scale_from + (anomaly.scale_to - anomaly.scale_from) * smoothstep(progress)
    local s1 = anomaly.s1
    obj1.x_scale = scale * s1
    obj1.y_scale = scale / s1
    obj1.orientation = (anomaly.t1 + anomaly.sp1 * age) % 1
  end
  if not anomaly.a1 or math.abs(fade - anomaly.a1) > 0.003 then
    anomaly.a1 = fade
    obj1.color = pastel(hue, fade)
  end
end

function Anomalies.destroy(record)
  for _, anomaly in pairs(record.anomalies or {}) do
    destroy_anomaly(anomaly)
  end
  record.anomalies = nil
  record.anomaly_bounds = nil
  record.anomaly_tick = nil
  record.anomaly_field_since = nil
  record.anomaly_field_until = nil
end

-- Whether any connected player is viewing `surface` directly or through an open Warp Drive window.
-- Purely visual per-tick LuaRendering updates are skipped while nobody can see the surface, and
-- wrap cleanly to the current tick the instant a player looks at the platform.
local function surface_viewed(surface, platform_index)
  for _, player in pairs(game.connected_players) do
    if player.surface == surface then
      return true
    end
    if platform_index then
      local frame = player.gui.screen.bte_warp_drive_window
      if frame and frame.tags and frame.tags.platform_index == platform_index then
        return true
      end
    end
  end
  return false
end

--- Advances anomaly positions southward at a speed proportional to the active warp level,
-- staggered across odd and even ticks (30 Hz per cloud) to halve per-tick LuaRendering writes,
-- and switches each cloud's render layer in place as it crosses ahead of the platform deck.
function Anomalies.tick(record, force_sync)
  local anomalies = record.anomalies
  if not anomalies then
    return
  end
  local surface = record.surface or (record.entity and record.entity.valid and record.entity.surface)
  if not force_sync and (not surface or not surface_viewed(surface, record.platform_index)) then
    return
  end
  local tick = game.tick
  local dt = tick - (record.anomaly_tick or tick)
  record.anomaly_tick = tick
  if dt <= 0 then
    return
  end
  local bounds = record.anomaly_bounds or record.lightning_bounds
  local left = bounds and bounds.left or 0
  local right = bounds and bounds.right or 0
  local top = bounds and bounds.top or 0
  local bottom = bounds and bounds.bottom or 0
  local split_y = bounds and split_line(bounds) or top
  local width = right - left
  local height = bottom - top
  local level = math.max(1, record.warp_level or 1)
  local staggered = (not force_sync) and dt == 1
  local start = staggered and ((tick % 2) + 1) or 1
  local stride = staggered and 2 or 1
  local step = (staggered and 2 or dt) * level
  local target = TARGET
  for index = start, #anomalies, stride do
    local anomaly = anomalies[index]
    if anomaly.layers or anomaly.obj2 then
      upgrade_anomaly(anomaly)
    end
    local vy = anomaly.vy
    if vy < SOUTH_SPEED * 0.5 then
      vy = SOUTH_SPEED
      anomaly.vy = vy
    end
    local x = anomaly.x + anomaly.vx * step
    local y = anomaly.y + vy * step
    if width > 0 and (x < left or x > right) then
      x = left + (x - left) % width
    end
    if height > 0 and y > bottom then
      y = top + (y - top) % height
    end
    anomaly.x, anomaly.y = x, y
    local obj1 = anomaly.obj1
    if obj1.valid then
      local want_front = y <= split_y
      if want_front ~= anomaly.front then
        anomaly.front = want_front
        obj1.animation = want_front and FRONT_ANIMATION or ANIMATION
        obj1.render_layer = want_front and FRONT_LAYER or LAYER
      end
      target[1], target[2] = x, y
      obj1.target = target
    end
  end
end

--- Keeps the field filled while `active` (warp holds) over `bounds`, and fades it out otherwise.
function Anomalies.update(record, surface, bounds, active)
  local tick = game.tick
  if bounds then
    record.anomaly_bounds = bounds
  end
  local active_bounds = bounds or record.anomaly_bounds
  local field
  if active and bounds then
    record.anomaly_field_until = nil
    record.anomaly_field_since = record.anomaly_field_since or tick
    field = smoothstep((tick - record.anomaly_field_since) / FIELD_FADE_TICKS)
  else
    if not record.anomalies then
      return
    end
    record.anomaly_field_since = nil
    record.anomaly_field_until = record.anomaly_field_until or tick
    field = 1 - smoothstep((tick - record.anomaly_field_until) / FIELD_FADE_TICKS)
    if field <= 0 then
      Anomalies.destroy(record)
      return
    end
  end

  local anomalies = record.anomalies or {}
  local first_fill = record.anomalies == nil
  record.anomalies = anomalies
  if first_fill then
    record.anomaly_tick = tick
  end
  for index = #anomalies, 1, -1 do
    local anomaly = anomalies[index]
    if anomaly.layers or anomaly.obj2 then
      upgrade_anomaly(anomaly)
    end
    local valid = anomaly.obj1 and anomaly.obj1.valid
    if not valid or tick - anomaly.born >= anomaly.life then
      destroy_anomaly(anomaly)
      table.remove(anomalies, index)
    end
  end
  local spawned_from = #anomalies + 1
  if active and bounds then
    local target = math.min(MAX_ANOMALIES, math.floor(
      (bounds.right - bounds.left) * (bounds.bottom - bounds.top) / TILES_PER_ANOMALY))
    for _ = spawned_from, target do
      anomalies[#anomalies + 1] = spawn(surface, bounds, first_fill)
    end
  end
  if surface_viewed(surface, record.platform_index) then
    Anomalies.tick(record, true)
    -- Stagger pose across alternating 10-tick updates (3 Hz per cloud), while always posing
    -- newly spawned anomalies immediately so they appear scaled and tinted on their first frame.
    local parity = (math.floor(tick / 10) % 2) + 1
    for index = parity, spawned_from - 1, 2 do
      pose(anomalies[index], field, tick, active_bounds)
    end
    for index = spawned_from, #anomalies do
      pose(anomalies[index], field, tick, active_bounds)
    end
  else
    -- Pose newly created anomalies once so switching Remote View onto an in-flight platform shows
    -- scaled, tinted clouds on the very first frame.
    for index = spawned_from, #anomalies do
      pose(anomalies[index], field, tick, active_bounds)
    end
  end
end

return Anomalies
