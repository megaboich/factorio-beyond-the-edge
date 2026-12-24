---@alias GateBurst {gate:LuaEntity, surface:LuaSurface, cx:number, cy:number, at:integer}

local Hazards = {}
local protected = {["rail-signal"] = true, ["rail-chain-signal"] = true, ["rail-ramp"] = true,
  ["rail-support"] = true, ["straight-rail"] = true, ["half-diagonal-rail"] = true,
  ["curved-rail-a"] = true, ["curved-rail-b"] = true, ["legacy-straight-rail"] = true, ["legacy-curved-rail"] = true,
  -- Low objects flush with the ground: the burst passes over them.
  ["lamp"] = true, ["arithmetic-combinator"] = true, ["decider-combinator"] = true,
  ["constant-combinator"] = true, ["selector-combinator"] = true, ["display-panel"] = true,
  ["power-switch"] = true, ["transport-belt"] = true, ["underground-belt"] = true, ["splitter"] = true,
  ["lane-splitter"] = true, ["loader-1x1"] = true, ["loader"] = true, ["linked-belt"] = true,
  ["pipe"] = true, ["pipe-to-ground"] = true, ["heat-pipe"] = true, ["land-mine"] = true}

-- The burst column reaches full length at frame 16 of the kawoosh (4 ticks a frame, scripts/gate.lua
-- KAWOOSH). Everything caught dies then, in the middle of the burst rather than at ignition.
local STRIKE = 64

-- Half-width in tiles of each row south of the gate, following the foam on frame 16.
local PLUME = {3, 3, 3, 2}

