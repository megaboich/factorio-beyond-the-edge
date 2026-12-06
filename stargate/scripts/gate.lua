-- Finished gates: their names, pairing, on/off switch, power, lights, and sending travellers.
-- A gate is an assembling machine running a hidden no-op recipe on a void energy source
-- (prototypes/entities.lua), so the engine applies its circuit condition and loops its working sound
-- while this module lets it work, which is while its portal is open. Its power is a companion
-- electric energy interface, the capacitor, which charges from spare power whenever it can. A
-- switched-on gate whose circuit condition allows it opens once the capacitor is full, then draws
-- UPKEEP from its store and closes when it is switched off, closed by the circuit, or the store runs dry.
-- Its status lights, on its body and top companions, turn red while a switched-on gate charges or an
-- open one gets less than its upkeep.
-- Every TRANSFER_TICKS this module hands any traveller (character, vehicle, or enemy) in an open
-- gate's portal to scripts/transfer.lua, which sends it to the front of the partner, or with no partner to a random
-- destination. A receiving gate needs no power and may be off.
local Destinations = require("scripts.destinations")
local PowerBank = require("scripts.power_bank")
local Routes = require("scripts.routes")

local Gate = {}
local ChargeArcs = require("scripts.charge_arcs")

local GATE = "bte-stargate"
local EXPERIMENTAL_TECH = "bte-stargate-experimental-gates"
local CONTROLLED_TECH = "bte-stargate-controlled-jumps"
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
-- fast car on refined concrete covers between two checks (TRANSFER_TICKS). Travellers arrive in front
-- of the partner's ring, just clear of its zone, and beside the rails on a station gate (Gate.arrival).
local RING_Z = 2
local PORTAL_HALF_WIDTH = 3
local PORTAL_BACK = -1
local PORTAL_FRONT = 1.5
-- A character (box 0.2 from its centre) arrives 1.9 tiles south of the ring; on a single-track
-- station gate, where the rail runs down the middle, arrivals step out beside it (-2.5); two-track
-- gates keep the centre strip between the two lanes.
local ARRIVAL_MARGIN = 0.2
local SINGLE_ARRIVAL_DX = -2.5
-- Each block's prototype and centre, in tiles from the building's centre.
local BARRIERS = {
  west = {"bte-stargate-side-block", -4.975, -1.675},
  east = {"bte-stargate-side-block", 4.975, -1.675},
  cabinet = {"bte-stargate-cabinet-block", -5.4, 6.1},
  rack = {"bte-stargate-rack-block", 5.4, 5.65}
}
local CAPACITOR = "bte-stargate-capacitor"
local BODY = "bte-stargate-body"
local TOP = "bte-stargate-top"
-- The veil's back part, under every entity, and its front part over them all (prototypes/entities.lua).
local VEIL = {veil = "bte-stargate-veil", veil_top = "bte-stargate-veil-top"}
-- The open veil's loop (prototypes/entities.lua): VEIL_FRAMES frames every VEIL_TICKS ticks, one
-- companion variation per starting frame.
local VEIL_FRAMES, VEIL_TICKS = 48, 192
-- The open veil's cyan light on its surroundings, centred where the veil's middle is drawn: the
-- ring's centre stands 2.8 tiles high on the ring's line, about 1.6 tiles up on screen.
local VEIL_LIGHT = {sprite = "utility/light_medium", scale = 5, intensity = 0.55, color = {0.2, 0.8, 1}}
local VEIL_LIGHT_UP = 1.6
-- The gate's power (prototypes/entities.lua): the store's capacity, the open portal's upkeep
-- (1 GW), and the most a closed gate charges at (charge_rate) or an open one refills at beyond its
-- upkeep (refill), both on top of the leak: 1.05 GW while charging, 1.25 GW while open and refilling.
-- Cached: reading `data` converts the whole prototype table to Lua on every call, and the power is
-- read for every gate every tick. Prototypes cannot change while a save runs, and the cache is a
-- module local rebuilt with the script on every load.
local power_data
local function power()
  power_data = power_data or prototypes.mod_data["bte-stargate-power"].data
  return power_data
