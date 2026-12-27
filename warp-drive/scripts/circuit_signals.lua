-- Circuit network access for a building made of a visible entity, which carries the player's wires, and
-- a hidden constant combinator, which publishes the building's readings on the selected wire colors.
-- stargate/scripts/circuit_signals.lua is the original and warp-drive/scripts/circuit_signals.lua a
-- verbatim copy: mods are packaged alone and cannot share files. Everything specific to one building
-- (its readings, conditions, and saved choices) stays in the module that uses this one.
local CircuitSignals = {}

local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
local INT32_MIN, INT32_MAX = -2147483648, 2147483647

CircuitSignals.COMPARATORS = {">", "<", "=", "≥", "≤", "≠"}
CircuitSignals.COMPARATOR_INDEX = {
  [">"] = 1,
  ["<"] = 2,
  ["="] = 3,
  ["≥"] = 4,
  [">="] = 4,
  ["≤"] = 5,
  ["<="] = 5,
  ["≠"] = 6,
  ["!="] = 6
}

-- What a condition compares: a signal with a second signal, or with the constant without one.
---@alias CircuitComparison {first_signal:SignalID?,second_signal:SignalID?,comparator:string?,constant:integer?}

---@class CircuitSlot
---@field id string
---@field value SignalFilter.struct
---@field [integer] string Keys of the readings summed on this signal.

---@class CircuitPublisher
---@field entity LuaEntity
---@field section LuaLogisticSection
---@field counts table<string, integer> Last value sent per signal.
---@field values table<string, number> Reused reading buffer.
---@field slots CircuitSlot[]? One physical slot per distinct signal. Nil makes the owner configure them again.
---@field networks CircuitNetworkSelection? The colors the combinator is wired to. Nil means both.

---@param value number
---@return integer
function CircuitSignals.clamp(value)
  return math.max(INT32_MIN, math.min(INT32_MAX, math.floor(value)))
end

-- The constant a player typed, or nil while the text is not a number yet.
---@param text string
---@return integer?
function CircuitSignals.parse_constant(text)
  local value = tonumber(text)
  return value and CircuitSignals.clamp(value)
end

-- Virtual signals named after single-letter keys. Shared and read-only: callers must not change them.
---@param keys string[]
---@return table<string, SignalID>
function CircuitSignals.defaults(keys)
  local defaults = {}
  for _, key in ipairs(keys) do
    defaults[key] = {type = "virtual", name = "signal-" .. key}
  end
  return defaults
end

-- Pickers and saved signals omit the type of items and the normal quality.
---@param signal SignalID
---@return string
function CircuitSignals.key(signal)
  return (signal.type or "item") .. "/" .. signal.name .. "/" .. (signal.quality or "normal")
end

---@param a SignalID|PrototypeWithQuality|string|nil
---@param b SignalID?
---@return boolean
function CircuitSignals.same(a, b)
  ---@cast a SignalID?
  if not (a and b) then return a == b end
  return CircuitSignals.key(a) == CircuitSignals.key(b)
end

-- SignalID is serialized as plain data. get_signal throws if an item or quality vanished.
local SIGNAL_TYPES = {item = "item", fluid = "fluid", virtual = "virtual_signal", entity = "entity",
  recipe = "recipe", ["space-location"] = "space_location", ["asteroid-chunk"] = "asteroid_chunk", quality = "quality"}
---@param signal SignalID
---@return boolean
function CircuitSignals.valid(signal)
  local category = SIGNAL_TYPES[signal.type or "item"]
  return category ~= nil and signal.name ~= nil and prototypes[category][signal.name] ~= nil
    and (not signal.quality or prototypes.quality[signal.quality] ~= nil)
end

---@param value number
---@param comparator string?
---@param other number
---@return boolean
function CircuitSignals.compare(value, comparator, other)
  return comparator == ">" and value > other or comparator == "<" and value < other
    or comparator == "=" and value == other or comparator == "≥" and value >= other
    or comparator == "≤" and value <= other or comparator == "≠" and value ~= other
end

-- The window uses the same samples for the counts and the comparison. Without a network
-- the first value is nil and even a comparison to zero must stay false.
---@param condition CircuitComparison
---@param first number?
---@param second number?
---@return boolean
function CircuitSignals.matches(condition, first, second)
  if first == nil then return false end
  local other = condition.second_signal and (second or 0) or condition.constant or 0
  return CircuitSignals.compare(first, condition.comparator, other)
end

---@param condition CircuitComparison?
---@param read fun(signal: SignalID): number?
---@return boolean
function CircuitSignals.holds(condition, read)
  local value = condition and condition.first_signal and read(condition.first_signal)
  if not value then return false end
  ---@cast condition -nil
  return CircuitSignals.matches(condition, value, condition.second_signal and read(condition.second_signal))
end

---@param section LuaLogisticSection
local function clear(section)
  for i = section.filters_count, 1, -1 do section.clear_slot(i) end
end

-- The red and green parts of a selection. As in the game's own buildings, a missing one is on.
---@param selection CircuitNetworkSelection?
---@return boolean,boolean
local function colors(selection)
  if not selection then return true, true end
  return selection.red ~= false, selection.green ~= false
end

-- A copy of `selection` with `color` switched on or off. Without a color, a plain copy.
---@param selection CircuitNetworkSelection?
---@param color ("red"|"green")?
---@param on boolean?
---@return CircuitNetworkSelection
function CircuitSignals.select(selection, color, on)
  local red, green = colors(selection)
  if color == "red" then red = on == true elseif color == "green" then green = on == true end
  return {red = red, green = green}
end

