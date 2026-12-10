-- Warp Drive demo: the whole film, one real-time take of Starhopper leaving the Solar System
-- Edge for the Shattered Planet. Each step waits (`after` seconds, then `until`) and acts. Step
-- names are the marks the edit times its overlays by (overlays.txt).
--
-- Clicks land on the game's own windows at UI scale 1.25 (record.sh UI_SCALE), in 1080p pixels.
local D = require("director")

local DRIVE = {0, -32}
-- Drive window (centred by the game).
-- Positions below are measured in a plain 1920x1080 window and moved into the film (record.sh):
-- windows centred by the game sit D.CY higher, the surface list D.TOP higher and D.BORDER left.
local C, T = -D.CY, -D.TOP
local SWITCH, ENGAGE, DISENGAGE, CLOSE = {1104, 186 + C}, {624, 424 + C}, {940, 424 + C}, {1446, 126 + C}
-- Speed limit combinator window: its close button.
local COMB_CLOSE = {1208, 172 + C}
-- Surface list: its first row ("Space map").
local SPACE_MAP = {160 - D.BORDER, 118 + T}

local function click(p, ms) D.input("click", p[1], p[2], ms or 450) end
-- Moves the pointer out of the way at the bottom right, so no tooltip stays up.
local function away() D.input("move", 1880, 1050, 350) end

-- Places world point (wx, wy) at screen pixel (sx, sy) at zoom z.
local function at(wx, wy, z, sx, sy)
  return wx - (sx - 960) / (32 * z), wy - (sy - (540 - D.CY)) / (32 * z), z
end
-- Camera moves run at one zoom speed through the whole film, and quickly: a slow zoom over
-- Factorio's detailed sprites shimmers. `secs = true` times the move by its zoom change.
local ZOOM_SECS, MIN_SECS = 1.4, 1.0  -- seconds per e-fold of zoom; shortest move
local function frame(wx, wy, z, sx, sy, secs)
  local x, y = at(wx, wy, z, sx, sy)
  if secs == true then
    secs = math.max(MIN_SECS, ZOOM_SECS * math.abs(math.log(z / D.cam_now()[3])))
  end
  if secs then D.move(x, y, z, secs) else D.view(x, y, z) end
end
-- The widest zoom used: any wider and the ship loses its detail.
local Z_MIN = 0.45
-- The free area right of the surface list is centred at x = 1125.
local function on_drive(z, secs) frame(DRIVE[1], DRIVE[2], z, 1125, 560, secs) end
-- The cruise view: widest zoom, the drive 30% above the bottom edge, space ahead of the ship.
local function cruise(secs) frame(DRIVE[1], DRIVE[2], Z_MIN, 1125, 760, secs) end
-- The same zoom with the drive lower still: more of the asteroid field ahead.
local function field(secs) frame(DRIVE[1], DRIVE[2], Z_MIN, 1125, 1000, secs) end

local function speed_limit(v)
  local cb = D.combinator().get_control_behavior()
  local f = cb.sections[1].filters[1]
  f.min = v
  cb.sections[1].set_slot(1, f)
end
local function in_warp() return D.platform().name:find("WARP%-") ~= nil end
local function cleared_km()
  local pl = D.platform()
  return pl.space_connection and (pl.distance or 0) * pl.space_connection.length or 0
end
-- Opens the speed limit combinator, changes its value by script while the window is open (the edit
-- rings the slot at that moment), and closes it.
local function change_speed_limit(p, v)
  return {
    {p .. "-open", after = 4.5, run = function() D.open(D.combinator()) end},
    {p .. "-set", after = 2.0, run = function() speed_limit(v) end},
    {p .. "-close", after = 3.0, run = function() click(COMB_CLOSE, 400) end},
  }
end

-- The opening shot: the hub low in the picture, a strip of space ahead of the ship. In this
-- framing the hub is at (1125, 960) and the drive 32 tiles above it at (1125, 499).
local HUB_AT, DRIVE_AT = {1125, 960}, {1125, 499}
local function hub_wide(secs) frame(0, 0, Z_MIN, HUB_AT[1], HUB_AT[2], secs) end
-- The hub window's schedule: the play button of the Shattered Planet record (measured in the film).
local SHATTERED_GO = {1166, 783}
-- Clicking an entity needs the game's own hover selection, off otherwise so no box shows.
local function select_on(on)
  D.player().game_view_settings.update_entity_selection = on
  if not on then D.player().clear_selected_entity() end