end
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
  storage.experiment_completed = storage.experiment_completed or {}
end

function Gate.can_pair(force)
  local tech = force and force.valid and force.technologies[CONTROLLED_TECH]
  return tech ~= nil and tech.researched
end

-- Marks a force's first uncontrolled jump complete, which enables Controllable Stargate Jumps for
-- research (prototypes/technologies.lua: shown but disabled until then). A technology's `enabled` is
-- kept in the save, and also set again by Gate.rebuild from storage.experiment_completed.
function Gate.record_jump(force)
  if not (force and force.valid) then
    return
  end
  storage.experiment_completed = storage.experiment_completed or {}
  storage.experiment_completed[force.index] = true
  local controlled = force.technologies[CONTROLLED_TECH]
  if controlled and not controlled.enabled then
    controlled.enabled = true
  end
end

function Gate.forces_merging(source, destination)
  if not (source and source.valid and destination and destination.valid) then
    return
  end
  local controlled = source.technologies[CONTROLLED_TECH]
  if (storage.experiment_completed and storage.experiment_completed[source.index])
      or (controlled and controlled.enabled) then
    Gate.record_jump(destination)
  end
  if storage.experiment_completed then
    storage.experiment_completed[source.index] = nil
  end
end

-- Gates whose power bank needs per-tick work (charging, refilling, or leaking down). Built lazily
-- if missing so existing saves reloaded without a version bump migrate on their first tick.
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

local function wake(record)
  if record and record.entity and record.entity.valid then
    active_gates()[record.entity.unit_number] = record
  end
end

-- A new gate's name: its planet and the lowest number no gate or train stop on that surface uses
-- ("Nauvis gate 1"), so station gates start with the unique names dispatchers need.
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

function Gate.get(unit_number)
  local record = storage.gates[unit_number]
  if record and record.entity.valid then
    return record
  end
end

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

local function destroy_barrier(barrier)
  if barrier and barrier.valid then
    barrier.destroy()
  end
end

local function remove_barriers(record)
  for _, barrier in pairs(record.barriers or {}) do
    destroy_barrier(barrier)
  end
  record.barriers = nil
end

-- Places the barriers over the machinery, once; gates from before this layout get the new set.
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
end

local function partner_of(record)
  return record.partner and Gate.get(record.partner)
end

-- Static geometry for an immovable gate, cached on the record so the frequent portal scan never
-- crosses into C++ for position or surface or allocates search tables.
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

local function center(record)
  return geometry(record)
end

-- The capacitor, placed (or replaced) on demand so gates from older versions get one too.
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
  for _, signal in pairs(record.signals or {}) do
    if signal.valid then
      signal.destroy()
    end
  end
  if record.entry_control and record.entry_control.valid then
    record.entry_control.destroy()
  end
  if storage.station_gates then
    local id = record.unit_number or (record.entity and record.entity.valid and record.entity.unit_number)
    if id then
      storage.station_gates[id] = nil
    end
  end
  record.rails, record.edge_rail, record.arrive_rail, record.arrive_direction, record.station = nil, nil, nil, nil, nil
  record.signals, record.exit_signal, record.entry_control, record.entry_open = nil, nil, nil, nil
  record.depart_filter, record.depart_edge_y = nil, nil
  Routes.invalidate()
end

local function stop_transition(record)
  for _, fx in pairs(record.veil_fx or {}) do
    if fx.valid then
      fx.destroy()
    end
  end
  record.veil_fx = nil
end

