---@alias GateBurst {gate:LuaEntity, id:integer?, link:StargateLink?, surface:LuaSurface, cx:number, cy:number, at:integer, ring:EntitySearchFilters?, struck:boolean?, harmless:boolean?}

local Buildings = require("scripts.buildings")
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

-- The burst column reaches full length at frame 16 of the kawoosh (4 ticks a frame, scripts/gate_visuals.lua
-- KAWOOSH). Everything caught dies then, in the middle of the burst rather than at ignition.
local STRIKE = 64

-- Every charging arc hurts the creatures within SHOCK_REACH tiles of the ring, which spans RING_HALF_WIDTH
-- tiles to each side. A full charge is about 45 arcs: enough to kill small biters, not a healthy character.
local SHOCK_DAMAGE, SHOCK_REACH = 4, 2
local RING_Z, RING_HALF_WIDTH = 2, 5
local CREATURES = {"character", "unit", "spider-unit"}

-- The rectangles that the burst covers, relative to the gate: what the foam of frame 16 covers on the screen,
-- the ring's opening and then the column south of it. Whatever it does not seem to touch survives.
local ZONE = {{-4.5, -3, 4.5, 3}, {-3, 3, 3, 10}, {-2, 10, 2, 11}}
-- An area search also returns boxes that only share an edge with it, such as those of a gate right beside this one.
local INSET = 0.01
-- Remnants have no collision box, only a position. They are cleared up to this far outside the rectangles.
local WRECK_REACH = -1.5

