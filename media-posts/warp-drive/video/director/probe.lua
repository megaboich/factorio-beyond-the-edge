local D = require("director")
local function at(wx, wy, z, sx, sy)
  return wx - (sx - 960) / (32 * z), wy - (sy - (540 - D.CY)) / (32 * z), z
end
return {
  setup = function()
    for _, pl in pairs(game.forces.player.platforms) do
      if pl.name == "Hopper 3" or pl.name == "Hopper 4" then pl.hub.die() end
    end
    D.log("mode %s", tostring(D.set_mode("warp")))
    local h = D.hub()
    D.log("hub %s %.1f %.1f state %s", h.name, h.position.x, h.position.y, tostring(D.platform().state))
    local sc = D.platform().get_schedule()
    for i = 1, sc.get_record_count() do D.log("rec %d %s", i, tostring(sc.get_record{schedule_index = i}.station)) end
    D.view(at(0, -32, 0.34, 1125, 560))
  end,
  {"a", after = 1, run = function() D.snap("y-wide") end},
  {"b", after = 0.5, run = function() local h = D.hub().position D.view(at(h.x, h.y, 0.34, 1125, 800)) end},
  {"c", after = 1, run = function() D.snap("y-hub") end},
  {"d0", after = 0.2, run = function() D.player().game_view_settings.update_entity_selection = true D.input("move", 1125, 790, 400) end},
  {"d", after = 0.8, run = function() D.input("click", 1125, 790, 200) end},
  {"e", after = 1.5, run = function() D.snap("y-hubwin") end},
  {"f", after = 0.2, run = function() D.log("opened %s", tostring(D.player().opened and D.player().opened.name)) D.open(D.hub()) end},
  {"g", after = 1, run = function() D.snap("y-hubwin2") end},
  {"done", after = 0.5},
}
