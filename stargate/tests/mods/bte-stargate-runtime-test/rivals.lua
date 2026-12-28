-- Safety in limbo, gates and trains of other forces, trains sent to a gate without tracks, and the
-- messages that tell players what happened to them.
local Rivals = {}
local GATE = "bte-stargate"
local LIMBO = "bte-stargate-limbo"
local STOCK = {type = {"locomotive", "cargo-wagon"}}
local STRAFER = script.active_mods["space-age"] and "small-strafer-pentapod" or "behemoth-biter"

---@param method string
---@param ... unknown
---@return unknown
local function call(method, ...)
  return remote.call("bte-stargate-test", method, ...)
end

---@param name string
---@return LuaSurface
local function lab(name)
  local s = game.create_surface(name)
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({0, 0}, 3)
  s.force_generate_chunk_requests()
  return s
end

-- A gate with power on a new surface.
---@param name string
---@param force string
---@return LuaEntity
local function gate(name, force)
  local s = lab(name)
  s.create_entity({name = "substation", position = {11, -6}, force = force})
  local supply = s.create_entity({name = "bte-stargate-test-power", position = {14, -6}, force = force})
  supply.power_production, supply.electric_buffer_size, supply.energy = 1e9, 1e10, 1e10
  return assert(s.create_entity({name = GATE, position = {0, 0}, force = force, raise_built = true}))
end

---@param s LuaSurface
---@param force string
local function track(s, force)
  for y = 9, 61, 2 do
    s.create_entity({name = "straight-rail", position = {1, y}, direction = defines.direction.north, force = force})
  end
end

---@param s LuaSurface
---@param position MapPosition
---@param force string
---@return LuaEntity
local function armed(s, position, force)
  local character = assert(s.create_entity({name = "character", position = position, force = force}))
  local armor = character.get_inventory(defines.inventory.character_armor)
  ---@cast armor -nil
  armor.insert({name = "power-armor-mk2"})
  local grid = armor[1].grid
  ---@cast grid -nil
  for _ = 1, 4 do grid.put({name = "battery-mk2-equipment"}) end
  for _ = 1, 6 do grid.put({name = "personal-laser-defense-equipment"}) end
  for _, item in pairs(grid.equipment) do
    if item.max_energy > 0 then item.energy = item.max_energy end
  end
  return character
end

-- A locomotive and two wagons heading north for the gate.
---@param s LuaSurface
---@param force string
---@return LuaEntity
local function train(s, force)
  local loco = assert(s.create_entity({name = "locomotive", position = {1, 25}, direction = defines.direction.north, force = force}))
  loco.insert({name = "nuclear-fuel", count = 1})
  for _, y in pairs({32, 39}) do
    s.create_entity({name = "cargo-wagon", position = {1, y}, direction = defines.direction.north, force = force})
  end
  return loco
end

-- Sends the train through its gate on its schedule, then to `stop`.
---@param loco LuaEntity
---@param g LuaEntity
---@param stop string
local function dispatch(loco, g, stop)
  local schedule = loco.train.get_schedule()
  schedule.add_record({station = call("station", g.unit_number).backer_name, wait_conditions = {}})
  schedule.add_record({station = stop, wait_conditions = {{type = "time", ticks = 6000}}})
  schedule.go_to_station(1)
  loco.train.manual_mode = false
end

-- How many messages of this kind `force` was shown since the last call.
---@param force string
---@param key string
---@return integer
local function told(force, key)
  local count = 0
  for _, message in pairs(call("messages")) do
    if message.force == force and message.key == "bte-stargate-notice." .. key then count = count + 1 end
  end
  return count
end

---@return integer
local function in_limbo()
  return game.surfaces[LIMBO].count_entities_filtered({type = {"character", "car", "unit", "spider-unit"}})
end

