---@class GateShot
---@field surface string?
---@field scene string?
---@field zoom number?
---@field hold MapPosition.struct?
---@field hold_only boolean?
---@field hold_ticks integer?
---@field hold_within number?
---@field at string?
---@field lead number?
---@field ease number?
---@field glide number?

-- The clips the director can film. `ticks` are the trip's event ticks (counted from loading the
-- save), found with `./record.sh plan`, which logs them; every take plays out the same, so they hold
-- for every clip. A clip runs from `start` to `stop`, each an event and an offset in ticks.
--
-- `shots` are taken in order: each starts at its `at` event (the first at once). A shot follows
-- the lead locomotive with the camera `lead` ticks of travel ahead of it, or stays on `hold` for
-- `hold_ticks` after its event (then glides onto the train over `glide` ticks) and while the
-- locomotive is within `hold_within` tiles of it. `hold_only` never leaves the hold point.
local trip = {
  train = 73717,               -- iron train, 9 carriages, Nauvis to Vulcanus and back
  record = 1,                  -- schedule record: the Nauvis-Vulcanus gate
  arrive = {surface = "vulcanus", exit = {-177, -167}},
  -- The copper train behind it on Nauvis, sent later so that it comes out on Vulcanus while the
  -- iron train goes back in: both directions at once.
  second = {train = 73851, record = 1, at = 1080},
  watch = {{surface = "nauvis", at = {344, -120}}, {surface = "vulcanus", at = {-176, -166}}},
  ticks = {second_sent = 2141, sent = 1141, gone = 1261, arrived = 1261, stopped = 1550, loaded = 1611, back = 2166, back_gone = 2283},
}

---@param t GateShot
---@return GateShot
local function clip(t)
  for k, v in pairs(trip) do
    if t[k] == nil then t[k] = v end
  end
  return t
end

local QUIET = 180              -- three seconds of a quiet gate, for the veil to settle
local nauvis_gate = {x = 345, y = -112}
local vulcanus_gate = {x = -175, y = -158}

