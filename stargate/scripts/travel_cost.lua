-- Travel energy cost: what a traveler or train costs the gate that sends it, in joules.
--
--   cost = weight x energy per tonne x distance factor
--
-- A map setting switches it on. The weights and the rate are in the bte-stargate-travel-cost mod-data
-- (prototypes/travel_cost.lua). Only wagons count their cargo. This module only computes costs:
-- Gate.spend takes them, scripts/transfer.lua and scripts/railway.lua decide when.
-- Rules: docs/travel-cost.md. Interface for other mods: docs/mod-interface.md.
local TravelCost = {}

local GRAMS_PER_KG = 1000
local KG_PER_TONNE = 1000
-- How long a gate keeps its distance factor, so circuit readings and waiting trains do not call another
-- mod's distance source on every poll.
local FACTOR_TICKS = 60

---@class TravelCostData
---@field energy_per_tonne number Joules.
---@field reference_distance number Kilometers.
---@field character number Kilograms, as are the other weights.
---@field car number
---@field spidertron number
---@field locomotive number
---@field wagon number
---@field creature number
---@field small_creature number
---@field small_creature_health number The most health a small creature has.
---@field names table<string,number> Single entities that differ from their kind.
---@field fluid number

-- A remote function of another mod that supplies distances.
---@class TravelDistanceSource
---@field interface string
---@field method string

---@class TravelCostFactor
---@field to integer
---@field tick integer
---@field factor number

-- Prototypes cannot change while a save runs. Reading `data` converts the whole table every time.
local cost_data
---@return TravelCostData
local function data()
  cost_data = cost_data or prototypes.mod_data["bte-stargate-travel-cost"].data
  return cost_data
end

---@return boolean
function TravelCost.enabled()
  return settings.global["bte-stargate-travel-cost"].value == true
end

-- What `entity` counts as, in kilograms.
---@param entity LuaEntity
---@return number
local function weight(entity)
  local spec, kind = data(), entity.type
  -- The hidden locomotive that pulls or pushes a train while it crosses (scripts/railway.lua).
  if entity.name == "bte-stargate-tug" then return 0 end
  local own = spec.names[entity.name]
  if kind == "character" then return own or spec.character end
  if kind == "car" then return own or spec.car end
  if kind == "spider-vehicle" then return own or spec.spidertron end
  if kind == "unit" or kind == "spider-unit" then
    return own or entity.max_health <= spec.small_creature_health and spec.small_creature or spec.creature
  end
  -- A locomotive's inventory holds only its fuel.
  if kind == "locomotive" then return own or spec.locomotive end
  local grams = 0
  for index = 1, entity.get_max_inventory_index() do
    local inventory = entity.get_inventory(index --[[@as defines.inventory]])
    if inventory then grams = grams + inventory.weight end
  end
  return (own or spec.wagon) + grams / GRAMS_PER_KG + entity.get_fluid_count() * spec.fluid
end

-- The shortest route between two space locations along the space connections, in kilometers, or nil
-- without one. Prototype data only, so the results are kept for as long as the script is loaded.
local neighbors
local routes = {}
---@param from string
---@param to string
---@return number?
local function route_length(from, to)
  local key = from .. "\n" .. to
  local known = routes[key]
  if known ~= nil then return known or nil end
  if not neighbors then
    neighbors = {}
    for _, connection in pairs(prototypes.space_connection) do
      -- Hidden ones are other mods' variants of a route, such as those Kopernik flies as planets move.
      if not connection.hidden then
        local a, b = connection.from.name, connection.to.name
        neighbors[a], neighbors[b] = neighbors[a] or {}, neighbors[b] or {}
        neighbors[a][b] = math.min(neighbors[a][b] or math.huge, connection.length)
        neighbors[b][a] = math.min(neighbors[b][a] or math.huge, connection.length)
      end
    end
  end
  local open, done = {[from] = 0}, {}
  local result
  while true do
    local nearest, length
    for name, distance in pairs(open) do
      if not length or distance < length then nearest, length = name, distance end
    end
    if not nearest then break end
    if nearest == to then
      result = length
      break
    end
    open[nearest], done[nearest] = nil, true
    for name, step in pairs(neighbors[nearest] or {}) do
      if not done[name] and length + step < (open[name] or math.huge) then open[name] = length + step end
    end
  end
  routes[key] = result or false
  return result