local function remove_companions(record)
  ChargeArcs.stop(record)
  Gate.remove_railway(record)
  if record.capacitor and record.capacitor.valid then
    record.capacitor.destroy()
  end
  stop_transition(record)
  -- Render objects of earlier versions (lights_high) go too.
  for _, key in pairs({"body", "top", "veil", "veil_top", "veil_light", "lights", "lights_high", "map"}) do
    if record[key] and record[key].valid then
      record[key].destroy()
    end
  end
  record.capacitor, record.capacitor_idle = nil, nil
  record.body, record.lights, record.lights_high, record.lights_state, record.top = nil, nil, nil, nil, nil
  record.veil, record.veil_top, record.veil_light, record.map = nil, nil, nil, nil
end

-- The gate's store is a power bank (scripts/power_bank.lua, a copy of Warp Drive's; see
-- docs/power.md): charged through the capacitor, leaking 0.5 % of its size a second, with an
-- adaptive request. Opening spends 80 % of a full store; the rest is the reserve the upkeep runs
-- from while the network refills it. While a closed gate is not charging, its capacitor is zeroed
-- once and its exponential leak is evaluated analytically on demand (decay_from), so inactive gates
-- leave storage.active_gates on the next tick instead of ticking for an hour until empty.
local DECAY_PER_TICK = 1 - PowerBank.LEAK_PER_SECOND / 60
local VEIL_FORM_TICKS = 120

-- open means passage is available. These deadlines survive saving mid-startup.
function Gate.starting(record)
  return record.discharge_until ~= nil or (not record.open and record.veil_from ~= nil)
end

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

local function bank(record)
  local store = record.bank
  if not store then
    -- Gates from before the bank kept their charge on the record.
    store = {charge = record.charge or 0}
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
local OPTIONS = {}
local function collect(id, record, active)
  local spec = power()
  local cap = spec.capacity
  -- record.ready is the switch and circuit condition as apply() last read them, every few ticks.
  -- A frozen gate (Aquilo, unheated) does not charge at all; its store leaks down.
  local charging = (record.keep_charged and not record.frozen) or record.ready
  local load = record.open and spec.upkeep or 0
  local refill = record.open and spec.refill or spec.charge_rate
  local options = OPTIONS
  local store = bank(record)
  options.capacity, options.load = cap, load
  options.max_draw = charging and PowerBank.max_draw(cap, load, refill) or 0
  -- The ignition pulse comes from storage alone. While the veil forms the grid
  -- may cover leakage; normal upkeep and refilling begin when passage opens.
  if record.discharge_until then options.max_draw = 0
  elseif record.veil_from and not record.open then options.max_draw = PowerBank.leak(store.charge or 0) end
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
  record.capacitor_idle = nil
  local unit = capacitor(record)
  local requested = store.applied or 0
  local delivered = PowerBank.tick(store, unit, options) * 60
  if delivered == 0 and not record.open and not Gate.starting(record) and not unit.is_connected_to_electric_network() then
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
    PowerBank.enter_direct(store, unit, PowerBank.direct_need(options), cap)
    active[id] = nil
  end
end

-- Once a second: compares what each network's capacitors drew, from its flow statistics, with what
-- the gates' banks assumed (PowerBank.expected), and charges any shortfall to the direct banks there,
-- returning them to the adaptive request. The statistics are per network and prototype, so the
-- gates of one network are judged together: in a shortage the engine gives each the same share.
-- A network seen for the first time, or after it changed, is only measured, not judged.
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
function Gate.short_of_power(record)
  return record.open and not record.upkeep_ramping and (bank(record).received or 0) * 60 < power().upkeep * 0.999
end

-- What the gate draws from the network, in watts, split by use: the open portal's upkeep, the
-- store's leak, and charging. The draw covers the upkeep first and
-- the leak next; what is left charges the store. Averaged since the last call (a direct bank draws
-- its steady need), and kept for the rest of the tick so every open window shows the same figures.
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
  local upkeep = math.min(drawn, record.open and power().upkeep or 0)
  local leak = math.min(drawn - upkeep, PowerBank.leak(store.charge or 0))
  flow = {tick = game.tick, upkeep = upkeep, leak = leak, charging = math.max(0, drawn - upkeep - leak)}
  record.flow = flow
  return flow
