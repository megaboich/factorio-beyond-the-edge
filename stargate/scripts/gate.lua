-- A pair shares one link from activation through shutdown. Only powered senders have
-- record.enabled, and only record.open allows departures. A passive receiver may have no
-- veil at all between trips. Each end retains its own bank, cooldown and traffic counters.
local Destinations = require("scripts.destinations")
local PowerBank = require("scripts.power_bank")
local Routes = require("scripts.routes")
local Progression = require("scripts.progression")
local Circuits = require("scripts.circuits")
local Hazards = require("scripts.hazards")

-- LuaLS annotations for saved gate state (see docs/testing.md). Factorio treats them
-- as comments. A finished gate always has a unit number, unlike some other entities.
---@alias GateLayout 'single'|'left'|'right'

---@alias GateSettings table<string, boolean>

---@alias GateBuildEvent {entity:LuaEntity, player_index:integer?, robot:LuaEntity?}

---@alias GateRemoval fun(id:integer,record:StargateRecord,deleting_surface:integer?)

---@class GateBank : PowerBankState
---@field decay_from integer?

---@class GatePower
---@field capacity number
---@field charge_rate number
---@field refill number
---@field upkeep number
---@field discharge_ticks integer
---@field receive_hold_ticks integer

---@class LegacyGateRecord : StargateRecord
---@field charge number?
---@field request number?
---@field step number?
---@field applied number?
---@field received number?
---@field hold_until integer?
---@field charge_tick integer?
---@field signals table<string|integer,SignalID|false|LuaEntity>?
---@field outputs table<string,boolean>?
---@field output LuaEntity?
---@field section LuaLogisticSection?
---@field sent_signals table<string,SignalID>?
---@field sent_counts table<string,integer>?

---@class StargateEntity : LuaEntity
---@field unit_number integer

---@class GateLamps
---@field tint string The color the lamps show or turn to, a key of LAMP_TINTS.
---@field shown number[] Their color now.
---@field lit boolean?
---@field from number[]? The color a running fade started from.
---@field at integer? The tick it started.

---@class StargateRecord
---@field entity StargateEntity
---@field unit_number integer Factorio's entity ID, used as the key in storage.gates.
---@field id integer Public address shown in the gate window and on the circuit network.
---@field name string
---@field surface LuaSurface
---@field cx number
---@field cy number
---@field center MapPosition.struct
---@field search_filter EntitySearchFilters?
---@field count_filter EntitySearchFilters?
---@field can_freeze boolean?
---@field partner integer? Selected destination unit number, independent of the active link.
---@field link StargateLink? Shared between the sending and receiving gate.
---@field enabled boolean
---@field open boolean
---@field passive boolean?
---@field receiving 'forming'|'steady'|'closing'|nil
---@field receive_until integer?
---@field incoming integer? Active inbound trips, counting each train once.
---@field inbound integer? Objects in transit, counting each carriage separately.
---@field outgoing integer?
---@field crossed integer? Tick of the last local crossing.
---@field last_shutdown {reason: string, seconds: integer}?
---@field keep_charged boolean?
---@field bank GateBank
---@field flow {tick: integer, upkeep: number, charging: number, leak: number}?
---@field console LuaEntity?
---@field console_incoming LuaEntity? Placed while something is on its way here.
---@field lamps GateLamps?
---@field duplex boolean?
---@field auto_duplex boolean?
---@field railway GateLayout?
---@field rail_layout integer?
---@field rails LuaEntity[]?
---@field station LuaEntity?
---@field rail_signals LuaEntity[]? Owned by Railway.
---@field activate CircuitCondition?
---@field deactivate CircuitCondition?
---@field stop boolean?
---@field address_on boolean?
---@field read_on boolean?
---@field circuit_signals table<string, SignalID|false> Owned by Circuits. False means cleared.
---@field publisher CircuitPublisher?
---@field cool_until integer?
---@field cooldown integer?
---@field ignite_at integer?
---@field discharge_tick integer?
---@field discharge_until integer?
---@field veil_from integer?
---@field shown integer?
---@field address integer?
---@field slots_needed integer?
---@field activate_on boolean?
---@field deactivate_on boolean?
---@field start boolean?
---@field wired boolean?
---@field ready boolean?
---@field offgrid boolean?
---@field starved_from integer? Since when a charging gate has received nothing.
---@field frozen boolean?
---@field upkeep_ramping boolean?
---@field capacitor_idle boolean?
---@field entry_open boolean?
---@field capacitor LuaEntity?
---@field body LuaEntity?
---@field lights LuaEntity?
---@field lights_high LuaEntity?
---@field top LuaEntity?
---@field devices LuaEntity?
---@field veil LuaEntity?
---@field veil_top LuaEntity?
---@field tracks LuaEntity?
---@field frost LuaEntity?
---@field edge_rail LuaEntity?
---@field arrive_rail LuaEntity?
---@field entry_control LuaEntity?
---@field exit_signal LuaEntity?
---@field train_block LuaEntity?
---@field veil_light LuaRenderObject?
---@field map LuaRenderObject?
---@field veil_fx LuaRenderObject[]?
---@field lights_state integer?
---@field arrive_direction defines.rail_direction?
---@field depart_filter EntitySearchFilters?
---@field depart_edge_y number?
---@field barriers table<string,LuaEntity?>?
---@field next_arc_tick integer?
---@field last_arc_tick integer?
---@field last_arc_pair integer?
---@field older_arc_pair integer?
---@field peak_refresh integer?
---@field peak_stage integer?
---@field arc_double boolean?
---@field charge_arc LuaEntity?
---@field charge_segments GateArcEffect[]?
---@field prior_charge_segments GateArcEffect[]?

---@class StargateLink
---@field from integer
---@field to integer
---@field duplex boolean?
---@field ignition integer?
---@field opened integer?
---@field limit integer? Duration in ticks; nil for unlimited operation.

local Gate = {}
local ChargeArcs = require("scripts.charge_arcs")

local GATE = "bte-stargate"
local EXPERIMENTAL_TECH = "bte-stargate-experimental-gates"
local RAIL_TECH = "bte-stargate-rail-transit"
-- The building's centre is one tile south-east of its position (prototypes/entities.lua).
local CENTER = 1
-- The ring stands this far south of the centre (tools/sprites/lib/stargate-parts.js, RING_Z).
-- Invisible blocks (prototypes/entities.lua, BARRIERS below) cover only the machinery: the west and
-- east strips from PORTAL_HALF_WIDTH out, and the two front corners' cabinet and rack. Characters walk
-- anywhere else, through the ring and behind it, and vehicles go everywhere. A traveller is in the
-- portal, from either side, when its centre lies within PORTAL_HALF_WIDTH of the centre line (the
-- whole gap between the side blocks, so neither people nor vehicles hugging the side slip past) and
-- from PORTAL_BACK to PORTAL_FRONT about the ring's plane. The zone is 2.5 tiles deep, more than a
-- fast car on refined concrete covers between two checks (TRANSFER_TICKS).
local RING_Z = 2
local PORTAL_HALF_WIDTH = 3
local PORTAL_BACK = -1
local PORTAL_FRONT = 1.5
-- Travellers come out with their centre ARRIVAL_DY tiles south of the ring's plane,
-- inside the portal zone (Transfer.can_enter keeps the gate from sending them straight back), and as
-- far to the side as they went in, even onto the rails of a station gate: trains are meant to be dangerous.
local ARRIVAL_DY = 0.5
-- How far an occupied spot may shift them. Beyond that they crash into what stands there (transfer.lua, crush).
local ARRIVAL_SHIFT = 3
-- Each block's prototype and centre, in tiles from the building's centre.
local BARRIERS = {
  west = {"bte-stargate-side-block", -4.975, -1.675},
  east = {"bte-stargate-side-block", 4.975, -1.675},
  cabinet = {"bte-stargate-cabinet-block", -5.4, 6.1},
  rack = {"bte-stargate-rack-block", 5.4, 5.65}
}
local CAPACITOR = "bte-stargate-capacitor"
local BODY = "bte-stargate-body"
-- The status lamps: cyan ready or open, red alarm, and yellow while the gate starts up. entity.color
-- tints the white sheets of the body, the top, and the devices, and turns to a new color over LAMP_FADE_TICKS.
local LAMP_TINTS = {cyan = {47, 210, 255}, red = {255, 42, 26}, yellow = {255, 196, 32}}
local LAMP_FADE_TICKS = 60
-- How often a fade is painted (control.lua).
Gate.LAMP_TICKS = 5
-- The console's screens, tinted while the gate is linked (prototypes/entities.lua): green on the
-- sending gate, red on the receiving gate, and cyan on both ends of a two-way link. Any colour
-- works; entity.color tints the white sheet at runtime.
local CONSOLE = "bte-stargate-console"
local CONSOLE_TINTS = {sending = {0.25, 1, 0.3}, receiving = {1, 0.16, 0.1}, duplex = {0.18, 0.82, 1}}
local CONSOLE_CODES = {sending = 1, receiving = 2, duplex = 3}
-- Blinks orange over part of the console while something is on its way here.
local CONSOLE_INCOMING = "bte-stargate-console-incoming"
local TOP = "bte-stargate-top"
-- The devices in the north corners, sorted with other entities by position (prototypes/entities.lua).
local DEVICES, DEVICES_Y = "bte-stargate-devices", -6.5
-- The veil's back part, under every entity, and its front part over them all (prototypes/entities.lua).
local VEIL = {veil = "bte-stargate-veil", veil_top = "bte-stargate-veil-top"}
-- The open veil's loop (prototypes/entities.lua): VEIL_FRAMES frames every VEIL_TICKS ticks, one
-- companion variation per starting frame.
local VEIL_FRAMES, VEIL_TICKS = 48, 192
-- The open veil's cyan light on its surroundings, centred where the veil's middle is drawn: the
-- ring's centre stands 2.8 tiles high on the ring's line, about 1.6 tiles up on screen.
local VEIL_LIGHT = {sprite = "utility/light_medium", scale = 5, intensity = 0.55, color = {0.2, 0.8, 1}}
local VEIL_LIGHT_UP = 1.6
-- The final three frames already show the open veil. Its surroundings must match too.
local VEIL_LIGHT_STEADY = 180
-- The gate's power (prototypes/entities.lua): the store's capacity, the open portal's upkeep
-- (1 GW), and the most a closed gate charges at (charge_rate) or an open one refills at beyond its
-- upkeep (refill), both on top of the leak: 1.05 GW while charging, 1.25 GW while open and refilling.
-- Cached: reading `data` converts the whole prototype table to Lua on every call, and the power is
-- read for every gate every tick. Prototypes cannot change while a save runs, and the cache is a
-- module local rebuilt with the script on every load.
local power_data
---@return GatePower
local function power()
  power_data = power_data or prototypes.mod_data["bte-stargate-power"].data
  return power_data