-- Everything whose collision box reaches into the zone, turned boxes included. Can list an entity twice.
---@param burst GateBurst
---@param kind string? Only entities of this type.
---@param inset number?
---@return LuaEntity[]
local function touched(burst, kind, inset)
  inset = inset or INSET
  local found = {}
  for _, r in ipairs(ZONE) do
    for _, entity in pairs(burst.surface.find_entities_filtered({type = kind, area = {
        {burst.cx + r[1] + inset, burst.cy + r[2] + inset}, {burst.cx + r[3] - inset, burst.cy + r[4] - inset}}})) do
      found[#found + 1] = entity
    end
  end
  return found
end

-- A caught character is held in place and dies with the gate as the cause when the column
-- strikes, so the death screen names the Stargate instead of the last enemy seen.
---@param character LuaEntity
---@param gate LuaEntity
---@param at integer
local function catch(character, gate, at)
  storage.kawoosh_victims = storage.kawoosh_victims or {}
  local key = character.unit_number
  local held = storage.kawoosh_victims[key]
  if held then
    held.at = math.min(held.at, at)
    return
  end
  ---@cast key -nil
  storage.kawoosh_victims[key] = {entity = character, gate = gate, id = Buildings.key(gate), position = character.position,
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

---@param burst GateBurst
---@return LuaEntity[]
local function caught(burst)
  local found = {}
  for _, entity in ipairs(touched(burst)) do
    if entity.valid and entity.destructible and entity ~= burst.gate and not protected[entity.type]
        and not entity.type:match("^elevated%-.*rail") and entity.name ~= "bte-stargate-tug" then
      found[#found + 1] = entity
    end
  end
  return found
end

-- Tests spare every burst (true), or all but those on chosen surfaces ({deadly = set of indices}).
---@param record StargateRecord
---@return boolean
local function deadly(record)
  local spared = storage.test_harmless_kawoosh
  return settings.global["bte-stargate-deadly-kawoosh"].value == true
    and not (spared == true or spared and not spared[record.surface.index])
end

-- One arc between the chevrons. Units get no attacker, so they do not turn on the gate.
---@param record StargateRecord
function Hazards.shock(record)
  if not deadly(record) then return end
  local gate, x, y = record.entity, record.cx, record.cy + RING_Z
  local width = RING_HALF_WIDTH + SHOCK_REACH
  for _, entity in pairs(record.surface.find_entities_filtered({type = CREATURES,
      area = {{x - width, y - SHOCK_REACH}, {x + width, y + SHOCK_REACH}}})) do
    local person = entity.valid and entity.type == "character"
    if entity.valid and entity.destructible and not (person and entity.vehicle) then
      local p = entity.position
      local dx, dy = math.max(0, math.abs(p.x - x) - RING_HALF_WIDTH), p.y - y
      if dx * dx + dy * dy <= SHOCK_REACH * SHOCK_REACH then
        if person then entity.damage(SHOCK_DAMAGE, gate.force, "electric", gate, gate)
        else entity.damage(SHOCK_DAMAGE, gate.force, "electric") end
      end
    end
  end
end

-- At ignition, people in the zone are held so they cannot run clear. The column strikes STRIKE
-- ticks later and destroys whatever stands in the zone then. Until the gate opens, the forming veil
-- also kills every traveller in the ring at once, before and after the strike. A burst that is not deadly
-- only clears wrecks (strike()).
---@param record StargateRecord
function Hazards.burst(record)
  storage.kawoosh_bursts = storage.kawoosh_bursts or {}
  local burst = {gate = record.entity, id = record.unit_number, link = record.link, surface = record.surface, cx = record.cx, cy = record.cy,
    at = game.tick + STRIKE, harmless = not deadly(record)}
  table.insert(storage.kawoosh_bursts, burst)
  if burst.harmless then return end
  burst.ring = record.search_filter
  for _, entity in pairs(caught(burst)) do
    if entity.type == "character" then
      catch(entity, burst.gate, burst.at)
    elseif vehicle(entity) then
      for _, rider in pairs(riders(entity)) do catch(rider, burst.gate, burst.at) end
    end
  end
end

-- Release immediately, before another sender can hold the same character with a later deadline.
---@param gate LuaEntity
---@param at integer? Only release the victims of this strike when discarding an old burst.
function Hazards.cancel(gate, at)
  if not storage.kawoosh_victims then return end
  for key, victim in pairs(storage.kawoosh_victims) do
    if victim.gate == gate and (not at or victim.at == at) then
      if victim.entity.valid then victim.entity.character_running_speed_modifier = victim.speed or 0 end
      storage.kawoosh_victims[key] = nil
    end
  end
end

-- The gate `id` has another building (scripts/buildings.lua), which now is the cause of every death.
---@param id integer
---@param gate LuaEntity
function Hazards.replaced(id, gate)
  for _, list in pairs({storage.kawoosh_bursts or {}, storage.kawoosh_victims or {}}) do
    for _, entry in pairs(list) do
      if entry.id == id then entry.gate = gate end
    end
  end
end

-- A new sender can reuse the receiver after 60 ticks, before the old strike at tick 64.
-- Bursts saved before link tracking still expire as soon as formation stops.
---@param burst GateBurst
---@return boolean
local function forming(burst)
  local gate = burst.gate
  local record = gate.valid and storage.gates[Buildings.key(gate)]
  return record and (not burst.link or record.link == burst.link) and record.veil_from ~= nil
    and not record.open and record.receiving ~= "steady" or false
end

-- Kills with the gate as the cause. Factorio raises no alert for what a force destroys itself, so the
-- losses of the gate's own force are credited to no force.
---@param entity LuaEntity
---@param gate LuaEntity
local function kill(entity, gate)
  local force = gate.force
  if entity.force == force then entity.die(nil, gate) else entity.die(force, gate) end
end

---@param entity LuaEntity
---@param gate LuaEntity
local function destroy(entity, gate)
  if entity.type == "character" then
    catch(entity, gate, game.tick)
    return
  end
  if vehicle(entity) then
    for _, rider in pairs(riders(entity)) do catch(rider, gate, game.tick) end
  end
  if entity.valid and entity.health then kill(entity, gate)
  elseif entity.valid and entity.type == "item-entity" then entity.destroy() end
end

-- Whatever is in the ring when the energy runs out dies with its riders.
Hazards.destroy = destroy

-- The search returns bodies that only touch the ring's zone. Like the open gate, go by their centres.
---@param burst GateBurst
local function burn(burst)
  local area = burst.ring.area
  ---@cast area number[][]
  for _, entity in pairs(burst.surface.find_entities_filtered(burst.ring)) do
    if entity.valid and entity.destructible and not (entity.type == "character" and entity.vehicle) then
      local p = entity.position
      if p.x > area[1][1] and p.x < area[2][1] and p.y > area[1][2] and p.y < area[2][2] then
        destroy(entity, burst.gate)
      end
    end
  end
end

---@param burst GateBurst
local function strike(burst)
  local gate = burst.gate
  -- Wrecks and remains from before, not those the burst makes. The body of a player has another type.
  for _, wreck in pairs(touched(burst, "corpse", WRECK_REACH)) do
    if wreck.valid then wreck.destroy() end
  end
  if burst.harmless then return end
  for _, entity in pairs(caught(burst)) do
    if entity.valid then destroy(entity, gate) end
  end
  -- die() leaves a ghost of each building it kills, and robots would rebuild it in the burst's
  -- path, so the column also clears every ghost in its zone (old ones and those just left).
  for _, ghost in ipairs(touched(burst, "entity-ghost")) do
    if ghost.valid then ghost.destroy() end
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
    local burst = bursts[i]
    if not (burst.surface.valid and forming(burst)) then
      if not burst.struck then Hazards.cancel(burst.gate, burst.at) end
      table.remove(bursts, i)
    else
      if now >= burst.at and not burst.struck then
        burst.struck = true
        strike(burst)
        if burst.harmless then table.remove(bursts, i) end
      end
      -- Bursts saved before the ring was deadly have no ring.
      if burst.ring then burn(burst) end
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
      if gate and gate.valid then kill(character, gate) else character.die() end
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
