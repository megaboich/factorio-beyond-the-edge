---@alias GateWatcher {player:integer,character:LuaEntity}

---@alias GateViewer {player:LuaPlayer,character:LuaEntity}

---@alias GateHalo [string,number,number]

---@class GateTransit
---@field entity LuaEntity
---@field from integer
---@field to integer
---@field start integer
---@field due integer
---@field switch integer
---@field watchers GateWatcher[]
---@field shape GateHalo
---@field origin {surface:integer,position:MapPosition.struct}
---@field dx number? How far east of the gate's middle it went in; nil in older saves.
---@field sound {surface:integer,position:MapPosition}?
---@field arriving integer?
---@field outgoing boolean?
---@field passage LuaRenderObject?
---@field random {surface:integer,position:MapPosition}?
---@field viewed boolean?
---@field shielded boolean? Whether it could be damaged before the trip; nil in older saves.

-- Sending a traveller through a gate: a character on foot, a car, tank, or spidertron with whoever
-- rides it (or nobody, or driven remotely), or a biter, spitter, or pentapod. Entering an open portal
-- takes the traveller out of the world for Gate.TRAVEL_TICKS. It waits in limbo while a glow
-- fades where it went in, and its player watches the gate in a cutscene, which
-- holds the camera still and ignores movement keys. Then the camera cuts to the partner gate (or back
-- to the sending gate if the partner is gone), where the same glow shines for ARRIVAL_TICKS on the
-- spot the traveller steps out of, then fades on it. It then
-- runs EXIT_DISTANCE tiles out of the
-- ring, walked by script each tick while a second cutscene follows it, so the keys still do nothing.
-- Skipping a cutscene changes the shot, never the scheduled landing.
-- Only players riding their own character, on foot or in the vehicle, get the cutscenes. Vehicles keep
-- their crew, cargo, fuel, and equipment through a cross-surface teleport (measured headless). Units
-- cannot be teleported across surfaces, so they travel as clones (a new entity each time they change
-- surface). Vehicles and units are inactive in limbo, so a parked car does not drive off and a biter
-- does not attack a character waiting there. A character stays active, and lasers in its armor fire by
-- themselves at hostile travelers beside it, so everything in limbo is also indestructible
-- (Transfer.shield): nothing fires at it, and no pentapod dies there and releases wrigglers. After the
-- trip a car or tank drives, a spidertron walks (autopilot), and a unit is commanded EXIT_DISTANCE tiles
-- south.
local Destinations = require("scripts.destinations")
local Gate = require("scripts.gate")
local TravelCost = require("scripts.travel_cost")

local Transfer = {}

local LIMBO = "bte-stargate-limbo"
-- Limbo's size, and the spacing of the spots vehicles and units are parked on there (characters all
-- wait at its centre), so parked vehicles do not overlap. Train carriages park in its east part
-- (scripts/railway.lua), which sets the size; only the chunks used are ever generated.
local LIMBO_SIZE = 2048
local SLOT_SPACING = 10
local SLOTS_PER_ROW = 20
-- How long the traveller is away, and how long the glow shines where it comes out before it does.
local ARRIVAL_TICKS = 60
-- The glow's fade: lights of equal intensity ending one after another, as a light cannot fade itself.
-- Half as long again as a train carriage's splash light.
local FADE_TICKS = {23, 45, 68}
local FADE_INTENSITY = 0.35
local ARRIVAL_INTENSITY = 0.6
-- How far the traveller runs out from where it appears, to the same spot as when it appeared in
-- front of the portal and ran 5 tiles.
local EXIT_DISTANCE = 6.5
-- A car or tank leaving the ring is driven at this many tiles a tick (a running character's speed).
local DRIVE_SPEED = 0.15
-- An empty one then loses this much speed a tick, on top of the engine's friction (0.2 % a tick, which
-- alone let it roll about 75 tiles). It stops about 30 tiles from the ring, after 6 s.
local COAST_BRAKE = 0.00029
-- Gives up the run out after this long, should something block it.
local EXIT_TICKS = 150
-- Travellers come out inside the portal (Gate.arrival), so the gate they came out of does not take
-- them back until they have been out of its portal this long (Transfer.can_enter). A spidertron's
-- body can also come down inside the ring while its legs settle.
local ARRIVED_TICKS = 60
-- Cutscenes wait this much longer than the script needs, so they never end on their own first.
local SLACK = 300
-- The camera centres on the veil's middle while the traveller is away.
local VIEW_Y = 0.7
local CYAN = {0.35, 0.85, 1}
local SOUTH = 0.5

local UNITS = {unit = true, ["spider-unit"] = true}
local VEHICLES = {car = true, ["spider-vehicle"] = true}

function Transfer.init_storage()
  storage.transfers = storage.transfers or {}
  storage.exits = storage.exits or {}
  storage.next_transfer = storage.next_transfer or 1
end