end

-- The store's fill, 0 to 1.
function Gate.charge(record)
  return (bank(record).charge or 0) / capacity()
end

-- Whether a red or green wire reaches the gate: the window shows the circuit condition only then.
function Gate.wired(record)
  local entity = record.entity
  return entity.get_circuit_network(defines.wire_connector_id.circuit_red) ~= nil
    or entity.get_circuit_network(defines.wire_connector_id.circuit_green) ~= nil
end

-- Whether the circuit condition, if the gate uses one, lets it open. A condition left on a gate whose
-- wires were removed is ignored rather than read against no signals.
function Gate.circuit_allows(record)
  local behavior = record.entity.get_control_behavior()
  return not (behavior and behavior.circuit_enable_disable and behavior.disabled and Gate.wired(record))
end

-- Ground layouts each have cyan, alarm and frozen variations, then one unlit variation per layout
-- and one yellow (starting up) variation per layout (prototypes/entities.lua). The top companion has
-- the same five states.
-- Open/close changes the veil alone; the wall under the fading surface never changes layer.
local LAYOUT = {single = 1, right = 2, left = 3}
local function show_body(record, red, dark, starting)
  local layout = LAYOUT[record.railway] or 0
  local state = record.frozen and 3 or dark and 4 or starting and 5 or red and 2 or 1
  local variation = state == 4 and 13 + layout or state == 5 and 17 + layout or 3 * layout + state
  for key, name in pairs({body = BODY, top = TOP}) do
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
        name = name, position = {c.x, c.y + RING_Z}, force = gate.force, create_build_effect_smoke = false
      })
      entity.destructible = false
      record[key] = entity
    end
    local wanted = key == "body" and variation or state
    if entity.graphics_variation ~= wanted then
      entity.graphics_variation = wanted
    end
  end
end

-- Plays the portal forming or collapsing once (prototypes/entities.lua: opening forward over 128
-- ticks, closing as the same 15 frames in reverse over 72 ticks).
local TRANSITIONS = {opening = {frames = 16, ticks = 128}, closing = {frames = 15, ticks = 72}}
local function play_transition(record, name)
  stop_transition(record)
  local spec = TRANSITIONS[name]
  local speed = spec.frames / spec.ticks
  record.veil_fx = {
    rendering.draw_animation({
      animation = "bte-stargate-" .. name, target = record.entity, surface = record.entity.surface,
      render_layer = "elevated-higher-object", animation_speed = speed,
      -- Starts on the first frame whatever the tick.
      animation_offset = (spec.frames - (game.tick * speed) % spec.frames) % spec.frames,
      time_to_live = spec.ticks
    })
  }
end

-- The open portal's veil (prototypes/entities.lua): two companions on the ring's line, its back
-- part under every entity and its front part over them all, present only while open, once
-- the opening animation has played (record.veil_from); closing plays its collapse instead.
local function show_veil(record, was_visible)
  local visible = record.open or record.veil_from ~= nil
  if visible and not was_visible then
    play_transition(record, "opening")
  elseif was_visible and not visible then
    play_transition(record, "closing")
  end
  for key, name in pairs(VEIL) do
    local entity = record[key]
    if record.open and game.tick >= (record.veil_from or 0) and not (entity and entity.valid) then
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
    elseif not record.open and entity then
      if entity.valid then
        entity.destroy()
      end
      record[key] = nil
    end
  end
end

local function smoothstep(t) return t * t * (3 - 2 * t) end

-- Crest as the aperture fills, then ease into the steady cyan pool.
local function veil_intensity(settles_at, now)
  if not settles_at then return VEIL_LIGHT.intensity end
  local t = math.max(0, math.min(1, 1 - (settles_at - now) / VEIL_FORM_TICKS))
  local crest, peak = 0.8, 0.70
  if t <= crest then return peak * smoothstep(t / crest) end
  return peak + (VEIL_LIGHT.intensity - peak) * smoothstep((t - crest) / (1 - crest))
