-- The gate owns the visible connectors. A separate hidden combinator publishes readbacks,
-- so neither condition can stop the assembling machine's hum through vanilla enable/disable.
local Progression = require("scripts.progression")
local TravelCost = require("scripts.travel_cost")
local Circuits = {}
local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
-- D is appended so existing saves keep their published slot order.
Circuits.keys = {"E", "A", "T", "R", "I", "L", "D", "P", "W", "M"}
-- The travel energy cost of a person, an empty wagon, and a tonne of cargo. All 0 while the map
-- setting is off, and hidden from the window.
Circuits.cost_keys = {"P", "W", "M"}

-- The signal of `key` (G for the address, or an output key): the player's choice, or nil when they
-- cleared it. A gate that never chose one uses the virtual signal of the same letter.
-- Shared and read-only: callers must not change them.
local DEFAULTS = {}
for _, key in ipairs({"G", "E", "A", "T", "R", "I", "L", "D", "P", "W", "M"}) do
  DEFAULTS[key] = {type = "virtual", name = "signal-" .. key}
end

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

-- SignalID is serialized as plain data. get_signal throws if an item or quality vanished.
local SIGNAL_TYPES = {item = "item", fluid = "fluid", virtual = "virtual_signal", entity = "entity",
  recipe = "recipe", ["space-location"] = "space_location", ["asteroid-chunk"] = "asteroid_chunk", quality = "quality"}
---@param signal SignalID
---@return boolean|LuaQualityPrototype|nil
local function valid_signal(signal)
  local category = SIGNAL_TYPES[signal.type or "item"]
  return category and signal.name and prototypes[category][signal.name]
    and (not signal.quality or prototypes.quality[signal.quality])
end

---@param record StargateRecord
function Circuits.init(record)
  if not record.circuit_signals then Circuits.split_signals(record) end
  record.address, record.stop, record.start, record.wired = nil, nil, nil, nil
  for key, signal in pairs(record.circuit_signals) do
    if signal and not valid_signal(signal) then record.circuit_signals[key] = false end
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
      record.deactivate = {first_signal = old.first_signal, comparator = inverse[old.comparator], constant = old.constant}
      record.activate_on, record.deactivate_on = true, true
      Progression.grant_legacy(record.entity.force, "circuit-control")
    end
    behavior.circuit_enable_disable = false
  end
  for _, key in ipairs({"activate", "deactivate"}) do
    local signal = record[key] and record[key].first_signal
    if signal and not valid_signal(signal) then
      record[key].first_signal = nil
      record[key .. "_on"] = false
    end
  end
end

-- Whole megajoules, rounded up and kept within what a signal can carry.
---@param joules number
---@return integer
local function signal_megajoules(joules)
  return math.min(2147483647, math.ceil(joules / 1e6))
end

---@param record StargateRecord
---@param energy number
---@param values table<string,number>?
---@return table<string,number>
function Circuits.values(record, energy, values)
  local link = record.link
  local start = link and link.opened
  local elapsed = start and math.floor((game.tick - start) / 60) or 0
  local partner = record.partner and storage.gates[record.partner]
  local destination = partner and partner.entity.valid and partner.id or 0
  values = values or {}
  values.D, values.E, values.A, values.T = destination, math.floor(energy / 1e6), start and 1 or 0, elapsed
  ---@cast link -nil
  values.R = start and (link.limit and math.max(0, link.limit / 60 - elapsed) or -1) or 0
  values.I = record.inbound or 0
  values.L = start and math.floor((game.tick - (record.crossed or start)) / 60) or 0
  values.P, values.W, values.M = 0, 0, 0
  if TravelCost.enabled() then
    -- A connection another gate opened leads to that gate, whatever this one has selected.
    local to = link and storage.gates[link.from == record.unit_number and link.to or link.from] or partner
    if to and to.entity.valid then
      -- Rounded up, so a train that seems affordable is.
      local rates = TravelCost.rates(record, to)
      values.P, values.W, values.M = signal_megajoules(rates.person), signal_megajoules(rates.wagon), signal_megajoules(rates.tonne)
    end
  end
  return values
end

---@param signal SignalID
---@return string
local function signal_key(signal)
  return (signal.type or "item") .. "/" .. signal.name .. "/" .. (signal.quality or "normal")
end

---@class StargatePublisher
---@field entity LuaEntity
---@field section LuaLogisticSection
---@field counts table<string, integer> Last value sent per signal, for two-wire feedback.
---@field values table<string, number> Reused reading buffer.
---@field slots {id:string,value:SignalFilter.struct,[integer]:string}[]? One physical slot per distinct signal, rebuilt on picker changes.

---@param record StargateRecord
---@return StargatePublisher
local function create_publisher(record)
  Circuits.remove(record)
  local output = record.surface.create_entity({name = "bte-stargate-circuit-output", position = record.center,
    force = record.entity.force, create_build_effect_smoke = false})
  ---@cast output LuaEntity
  output.destructible = false
  for _, id in pairs({RED, GREEN}) do
    record.entity.get_wire_connector(id, true).connect_to(output.get_wire_connector(id, true), false, defines.wire_origin.script)
  end
  local behavior = output.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  local section = behavior.get_section(1) or behavior.add_section()
  ---@cast section LuaLogisticSection
  record.publisher = {entity = output, section = section, counts = {}, values = {}}
  return record.publisher
