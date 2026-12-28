-- The station-mode diagrams shown under the gate window's station drop-down (scripts/gui.lua),
-- drawn by graphics/gui/generate.py.
for _, mode in pairs({"single", "right", "left"}) do
  ---@type SpritePrototype
  local sprite = {
    type = "sprite",
    name = "bte-stargate-station-" .. mode,
    filename = "__bte-stargate__/graphics/gui/station-" .. mode .. ".png",
    size = 112,
    flags = {"gui-icon"}
  }
  data:extend({sprite})
end

-- Hazard stripe bar used at the top and bottom of the deadly-burst placard (scripts/gui.lua),
-- drawn by graphics/gui/generate.py.
---@type SpritePrototype
local hazard_stripe = {
  type = "sprite",
  name = "bte-stargate-hazard-stripe",
  filename = "__bte-stargate__/graphics/gui/hazard-stripe.png",
  width = 484,
  height = 6,
  flags = {"gui-icon"}
}
data:extend({hazard_stripe})

-- Child count labels inside choose-elem-buttons inherit label's black parent_hovered_font_color
-- when an ancestor button is hovered, unlike a roboport's native slot count. Keep them white.
data.raw["gui-style"]["default"]["bte_stargate_count_label"] = {
  type = "label_style",
  parent = "count_label",
  hovered_font_color = {1, 1, 1},
  game_controller_hovered_font_color = {1, 1, 1},
  clicked_font_color = {1, 1, 1},
  parent_hovered_font_color = {1, 1, 1}
}

-- The gate on the map, closed and open (scripts/gate_visuals.lua), drawn from the inventory icon's model by
-- tools/sprites/models/stargate-map.js and stargate-map-open.js.
for _, name in pairs({"bte-stargate-map", "bte-stargate-map-open"}) do
  ---@type SpritePrototype
  local sprite = {
    type = "sprite",
    name = name,
    filename = "__bte-stargate__/graphics/map/" .. name:gsub("^bte%-", "") .. ".png",
    size = 256
  }
  data:extend({sprite})
end