end

local function veil_glow(record, now)
  local light = record.veil_light
  if record.veil_from or record.open then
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
local function show_map(record)
  local sprite = record.open and "bte-stargate-map-open" or "bte-stargate-map"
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

-- Advance at most one phase per refresh: closed, discharging, forming, open.
local function advance_activation(record, store, spec, ready, now)
  local cap = spec.capacity
  if record.discharge_until then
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
    record.open = ready and (store.charge or 0) > 1
  elseif ready and (store.charge or 0) >= cap * FULL then
    record.discharge_tick, record.discharge_until = now, now + spec.discharge_ticks
    if record.next_arc_tick then record.next_arc_tick = math.min(record.next_arc_tick, now + 9) end
  end
end

local function update_arcs(record, store, spec, now)
  local charge = store.charge or 0
  if record.discharge_until then
    ChargeArcs.discharge(record, now, record.discharge_until - now, spec.discharge_ticks)
  elseif record.veil_from then
    ChargeArcs.forming(record, now, VEIL_FORM_TICKS - (record.veil_from - now))
  elseif record.ready and not record.open and charge > 0 and (store.received or 0) > PowerBank.leak(charge) / 60 then
    ChargeArcs.update(record, now, charge / spec.capacity)
  elseif record.last_arc_tick then
    ChargeArcs.stop(record)
  end
end

-- Sync companions only when the displayed state changes on frequent (quick)
-- updates. The forming veil is the exception: its illumination changes with time.
local SHOWN_RAILWAY = {single = 8, right = 16, left = 24}
local function apply(record, quick, now)
  if not quick then capacitor(record) end
  if record.can_freeze == nil then geometry(record) end
  now = now or game.tick
  local was_ready, was_open = record.ready, record.open
  local was_visible = was_open or record.veil_from ~= nil
  local was_starting = Gate.starting(record)
  local was_offgrid = record.offgrid
  local frozen = record.can_freeze and record.entity.frozen or false
  local ready = record.enabled and Gate.circuit_allows(record) and not frozen
  record.frozen, record.ready = frozen, ready
  local store, spec = bank(record), power()
  advance_activation(record, store, spec, ready, now)
  update_arcs(record, store, spec, now)
  local starting = not frozen and Gate.starting(record)
  -- Unlit while no power reaches a closed gate: it stands off the grid, or it is charging and the
  -- network delivered nothing on its last tick. Before its first tick (received nil) it is not judged.
  local offgrid = false
  if not frozen and not record.open and not starting then
    local unit = record.capacitor
    offgrid = not (unit and unit.valid and unit.is_connected_to_electric_network())
  end
  record.offgrid = offgrid
  if not quick or ready ~= was_ready or record.open ~= was_open or Gate.starting(record) ~= was_starting
      or (was_offgrid and not offgrid and (ready or (record.keep_charged and not frozen))) then
    wake(record)
  end
  if was_open ~= record.open or not quick then
    record.entity.disabled_by_script = not record.open
  end
  if record.open and not was_open then record.upkeep_ramping = true
  elseif not record.open then record.upkeep_ramping = nil end
  -- Red while a switched-on gate charges, or while an open one is short of power.
  local red = record.enabled and not frozen and (Gate.short_of_power(record)
    or (not record.open and not starting and (store.charge or 0) < spec.capacity * FULL))
  local dark = not frozen and not record.open and not starting
    and (offgrid or (red and store.received == 0))
  -- Everything the companions show, packed as an integer so the 3-tick poll allocates no strings.
  local shown = (SHOWN_RAILWAY[record.railway] or 0) + (red and 4 or 0) + (record.open and 2 or 0)
    + (record.veil_from and 1 or 0) + (frozen and 32 or 0) + (dark and 64 or 0) + (starting and 128 or 0)
  if quick and shown == record.shown and was_open == record.open then
    if record.veil_from then veil_glow(record, now) end
    return
  end
  record.shown = shown
  show_body(record, red, dark, starting)
  show_veil(record, was_visible)
  veil_glow(record, now)
  show_map(record)
  local visible = record.open or record.veil_from ~= nil
  if visible ~= was_visible then
    local c = center(record)
    record.surface.play_sound({path = visible and "bte-stargate-open" or "bte-stargate-close", position = c})
  end
  sync_barriers(record)
