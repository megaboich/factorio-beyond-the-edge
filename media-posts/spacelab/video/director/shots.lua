-- Space Lab demo (v3): the shots, in order.
--   s        seconds the shot lasts
--   surface  "demo" (the demo platform built by build.lua) or a surface name (Stargazer: platform-8)
--   cam      {x, y, zoom}: the camera holds here
--   moves    {{from, to, {x, y, zoom}}, ...}: one smooth move between two seconds of the shot; the
--            camera holds still before and after
--   alt      false hides alt-mode icons
-- Cards are drawn at the top of the frame in the edit, so a scene sits centred a little low; on
-- Stargazer the credits take the right third, so the outro subject sits at x + 10 / zoom.
return {
  shots = {
    -- The Growth Facility up close: the title.
    {name = "gf-hero", s = 9, surface = "demo", alt = false, cam = {60.5, 1, 1.6}},
    -- One Growth Facility hatching biter eggs, fed from infinity chests and pipes.
    {name = "gf", s = 16, surface = "demo", cam = {62, -3, 1.15}},
    -- Its other recipes, side by side.
    {name = "gf3", s = 14, surface = "demo", cam = {60.5, 33, 0.85}},
    -- Shattered Synthesis: red chunks in, three full output belts.
    {name = "syn", s = 19, surface = "demo", cam = {60.5, 77.5, 1.15},
      moves = {{11, 13.5, {66, 80.5, 1.9}}}},
    -- Stone-Focused and Flurolite-Focused crushing of the three common chunks.
    {name = "grid", s = 13, surface = "demo", cam = {51.5, 112.5, 1.3}},
    -- Nothing vanilla changes: the crusher's recipe picker lists vanilla and Space Lab recipes together.
    -- Recorded alone at a larger UI scale (UI_SCALE=1.75) so the picker reads well.
    {name = "safe", s = 16, surface = "demo", cam = {60.5, 230, 1.35}, open = {7, 14}},
    -- Flurolite into lithium brine and fluorine.
    {name = "cond", s = 16, surface = "demo", cam = {57, 147.5, 1.4},
      moves = {{10, 12.5, {60.5, 150.5, 1.9}}}},
    -- Fluorine-Focused condensation and Ammonia Extraction.
    {name = "cryo2", s = 12, surface = "demo", cam = {60.5, 186.5, 1.15}},
    -- A real ship: Stargazer.
    {name = "ship", s = 8, surface = "platform-8", cam = {16, -50, 0.75}},
    {name = "ship-gf", s = 7, surface = "platform-8", cam = {-53, 89, 0.85}},
    {name = "ship-flurolite", s = 7, surface = "platform-8", cam = {-21, 140, 1.0}},
    {name = "ship-labs", s = 8, surface = "platform-8", cam = {40, 122, 0.8}},
    {name = "outro", s = 32, surface = "platform-8", cam = {-53 + 10 / 0.6, 102, 0.6}},
  },
}
