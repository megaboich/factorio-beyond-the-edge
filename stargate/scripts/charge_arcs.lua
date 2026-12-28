---@alias GateArcEffect LuaEntity|LuaRenderObject

---@alias GateArcPair {id:integer,[integer]:number[]}

local Arcs = {}
-- Charging strikes only. During the discharge they run at their peak rate; they stop when the
-- veil starts forming (gate.lua).
local FLASH_TICKS = 10
local ZAP = "bte-stargate-charge-zap"

-- Project the V tips from stargate-parts.js, including lean() and the front face
-- offset. cx/cy is the centre of the deck, one tile southeast of the entity origin.
local tips = {}
local slope = math.tan(math.rad(50))
local radius = 5.05 + (0.15 * 0.64 - 0.25) * 0.78 * 0.85
---@param i integer
---@return boolean
local function exposed_tip(i) return i ~= 4 and i ~= 5 end
for i = 0, 8 do
  local angle = math.rad(90 + i * 40)
  local height = 2.8 + radius * math.sin(angle)
  tips[i] = {radius * math.cos(angle) * (1 - 0.0055 * math.max(0, height)),
    2 + 0.665 - height / slope}
end

-- The four far-side locks are ±3 and ±4 positions away (120° or 160°).
-- Enumerate each undirected pair once. Preserve the old offset-4 pair IDs.
local all, exposed, by_id = {}, {}, {}
for i = 0, 8 do
  for offset = 3, 4 do
    local j = (i + offset) % 9
    local pair = {tips[i], tips[j], id = i + (4 - offset) * 9}
    by_id[pair.id] = pair
    all[#all + 1] = pair
    if exposed_tip(i) and exposed_tip(j) then exposed[#exposed + 1] = pair end
  end
end

---@param a GateArcPair
---@param b GateArcPair?
---@return boolean
local function separate(a, b)
  return not b or (a[1] ~= b[1] and a[1] ~= b[2] and a[2] ~= b[1] and a[2] ~= b[2])
end

-- Some two-strike histories leave seven visible locks but no legal far-side
-- chord among the three unused ones. Rule those histories out at selection,
-- even on plain gates, so switching to double track never stalls a charge.
for _, last in ipairs(all) do
  last.follow = {}
  for _, candidate in ipairs(all) do
    if separate(candidate, last) then
      for _, spare in ipairs(exposed) do
        if separate(spare, last) and separate(spare, candidate) then
          last.follow[candidate.id] = true
          break
        end
      end
    end
  end
end

---@param record StargateRecord
---@param routes GateArcPair[]
---@return GateArcPair
local function choose(record, routes)
  local last, older = by_id[record.last_arc_pair], by_id[record.older_arc_pair]
  local eligible = {}
  for _, candidate in ipairs(routes) do
    if (not last or last.follow[candidate.id]) and separate(candidate, older) then
      eligible[#eligible + 1] = candidate
    end
  end
  return eligible[math.random(#eligible)]
end

-- Store the light alongside its beam entities so redraws and interrupted
-- activations remove both together. Natural expiry covers isolated flashes.
---@param record StargateRecord
---@param segments GateArcEffect[]
---@param x number
---@param y number
---@param scale number
---@param intensity number
---@param duration integer
local function glow(record, segments, x, y, scale, intensity, duration)
  segments[#segments + 1] = rendering.draw_light({sprite = "utility/light_medium",
    target = {record.cx + x, record.cy + y}, surface = record.entity.surface,
    scale = scale, intensity = intensity, color = {0.32, 0.75, 1}, time_to_live = duration})
end

---@param effects GateArcEffect[]?
local function clear(effects)
  if not effects then return end
  for _, effect in ipairs(effects) do
    if effect.valid then effect.destroy() end
  end
end

---@param record StargateRecord
function Arcs.stop(record)
  if record.charge_arc and record.charge_arc.valid then record.charge_arc.destroy() end
  clear(record.charge_segments)
  clear(record.prior_charge_segments)
  record.prior_charge_segments, record.next_arc_tick = nil, nil
  record.charge_segments, record.arc_double = nil, nil
  record.charge_arc, record.last_arc_tick = nil, nil
  -- Fields of the removed opening patterns, still in older saves.
  record.peak_refresh, record.peak_stage = nil, nil
end

-- Append one jagged bolt. Its last segment always lands exactly on the target.
---@param record StargateRecord
---@param a number[]
---@param b number[]
---@param segments GateArcEffect[]
---@param duration integer
local function bolt(record, a, b, segments, duration)
  local x, y = record.cx + a[1], record.cy + a[2]
  local dx, dy = b[1] - a[1], b[2] - a[2]
  local from = {x, y}
  local sign = math.random(2) == 1 and -1 or 1
  for k = 1, 4 do
    local to
    if k < 4 then
      local t = (k + math.random() * 0.32 - 0.16) / 4
      local bend = sign * (0.035 + math.random() * 0.065)
      to = {x + t * dx - bend * dy, y + t * dy + bend * dx}
    else
      to = {record.cx + b[1], record.cy + b[2]}
    end
    segments[#segments + 1] = record.surface.create_entity({name = "bte-stargate-charge-arc", position = from,
      source_position = from, target_position = to, duration = duration})
    from, sign = to, -sign
  end
end

-- Start at most one flash per update. Each lasts ten ticks; gaps of six or nine
-- ticks near full charge let independent strikes overlap without launching a volley.
---@param record StargateRecord
---@param now integer
---@param fill number
---@return boolean struck
function Arcs.update(record, now, fill)
  local double = record.railway == "left" or record.railway == "right"
  if double and not record.arc_double then Arcs.stop(record) end
  if record.next_arc_tick and now < record.next_arc_tick then return false end
  local mean = 7.5 + 52.5 * (1 - fill)^2
  local spread = math.min(mean * 0.45, mean - 6)
  local gap = mean + (2 * math.random() - 1) * spread
  -- Stochastic rounding to the gate's three-tick update avoids slowing down every
  -- non-integral gap. At full charge the mean is 7.5 ticks (eight strikes/second).
  record.next_arc_tick = now + 3 * math.floor(gap / 3 + math.random())
  clear(record.prior_charge_segments)
  record.prior_charge_segments = record.charge_segments
  local pair = choose(record, double and exposed or all)
  -- History belongs to the gate and advances only on a strike, never on a tick,
  -- a reversal of source/target, a change of layout, or a pause in charging.
  record.older_arc_pair, record.last_arc_pair = record.last_arc_pair, pair.id
  local start = math.random(2)
  local a, b = pair[start], pair[3 - start]
  local segments = {}
  record.surface.play_sound({path = ZAP, position = {record.cx + a[1], record.cy + a[2]}})
  bolt(record, a, b, segments, FLASH_TICKS)
  glow(record, segments, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, 3.5, 0.24, FLASH_TICKS)
  record.charge_segments, record.arc_double = segments, double
  record.last_arc_tick = now
  return true
end

return Arcs
