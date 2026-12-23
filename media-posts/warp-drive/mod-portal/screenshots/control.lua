-- Takes the gallery screenshots of the Warp Drive and the Growth Facility in a copy of the author's save
-- "Continents - warp drive - video demo" (screenshots.sh). Platform 2 is the ship of the Warp Drive video,
-- in flight; platform 8 is the ship of the Space Lab video.
local n = 0

---@param surface string
---@param position MapPosition
---@param zoom number
---@param name string
local function shot(surface, position, zoom, name)
  game.take_screenshot{surface = surface, position = position, resolution = {1920, 1080}, zoom = zoom, daytime = 0,
    show_entity_info = false, path = "buildings/" .. name .. ".png"}
end

-- The remote interface that the Warp Drive opens for its test mod.
local DRIVE = "bte-warp-drive-runtime-test"

script.on_event(defines.events.on_tick, function()
  n = n + 1
  local ship = assert(game.surfaces["platform-2"].platform)
  if n == 2 then
    -- The save is docked at the Solar System Edge. This puts the ship on its way to the Shattered Planet.
    local schedule = assert(ship.schedule)
    schedule.current = 5
    ship.schedule = schedule
    ship.paused = false
    ship.space_connection = "solar-system-edge-shattered-planet"
    ship.distance = 0.2
  end
  if n > 2 and n < 200 then ship.speed = 100 / 60 end
  if n == 120 then
    shot("platform-8", {-53.5, 89}, 1, "halls")
    shot("platform-8", {-53.5, 85}, 1.6, "halls-close")
    -- The engaged drive fills its reserve at once and jumps.
    assert(remote.call(DRIVE, "set_mode", ship.index, "warp"))
    assert(remote.call(DRIVE, "engage", ship.index))
    remote.call(DRIVE, "reserve_energy", ship.index, 1e15)
  elseif n == 700 then
    shot("platform-2", {0, -34}, 1.2, "warp-close")
  end
end)
