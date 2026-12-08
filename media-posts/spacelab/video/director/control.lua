-- Films the Space Lab demo (v3). On the first tick it builds the isolated demo scenes (build.lua)
-- on a new platform and runs the game fast for a while, so the machines are working and their
-- belts are moving. Then it plays shots.lua: the camera holds still and only moves in single eased
-- moves. A black frame covers the picture before the first shot, between shots, and after the last,
-- so the edit finds every shot exactly with ffmpeg's blackdetect.
local S = require("shots")
local B = require("build")
-- record.sh writes only.lua when ONLY="shot shot" is set, to film just those shots.
local has_only, ONLY = pcall(require, "only")
local WARM, PRE, GAP = 3600, 120, 30  -- ticks of fast warm-up, then black before the first shot, between shots

local function ease(f) return f * f * (3 - 2 * f) end

local function blackout(p, on)
  storage.black = storage.black or {}
  if on and not next(storage.black) then
    local list = {"platform-8"}
    for _, s in pairs(storage.demo) do list[#list + 1] = s end
    for _, s in pairs(list) do
      storage.black[#storage.black + 1] = rendering.draw_rectangle{color = {0, 0, 0, 1}, filled = true,
        left_top = {-5000, -5000}, right_bottom = {5000, 5000}, surface = s, players = {p}}
    end
  elseif not on and next(storage.black) then
    for _, r in pairs(storage.black) do r.destroy() end
    storage.black = {}
  end
end

local function hide_gui(p)
  local v = p.game_view_settings
  for _, key in pairs{"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu",
    "show_alert_gui", "show_quickbar", "show_shortcut_bar", "show_surface_list", "show_tool_bar",
    "show_hotkey_suggestions", "show_entity_tooltip", "update_entity_selection", "show_pins_gui",
    "show_map_view_options", "show_crafting_queue"} do v[key] = false end
  v.show_entity_info = true
  p.clear_selected_entity()
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = false end
  end
end

local function surface_of(shot)
  return shot.surface == "demo" and storage.demo[shot.name:match("^[^-]+")] or shot.surface
end

local function prepare()
  local t, list = 0, {}
  local shots = {}
  for _, shot in ipairs(S.shots) do
    if not has_only or ONLY[shot.name] then shots[#shots + 1] = shot end
  end
  for i, shot in ipairs(shots) do
    local len = math.floor(shot.s * 60 + 0.5)
    list[i] = {shot = shot, a = t, b = t + len}
    t = t + len + GAP
  end
  storage.list, storage.total = list, t - GAP
end

local has_view, VIEW = pcall(require, "view")
local HIDE_TOP = has_view and VIEW.hide_top or 0

local function place(p, surface, x, y, z)
  -- The filmed area is the bottom of a taller window (record.sh HIDE_TOP): aim the window's
  -- centre that much higher, so the given point is centred in the filmed area.
  y = y - HIDE_TOP / 2 / (32 * z)
  p.set_controller{type = defines.controllers.remote, surface = surface, position = {x, y}}
  p.zoom = z
end

-- Holds at cam, then follows each move in turn; zoom is eased on a log scale so it feels even.
local function camera(shot, rt)
  local c = shot.cam
  for _, m in ipairs(shot.moves or {}) do
    local to = m[3]
    if rt <= m[1] then break end
    local f = rt >= m[2] and 1 or ease((rt - m[1]) / (m[2] - m[1]))
    c = {c[1] + (to[1] - c[1]) * f, c[2] + (to[2] - c[2]) * f,
      math.exp(math.log(c[3]) + (math.log(to[3]) - math.log(c[3])) * f)}
  end
  return c[1], c[2], c[3]
end

script.on_event(defines.events.on_tick, function()
  storage.n = (storage.n or 0) + 1
  local p = game.players[1]
  if not p then return end
  local n = storage.n
  if n == 1 then
    hide_gui(p)
    B.build()
    prepare()
    blackout(p, true)
    game.speed = 8
  end
  B.tick()
  if n == 5 or n == 60 then B.refill() end
  if n % 20 == 0 then B.clear_asteroids() end
  p.clear_console()
  if n < WARM then
    if n % 600 == 0 then log("DIRECTOR warm " .. n) end
    return
  end
  if n == WARM then
    game.speed = 1
    local names = {}
    for k, v in pairs(defines.entity_status) do names[v] = k end
    for _, sname in pairs(storage.demo) do for _, e in pairs(game.surfaces[sname].find_entities_filtered{type = {"assembling-machine", "furnace"}}) do
      local r = e.get_recipe()
      log(string.format("DIRECTOR machine %s %s %.1f,%.1f %s %.2f", e.name, r and r.name or "-", e.position.x,
        e.position.y, names[e.status] or "?", e.crafting_progress))
    end end
    for key, sname in pairs(storage.demo) do
      local sf = game.surfaces[sname]
      local at = B.at[key]
      local c = sf.count_tiles_filtered{area = {{at[1] - 20, at[2] - 12}, {at[1] + 20, at[2] + 12}}, name = "space-platform-foundation"}
      log("DIRECTOR tiles " .. key .. " " .. c)
    end
    log("DIRECTOR ready total " .. (storage.total + PRE))
  end
  local t = n - WARM - PRE
  local cur
  for _, item in ipairs(storage.list) do
    if t >= item.a and t < item.b then cur = item break end
  end
  if cur then
    local x, y, z = camera(cur.shot, (t - cur.a) / 60)
    place(p, surface_of(cur.shot), x, y, z)
    p.game_view_settings.show_entity_info = cur.shot.alt ~= false
    -- `open = {from, to}` shows the recipe picker of the scene's unset crusher during those seconds.
    local o, rt = cur.shot.open, (t - cur.a) / 60
    local want = o and rt >= o[1] and rt < o[2] and storage.picker and storage.picker.valid
    if want and p.opened ~= storage.picker then p.opened = storage.picker
    elseif not want and p.opened and o then p.opened = nil end
    if t == cur.a then log(string.format("DIRECTOR shot %s %d", cur.shot.name, t)) end
  else
    for _, item in ipairs(storage.list) do
      if item.a > t then
        local x, y, z = camera(item.shot, 0)
        place(p, surface_of(item.shot), x, y, z)
        break
      end
    end
  end
  blackout(p, not cur)
  if t == storage.total + 60 then log("DIRECTOR done") end
end)