end
---@return number
local function capacity()
  return power().capacity
end
-- A capacitor this close to its size counts as full, against rounding in the energy network.
local FULL = 0.999
Gate.TRANSFER_TICKS = 3

-- What can travel: characters on foot, cars and tanks (car), spidertrons (spider-vehicle), and
-- biters, spitters, and pentapods (unit, spider-unit) of any force.
local TRAVELLERS = {"character", "car", "spider-vehicle", "unit", "spider-unit"}

function Gate.init_storage()
  storage.gates = storage.gates or {}
  storage.active_gates = storage.active_gates or {}
  storage.next_address = storage.next_address or 1
  storage.addresses = storage.addresses or {}
  storage.links = storage.links or {}
  storage.receivers = storage.receivers or {}
end

-- Gates whose power bank needs per-tick work (charging, refilling, or leaking down). Built lazily
-- if missing so existing saves reloaded without a version bump migrate on their first tick.
---@return table<integer,StargateRecord>
local function active_gates()
  local active = storage.active_gates
  if not active then
    active = {}
    for id, record in pairs(storage.gates or {}) do
      if record.entity.valid then
        active[id] = record
      end
    end
    storage.active_gates = active
  end
  return active
end

---@param record StargateRecord?
local function wake(record)
  if record and record.entity and record.entity.valid then
    active_gates()[record.entity.unit_number] = record
  end
end

-- A new gate's name: its planet and the lowest number no gate or train stop on that surface uses
-- ("Nauvis gate 1"), so station gates start with the unique names dispatchers need.
---@param surface LuaSurface
---@return string
local function default_name(surface)
  local planet = (surface.name:gsub("[-_]", " "):gsub("^%l", string.upper))
  local taken = {}
  for _, record in pairs(storage.gates) do
    if record.entity.valid and record.entity.surface == surface then
      taken[record.name] = true
    end
  end
  for _, stop in pairs(game.train_manager.get_train_stops({surface = surface})) do
    taken[stop.backer_name] = true
  end
  local index = 1
  while taken[planet .. " gate " .. index] do
    index = index + 1
  end
  return planet .. " gate " .. index
end

---@param unit_number integer?
---@return StargateRecord?
function Gate.get(unit_number)
  local record = storage.gates[unit_number]
  if record and record.entity.valid then
    return record
  end
end

---@param record StargateRecord
---@param name string
---@param dx number
---@param dy number
---@return LuaEntity?
local function place_barrier(record, name, dx, dy)
  local gate = record.entity
  local barrier = gate.surface.create_entity({
    name = name, position = {gate.position.x + CENTER + dx, gate.position.y + CENTER + dy},
    force = gate.force, create_build_effect_smoke = false
  })
  if barrier then
    barrier.destructible = false
  end
  return barrier
end

---@param barrier LuaEntity?
local function destroy_barrier(barrier)
  if barrier and barrier.valid then
    barrier.destroy()
  end
end

---@param record StargateRecord
local function remove_barriers(record)
  for _, barrier in pairs(record.barriers or {}) do
    destroy_barrier(barrier)
  end
  record.barriers = nil
end

-- How far the traveller's collision box reaches from its centre in any direction.
local extents = {}
---@param name string
---@return number
local function extent(name)
  local cached = extents[name]
  if not cached then
    local box = prototypes.entity[name].collision_box
    cached = math.max(-box.left_top.x, -box.left_top.y, box.right_bottom.x, box.right_bottom.y)
    extents[name] = cached
  end
  return cached
end

-- A character or parked car can already be inside when the barrier appears. Spider legs can
-- step right over it even after that. Return the body to the nearer lip without unseating riders.
---@param record StargateRecord
---@param entity LuaEntity
local function clear_portal(record, entity)
  local position = entity.position
  local plane = record.cy + RING_Z
  local clearance = extent(entity.name) + 0.05
  local south = position.y >= plane + (PORTAL_BACK + PORTAL_FRONT) / 2
  position.y = plane + (south and PORTAL_FRONT + clearance or PORTAL_BACK - clearance)
  -- stop_spider rejects spider units. Their bodies can still be moved on the same surface.
  if entity.type == "spider-vehicle" then entity.stop_spider() end
  local spot = record.surface.find_non_colliding_position(entity.name, position, 8, 0.25)
  if spot then entity.teleport(spot) end
end

---@param record StargateRecord
---@return LuaEntity?
local function seal_portal(record)
  local block = place_barrier(record, "bte-stargate-receive-block", 0, RING_Z + (PORTAL_BACK + PORTAL_FRONT) / 2)
  for _, entity in pairs(record.surface.find_entities_filtered(record.search_filter)) do
    if entity.valid and not (entity.type == "character" and entity.vehicle) then clear_portal(record, entity) end
  end
  return block
end

-- Places the barriers over the machinery, once; gates from before this layout get the new set.
---@param record StargateRecord
local function sync_barriers(record)
  local barriers = record.barriers
  if barriers and not barriers.cabinet then
    remove_barriers(record)
    barriers = nil
  end
  if not barriers then
    barriers = {}
    for key, spec in pairs(BARRIERS) do
      barriers[key] = place_barrier(record, spec[1], spec[2], spec[3])
    end
    record.barriers = barriers
  end
  if record.receiving then
    if not (barriers.portal and barriers.portal.valid) then barriers.portal = seal_portal(record) end
  elseif barriers.portal then
    destroy_barrier(barriers.portal)
    barriers.portal = nil
  end
end

-- The gate's selected destination. Selections are one-sided: choosing a destination never changes
-- what any other gate has selected.
---@param record StargateRecord
---@return StargateRecord?
local function partner_of(record)
  return record.partner and Gate.get(record.partner)
end

-- The gate at the other end of this gate's connection, or its destination when it has none.
---@param record StargateRecord
---@return StargateRecord?
local function peer_of(record)
  local link = record.link
  if link then return Gate.get(link.from == record.unit_number and link.to or link.from) end
  return partner_of(record)
end

-- Static geometry for an immovable gate, cached on the record so the frequent portal scan never
-- crosses into C++ for position or surface or allocates search tables.
---@param record StargateRecord
---@return MapPosition.struct
local function geometry(record)
  if not record.search_filter or not record.count_filter or record.can_freeze == nil then
    local gate = record.entity
    local surface = gate.surface
    local planet = surface.planet
    local position = gate.position
    local cx, cy = position.x + CENTER, position.y + CENTER
    local ry = cy + RING_Z
    local area = {{cx - PORTAL_HALF_WIDTH, ry + PORTAL_BACK}, {cx + PORTAL_HALF_WIDTH, ry + PORTAL_FRONT}}
    record.unit_number = gate.unit_number
    record.surface = surface
    record.can_freeze = planet ~= nil and planet.prototype.entities_require_heating
    record.cx, record.cy = cx, cy
    record.center = {x = cx, y = ry - RING_Z}
    record.search_filter = {type = TRAVELLERS, area = area}
    record.count_filter = {type = TRAVELLERS, area = area, limit = 1}
  end
  return record.center
end

---@param record StargateRecord
---@return MapPosition.struct
local function center(record)
  return geometry(record)
end

-- The capacitor, placed (or replaced) on demand so gates from older versions get one too.
---@param record StargateRecord
---@return LuaEntity
local function capacitor(record)
  if not (record.capacitor and record.capacitor.valid) then
    local gate = record.entity
    record.capacitor = gate.surface.create_entity({name = CAPACITOR, position = center(record), force = gate.force})
    record.capacitor.destructible = false
    record.capacitor_idle = nil
    if record.bank then
      record.bank.applied = nil
    end
  end
  return record.capacitor
end

-- Removes station mode's rails and stop (scripts/railway.lua), and any carriage on those rails first:
-- a rail cannot be removed from under one.
---@param record StargateRecord
function Gate.remove_railway(record)
  for _, rail in pairs(record.rails or {}) do
    if rail.valid then
      for _, car in pairs(rail.surface.find_entities_filtered({type = {"locomotive", "cargo-wagon", "fluid-wagon",
          "artillery-wagon", "infinity-cargo-wagon"}, area = rail.bounding_box})) do
        car.destroy()
      end
      rail.destroy()
    end
  end
  if record.station and record.station.valid then
    record.station.destroy()
  end
  for _, signal in pairs(record.rail_signals or {}) do
    if signal.valid then
      signal.destroy()
    end
  end
  if record.entry_control and record.entry_control.valid then
    record.entry_control.destroy()
  end
  if record.train_block and record.train_block.valid then
    record.train_block.destroy()
  end
  if storage.station_gates then
    local id = record.unit_number or (record.entity and record.entity.valid and record.entity.unit_number)
    if id then
      storage.station_gates[id] = nil
    end
  end
  record.rails, record.edge_rail, record.arrive_rail, record.arrive_direction, record.station = nil, nil, nil, nil, nil
  record.rail_signals, record.exit_signal, record.entry_control, record.entry_open, record.train_block = nil, nil, nil, nil, nil
  record.depart_filter, record.depart_edge_y = nil, nil
  Routes.invalidate()
end

-- The closing veil (prototypes/entities.lua, veil_fade): the veil's own layers, still rippling, and
-- its light fade out together over FADE_TICKS, eased, as the film's event horizon dissolves. Kept in
-- storage.veil_fades by gate unit number and faded every tick by Gate.fade_veils, since a closed,
-- switched-off gate is no longer polled.
local FADE_TICKS = 60

