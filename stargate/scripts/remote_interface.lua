-- The public interface for other mods, `remote.call("bte-stargate", ...)`: docs/mod-interface.md.
-- Costs are in joules. Functions given an entity that is not a finished Stargate, or a gate without
-- a destination, return nil.
local Gate = require("scripts.gate")
local TravelCost = require("scripts.travel_cost")
local Buildings = require("scripts.buildings")

---@param gate LuaEntity
---@return StargateRecord?,StargateRecord?
local function ends(gate)
  local record = gate and gate.valid and Buildings.is_gate[gate.name] and Gate.get(gate.unit_number)
  if not record then return nil end
  return record, Gate.partner(record)
end

---@param record StargateRecord
---@return StargateConnection?
local function connection(record)
  local link, other = record.link, Gate.partner(record)
  if not (link and other) then return nil end
  return {gate = other.entity, gate_id = other.id, open = link.opened ~= nil, closes_at = link.opened and link.limit and link.opened + link.limit,
    direction = link.duplex and "two-way" or link.from == record.unit_number and "sending" or "receiving"}
end

---@param record StargateRecord
---@return StargateInfo
local function describe(record)
  local destination = Gate.selected(record)
  return {gate = record.entity, gate_id = record.id, name = record.name, destination = destination and destination.entity,
    connection = connection(record)}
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
      if Gate.get(record.unit_number) and (not force_index or record.entity.force_index == force_index) then
        list[#list + 1] = describe(record)
      end
    end
    return list
  end,
  -- The same for one gate.
  ---@param gate LuaEntity
  ---@return StargateInfo?
  get_gate = function(gate)
    local record = ends(gate)
    return record and describe(record) or nil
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
