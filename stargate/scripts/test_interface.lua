local Gate = require("scripts.gate")
local CircuitSignals = require("scripts.circuit_signals")
local Circuits = require("scripts.circuits")
local Gui = require("scripts.gui")
local Transfer = require("scripts.transfer")
local Destinations = require("scripts.destinations")
local Railway = require("scripts.railway")
local Parking = require("scripts.rail_parking")
local Riders = require("scripts.rail_riders")
local Routes = require("scripts.routes")
local Review = require("scripts.settings_review")
local Progression = require("scripts.progression")
local Notices = require("scripts.notices")

---@param rebuild fun()
return function(rebuild)
  ---@class StationTestGate : StargateRecord
  ---@field station LuaEntity
  ---@field rails LuaEntity[]

  -- Mutating test calls require a live fixture. State queries can also probe removed gates.
  ---@param id integer
  ---@return StargateRecord
  local function fixture(id)
    return assert(Gate.get(id))
  end

  -- A chunk list ({{x, y}, ...}) as a "charted" check for Destinations, or nil.
  ---@param charted integer[][]?
  ---@return GateCharted?
  local function charted_set(charted)
    if not charted then
      return nil
    end
    local set = {}
    for _, chunk in pairs(charted) do
      set[chunk[1] .. "," .. chunk[2]] = true
    end
    ---@param chunk GateChunk
    ---@return boolean
    return function(_, chunk) return set[chunk.x .. "," .. chunk.y] == true end
  end

  -- Nothing can read a force's chat back, so keep what was sent to it.
  local send = Notices.send
  ---@param forces (LuaForce?)[]
  ---@param key string
  ---@param ... LocalisedString
  ---@diagnostic disable-next-line: duplicate-set-field
  Notices.send = function(forces, key, ...)
    storage.test_messages = storage.test_messages or {}
    local told = {}
    for _, force in pairs(forces) do
      if not told[force.index] then
        told[force.index] = true
        storage.test_messages[#storage.test_messages + 1] = {force = force.name, key = "bte-stargate-notice." .. key, gate = (...),
          args = {...}}
      end
    end
    send(forces, key, ...)
  end

  remote.add_interface("bte-stargate-test", {
    -- The messages sent since the last call.
    ---@return {force:string,key:string,gate:LocalisedString,args:LocalisedString[]}[]
    messages = function()
      local sent = storage.test_messages or {}
      storage.test_messages = nil
      return sent
    end,
    -- The gate the circuit address selects.
    ---@param id integer
    ---@return integer?
    addressed = function(id)
      local other = Gate.address(fixture(id))
      return other and other.unit_number
    end,
    ---@param id integer
    ---@param name string
    set_name = function(id, name)
      Gate.set_name(fixture(id), name)
    end,
    -- The gate networks Cybersyn 2 sees, as surface name to the name of its network's first surface.
    -- The trains Cybersyn 2 has handed over that are still on their way, or were lost.
    cybersyn_records = function()
      local count = 0
      local cs = storage.cybersyn
      for _, list in pairs({cs and cs.trains or {}, cs and cs.moving or {}, cs and cs.failed or {}}) do
        for _ in pairs(list) do
          count = count + 1
        end
      end
      return count
    end,
    cybersyn_networks = function()
      local result = {}
      for surface, root in pairs(storage.cybersyn and storage.cybersyn.networks or {}) do
        result[game.surfaces[surface].name] = game.get_surface(root).name
      end
      return result
    end,
    ltn_links = function()
      return table_size(storage.ltn and storage.ltn.links or {})
    end,
    ltn_records = function()
      local ltn = storage.ltn
      return table_size(ltn and ltn.homes or {}) + table_size(ltn and ltn.moving or {}) + table_size(ltn and ltn.cuts or {})
    end,
    -- Other deliveries may still be running when the cut train stops.
    ---@param train LuaTrain
    ---@return boolean
    dispatcher_tracks = function(train)
      local cs, ltn = storage.cybersyn, storage.ltn
      if cs and cs.trains[train.id] or ltn and (ltn.homes[train.id] or ltn.cuts and ltn.cuts[train.id]) then return true end
      for _, car in pairs(train.carriages) do
        if cs and cs.moving[car.unit_number] or ltn and ltn.moving[car.unit_number] then return true end
      end
      return false
    end,
    ---@param id integer
    ---@return GateTestState?
    state = function(id)
      local record = Gate.get(id)
      return record and {name = record.name, partner = record.partner, enabled = record.enabled, open = record.open,
        id = record.id, duplex = record.duplex or false, locked = Gate.locked(record), cooldown = Gate.cooldown(record),
        signals = Gate.signals(record), activate = record.activate, deactivate = record.deactivate,
        last_shutdown = record.last_shutdown, railway = record.railway, receiving = record.receiving,
        console = record.console and record.console.valid and record.console.color or nil,
        console_incoming = record.console_incoming ~= nil and record.console_incoming.valid,
        console_charge = record.console_charge and record.console_charge.valid
          and {step = record.console_charge.graphics_variation, color = record.console_charge.color} or nil}
    end,
    ---@param a integer
    ---@param b integer?
    ---@return boolean,LocalisedString?
    pair = function(a, b)
      return Gate.pair(fixture(a), b and Gate.get(b))
    end,
    ---@param id integer
    ---@param duplex boolean
    ---@return boolean,LocalisedString?
    set_duplex = function(id, duplex)
      return Gate.direction(fixture(id), duplex)
    end,
    ---@param id integer
    ---@param ticks integer
    elapsed = function(id, ticks)
      local link = Gate.get(id).link
      link.opened = game.tick - ticks
    end,
    ---@param force string
    ---@return boolean
    can_station = function(force)
      return Railway.can_enable(game.forces[force])
    end,
    rebuild = rebuild,
    ---@param a integer
    ---@param b integer?
    ---@param mode GateLayout?
    force_legacy_state = function(a, b, mode)
      local ra, rb = Gate.get(a), b and Gate.get(b) or nil
      if ra and rb then
        ra.partner, rb.partner = b, a
      end
      if ra and mode then
        ra.railway = mode
      end
      for _, record in pairs({ra, rb}) do
        storage.addresses[record.id], record.id = nil, nil
      end
    end,
    ---@param id integer
    ---@param enabled boolean
    ---@return boolean,LocalisedString?
    set_enabled = function(id, enabled)
      return Gate.set_enabled(fixture(id), enabled)
    end,
    ---@param id integer
    ---@param keep boolean
    set_keep_charged = function(id, keep)
      Gate.set_keep_charged(fixture(id), keep)
    end,
    rail_transfers = function()
      return #storage.rail_transfers
    end,
    -- Whether a train has been accepted from or to this gate and has not finished crossing.
    ---@param id integer
    ---@return boolean
    in_rail_transfer = function(id)
      return not not Gate.in_rail_transfer(fixture(id))
    end,
    free_slots = Parking.free,
    -- Recreate the old dense queue and concrete reservations mid-crossing. The next tick must
    -- upgrade them even on a same-version install, without a configuration change.
    legacy_parking = function()
      local pool = storage.rail_slots
      for _, transfer in pairs(storage.rail_transfers) do
        local queue, reserved = {}, {}
        for i = transfer.next_out, transfer.sent do queue[#queue + 1] = transfer.queue[i] end
        for i = 1, transfer.reserved or 0 do
          reserved[i] = table.remove(pool.free)
          if not reserved[i] then
            reserved[i] = pool.next
            pool.next = pool.next + 1
          end
        end
        transfer.queue, transfer.reserved = queue, reserved
        transfer.next_out, transfer.sent, transfer.forward = nil, nil, nil
      end
      pool.reserved, storage.rail_receiving = nil, nil
      storage.rail_riders, storage.rail_viewers = nil, nil
    end,
    rider_disconnect = Riders.disconnect,
    rider_reconnect = Riders.reshow,
    -- Takes parking slots until `leave` are free, or gives back those taken (`leave` nil).
    ---@param leave integer?
    hog_slots = function(leave)
      local pool = storage.rail_slots
      if leave then
        local taken = math.max(0, Parking.free() - leave)
        storage.test_hogged = (storage.test_hogged or 0) + taken
        pool.reserved = pool.reserved + taken
      else
        pool.reserved = pool.reserved - (storage.test_hogged or 0)
        storage.test_hogged = nil
      end
    end,
    -- The carriages parked in limbo by transfers out of or into a gate on surface `name`.
    ---@param name string
    ---@return LuaEntity[]
    parked = function(name)
      local cars = {}
      for _, transfer in pairs(storage.rail_transfers) do
        local from, to = Gate.get(transfer.from), Gate.get(transfer.to)
        if from and from.entity.surface.name == name or to and to.entity.surface.name == name then
          for _, entry in pairs(transfer.queue or {}) do
            if entry.car.valid then
              cars[#cars + 1] = entry.car
            end
          end
        end
      end
      return cars
    end,
    rail_guards = function()
      return table_size(storage.rail_guard or {})
    end,
    active_gates = function()
      return table_size(storage.active_gates or {})
    end,
    exits = function()
      return table_size(storage.exits or {})
    end,
    ---@param id integer
    ---@return boolean?
    keep_charged = function(id)
      local record = Gate.get(id)
      return record and record.keep_charged == true
    end,
    -- A color checkbox of the window: `side` is "input" or "output", `color` "red" or "green".
    ---@param id integer
    ---@param side "input"|"output"
    ---@param color "red"|"green"
    ---@param on boolean
    set_network = function(id, side, color, on)
      Circuits.set_network(fixture(id), side, color, on)
    end,
    -- Circuit settings as the window sets them: "address_on" or "read_on" to a boolean, or "signal"
    -- with a key (G or an output) and a SignalID, nil to clear it.
    ---@param id integer
    ---@param field string
    ---@param value Any?
    ---@param signal SignalID?
    set_circuit = function(id, field, value, signal)
      local record = Gate.get(id)
      if field == "signal" then
        ---@cast value string
        Circuits.set_signal(fixture(id), value, signal)
      else
        record[field] = value
      end
    end,
    ---@param id integer
    ---@param signal SignalID?
    ---@param comparator_index integer
    ---@param constant_text string
    ---@param key string
    write_condition_values = function(id, signal, comparator_index, constant_text, key)
      key = key or "activate"
      Gui.set_condition(fixture(id), key, "first_signal", signal)
      Gui.set_condition(fixture(id), key, "comparator", CircuitSignals.COMPARATORS[comparator_index])
      Gui.set_condition(fixture(id), key, "constant", CircuitSignals.parse_constant(constant_text) or 0)
      -- Tests write a condition to use it, as a player ticks its box.
      Gui.use_condition(fixture(id), key or "activate", true)
    end,
    selection_changed = Gui.on_selection_changed,
    -- Runs a window handler, as after a player's edit.
    ---@param name string
    ---@param event {name:defines.events,player_index:integer,element:LuaGuiElement?}
    gui_event = function(name, event)
      Gui[name](event)
    end,
    -- Opens a gate's window as a click would; graphics probes screenshot it.
    ---@param player_index integer
    ---@param id integer
    open_window = function(player_index, id)
      Gui.on_opened({player_index = player_index, entity = Gate.get(id).entity})
    end,
    -- Answers the settings review for a force without a player.
    ---@param states GateSettings
    ---@return LocalisedString[]
    review_changes = function(states)
      return Review.changes(states)
    end,
    ---@param states GateSettings
    review_apply = function(states)
      Review.apply(states)
    end,
    -- Runs an update of a save that has reviewed only the settings in `seen`, or none. Returns the values
    -- the review then shows.
    ---@param seen table<string,boolean>?
    ---@return GateSettings
    update_settings = function(seen)
      storage.reviewed_settings = seen
      if not seen then storage.applied_settings = nil end
      Review.configuration_changed()
      return storage.applied_settings
    end,
    review_cancel = function()
      Review.cancel()
      return storage.review_held == nil
    end,
    ---@param key string
    ---@param value Any?
    set_setting = function(key, value)
      local states = {}
      for _, k in ipairs({"deadly-kawoosh", "allow-two-way", "allow-double-track", "allow-multiple-gates", "allow-unlimited", "easy-research", "travel-cost"}) do
        states[k] = settings.global["bte-stargate-" .. k].value
      end
      states[key] = value
      Review.apply(states)
    end,
    ---@param force string
    ---@param key string
    ---@return boolean
    has_research = function(force, key)
      return Progression.has(game.forces[force], key)
    end,
    downgrades = function()
      return table_size(storage.downgrades or {})
    end,
    -- on: true to spare every burst, or a list of the only surface names where it stays deadly.
    ---@param on boolean|table<integer,boolean>|string[]
    harmless_kawoosh = function(on)
      if type(on) == "table" then
        local set = {}
        for _, name in pairs(on) do set[game.surfaces[name].index] = true end
        on = set
      end
      storage.test_harmless_kawoosh = on or nil
    end,
    -- Ticks a checkbox or presses a button in the settings review through its real handlers.
    ---@param player_index integer
    ---@param name string
    ---@param state boolean?
    ---@return boolean
    review_gui = function(player_index, name, state)
      local window = game.get_player(player_index).gui.screen.bte_stargate_review_window
      ---@param element LuaGuiElement
      ---@return LuaGuiElement?
      local function find(element)
        if element.name == name then return element end
        for _, child in pairs(element.children) do
          local found = find(child)
          if found then return found end
        end
      end
      local element = window and find(window)
      if not element then return false end
      local event = {element = element, player_index = player_index}
      if state ~= nil then
        element.state = state
        return Review.on_checked(event)
      end
      return Review.on_click(event)
    end,
    ---@param player_index integer
    show_review = function(player_index)
      local states = {}
      for _, key in ipairs({"deadly-kawoosh", "allow-two-way", "allow-double-track", "allow-multiple-gates", "allow-unlimited", "easy-research", "travel-cost"}) do
        states[key] = settings.global["bte-stargate-" .. key].value
      end
      Review.show(game.players[player_index], states)
    end,
    -- As if changed under Mod settings by a player.
    ---@param key string
    ---@param value Any?
    change_setting = function(key, value)
      settings.global["bte-stargate-" .. key] = {value = value}
    end,
    ---@param id integer
    ---@param mode GateLayout?
    ---@return boolean,LocalisedString?
    set_station = function(id, mode)
      return Railway.set_mode(fixture(id), mode)
    end,
    -- Makes a station gate look built by an earlier layout: no hidden rails, the station at the ring.
    ---@param id integer
    forget_layout = function(id)
      local record = Gate.get(id)
      ---@cast record StationTestGate
      for _, rail in pairs(record.rails) do
        if rail.valid and rail.name == "bte-stargate-rail-hidden" then
          rail.destroy()
        end
      end
      record.station.teleport({record.station.position.x, record.station.position.y - 4})
      record.rail_layout = nil
    end,
    ---@param id integer
    ---@return LuaEntity?
    station = function(id)
      return Railway.station(fixture(id))
    end,
    ---@param entity LuaEntity
    ---@param id integer
    ---@return boolean
    can_enter = function(entity, id)
      return Transfer.can_enter(entity, {unit_number = id})
    end,
    ---@param entity LuaEntity
    ---@param id integer
    mark_arrived = function(entity, id)
      Transfer.mark_arrived(entity, Gate.get(id).entity)
    end,
    ---@param id integer
    ---@return boolean?
    is_open = function(id)
      return Gate.is_open(fixture(id))
    end,
    -- Reads or writes one field of a gate's record, for audits of internal state.
    ---@param id integer
    ---@param key string
    ---@return unknown
    field = function(id, key)
      local record = Gate.get(id)
      return record and record[key]
    end,
    ---@param id integer
    ---@param key string
    ---@param value Any?
    set_field = function(id, key, value)
      Gate.get(id)[key] = value
    end,
    -- Each route link as "from gate id>to gate id".
    route_links = function()
      local list = {}
      for _, link in ipairs(Routes.get().links) do
        list[#list + 1] = link.gate.id .. ">" .. link.partner.id
      end
      return list
    end,
    ---@param id integer
    ---@param signal SignalID?
    ---@return number?
    circuit_input = function(id, signal)
      return Circuits.input(fixture(id), signal)
    end,
    ---@param id integer
    ---@return {activate:CircuitCondition?,deactivate:CircuitCondition?}
    circuits_init = function(id)
      Circuits.init(fixture(id))
      local record = Gate.get(id)
      ---@cast record -nil
      return {activate = record.activate, deactivate = record.deactivate}
    end,
    enforce = function()
      Review.enforce()
    end,
    ---@param id integer
    ---@return number
    charge = function(id)
      return Gate.charge(fixture(id))
    end,
    -- Empties the store and returns what arrived from the network in the last update.
    ---@param id integer
    ---@return number
    take_charge = function(id)
      return Gate.take_charge(fixture(id))
    end,
    ---@param id integer
    ---@param joules number
    set_charge = function(id, joules)
      local store = Gate.get(id).bank
      store.charge = joules
      store.decay_from = nil
    end,
    -- Spends a travel cost from the store, as a traveler does.
    ---@param id integer
    ---@param joules number
    spend = function(id, joules)
      if not Gate.spend(fixture(id), joules) then Gate.overdraw(fixture(id)) end
    end,
    ---@param id integer
    ---@return GateBank
    bank = function(id)
      return Gate.get(id).bank
    end,
    ---@param id integer
    ---@return {tick:integer,upkeep:number,leak:number,charging:number}
    power_flow = function(id)
      return Gate.power_flow(fixture(id))
    end,
    ---@param id integer
    ---@return {state:string,rate:number,eta:number?}
    charge_state = function(id)
      local state, rate, eta = Gate.charge_state(fixture(id))
      return {state = state, rate = rate, eta = eta}
    end,
    ---@param force string
    ---@return string[]
    destinations = function(force)
      local names = {}
      for _, surface in pairs(Destinations.surfaces(game.forces[force])) do
        names[#names + 1] = surface.name
      end
      return names
    end,
    -- `charted`, if given, lists the chunks to treat as charted ({{x, y}, ...}); headless runs never chart.
    ---@param force string
    ---@param surface string
    ---@param charted integer[][]?
    ---@return integer
    uncharted_candidates = function(force, surface, charted)
      return Destinations.candidate_count(game.forces[force], game.surfaces[surface], charted_set(charted))
    end,
    ---@param force string
    ---@param surface string
    ---@param name string?
    ---@param charted integer[][]?
    ---@return {x:number,y:number}?
    random_location = function(force, surface, name, charted)
      local position = Destinations.location(game.forces[force], game.surfaces[surface], name, charted_set(charted))
      return position and {x = position.x or position[1], y = position.y or position[2]}
    end,
    ---@param id integer
    ---@param x number
    ---@param y number
    ---@return {surface:string,x:number,y:number}?
    destination = function(id, x, y)
      local surface, position = Gate.destination(fixture(id), {x = x, y = y})
      ---@cast position -nil
      return surface and {surface = surface.name, x = position.x or position[1], y = position.y or position[2]}
    end
  })
end