-- Wires the publisher to `entity` on the selected colors only. The script-origin wires ignore wire
-- reach and leave the player's own wires alone.
---@param publisher CircuitPublisher
---@param entity LuaEntity
---@param selection CircuitNetworkSelection?
function CircuitSignals.set_outputs(publisher, entity, selection)
  if not publisher.entity.valid then return end
  local red, green = colors(selection)
  for id, on in pairs({[RED] = red, [GREEN] = green}) do
    local from, to = entity.get_wire_connector(id, true), publisher.entity.get_wire_connector(id, true)
    if on then from.connect_to(to, false, defines.wire_origin.script)
    else from.disconnect_from(to, defines.wire_origin.script) end
  end
  publisher.networks = {red = red, green = green}
end

-- Wires the hidden combinator `output` to `entity` on the selected colors and starts it empty.
---@param entity LuaEntity
---@param output LuaEntity
---@param selection CircuitNetworkSelection?
---@return CircuitPublisher
function CircuitSignals.create_publisher(entity, output, selection)
  local behavior = output.get_or_create_control_behavior()
  ---@cast behavior LuaConstantCombinatorControlBehavior
  local section = behavior.get_section(1) or behavior.add_section()
  ---@cast section LuaLogisticSection
  clear(section)
  local publisher = {entity = output, section = section, counts = {}, values = {}}
  CircuitSignals.set_outputs(publisher, entity, selection)
  return publisher
end

-- Assigns one slot to each distinct signal among `keys`. `signal_of(owner, key)` is the chosen signal,
-- or nil for a reading the player left out.
---@generic T
---@param publisher CircuitPublisher
---@param keys string[]
---@param owner T
---@param signal_of fun(owner: T, key: string): SignalID?
function CircuitSignals.configure(publisher, keys, owner, signal_of)
  local slots, by_id = {}, {}
  for _, key in ipairs(keys) do
    local signal = signal_of(owner, key)
    if signal then
      local id = CircuitSignals.key(signal)
      local slot = by_id[id]
      if not slot then
        slot = {id = id, value = {type = signal.type or "item", name = signal.name, quality = signal.quality or "normal"}}
        slots[#slots + 1], by_id[id] = slot, slot
      end
      slot[#slot + 1] = key
    end
  end
  clear(publisher.section)
  publisher.slots, publisher.counts = slots, {}
end

-- Sends `values` by key; a missing value counts as 0. Only changed slots are written.
---@param publisher CircuitPublisher
---@param values table<string, number>
function CircuitSignals.publish(publisher, values)
  -- A section can hold a signal only once. Sum aliases before comparing or writing it.
  for i = 1, #publisher.slots do
    local slot = publisher.slots[i]
    local n = values[slot[1]] or 0
    for j = 2, #slot do n = n + (values[slot[j]] or 0) end
    if n ~= (publisher.counts[slot.id] or 0) then
      if n == 0 then publisher.section.clear_slot(i)
      else publisher.section.set_slot(i, {value = slot.value, min = n}) end
      publisher.counts[slot.id] = n
    end
  end
end

-- Stops publishing but keeps the combinator. The next configure starts it again.
---@param publisher CircuitPublisher
function CircuitSignals.silence(publisher)
  -- A settings paste invalidates the mapping before the next poll. Counts still describe
  -- what is on the wires until the section itself has been cleared.
  if not publisher.slots and not next(publisher.counts) then return end
  clear(publisher.section)
  publisher.slots, publisher.counts, publisher.values = nil, {}, {}
end

---@param entity LuaEntity
---@param id defines.wire_connector_id
---@param internal integer
---@return boolean
local function external(entity, id, internal)
  local connector = entity.get_wire_connector(id, false)
  return connector ~= nil and connector.real_connection_count > internal
end

-- Whether the player has connected a red and a green wire.
---@param entity LuaEntity
---@param publisher CircuitPublisher?
---@return boolean,boolean
function CircuitSignals.wires(entity, publisher)
  local red, green = false, false
  if publisher and publisher.entity.valid then red, green = colors(publisher.networks) end
  return external(entity, RED, red and 1 or 0), external(entity, GREEN, green and 1 or 0)
end

-- The network on `color`, or nil without a player's wire. The hidden combinator alone also forms one.
---@param entity LuaEntity
---@param publisher CircuitPublisher?
---@param color "red"|"green"
---@return LuaCircuitNetwork?
function CircuitSignals.network(entity, publisher, color)
  local red, green = CircuitSignals.wires(entity, publisher)
  if color == "red" then return red and entity.get_circuit_network(RED) or nil end
  return green and entity.get_circuit_network(GREEN) or nil
end

-- The colors to read: those the player selected that have a wire. The hidden combinator's own wire alone
-- does not count, as the game's own buildings do not read their signals without one.
---@param entity LuaEntity
---@param publisher CircuitPublisher?
---@param selection CircuitNetworkSelection?
---@return boolean,boolean
function CircuitSignals.inputs(entity, publisher, selection)
  local red, green = colors(selection)
  local red_wire, green_wire = CircuitSignals.wires(entity, publisher)
  return red and red_wire, green and green_wire
end

-- The value of `signal` on the given colors, added up. `red` and `green` come from
-- CircuitSignals.inputs. With both, the building's own readings count twice if both carry them, as in
-- the game's own buildings.
-- Factorio expects a connector number for every argument, even an explicit nil.
---@param entity LuaEntity
---@param signal SignalID
---@param red boolean
---@param green boolean
---@return integer
function CircuitSignals.read(entity, signal, red, green)
  if red and green then return entity.get_signal(signal, RED, GREEN) end
  if not (red or green) then return 0 end
  return entity.get_signal(signal, green and GREEN or RED)
end

return CircuitSignals
