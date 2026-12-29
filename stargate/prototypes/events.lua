-- Events for other mods, raised by scripts/events.lua. What each one contains: docs/mod-interface.md.
---@type CustomEventPrototype[]
local events = {
  {type = "custom-event", name = "bte-on-stargate-changed"},
  {type = "custom-event", name = "bte-on-stargate-connection-changed"},
  {type = "custom-event", name = "bte-on-stargate-traveler-crossed"},
  {type = "custom-event", name = "bte-on-stargate-train-crossed"}
}
data:extend(events)