end

-- Brings a gate's state and companions up to date, as after a change of station mode.
Gate.refresh = apply

function Gate.register(entity)
  if not (entity and entity.valid) or storage.gates[entity.unit_number] then
    return
  end
  local record = {entity = entity, name = default_name(entity.surface), enabled = true, open = false}
  geometry(record)
  storage.gates[entity.unit_number] = record
  Destinations.clear_cache()
  apply(record)
end

local function unpair(record)
  local partner = partner_of(record)
  record.partner = nil
  if partner and partner.partner == record.entity.unit_number then
    partner.partner = nil
    apply(partner)
  end
  apply(record)
  Routes.invalidate()
end

local function busy_in_rail_transfer(record)
  return record ~= nil and Gate.in_rail_transfer ~= nil and Gate.in_rail_transfer(record)
end

-- Pairs two gates both ways, breaking their earlier pairs; `other` nil just unpairs. Refused while
-- Controllable Stargate Jumps is unresearched (for new pairings) or while a train transfer runs
-- through any affected gate.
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
    if not Gate.can_pair(record.entity.force) then
      return false, {"bte-stargate-gui.pair-locked"}
    end
  end
  local other_old = other and partner_of(other) or nil
  if busy_in_rail_transfer(record) or busy_in_rail_transfer(old_partner)
      or busy_in_rail_transfer(other) or busy_in_rail_transfer(other_old) then
    return false, {"bte-stargate-gui.transfer-in-progress"}
  end
  unpair(record)
  if other then
    unpair(other)
    record.partner = other.entity.unit_number
    other.partner = record.entity.unit_number
    apply(other)
  end
  apply(record)
  Routes.invalidate()
  return true
end

function Gate.partner(record)
  return partner_of(record)
end

function Gate.set_enabled(record, enabled)
  record.enabled = enabled
  apply(record)
end

function Gate.set_keep_charged(record, keep)
  record.keep_charged = keep
  wake(record)
end

function Gate.set_name(record, name)
  record.name = name
  -- The station of a gate in station mode carries its name (scripts/railway.lua).
  if record.station and record.station.valid and record.station.backer_name ~= name then
    record.station.backer_name = name
  end
  Routes.invalidate()
end

-- Every other gate of the record's force, by name, for the pairing selector.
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
local function prune(on_removed)
  for id, record in pairs(storage.gates) do
    if not record.entity.valid then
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
        unpair(record)
      end
    end
  end
end

function Gate.rebuild(on_removed)
  Gate.init_storage()
  prune(on_removed)
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({name = GATE})) do
      Gate.register(entity)
    end
  end
  for _, record in pairs(storage.gates) do
    -- Saves from 0.1.0, before the progression, keep their active pairings and station lines.
    local force = record.entity.force
    if force and force.valid and (record.partner ~= nil or record.railway ~= nil) then
      for _, tech_name in ipairs({EXPERIMENTAL_TECH, CONTROLLED_TECH}) do
        if force.technologies[tech_name] then
          force.technologies[tech_name].researched = true
        end
      end
      storage.experiment_completed[force.index] = true
      if record.railway ~= nil and force.technologies[RAIL_TECH] then
        force.technologies[RAIL_TECH].researched = true
      end
    end
    -- Placed afresh, so a configuration change also repairs any that went missing.
    record.search_filter, record.count_filter, record.can_freeze = nil, nil, nil
    geometry(record)
    remove_barriers(record)
    apply(record)
  end
  for index in pairs(storage.experiment_completed) do
    local force = game.forces[index]
    if force then
      Gate.record_jump(force)
    end
  end
  Routes.invalidate()
