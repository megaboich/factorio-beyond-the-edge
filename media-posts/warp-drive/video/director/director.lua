-- The director's helpers and step runner. All state lives in storage.
local D = {}

D.PLATFORM = "Starhopper"
-- record.sh films a 1920x1080 area of a larger window: HIDE_TOP px are left out above it and
-- BORDER px on the other sides. The window's centre is therefore CY px above the film's centre.
local VIEW = require("view")
D.CY = (VIEW.hide_top - VIEW.border) / 2
D.TOP, D.BORDER = VIEW.hide_top, VIEW.border
local PRE = 90  -- ticks of black at the start, so the edit finds the first frame

local function ease(f) return f * f * (3 - 2 * f) end

function D.platform()
  for _, pl in pairs(game.forces.player.platforms) do
    if pl.name:find(D.PLATFORM, 1, true) == 1 then return pl end
  end
end

function D.surface() return D.platform().surface end
function D.drive() return D.surface().find_entities_filtered{name = "bte-warp-drive-controller"}[1] end
-- The speed limit: the constant combinator beside the drive, sending V (epic) in km/s.
function D.combinator() return D.surface().find_entities_filtered{name = "constant-combinator", position = {5.5, -38.5}}[1] end
function D.player() return game.players[1] end
function D.now() return (game.tick - storage.start) / 60 end
-- Engine speed in km/s (platform.speed is in tiles per tick; the panel shows it times 60).
function D.speed() return D.platform().speed * 60 end

-- The drive's mode ("warp" or "detector"), through Warp Drive's test interface (record.sh).
function D.set_mode(mode)
  return remote.call("bte-warp-drive-runtime-test", "set_mode", D.platform().index, mode)
end
-- Engages warp through the test interface; true when it started charging.
function D.engage()
  return remote.call("bte-warp-drive-runtime-test", "engage", D.platform().index)
end
function D.hub() return D.platform().hub end

function D.log(fmt, ...) log("DIRECTOR " .. string.format(fmt, ...)) end
function D.mark(name) D.log("mark %s %.3f", name, D.now()) end
function D.snap(name) D.log("snap %s", name) end
-- Real input, played by record.sh in 1080p pixels of the filmed area.
function D.input(...) D.log("input %s", table.concat({...}, " ")) end

function D.hide_gui(p)
  local v = p.game_view_settings
  -- The fewest panels hidden that keep the remote view's surface list on the left (it shows the
  -- platform's name with its WARP level) and the platform panel at the top right (engine speed).
  -- Hiding the controller GUI would hide the surface list too.
  for _, key in pairs{"show_minimap", "show_research_info", "show_side_menu", "show_alert_gui",
    "show_quickbar", "show_shortcut_bar", "show_tool_bar", "show_hotkey_suggestions", "show_entity_tooltip",
    "update_entity_selection", "show_pins_gui", "show_map_view_options", "show_crafting_queue"} do v[key] = false end
  v.show_entity_info = true
  p.clear_selected_entity()
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = false end
  end
end

-- Camera: {x, y, zoom}, held, or eased from one place to another over `secs` (zoom on a log scale).
function D.view(x, y, z)
  storage.cam = {from = {x, y, z}, to = {x, y, z}, a = game.tick, b = game.tick}
end

function D.move(x, y, z, secs)
  local c = D.cam_now()
  storage.cam = {from = c, to = {x, y, z}, a = game.tick, b = game.tick + math.floor(secs * 60 + 0.5)}
end

function D.cam_now()
  local c = storage.cam
  local f = c.b > c.a and ease(math.min(1, math.max(0, (game.tick - c.a) / (c.b - c.a)))) or 1
  local p, q = c.from, c.to
  return {p[1] + (q[1] - p[1]) * f, p[2] + (q[2] - p[2]) * f,
    math.exp(math.log(p[3]) + (math.log(q[3]) - math.log(p[3])) * f)}
end

local function apply_camera(p)
  if storage.free_camera then return end
  local c = D.cam_now()
  p.set_controller{type = defines.controllers.remote, surface = D.surface(), position = {c[1], c[2]}}
  p.zoom = c[3]
end

function D.open(entity) D.player().opened = entity end
function D.close() D.player().opened = nil end

-- Runs the steps in order. A step: {name, after = seconds since the previous step, or
-- until = function() -> true, run = function()}. `until` steps also wait for `after` first.
function D.tick(steps)
  local p = D.player()
  if not p then return end
  if not storage.started then
    storage.started = true
    storage.i, storage.t = 1, game.tick
    storage.start = game.tick + PRE
    if not steps.keep_gui then D.hide_gui(p) end
    D.view(0, -32, 1)
    storage.black = rendering.draw_rectangle{color = {0, 0, 0, 1}, filled = true, left_top = {-5000, -5000},
      right_bottom = {5000, 5000}, surface = D.surface(), players = {p}}
    if steps.setup then steps.setup() end
    D.log("ready total %d", steps.total or 36000)
  end
  if game.tick == storage.start and storage.black then storage.black.destroy() storage.black = nil end
  apply_camera(p)
  -- The save's thrust control overshoots a low speed limit by over 100 km/s before it settles;
  -- storage.cap (km/s) holds the engine speed to the limit while it is set.
  if storage.cap and D.speed() > storage.cap then D.platform().speed = storage.cap / 60 end
  p.clear_console()
  if game.tick % 60 == 0 then D.log("speed %.3f %.1f", D.now(), D.speed()) end
  if game.tick < storage.start then return end
  local s = steps[storage.i]
  if not s or (steps.total and game.tick - storage.start > steps.total) then
    if not storage.finished then storage.finished = true D.log("done") end
    return
  end
  if game.tick - storage.t < (s.after or 0) * 60 then return end
  -- An `until` gives up after `timeout` seconds (default 60) and logs it, so a missed click never
  -- leaves the take waiting forever.
  if s["until"] and not s["until"]() then
    if game.tick - storage.t < (s.timeout or 60) * 60 then return end
    D.log("timeout %s", s[1])
  end
  D.mark(s[1])
  if s.run then s.run() end
  storage.i, storage.t = storage.i + 1, game.tick
end

return D