---@param expect fun(label:string,actual:unknown,expected:unknown)
---@return GateTestStep[]
function Rivals.steps(expect)
  local r = {}
  return {
    -- Hostile characters share one spot in limbo. Their lasers fire by themselves.
    {5, function()
      storage.rivals = r
      call("harmless_kawoosh", true)
      local rival = game.create_force("bte-rival")
      for _, force in pairs({game.forces["player"], rival}) do
        for _, key in ipairs({"experimental-gates", "duplex", "double-track", "rail-transit", "circuit-control", "multiple-gates"}) do
          force.technologies["bte-stargate-" .. key].researched = true
        end
      end
      r.ga, r.gb = gate("bte-rivals-a", "player"), gate("bte-rivals-b", "player")
      call("pair", r.ga.unit_number, r.gb.unit_number)
      expect("the pair activates", call("set_enabled", r.ga.unit_number, true), true)
    end},
    {5, function()
      local s = r.ga.surface
      r.shooter = armed(s, {-1.5, 3}, "player")
      r.victim = s.create_entity({name = "character", position = {3, 3}, force = "bte-rival"})
      r.car = s.create_entity({name = "car", position = {1, 3}, force = "bte-rival"})
      r.passenger = armed(s, {8, 12}, "bte-rival")
      r.car.set_driver(r.passenger)
      s.create_entity({name = STRAFER, position = {0, 3.5}, force = "enemy"})
    end, ready = function() return call("is_open", r.ga.unit_number) end},
    {1, function()
      local limbo = game.surfaces[LIMBO]
      local wild = limbo.find_entities_filtered({type = {"unit", "spider-unit"}})
      expect("everyone is in limbo", #wild == 1 and r.shooter.surface == limbo and r.victim.surface == limbo and r.car.surface == limbo, true)
      r.wild = wild[1]
      r.victim.health, r.car.health, r.wild.health = 20, 20, 5
      r.count = in_limbo()
    end, ready = function()
      local limbo = game.surfaces[LIMBO]
      return limbo and limbo.count_entities_filtered({type = {"unit", "spider-unit"}}) == 1 and r.shooter.surface == limbo
        and r.victim.surface == limbo and r.car.surface == limbo
    end},
    {190, function()
      expect("a hostile character survives the wait", r.victim.valid and r.victim.health >= 20, true)
      expect("a hostile car survives the wait", r.car.valid and r.car.health >= 20, true)
      expect("a creature survives the wait, so it releases no offspring", r.wild.valid and r.wild.health >= 5, true)
      expect("nothing else appears in limbo", in_limbo(), r.count)
      -- An active creature left there by an older version.
      r.victim.health, r.car.health = 250, 450
      r.stray = game.surfaces[LIMBO].create_entity({name = "small-biter", position = {40, 40}, force = "enemy"})
      call("rebuild")
      expect("a stray creature in limbo is removed", r.stray.valid, false)
      expect("and the travelers are not", in_limbo(), r.count)
    end},
    {1, function()
      local far = r.gb.surface
      expect("a character can be hurt again on arrival", r.victim.destructible and r.shooter.destructible, true)
      expect("so can a vehicle", r.car.surface == far and r.car.destructible, true)
      local wild = far.find_entities_filtered({type = {"unit", "spider-unit"}})
      for _, unit in pairs(wild) do expect("so can a creature", unit.destructible, true) end
      expect("the creature arrives", #wild >= 1, true)
      for _, entity in pairs(far.find_entities_filtered({type = {"character", "car", "unit", "spider-unit"}})) do entity.destroy() end
    end, ready = function() return r.victim.valid and r.victim.surface == r.gb.surface and in_limbo() == 0 end},
    {5, function()
      -- An indestructible traveler, such as one protected by another mod, stays so.
      r.guarded = r.ga.surface.create_entity({name = "character", position = {1, 3}, force = "player"})
      r.guarded.destructible = false
    end},
    {1, function()
      expect("a traveler that was indestructible stays so", r.guarded.destructible, false)
      game.delete_surface(r.ga.surface)
      game.delete_surface(r.gb.surface)
    end, ready = function() return r.guarded.surface == r.gb.surface end},

    -- Every gate can select a gate of another force, by hand and by signal.
    {5, function()
      r.ga, r.gb = gate("bte-rivals-c", "player"), gate("bte-rivals-d", "bte-rival")
      call("messages")
      expect("a gate of another force can be selected", call("pair", r.ga.unit_number, r.gb.unit_number), true)
      local id = call("state", r.gb.unit_number).id
      call("set_field", r.ga.unit_number, "address", id)
      expect("and by its ID", call("addressed", r.ga.unit_number), r.gb.unit_number)
      call("set_field", r.ga.unit_number, "address", nil)
      expect("and activated", call("set_enabled", r.ga.unit_number, true), true)
      expect("nobody is alarmed while the gate only charges", told("bte-rival", "incoming"), 0)
    end},
    {60, function()
      expect("the connection survives the periodic checks", call("state", r.ga.unit_number).partner, r.gb.unit_number)
      r.scout = r.ga.surface.create_entity({name = "character", position = {1, 3}, force = "player"})
      local count, others = 0, 0
      for _, message in pairs(call("messages")) do
        if message.key == "bte-stargate-notice.incoming" then
          if message.force == "bte-rival" then count = count + 1 else others = others + 1 end
        end
      end
      expect("the other force is warned once", count, 1)
      expect("and only that force", others, 0)
    end, ready = function() return call("is_open", r.ga.unit_number) end},
    {1, function()
      expect("the scout keeps its force", r.scout.force.name, "player")
      r.scout.destroy()
      call("set_enabled", r.ga.unit_number, false)
    end, ready = function() return r.scout.surface == r.gb.surface end},

    -- A train of one force arrives whole at a station of another.
    {5, function()
      track(r.ga.surface, "player")
      track(r.gb.surface, "bte-rival")
      expect("the sending station", call("set_station", r.ga.unit_number, "single"), true)
      expect("the hostile station", call("set_station", r.gb.unit_number, "single"), true)
      expect("activate for the train", call("set_enabled", r.ga.unit_number, true), true)
      expect("dispatchers do not route trains through another force's gate", #call("route_links"), 0)
      dispatch(train(r.ga.surface, "player"), r.ga, "bte-rivals-nowhere")
    end, ready = function()
      return call("state", r.ga.unit_number).cooldown == 0 and not call("state", r.ga.unit_number).locked
        and not call("field", r.gb.unit_number, "receiving")
    end},
    {60, function()
      for _, car in pairs(call("parked", r.ga.surface.name)) do
        expect("a carriage in limbo cannot be damaged", car.destructible, false)
      end
      -- Behind the ring, where the carriages appear.
      r.obstacle = r.gb.surface.create_entity({name = "car", position = {1, 0}, force = "bte-rival"})
    end, ready = function() return #call("parked", r.ga.surface.name) > 0 end},
    {60, function()
      local cars = r.gb.surface.find_entities_filtered(STOCK)
      expect("the train arrives whole at the hostile station", #cars == 3 and #cars[1].train.carriages, 3)
      expect("it runs over a car behind the ring", r.obstacle.valid, false)
      local hurt = 0
      for _, car in pairs(cars) do if car.health < car.max_health then hurt = hurt + 1 end end
      expect("and the carriage that hit it takes damage", hurt > 0, true)
      for _, car in pairs(cars) do
        expect("it keeps its force", car.force.name, "player")
        expect("and can be damaged again", car.destructible, true)
        car.destroy()
      end
      call("set_enabled", r.ga.unit_number, false)
    end, ready = function() return call("rail_transfers") == 0 and r.gb.surface.count_entities_filtered(STOCK) > 0 end},

    -- Automatic trains wait at the red signal of a gate whose partner has no tracks. Trains driven by hand
    -- go in and are destroyed on arrival.
    {5, function()
      expect("the receiver loses its tracks", call("set_station", r.gb.unit_number, nil), true)
      expect("activate toward the gate without tracks", call("set_enabled", r.ga.unit_number, true), true)
      r.slots = call("free_slots")
      r.waiting = train(r.ga.surface, "player")
      dispatch(r.waiting, r.ga, "bte-rivals-nowhere")
      call("messages")
    end, ready = function()
      return call("state", r.ga.unit_number).cooldown == 0 and not call("state", r.ga.unit_number).locked
        and not call("field", r.gb.unit_number, "receiving")
    end},
    {400, function()
      local signal = r.ga.surface.find_entities_filtered({name = "bte-stargate-entry-signal"})[1]
      expect("an automatic train waits in front of it", r.waiting.valid and r.waiting.train.speed == 0
        and not r.waiting.train.manual_mode and #r.waiting.train.carriages, 3)
      -- A signal held closed by its circuit has a state of its own.
      expect("the signal is not green", signal.signal_state ~= defines.signal_state.open, true)
      expect("and is not taken", call("rail_transfers"), 0)
      for _, car in pairs(r.waiting.train.carriages) do car.destroy() end
      local loco = train(r.ga.surface, "player")
      r.driver = r.ga.surface.create_entity({name = "character", position = {4, 25}, force = "player"})
      loco.set_driver(r.driver)
      loco.train.manual_mode = true
      loco.train.speed = 0.5
    end, ready = function() return call("is_open", r.ga.unit_number) end},
    {60, function()
      local here, there = r.ga.surface, r.gb.surface
      expect("no carriage survives", here.count_entities_filtered(STOCK) + there.count_entities_filtered(STOCK), 0)
      expect("the wreckage lies in front of the gate", there.count_entities_filtered({type = "corpse",
        name = {"locomotive-remnants", "cargo-wagon-remnants"}, area = {{-10, 4}, {12, 40}}}), 3)
      expect("the driver is thrown clear", r.driver.valid and r.driver.surface == there and r.driver.vehicle == nil, true)
      expect("and can be hurt again", r.driver.destructible, true)
      expect("the gate stands", r.gb.valid and r.gb.health, r.gb.max_health)
      expect("every parking place is free again", call("free_slots"), r.slots)
      local counts = {}
      for _, message in pairs(call("messages")) do
        if message.key == "bte-stargate-notice.train-derailed" then counts[message.force] = (counts[message.force] or 0) + 1 end
      end
      expect("the train's force is told once", counts["player"], 1)
      expect("and so is the gate's", counts["bte-rival"], 1)
      r.driver.destroy()
      -- At speed, over someone standing at the exit.
      r.bystander = there.create_entity({name = "character", position = {1, 10}, force = "bte-rival"})
      local loco = train(here, "player")
      loco.train.manual_mode = true
      loco.train.speed = 1
    end, ready = function() return call("rail_transfers") == 0 and r.driver.surface == r.gb.surface end},
    {60, function()
      expect("a second train is destroyed too", r.ga.surface.count_entities_filtered(STOCK) + r.gb.surface.count_entities_filtered(STOCK), 0)
      expect("the first carriage runs over whoever stands there", r.bystander.valid, false)
      expect("the crash is reported again for another train", told("player", "train-derailed"), 1)
      -- The receiver dies while a train is on its way.
      r.last = train(r.ga.surface, "player")
      r.last.train.manual_mode = true
      r.last.train.speed = 1
    end, ready = function() return call("rail_transfers") == 0 and #call("parked", r.ga.surface.name) == 0
      and r.ga.surface.count_entities_filtered(STOCK) == 0 end},
    {10, function()
      r.gb_name = call("field", r.gb.unit_number, "name")
      r.gb.die()
    end, ready = function() return #call("parked", r.ga.surface.name) > 0 end},
    {10, function()
      local counts = {}
      for _, message in pairs(call("messages")) do
        expect("a message shows the gate's icon and its name in cyan", message.gate,
          "[img=virtual-signal/bte-stargate-active] [color=#5ee0ff]" .. r.gb_name .. "[/color]")
        local key = message.force .. " " .. message.key:match("[^.]+$")
        counts[key] = (counts[key] or 0) + 1
      end
      expect("the loss of a train in transit is reported", counts["player train-lost"], 1)
      expect("the owner is told once that its gate was destroyed", counts["bte-rival gate-destroyed"], 1)
      expect("and so is the force connected to it", counts["player gate-destroyed"], 1)
      expect("no transfer is left", call("rail_transfers"), 0)
      local selected = gate("bte-rivals-e", "player")
      call("pair", r.ga.unit_number, selected.unit_number)
      selected.die()
      expect("one force with both gates is told once", told("player", "gate-destroyed"), 1)
      local mined = gate("bte-rivals-f", "bte-rival")
      call("pair", r.ga.unit_number, mined.unit_number)
      mined.destroy({raise_destroy = true})
      expect("removing a gate without destroying it is not reported", #call("messages"), 0)
      game.delete_surface("bte-rivals-e")
      game.delete_surface("bte-rivals-f")
      game.delete_surface(r.ga.surface)
      game.delete_surface(r.gb.valid and r.gb.surface or game.surfaces["bte-rivals-d"])
      storage.rivals = nil
    end},
  }
end

return Rivals
