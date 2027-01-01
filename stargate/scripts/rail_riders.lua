-- A rider belongs to a character, even if its player is looking at another surface in remote view.
-- The cutscene is optional. Skipping one must never release a carriage out of queue order.
local Gate = require("scripts.gate")
local Hazards = require("scripts.hazards")
local Transfer = require("scripts.transfer")
local Riders = {}

---@param entry GateCar
---@param to integer
local function track(entry, to)
  local rider = entry.rider
  if not (rider and rider.character.valid) then return end
  rider.to, rider.unit = to, rider.character.unit_number
  storage.rail_riders[rider.character.unit_number] = entry
  if rider.player then storage.rail_viewers[rider.player] = entry end
end

function Riders.rebuild()
  storage.rail_riders, storage.rail_viewers = {}, {}
  for _, transfer in pairs(storage.rail_transfers) do
    for _, entry in pairs(transfer.queue or {}) do track(entry, transfer.to) end
  end
end

-- Rolling stock seats only a driver. Remote drivers are controllers, not characters to transport.
---@param car LuaEntity
---@return LuaEntity?
function Riders.eject(car)
  local driver = car.get_driver()
  if not driver then return end
  if driver.object_name == "LuaPlayer" then
    local position, surface = driver.position, driver.surface
    car.set_driver(nil)
    if driver.valid and driver.controller_type == defines.controllers.remote then
      driver.set_controller({type = defines.controllers.remote, position = position, surface = surface})
    end
    return
  end
  car.set_driver(nil)
  return driver
end

