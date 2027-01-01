-- The live director: takes commands from live.py over UDP while the game runs, and answers them.
--
-- A command arrives between ticks, waits in a queue, and runs in this mod's on_tick. It is then logged
-- with its tick ("LIVE did"), so live.py can save a session as a timeline. A timeline runs each command on
-- the same tick again, so a take of it plays out like the session did.
--
-- Named bte-video-director, which turns on the bte-stargate-test remote interface.

---@class LiveArgs
---@field [string] any

---@class LiveEntry
---@field n integer
---@field cmd string
---@field args LiveArgs

---@class LiveRequest
---@field id string
---@field cmd string
---@field args LiveArgs?
---@field port integer

---@class LiveSession
---@field id string
---@field timeline LiveEntry[]
---@field take {from:integer, to:integer}?

---@class LivePoint
---@field x number
---@field y number
---@field zoom number

---@class LiveCamera : LivePoint
---@field surface string
---@field from LivePoint
---@field to LivePoint
---@field start integer
---@field ticks integer
---@field train integer?
---@field character boolean?
---@field lead number?
---@field last MapPosition.struct?

---@class LiveWalk
---@field points number[][]
---@field leg integer
---@field surface string
---@field direction integer?

---@class LiveWait
---@field id string
---@field port integer
---@field code string?
---@field at integer?
---@field limit integer?
---@field hold boolean?
---@field name string?

---@class LiveState
---@field session string
---@field n integer
---@field next integer
---@field queue LiveRequest[]
---@field holding boolean
---@field gui_hidden boolean
---@field black boolean
---@field camera LiveCamera?
---@field wait LiveWait?
---@field shot {path:string, gui:boolean}?
---@field curtain LuaRenderObject?
---@field stuck boolean?
---@field watch WatchState?
---@field walk LiveWalk?

---@type string
local SESSION_JSON = require("session")
local Watch = require("watch")
local SESSION = helpers.json_to_table(SESSION_JSON) --[[@as LiveSession]]

-- `tick_paused` also stops on_tick, and with it the only chance to receive "play". This speed is about 1.2
-- ticks a second, so an answer takes about 1.7 s.
local HOLD_SPEED = 0.02
-- macOS sends at most 9,216 bytes in one packet.
local LONGEST_ANSWER = 9000

local HIDDEN = {"show_controller_gui", "show_minimap", "show_research_info", "show_side_menu", "show_alert_gui",
  "show_quickbar", "show_shortcut_bar", "show_surface_list", "show_tool_bar", "show_hotkey_suggestions",
  "show_entity_tooltip", "update_entity_selection", "show_pins_gui", "show_map_view_options", "show_crafting_queue"}

-- Commands that only ask, or only change the pace. A timeline leaves them out.
local UNRECORDED = {state = true, gates = true, trains = true, shot = true, save = true, hold = true, play = true,
  step = true, ["until"] = true}

---@return LiveState
local function live() return storage.live end

---@return LuaPlayer
local function player() return assert(game.players[1], "the save has no player") end

---@param name string
local function mark(name) log("LIVE mark " .. helpers.table_to_json{name = name, n = live().n}) end