return {
  -- Departure: the train races along the Nauvis line into the gate, and is gone.
  ["1a"] = clip{start = {"sent", -300}, stop = {"gone", QUIET}, shots = {
    {surface = "nauvis", zoom = 0.5, lead = 25, hold = nauvis_gate, hold_within = 70},
    {at = "sent", surface = "nauvis", zoom = 0.5, hold = nauvis_gate, hold_only = true},
  }},
  -- Arrival and return: a quiet Vulcanus gate, the train comes out, loads at its station, and
  -- goes back into the gate.
  ["1b"] = clip{start = {"sent", -QUIET}, stop = {"back_gone", QUIET + 240}, shots = {
    {surface = "vulcanus", zoom = 0.5, hold = vulcanus_gate, hold_only = true},
    {at = "arrived", surface = "vulcanus", zoom = 0.5, lead = 25, hold = vulcanus_gate, ease = 0.05,
      hold_ticks = 30, glide = 120},
    {at = "loaded", surface = "vulcanus", zoom = 0.5, lead = 25, hold = vulcanus_gate, ease = 0.05,
      hold_within = 45},
    {at = "back", surface = "vulcanus", zoom = 0.5, hold = vulcanus_gate, hold_only = true},
  }},
  -- Nauvis during the second transfer, to run beside 1b: the copper train goes in while the iron
  -- train comes back out, then the third train goes in. Ends with 1b.
  ["1c"] = clip{start = {"second_sent", -300}, stop = {"back_gone", QUIET + 240}, shots = {
    {surface = "nauvis", zoom = 0.5, hold = nauvis_gate, hold_only = true},
  }},
  -- Building a gate by the roboport (save "Continents-gates-video-build"): the site, robots
  -- delivering, assembly (played faster), no power, a rare big pole, picking the partner, charging,
  -- and the walk through to Gleba. Played by build.lua.
  ["2"] = {scene = "build", speedup = 3, site = {182, -148}, build_from = {180, -137},
    robots = {172, -140}, pole = {175, -147}, pole_from = {171, -141}, charge_view = {180, -146},
    walk_from = {183, -135}, partner = "Gleba gate 2", save_as = "stargate-video-3-start"},
  -- Gleba by car and back, then to Fulgora by Spidertron beside a train (save
  -- "Continents-gates-video-3-start", made by clip 2). Played by journey.lua.
  ["3"] = {scene = "journey", zoom = 1.1, spider_zoom = 0.75,
    car = {272.2, 33.3}, car_side = {270.5, 33.3}, car_speed = 0.15,
    car_route = {{287, 36}, {294.5, 32}, {295, 12}}, tree_box = {{265, 15}, {305, 50}},
    car_out = {{183, -131}, {164, -129}},
    spider = {152.4, -127.7}, spider_side = {156, -127},
    -- The Spidertron stops back and to the right of the gate's entry signal (104.5, -162.5), so the
    -- signal stays in view, waits `pause` ticks for a caption while the camera zooms back in, and
    -- walks in `spider_delay` ticks after the signal turns green.
    fulgora_gate = {106, -169}, spider_route = {{116, -148}, {114, -153}}, pause = 240, spider_delay = 75,
    train = 76371, blocker = {position = {209, -302}, orientation = 0.5}},
  -- Through to Fulgora by Spidertron, then by the yellow train to Aquilo (save
  -- "Continents-gates-video-4-start"). Played by ride.lua.
  ["4"] = {scene = "ride", zoom = 1.1, train_zoom = 0.75,
    nauvis_route = {{104, -160}, {104, -170}},
    look = 60, fulgora_route = {{185, -262}, {181, -257}}, step_out = {178.6, -256}, door = {177.2, -256},
    train = 77866, wagon = 3, record = 4, before_go = 60, tail = 180},
  -- Aquilo: the character ticks "requester" on an LTN combinator, and the camera follows the train LTN
  -- dispatches until it is back at its depot (save "Continents-gates-video-5-start"). Played by ltn.lua.
  ["5"] = {scene = "ltn", zoom = 0.75, walk_zoom = 1.1, follow_zoom = 0.75, look = 120, read = 120, combinator = {-15.5, 106.5}, stop = "Aquilo Stone Request",
    stand = {-17.5, 107.5}, pause = 240, tail = 120,
    radar = {228.5, -176.5}, radar_pole = {231, -176},
    -- The delivery train's route on Fulgora (logged), checked for chunks without radar view.
    fulgora_path = {{209, -304}, {226, -280}, {237, -246}, {237, -203}, {240, -155}, {245, -101}, {194, -85},
      {129, -85}, {61, -85}, {1, -88}, {11, -161}, {52, -179}, {26, -179}, {15, -144}, {20, -99}, {68, -89},
      {125, -89}, {187, -89}, {241, -107}, {233, -176}, {233, -248}, {210, -290}}},
  -- The end: across Aquilo to its charging gate, facing the camera until it opens, then through to
  -- Fulgora (save "Continents-gates-video-6-start"). Played by home.lua.
  ["6"] = {scene = "home", zoom = 1.1, gate_zoom = 0.81, gate = {82, 46}, stand = {83, 56}, pause = 120, tail = 600},
  -- Trailer: biters lured through the gate to Aquilo (save "Continents - stargate-trailer3"). The same run
  -- on Nauvis (7) and on Aquilo (7b), each with a camera that eases through `moves`: from tick `from`,
  -- over `ticks`, to a framing (`at`, `zoom`), or following the character `follow` ticks ahead. `nauvis_daytime` 0 is
  -- noon; without it, the save's time stays. Played by lure.lua.
  ["7"] = {scene = "lure", nauvis_daytime = 0, exoskeletons = 3, settle = 180, look = 70, start = -110, stop = 1140, surface = "nauvis", moves = {
    {from = -180, at = {x = 883, y = -101}, zoom = 0.95},
    {from = 218, ticks = 60, follow = 25, zoom = 0.95},
    {from = 380, ticks = 90, at = {x = 893, y = -95}, zoom = 1.1},
    {from = 640, ticks = 80, at = {x = 889, y = -95}, zoom = 1.1}}},
  ["7b"] = {scene = "lure", nauvis_daytime = 0, exoskeletons = 3, settle = 180, look = 70, start = -110, stop = 1660, surface = "aquilo", moves = {
    {from = -180, at = {x = -67, y = 192}, zoom = 1.1},
    {from = 980, ticks = 120, at = {x = -67, y = 208.5}, zoom = 0.66},
    {from = 1240, ticks = 200, at = {x = -67, y = 215}, zoom = 0.45}}},
  -- Not a clip: logs gates, vehicles, and trains of a save (survey.lua).
  survey = {scene = "survey", rails = {surface = "fulgora", position = {64, -190}, radius = 14}},
}
