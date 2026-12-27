# Warp Drive: Runtime Tests

`--dump-data` does not load `control.lua`, so after Warp Drive prototype or runtime changes also run the runtime suite (the prototype tests cover only data-stage facts):

```sh
./warp-drive/tests/run-runtime-tests.sh
```

Use `FACTORIO_BIN` to override `/Applications/factorio.app/Contents/MacOS/factorio`. Factorio runs through `tests/factorio.sh` (see [`docs/dev/testing-and-probes.md`](../../docs/dev/testing-and-probes.md)), so each case is the package and its helper mods added to the same base save. Set `KEEP_TEST_ARTIFACTS=1` to keep the temporary mods and logs.

## What it verifies

The suite builds a temporary mod set and checks:

- published ZIP contents and basic `control.lua` initialization;
- initialization while a platform waits for its starter pack and has no surface (`aaa-bte-warp-drive-pending-platform-test`);
- platform placement, companion lifecycle, power, movement, cooldown, and relocation;
- runtime API assumptions used by `control.lua`;
- local and relay research branches with absolute multiplier checks.

## Window test

Paste settings with **Read warp drive signals** off onto a drive already publishing tachyon density. Check that the condition changes and the old output disappears. The headless test also resumes publishing and verifies that clearing the density signal skips the density calculation. The window test removes a required widget and checks that the next refresh restores it with the saved condition.

The headless suite has no player, so the drive window is tested in graphics runs:

```sh
BTE_GUI_TEST=1 ./warp-drive/tests/run-runtime-tests.sh
```

A game window opens and closes three times. Leave it alone. `./tests/run-all-tests.sh` includes these runs.

1. `bte-warp-drive-runtime-test` repeats the platform test with a player. Its `if player then` steps check the window in every state of the drive: research, warp, speed grace, lockout, charging, and circuit conditions. They also check settings paste, and that the window closes on a surface change or a cutscene. The success marker is the same as in the headless run.
2. `bte-warp-drive-gui-test` checks the order of the operating modes, the signal counts, the green condition rows, the circuit panel that needs a wire, the color checkboxes, and edits through the window's own handlers. It also uses the signal or constant dialog: search, quality, signal, slider, constant, right click, and closing. The success marker is `WARP_GUI_PASS`.
3. The window test runs again with `bte-warp-drive-many-signals-test`, which adds 24 item groups. The runner chooses a UI scale of at least 125% from the display and window heights. The dialog must list all the groups and fit on a screen with at most 850 logical pixels of height.

Screenshots of each state are in `~/Library/Caches/bte-factorio/write-data/script-output/warp-drive-gui/`. Run it after any change to `scripts/gui.lua`, `scripts/circuit_gui.lua`, or `scripts/circuit_picker.lua`.

A test mod that requires the drive's modules has its own `storage`. Read the drive's record with `live_record`, and run its window handlers with `gui_event`. Both go through the remote interface `bte-warp-drive-runtime-test`.

## Writing tests

- Test helpers live under `tests/mods/` and must never enter the published ZIP. Do not commit generated saves, logs, mod directories, or ZIPs.
- Runtime assertions use `error("WARP_TEST_FAIL: ...")`; emit `log("WARP_TEST_PASS: ...")` only after all checks pass.
- Recreate saves after helper changes, because mod scripts are stored in saves; the runner does this automatically.
- To probe runtime state headlessly, add a throwaway helper mod named `bte-warp-drive-runtime-test` so the drive registers its test remote interface, and log from its `on_tick`.
- Standalone Lua 5.5 `luac -p` is a quick syntax check, but it rejects assigning to `_`, which Factorio's Lua accepts.

## Not covered

Headless runs (`--benchmark`) have no player, so anything that depends on what a player sees, such as smoke culling, is only exercised in the visible game. The [window test](#window-test) covers the drive window. Scripted tests do not replace interactive checks for GUI behavior, visuals, natural travel direction and speed, real brownouts, robots and ghosts, asteroid removal, or wire geometry.