end

---@param source TravelDistanceSource
---@return boolean
local function registered(source)
  local interface = remote.interfaces[source.interface]
  return interface ~= nil and interface[source.method] == true
end

-- True while the distance source runs, so one that asks for a cost gets it with the gate's own distance
-- instead of calling itself for ever. Never true between events.
local asking = false

-- The distance from the other mod, or nil unless it is a finite number of at least 0.
---@param from StargateRecord
---@param to StargateRecord
---@param own number?
---@return number?
local function supplied_distance(from, to, own)
  local source = storage.travel_distance_source
  if not source or asking or not registered(source) then return nil end
  asking = true
  local answer = remote.call(source.interface, source.method,
    {gate = from.entity, destination = to.entity, distance = own})
  asking = false
  if type(answer) == "number" and answer >= 0 and answer < math.huge then return answer end
end

-- What multiplies the rate between two gates: 1 on one surface, and without a known route. The gate's own
-- distance never lowers it below 1. One from another mod may, so planets that come closer cost less.
---@param from StargateRecord
---@param to StargateRecord
---@return number
local function factor(from, to)
  local a, b = from.entity.surface, to.entity.surface
  if a == b then return 1 end
  local kept = from.travel_factor
  if not asking and kept and kept.to == to.unit_number and game.tick - kept.tick < FACTOR_TICKS then return kept.factor end
  local own = a.planet and b.planet and route_length(a.planet.name, b.planet.name) or nil
  local supplied, reference = supplied_distance(from, to, own), data().reference_distance
  local result = supplied and supplied / reference or math.max(1, (own or 0) / reference)
  if not asking then from.travel_factor = {to = to.unit_number, tick = game.tick, factor = result} end
  return result
end

-- Joules for one tonne from one gate to the other, or 0 while the map setting is off.
---@param from StargateRecord
---@param to StargateRecord
---@return number
function TravelCost.per_tonne(from, to)
  return TravelCost.enabled() and data().energy_per_tonne * factor(from, to) or 0
end

-- The rate at this moment: asks for the distance again, even if the gate still keeps its factor.
---@param from StargateRecord
---@param to StargateRecord
---@return number
function TravelCost.current_rate(from, to)
  from.travel_factor = nil
  return TravelCost.per_tonne(from, to)
end

-- Joules for several travelers or carriages at a rate worked out before, or 0 while the map setting is off.
---@param rate number
---@param entities LuaEntity[]
---@return number
function TravelCost.at_rate(rate, entities)
  if rate <= 0 or not TravelCost.enabled() then return 0 end
  local kilograms = 0
  for _, entity in pairs(entities) do kilograms = kilograms + weight(entity) end
  return rate * kilograms / KG_PER_TONNE
end

-- Joules for several travelers or carriages.
---@param from StargateRecord
---@param to StargateRecord
---@param entities LuaEntity[]
---@return number
function TravelCost.quote(from, to, entities)
  return TravelCost.at_rate(TravelCost.per_tonne(from, to), entities)
end

-- Forgets every gate's distance factor.
local function reset()
  for _, record in pairs(storage.gates or {}) do record.travel_factor = nil end
end

-- One mod supplies the distances. A later one replaces it.
---@param interface string
---@param method string
function TravelCost.set_distance_source(interface, method)
  storage.travel_distance_source = {interface = interface, method = method}
  reset()
end

---@param interface string
---@param method string
function TravelCost.remove_distance_source(interface, method)
  local source = storage.travel_distance_source
  if source and source.interface == interface and source.method == method then
    storage.travel_distance_source = nil
    reset()
  end
end

-- Drops the function of a mod that is gone, and factors computed with older prototypes.
function TravelCost.rebuild()
  local source = storage.travel_distance_source
  if source and not registered(source) then storage.travel_distance_source = nil end
  reset()
end

return TravelCost