---@param id integer
local function end_fade(id)
  local fade = storage.veil_fades and storage.veil_fades[id]
  if not fade then return end
  for _, object in pairs(fade.objects) do
    if object.valid then object.destroy() end
  end
  storage.veil_fades[id] = nil
end

---@param record StargateRecord
local function stop_transition(record)
  for _, fx in pairs(record.veil_fx or {}) do
    if fx.valid then
      fx.destroy()
    end
  end
  record.veil_fx = nil
end

---@param record StargateRecord
local function remove_companions(record)
  Circuits.remove(record)
  if record.id then storage.addresses[record.id] = nil end
  if record.unit_number then storage.receivers[record.unit_number] = nil end
  ChargeArcs.stop(record)
  Gate.remove_railway(record)
  if record.capacitor and record.capacitor.valid then
    record.capacitor.destroy()
  end
  stop_transition(record)
  end_fade(record.unit_number or (record.entity.valid and record.entity.unit_number))
  if storage.lamp_fades and record.unit_number then storage.lamp_fades[record.unit_number] = nil end
  -- Render objects of earlier versions (lights_high) go too.
  for _, key in pairs({"body", "top", "devices", "console", "console_incoming", "veil", "veil_top", "veil_light", "lights",
      "lights_high", "map"}) do
    if record[key] and record[key].valid then
      record[key].destroy()
    end
  end
  record.capacitor, record.capacitor_idle = nil, nil
  record.body, record.lights, record.lights_high, record.lights_state, record.top, record.devices = nil, nil, nil, nil, nil, nil
  record.veil, record.veil_top, record.veil_light, record.map, record.console = nil, nil, nil, nil, nil
  record.console_incoming, record.lamps = nil, nil
end

-- The gate's store is a power bank (scripts/power_bank.lua, a copy of Warp Drive's; see
-- docs/power.md): charged through the capacitor, leaking 0.5 % of its size a second, with an
-- adaptive request. Opening spends 80 % of a full store; the rest is the reserve the upkeep runs
-- from while the network refills it. While a closed gate is not charging, its capacitor is zeroed
-- once and its exponential leak is evaluated analytically on demand (decay_from), so inactive gates
-- leave storage.active_gates on the next tick instead of ticking for an hour until empty.
local DECAY_PER_TICK = 1 - PowerBank.LEAK_PER_SECOND / 60
-- The kawoosh's length (prototypes/entities.lua): 48 frames at 4 ticks each.
local VEIL_FORM_TICKS = 192
-- Every crossing takes 3.4 s. The camera cuts to the receiver halfway.
local TRAVEL_TICKS = 204
Gate.TRAVEL_TICKS = TRAVEL_TICKS
Gate.CUT_TICKS = TRAVEL_TICKS / 2

-- open means passage is available. These deadlines survive saving mid-startup.
---@param record StargateRecord
---@return boolean
function Gate.starting(record)
  return record.discharge_until ~= nil or (not record.open and record.veil_from ~= nil)
end

---@param store GateBank
---@return GateBank
local function sync_decay(store)
  local from = store.decay_from
  if from then
    local now = game.tick
    local dt = now - from
    if dt > 0 then
      local next_charge = (store.charge or 0) * (DECAY_PER_TICK ^ dt)
      store.charge = next_charge < 1 and 0 or next_charge
      store.received = 0
      store.delivered_ticks = (store.delivered_ticks or 0) + dt
    end
    store.decay_from = (store.charge or 0) > 0 and now or nil
    store.tick = now
  end
  return store
end

---@param record StargateRecord
---@return GateBank
local function bank(record)
  local store = record.bank
  if not store then
    -- Gates from before the bank kept their charge on the record.
    store = {charge = record.charge or 0}
    ---@cast record LegacyGateRecord
    record.bank = store
    record.charge, record.request, record.step, record.applied, record.received = nil, nil, nil, nil, nil
    record.hold_until, record.charge_tick = nil, nil
  elseif store.decay_from then
    sync_decay(store)
  end
  return store
end

-- One tick of an active gate's power: a gate that is switched off, or closed by its circuit,
-- charges only if set to keep charged; otherwise its capacitor is zeroed once and its decay runs
-- analytically via decay_from, so both direct and idle gates leave storage.active_gates immediately.
---@type PowerBankOptions
local OPTIONS = {capacity = 0}
---@param id integer
---@param record StargateRecord
---@param active table<integer,StargateRecord>
local function collect(id, record, active)
  local spec = power()
  local cap = spec.capacity
  -- A frozen gate (Aquilo, unheated) does not charge at all; its store leaks down.
  -- With keep_charged on, a gate holds its own buffer full even while receiving a one-way connection.
  local charging = (record.keep_charged and not record.frozen)
    or (not record.passive and not record.receiving and not record.ignite_at and record.ready)
  local load = record.open and spec.upkeep or 0
  local refill = record.open and spec.refill or spec.charge_rate
  local options = OPTIONS
  local store = bank(record)
  options.capacity, options.load = cap, load
  options.max_draw = charging and PowerBank.max_draw(cap, load, refill) or 0
  -- The ignition pulse comes from storage alone. While the veil forms the grid
  -- may cover leakage; normal upkeep and refilling begin when passage opens.
  if record.discharge_until then options.max_draw = 0
  elseif record.veil_from and not record.open and not record.receiving then options.max_draw = PowerBank.leak(store.charge or 0) end
  if store.direct then
    -- The engine draws the steady need (PowerBank.enter_direct) and Gate.check_power watches it; a
    -- change of state, or opening spending the store, ends that.
    if store.direct == PowerBank.direct_need(options) and store.charge >= cap * FULL then
      active[id] = nil
      return
    end
    PowerBank.leave_direct(store, record.capacitor)
    record.capacitor_idle = nil
  end
  if not charging and not record.open then
    if not record.capacitor_idle then
      local unit = capacitor(record)
      PowerBank.tick(store, unit, options)
      record.capacitor_idle = true
    end
    if (store.charge or 0) >= 1 then
      store.decay_from = game.tick
    else
      store.charge, store.decay_from = 0, nil
    end
    active[id] = nil
    return
  end
  store.decay_from = nil
  local was_idle = record.capacitor_idle
  record.capacitor_idle = nil
  local unit = capacitor(record)
  local requested = store.applied or 0
  local delivered = PowerBank.tick(store, unit, options) * 60
  -- A sleeping bank's first tick includes the entire idle interval. Start the GUI's
  -- delivery average with the new request, so idle time does not inflate the ETA.
  if was_idle then PowerBank.delivered(store) end
  if delivered == 0 and not record.open and (record.receiving or not Gate.starting(record))
      and not unit.is_connected_to_electric_network() then
    record.offgrid = true
    if (store.charge or 0) >= 1 then
      store.decay_from = game.tick
    else
      store.charge, store.decay_from = 0, nil
    end
    active[id] = nil
    return
  end
  -- The first open ticks draw on the reserve while the adaptive request climbs
  -- from leakage to upkeep. A grid meeting those requests is not in brownout.
  -- Judge the request that produced this delivery, not the next tick's request.
  if record.upkeep_ramping and (delivered >= spec.upkeep * 0.999
      or delivered < math.min(spec.upkeep, requested) * 0.999) then
    record.upkeep_ramping = nil
  end
  if PowerBank.ready_for_direct(store, options) then
    local need = PowerBank.direct_need(options)
    ---@cast need -nil
    PowerBank.enter_direct(store, unit, need, cap)
    active[id] = nil
  end
end

-- Once a second: compares what each network's capacitors drew, from its flow statistics, with what
-- the gates' banks assumed (PowerBank.expected), and charges any shortfall to the direct banks there,
-- returning them to the adaptive request. The statistics are per network and prototype, so the
-- gates of one network are judged together: in a shortage the engine gives each the same share.
-- A network seen for the first time, or after it changed, is only measured, not judged.
---@param record StargateRecord
---@return LuaFlowStatistics?
local function network_statistics(record)
  local sub = record.capacitor and record.capacitor.electric_network
  return sub and sub.parent_network.statistics
end

