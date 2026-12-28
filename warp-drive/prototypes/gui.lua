-- Child count labels inside choose-elem-buttons inherit label's black parent_hovered_font_color
-- when an ancestor button is hovered, unlike a roboport's native slot count. Keep them white.
-- scripts/circuit_gui.lua uses this style; Stargate has the same one under its own name.
---@type LabelStyleSpecification
local count_label = {
  type = "label_style",
  parent = "count_label",
  hovered_font_color = {1, 1, 1},
  game_controller_hovered_font_color = {1, 1, 1},
  clicked_font_color = {1, 1, 1},
  parent_hovered_font_color = {1, 1, 1}
}
data.raw["gui-style"]["default"]["bte_warp_drive_count_label"] = count_label
