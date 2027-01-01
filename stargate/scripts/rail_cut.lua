local Gate = require("scripts.gate")
local Guards = require("scripts.rail_guards")
local Hazards = require("scripts.hazards")
local Riders = require("scripts.rail_riders")
local Station = require("scripts.rail_station")
local Notices = require("scripts.notices")
local Wrecks = require("scripts.rail_wrecks")
local Cut = {}

-- A train whose sending gate failed. What is out by then stops behind the partner, and players are told
-- once it stands (finish_arrived()).
---@class GateCut
---@field gate string The sending gate's name.
---@field force integer The sending gate's force.
---@field rear string? A map link to what stayed behind, if anything did.
---@field lost string? A map link to where a carriage was destroyed, if one was.
---@field reported boolean?
---@field wrecked string? The name of the destroyed carriage.
---@field flashed boolean? Whether the flash before that wreck has started.
---@field wreck_at integer? When its other half comes out of the partner, as a wreck, once the ring is clear.
---@field whole boolean? Nothing had gone in yet and nothing was lost.

-- Where the front half of a cut train stops: its rear this far south of the gate's centre, just past the
-- edge. One that is pushed by hand stops as soon as it is clear of the ring, as it ignores red signals.
local CUT_STOP, CUT_STOP_PUSHED = Station.EDGE, Station.RING_PLANE + 1
-- Over how many tiles it brakes, at least, and for each tile a tick of its speed: about 25 ticks at SPEED,
-- 16 at MAX_SPEED.
local BRAKE_MIN, BRAKE_PER_SPEED = 4, 8
-- Where the wreck of the carriage that was cut through lies behind the partner, from the gate's centre:
-- its middle just south of the ring.
local CUT_WRECK = Station.RING_PLANE + 1.5
-- Tiles: how far to each side and to the front the wrecks of a lost train lie.
local PILE_WIDTH, PILE_DEPTH = 1, 2
-- Tiles a tick: the slowest it moves on to where it brakes.
local CUT_SPEED = 0.1
-- Tiles: near enough to that place to count as there.
local CUT_NEAR = 0.05

-- How far the rear of a cut train's front half still is from where it stops.
---@param transfer GateTrain
---@param target StargateRecord
---@return number
local function cut_distance(transfer, target)
  local stop = transfer.pushing and CUT_STOP_PUSHED or CUT_STOP
  return Station.center(target).y + stop - transfer.last.bounding_box.left_top.y
end

-- Its speed on the way there: steady at first, then braking evenly.
---@param transfer GateTrain
---@param target StargateRecord
---@param speed number
---@return number
function Cut.speed(transfer, target, speed)
  speed = math.max(speed, CUT_SPEED)
  local left = math.max(0, cut_distance(transfer, target))
  return math.min(left, speed * math.min(1, math.sqrt(left / math.max(BRAKE_MIN, BRAKE_PER_SPEED * speed))))
end

---@param transfer GateTrain
---@param target StargateRecord
---@return boolean
function Cut.moving(transfer, target)
  local last = transfer.last
  return not transfer.halted and last and last.valid and cut_distance(transfer, target) > CUT_NEAR or false
end

-- The wreck belongs to this hop, even if another gate has already stopped the same train and
-- reported the cut. Only the wreck releases this receiver without the usual three-second wait.
---@param transfer GateTrain
---@param target StargateRecord
---@param tick integer
function Cut.release_wreck(transfer, target, tick)
  local cut = transfer.cut
  if not (cut and cut.wreck_at and cut.wrecked and tick >= cut.wreck_at) then return end
  cut.wreck_at = nil
  local c, spec = Station.center(target), Station.layout(target)
  Wrecks.blow_up(target.entity.surface, cut.wrecked, {x = c.x + (spec and spec.arrive or 0), y = c.y + CUT_WRECK})
  if transfer.holding then Gate.end_receive(transfer.to, true) end
  transfer.holding = nil
end

-- Where a carriage that was in transit when the gate failed is wrecked: the first in the ring, the others piled
-- up around it, but still on the gate, clear of a front half that stopped there.
---@param target StargateRecord
---@param first boolean?
---@return MapPosition.struct
function Cut.pile(target, first)
  local c, spec = Station.center(target), Station.layout(target)
  local at = {x = c.x + (spec and spec.arrive or 0), y = c.y + CUT_WRECK}
  if not first then
    at.x, at.y = at.x + (math.random() * 2 - 1) * PILE_WIDTH, at.y + math.random() * PILE_DEPTH
  end
  return at
end

-- Selecting a stop can start the train. Stop it after restoring its schedule, including after the
-- last coupling on the upstream side of a chain.
---@param train LuaTrain
---@param record StargateRecord?
function Cut.stop(train, record)
  train.manual_mode = true
  train.speed = 0
  Guards.stopped(record, train)
end

-- Keeps a front half where it has stopped until its transfer ends and gives it its schedule back.
---@param transfer GateTrain
function Cut.hold(transfer)
  local last = transfer.last
  local train = last and last.valid and last.train
  if train and not (train.manual_mode and train.speed == 0) then
    train.manual_mode, train.speed = true, 0
  end
end

-- The next gate has the front half. It stops the train and tells players where. The wrecks stay here.
---@param transfer GateTrain
---@param forward GateTrain
function Cut.hand_on(transfer, forward)
  local cut = transfer.cut
  if not cut or cut.reported then return end
  forward.cut = {gate = cut.gate, force = cut.force, rear = cut.rear, lost = cut.lost}
  cut.reported = true
end

-- Tells players that a train was cut, and where its halves stand. `front` is a map link to the half that
-- came out, if any did.
---@param transfer GateTrain
---@param front string?
function Cut.report(transfer, front)
  local cut = transfer.cut
  if not cut or cut.reported then return end
  cut.reported = true
  local target = Gate.get(transfer.to)
  local forces = {transfer.force and game.forces[transfer.force], game.forces[cut.force]}
  if target and target.entity.valid then forces[#forces + 1] = target.entity.force end
  local gate = Notices.gate(cut.gate)
  if cut.whole then
    Notices.send(forces, "train-stopped", gate, cut.rear)
  elseif front and cut.rear then
    Notices.send(forces, "train-cut", gate, front, cut.rear)
  elseif front or cut.rear then
    Notices.send(forces, "train-cut-end", gate, front or cut.rear)
  else
    Notices.send(forces, "train-cut-lost", gate, cut.lost)
  end
end

---@param car LuaEntity
---@return string
function Cut.place(car)
  return Notices.place(car.surface, car.position)
end

-- The engine may have moved a rear edge past the plane since the last departure step. Park a
-- fully crossed carriage, spare one still outside, and destroy a straddling or unpaid one.
---@param transfer GateTrain
---@param record StargateRecord
---@param front LuaEntity
---@param park fun(transfer:GateTrain, record:StargateRecord, front:LuaEntity):boolean
---@return LuaEntity?,string?,string?
function Cut.divide(transfer, record, front, park)
  local plane, box = Station.center(record).y + Station.RING_PLANE, front.bounding_box
  if box.left_top.y >= plane then return front end
  local rest = front.get_connected_rolling_stock(defines.rail_direction.front)
    or front.get_connected_rolling_stock(defines.rail_direction.back)
  if not transfer.unpaid and box.right_bottom.y <= plane and park(transfer, record, front) then return rest end
  local driver, lost, name = Riders.eject(front), Cut.place(front), front.name
  Wrecks.blow_up(front.surface, name, front.position)
  front.destroy({raise_destroy = true})
  if driver and driver.valid then Hazards.destroy(driver, record.entity) end
  return rest, lost, name
end

return Cut
