---@class LureMove
---@field from integer
---@field ticks integer?
---@field at MapPosition.struct?
---@field follow integer?
---@field zoom number

---@class LurePhotos
---@field first integer
---@field last integer
---@field every integer
---@field at MapPosition.struct
---@field zoom number
---@field size TilePosition.struct

---@class LureClip
---@field scene string
---@field nauvis_daytime number?
---@field exoskeletons integer
---@field settle integer
---@field look integer
---@field start integer
---@field stop integer
---@field surface string
---@field moves LureMove[]
---@field photos LurePhotos?

-- The clips the director can film.
---@type table<string, LureClip>
return {
  -- Biters lured through the gate to Aquilo (save "Continents - stargate-trailer3"). The same run
  -- on Nauvis (7) and on Aquilo (7b), each with a camera that eases through `moves`: from tick `from`,
  -- over `ticks`, to a framing (`at`, `zoom`), or following the character `follow` ticks ahead. `nauvis_daytime` 0 is
  -- noon; without it, the save's time stays. Played by lure.lua.
  ["7"] = {scene = "lure", nauvis_daytime = 0, exoskeletons = 3, settle = 180, look = 70, start = -110, stop = 1140, surface = "nauvis", moves = {
    {from = -180, at = {x = 883, y = -101}, zoom = 0.95},
    {from = 218, ticks = 60, follow = 25, zoom = 0.95},
    {from = 380, ticks = 90, at = {x = 893, y = -95}, zoom = 1.1},
    {from = 640, ticks = 80, at = {x = 889, y = -95}, zoom = 1.1}}},
  -- The run on Nauvis again, for screenshots of the burst (thumbnail.py): larger and sharper than a frame of the recording.
  ["photos"] = {scene = "lure", nauvis_daytime = 0, exoskeletons = 3, settle = 180, look = 70, start = -110, stop = 620, surface = "nauvis",
    moves = {{from = -180, at = {x = 883, y = -97}, zoom = 0.95}},
    photos = {first = 520, last = 616, every = 4, at = {x = 883, y = -97}, zoom = 2.5, size = {x = 3840, y = 2400}}},
  ["7b"] = {scene = "lure", nauvis_daytime = 0, exoskeletons = 3, settle = 180, look = 70, start = -110, stop = 1660, surface = "aquilo", moves = {
    {from = -180, at = {x = -67, y = 192}, zoom = 1.1},
    {from = 980, ticks = 120, at = {x = -67, y = 208.5}, zoom = 0.66},
    {from = 1240, ticks = 200, at = {x = -67, y = 215}, zoom = 0.45}}},
}