function Gate.check_power()
  local networks = {}
  for _, record in pairs(storage.gates) do
    local store = record.bank
    if store and record.entity.valid and record.capacitor and record.capacitor.valid then
      local id = record.capacitor.electric_network_id
      if not id then
        -- Off every network: it draws nothing, so it cannot stay direct.
        PowerBank.expected(store)
        if store.direct then
          PowerBank.leave_direct(store, record.capacitor)
          record.capacitor_idle = nil
          wake(record)
        end
      else
        local network = networks[id] or {records = {}, expected = 0, direct = 0}
        networks[id] = network
        local joules = PowerBank.expected(store)
        network.records[#network.records + 1] = {record = record, joules = joules}
        network.expected = network.expected + joules
        if store.direct then
          network.direct = network.direct + joules
          network.any_direct = true
        end
      end
    end
  end
  local counts = {}
  for id, network in pairs(networks) do
    local stats = network_statistics(network.records[1].record)
    local count = stats and stats.get_input_count(CAPACITOR)
    counts[id] = count
    local last = storage.power_counts and storage.power_counts[id]
    if network.any_direct and count and last then
      local missing = network.expected - (count - last)
      -- Smart banks' figures are exact, so what is missing is the direct banks'; a tick's worth of
      -- timing slack is allowed.
      if missing > network.direct / 60 + 1e3 then
        for _, entry in pairs(network.records) do
          local store = entry.record.bank
          if store.direct then
            PowerBank.shortfall(store, entry.record.capacitor, missing * entry.joules / network.direct)
            entry.record.capacitor_idle = nil
            wake(entry.record)
          end
        end
      end
    elseif network.any_direct and not count then
      for _, entry in pairs(network.records) do
        if entry.record.bank.direct then
          PowerBank.leave_direct(entry.record.bank, entry.record.capacitor)
          entry.record.capacitor_idle = nil
          wake(entry.record)
        end
      end
    end
  end
  storage.power_counts = counts
end

-- Runs every tick: advances only the gates whose banks are actively charging or leaking down.
function Gate.collect()
  local active = active_gates()
  if not next(active) then
    return
  end
  for id, record in pairs(active) do
    if record.entity.valid then
      collect(id, record, active)
    else
      active[id] = nil
    end
  end
end

-- Empties the store, wakes the bank, and returns what arrived from the network in the last update.
---@param record StargateRecord
---@return number
function Gate.take_charge(record)
  local store = bank(record)
  store.charge = 0
  store.decay_from = nil
  if store.direct then
    PowerBank.leave_direct(store, record.capacitor)
  end
  record.capacitor_idle = nil
  wake(record)
  return store.received or 0
end

-- Whether an open gate's store is draining: the network gave less than the upkeep last tick.
---@param record StargateRecord
---@return boolean?
function Gate.short_of_power(record)
  return record.open and not record.upkeep_ramping and (bank(record).received or 0) * 60 < power().upkeep * 0.999
end

-- What the gate draws from the network, in watts, split by use: the open portal's upkeep, the
-- store's leak, and charging. The draw covers the upkeep first and
-- the leak next; what is left charges the store. Averaged since the last call (a direct bank draws
-- its steady need), and kept for the rest of the tick so every open window shows the same figures.
---@param record StargateRecord
---@return {tick:integer,upkeep:number,charging:number,leak:number}
function Gate.power_flow(record)
  local flow = record.flow
  if flow and flow.tick == game.tick then
    return flow
  end
  local store = bank(record)
  local drawn = PowerBank.delivered(store)
  if store.direct then
    drawn = store.direct
  end
  ---@cast drawn -nil
  local upkeep = math.min(drawn, record.open and power().upkeep or 0)
  local leak = math.min(drawn - upkeep, PowerBank.leak(store.charge or 0))
  flow = {tick = game.tick, upkeep = upkeep, leak = leak, charging = math.max(0, drawn - upkeep - leak)}
  record.flow = flow
  return flow
end

-- Power state while a closed gate is charging:
-- "pending" before the first charging tick (or once already full),
-- "no-surplus" when 0 W arrives, "stalled" when arriving power does not exceed leakage,
-- or "charging" with net charging watts and, if reachable, estimated seconds to full.
---@param record StargateRecord
---@return "pending"|"no-surplus"|"stalled"|"charging", number, number?
function Gate.charge_state(record)
  local store = bank(record)
  local charge = store.charge or 0
  local cap = capacity()
  if charge >= cap * FULL or store.received == nil then
    return "pending", 0, nil
  end
  -- A dead grid puts the bank to sleep with `record.offgrid = true` (after `delivered == 0`),
  -- so check it before the staleness guard.
  if record.offgrid then
    return "no-surplus", 0, nil
  end
  if not store.direct and (not store.tick or game.tick - store.tick > 2) then
    return "pending", 0, nil
  end
  local flow = Gate.power_flow(record)
  local drawn = flow.upkeep + flow.leak + flow.charging
  if drawn <= 0 then
    return "no-surplus", 0, nil
  end
  if flow.charging <= 0 then
    -- The tooltip counts only the part of the leak paid for by the network.
    return "stalled", PowerBank.leak(charge), nil
  end
  -- At constant input the net rate falls as the store fills (dE/dt = drawn - kE).
  -- A weak grid can charge an empty bank yet never cover the leak of a full one.
  local final_rate = drawn - PowerBank.leak(cap)
  if final_rate <= 0 then return "charging", flow.charging, nil end
  local eta = math.ceil(math.log(flow.charging / final_rate) / PowerBank.LEAK_PER_SECOND)
  return "charging", flow.charging, eta
end

-- The store's fill, 0 to 1.
---@param record StargateRecord
---@return number
function Gate.charge(record)
  return (bank(record).charge or 0) / capacity()
end

---@param record StargateRecord
---@return table<string,number>
function Gate.signals(record)
  return Circuits.values(record, bank(record).charge or 0)
end

-- Colors the lamps on all three pictures. Colors here are 0 to 255.
---@param record StargateRecord
---@param color number[]
local function paint_lamps(record, color)
  record.lamps.shown = color
  local tint = {color[1] / 255, color[2] / 255, color[3] / 255}
  for _, entity in pairs({record.body, record.top, record.devices}) do
    if entity.valid then entity.color = tint end
  end
end

-- Lit lamps turn to a new color over LAMP_FADE_TICKS (Gate.fade_lamps). Dark or frozen ones have no
-- color to start from, so they light up in the new one.
---@param record StargateRecord
---@param tint string
---@param lit boolean
---@param fresh boolean? a picture was just placed and has no color yet
local function set_lamps(record, tint, lit, fresh)
  local lamps = record.lamps
  if not (lamps and lamps.lit and lit) then
    record.lamps = {tint = tint, shown = LAMP_TINTS[tint], lit = lit}
    if storage.lamp_fades then storage.lamp_fades[record.unit_number] = nil end
    paint_lamps(record, LAMP_TINTS[tint])
    return
  end
  if lamps.tint ~= tint then
    lamps.tint, lamps.from, lamps.at = tint, lamps.shown, game.tick
    storage.lamp_fades = storage.lamp_fades or {}
    storage.lamp_fades[record.unit_number] = record
  end
  if fresh then paint_lamps(record, lamps.shown) end
end

-- Ground layouts each have a lit, a frozen, and an unlit variation (prototypes/entities.lua). The top
-- and the corner devices have the same three states.
-- Open/close changes the veil alone; the wall under the fading surface never changes layer.
local LAYOUT = {single = 1, right = 2, left = 3}
-- A charging gate goes dark once the network has delivered nothing for this long.
local STARVED_TICKS = 6
-- Raise after renumbering the variations or changing the readings (Gate.update).
local GATE_LOOK = 4
---@param record StargateRecord
---@param red boolean?
---@param dark boolean?
---@param starting boolean?
local function show_body(record, red, dark, starting)
  local layout = LAYOUT[record.railway] or 0
  local state = record.frozen and 2 or dark and 3 or 1
  local variation = 3 * layout + state
  local fresh = false
  for key, name in pairs({body = BODY, top = TOP, devices = DEVICES}) do
    local entity = record[key]
    -- Earlier versions kept a render object under `top`.
    if entity and entity.valid and entity.object_name ~= "LuaEntity" then
      entity.destroy()
      entity = nil
    end
    if not (entity and entity.valid) then
      for _, old in pairs({"lights", "lights_high"}) do
        if record[old] and record[old].valid then
          record[old].destroy()
        end
        record[old] = nil
      end
      record.lights_state = nil
      local gate = record.entity
      local c = center(record)
      entity = gate.surface.create_entity({
        name = name, position = {c.x, c.y + (key == "devices" and DEVICES_Y or RING_Z)}, force = gate.force,
        create_build_effect_smoke = false
      })
      entity.destructible = false
      record[key] = entity
      fresh = true
    end
    local wanted = key == "body" and variation or state
    ---@cast entity LuaEntity
    if entity.graphics_variation ~= wanted then
      entity.graphics_variation = wanted
    end
  end
  set_lamps(record, starting and "yellow" or red and "red" or "cyan", state == 1, fresh)
end

-- What the console shows: the gate's direction while it is linked, or while a receiving veil
-- outlasts its link. A frozen gate shows its frost instead.
---@param record StargateRecord
---@return string?
local function console_state(record)
  if record.frozen then return nil end
  local link = record.link
  if link then
    if link.duplex then return "duplex" end
    return record.passive and "receiving" or "sending"
  end
  if record.receiving then return "receiving" end
end

---@param record StargateRecord
---@param state string?
---@return boolean
local function signals_arrival(record, state)
  return state ~= nil and (record.inbound or 0) > 0
end

---@param record StargateRecord
---@param key 'console'|'console_incoming'
---@param name string
---@param visible boolean
---@return LuaEntity?
local function show_screens(record, key, name, visible)
  local entity = record[key]
  if not visible then
    if entity and entity.valid then entity.destroy() end
    record[key] = nil
    return
  end
  if not (entity and entity.valid) then
    local c = center(record)
    entity = record.entity.surface.create_entity({
      name = name, position = {c.x, c.y + RING_Z}, force = record.entity.force, create_build_effect_smoke = false
    })
    entity.destructible = false
    record[key] = entity
  end
  return entity
end

---@param record StargateRecord
---@param state string?
local function show_console(record, state)
  local console = show_screens(record, "console", CONSOLE, state ~= nil)
  if console then console.color = CONSOLE_TINTS[state] end
  show_screens(record, "console_incoming", CONSOLE_INCOMING, signals_arrival(record, state))
end

-- Plays the portal opening once (prototypes/entities.lua: the kawoosh's 48 frames, the last held
-- one slot, at 4 ticks each).
local KAWOOSH = {frames = 49, ticks = 196}
---@param record StargateRecord
local function play_kawoosh(record)
  Hazards.burst(record)
  stop_transition(record)
  end_fade(record.entity.unit_number)
  local speed = KAWOOSH.frames / KAWOOSH.ticks
  ---@param part string
  ---@param layer string
  ---@return LuaRenderObject
  local function draw(part, layer)
    return rendering.draw_animation({
      animation = "bte-stargate-" .. part, target = record.entity, surface = record.entity.surface,
      render_layer = layer, animation_speed = speed,
      -- Starts on the first frame whatever the tick.
      animation_offset = (KAWOOSH.frames - (game.tick * speed) % KAWOOSH.frames) % KAWOOSH.frames,
      time_to_live = KAWOOSH.ticks
    })
  end
  -- Match the veil companions on both sides of the upper arch. Even a narrow overlap of
  -- the back light on the arch leaves a visible seam when the companions take over.
  record.veil_fx = {draw("kawoosh-back", "lower-object-above-shadow"), draw("kawoosh", "elevated-higher-object")}
end

-- Hands the veil to a fade as the gate closes: a copy of each companion on its layer, showing the
-- same loop frame, and the veil's light. A gate that closes while still forming fades its kawoosh.
---@param record StargateRecord
local function start_fade(record)
  local id = record.entity.unit_number
  end_fade(id)
  local objects = {}
  for _, fx in pairs(record.veil_fx or {}) do
    if fx.valid then
      objects[#objects + 1] = fx
    end
  end
  record.veil_fx = nil
  local speed = VEIL_FRAMES / VEIL_TICKS
  for key, layer in pairs({veil = "lower-object-above-shadow", veil_top = "elevated-higher-object"}) do
    local companion = record[key]
    if companion and companion.valid then
      -- The companion's variation v shows loop frame (tick * speed - (v - 1)) mod VEIL_FRAMES.
      objects[#objects + 1] = rendering.draw_animation({
        animation = "bte-stargate-veil-fade-" .. (key == "veil" and "back" or "front"),
        target = companion.position, surface = companion.surface, render_layer = layer, animation_speed = speed,
        animation_offset = (VEIL_FRAMES - (companion.graphics_variation - 1)) % VEIL_FRAMES
      })
    end
  end
  local light = record.veil_light
  record.veil_light = nil
  if light and light.valid then objects[#objects + 1] = light end
  if #objects == 0 then return end
  storage.veil_fades = storage.veil_fades or {}
  storage.veil_fades[id] = {objects = objects, from = game.tick, intensity = light and light.valid and light.intensity or 0}
end

-- Both directions use the same veil. A settled receiving veil has no departure permission.
---@param record StargateRecord
---@return boolean?
local function settled(record)
  return record.open or record.receiving == "steady"
end

---@param record StargateRecord
---@param was_visible boolean?
---@param visible boolean?
local function show_veil(record, was_visible, visible)
  if visible and not was_visible then
    play_kawoosh(record)
  elseif was_visible and not visible then
    start_fade(record)
  end
  for key, name in pairs(VEIL) do
    local entity = record[key]
    if settled(record) and game.tick >= (record.veil_from or 0) and not (entity and entity.valid) then
      local gate = record.entity
      local c = center(record)
      entity = gate.surface.create_entity({
        name = name, position = {c.x, c.y + RING_Z}, force = gate.force, create_build_effect_smoke = false
      })
      entity.destructible = false
      -- The variation whose loop shows its first frame now (its frame is the tick's, at
      -- VEIL_FRAMES / VEIL_TICKS a tick), which the opening's last frame leads into; the opening
      -- itself stops here, so the two never overlap.
      entity.graphics_variation = math.floor(game.tick * VEIL_FRAMES / VEIL_TICKS) % VEIL_FRAMES + 1
      record[key] = entity
      stop_transition(record)
    elseif not settled(record) and entity then
      if entity.valid then
        entity.destroy()
      end
      record[key] = nil
    end
  end
end

---@param t number
---@return number
local function smoothstep(t) return t * t * (3 - 2 * t) end

-- Every tick while a veil is fading (control.lua).
function Gate.fade_veils()
  local now = game.tick
  for id, fade in pairs(storage.veil_fades) do
    local t = (now - fade.from) / FADE_TICKS
    if t >= 1 then
      end_fade(id)
    else
      local a = 1 - smoothstep(t)
      for _, object in pairs(fade.objects) do
        if object.valid then
          if object.type == "light" then
            object.intensity = fade.intensity * a
          else
            object.color = {a, a, a, a}
          end
        end
      end
    end
  end
end

-- Every LAMP_TICKS while a gate's lamps change color (control.lua).
function Gate.fade_lamps()
  local now = game.tick
  for id, record in pairs(storage.lamp_fades) do
    local lamps = record.lamps
    local t = math.min(1, (now - lamps.at) / LAMP_FADE_TICKS)
    local a, from, to = smoothstep(t), lamps.from, LAMP_TINTS[lamps.tint]
    local b = 1 - a
    paint_lamps(record, {from[1] * b + to[1] * a, from[2] * b + to[2] * a, from[3] * b + to[3] * a})
    if t == 1 then storage.lamp_fades[id] = nil end
  end
end

-- Crest as the aperture fills, then ease into the steady cyan pool.
---@param settles_at integer?
---@param now integer
---@return number
local function veil_intensity(settles_at, now)
  if not settles_at then return VEIL_LIGHT.intensity end
  local t = math.max(0, math.min(VEIL_LIGHT_STEADY, VEIL_FORM_TICKS - (settles_at - now)))
  local crest, peak = 0.8 * VEIL_FORM_TICKS, 0.70
  if t <= crest then return peak * smoothstep(t / crest) end
  return peak + (VEIL_LIGHT.intensity - peak) * smoothstep((t - crest) / (VEIL_LIGHT_STEADY - crest))
end

---@param record StargateRecord
---@param now integer
local function veil_glow(record, now)
  local light = record.veil_light
  if record.veil_from or settled(record) then
    local intensity = veil_intensity(record.veil_from, now)
    if light and light.valid then
      light.intensity = intensity
      return
    end
    local c = center(record)
    record.veil_light = rendering.draw_light({sprite = VEIL_LIGHT.sprite, scale = VEIL_LIGHT.scale,
      intensity = intensity, color = VEIL_LIGHT.color, surface = record.entity.surface,
      target = {c.x, c.y + RING_Z - VEIL_LIGHT_UP}})
  elseif light then
    if light.valid then
      light.destroy()
    end
    record.veil_light = nil
  end
end

-- The gate's picture on the map: the icon's model over its 14x14 footprint (256 px at 32 px a tile
-- is 8 tiles, so scale 1.75), with the veil while open. Map view shows no entity sprites. On the
-- lowest layer, so the station's train stop icon stays on top (the default `arrow` layer covered it).
local MAP_SCALE = 14 / 8
---@param record StargateRecord
local function show_map(record)
  local sprite = settled(record) and "bte-stargate-map-open" or "bte-stargate-map"
  local map = record.map
  if not (map and map.valid) then
    record.map = rendering.draw_sprite({sprite = sprite, target = center(record), surface = record.entity.surface,
      x_scale = MAP_SCALE, y_scale = MAP_SCALE, render_mode = "chart", render_layer = "zero"})
  else
    if map.sprite ~= sprite then
      map.sprite = sprite
    end
    -- Gates drawn before the layer was set.
    if map.render_layer ~= "zero" then
      map.render_layer = "zero"
    end
  end
end

-- Keep a burst already underway, and keep the gate locked through the entire fade.
---@param record StargateRecord
---@param now integer
local function advance_receiver(record, now)
  if record.ignite_at and now >= record.ignite_at then
    record.ignite_at = nil
    record.discharge_tick, record.discharge_until = nil, nil
    record.receiving = "forming"
    record.veil_from = record.veil_from or now + VEIL_FORM_TICKS
  end
  if record.veil_from and now >= record.veil_from then
    record.veil_from, record.receiving = nil, "steady"
  end
  if record.receive_until and now >= record.receive_until then
    if record.receiving == "closing" then
      record.receiving, record.receive_until = nil, nil
      storage.receivers[record.unit_number] = nil
    else
      record.receiving, record.receive_until = "closing", now + FADE_TICKS
      -- A veil still forming stops with the connection, so it never settles after the close.
      record.veil_from, record.ignite_at = nil, nil
    end
  end
end

-- Advance at most one phase per refresh: closed, discharging, forming, open.
---@param record StargateRecord
---@param store GateBank
---@param spec GatePower
---@param ready boolean
---@param now integer
local function advance_activation(record, store, spec, ready, now)
  local cap = spec.capacity
  if not record.open and (record.incoming or record.receiving or record.ignite_at) then
    advance_receiver(record, now)
  elseif record.discharge_until then
    -- Debit elapsed ticks only: refreshes from the GUI, circuits or save repair
    -- can occur on the same tick. Cancellation keeps the energy already spent.
    local through = math.min(now, record.discharge_until)
    store.charge = math.max(0, store.charge - (through - record.discharge_tick) * cap * PowerBank.ACTIVATION_SHARE / spec.discharge_ticks)
    record.discharge_tick = through
    if not ready or store.charge <= 1 or through == record.discharge_until then
      if ready and store.charge > 1 then
        record.veil_from = now + VEIL_FORM_TICKS
      end
      record.discharge_until, record.discharge_tick = nil, nil
    end
  elseif record.veil_from then
    -- Older saves can have open=true while this animation is still running.
    record.open = ready and (store.charge or 0) > 1 and now >= record.veil_from
    if record.open or not ready or (store.charge or 0) <= 1 then record.veil_from = nil end
  elseif record.open then
    record.open = ready
    -- Loss of local power or permission during a crossing must not tear down its existing veil.
    if not record.open and record.incoming then
      record.receiving = "steady"
      storage.receivers[record.unit_number] = record
    end
  elseif ready and record.link and record.link.ignition and (store.charge or 0) >= cap * FULL then
    record.discharge_tick, record.discharge_until = now, now + spec.discharge_ticks
  end
end

-- Sync companions only when the displayed state changes on frequent (quick)
-- updates. The forming veil is the exception: its illumination changes with time.
local SHOWN_RAILWAY = {single = 8, right = 16, left = 24}
---@param record StargateRecord
---@param quick boolean?
---@param now integer?
local function apply(record, quick, now)
  if not quick then capacitor(record) end
  if record.can_freeze == nil then geometry(record) end
  now = now or game.tick
  local was_ready, was_open = record.ready, record.open
  local was_visible = settled(record) or record.veil_from ~= nil
  local was_receiving = record.receiving
  local was_starting = Gate.starting(record)
  local was_offgrid, was_frozen = record.offgrid, record.frozen
  local frozen = record.can_freeze and record.entity.frozen or false
  local ready = record.enabled and not frozen
  local store, spec = bank(record), power()
  advance_activation(record, store, spec, ready, now)
  ready = ready and not record.receiving
  record.frozen, record.ready = frozen, ready
  local steady = settled(record)
  local starting = not frozen and Gate.starting(record)
  local charge = store.charge or 0
  local charging = ready and not record.open and not starting and charge > 0
    and (store.received or 0) > PowerBank.leak(charge) / 60
  -- The discharge strikes at the full-charge rate. Only the hum continues as the veil forms.
  if charging or record.discharge_until then
    if ChargeArcs.update(record, now, charging and charge / spec.capacity or 1) then Hazards.shock(record) end
  elseif record.last_arc_tick then
    ChargeArcs.stop(record)
  end
  -- Unlit while no power reaches a closed gate: it stands off the grid, or it is charging and the
  -- network delivered nothing for STARVED_TICKS. An idle bank has received nothing on the tick it starts to charge.
  local offgrid = false
  -- A lit receiver can still have a sleeping bank. Only wake it when generation
  -- actually returns, even though its lamps ignore the state of the grid.
  if not frozen and (not steady and not starting or record.receiving and record.keep_charged and was_offgrid) then
    local unit = record.capacitor
    offgrid = not (unit and unit.valid and unit.is_connected_to_electric_network())
  end
  record.offgrid = offgrid
  if record.receiving and not was_receiving and not (record.keep_charged and not frozen) then
    -- Stop any draw that is not keeping the buffer charged. Only passive leakage remains.
    collect(record.unit_number, record, active_gates())
    PowerBank.delivered(store)
    record.flow = nil
  elseif not quick or ready ~= was_ready or record.open ~= was_open or frozen ~= was_frozen
      or was_receiving ~= record.receiving or Gate.starting(record) ~= was_starting
      or (was_offgrid and not offgrid and (ready or (record.keep_charged and not frozen))) then
    wake(record)
  end
  if record.open and not was_open then record.upkeep_ramping = true
  elseif not record.open then record.upkeep_ramping = nil end
  -- Red while a switched-on gate charges, or while an open one is short of power.
  local red = record.enabled and not frozen and not record.receiving and (Gate.short_of_power(record)
    or (not record.open and not starting and charge < spec.capacity * FULL))
  record.starved_from = red and store.received == 0 and (record.starved_from or now) or nil
  local dark = not frozen and not steady and not starting
    and (offgrid or (record.starved_from ~= nil and now - record.starved_from >= STARVED_TICKS))
  -- Run the machine's hum continuously. Only record.open allows passage and draws upkeep.
  local working = charging or starting or steady
  -- Everything the gate shows and plays, packed so the 3-tick poll allocates no strings.
  local shown = (SHOWN_RAILWAY[record.railway] or 0) + (red and 4 or 0) + (steady and 2 or 0)
    + (record.veil_from and 1 or 0) + (frozen and 32 or 0) + (dark and 64 or 0) + (starting and 128 or 0)
    + (working and 256 or 0) + (record.receiving and 512 or 0)
    + 1024 * (CONSOLE_CODES[console_state(record)] or 0)
    + (signals_arrival(record, console_state(record)) and 4096 or 0)
  if quick and shown == record.shown and was_open == record.open then
    if record.veil_from then veil_glow(record, now) end
    return
  end
  record.shown = shown
  local disabled = not working
  if record.entity.disabled_by_script ~= disabled then record.entity.disabled_by_script = disabled end
  show_body(record, red, dark, starting)
  show_console(record, console_state(record))
  local visible = steady or record.veil_from ~= nil
  show_veil(record, was_visible, visible)
  veil_glow(record, now)
  show_map(record)
  if visible ~= was_visible then
    local c = center(record)
    record.surface.play_sound({path = visible and "bte-stargate-open" or "bte-stargate-close", position = c})
  end
  sync_barriers(record)
end

-- Brings a gate's state and companions up to date, as after a change of station mode.
Gate.refresh = apply

-- Keeps the receiver's veil until end_receive. A train holds it from the moment it is accepted
-- through clearance of its tail: a shutdown before its first carriage passes the ring must not close
-- the receiver on it. The receiver is always open here, as only a live connection accepts anything.
---@param record StargateRecord
function Gate.hold(record)
  record.incoming = (record.incoming or 0) + 1
  record.receive_until = nil
end

-- Count actual objects separately from holds, so a gap between carriages can report I=0.
---@param source StargateRecord
---@param record StargateRecord
function Gate.enter(source, record)
  source.crossed = game.tick
  record.inbound = (record.inbound or 0) + 1
end

---@param record StargateRecord
---@param crossed boolean?
function Gate.leave(record, crossed)
  record.inbound = math.max(0, (record.inbound or 1) - 1)
  if crossed then record.crossed = game.tick end
end

---@param id integer
---@param unused boolean? nothing came through, so there is no arrival to wait after
function Gate.end_receive(id, unused)
  local record = Gate.get(id)
  if not (record and record.incoming) then return end
  record.incoming = record.incoming - 1
  if record.incoming == 0 then
    record.incoming = nil
    if record.receiving and not record.link then
      record.receive_until = game.tick + (unused and 0 or power().receive_hold_ticks)
    end
  end
end

-- A one-way receiver opens with its sender, as the films show both ends of a wormhole forming at
-- once, and keeps its receive-only veil until the link shuts down (stop_end). It pays no upkeep.
---@param sender StargateRecord
---@param receiver StargateRecord
---@param now integer
local function engage_receiver(sender, receiver, now)
  if receiver.open or receiver.receiving == "forming" or receiver.receiving == "steady" then
    receiver.receive_until = nil
    return
  end
  if not (sender.veil_from or sender.open) then return end
  receiver.receive_until = nil
  receiver.discharge_tick, receiver.discharge_until = nil, nil
  if sender.open then
    -- Older saves and reloads: the sender is already open, so the receiver settles at once.
    receiver.ignite_at, receiver.receiving, receiver.veil_from = nil, "steady", nil
  else
    -- advance_receiver starts the burst on this tick, ending with the sender's (sender.veil_from).
    receiver.ignite_at, receiver.veil_from = now, nil
  end
  storage.receivers[receiver.unit_number] = receiver
  apply(receiver, false, now)
end

---@param record StargateRecord
local function assign_address(record)
  if not record.id then
    record.id = storage.next_address
    storage.next_address = record.id + 1
  end
  storage.addresses[record.id] = record.unit_number
end

-- The gate the network selects: nil without an address, or if no other gate of the force has that ID.
---@param record StargateRecord
---@return StargateRecord?
function Gate.address(record)
  local id = record.address and storage.addresses[record.address]
  local other = id and Gate.get(id)
  if other and other ~= record and other.entity.force == record.entity.force then return other end
end

---@param entity LuaEntity
function Gate.register(entity)
  if not (entity and entity.valid) or storage.gates[entity.unit_number] then
    return
  end
  -- Circuit conditions start switched off; the player ticks them on in the window.
  local record = {entity = entity, name = default_name(entity.surface), enabled = false, open = false,
    activate_on = false, deactivate_on = false, address_on = false, read_on = true}
  -- Geometry, address and circuits complete the record before publication.
  ---@cast record StargateRecord
  geometry(record)
  assign_address(record)
  Circuits.init(record)
  storage.gates[entity.unit_number] = record
  Destinations.clear_cache()
  apply(record)
end

---@param record StargateRecord
local function unpair(record)
  record.partner = nil
  apply(record)
  Routes.invalidate()
end

---@param record StargateRecord
---@return boolean?
local function busy_in_rail_transfer(record)
  return record ~= nil and Gate.in_rail_transfer ~= nil and Gate.in_rail_transfer(record)
end

---@param record StargateRecord
---@return StargateLink|integer|boolean|nil
local function busy(record)
  return record and (record.link or record.incoming or record.outgoing or busy_in_rail_transfer(record))
end

-- Whether the gate itself is connected or has crossings in flight. Its destination being busy
-- only blocks activation (Gate.blocked).
---@param record StargateRecord
---@return boolean
function Gate.locked(record)
  return not not busy(record)
end

---@param record StargateRecord?
---@return boolean?
local function double(record)
  return record and record.railway and record.railway ~= "single"
end

---@param record StargateRecord
---@param duplex boolean
---@return boolean,LocalisedString?
function Gate.direction(record, duplex)
  local other = partner_of(record)
  if Gate.locked(record) then return false, {"bte-stargate-gui.transfer-in-progress"} end
  if duplex and not Progression.has(record.entity.force, "duplex") then return false, {"bte-stargate-gui.need-duplex"} end
  if not duplex and (double(record) or double(other)) then return false, {"bte-stargate-gui.need-single"} end
  if record.duplex ~= duplex then Routes.invalidate() end
  record.duplex, record.auto_duplex = duplex, nil
  return true
end

-- Only the dialler changes its selection. Automatic duplex lasts while either end needs it.
---@param record StargateRecord
---@param other StargateRecord?
---@return boolean,LocalisedString?
function Gate.pair(record, other)
  if not (record and record.entity.valid) then
    return false
  end
  if other == record then
    other = nil
  end
  local old_partner = partner_of(record)
  if other == old_partner then
    return true
  end
  if other and not other.entity.valid then
    return false
  end
  if other then
    if other.entity.force ~= record.entity.force then
      return false
    end
  end
  if Gate.locked(record) then
    return false, {"bte-stargate-gui.transfer-in-progress"}
  end
  record.partner = other and other.entity.unit_number
  -- A double-track destination needs two-way travel. Turn it on when allowed, and turn it back off
  -- when the next destination does not need it, unless the player chose it.
  local needs_duplex = double(record) or double(other)
  if needs_duplex and not record.duplex and Progression.has(record.entity.force, "duplex") then
    record.duplex, record.auto_duplex = true, true
  elseif record.auto_duplex and not needs_duplex then
    record.duplex, record.auto_duplex = false, nil
  end
  apply(record)
  Routes.invalidate()
  return true
end

-- The connected gate while linked, otherwise the selected destination.
---@param record StargateRecord
---@return StargateRecord?
function Gate.partner(record)
  return peer_of(record)
end

-- The selected destination, even while connected to another gate.
---@param record StargateRecord
---@return StargateRecord?
function Gate.selected(record)
  return partner_of(record)
end

---@param record StargateRecord
---@return integer
function Gate.cooldown(record)
  return math.max(0, (record.cool_until or 0) - game.tick)
end

---@return integer
function Gate.opening_ticks()
  return power().discharge_ticks + VEIL_FORM_TICKS
end

---@param record StargateRecord
---@return boolean
local function disconnected(record)
  local unit = record.capacitor
  -- `electric_network_id` distinguishes no pole at all from a connected grid with no generation;
  -- `is_connected_to_electric_network()` returns false in both cases for a secondary-input EEI.
  return unit ~= nil and unit.valid and unit.electric_network_id == nil
end

---@param sender StargateRecord
---@param other_sender StargateRecord?
---@return boolean
local function can_ignite(sender, other_sender)
  return not sender.receiving and Gate.charge(sender) >= FULL
    and (not other_sender or not other_sender.receiving and Gate.charge(other_sender) >= FULL)
end

-- A disconnected sender can spend its reserve immediately, but cannot replace
-- leakage while waiting for the other bank. Connected grids may recover together.
---@param sender StargateRecord
---@param other_sender StargateRecord?
---@return StargateRecord?
function Gate.power_blocker(sender, other_sender)
  local missing = disconnected(sender) and sender or other_sender and disconnected(other_sender) and other_sender
  if missing and not can_ignite(sender, other_sender) then return missing end
end

---@param record StargateRecord
---@return string?
function Gate.blocked(record)
  local other = partner_of(record)
  if not other or other.entity.force ~= record.entity.force then return "need-partner" end
  if Gate.locked(record) then return "transfer-in-progress" end
  if busy(other) then return "target-busy" end
  if double(record) or double(other) then
    if not record.duplex then return "need-single" end
    if not Progression.has(record.entity.force, "double-track") then return "need-double" end
  end
  if record.stop or other.stop then return "status-circuit" end
  if record.duplex and not Progression.has(record.entity.force, "duplex") then return "need-duplex" end
  if record.entity.frozen or record.duplex and other.entity.frozen then return "status-frozen" end
  if Gate.power_blocker(record, record.duplex and other or nil) then return "status-no-power" end
  if Gate.cooldown(record) > 0 or record.duplex and Gate.cooldown(other) > 0 then return "cooling" end
end

---@param record StargateRecord
---@param other StargateRecord
---@return StargateLink
local function connect(record, other)
  ---@type StargateLink
  local link = {from = record.unit_number, to = other.unit_number, duplex = record.duplex}
  record.passive = nil
  record.link, other.link = link, link
  record.enabled, other.enabled = true, link.duplex == true
  other.passive = not other.enabled
  storage.links[link.from] = link
  return link
end

---@param record StargateRecord?
---@param elapsed number
---@param reason string
local function stop_end(record, elapsed, reason)
  if not record then return end
  -- Keep the explanation on both gates, even after the link is gone or the gate is re-paired.
  record.last_shutdown = {reason = reason, seconds = math.floor(elapsed / 60)}
  if record.enabled and elapsed > 0 then
    record.cooldown = math.min(3600, math.ceil(elapsed / 10))
    record.cool_until = game.tick + record.cooldown
  end
  if record.passive and record.receiving and not record.incoming then
    record.receive_until = game.tick
    storage.receivers[record.unit_number] = record
  end
  record.link, record.enabled, record.passive = nil, false, nil
  if record.entry_control and record.entry_control.valid then
    local control = record.entry_control.get_control_behavior()
    ---@cast control LuaConstantCombinatorControlBehavior
    control.enabled = true
    record.entry_open = false
  end
  apply(record)
end

---@param link StargateLink
---@param reason string
---@param failure boolean?
local function shutdown(link, reason, failure)
  if not link then return end
  local source, target = Gate.get(link.from), Gate.get(link.to)
  local elapsed = link.opened and game.tick - link.opened or 0
  storage.links[link.from] = nil
  stop_end(source, elapsed, reason)
  stop_end(target, elapsed, reason)
  if failure and Gate.cut_train then
    if source then Gate.cut_train(source) end
    if target and link.duplex then Gate.cut_train(target) end
  end
end

---@param record StargateRecord
---@param enabled boolean
---@return boolean,LocalisedString?
function Gate.set_enabled(record, enabled)
  if not enabled then
    -- Only the dialing gate can close a one-way connection.
    if record.passive and record.link then return false, {"bte-stargate-gui.receiver-cannot-close"} end
    shutdown(record.link, "manual")
    return true
  end
  local reason = Gate.blocked(record)
  if reason then return false, {"bte-stargate-gui." .. reason} end
  local other = partner_of(record)
  -- Gate.blocked already checked the selected destination.
  ---@cast other -nil
  local link = connect(record, other)
  -- Gate.blocked only admits disconnected senders that can ignite now. Start on
  -- this tick before another tick of leakage takes either bank below FULL.
  if disconnected(record) or link.duplex and disconnected(other) then link.ignition = game.tick end
  if other.passive and not other.keep_charged then
    -- Stop an idle direct draw immediately, even if no object will cross for minutes.
    collect(other.unit_number, other, active_gates())
    PowerBank.delivered(bank(other))
    other.flow = nil
  end
  apply(record)
  apply(other)
  return true
end

---@param record StargateRecord
---@return string?
local function failure_reason(record)
  if record.can_freeze and record.entity.frozen then return "frozen" end
  if record.open and (record.bank.charge or 0) <= 1 and (record.bank.received or 0) * 60 < power().upkeep then
    return "power"
  end
end

-- One owner advances the two banks together. No departure scan can observe half an activation.
---@param link StargateLink
---@param now integer
---@return nil
local function advance_link(link, now)
  local a, b = Gate.get(link.from), Gate.get(link.to)
  if not a or not b then return shutdown(link, "lost") end
  if a.entity.force_index ~= b.entity.force_index then return shutdown(link, "force") end
  local failure = failure_reason(a) or link.duplex and failure_reason(b)
  if failure then return shutdown(link, failure, true) end
  if link.opened then
    if link.limit and now - link.opened >= link.limit then return shutdown(link, "timeout") end
    if not link.duplex then engage_receiver(a, b, now) end
    return
  end
  if not link.ignition and can_ignite(a, link.duplex and b or nil) then
    link.ignition = now
  end
  apply(a, true, now)
  if link.duplex then apply(b, true, now) else engage_receiver(a, b, now) end
  if a.open and (not link.duplex or b.open) then
    link.opened, link.limit = now, Progression.limit(a.entity.force)
    a.crossed, b.crossed = nil, nil
  elseif link.ignition and (not Gate.starting(a) or link.duplex and not Gate.starting(b)) then
    shutdown(link, "ignition", true)
  end
end

function Gate.tick()
  -- Development saves reinstalled under the same version skip configuration rebuilds.
  if not storage.split_signals then
    for _, record in pairs(storage.gates) do
      Circuits.split_signals(record)
      if record.entity.valid then Circuits.init(record) end
    end
    storage.split_signals = true
  end
  local now = game.tick
  for _, link in pairs(storage.links) do advance_link(link, now) end
  for _, r in pairs(storage.receivers) do
    -- Compare the Lua deadlines first: most ticks nothing is due, and entity.valid crosses into C++.
    if (r.ignite_at and now >= r.ignite_at or r.veil_from and now >= r.veil_from
        or r.receive_until and now >= r.receive_until) and r.entity.valid then apply(r, true, now) end
  end
end

---@param gates table<integer,StargateRecord>
---@return StargateRecord[]
local function automate(gates)
  -- Sample both ends before acting. Only gates with requests need a second pass, and
  -- only external readers need publication after all portal scans have finished.
  local research, requests, readers = {}, {}, {}
  for _, r in pairs(gates) do
    if r.entity.valid then
      if Circuits.read(r, research) then readers[#readers + 1] = r end
      if r.start or r.stop or r.address then requests[#requests + 1] = r end
    end
  end
  for _, r in ipairs(requests) do
    if r.stop and not r.passive then shutdown(r.link, "circuit") end
    if not r.link then
      -- An address of no gate, such as 0, leaves this one without a destination.
      local addressed = not r.address or Gate.pair(r, Gate.address(r))
      if addressed and r.start then Gate.set_enabled(r, true) end
    end
  end
  return readers
end

---@param record StargateRecord
---@param keep boolean?
function Gate.set_keep_charged(record, keep)
  record.keep_charged = keep
  wake(record)
end

---@param record StargateRecord
---@param name string
function Gate.set_name(record, name)
  record.name = name
  -- The station of a gate in station mode carries its name (scripts/railway.lua).
  if record.station and record.station.valid and record.station.backer_name ~= name then
    record.station.backer_name = name
  end
  Routes.invalidate()
end

-- Every other gate of the record's force, by name, for the pairing selector.
---@param record StargateRecord
---@return StargateRecord[]
function Gate.candidates(record)
  local list = {}
  for _, other in pairs(storage.gates) do
    if other ~= record and other.entity.valid and other.entity.force == record.entity.force then
      list[#list + 1] = other
    end
  end
  table.sort(list, function(a, b)
    return a.name < b.name or (a.name == b.name and a.entity.unit_number < b.entity.unit_number)
  end)
  return list
end

-- Drops records of gates that are gone, unpairing their partners and breaking pairs whose forces
-- diverged outside an active train transfer.
---@param on_removed GateRemoval
local function prune(on_removed)
  for id, record in pairs(storage.gates) do
    if not record.entity.valid then
      shutdown(record.link, "lost")
      remove_barriers(record)
      if on_removed then
        on_removed(id, record)
      end
      remove_companions(record)
      storage.gates[id] = nil
      if storage.active_gates then
        storage.active_gates[id] = nil
      end
      for _, other in pairs(storage.gates) do
        if other.partner == id then
          other.partner = nil
          if other.entity.valid then
            apply(other)
          end
        end
      end
    elseif record.partner then
      local other = storage.gates[record.partner]
      if other and other.entity.valid and other.entity.force ~= record.entity.force
          and not busy_in_rail_transfer(record) and not busy_in_rail_transfer(other) then
        shutdown(record.link, "force")
        unpair(record)
      end
    end
  end
end

---@param on_removed GateRemoval
function Gate.rebuild(on_removed)
  Gate.init_storage()
  power_data, extents = nil, {}
  storage.experiment_completed = nil
  storage.legacy_grants = nil
  -- Pruning may tear down a station before either subsystem's normal rebuild.
  for _, record in pairs(storage.gates) do Circuits.split_signals(record) end
  storage.split_signals = true
  prune(on_removed)
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({name = GATE})) do
      Gate.register(entity)
    end
  end
  local legacy, surfaces_seen = {}, {}
  for _, record in pairs(storage.gates) do
    local force = record.entity.force
    record.search_filter, record.count_filter, record.can_freeze = nil, nil, nil
    geometry(record)
    remove_barriers(record)
    if not record.id then
      legacy[#legacy + 1] = record
      -- An old enable wire (including G) never selected a destination or carried readings.
      record.address_on, record.read_on = false, false
      force.technologies[EXPERIMENTAL_TECH].researched = true
      if record.railway then force.technologies[RAIL_TECH].researched = true end
      -- 0.1.x connections had no time limit.
      for _, key in ipairs({"operating-time-1", "operating-time-2", "operating-time-3", "unlimited"}) do
        Progression.grant_legacy(force, key)
      end
      local key = record.entity.surface_index .. ":" .. force.index
      if surfaces_seen[key] then Progression.grant_legacy(force, "multiple-gates") end
      surfaces_seen[key] = true
      if double(record) then
        Progression.grant_legacy(force, "duplex")
        Progression.grant_legacy(force, "double-track")
        record.duplex = true
      end
    end
    Circuits.init(record)
    if record.receiving or record.ignite_at then storage.receivers[record.unit_number] = record end
  end
  -- Allocate old addresses in construction order. Preserve an already open pair without
  -- replaying its burst. Incompatible old modes close safely and keep the station and link.
  table.sort(legacy, function(a, b) return a.unit_number < b.unit_number end)
  for _, r in ipairs(legacy) do
    assign_address(r)
    local other = partner_of(r)
    if other and (double(r) or double(other) or r.open and other.open) then
      r.duplex, other.duplex = true, true
      Progression.grant_legacy(r.entity.force, "duplex")
    end
    if not r.link and other and r.open and (not r.duplex or other.open) then
      local link = connect(r, other)
      link.opened, link.limit = game.tick, Progression.limit(r.entity.force)
    end
    if not r.link then r.enabled = false end
  end
  if #legacy > 0 then
    for _, r in pairs(storage.gates) do r.inbound, r.incoming, r.outgoing = 0, nil, nil end
    for _, trip in pairs(storage.transfers or {}) do
      local a, b = Gate.get(trip.from), Gate.get(trip.to)
      if a then a.outgoing = (a.outgoing or 0) + 1 end
      if b then
        b.incoming, b.inbound = (b.incoming or 0) + 1, b.inbound + 1
      end
    end
    for _, trip in pairs(storage.rail_transfers or {}) do
      local b = Gate.get(trip.to)
      if b then
        trip.holding = true
        b.incoming = (b.incoming or 0) + 1
        b.inbound = b.inbound + table_size(trip.queue or {})
      end
    end
  end
  for _, record in pairs(storage.gates) do apply(record) end
  Routes.invalidate()
end

---@param surface_index integer
---@param on_removed GateRemoval
function Gate.surface_deleted(surface_index, on_removed)
  local to_remove = {}
  for _, record in pairs(storage.gates or {}) do
    if record.entity.valid and record.entity.surface_index == surface_index then
      to_remove[#to_remove + 1] = record.entity
    end
  end
  for _, entity in ipairs(to_remove) do
    Gate.removed(entity, on_removed)
  end
  prune(on_removed)
end

---@param entity LuaEntity
---@param on_removed GateRemoval
---@param destroyed boolean?
function Gate.removed(entity, on_removed, destroyed)
  local id = entity.unit_number
  local record = storage.gates[id]
  if record then
    ---@cast id -nil
    if destroyed then Hazards.explode(record) end
    shutdown(record.link, destroyed and "destroyed" or "lost")
    unpair(record)
    -- Every gate that selected this one as its destination loses it.
    for _, other in pairs(storage.gates) do
      if other.partner == id and other.entity.valid then unpair(other) end
    end
    remove_barriers(record)
    if on_removed then
      on_removed(id, record)
    end
    remove_companions(record)
    storage.gates[id] = nil
    if storage.active_gates then
      storage.active_gates[id] = nil
    end
  end
end

---@param record StargateRecord
---@return boolean?
function Gate.is_open(record)
  return record.open == true and record.link ~= nil and record.link.opened ~= nil and peer_of(record) ~= nil
end

---@param record StargateRecord
---@param position MapPosition
---@param front number?
---@return boolean?
local function in_portal(record, position, front)
  geometry(record)
  local dy = position.y - (record.cy + RING_Z)
  return math.abs(position.x - record.cx) < PORTAL_HALF_WIDTH and dy > PORTAL_BACK and dy < (front or PORTAL_FRONT)
end

-- An uncontrolled train landing can fall in another portal, especially on a small mapped world.
-- Look up that gate only when setting down a rider, never on the regular gate update path.
---@param surface LuaSurface
---@param position MapPosition
---@return LuaEntity?
function Gate.portal_at(surface, position)
  for _, entity in pairs(surface.find_entities_filtered({name = GATE, position = position, radius = 8})) do
    local record = Gate.get(entity.unit_number)
    if record and in_portal(record, position) then return entity end
  end
end

-- The visible veil reaches about 2 tiles south of the ring at the centre. Take a character at the
-- front of the zone: another 0 to 0.45 tiles between scans puts its feet at most a tile inside.
-- Vehicles enter by their centre at the arrival line, earlier for a fast car that could skip it.
---@param entity LuaEntity
---@return number
local function entry_front(entity)
  if entity.type == "car" then
    local front = math.max(ARRIVAL_DY, math.abs(entity.speed) * Gate.TRANSFER_TICKS + PORTAL_BACK + 0.1)
    return math.min(front, PORTAL_FRONT)
  end
  return entity.type == "spider-vehicle" and ARRIVAL_DY or PORTAL_FRONT
end

-- Keep the character's entry halo as far inside the curved lip as a central crossing. The
-- projected veil is 588 by 499 pixels at 64 px/tile (stargate-cover-veil-back.lua).
-- Only lift a glow that reaches this curve:
-- a character already deeper in the gate (including one entering from behind) stays aligned.
local VEIL_RX, VEIL_RY = 588 / (2 * 64), 499 / (2 * 64)
---@param record StargateRecord
---@param position MapPosition.struct
---@return number
function Gate.entry_glow_y(record, position)
  local x = (position.x - record.cx) / VEIL_RX -- the portal is narrower than the veil
  local rise = VEIL_RY * (1 - math.sqrt(1 - x * x))
  return math.min(position.y, record.cy + RING_Z + PORTAL_FRONT - rise)
end

-- A receiving barrier fills the trigger. Place arrivals just outside its front edge, allowing
-- for the vehicle's full depth when turned south. Never search behind a crowded receiving veil.
-- The last value is false when there is no free spot: the position is then occupied.
---@param target StargateRecord
---@param name string?
---@param exit_dx number? How far east of the gate's middle the traveller comes out.
---@return LuaSurface,MapPosition,boolean
function Gate.arrival(target, name, exit_dx)
  name = name or "character"
  geometry(target)
  local surface = target.surface
  local limit = math.max(0, PORTAL_HALF_WIDTH - extent(name))
  local front = {x = target.cx + math.max(-limit, math.min(limit, exit_dx or 0)), y = target.cy + RING_Z + ARRIVAL_DY}
  if target.receiving then
    front.y = target.cy + RING_Z + PORTAL_FRONT + extent(name) + 0.05
    local position = surface.find_non_colliding_position(name, front, ARRIVAL_SHIFT, 0.1)
    if not position or position.y < front.y - 0.05 then
      position = surface.find_non_colliding_position_in_box(name,
        {{front.x - ARRIVAL_SHIFT, front.y}, {front.x + ARRIVAL_SHIFT, front.y + ARRIVAL_SHIFT}}, 0.5)
    end
    return surface, position or front, position ~= nil
  end
  local position = surface.find_non_colliding_position(name, front, ARRIVAL_SHIFT, 0.1)
  return surface, position or front, position ~= nil
end

-- Where a character at `position` beside an open, paired gate is sent, or nil outside the portal.
---@param record StargateRecord
---@param position MapPosition
---@return LuaSurface?,MapPosition?,boolean?
function Gate.destination(record, position)
  local partner = peer_of(record)
  if not (record.open and partner and in_portal(record, position)) then
    return nil
  end
  return Gate.arrival(partner, nil, record.cx - position.x)
end

-- Updates every gate's barriers and calls `enter(entity, record)` for each traveller whose centre is
-- in an open portal. A character in a vehicle travels with the vehicle.
---@param enter fun(entity:LuaEntity,record:StargateRecord)
function Gate.update(enter)
  local now = game.tick
  local gates = storage.gates
  local readers = automate(gates)
  -- Same-version installs do not raise on_configuration_changed. Even an idle, disabled gate
  -- must select its new pictures once, and publish the current set of readings.
  if storage.gate_look ~= GATE_LOOK then
    for _, record in pairs(gates) do
      record.shown, record.tracks, record.frost = nil, nil, nil
      if record.publisher then record.publisher.slots = nil end
    end
    storage.gate_look, storage.sorted_gate_devices = GATE_LOOK, nil
  end
  for _, record in pairs(gates) do
    -- A switched-off gate is looked at too when it freezes or thaws, or joins or leaves a network,
    -- for its pictures.
    local unit = record.capacitor
    if record.entity.valid and (record.enabled or record.open or record.receiving or not record.shown
        or (record.can_freeze ~= false and record.entity.frozen ~= record.frozen)
        or (unit and unit.valid and unit.is_connected_to_electric_network() == (record.offgrid or false))) then
      apply(record, true, now)
      if record.receiving or Gate.is_open(record) then
        geometry(record)
        local surface = record.surface
        if surface.count_entities_filtered(record.count_filter) > 0 then
          for _, entity in pairs(surface.find_entities_filtered(record.search_filter)) do
            if entity.valid and not (entity.type == "character" and entity.vehicle) then
              if record.receiving then
                -- A legged body's box touches the trigger before its centre does. Stop it there
                -- so even a sprinting pentapod cannot reach the far lip between checks.
                if entity.type == "spider-vehicle" or entity.type == "spider-unit" or in_portal(record, entity.position) then
                  clear_portal(record, entity)
                end
              elseif in_portal(record, entity.position, entry_front(entity)) then
                enter(entity, record)
              end
            end
          end
        end
      end
    end
  end
  for _, r in ipairs(readers) do
    if r.entity.valid then Circuits.write(r, bank(r).charge or 0) end
  end
end

Gate.prune = prune

return Gate