end
-- The last shot, like the author's: the drive 40% from the left, a strip of space at the top.
local function last(secs) frame(DRIVE[1], DRIVE[2], 0.7, 768, 930, secs) end
local function charging()
  local st = remote.call("bte-warp-drive-runtime-test", "sound_state", D.platform().index)
  return st and (st.state == "charging" or st.state == "warp")
end
-- Engage warp with a real click on the button: the pointer rests on it first, a second real click
-- follows if the first was lost, and only then the test interface engages (logged).
local function engage_steps(p, wait, first)
  return {
    {p .. "-hover", after = wait, run = function() D.input("move", ENGAGE[1], ENGAGE[2], 600) end},
    {p, after = 0.9, run = function() if first then first() end click(ENGAGE, 80) end},
    {p .. "-retry", after = 0.6, run = function()
      if not charging() then D.log("%s click retried", p) click(ENGAGE, 80) end
    end},
    {p .. "-check", after = 0.6, run = function()
      away()
      if not charging() and D.engage() then D.log("%s click missed", p) end
    end},
  }
end
local function push(t, list) for _, x in ipairs(list) do t[#t + 1] = x end end

local steps = {
  setup = function()
    -- Two platforms fewer, so the surface list fits without a scroll bar.
    for _, pl in pairs(game.forces.player.platforms) do
      if pl.name == "Hopper 3" or pl.name == "Hopper 4" then pl.hub.die() end
    end
    D.set_mode("warp")
    -- 100 km/s: fast enough that asteroids drift through the opening shots.
    speed_limit(100)
    storage.cap = 100
    hub_wide()
  end,
  total = 60 * 370,

  -- Opening: black, the title, the ship fading in. Then the drive up close.
  {"title", after = 0},
  {"context", after = 7},
  {"zoom", after = 7, run = function() on_drive(1.15, true) end},
  {"drive", after = 2},
  -- Chapter 1: engaging warp. The drive window and its requirements.
  {"engaging", after = 6.5},
  {"window", after = 3.2, run = function() away() D.open(D.drive()) end},
  {"requirements", after = 1.2},
  {"window-close", after = 10, run = function() click(CLOSE, 500) end},
  {"set-off", after = 0.6},
  -- Set the course in the hub's schedule.
  {"to-hub", after = 3.4, run = function() hub_wide(true) end},
  {"hub-hover", after = 2.0, run = function() select_on(true) D.input("move", HUB_AT[1], HUB_AT[2] - 10, 500) end},
  {"hub-click", after = 1.0, run = function() D.input("click", HUB_AT[1], HUB_AT[2] - 10, 150) end},
  -- If a click missed (real input can lag), open the window by script so the take goes on.
  {"hub-open", after = 1.2, run = function()
    select_on(false)
    if D.player().opened ~= D.hub() then D.log("hub click missed") D.open(D.hub()) end
  end},
  {"course", after = 1.8, run = function() click(SHATTERED_GO, 500) end},
  {"course-set", after = 0.8, run = function() away() end},
  -- If the play button click missed, set the course by script (record 5 is the Shattered Planet).
  {"hub-close", after = 2.0, run = function()
    D.close()
    local pl = D.platform()
    local sch = pl.schedule
    if sch and (sch.current ~= 5 or pl.paused) then
      D.log("course click missed")
      sch.current = 5
      pl.schedule = sch
      pl.paused = false
    end
  end},
  -- The ship sets off; the drive window, opened with a click on the drive, tracks the clearance.
  {"departing", after = 2.0, run = function() select_on(true) D.input("move", DRIVE_AT[1], DRIVE_AT[2], 500) end},
  {"drive-click", after = 0.9, run = function() D.input("click", DRIVE_AT[1], DRIVE_AT[2], 150) end},
  {"drive-retry", after = 0.9, run = function()
    if D.player().opened ~= D.drive() then
      D.log("drive click retried")
      D.input("click", DRIVE_AT[1], DRIVE_AT[2], 80)
    end
  end},
  {"window1", after = 0.9, run = function()
    select_on(false) away()
    if D.player().opened ~= D.drive() then D.log("drive click missed") D.open(D.drive()) end
  end},
  {"clear", ["until"] = function() return cleared_km() > 1000 end},
}
push(steps, engage_steps("engage", 2.6, function() storage.cap = nil end))
push(steps, {
  {"charging", after = 0.1},
  {"close", after = 2.8, run = function() click(CLOSE, 500) end},
  {"core", after = 0.4, run = function() on_drive(0.9, true) end},
  {"widen", after = 2.4, run = function() cruise(true) end},
  {"jump", ["until"] = in_warp},
  -- In subspace: time to look around, the camera still.
  {"subspace", after = 2},
  {"back", after = 19, run = function() on_drive(1.15, true) end},
  {"window2", after = 1.6, run = function() D.open(D.drive()) end},
  {"window2-close", after = 11, run = function() click(CLOSE, 500) end},
  -- Raise the speed limit in the cruise view, so the faster stars show the change.
  {"limit", after = 0.8, run = function() cruise(true) end},
})
push(steps, change_speed_limit("raise", 250))
steps[#steps - 1].run = function() storage.cap = nil speed_limit(250) end
push(steps, {
  {"raised", after = 0.6, run = function() away() end},
  {"window3", after = 6, run = function() D.open(D.drive()) end},
  {"fast", ["until"] = function() return D.speed() > 245 end},
  {"window3-close", after = 11, run = function() click(CLOSE, 500) end},
  {"map-intro", after = 0.5},
  -- The space map, framed on the route by one wheel step out and one drag. The surface list fits
  -- without scrolling, so its first row opens the map directly (a wheel step over the list would
  -- zoom the map instead).
  {"map", after = 3.5, run = function() storage.free_camera = true end},
  {"map-open", after = 0.5, run = function() click(SPACE_MAP, 350) end},
  {"map-out", after = 0.8, run = function() D.input("scroll", 960, 540, -1) end},
  {"map-pan", after = 0.9, run = function() D.input("drag", 1880, 480, 518, 525, 900) end},
  {"map-hold", after = 1.6, run = function() away() end},
  {"map-still", after = 0.8, run = function() away() end},
  {"map-leave", after = 17, run = function() storage.free_camera = false cruise() end},
  -- Chapter 2: back to normal space, all in the cruise view. Slow down, watch the warp level
  -- fall, disengage.
  {"leaving", after = 0.6},
  {"danger", after = 4},
  {"slow", after = 5},
})
push(steps, change_speed_limit("lower", 70))
push(steps, {
  {"slowing", after = 0.6, run = function() away() end},
  {"window4", ["until"] = function() return D.speed() < 135 end, run = function() D.open(D.drive()) end},
  {"level", after = 1.5},
  {"safe", ["until"] = function() return D.speed() < 76 end},
  {"disengage", after = 2.2, run = function() click(DISENGAGE, 600) end},
  {"normal", after = 1.0, run = function()
    away()
    if in_warp() and remote.call("bte-warp-drive-runtime-test", "disengage", D.platform().index) then
      D.log("disengage click missed")
    end
  end},
  {"window4-close", after = 2.5, run = function() click(CLOSE, 500) end},
  {"asteroids", after = 0.4, run = function() away() field(true) end},
  {"asteroids-hold", after = 2.2},
  {"settle", after = 10, run = function() on_drive(1.15, true) end},
  -- Chapter 3: the tachyon detector. The boost keeps running until the last jump.
  {"tachyon", after = 3},
  {"window5", after = 3.5, run = function() D.open(D.drive()) end},
  {"detector", after = 2.5, run = function() click(SWITCH, 600) end},
  {"detector-on", after = 0.8, run = function() away() end},
  {"start-boost", after = 5, run = function() click(ENGAGE, 600) end},
  {"boost", after = 0.8, run = function() away() end},
  {"boost-hold", after = 1.2},
  {"window5-close", after = 26, run = function() click(CLOSE, 500) end},
  -- Finale: the last shot, back to warp mode, warp engaged again, and the credits over the jump.
  {"last", after = 2, run = function() last(true) end},
  {"again", after = 4},
  {"window6", after = 3, run = function() D.open(D.drive()) end},
  -- Switching back to warp mode also stops the boost. The detector layout is taller, so the
  -- window (centred) sits about 10 px higher: click the "Warp drive" label of the switch there.
  -- If the click missed, switch by script.
  {"warp-mode", after = 2.5, run = function() click({1180, 158}, 600) end},
  {"warp-mode-on", after = 1.0, run = function()
    away()
    if D.set_mode("warp") then D.log("mode click missed") end
  end},
})
push(steps, engage_steps("final-engage", 1.0))
push(steps, {
  {"final-close", after = 1.0, run = function() click(CLOSE, 400) end},
  -- The credits start as the window closes and scroll over the charge and the jump.
  {"credits", after = 0.4, run = function() storage.credits_tick = game.tick end},
  -- Full speed only once the jump is under way: a fast ship in normal space takes asteroid hits.
  {"final-jump", ["until"] = in_warp, run = function() speed_limit(250) end},
  {"end", ["until"] = function() return game.tick >= storage.credits_tick + 44.3 * 60 end},
})
return steps
