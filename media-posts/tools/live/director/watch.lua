-- Logs what a scene can be timed by, as "LIVE event" lines: the Stargates' changes, the trains that go into and
-- come out of them, and trains that stop or leave.

---@class WatchedLoco
---@field loco LuaEntity
---@field train integer
---@field gate string

---@class WatchState
---@field gates table<integer, {entity:LuaEntity, seen:string}>
---@field near table<integer, WatchedLoco>
---@field player string?

-- Carriages are gone at the ring, so a locomotive this close that disappears went in.
local RADIUS = 16
local FIELDS = {"enabled", "open", "receiving", "partner"}

local Watch = {}

---@param record table<string, any>
local function log_event(record)
  record.n = storage.live.n
  log("LIVE event " .. helpers.table_to_json(record))
end

---@param train LuaTrain
---@return string
local function cargo(train)
  local names = {}
  for _, item in pairs(train.get_contents()) do names[#names + 1] = item.name end
  for fluid in pairs(train.get_fluid_contents()) do names[#names + 1] = fluid end
  return table.concat(names, ",")
end

function Watch.start()
  ---@type WatchState
  local watch = {gates = {}, near = {}}
  for _, surface in pairs(game.surfaces) do
    for _, gate in pairs(surface.find_entities_filtered{name = "bte-stargate"}) do
      watch.gates[gate.unit_number] = {entity = gate, seen = ""}
    end
  end
  storage.live.watch = watch
end

function Watch.tick()
  local watch = storage.live.watch --[[@as WatchState?]]
  if not watch then return end
  local p = game.players[1]
  local c = p.character
  local where = (c and c.surface.name or "crossing") .. " " .. (p.vehicle and p.vehicle.name or "on foot")
  if where ~= watch.player then
    watch.player = where
    log_event{what = "player", where = where, x = c and c.position.x or nil, y = c and c.position.y or nil}
  end
  for id, gate in pairs(watch.gates) do
    if gate.entity.valid then
      local state = remote.call("bte-stargate-test", "state", id) --[[@as table<string, any>]]
      local parts = {}
      for i, key in ipairs(FIELDS) do parts[i] = tostring(state[key]) end
      local seen = table.concat(parts, " ")
      if seen ~= gate.seen then
        gate.seen = seen
        local partner = state.partner and remote.call("bte-stargate-test", "state", state.partner)
        log_event{what = "gate", gate = state.name, enabled = state.enabled, open = state.open,
          receiving = state.receiving, partner = partner and partner.name or nil}
      end
      for _, loco in pairs(gate.entity.surface.find_entities_filtered{type = "locomotive", position = gate.entity.position, radius = RADIUS}) do
        local unit = loco.unit_number --[[@as integer]]
        if not watch.near[unit] then
          local train = loco.train --[[@as LuaTrain]]
          watch.near[unit] = {loco = loco, train = train.id, gate = state.name}
          log_event{what = "near", gate = state.name, train = train.id, cars = #train.carriages, cargo = cargo(train)}
        end
      end
    end
  end
  for unit, near in pairs(watch.near) do
    if not near.loco.valid then
      watch.near[unit] = nil
      log_event{what = "in", gate = near.gate, train = near.train}
    end
  end
end

script.on_event(defines.events.on_train_changed_state, function(event)
  if not storage.live or not storage.live.watch then return end
  local train = event.train
  local front = train.front_stock
  if not front then return end
  local stopped = train.state == defines.train_state.wait_station
  local left = event.old_state == defines.train_state.wait_station and not stopped
  local held = train.state == defines.train_state.wait_signal
  if not stopped and not left and not held then return end
  local record = train.schedule and train.schedule.records[train.schedule.current]
  log_event{what = stopped and "stop" or held and "signal" or "leave", train = train.id, surface = front.surface.name,
    x = math.floor(front.position.x), y = math.floor(front.position.y), cars = #train.carriages, cargo = cargo(train),
    station = train.station and train.station.backer_name or nil, next = record and record.station or nil}
end)

return Watch
