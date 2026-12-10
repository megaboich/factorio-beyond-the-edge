-- Films the Warp Drive demo in one continuous, real-time take. The scene file (scenario.lua,
-- or another one picked by record.sh SCENE=) is a list of steps; each waits for a delay or a
-- condition in the game, then acts: camera moves, opening windows, or asking record.sh for real
-- mouse and keyboard input ("DIRECTOR input ..."). Every step logs "DIRECTOR mark <name> <s>",
-- seconds from the end of the opening black, which the edit uses to time its overlays.
local D = require("director")
local steps = require(require("scene"))

script.on_event(defines.events.on_tick, function()
  D.tick(steps)
end)
