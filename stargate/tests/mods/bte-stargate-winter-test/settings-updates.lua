local case = require("case")
if mods["winter-is-coming"] then
  ---@type table<string,ModDoubleSettingPrototype>
  local doubles = data.raw["double-setting"]
  -- The snow front crosses the map in seconds.
  doubles["wic-snow-front-speed-mps"].default_value = 180
  if case == "freezing" then
    -- Winter then freezes buildings as on Aquilo instead of slowing them down.
    doubles["wic-winter-machine-speed-change"].default_value = 0
    doubles["wic-winter-consumption-increase"].default_value = 0
  end
end