-- A train needs only its parking chunks. Generate the centre separately when a traveller uses it.
-- Recheck the saved surface on configuration change, or lazily on an upgrade without a version bump.
---@return LuaSurface
function Transfer.limbo_surface()
  ---@type LuaSurface?
  local surface = storage.limbo_surface
  if surface and surface.valid then return surface end
  surface = game.get_surface(LIMBO)
  if not surface then
    surface = game.create_surface(LIMBO, {width = LIMBO_SIZE, height = LIMBO_SIZE})
    surface.generate_with_lab_tiles = true
    surface.always_day = true
  else
    -- Older saves have a smaller limbo (32 tiles before vehicles travelled, 512 before trains waited).
    local settings = surface.map_gen_settings
    if settings.width < LIMBO_SIZE or settings.height < LIMBO_SIZE then
      settings.width, settings.height = LIMBO_SIZE, LIMBO_SIZE
      surface.map_gen_settings = settings
    end
  end
  for _, force in pairs(game.forces) do force.set_surface_hidden(surface, true) end
  storage.limbo_surface = surface
  return surface
end

-- Makes `entity` indestructible for its wait in limbo. Returns whether it was destructible before.
---@param entity LuaEntity
---@return boolean
function Transfer.shield(entity)
  local shielded = entity.destructible
  entity.destructible = false
  return shielded
end

function Transfer.rebuild()
  Transfer.init_storage()
  storage.limbo_surface = nil
  if not game.get_surface(LIMBO) then return end
  -- Pentapods killed in limbo by an older version left active wrigglers there.
  local traveling = {}
  for _, transfer in pairs(storage.transfers) do
    if transfer.entity.valid then traveling[transfer.entity.unit_number] = true end
  end
  for _, unit in pairs(Transfer.limbo_surface().find_entities_filtered({type = {"unit", "spider-unit"}})) do
    if not traveling[unit.unit_number] then unit.destroy() end
  end
end

---@param event EventData.on_force_created
function Transfer.on_force_created(event)
  local surface = game.get_surface(LIMBO)
  if surface then event.force.set_surface_hidden(surface, true) end
end

---@return LuaSurface
local function limbo()
  local surface = Transfer.limbo_surface()
  if not surface.is_chunk_generated({3, 3}) then
    surface.request_to_generate_chunks({0, 0}, 4)
    surface.force_generate_chunk_requests()
  end
  return surface
end

-- Where transfer `id` waits in limbo: characters at the centre, others each on their own spot.
---@param id integer
---@param entity LuaEntity
---@return MapPosition
local function parking(id, entity)
  if entity.type == "character" then
    return {0, 0}
  end
  local slot = id % (SLOTS_PER_ROW * SLOTS_PER_ROW)
  local half = SLOTS_PER_ROW * SLOT_SPACING / 2
  return {(slot % SLOTS_PER_ROW) * SLOT_SPACING - half + 5, math.floor(slot / SLOTS_PER_ROW) * SLOT_SPACING - half + 5}
end

-- Moves `entity` to `position` on `surface` and returns it, or the clone that replaced it: units
-- cannot be teleported across surfaces ("only players, characters, cars, and spidertrons"), and
-- may refuse a crowded spot on their own surface, so they are cloned there and the original removed.
---@param entity LuaEntity
---@param position MapPosition
---@param surface LuaSurface
---@return LuaEntity
local function move(entity, position, surface)
  if not UNITS[entity.type] then
    entity.teleport(position, surface)
    return entity
  end
  if entity.surface == surface and entity.teleport(position) then
    return entity
  end
  local clone = entity.clone({position = position, surface = surface, create_build_effect_smoke = false})
  if not clone then
    return entity
  end
  entity.destroy()
  return clone
end