---@param burst GateBurst
---@return BoundingBox
local function bounds(burst)
  return {{burst.cx - 7, burst.cy - 5}, {burst.cx + 7, burst.cy + 7 + #PLUME}}
end

-- Test entity centers, including ghosts. The two northern rows of the gate stay clear.
---@param p MapPosition.struct
---@param burst GateBurst
---@return boolean
local function inside(p, burst)
  local x, y = p.x - burst.cx, p.y - burst.cy
  if y < -5 or y >= 7 + #PLUME then return false end
  local half = y < 7 and 7 or PLUME[math.floor(y - 7) + 1]
  return x >= -half and x < half
end

-- A caught character is held in place and dies with the gate as the cause when the column
-- strikes, so the death screen names the Stargate instead of the last enemy seen.
---@param character LuaEntity
---@param gate LuaEntity
---@param at integer
local function catch(character, gate, at)
  storage.kawoosh_victims = storage.kawoosh_victims or {}
  local key = character.unit_number
  if storage.kawoosh_victims[key] then return end
  ---@cast key -nil
  storage.kawoosh_victims[key] = {entity = character, gate = gate, position = character.position,
    speed = character.character_running_speed_modifier, at = at}
  character.character_running_speed_modifier = -1
end

---@param entity LuaEntity
---@return boolean
local function vehicle(entity)
  return entity.type == "car" or entity.type == "spider-vehicle" or entity.type == "locomotive"
    or entity.type:match("%-wagon$") ~= nil
end

---@param entity LuaEntity
---@return LuaEntity[]
local function riders(entity)
  local passenger = (entity.type == "car" or entity.type == "spider-vehicle") and entity.get_passenger() or nil
  local list = {}
  for _, rider in pairs({entity.get_driver() or false, passenger or false}) do
    if rider and rider.object_name == "LuaEntity" and rider.valid then list[#list + 1] = rider end
  end
  return list
end

-- Test centres, not bounding boxes: a character standing in the rear two rows is safe even
-- when its collision box crosses the boundary.
---@param burst GateBurst
---@return LuaEntity[]
local function caught(burst)
  local found = {}
  for _, entity in pairs(burst.surface.find_entities_filtered({area = bounds(burst)})) do
    if entity.valid and entity.destructible and entity ~= burst.gate and not protected[entity.type]
        and not entity.type:match("^elevated%-.*rail") and entity.name ~= "bte-stargate-tug"
        and inside(entity.position, burst) then
      found[#found + 1] = entity
    end
  end
  return found
end

-- At ignition, people in the zone are held so they cannot run clear. The column strikes STRIKE
-- ticks later and destroys whatever stands in the zone then.
---@param record StargateRecord
function Hazards.burst(record)
  if not settings.global["bte-stargate-deadly-kawoosh"].value then return end
  -- Tests spare every burst (true), or all but those on chosen surfaces ({deadly = set of indices}).
  local spared = storage.test_harmless_kawoosh
  if spared == true or spared and not spared[record.surface.index] then return end
  local burst = {gate = record.entity, surface = record.surface, cx = record.cx, cy = record.cy,
    at = game.tick + STRIKE}
  for _, entity in pairs(caught(burst)) do
    if entity.type == "character" then
      catch(entity, burst.gate, burst.at)
    elseif vehicle(entity) then
      for _, rider in pairs(riders(entity)) do catch(rider, burst.gate, burst.at) end
    end
  end
  storage.kawoosh_bursts = storage.kawoosh_bursts or {}
  table.insert(storage.kawoosh_bursts, burst)
end

---@param victim {entity:LuaEntity,speed:number?}
local function release(victim)
  local character = victim.entity
  if character.valid then character.character_running_speed_modifier = victim.speed or 0 end
end

-- Whether the gate still forms or holds its veil. A connection closed before the column reaches
-- full length cancels the strike.
---@param gate LuaEntity
---@return boolean?
local function burning(gate)
  if not gate.valid then return false end
  local record = storage.gates[gate.unit_number]
  return record and (record.veil_from ~= nil or record.open == true
    or record.receiving == "forming" or record.receiving == "steady")
end

---@param burst GateBurst
local function strike(burst)
  local gate = burst.gate
  if not (burst.surface.valid and burning(gate)) then
    for key, victim in pairs(storage.kawoosh_victims or {}) do
      if victim.gate == gate and victim.at == burst.at then
        release(victim)
        storage.kawoosh_victims[key] = nil
      end
    end
    return
  end
  for _, entity in pairs(caught(burst)) do
    if entity.valid then
      if entity.type == "character" then
        catch(entity, gate, game.tick)
      else
        if vehicle(entity) then
          for _, rider in pairs(riders(entity)) do catch(rider, gate, game.tick) end
        end
        if entity.valid and entity.health then entity.die(gate.force, gate)
        elseif entity.valid and entity.type == "item-entity" then entity.destroy() end
      end
    end
  end
  -- die() leaves a ghost of each building it kills, and robots would rebuild it in the burst's
  -- path, so the column also clears every ghost in its zone (old ones and those just left).
  for _, ghost in pairs(burst.surface.find_entities_filtered({area = bounds(burst), type = "entity-ghost"})) do
    if ghost.valid and inside(ghost.position, burst) then ghost.destroy() end
  end
end

---@return boolean
function Hazards.pending()
  return (storage.kawoosh_victims ~= nil and next(storage.kawoosh_victims) ~= nil)
    or (storage.kawoosh_bursts ~= nil and next(storage.kawoosh_bursts) ~= nil)
end

function Hazards.update()
  local now = game.tick
  local bursts = storage.kawoosh_bursts or {}
  for i = #bursts, 1, -1 do
    if now >= bursts[i].at then
      strike(table.remove(bursts, i))
    end
  end
  for key, victim in pairs(storage.kawoosh_victims or {}) do
    local character = victim.entity
    if not character.valid then
      storage.kawoosh_victims[key] = nil
    elseif now >= victim.at then
      storage.kawoosh_victims[key] = nil
      character.character_running_speed_modifier = victim.speed or 0
      local gate = victim.gate
      if gate and gate.valid then character.die(gate.force, gate) else character.die() end
    else
      -- Keep it out of vehicles and in place: an ejected rider lands beside its wreck.
      local vehicle = character.vehicle
      if vehicle then
        if vehicle.get_driver() == character then vehicle.set_driver(nil) end
        if (vehicle.type == "car" or vehicle.type == "spider-vehicle") and vehicle.get_passenger() == character then
          vehicle.set_passenger(nil)
        end
      end
      character.walking_state = {walking = false, direction = defines.direction.north}
    end
  end
end

-- Use the same visual fire as a train wreck. It must not spread to a neighbouring gate.
---@param record StargateRecord
function Hazards.explode(record)
  local surface = record.surface
  surface.create_entity({name = "massive-explosion", position = record.center})
  -- One explosion and one flame in each cell of a 3-tile grid over the 14×14 footprint, jittered
  -- within the cell so the cover stays even. Sizes are drawn at random from small to massive.
  local blasts = {"explosion", "medium-explosion", "medium-explosion", "big-explosion", "big-explosion", "massive-explosion"}
  for x = -6, 6, 3 do
    for y = -6, 6, 3 do
      ---@return number
      local function jitter() return (math.random() - 0.5) * 2.6 end
      surface.create_entity({name = blasts[math.random(#blasts)],
        position = {record.cx + x + jitter(), record.cy + y + jitter()}})
      local point = {record.cx + x + jitter(), record.cy + y + jitter()}
      local size = 0.5 + math.random() * 1.1
      local ticks = math.random(240, 600)
      rendering.draw_animation({animation = "bte-stargate-wreck-flame", surface = surface, target = point,
        x_scale = size, y_scale = size, render_layer = "explosion", animation_offset = math.random(0, 89),
        animation_speed = 0.8 + math.random() * 0.4, time_to_live = ticks})
      rendering.draw_light({sprite = "utility/light_medium", surface = surface, target = point, scale = 2 * size,
        color = {1, 0.4, 0.08}, intensity = 0.8, time_to_live = ticks})
    end
  end
end

return Hazards
