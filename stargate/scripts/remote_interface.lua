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

---@param record StargateRecord
---@return StargateConnection?
local function connection(record)
  local link, other = record.link, Gate.partner(record)
  if not (link and other) then return nil end
  return {gate = other.entity, open = link.opened ~= nil,
    direction = link.duplex and "two-way" or link.from == record.unit_number and "sending" or "receiving"}
end

remote.add_interface("bte-stargate", {
  -- Raised when a function changes in a way that breaks callers.
  ---@return integer
  version = function() return 1 end,
  -- Every finished gate, or those of one force. The tables are copies: changing them changes no gate.
  ---@param force_index integer?
  ---@return StargateInfo[]
  get_gates = function(force_index)
    local list = {}
    for _, record in pairs(storage.gates or {}) do
      if record.entity.valid and (not force_index or record.entity.force_index == force_index) then
        local destination = Gate.selected(record)
        list[#list + 1] = {gate = record.entity, name = record.name, destination = destination and destination.entity,
          connection = connection(record)}
      end
    end
    return list
  end,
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
  -- The cost of sending a whole train.
  ---@param gate LuaEntity
  ---@param train LuaTrain
  ---@return number?
  train_travel_cost = function(gate, train)
    local from, to = ends(gate)
    return from and to and TravelCost.quote(from, to, train.carriages) or nil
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
