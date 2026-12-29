-- Map settings, changeable during a game. Each "allow" setting gates the research named in
-- scripts/progression.lua. A change that would alter existing gates is held back until an
-- admin confirms it in the settings review (scripts/settings_review.lua).
---@type ModBoolSettingPrototype[]
local toggles = {
  {type = "bool-setting", name = "bte-stargate-deadly-kawoosh", setting_type = "runtime-global",
    default_value = true, order = "a"},
  {type = "bool-setting", name = "bte-stargate-allow-two-way", setting_type = "runtime-global",
    default_value = true, order = "b"},
  {type = "bool-setting", name = "bte-stargate-allow-double-track", setting_type = "runtime-global",
    default_value = true, order = "c"},
  {type = "bool-setting", name = "bte-stargate-allow-multiple-gates", setting_type = "runtime-global",
    default_value = true, order = "d"},
  {type = "bool-setting", name = "bte-stargate-allow-unlimited", setting_type = "runtime-global",
    default_value = true, order = "e"},
  -- Shows the cheap twin of each upgrade (prototypes/technologies.lua) instead of the normal one.
  {type = "bool-setting", name = "bte-stargate-easy-research", setting_type = "runtime-global",
    default_value = false, order = "f"},
  {type = "bool-setting", name = "bte-stargate-travel-cost", setting_type = "runtime-global",
    default_value = false, order = "g"}
}
data:extend(toggles)
