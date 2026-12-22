-- Travel energy cost: what a traveler or carriage costs the gate that sends it, in joules.
--
--   cost = weight x rate x distance factor x other mods' modifiers
--
-- The rate is a map setting in MJ per tonne; 0 switches the whole feature off. Weights come from the
-- game's item and vehicle prototypes, with the exceptions in the bte-stargate-travel-cost mod-data
-- (prototypes/travel_cost.lua), which other mods can change in the data stage. Modifiers are remote
-- functions registered at runtime (scripts/remote_interface.lua). This module only computes costs:
-- scripts/gate.lua spends them, and scripts/transfer.lua and scripts/railway.lua decide when.
-- Rules and the interface for other mods: docs/travel-cost.md.
local TravelCost = {}

local RATE = "bte-stargate-travel-cost"
local WAIT = "bte-stargate-travel-cost-wait"
local DISTANCE = "bte-stargate-travel-cost-distance"
-- The game's item weight unit is a gram: a rocket lifts 1,000,000 of them, one tonne.
local GRAMS_PER_KG = 1000
-- MJ per tonne to joules per kilogram.
local JOULES_PER_KG = 1e6 / 1000
-- How long a gate keeps its factor before asking again, so circuit readings and waiting trains do
-- not call other mods on every poll.
local FACTOR_TICKS = 60

---@class TravelCostData
---@field entity_weights table<string,number> Kilograms by prototype name.
---@field type_weights table<string,number> Kilograms by prototype type.
---@field default_weight number Kilograms of anything without a weight of its own.
---@field item_weights table<string,number> Kilograms by item name, replacing the item's own weight.
---@field fluid_weight number Kilograms per unit of fluid.
---@field reference_distance number The route length, in kilometers, that costs the plain rate.

-- A remote function another mod registered: a cost modifier or the distance source.
---@class TravelCostModifier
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

-- The map setting, in MJ per tonne.
---@return number
local function setting_rate()
  local rate = settings.global[RATE].value
  ---@cast rate number
  return rate
end

---@return boolean
function TravelCost.enabled()
  return setting_rate() > 0
end

-- Whether travelers and trains wait for enough energy instead of risking the connection.
---@return boolean
function TravelCost.waits()
  return settings.global[WAIT].value == true
end

---@param prototype LuaEntityPrototype
---@return number
local function empty_weight(prototype)
  local spec = data()
  return spec.entity_weights[prototype.name] or spec.type_weights[prototype.type]
    or prototype.weight or spec.default_weight
end

-- What `entity` weighs with everything in it, in kilograms. The crew of a vehicle or train is free.
---@param entity LuaEntity
---@return number
function TravelCost.weight(entity)
  local spec = data()
  local exceptions = next(spec.item_weights) ~= nil and spec.item_weights
  local grams = 0
  for index = 1, entity.get_max_inventory_index() do
    local inventory = entity.get_inventory(index --[[@as defines.inventory]])
    if inventory and not inventory.is_empty() then
      grams = grams + inventory.weight
      if exceptions then
        for _, item in pairs(inventory.get_contents()) do
          local kilograms = exceptions[item.name]
          if kilograms then
            grams = grams + (kilograms * GRAMS_PER_KG - prototypes.item[item.name].weight) * item.count
          end
        end
      end
    end
  end
  return math.max(0, empty_weight(entity.prototype) + grams / GRAMS_PER_KG + entity.get_fluid_count() * spec.fluid_weight)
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

-- True while another mod's function runs, so one that asks for a quote gets it without modifiers and
-- the distance source instead of calling itself for ever. Never true between events.
local asking = false

---@param call TravelCostModifier
---@return boolean
local function registered(call)
  local interface = remote.interfaces[call.interface]
  return interface ~= nil and interface[call.method] == true
end

-- What another mod's function answers for a crossing, or nil unless it is a finite number of at
-- least 0, or the mod is gone.
---@param call TravelCostModifier
---@param from StargateRecord
---@param to StargateRecord
---@param distance number?
---@return number?
local function ask(call, from, to, distance)
  if not registered(call) then return nil end
  asking = true
  local answer = remote.call(call.interface, call.method,
    {gate = from.entity, destination = to.entity, distance = distance})
  asking = false
  if type(answer) == "number" and answer >= 0 and answer < math.huge then return answer end
end

