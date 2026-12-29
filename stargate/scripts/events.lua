-- Events for other mods (prototypes/events.lua). Fields and use: docs/mod-interface.md.
--
-- Handlers of other mods run inside script.raise_event and may do anything, such as destroy the gate.
-- Events are therefore queued where something changes, and raised at the end of the tick, when every gate,
-- traveler, and train is in a complete state.
local Events = {}

---@alias EventGates {gate:StargateRecord?, from:StargateRecord?, to:StargateRecord?}

---@class QueuedEvent
---@field name string
---@field data table
---@field needs string? The field without which the event says nothing.
---@field gates EventGates? The gates of the fields that hold one.

---@param name string
---@param data table
---@param needs string?
---@param gates EventGates?
local function add(name, data, needs, gates)
  local queue = storage.events or {}
  storage.events = queue
  queue[#queue + 1] = {name = name, data = data, needs = needs, gates = gates}
end

-- A gate was built, removed, or renamed, or has another building or destination. The event itself owns the field
-- `name`, hence `gate_name`.
---@param record StargateRecord
---@param change 'built'|'removed'|'renamed'|'replaced'|'destination'
function Events.gate(record, change)
  add("bte-on-stargate-changed", {change = change, gate_id = record.id, unit_number = record.unit_number,
    gate_name = record.name}, nil, {gate = change ~= "removed" and record or nil})
end

---@param link StargateLink
---@param change 'opening'|'open'|'closed'
---@param reason string? Why it closed.
function Events.connection(link, change, reason)
  local from, to = storage.gates[link.from], storage.gates[link.to]
  add("bte-on-stargate-connection-changed", {change = change, reason = reason, two_way = link.duplex == true,
    from_gate_id = from and from.id, to_gate_id = to and to.id, from_unit_number = link.from,
    to_unit_number = link.to}, nil, {from = from, to = to})
end

---@param entity LuaEntity
---@param from StargateRecord?
---@param to StargateRecord
function Events.traveler(entity, from, to)
  add("bte-on-stargate-traveler-crossed", {entity = entity, from_gate_id = from and from.id, to_gate_id = to.id},
    "entity", {from = from, to = to})
end

---@param train LuaTrain
---@param old_train_id integer? Nil for a train that started to cross in an older version.
---@param from StargateRecord?
---@param to StargateRecord
function Events.train(train, old_train_id, from, to)
  add("bte-on-stargate-train-crossed", {train = train, old_train_id = old_train_id,
    from_gate_id = from and from.id, to_gate_id = to.id}, "train", {from = from, to = to})
end

-- Raises what happened since the last call. What handlers cause in turn waits for the next tick.
function Events.raise()
  local queue = storage.events
  if not queue then return end
  storage.events = nil
  for _, event in ipairs(queue) do
    -- The building of now: another mod may have replaced it since.
    for key, record in pairs(event.gates or {}) do event.data[key] = record.entity end
    -- The game silently drops an event that contains an invalid object.
    for key, value in pairs(event.data) do
      if type(value) == "userdata" then
        ---@cast value LuaEntity|LuaTrain
        if not value.valid then event.data[key] = nil end
      end
    end
    if not event.needs or event.data[event.needs] then script.raise_event(event.name, event.data) end
  end
end

return Events
