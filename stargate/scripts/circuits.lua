-- The gate owns the visible connectors. A separate hidden combinator publishes readbacks,
-- so neither condition can stop the assembling machine's hum through vanilla enable/disable.
-- Wires, publishing, and comparing are in scripts/circuit_signals.lua, shared with Warp Drive.
local Progression = require("scripts.progression")
local CircuitSignals = require("scripts.circuit_signals")
local TravelCost = require("scripts.travel_cost")
local Circuits = {}
-- The readings, in the order the window lists them. Raise GATE_LOOK (scripts/gate.lua) with a change here.
-- M is 0, and hidden from the window, while the travel energy cost is off.
Circuits.keys = {"E", "A", "D", "I", "L", "C", "M"}

-- The signal of `key` (G for the address, or an output key): the player's choice, or nil when they
-- cleared it. A gate that never chose one uses the virtual signal of the same letter.
-- Shared and read-only: callers must not change them.
local DEFAULTS = CircuitSignals.defaults({"G", "E", "A", "D", "I", "L", "C", "M"})

---@param record StargateRecord
---@param key string
---@return SignalID?
function Circuits.signal(record, key)
  local chosen = record.circuit_signals[key]
  if chosen == false then return nil end
  return chosen or DEFAULTS[key]
end

---@param record StargateRecord
---@param key string
---@param signal SignalID?
function Circuits.set_signal(record, key, signal)
  record.circuit_signals[key] = signal or false
  if key ~= "G" and record.publisher then record.publisher.slots = nil end
end

-- Whether the gate takes its destination from the network, and whether it publishes its readings.
-- Early address-capable saves (nil) used both. Gate.rebuild opts pre-address saves out.
---@param record StargateRecord
---@return boolean
function Circuits.addressed(record) return record.address_on ~= false end
---@param record StargateRecord
---@return boolean
function Circuits.reads(record) return record.read_on ~= false end

-- Switches a wire color on or off for the gate's inputs or its readings.
---@param record StargateRecord
---@param side "input"|"output"
---@param color "red"|"green"
---@param on boolean
function Circuits.set_network(record, side, color, on)
  local key = side .. "_networks"
  record[key] = CircuitSignals.select(record[key], color, on)
  if side == "output" and record.publisher then
    CircuitSignals.set_outputs(record.publisher, record.entity, record.output_networks)
  end
end

-- Wires the readings to a new building of the gate. The player's wires come over with the building, as
-- the game carries them over when it replaces one.
---@param record StargateRecord
function Circuits.reconnect(record)
  if record.publisher then CircuitSignals.set_outputs(record.publisher, record.entity, record.output_networks) end
end

---@param record StargateRecord
function Circuits.remove(record)
  local publisher = record.publisher
  if publisher and publisher.entity.valid then publisher.entity.destroy() end
  record.publisher = nil
end

-- Whether the gate's `key` condition ("activate" or "deactivate") is switched on. Gates saved before
-- the switch existed (nil) keep using any condition that has a signal.
---@param record StargateRecord
---@param key string
---@return boolean
function Circuits.uses(record, key)
  local on = record[key .. "_on"]
  if on == nil then return record[key] ~= nil and record[key].first_signal ~= nil end
  return on
end

-- Old station records mixed numeric rail entities and named circuit selections, including
-- false for a cleared picker. Split them before pruning or rebuilding any rails.
---@param record StargateRecord
function Circuits.split_signals(record)
  ---@cast record LegacyGateRecord
  local choices = record.circuit_signals or {}
  for key, value in pairs(record.signals or {}) do
    if type(key) == "number" then
      record.rail_signals = record.rail_signals or {}
      ---@cast value LuaEntity
      record.rail_signals[key] = value
    elseif DEFAULTS[key] then
      choices[key] = value
    end
  end
  for key, on in pairs(record.outputs or {}) do
    if on == false and choices[key] == nil then choices[key] = false end
  end
  record.circuit_signals, record.signals, record.outputs = choices, nil, nil
  if record.output and record.output.valid then
    record.publisher = {entity = record.output, section = record.section, counts = record.sent_counts or {}, values = {}}
  end
  record.output, record.section, record.sent_signals, record.sent_counts = nil, nil, nil, nil
end

---@param record StargateRecord
function Circuits.init(record)
  if not record.circuit_signals then Circuits.split_signals(record) end
  record.address, record.stop, record.start, record.wired = nil, nil, nil, nil
  for key, signal in pairs(record.circuit_signals) do
    if signal and not CircuitSignals.valid(signal) then record.circuit_signals[key] = false end
  end
  if record.publisher then record.publisher.slots = nil end
  local behavior = record.entity.get_control_behavior()
  ---@cast behavior LuaAssemblingMachineControlBehavior?
  if behavior and behavior.circuit_enable_disable then
    local old = behavior.circuit_condition
    local special = {["signal-anything"] = true, ["signal-everything"] = true, ["signal-each"] = true}
    if old and old.first_signal and not (old.first_signal.type == "virtual" and special[old.first_signal.name]) then
      record.activate = old
      local inverse = {['>'] = '≤', ['<'] = '≥', ['='] = '≠', ['≥'] = '<', ['≤'] = '>', ['≠'] = '='}
      record.deactivate = {first_signal = old.first_signal, comparator = inverse[old.comparator],
        second_signal = old.second_signal, constant = old.constant}
      record.activate_on, record.deactivate_on = true, true
      Progression.grant_legacy(record.entity.force, "circuit-control")
    end
    behavior.circuit_enable_disable = false
  end
  for _, key in ipairs({"activate", "deactivate"}) do
    for _, side in ipairs({"first_signal", "second_signal"}) do
      local signal = record[key] and record[key][side]
      if signal and not CircuitSignals.valid(signal) then
        record[key][side] = nil
        record[key .. "_on"] = false
      end
    end
  end