-- The characters riding along: the traveller itself, or a vehicle's driver and passenger. A remote
-- driver is a player, not a character, and stays in remote view.
---@param entity LuaEntity
---@return LuaEntity[]
local function crew(entity)
  if entity.type == "character" then
    return {entity}
  end
  local list = {}
  if VEHICLES[entity.type] then
    for _, rider in pairs({entity.get_driver(), entity.get_passenger()}) do
      if rider.object_name == "LuaEntity" and rider.type == "character" then
        list[#list + 1] = rider
      end
    end
  end
  return list
end

-- The players to give cutscenes: each controlling one of the riding characters.
---@param entity LuaEntity
---@return GateWatcher[]
local function watching(entity)
  local list = {}
  for _, character in pairs(crew(entity)) do
    local player = character.player
    if player and player.controller_type == defines.controllers.character then
      list[#list + 1] = {player = player.index, character = character}
    end
  end
  return list
end

---@param player LuaPlayer
---@param waypoint CutsceneWaypoint
---@param from MapPosition?
local function cutscene(player, waypoint, from)
  waypoint.transition_time = waypoint.transition_time or 1
  -- A cutscene starts at zoom 1 and the character controller does not keep the zoom it had, so the
  -- traveller's zoom is noted when its first cutscene starts and held through every shot after it.
  storage.travel_zoom = storage.travel_zoom or {}
  if player.controller_type == defines.controllers.character then
    storage.travel_zoom[player.index] = player.zoom
  end
  waypoint.zoom = waypoint.zoom or storage.travel_zoom[player.index]
  player.set_controller({type = defines.controllers.cutscene, waypoints = {waypoint}, start_position = from,
    final_transition_time = 0})
end

-- Ends the player's cutscene and makes sure it controls `character` again. A cutscene started from
-- another cutscene has no character to return to, which left the player a bodiless camera, so the
-- character is handed back explicitly rather than trusted to the cutscene.
---@param player LuaPlayer?
---@param character LuaEntity
local function leave_cutscene(player, character)
  if not (player and player.valid) then
    return
  end
  if player.controller_type == defines.controllers.cutscene then
    -- exit_cutscene raises on_cutscene_cancelled at once; the handler must not take our own exit for
    -- the player skipping the cutscene (it would finish the trip mid-way through arrive()).
    storage.leaving_cutscene = player.index
    player.exit_cutscene()
    storage.leaving_cutscene = nil
  end
  if character and character.valid and player.character ~= character then
    -- set_controller needs the player on the character's surface; a bodiless player whose character
    -- has already moved to the destination (as when skipping the departure cutscene, or riding with
    -- someone who did) is brought to the character first rather than pulling the character back.
    if character.surface ~= player.surface then
      player.teleport(character.position, character.surface)
    end
    player.set_controller({type = defines.controllers.character, character = character})
  end
  local zoom = storage.travel_zoom and storage.travel_zoom[player.index]
  if zoom and player.controller_type == defines.controllers.character then
    player.zoom = zoom
    storage.travel_zoom[player.index] = nil
  end
end

-- Shared with train riders (scripts/railway.lua), who wait in the same limbo and watch the same gates.
Transfer.LIMBO_SIZE = LIMBO_SIZE
Transfer.LIMBO = LIMBO
Transfer.leave_cutscene = leave_cutscene

-- Holds `player`'s camera on the veil of `gate` (an entity) for `ticks`, starting from `from`.
---@param player LuaPlayer
---@param gate LuaEntity
---@param ticks integer
---@param from MapPosition?
---@param transition integer?
function Transfer.watch_gate(player, gate, ticks, from, transition)
  local view = {gate.position.x + 1, gate.position.y + 1 + VIEW_Y}
  cutscene(player, {position = view, transition_time = transition or 1, time_to_wait = ticks + SLACK}, from or view)
end

---@param watchers GateWatcher[]
local function leave_all(watchers)
  for _, watcher in pairs(watchers) do
    leave_cutscene(game.players[watcher.player], watcher.character)
  end
end

-- Watchers whose player is still in a cutscene.
---@param watchers GateWatcher[]
---@return GateViewer[]
local function in_cutscene(watchers)
  local list = {}
  for _, watcher in pairs(watchers) do
    local player = game.get_player(watcher.player)
    if player and player.valid and watcher.character.valid and player.controller_type == defines.controllers.cutscene then
      list[#list + 1] = {player = player, character = watcher.character}
    end
  end
  return list
end

-- {light sprite, scale, vertical offset to the body}. At scale 1 the lights are 2 by 4 tiles
-- on foot and 4 by 4 otherwise. A Spidertron's body stands high on its legs.
local TALL_LIGHT = "bte-stargate-traveller-tall"
local HALO_SCALE = 2
---@param entity LuaEntity
---@return GateHalo
local function glow_shape(entity)
  local box = entity.prototype.selection_box
  local width, height = box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y
  if entity.type == "character" then
    return {TALL_LIGHT, math.max(0.6, height * 0.5) * HALO_SCALE, -1}
  end
  local size = math.max(width, height)
  local scale = size * 0.45 + 0.2
  local lift = (box.left_top.y + box.right_bottom.y) / 2
  if VEHICLES[entity.type] then
    scale = scale * HALO_SCALE
  end
  if entity.type == "spider-vehicle" then
    scale, lift = scale * 1.5, lift - 1.5
  end
  return {"bte-stargate-traveller-round", scale, lift}
end

-- The additive flash shows by day as well as at night. Its square frames start at the peak and
-- fade over 72 ticks. Match the light's aspect ratio, with room for a soft fringe on foot.
local SPLASH_FRAMES = 12
local SPLASH_TICKS = 72
local PERSON_FRINGE = 1.25
---@param shape GateHalo
---@param surface LuaSurface
---@param position MapPosition
local function splash(shape, surface, position)
  local speed = SPLASH_FRAMES / SPLASH_TICKS
  local tall = shape[1] == TALL_LIGHT
  local scale = shape[2] * (tall and PERSON_FRINGE or 1)
  rendering.draw_animation({
    animation = "bte-stargate-traveller-splash", target = position, surface = surface,
    -- Over the veil's front part (elevated-higher-object), which would dim it.
    render_layer = "explosion", x_scale = tall and scale / 2 or scale, y_scale = scale,
    -- Factorio advances before drawing. Start half a tick early so the last of the 72 draws
    -- stays just short of wrapping to the bright first frame, even with fractional speeds.
    animation_speed = speed, animation_frame = -speed / 2,
    time_to_live = SPLASH_TICKS
  })
end

-- The glow fading on `target` (an entity, followed, or a position) over FADE_TICKS.
---@param shape GateHalo
---@param surface LuaSurface
---@param target MapPosition|LuaEntity
local function fade(shape, surface, target)
  local sprite, scale = shape[1], shape[2]
  for _, ticks in pairs(FADE_TICKS) do
    rendering.draw_light({sprite = sprite, scale = scale, intensity = FADE_INTENSITY, color = CYAN,
      surface = surface, target = target, time_to_live = ticks})
  end
end

-- A player driving a tank or spidertron remotely is put out of it as it enters: otherwise the remote
-- camera and controls followed the vehicle into dark limbo. Its view stays where it was, but movement
-- keys still held from driving then pan it. Nothing tried kept them from it without a visible cost:
-- remote view accepts no cutscene, pinning the view back each tick looked jumpy, and seating the
-- player in a hidden frozen vehicle shows the game's enter and leave vehicle messages.
---@param entity LuaEntity
local function release_remote(entity)
  local driver = entity.get_driver()
  if not (driver and driver.object_name == "LuaPlayer") then
    return
  end
  local position, surface = driver.position, driver.surface
  entity.set_driver(nil)
  if driver.valid and driver.controller_type == defines.controllers.remote then
    driver.set_controller({type = defines.controllers.remote, position = position, surface = surface})
  end
end

-- Whether `entity` may exist on `surface`: teleport ignores surface conditions, so a car would
-- otherwise reach a space platform.
---@param entity LuaEntity
---@param surface LuaSurface
---@return boolean
local function allowed(entity, surface)
  for _, condition in pairs(entity.prototype.surface_conditions or {}) do
    local value = surface.get_property(condition.property)
    if (condition.min and value < condition.min) or (condition.max and value > condition.max) then
      return false
    end
  end
  return true
end

-- Whether `entity` may be sent through `record`'s gate: not while it is still leaving that gate after
-- arriving there. It is only asked while the traveller is in the portal, so each refusal renews the
-- hold, which then runs out ARRIVED_TICKS after the traveller has left the portal. A traveller
-- standing still where it came out stays put; it must step out and back in to travel again. Other
-- gates are never held. Entries saved before the hold named its gate were plain ticks; they are
-- treated as expired.
---@param entity LuaEntity
---@param record {entity:{unit_number:integer}}
---@return boolean
function Transfer.can_enter(entity, record)
  local arrived = storage.arrived
  local hold = arrived and entity.unit_number and arrived[entity.unit_number]
  if not hold then
    return true
  end
  if type(hold) == "table" and game.tick < hold.until_tick then
    if hold.gate ~= record.entity.unit_number then
      return true
    end
    hold.until_tick = game.tick + ARRIVED_TICKS
    return false
  end
  arrived[entity.unit_number] = nil
  return true
end

-- Holds an arriving traveller at `gate` (the entity it came out of) for ARRIVED_TICKS.
---@param entity LuaEntity
---@param gate LuaEntity
function Transfer.mark_arrived(entity, gate)
  storage.arrived = storage.arrived or {}
  for unit_number, hold in pairs(storage.arrived) do
    if type(hold) ~= "table" or hold.until_tick <= game.tick then
      storage.arrived[unit_number] = nil
    end
  end
  if entity.unit_number then
    storage.arrived[entity.unit_number] = {gate = gate.unit_number, until_tick = game.tick + ARRIVED_TICKS}
  end
end

local stop

---@param entity LuaEntity
local function stop_exits_for(entity)
  if not (storage.exits and next(storage.exits)) then
    return
  end
  local riders = {}
  for _, character in pairs(crew(entity)) do
    riders[character] = true
  end
  for id, exit in pairs(storage.exits) do
    local match = exit.entity == entity
    if not match and exit.watchers then
      for _, watcher in pairs(exit.watchers) do
        if riders[watcher.character] then
          match = true
          break
        end
      end
    end
    if match then
      stop(id, exit)
    end
  end
end

-- Use the traveller's type at both ends, including for trips saved before the two-layer mix.
-- The receiver is the departure surface or a player listening at the destination.
---@param receiver LuaSurface|LuaPlayer
---@param entity LuaEntity
---@param position MapPosition?
local function play_crossing(receiver, entity, position)
  local splash = entity.type == "character" and "bte-stargate-person" or "bte-stargate-vehicle"
  receiver.play_sound({path = splash, position = position})
  receiver.play_sound({path = "bte-stargate-traveller", position = position})
end

-- Tells the traveler's players why they stay, at most once in NOTICE_TICKS each, as the gate asks
-- again on every scan.
local NOTICE_TICKS = 90
---@param entity LuaEntity
---@param message LocalisedString
local function notify(entity, message)
  storage.travel_notices = storage.travel_notices or {}
  for _, watcher in pairs(watching(entity)) do
    if game.tick >= (storage.travel_notices[watcher.player] or 0) then
      storage.travel_notices[watcher.player] = game.tick + NOTICE_TICKS
      game.players[watcher.player].create_local_flying_text({text = message, position = entity.position})
    end
  end
end

-- Takes the traveler's cost from the sending gate. Without enough energy the connection closes and
-- the traveler stays, or, with the wait setting on, the traveler stays until there is enough.
---@param entity LuaEntity
---@param record StargateRecord
---@param partner StargateRecord
---@return boolean
local function pay(entity, record, partner)
  local cost = TravelCost.quote(record, partner, entity)
  if cost <= 0 then return true end
  if TravelCost.waits() and not Gate.affords(record, cost) then
    local impossible = cost > Gate.travel_limit()
    notify(entity, {"bte-stargate-gui." .. (impossible and "travel-too-heavy" or "travel-wait"), math.ceil(cost / 1e6),
      math.floor(Gate.travel_limit() / 1e6)})
    return false
  end
  if Gate.spend(record, cost) then return true end
  notify(entity, {"bte-stargate-gui.travel-failed", math.ceil(cost / 1e6)})
  Gate.overdraw(record)
  return false
end

---@param entity LuaEntity
---@param record StargateRecord
function Transfer.start(entity, record)
  Transfer.init_storage()
  if not Transfer.can_enter(entity, record) then
    return
  end
  local partner = Gate.partner(record)
  if not partner or not allowed(entity, partner.entity.surface) then return end
  -- An earlier traveler of the same scan may have closed the connection.
  if not Gate.is_open(record) or not pay(entity, record, partner) then return end
  -- End any arrival run-out still driving this traveller, handing riders back to their characters
  -- before `watching` starts the next gate's departure cutscene.
  stop_exits_for(entity)
  local id = storage.next_transfer
  storage.next_transfer = id + 1
  local surface, gate = record.entity.surface, record.entity.position
  local shape = glow_shape(entity)
  local position = entity.position
  local y = entity.type == "character" and Gate.entry_glow_y(record, position) or position.y
  local body = {position.x, y + shape[3]}
  splash(shape, surface, body)
  fade(shape, surface, body)
  play_crossing(surface, entity, {gate.x + 1, gate.y + 1})
  local watchers = watching(entity)
  for _, watcher in pairs(watchers) do
    cutscene(game.players[watcher.player], {position = {gate.x + 1, gate.y + 1 + VIEW_Y}, transition_time = 20,
      time_to_wait = Gate.TRAVEL_TICKS + SLACK}, entity.position)
  end
  if entity.type == "spider-vehicle" then
    -- Its waypoints are positions on the surface it leaves.
    entity.autopilot_destination = nil
    entity.follow_target = nil
  end
  if VEHICLES[entity.type] then
    release_remote(entity)
  end
  local origin = {surface = surface.index, position = entity.position}
  entity = move(entity, parking(id, entity), limbo())
  if entity.type ~= "character" then
    entity.disabled_by_script = true
  end
  local shielded = Transfer.shield(entity)
  record.outgoing = (record.outgoing or 0) + 1
  Gate.hold(partner)
  Gate.enter(record, partner)
  storage.transfers[id] = {
    entity = entity, watchers = watchers, from = record.entity.unit_number,
    to = partner.unit_number, start = game.tick, shape = shape, due = game.tick + Gate.TRAVEL_TICKS,
    switch = game.tick + Gate.CUT_TICKS,
    origin = origin, dx = origin.position.x - gate.x - 1, shielded = shielded
  }
end

---@param entity LuaEntity?
---@param excluded integer?
---@return LuaSurface?,MapPosition?,LuaEntity?,boolean?
local function fallback_landing(entity, excluded)
  local force = entity and entity.valid and entity.force or game.forces["player"]
  local name = entity and entity.valid and entity.name or "character"
  local candidates = Destinations.surfaces(force)
  if game.surfaces["nauvis"] then table.insert(candidates, 1, game.surfaces["nauvis"]) end
  for _, candidate in ipairs(candidates) do
    if candidate.valid and candidate.index ~= excluded then
      local spawn = force.get_spawn_position(candidate)
      return candidate, candidate.find_non_colliding_position(name, spawn, 32, 0.5) or spawn, nil, false
    end
  end
  for _, candidate in pairs(game.surfaces) do
    if candidate.valid and candidate.name ~= LIMBO and candidate.index ~= excluded then
      return candidate, {x = 0, y = 0}, nil, false
    end
  end
end

-- An interrupted train makes one uncontrolled jump for the whole queue, even without a powered
-- sender. Its riders leave the train together, so they share a landing instead of rolling one each.
---@param entity LuaEntity
---@param excluded integer?
---@return LuaSurface?,MapPosition?,LuaEntity?,boolean?
function Transfer.emergency_landing(entity, excluded)
  local rider = entity.type == "character"
  local surface, point = Destinations.pick(entity.force, rider and entity.name or "character", excluded)
  if not surface then return fallback_landing(rider and entity or nil, excluded) end
  if rider then
    local shape = glow_shape(entity)
    ---@cast point -nil
    splash(shape, surface, {point.x, point.y + shape[3]})
    fade(shape, surface, point)
    play_crossing(surface, entity, point)
  end
  return surface, point
end

-- Honour an old save's pending random jump. New departures always have a fixed partner. The last value
-- is true when something stands at the position and there is no free spot near it.
---@param transfer GateTransit
---@return LuaSurface?,MapPosition?,LuaEntity?,boolean?
local function landing(transfer)
  local name = transfer.entity.valid and transfer.entity.name or "character"
  local random = transfer.random and game.get_surface(transfer.random.surface)
  if random and random.valid then
    local position = transfer.random.position
    local found = random.find_non_colliding_position(name, position, 16, 0.5)
    if found then
      return random, found, nil, false
    end
  end
  local target = Gate.get(transfer.to)
  if target then
    -- It went in facing north and comes out facing south: its left hand is now on the other side.
    local surface, position, ok = Gate.arrival(target, name, -(transfer.dx or 0))
    return surface, position, target.entity, not ok
  end
  local source = Gate.get(transfer.from)
  if source then
    -- Back out of the gate it went into, at the same spot.
    local surface, position, ok = Gate.arrival(source, name, transfer.dx)
    return surface, position, source.entity, not ok
  end
  local origin = game.get_surface(transfer.origin.surface)
  if origin and origin.valid then
    local position = transfer.origin.position
    return origin, origin.find_non_colliding_position(name, position, 16, 0.5) or position, nil, false
  end
  return fallback_landing(transfer.entity)
end

-- Light the landing point in the final second, independently of the camera cut.
---@param transfer GateTransit
local function arrive(transfer)
  -- Transfers saved before the glow still hold the old ripple animation.
  if transfer.passage and transfer.passage.valid then
    transfer.passage.destroy()
  end
  transfer.arriving = game.tick
  local surface, position, gate = landing(transfer)
  -- A successful landing returns both a surface and a position.
  ---@cast position -nil
  if not surface then
    return
  end
  local shape = transfer.shape or (transfer.entity.valid and glow_shape(transfer.entity))
  if shape then
    transfer.shape = shape
    transfer.passage = rendering.draw_light({sprite = shape[1], scale = shape[2], intensity = ARRIVAL_INTENSITY,
      color = CYAN, surface = surface, target = {position.x, position.y + shape[3]}, time_to_live = ARRIVAL_TICKS})
  end
  transfer.sound = {surface = surface.index, position = gate and {gate.position.x + 1, gate.position.y + 1} or position}
end

---@param id integer
---@param transfer GateTransit
---@param watchers GateViewer[]
local function show_arrival(id, transfer, watchers)
  if #watchers == 0 then return end
  local surface, position, gate = landing(transfer)
  -- A successful landing returns both a surface and a position.
  ---@cast position -nil
  if not surface then return end
  if transfer.entity.valid and #watchers > 0 then
    -- A cutscene shows the surface its player is on, so in one tick (no frame is drawn in between) the
    -- traveller moves to the arrival surface, the players leave their departure cutscenes and join
    -- their characters there, the arrival cutscenes start, and the traveller returns to limbo. Only
    -- characters and vehicles have watchers, so the traveller is never replaced by a clone here.
    transfer.entity.teleport(position, surface)
    for _, watcher in pairs(watchers) do
      leave_cutscene(watcher.player, watcher.character)
    end
    local view = gate and {gate.position.x + 1, gate.position.y + 1 + VIEW_Y} or position
    for _, watcher in pairs(watchers) do
      cutscene(watcher.player, {position = view, transition_time = 1, time_to_wait = Gate.TRAVEL_TICKS + SLACK}, view)
    end
    transfer.entity.teleport(parking(id, transfer.entity), limbo())
  end
end

-- Plays the arrival sound at the arrival point to everyone on its surface, and straight to the travellers.
---@param transfer GateTransit
local function sound_arrival(transfer)
  local sound = transfer.sound
  transfer.sound = nil
  ---@cast sound -nil
  local surface = game.get_surface(sound.surface)
  if not surface then
    return
  end
  local travelling = {}
  for _, watcher in pairs(transfer.watchers) do
    travelling[watcher.player] = true
  end
  for _, player in pairs(game.connected_players) do
    if travelling[player.index] then
      -- The traveller hears it at full volume wherever its camera is.
      play_crossing(player, transfer.entity)
    elseif player.surface == surface then
      play_crossing(player, transfer.entity, sound.position)
    end
  end
end

-- Sends the traveller EXIT_DISTANCE tiles south. Characters and cars are moved by update() each tick
-- (the returned exit); a spidertron and a unit are given a destination once.
---@param entity LuaEntity
---@return {entity:LuaEntity,until_y:number,until_tick:integer,watchers:GateWatcher[]?}?
local function run_out(entity)
  local target = {x = entity.position.x, y = entity.position.y + EXIT_DISTANCE}
  if entity.type == "spider-vehicle" then
    entity.autopilot_destination = target
    return nil
  elseif UNITS[entity.type] then
    entity.commandable.set_command({type = defines.command.go_to_location, destination = target, radius = 1,
      distraction = defines.distraction.by_enemy})
    return nil
  elseif entity.type == "car" then
    entity.orientation = SOUTH
  end
  return {entity = entity, until_y = target.y, until_tick = game.tick + EXIT_TICKS}
end

-- What can stand in front of a gate. Nothing can be built there.
local OBSTACLES = {"character", "car", "spider-vehicle", "unit", "spider-unit", "locomotive", "cargo-wagon",
  "fluid-wagon", "artillery-wagon", "infinity-cargo-wagon"}

---@param a LuaEntity
---@param b LuaEntity
---@return boolean
local function collide(a, b)
  for _, side in pairs({a, b}) do
    if side.type == "character" and side.is_flying then return false end
  end
  local mask, other = a.prototype.collision_mask, b.prototype.collision_mask
  -- Biters and other units pass through each other.
  if mask.not_colliding_with_itself and other.not_colliding_with_itself then return false end
  for layer in pairs(mask.layers) do
    if other.layers[layer] then return true end
  end
  return false
end

-- What `entity` would collide with in `area` of `surface`, itself left out. Also used for carriages.
---@param entity LuaEntity
---@param surface LuaSurface
---@param area BoundingBox
---@return LuaEntity[]
function Transfer.in_the_way(entity, surface, area)
  local list = {}
  for _, other in pairs(surface.find_entities_filtered({type = OBSTACLES, area = area})) do
    if other ~= entity and collide(entity, other) then list[#list + 1] = other end
  end
  return list
end

-- The force to credit for harm to `victim`. Factorio raises no alert for what a force destroys itself,
-- so between two of the same force it is the neutral one.
---@param victim LuaEntity
---@param force LuaForce
---@return ForceID
local function blame(victim, force)
  return victim.force == force and "neutral" or force
end

-- `entity` has come out on top of something, with no free spot nearby. Each side hits the other with an
-- impact as strong as its own health, until one of them is gone: the game's resistances, armor, and
-- shields decide which. Returns whether `entity` survived.
---@param entity LuaEntity
---@return boolean
local function crush(entity)
  if entity.type == "car" then entity.orientation = SOUTH end
  for _, other in pairs(Transfer.in_the_way(entity, entity.surface, entity.bounding_box)) do
    if not entity.valid then return false end
    if other.valid then
      for _ = 1, 50 do
        if not other.destructible then break end
        local force, blow, answer = other.force, entity.health, other.health
        ---@cast blow -nil
        ---@cast answer -nil
        other.damage(blow, blame(other, entity.force), "impact", entity, entity)
        local culprit = blame(entity, force)
        if other.valid then entity.damage(answer, culprit, "impact", other, other) else entity.damage(answer, culprit, "impact") end
        if not (entity.valid and other.valid) then break end
      end
      if entity.valid and other.valid and entity.destructible then entity.die(blame(entity, other.force), other) end
    end
  end
  return entity.valid
end

---@param id integer
---@param transfer GateTransit
local function finish(id, transfer)
  if transfer.passage and transfer.passage.valid then
    transfer.passage.destroy()
  end
  storage.transfers[id] = nil
  local source, target = Gate.get(transfer.from), Gate.get(transfer.to)
  if source then source.outgoing = (source.outgoing or 1) > 1 and source.outgoing - 1 or nil end
  if transfer.to then Gate.end_receive(transfer.to) end
  local entity = transfer.entity
  if not entity.valid then
    if target then Gate.leave(target, false) end
    leave_all(transfer.watchers)
    return
  end
  if transfer.sound then
    sound_arrival(transfer)
  end
  local watchers = in_cutscene(transfer.watchers)
  local surface, position, gate, crowded = landing(transfer)
  -- A successful landing returns both a surface and a position.
  ---@cast position -nil
  if target then Gate.leave(target, gate == target.entity) end
  if source and gate == source.entity then source.crossed = game.tick end
  if not surface then
    leave_all(transfer.watchers)
    return
  end
  entity = move(entity, position, surface)
  if entity.type ~= "character" then
    entity.disabled_by_script = false
  end
  if transfer.shielded then entity.destructible = true end
  local shape = transfer.shape or glow_shape(entity)
  splash(shape, surface, {entity.position.x, entity.position.y + shape[3]})
  fade(shape, surface, {entity = entity, offset = {0, shape[3]}})
  if crowded then
    -- Players must control their characters again before one can die.
    leave_all(transfer.watchers)
    if not crush(entity) then return end
  end
  if not gate then
    -- Nowhere to run out of.
    leave_all(transfer.watchers)
    return
  end
  Transfer.mark_arrived(entity, gate)
  local exit = run_out(entity)
  if #watchers > 0 then
    -- Back to the characters, now at the far gate, then straight into cutscenes that follow the traveller.
    exit = exit or {entity = entity, until_y = entity.position.y + EXIT_DISTANCE, until_tick = game.tick + EXIT_TICKS}
    exit.watchers = {}
    for _, watcher in pairs(watchers) do
      leave_cutscene(watcher.player, watcher.character)
      cutscene(watcher.player, {target = entity, transition_time = 1, time_to_wait = EXIT_TICKS + SLACK}, entity.position)
      exit.watchers[#exit.watchers + 1] = {player = watcher.player.index, character = watcher.character}
    end
  end
  if exit then
    storage.exits[id] = exit
  end
end

---@param id integer
---@param exit {entity:LuaEntity,watchers:GateWatcher[]?}
stop = function(id, exit)
  storage.exits[id] = nil
  if exit.entity.valid and exit.entity.type == "character" then
    exit.entity.walking_state = {walking = false, direction = defines.direction.south}
  end
  leave_all(exit.watchers or {})
end

-- Slows an empty car or tank that has finished its run out. It never speeds one up, so an obstacle still
-- stops it, and a driver takes over at once.
---@param id integer
---@param entity LuaEntity
local function coast(id, entity)
  if entity.valid and not entity.get_driver() then
    entity.speed = math.max(0, entity.speed - COAST_BRAKE)
    if entity.speed > 0 then return end
  end
  storage.exits[id] = nil
end

function Transfer.update()
  local tick = game.tick
  for id, transfer in pairs(storage.transfers) do
    -- A pre-upgrade trip retains its original 128 + 64 tick schedule.
    local due = transfer.due or transfer.start + 192
    if not transfer.viewed and tick >= (transfer.switch or transfer.start + 128) then
      transfer.viewed = true
      show_arrival(id, transfer, in_cutscene(transfer.watchers))
    end
    if not transfer.arriving and tick >= due - ARRIVAL_TICKS then arrive(transfer) end
    if tick >= due then finish(id, transfer) end
  end
  for id, exit in pairs(storage.exits) do
    local entity = exit.entity
    if exit.coasting then
      coast(id, entity)
    elseif entity.valid and entity.type == "car" and entity.position.y >= exit.until_y and not entity.get_driver() then
      leave_all(exit.watchers or {})
      exit.coasting = true
    elseif not entity.valid or entity.position.y >= exit.until_y or tick >= exit.until_tick then
      stop(id, exit)
    elseif entity.type == "character" then
      entity.walking_state = {walking = true, direction = defines.direction.south}
    elseif entity.type == "car" then
      entity.speed = DRIVE_SPEED
    end
  end
end

---@param watchers GateWatcher[]
---@param index integer
---@return GateWatcher?
local function watched_by(watchers, index)
  for _, watcher in pairs(watchers or {}) do
    if watcher.player == index then
      return watcher
    end
  end
end

-- Reattach a skipped viewer to the arrival shot without moving anyone out of limbo early.
---@param event EventData.on_cutscene_cancelled|EventData.on_cutscene_finished
function Transfer.on_cutscene_cancelled(event)
  if storage.leaving_cutscene == event.player_index then
    return
  end
  local player = game.get_player(event.player_index)
  for id, transfer in pairs(storage.transfers or {}) do
    local watcher = watched_by(transfer.watchers, event.player_index)
    if watcher then
      ---@cast player -nil
      show_arrival(id, transfer, {{player = player, character = watcher.character}})
      return
    end
  end
  for id, exit in pairs(storage.exits or {}) do
    if watched_by(exit.watchers, event.player_index) then
      stop(id, exit)
      return
    end
  end
  -- A character left in limbo with no trip to finish (it should not happen) is put back at its
  -- force's spawn rather than stranded.
  local character = player and player.character
  if character and character.surface.name == LIMBO then
    local surface, position = fallback_landing(character)
    if surface and position then
      local body = character.vehicle or character
      body.teleport(surface.find_non_colliding_position(body.name, position, 20, 0.5) or position, surface)
      body.destructible = true
    end
  end
end

-- A player returning from remote view also waits for the scheduled landing.
---@param event EventData.on_player_controller_changed
function Transfer.on_controller_changed(event)
  if storage.leaving_cutscene == event.player_index then
    return
  end
  local player = game.get_player(event.player_index)
  if not (player and player.valid and player.controller_type == defines.controllers.character) then
    return
  end
  local character = player.character
  if not (character and character.valid and character.surface.name == LIMBO) then
    return
  end
  for id, transfer in pairs(storage.transfers or {}) do
    if transfer.entity == character or character.vehicle == transfer.entity then
      if not watched_by(transfer.watchers, player.index) then
        transfer.watchers[#transfer.watchers + 1] = {player = player.index, character = character}
      end
      show_arrival(id, transfer, {{player = player, character = character}})
      return
    end
  end
  local surface, position = fallback_landing(character)
  if surface and position then
    local body = character.vehicle or character
    body.teleport(surface.find_non_colliding_position(body.name, position, 20, 0.5) or position, surface)
    body.destructible = true
  end
end

return Transfer