---@param entry GateCar
---@param car LuaEntity
---@param record StargateRecord
---@param to integer
---@param delay integer
function Riders.board(entry, car, record, to, delay)
  for _, player in pairs(game.connected_players) do
    if player.opened == car then
      entry.watchers = entry.watchers or {}
      entry.watchers[#entry.watchers + 1] = player.index
    end
  end
  local driver = Riders.eject(car)
  if not (driver and driver.valid) then return end
  local player = driver.player
  entry.rider = {character = driver, shielded = Transfer.shield(driver)}
  if delay > 0 and player and player.connected and player.controller_type == defines.controllers.character then
    entry.rider.player = player.index
    Transfer.watch_gate(player, record.entity, delay, driver.position, 20)
  end
  track(entry, to)
  local p = entry.car.position
  driver.teleport({p.x - 2, p.y}, entry.car.surface)
end

-- Changing controllers raises events immediately. Ignore our own changes during the one-tick
-- surface hop (as in Transfer.arrive). Never take a player out of remote view to start a shot.
---@param entry GateCar
---@param gate LuaEntity
---@param tick integer
function Riders.show(entry, gate, tick)
  local rider = entry.rider
  ---@cast rider -nil
  local player = rider.player and game.get_player(rider.player)
  local character = rider.character
  if not (player and player.valid and player.connected and character.valid and gate.valid) then return end
  if player.controller_type ~= defines.controllers.cutscene and player.controller_type ~= defines.controllers.ghost and
      not (player.controller_type == defines.controllers.character and player.character == character) then return end
  entry.viewed = true
  local surface, position = character.surface, character.position
  local spot = {gate.position.x + 1, gate.position.y + 10}
  storage.rail_showing = player.index
  character.teleport(gate.surface.find_non_colliding_position(character.name, spot, 16, 0.5) or spot, gate.surface)
  Transfer.leave_cutscene(player, character)
  Transfer.watch_gate(player, gate, math.max(entry.due - tick, 1))
  character.teleport(position, surface)
  storage.rail_showing = nil
end

---@param entry GateCar
---@param surface LuaSurface?
---@param position MapPosition?
---@param car LuaEntity?
function Riders.land(entry, surface, position, car)
  local rider = entry.rider
  if not rider then return end
  local character = rider.character
  if rider.unit then storage.rail_riders[rider.unit] = nil end
  if rider.player then storage.rail_viewers[rider.player] = nil end
  entry.rider = nil
  local player = rider.player and game.get_player(rider.player)
  if character.valid and rider.shielded then character.destructible = true end
  if character.valid and surface and position then
    character.teleport(position, surface)
    if not car then
      local gate = Gate.portal_at(surface, character.position)
      if gate then Transfer.mark_arrived(character, gate) end
    end
  end
  if player and player.valid and (player.controller_type == defines.controllers.cutscene
      or player.controller_type == defines.controllers.ghost) then
    storage.rail_showing = player.index
    Transfer.leave_cutscene(player, character)
    storage.rail_showing = nil
  end
  if car and car.valid and character.valid then car.set_driver(character) end
end

---@param entry GateCar
---@param car LuaEntity
function Riders.release(entry, car)
  if entry.rider then Riders.land(entry, car.surface, car.position, car) end
  if not entry.watchers then return end
  for _, index in pairs(entry.watchers) do
    local player = game.get_player(index)
    if player and player.valid and player.connected and player.opened == nil then player.opened = car end
  end
end

-- An independently destroyed parking clone still has a working exit. Keep the unseated rider
-- inside the arrival zone without immediately taking the reverse trip, clear of the wreck on a single track.
---@param entry GateCar
---@param target StargateRecord
function Riders.recover(entry, target)
  if not entry.rider then return end
  local character = entry.rider.character
  local surface, position = Gate.arrival(target, character.valid and character.name or "character",
    target.railway == "single" and -2.5 or 0)
  if character.valid then position = surface.find_non_colliding_position(character.name, position, 8, 0.25) or position end
  Riders.land(entry, surface, position)
end

-- The gate failed while the rider was in transit. It comes out with the wreck and dies there.
---@param entry GateCar
---@param target StargateRecord
---@param position MapPosition.struct
function Riders.lose(entry, target, position)
  local character = entry.rider and entry.rider.character
  if not character then return end
  Riders.land(entry, target.entity.surface, position)
  if character.valid then Hazards.destroy(character, target.entity) end
end

-- End our camera before disconnect so the engine logs out the rider with its character. The
-- queue still owns that character and seats it on arrival, even if nobody is watching. A return
-- before release finds the same entry by character unit number in reshow().
---@param event EventData.on_pre_player_left_game
function Riders.disconnect(event)
  local index = event.player_index
  local entry = storage.rail_viewers and storage.rail_viewers[index]
  if not entry then return end
  storage.rail_viewers[index], entry.rider.player = nil, nil
  local player = game.get_player(index)
  if player and player.controller_type == defines.controllers.cutscene then
    storage.rail_showing = index
    Transfer.leave_cutscene(player, entry.rider.character)
    storage.rail_showing = nil
  end
end

---@param event {player_index:integer,name:defines.events}
---@return boolean
function Riders.reshow(event)
  local index = event.player_index
  if storage.rail_showing == index then return true end
  if storage.leaving_cutscene == index or not storage.rail_transfers or not storage.rail_transfers[1] then return false end
  if not storage.rail_riders then Riders.rebuild() end
  local player = game.get_player(index)
  local character = player and player.character
  local entry = character and storage.rail_riders[character.unit_number] or storage.rail_viewers[index]
  if not entry then return false end
  -- A cross-surface skip can leave a ghost with no player.character. The former camera owner
  -- still has a valid body in limbo. Reattach it in the cancellation event, after the engine
  -- has finished changing controllers. A remote viewer keeps control of its own camera.
  local skipped = player and player.controller_type == defines.controllers.ghost and entry.rider.player == index
    and event.name ~= defines.events.on_player_controller_changed
  if skipped or player and player.controller_type == defines.controllers.character and character == entry.rider.character then
    local target = Gate.get(entry.rider.to)
    if target then
      entry.rider.player = index
      storage.rail_viewers[index] = entry
      Riders.show(entry, target.entity, game.tick)
    end
  end
  return true
end

return Riders