end

---@param record StargateRecord
---@param publisher StargatePublisher
local function configure(record, publisher)
  local slots, by_id = {}, {}
  for _, key in ipairs(Circuits.keys) do
    local signal = Circuits.signal(record, key)
    if signal then
      local id = signal_key(signal)
      local slot = by_id[id]
      if not slot then
        slot = {id = id, value = {type = signal.type or "item", name = signal.name, quality = signal.quality or "normal"}}
        slots[#slots + 1], by_id[id] = slot, slot
      end
      slot[#slot + 1] = key
    end
  end
  local section = publisher.section
  for i = section.filters_count, 1, -1 do section.clear_slot(i) end
  publisher.slots, publisher.counts = slots, {}
end

---@param record StargateRecord
---@param energy number
function Circuits.write(record, energy)
  local p = record.publisher
  if not (p and p.entity.valid and p.section and p.section.valid) then p = create_publisher(record) end
  if not p.slots then configure(record, p) end
  local values = Circuits.values(record, energy, p.values)
  -- A section can hold a signal only once. Sum aliases before comparing or writing it.
  for i = 1, #p.slots do
    local slot = p.slots[i]
    local n = values[slot[1]]
    for j = 2, #slot do n = n + values[slot[j]] end
    if n ~= (p.counts[slot.id] or 0) then
      if n == 0 then p.section.clear_slot(i) else p.section.set_slot(i, {value = slot.value, min = n}) end
      p.counts[slot.id] = n
    end
  end
end

---@param entity LuaEntity
---@param id defines.wire_connector_id
---@param internal integer
---@return boolean?
local function external(entity, id, internal)
  local connector = entity.get_wire_connector(id, false)
  return connector and connector.real_connection_count > internal
end

-- Factorio expects a connector number for every argument, even an explicit nil. The gate's own
-- readings reach it on both colours, so with both wired one copy is taken off the sum.
---@param record StargateRecord
---@param signal SignalID
---@param first defines.wire_connector_id
---@param second defines.wire_connector_id?
---@return integer
local function read_signal(record, signal, first, second)
  local entity = record.entity
  if not second then return entity.get_signal(signal, first) end
  local own = record.publisher and record.publisher.counts[signal_key(signal)] or 0
  return entity.get_signal(signal, first, second) - own
end

---@param record StargateRecord
---@param condition CircuitCondition?
---@param first defines.wire_connector_id
---@param second defines.wire_connector_id?
---@return boolean
local function matches(record, condition, first, second)
  if not (condition and condition.first_signal) then return false end
  local value = read_signal(record, condition.first_signal, first, second)
  local n, op = condition.constant or 0, condition.comparator
  return op == ">" and value > n or op == "<" and value < n or op == "=" and value == n
    or op == "≥" and value >= n or op == "≤" and value <= n or op == "≠" and value ~= n
end

---@param record StargateRecord
---@return boolean?,boolean?
local function connections(record)
  local entity = record.entity
  local internal = record.publisher and record.publisher.entity.valid and 1 or 0
  return external(entity, RED, internal), external(entity, GREEN, internal)
end

---@param record StargateRecord
---@return boolean?
function Circuits.wired(record)
  local red, green = connections(record)
  return red or green
end

-- Cache research only within one poll. Gates with all switches off need no connector lookups.
---@param record StargateRecord
---@param research table<integer,boolean>
---@return boolean?
function Circuits.read(record, research)
  local reads = Circuits.reads(record)
  if not reads and record.publisher then Circuits.remove(record) end
  local passive = record.address_on == false and record.activate_on == false and record.deactivate_on == false
  if passive then
    record.address, record.stop, record.start = nil, nil, nil
    -- An idle gate with no destination, arrivals or whole MJ has only zero outputs.
    -- Don't look for wires or build a private network to publish nothing. An existing
    -- publisher must still clear its previous values and detect disconnection.
    if not reads or (not record.publisher and not record.link and not record.partner
        and (record.inbound or 0) == 0 and (record.bank and record.bank.charge or 0) < 1e6) then return end
  end
  local red, green = connections(record)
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
  -- Do not sum the private copy of the gate's own outputs on an unwired colour.
  local first, second = red and RED or GREEN, red and green and GREEN or nil
  local address = Circuits.addressed(record) and Circuits.signal(record, "G")
  record.address = address and read_signal(record, address, first, second) or nil
  record.stop = Circuits.uses(record, "deactivate") and matches(record, record.deactivate, first, second)
  record.start = not record.stop and Circuits.uses(record, "activate") and matches(record, record.activate, first, second)
  return reads
end

-- What the wires bring to the gate on `signal`, red and green added, or nil while unwired.
---@param record StargateRecord
---@param signal SignalID?
---@return number?
function Circuits.input(record, signal)
  if not (signal and record.entity.valid) then return nil end
  local red, green = connections(record)
  if not (red or green) then return nil end
  return read_signal(record, signal, red and RED or GREEN, red and green and GREEN or nil)
end

return Circuits
