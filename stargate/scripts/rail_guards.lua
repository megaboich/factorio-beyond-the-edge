-- A single track serves arrivals and departures. Avoid taking a manual train straight back in.
local Station = require("scripts.rail_station")
local Guards = {}
local ARRIVAL_TICKS = 300

---@param car LuaEntity
---@param gate integer
function Guards.arrived(car, gate)
  storage.rail_guard[car.unit_number] = {tick = game.tick + ARRIVAL_TICKS, gate = gate}
end

-- A cut train can stand here indefinitely. Keep only the stock that could be admitted right here,
-- even on a train spanning two gates. Each lane owns at most one pocket of positions, with no polling.
---@param record StargateRecord?
---@param train LuaTrain
function Guards.stopped(record, train)
  local spec = record and Station.layout(record)
  if not (record and spec and record.entity.valid) then return end
  local filter = record.depart_filter or Station.departure_filter(record, spec.depart)
  local stopped = {}
  for _, car in pairs(record.entity.surface.find_entities_filtered(filter)) do
    if car.train == train and car.unit_number then
      stopped[car.unit_number] = car.position
      storage.rail_guard[car.unit_number] = nil
    end
  end
  if next(stopped) then record.stopped = stopped end
end

---@param car LuaEntity
---@param record StargateRecord
---@return boolean
function Guards.blocks(car, record)
  local unit = car.unit_number
  if not unit then return false end
  local stopped = record.stopped
  if stopped and stopped[unit] then
    local p, at = car.position, stopped[unit]
    if car.train.speed == 0 and p.x == at.x and p.y == at.y then return true end
    stopped[unit] = nil
  end
  local guard = storage.rail_guard[unit]
  if type(guard) ~= "table" then return false end
  if guard.cut then return car.train.speed == 0 end -- before the first maintenance pass on an older save
  return guard.gate == record.unit_number and game.tick < guard.tick
end

-- The 30-tick station pass reclaims expired entries. Expiry itself is exact in blocks().
function Guards.maintain()
  local guards = storage.rail_guard
  if not guards or not next(guards) then return end
  local tick = game.tick
  for unit, guard in pairs(guards) do
    if type(guard) ~= "table" then
      guards[unit] = nil
    elseif guard.cut then
      -- Convert guards from development saves once. New cuts never enter the timed table.
      local car, record = game.get_entity_by_unit_number(unit), storage.gates[guard.gate]
      if car and car.valid and car.train and car.train.manual_mode and car.train.speed == 0 and record then
        Guards.stopped(record, car.train)
      end
      guards[unit] = nil
    elseif guard.tick <= tick then
      guards[unit] = nil
    end
  end
end

return Guards