-- The distance between two gates in kilometers: 0 on one surface, nil when a surface is not a planet
-- or no route joins them. Also whether another mod's distance source supplied it.
---@param from StargateRecord
---@param to StargateRecord
---@return number?,boolean
local function distance_between(from, to)
  local a, b = from.entity.surface, to.entity.surface
  if a == b then return 0, false end
  local own = a.planet and b.planet and route_length(a.planet.name, b.planet.name) or nil
  local source = storage.travel_distance_source
  local supplied = source and not asking and ask(source, from, to, own) or nil
  return supplied or own, supplied ~= nil
end

-- What multiplies the rate between two gates. The gate's own distance never lowers the plain rate. One
-- from another mod may, so planets that come closer make crossings cheaper.
---@param from StargateRecord
---@param to StargateRecord
---@return number
function TravelCost.factor(from, to)
  local kept = from.travel_factor
  if kept and kept.to == to.unit_number and game.tick - kept.tick < FACTOR_TICKS then return kept.factor end
  local distance, supplied = distance_between(from, to)
  local factor = 1
  if distance and settings.global[DISTANCE].value then
    factor = distance / data().reference_distance
    if not supplied then factor = math.max(1, factor) end
  end
  if asking then return factor end
  for _, modifier in ipairs(storage.travel_cost_modifiers or {}) do
    factor = factor * (ask(modifier, from, to, distance) or 1)
  end
  from.travel_factor = {to = to.unit_number, tick = game.tick, factor = factor}
  return factor
end

-- Joules for one kilogram from one gate to the other.
---@param from StargateRecord
---@param to StargateRecord
---@return number
local function per_kilogram(from, to)
  local rate = setting_rate()
  return rate > 0 and rate * JOULES_PER_KG * TravelCost.factor(from, to) or 0
end

-- Joules for one traveler or carriage.
---@param from StargateRecord
---@param to StargateRecord
---@param entity LuaEntity
---@return number
function TravelCost.quote(from, to, entity)
  local rate = per_kilogram(from, to)
  return rate > 0 and rate * TravelCost.weight(entity) or 0
end

-- Joules for several carriages.
---@param from StargateRecord
---@param to StargateRecord
---@param cars LuaEntity[]
---@return number
function TravelCost.quote_all(from, to, cars)
  local rate = per_kilogram(from, to)
  if rate <= 0 then return 0 end
  local weight = 0
  for _, car in pairs(cars) do weight = weight + TravelCost.weight(car) end
  return rate * weight
end

---@class TravelRates
---@field person number
---@field wagon number
---@field tonne number

-- Joules for a character carrying nothing, an empty cargo wagon, and a tonne of cargo.
---@param from StargateRecord
---@param to StargateRecord
---@return TravelRates
function TravelCost.rates(from, to)
  local rate = per_kilogram(from, to)
  return {
    person = rate * empty_weight(prototypes.entity["character"]),
    wagon = rate * empty_weight(prototypes.entity["cargo-wagon"]),
    tonne = rate * 1000
  }
end

-- Forgets every gate's factor, after a change of settings or modifiers.
function TravelCost.reset()
  for _, record in pairs(storage.gates or {}) do record.travel_factor = nil end
end

---@param interface string
---@param method string
function TravelCost.remove_modifier(interface, method)
  local modifiers = storage.travel_cost_modifiers or {}
  for i = #modifiers, 1, -1 do
    if modifiers[i].interface == interface and modifiers[i].method == method then table.remove(modifiers, i) end
  end
  TravelCost.reset()
end

-- Adding a modifier again keeps one copy.
---@param interface string
---@param method string
function TravelCost.add_modifier(interface, method)
  TravelCost.remove_modifier(interface, method)
  storage.travel_cost_modifiers = storage.travel_cost_modifiers or {}
  table.insert(storage.travel_cost_modifiers, {interface = interface, method = method})
end

-- One mod supplies the distances. A later one replaces it.
---@param interface string
---@param method string
function TravelCost.set_distance_source(interface, method)
  storage.travel_distance_source = {interface = interface, method = method}
  TravelCost.reset()
end

---@param interface string
---@param method string
function TravelCost.remove_distance_source(interface, method)
  local source = storage.travel_distance_source
  if source and source.interface == interface and source.method == method then
    storage.travel_distance_source = nil
    TravelCost.reset()
  end
end

-- Drops the functions of mods that are gone, and factors computed with older prototypes.
function TravelCost.rebuild()
  local source, kept = storage.travel_distance_source, {}
  if source and not registered(source) then storage.travel_distance_source = nil end
  for _, modifier in ipairs(storage.travel_cost_modifiers or {}) do
    if registered(modifier) then
      kept[#kept + 1] = modifier
    end
  end
  storage.travel_cost_modifiers = kept
  TravelCost.reset()
end

return TravelCost
