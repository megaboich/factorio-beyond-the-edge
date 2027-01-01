-- Logs what a save holds for planning a scene: gates, vehicles near them, and trains that use them.
-- `PLAN_CLIP=survey ./record.sh plan`.
local RAILS = require("clips").survey.rails
---@param ... Any?
local function line(...) log("SURVEY " .. table.concat({...}, " ")) end
local gates = {}
script.on_event(defines.events.on_tick, function()
  if storage.surveyed then return end
  storage.surveyed = true
  local p = game.players[1]
  local c = p.character or p.cutscene_character
  line("player", p.controller_type, c and c.surface.name or "?", c and serpent.line(c.position) or "?")
  for _, surface in pairs(game.surfaces) do
    for _, gate in pairs(surface.find_entities_filtered{name = "bte-stargate"}) do
      gates[gate.unit_number] = gate
    end
  end
  for id, gate in pairs(gates) do
    local s = remote.call("bte-stargate-test", "state", id)
    local partner = s.partner and gates[s.partner]
    local ps = partner and remote.call("bte-stargate-test", "state", s.partner)
    line("gate", id, gate.surface.name, serpent.line(gate.position), "'" .. s.name .. "'", "enabled", tostring(s.enabled),
      ---@cast partner -nil
      "open", tostring(s.open), "partner", ps and ("'" .. ps.name .. "' on " .. partner.surface.name) or "none")
    for _, v in pairs(gate.surface.find_entities_filtered{type = {"car", "spider-vehicle"}, position = gate.position, radius = 60}) do
      line("  vehicle", v.name, serpent.line(v.position), "driver", tostring(v.get_driver() ~= nil))
    end
  end
  -- Rails and signals around a point (`rails` in clips.lua's survey entry).
  local at = RAILS
  if at then
    for _, e in pairs(game.surfaces[at.surface].find_entities_filtered{position = at.position, radius = at.radius,
      type = {"straight-rail", "curved-rail-a", "curved-rail-b", "half-diagonal-rail", "rail-signal", "rail-chain-signal", "train-stop"}}) do
      line("rail", e.name, serpent.line(e.position), "dir", e.direction)
    end
  end
  -- LTN combinators and their signals.
  for _, surface in pairs(game.surfaces) do
    for _, e in pairs(surface.find_entities_filtered{name = "ltn-combinator"}) do
      local signals = {}
      local section = e.get_control_behavior().get_section(1)
      for i, f in pairs(section and section.filters or {}) do
        if f.value then signals[#signals + 1] = i .. "=" .. f.value.name .. ":" .. tostring(f.min) end
      end
      local stop = surface.find_entities_filtered{name = "logistic-train-stop", position = e.position, radius = 3}[1]
      line("ltnc", surface.name, serpent.line(e.position), stop and stop.backer_name or "?", table.concat(signals, " "))
    end
  end
  if p.vehicle and p.vehicle.train then line("player train", p.vehicle.train.id) end
  for _, train in pairs(game.train_manager.get_trains{}) do
    local schedule = train.schedule
    local stops = {}
    for i, r in pairs(schedule and schedule.records or {}) do stops[#stops + 1] = i .. ":" .. tostring(r.station) end
    local front = train.front_stock
    ---@cast front -nil
    line("train", train.id, front.surface.name, serpent.line(front.position), "cars", #train.carriages, "manual",
      tostring(train.manual_mode), "state", train.state, "current", schedule and schedule.current or 0, table.concat(stops, ", "))
  end
end)