---@param port integer
---@param id string
---@param ok boolean
---@param result Any?
local function answer(port, id, ok, result)
  local fine, text = pcall(helpers.table_to_json, {id = id, ok = ok, n = live().n, result = result})
  if not fine then
    -- A game object inside a table has no JSON form.
    text = helpers.table_to_json{id = id, ok = ok, n = live().n, result = serpent.line(result, {nocode = true})}
  end
  if #text > LONGEST_ANSWER then
    text = helpers.table_to_json{id = id, ok = false, n = live().n, result = "the answer is too long (" .. #text .. " bytes)"}
  end
  helpers.send_udp(port, text)
end

---@return table[]
local function gates()
  local list = {}
  if not remote.interfaces["bte-stargate-test"] then return list end
  for _, surface in pairs(game.surfaces) do
    for _, gate in pairs(surface.find_entities_filtered{name = "bte-stargate"}) do
      local s = remote.call("bte-stargate-test", "state", gate.unit_number)
      if s then
        list[#list + 1] = {unit = gate.unit_number, name = s.name, surface = surface.name, x = gate.position.x,
          y = gate.position.y, enabled = s.enabled, open = s.open, receiving = s.receiving, partner = s.partner,
          duplex = s.duplex}
      end
    end
  end
  return list
end

-- What `lua` and `until` code can use besides the game's API.
---@return table
local function environment()
  return setmetatable({n = live().n, player = player(), mark = mark, gates = gates,
    ---@param unit integer
    ---@return any
    gate = function(unit) return remote.call("bte-stargate-test", "state", unit) end,
    ---@param id integer
    ---@return LuaTrain?
    train = function(id) return game.train_manager.get_train_by_id(id) end}, {__index = _G})
end

-- `code` as an expression, or as statements when it is not one.
---@param code string
---@return any
local function run_code(code)
  local env = environment()
  local chunk = load("return " .. code, "=live", "t", env)
  if not chunk then
    local err
    chunk, err = load(code, "=live", "t", env)
    if not chunk then error(err, 0) end
  end
  return chunk()
end

---@param on boolean
local function hold(on)
  live().holding = on
  game.speed = on and HOLD_SPEED or 1
end

---@param hidden boolean
local function hide_gui(hidden)
  local p = player()
  live().gui_hidden = hidden
  local view = p.game_view_settings
  for _, key in pairs(HIDDEN) do view[key] = not hidden end
  -- Mod buttons are outside the game view settings.
  for _, root in pairs{p.gui.top, p.gui.left} do
    for _, child in pairs(root.children) do child.visible = not hidden end
  end
end

-- Where the picture is now, whether a command or the player put it there.
---@return LivePoint
---@return string
local function framing()
  local p, camera = player(), live().camera
  if camera then return {x = camera.x, y = camera.y, zoom = camera.zoom}, camera.surface end
  return {x = p.position.x, y = p.position.y, zoom = p.zoom}, p.surface.name
end

---@param args LiveArgs
---@return LiveCamera
local function start_camera(args)
  local now, surface = framing()
  local to = {x = args.x or now.x, y = args.y or now.y, zoom = args.zoom or now.zoom}
  local name = args.surface or surface
  assert(game.get_surface(name), "no surface " .. name)
  -- Another surface is always a cut.
  local ticks = name == surface and args.ticks or 0
  local from = ticks > 0 and now or to
  local camera = {surface = name, x = from.x, y = from.y, zoom = from.zoom, from = from, to = to, start = live().n, ticks = ticks}
  live().camera = camera
  return camera
end

---@type table<string, fun(args:LiveArgs, request:LiveRequest?):any>
local COMMANDS = {}

COMMANDS.state = function()
  local p, s = player(), live()
  -- Read from the player, not from the camera: the game ignores a remote view it does not allow.
  local at, surface = p.position, p.surface.name
  local c = p.character
  local controller
  for name, value in pairs(defines.controllers) do
    if value == p.controller_type then controller = name end
  end
  return {tick = game.tick, speed = game.speed, holding = s.holding, surface = surface, x = at.x, y = at.y, zoom = p.zoom,
    camera = s.camera ~= nil, controller = controller, gui_hidden = s.gui_hidden, black = s.black,
    daytime = game.surfaces[surface].daytime,
    character = c and {surface = c.surface.name, x = c.position.x, y = c.position.y} or nil}
end

COMMANDS.gates = function() return gates() end

---@param args LiveArgs
---@return any
COMMANDS.trains = function(args)
  local list = {}
  local states = {}
  for name, value in pairs(defines.train_state) do states[value] = name end
  for _, train in pairs(game.train_manager.get_trains{surface = args.surface}) do
    local front = train.front_stock
    if front then
      list[#list + 1] = {id = train.id, surface = front.surface.name, x = math.floor(front.position.x),
        y = math.floor(front.position.y), cars = #train.carriages, state = states[train.state],
        station = train.station and train.station.backer_name or nil}
    end
  end
  return list
end

-- Fills in `args` with the framing it chose, so that a timeline does not depend on where the player looked.
---@param args LiveArgs
---@return any
COMMANDS.camera = function(args)
  local camera = start_camera(args)
  args.surface, args.x, args.y, args.zoom = camera.surface, camera.to.x, camera.to.y, camera.to.zoom
  return args
end

---@param args LiveArgs
---@return any
COMMANDS.follow = function(args)
  local target
  if args.train then
    local train = assert(game.train_manager.get_train_by_id(args.train), "no train " .. args.train)
    target = assert(train.front_stock)
  else
    target = assert(player().character, "the player has no character")
  end
  local _, surface = framing()
  local camera = start_camera{surface = target.surface.name, zoom = args.zoom, ticks = args.ticks or 60,
    -- On another surface there is nothing to glide from.
    x = target.surface.name ~= surface and target.position.x or nil,
    y = target.surface.name ~= surface and target.position.y or nil}
  camera.train, camera.character, camera.lead = args.train, not args.train, args.lead or 20
  args.zoom = camera.to.zoom
  return args
end

---@param args LiveArgs
COMMANDS.walk = function(args)
  local c = assert(player().character, "the player has no character")
  live().walk = {points = args.points, leg = 1, surface = c.surface.name}
end

COMMANDS.watch = function() Watch.start() end
COMMANDS.free = function() live().camera = nil end
---@param args LiveArgs
COMMANDS.gui = function(args) hide_gui(not args.show) end
---@param args LiveArgs
COMMANDS.black = function(args) live().black = args.on end
---@param args LiveArgs
COMMANDS.mark = function(args) mark(args.name) end
---@param args LiveArgs
---@return any
COMMANDS.lua = function(args) return run_code(args.code) end
COMMANDS.hold = function() hold(true) end

---@param args LiveArgs
COMMANDS.play = function(args)
  hold(false)
  game.speed = args.speed or 1
end

---@param args LiveArgs
---@return any
COMMANDS.shot = function(args)
  live().shot = {path = "live/" .. args.name .. ".png", gui = args.gui == true}
  return live().shot.path
end

---@param args LiveArgs
---@return any
COMMANDS.save = function(args)
  game.auto_save(args.name)
  return "_autosave-" .. args.name .. ".zip"
end

-- `step` and `until` answer when they are over.
---@param wait LiveWait
local function start_wait(wait)
  local old = live().wait
  if old then answer(old.port, old.id, false, "replaced by another step or until") end
  live().wait = wait
end

---@param args LiveArgs
---@param request LiveRequest?
COMMANDS.step = function(args, request)
  ---@cast request -nil
  start_wait{id = request.id, port = request.port, at = live().n + args.ticks, hold = true}
  hold(false)
  game.speed = args.speed or 1
end

---@param args LiveArgs
---@param request LiveRequest?
COMMANDS["until"] = function(args, request)
  ---@cast request -nil
  run_code(args.code) -- A mistake in the code is reported at once.
  start_wait{id = request.id, port = request.port, code = args.code, name = args.name, hold = args.hold,
    limit = args.limit and live().n + args.limit or nil}
  hold(false)
  game.speed = args.speed or 1
end

---@param cmd string
---@param args LiveArgs
---@param request LiveRequest?
local function execute(cmd, args, request)
  local run = COMMANDS[cmd]
  local ok, result
  if run then
    ok, result = pcall(run, args, request)
  else
    ok, result = false, "no command " .. tostring(cmd)
  end
  if not ok then
    log("LIVE failed " .. cmd .. ": " .. tostring(result))
  end
  if not UNRECORDED[cmd] and ok then
    log("LIVE did " .. helpers.table_to_json{n = live().n, cmd = cmd, args = args})
  end
  if request and not (ok and (cmd == "step" or cmd == "until")) then
    answer(request.port, request.id, ok, result)
  end
end

local function check_wait()
  local s = live()
  local wait = s.wait
  if not wait then return end
  local ok, result = true, nil
  if wait.code then
    ok, result = pcall(run_code, wait.code)
    if ok and not result then
      if not wait.limit or s.n < wait.limit then return end
      ok, result = false, "still not true after the limit"
    end
  elseif s.n < wait.at then
    return
  end
  s.wait = nil
  if ok and wait.name then mark(wait.name) end
  if wait.hold or not ok then hold(true) end
  answer(wait.port, wait.id, ok, result)
end

---@param t number
---@return number
local function smooth(t)
  t = math.max(0, math.min(1, t))
  return t * t * (3 - 2 * t)
end

-- Each leg keeps one of the eight walking directions until it has passed its point. Steering towards the point on
-- every tick would switch between two directions, and the character would shake.
local function step_walk()
  local walk = live().walk
  if not walk then return end
  local c = player().character
  local to = walk.points[walk.leg]
  if not to or not c or c.surface.name ~= walk.surface or player().vehicle then
    if c then c.walking_state = {walking = false, direction = c.direction} end
    live().walk = nil
    return
  end
  local dx, dy = to[1] - c.position.x, to[2] - c.position.y
  walk.direction = walk.direction or math.floor(math.atan2(dx, -dy) / (2 * math.pi) * 8 + 0.5) % 8
  local angle = walk.direction / 8 * 2 * math.pi
  if dx * math.sin(angle) - dy * math.cos(angle) <= 0 then
    walk.leg, walk.direction = walk.leg + 1, nil
    return
  end
  c.walking_state = {walking = true, direction = walk.direction * 2 --[[@as defines.direction]]}
end

---@param camera LiveCamera
---@return LuaEntity?
local function followed(camera)
  if camera.character then return player().character end
  local train = camera.train and game.train_manager.get_train_by_id(camera.train)
  return train and train.front_stock or nil
end

---@param p LuaPlayer
local function aim(p)
  local s = live()
  local camera = s.camera
  if not camera then return end
  local t = camera.ticks > 0 and smooth((s.n - camera.start) / camera.ticks) or 1
  local target = followed(camera)
  if target and target.surface.name == camera.surface then
    local at = target.position
    local last = camera.last or at
    camera.last = at
    camera.x = camera.x + (at.x + (at.x - last.x) * camera.lead - camera.x) * 0.06 * t
    camera.y = camera.y + (at.y + (at.y - last.y) * camera.lead - camera.y) * 0.06 * t
  elseif camera.train or camera.character then
    -- A Stargate replaces the carriages, so the train has another ID on the other side.
    log("LIVE lost " .. (camera.train and "train " .. camera.train or "the character") .. " at " .. s.n)
    camera.train, camera.character = nil, nil
    camera.from, camera.to, camera.ticks = {x = camera.x, y = camera.y, zoom = camera.zoom}, {x = camera.x, y = camera.y, zoom = camera.zoom}, 0
  else
    camera.x = camera.from.x + (camera.to.x - camera.from.x) * t
    camera.y = camera.from.y + (camera.to.y - camera.from.y) * t
  end
  -- Zoom is a ratio, so it is eased on a logarithmic scale.
  camera.zoom = camera.from.zoom * (camera.to.zoom / camera.from.zoom) ^ t
  -- Remote view draws the map where no radar sees.
  if s.n % 60 == 0 or s.n == camera.start then
    p.force.chart(camera.surface, {{camera.x - 90, camera.y - 60}, {camera.x + 90, camera.y + 60}})
  end
  p.set_controller{type = defines.controllers.remote, surface = camera.surface, position = {camera.x, camera.y}}
  if p.controller_type ~= defines.controllers.remote and not s.stuck then
    s.stuck = true
    log("LIVE failed camera: the player's controller does not allow remote view")
  end
  p.zoom = camera.zoom
end

---@param p LuaPlayer
local function draw_curtain(p)
  local s = live()
  local curtain = s.curtain
  local _, surface = framing()
  if curtain and curtain.valid and (not s.black or curtain.surface.name ~= surface) then
    curtain.destroy()
    s.curtain = nil
  end
  if s.black and not (s.curtain and s.curtain.valid) then
    s.curtain = rendering.draw_rectangle{color = {0, 0, 0, 1}, filled = true, left_top = {-100000, -100000},
      right_bottom = {100000, 100000}, surface = surface, players = {p}}
  end
end

---@param p LuaPlayer
local function take_shot(p)
  local shot = live().shot
  if not shot then return end
  live().shot = nil
  local at, surface = framing()
  -- Shots taller than 1080 pixels repeat the same picture.
  game.take_screenshot{player = p, surface = surface, position = {at.x, at.y}, zoom = at.zoom, resolution = {1920, 1080},
    path = shot.path, show_gui = shot.gui, show_entity_info = p.game_view_settings.show_entity_info}
end

-- A save made during a session holds that session's state, so another session starts afresh.
local function begin()
  if storage.live and storage.live.curtain and storage.live.curtain.valid then storage.live.curtain.destroy() end
  storage.live = {session = SESSION.id, n = 0, next = 1, queue = {}, holding = false, gui_hidden = false, black = false}
  if SESSION.take then
    -- live.py starts the recording while the game holds behind the black, then sends "play".
    hide_gui(true)
    storage.live.black = true
    hold(true)
  else
    hold(false)
  end
end

script.on_event(defines.events.on_udp_packet_received, function(event)
  if not storage.live or storage.live.session ~= SESSION.id then return end
  local request = helpers.json_to_table(event.payload) --[[@as LiveRequest?]]
  if type(request) ~= "table" or not request.cmd or not request.id then return end
  request.port = event.source_port
  table.insert(storage.live.queue, request)
end)

script.on_event(defines.events.on_tick, function()
  local p = game.players[1]
  if not p then return end
  local first = not storage.live or storage.live.session ~= SESSION.id
  if first then begin() end
  local s = live()
  s.n = s.n + 1
  while SESSION.timeline[s.next] and SESSION.timeline[s.next].n <= s.n do
    local entry = SESSION.timeline[s.next]
    s.next = s.next + 1
    execute(entry.cmd, entry.args)
  end
  local queue = s.queue
  s.queue = {}
  for _, request in ipairs(queue) do execute(request.cmd, request.args or {}, request) end
  Watch.tick()
  step_walk()
  check_wait()
  local take = SESSION.take
  if take and s.n == take.from then
    s.black = false
    mark("start")
  elseif take and s.n == take.to then
    s.black = true
    mark("end")
    hold(true)
  end
  aim(p)
  draw_curtain(p)
  if s.gui_hidden then
    -- A cutscene can bring the panel for the entity under the mouse back.
    local view = p.game_view_settings
    view.show_entity_tooltip, view.update_entity_selection = false, false
    p.clear_selected_entity()
    p.clear_console()
  end
  take_shot(p)
  if first then log("LIVE ready") end
  helpers.recv_udp()
end)