end

---@param record StargateRecord
---@param energy number
---@param values table<string,number>?
---@return table<string,number>
function Circuits.values(record, energy, values)
  local link = record.link
  local start = link and link.opened
  values = values or {}
  values.E = math.floor(energy / 1e6)
  -- Starts at 1, so A>0 also means that the connection is open.
  values.A = start and math.max(1, math.ceil((game.tick - start) / 60)) or 0
  -- Kept from activation to closing, whatever G asks for meanwhile. A one-way receiver has no destination.
  local other = link and record.enabled and storage.gates[link.from == record.unit_number and link.to or link.from]
  values.D = other and other.id or 0
  values.I = record.inbound or 0
  values.C = record.cool_until and math.max(0, math.ceil((record.cool_until - game.tick) / 60)) or 0
  values.L = start and math.floor((game.tick - (record.crossed or start)) / 60) or 0
  -- Also for the selected destination before activation, so circuits can compare the cost first.
  local to = other or record.partner and storage.gates[record.partner]
  -- Rounded up, so that a cost worked out from it is never too low.
  values.M = to and to.entity.valid and math.min(2147483647, math.ceil(TravelCost.per_tonne(record, to) / 1e6)) or 0
  return values
end

---@param record StargateRecord
---@return CircuitPublisher
local function create_publisher(record)
  Circuits.remove(record)
  local output = record.surface.create_entity({name = "bte-stargate-circuit-output", position = record.center,
    force = record.entity.force, create_build_effect_smoke = false})
  ---@cast output LuaEntity
  output.destructible = false
  record.publisher = CircuitSignals.create_publisher(record.entity, output, record.output_networks)
  return record.publisher
end

---@param record StargateRecord
---@param energy number
function Circuits.write(record, energy)
  local p = record.publisher
  if not (p and p.entity.valid and p.section and p.section.valid) then p = create_publisher(record) end
  if not p.slots then CircuitSignals.configure(p, Circuits.keys, record, Circuits.signal) end
  CircuitSignals.publish(p, Circuits.values(record, energy, p.values))
end

---@param record StargateRecord
---@param condition CircuitCondition?
---@param red boolean
---@param green boolean
---@return boolean
local function matches(record, condition, red, green)
  return CircuitSignals.holds(condition, function(signal)
    return CircuitSignals.read(record.entity, signal, red, green)
  end)
end

---@param record StargateRecord
---@return boolean?
function Circuits.wired(record)
  local red, green = CircuitSignals.wires(record.entity, record.publisher)
  return red or green
end

-- Cache research only within one poll. Gates with all switches off need no connector lookups.
---@param record StargateRecord
---@param research table<integer,boolean>
---@param now integer
---@return boolean?
function Circuits.read(record, research, now)
  local reads = Circuits.reads(record)
  if not reads and record.publisher then Circuits.remove(record) end
  local passive = record.address_on == false and record.activate_on == false and record.deactivate_on == false
  if passive then
    -- Clear once when the last input is switched off. Repeated nil writes dominated idle polls.
    if record.address ~= nil or record.stop ~= nil or record.start ~= nil then
      record.address, record.stop, record.start = nil, nil, nil
    end
    if not reads then return end
    -- With no link, only arrivals, cooldown, whole MJ, and the travel cost can produce a reading. Removing
    -- the private combinator clears its last output and leaves the player's wires intact.
    if not record.link and (record.inbound or 0) == 0 and (record.cool_until or 0) <= now
        and (record.bank and record.bank.charge or 0) < 1e6 and not (record.partner and TravelCost.enabled()) then
      if record.publisher then Circuits.remove(record) end
      return
    end
  end
  local red, green = CircuitSignals.wires(record.entity, record.publisher)
  local enabled = false
  if red or green then
    local index = record.entity.force_index
    enabled = research[index]
    if enabled == nil then
      enabled = Progression.has(record.entity.force, "circuit-control")
      research[index] = enabled
    end
  end
  if not enabled then
    if record.publisher then Circuits.remove(record) end
    record.address, record.stop, record.start = nil, nil, nil
    return
  end
  if passive then return true end
  red, green = CircuitSignals.inputs(record.entity, record.publisher, record.input_networks)
  if not (red or green) then
    record.address, record.stop, record.start = nil, nil, nil
    return reads
  end
  -- A missing signal reads 0, which is no gate's ID.
  local address = Circuits.addressed(record) and Circuits.signal(record, "G")
  record.address = address and CircuitSignals.read(record.entity, address, red, green) or nil
  record.stop = Circuits.uses(record, "deactivate") and matches(record, record.deactivate, red, green)
  record.start = not record.stop and Circuits.uses(record, "activate") and matches(record, record.activate, red, green)
  return reads
end

-- What the selected input colors bring to the gate on `signal`, added up, or nil while they have no wire.
---@param record StargateRecord
---@param signal SignalID?
---@return number?
function Circuits.input(record, signal)
  if not (signal and record.entity.valid) then return nil end
  local red, green = CircuitSignals.inputs(record.entity, record.publisher, record.input_networks)
  if not (red or green) then return nil end
  return CircuitSignals.read(record.entity, signal, red, green)
end

return Circuits
