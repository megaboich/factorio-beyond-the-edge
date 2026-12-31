-- Limbo capacity and physical parking are separate. A reservation promises room for the whole
-- train. Only a parked carriage owns a specific rail, until it leaves or is destroyed.
local Transfer = require("scripts.transfer")
local Parking = {}

local HIDDEN = "bte-stargate-rail-hidden"
-- Odd coordinates keep the rails on the grid. The westmost lane clears the vehicle parking area.
local X, WIDTH, ROW, LENGTH = 113, 4, 36, 32
local EDGE = Transfer.LIMBO_SIZE / 2 - 8
local LANES = math.floor((EDGE - X) / WIDTH) + 1
local ROWS = math.floor((2 * EDGE - LENGTH) / ROW) + 1
local CAPACITY = LANES * ROWS

-- Reconstruct the pool on configuration change. Also converts in-flight saves from the version
-- that assigned an array of physical slots at admission. Slot zero is a valid parking place.
---@param kept table<integer,boolean>?
function Parking.rebuild(kept)
  local pool = {next = 0, free = {}, reserved = 0}
  local used = {}
  for _, transfer in pairs(storage.rail_transfers) do
    if type(transfer.reserved) == "table" then transfer.reserved = #transfer.reserved end
    pool.reserved = pool.reserved + (transfer.reserved or 0)
    for _, entry in pairs(transfer.queue or {}) do
      if entry.car.valid and entry.slot then
        if kept then kept[entry.car.unit_number] = true end
        entry.car.train.speed = 0
        used[entry.slot] = true
        pool.next = math.max(pool.next, entry.slot + 1)
      else
        entry.slot = nil
      end
    end
  end
  for slot = pool.next - 1, 0, -1 do
    if not used[slot] then pool.free[#pool.free + 1] = slot end
  end
  storage.rail_slots, storage.rail_parked = pool, nil
end

---@return integer
function Parking.free()
  local pool = storage.rail_slots
  return CAPACITY - pool.next + #pool.free - pool.reserved
end

---@param slot integer
---@return number,number
local function coordinates(slot)
  return X + slot % LANES * WIDTH, 1 - EDGE + math.floor(slot / LANES) * ROW
end

-- A 32-tile track crosses at most two chunks. Request just those, once per column of chunks,
-- while the first carriage is still approaching. The engine can generate them between ticks.
---@param surface LuaSurface
---@param x number
---@param y number
---@return boolean
local function request(surface, x, y)
  local pending = false
  for at = y, y + LENGTH - 2, LENGTH - 2 do
    if not surface.is_chunk_generated({math.floor(x / 32), math.floor(at / 32)}) then
      surface.request_to_generate_chunks({x, at}, 0)
      pending = true
    end
  end
  return pending
end

---@param transfer GateTrain
---@param count integer
---@return boolean
function Parking.reserve(transfer, count)
  local pool = storage.rail_slots
  if Parking.free() < count then return false end
  local start = pool.next + pool.reserved - #pool.free
  pool.reserved = pool.reserved + count
  transfer.reserved = count
  local slot, limit = math.max(pool.next, start), start + count
  if slot < limit then
    local surface = Transfer.limbo_surface()
    while slot < limit do
      local x, y = coordinates(slot)
      request(surface, x, y)
      slot = slot + math.min(LANES - slot % LANES, math.ceil((32 - x % 32) / WIDTH))
    end
  end
  return true
end

---@param transfer GateTrain
function Parking.cancel(transfer)
  if transfer.reserved then
    local pool = storage.rail_slots
    pool.reserved = pool.reserved - transfer.reserved
    transfer.reserved = nil
  end
end

---@param entry {slot:integer?}
function Parking.release(entry)
  if entry.slot then
    local free = storage.rail_slots.free
    free[#free + 1] = entry.slot
    entry.slot = nil
  end
end

-- The first use of a slot lays the whole rail. A fast train can beat the asynchronous request,
-- and a deleted limbo can be recreated mid-trip. Force generation only on those cold misses.
---@param transfer {reserved:integer?}
---@return integer?,LuaSurface?,MapPosition.struct?
function Parking.take(transfer)
  local pool = storage.rail_slots
  if (transfer.reserved or 0) > 0 then
    transfer.reserved = transfer.reserved - 1
    pool.reserved = pool.reserved - 1
  elseif Parking.free() == 0 then
    return nil -- extra stock coupled on after acceptance
  end
  local slot = table.remove(pool.free)
  if not slot then
    slot = pool.next
    pool.next = slot + 1
  end
  local surface = Transfer.limbo_surface()
  local x, y = coordinates(slot)
  if not surface.find_entity(HIDDEN, {x, y}) then
    if request(surface, x, y) then surface.force_generate_chunk_requests() end
    for dy = 0, LENGTH - 2, 2 do
      surface.create_entity({name = HIDDEN, position = {x, y + dy}, direction = defines.direction.north,
        force = "neutral", create_build_effect_smoke = false})
    end
  end
  return slot, surface, {x = x, y = y + LENGTH / 2 - 1}
end

-- Restore the credit before another transfer can claim it during a clone retry.
---@param transfer GateTrain
---@param slot integer
function Parking.retry(transfer, slot)
  Parking.release({slot = slot})
  transfer.reserved = (transfer.reserved or 0) + 1
  storage.rail_slots.reserved = storage.rail_slots.reserved + 1
end

return Parking
