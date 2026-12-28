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
  -- The cost of one tonne to the gate's destination, as signal M.
  ---@param gate LuaEntity
  ---@return number?
  travel_cost_per_tonne = function(gate)
    local from, to = ends(gate)
    return from and to and TravelCost.per_tonne(from, to) or nil
  end,
  -- The cost of sending one character, vehicle, or carriage with its cargo.
  ---@param gate LuaEntity
  ---@param traveler LuaEntity
  ---@return number?
  travel_cost = function(gate, traveler)
    local from, to = ends(gate)
    return from and to and TravelCost.quote(from, to, {traveler}) or nil
  end,
  -- The cost of sending a whole train, at most what a full gate can spend.
  ---@param gate LuaEntity
  ---@param train LuaTrain
  ---@return number?
  train_travel_cost = function(gate, train)
    local from, to = ends(gate)
    return from and to and math.min(TravelCost.quote(from, to, train.carriages), Gate.travel_limit()) or nil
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