end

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

function Gate.removed(entity, on_removed)
  local id = entity.unit_number
  local record = storage.gates[id]
  if record then
    unpair(record)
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

-- Open, and with somewhere to send travellers: its partner, or a planet its force has visited.
function Gate.is_open(record)
  if not record.open then
    return false
  end
  return partner_of(record) ~= nil or Destinations.any(record.entity.force)
end

local function in_portal(record, position)
  geometry(record)
  local dy = position.y - (record.cy + RING_Z)
  return math.abs(position.x - record.cx) < PORTAL_HALF_WIDTH and dy > PORTAL_BACK and dy < PORTAL_FRONT
end

-- How far a traveller's collision box reaches from its centre in any direction.
local extents = {}
local function extent(name)
  local cached = extents[name]
  if not cached then
    local box = prototypes.entity[name].collision_box
    cached = math.max(-box.left_top.x, -box.left_top.y, box.right_bottom.x, box.right_bottom.y)
    extents[name] = cached
  end
  return cached
end

-- Where a gate receives a traveller (a prototype name, "character" by default): in front of its
-- portal (and west of the centre rail on a single-track station gate), its box just clear of the
-- zone, at the nearest free spot for its kind. Third result is true when a non-colliding spot fit.
function Gate.arrival(target, name)
  name = name or "character"
  geometry(target)
  local surface = target.surface
  local dx = target.railway == "single" and SINGLE_ARRIVAL_DX or 0
  local front = {x = target.cx + dx, y = target.cy + RING_Z + PORTAL_FRONT + extent(name) + ARRIVAL_MARGIN}
  local position = surface.find_non_colliding_position(name, front, 8, 0.1)
    or surface.find_non_colliding_position(name, front, 24, 0.5)
  return surface, position or front, position ~= nil
end

-- Where a character at `position` beside an open, paired gate is sent, or nil outside the portal.
function Gate.destination(record, position)
  local partner = partner_of(record)
  if not (record.open and partner and in_portal(record, position)) then
    return nil
  end
  return Gate.arrival(partner)
end

-- Updates every gate's barriers and calls `enter(entity, record)` for each traveller whose centre is
-- in an open portal. A character in a vehicle travels with the vehicle.
function Gate.update(enter)
  local now = game.tick
  local gates = storage.gates
  -- Same-version installs do not raise on_configuration_changed. Even an idle, disabled gate
  -- must select its new layout once; Factorio already removed the obsolete companion prototypes.
  if not storage.flat_gate_art then
    for _, record in pairs(gates) do
      record.shown, record.tracks, record.frost = nil, nil, nil
    end
    storage.flat_gate_art = true
  end
  for _, record in pairs(gates) do
    -- A switched-off gate is looked at too when it freezes or thaws, or joins or leaves a network,
    -- for its pictures.
    local unit = record.capacitor
    if record.entity.valid and (record.enabled or record.open or not record.shown
        or (record.can_freeze ~= false and record.entity.frozen ~= record.frozen)
        or (unit and unit.valid and unit.is_connected_to_electric_network() == (record.offgrid or false))) then
      apply(record, true, now)
      if record.open and (partner_of(record) ~= nil or Destinations.any(record.entity.force)) then
        geometry(record)
        local surface = record.surface
        if surface.count_entities_filtered(record.count_filter) > 0 then
          for _, entity in pairs(surface.find_entities_filtered(record.search_filter)) do
            if entity.valid and not (entity.type == "character" and entity.vehicle) and in_portal(record, entity.position) then
              enter(entity, record)
            end
          end
        end
      end
    end
  end
end

Gate.prune = prune

return Gate
