-- Loads before Warp Drive, so this platform already waits for its starter pack when Warp Drive
-- scans every platform in on_init. on_configuration_changed runs the same scan.
script.on_init(function()
  local platform = game.forces["player"].create_space_platform({
    name = "Warp pending platform",
    planet = "nauvis",
    starter_pack = "space-platform-starter-pack"
  })
  if not platform then
    error("WARP_TEST_FAIL: platform creation returned nil")
  end
  if platform.surface then
    error("WARP_TEST_FAIL: a platform waiting for its starter pack already has a surface")
  end
  storage.platform = platform
end)

script.on_nth_tick(60, function(event)
  -- on_nth_tick also fires on the tick the save loads.
  if event.tick == 0 then
    return
  end
  ---@type LuaSpacePlatform
  local platform = storage.platform
  if not platform.valid or platform.surface then
    error("WARP_TEST_FAIL: the platform no longer waits for its starter pack")
  end
  log("WARP_TEST_PASS: a platform without a surface loads with Warp Drive")
end)
