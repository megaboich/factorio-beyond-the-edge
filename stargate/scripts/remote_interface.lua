-- The public interface for other mods, `remote.call("bte-stargate", ...)`: docs/travel-cost.md.
-- Costs are in joules. Functions given an entity that is not a finished Stargate, or a gate without
-- a destination, return nil.
local Gate = require("scripts.gate")
local TravelCost = require("scripts.travel_cost")

---@param gate LuaEntity
---@return StargateRecord?,StargateRecord?
local function ends(gate)
  local record = gate and gate.valid and gate.name == "bte-stargate" and Gate.get(gate.unit_number)
  if not record then return nil end
  return record, Gate.partner(record)
end

remote.add_interface("bte-stargate", {
  -- Raised when a function changes in a way that breaks callers.
  ---@return integer
  version = function() return 1 end,
  -- The cost of sending one character, vehicle, creature, or carriage with its cargo.
  ---@param gate LuaEntity
  ---@param traveler LuaEntity
  ---@return number?
  travel_cost = function(gate, traveler)
    local from, to = ends(gate)
    return from and to and TravelCost.quote(from, to, traveler) or nil
  end,
  -- The cost of sending a whole train.
  ---@param gate LuaEntity
  ---@param train LuaTrain
  ---@return number?
  train_travel_cost = function(gate, train)
    local from, to = ends(gate)
    return from and to and TravelCost.quote_all(from, to, train.carriages) or nil
  end,
  -- The cost of a character carrying nothing, an empty cargo wagon, and a tonne of cargo.
  ---@param gate LuaEntity
  ---@return TravelRates?
  travel_rates = function(gate)
    local from, to = ends(gate)
    return from and to and TravelCost.rates(from, to) or nil
  end,
  -- Registers a remote function that multiplies the cost. It is saved with the game.
  ---@param interface string
  ---@param method string
  add_travel_cost_modifier = function(interface, method)
    TravelCost.add_modifier(interface, method)
  end,
  ---@param interface string
  ---@param method string
  remove_travel_cost_modifier = function(interface, method)
    TravelCost.remove_modifier(interface, method)
  end,
  -- Registers the remote function that supplies the distance between two surfaces, in kilometers. It
  -- is saved with the game.
  ---@param interface string
  ---@param method string
  set_travel_distance_source = function(interface, method)
    TravelCost.set_distance_source(interface, method)
  end,
  ---@param interface string
  ---@param method string
  remove_travel_distance_source = function(interface, method)
    TravelCost.remove_distance_source(interface, method)
  end
})
