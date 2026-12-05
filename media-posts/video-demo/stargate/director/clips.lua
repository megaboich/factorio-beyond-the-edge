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
}
