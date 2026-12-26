# Stargate and Warp Drive: review and validation plan

Review range: `9f79318..c0198ee` (December 6 to 26, 2026, 77 commits). The second baseline is `c17852d`, the December 18 optimization of circuit polling and dispatcher routes. The last 31 commits followed that change. The review covered runtime code, upgrade paths, the shared circuit window, and the Space Lab prototype changes. It found no Space Lab issue that needs a change. Artifact discovery stays as it is.

## Order of work

Reproduce each bug in the mod's tests first. Measure costs with `helpers.create_profiler()` in Factorio 2.1.28. Repeat the same workload after each optimization. Keep the simulation timing and the format of existing saves. Cover behavior before moving code between modules.

1. [x] **Warp Drive settings paste.** A drive with **Read warp drive signals** off copied its condition to another drive, but the destination still sent `T=10` after 45 ticks. `CircuitSignals.silence` now checks the published counts even when a paste invalidates the mapping. The tests check the existing combinator, reactivation, and a paste with a player.
2. [x] **Canceled opening burst.** A receiving gate started forming at tick 63. The sender canceled at 64. A second sender started another burst at 124. The first strike killed a character at 127. Closing the link now restores held characters' speed immediately. The repeat probe saw only the second strike, at 188.
3. [x] **Idle gates.** Clear old circuit requests once when the last input switches off. Reuse the poll tick to check cooldown deadlines. The test disables a true stop condition with an empty bank.
4. [x] **Idle circuit outputs.** All 100 wired gates kept polling their publishers after the banks emptied. All 100 now release them. A link, arrivals, cooldown, or at least 1 MJ wakes the publisher. Input conditions still run while the bank is empty.
5. [x] **Train checks.** Each candidate train used to scan all transfers for both departure and arrival. `index_transfers` builds both indexes once per check. `admit` updates them after removing a tug or accepting a train. The indexes expire before the next coupling or split in the movement loop.
6. [x] **Windows and unused readings.** Index named widgets once per frame and validate required controls at refresh. Reuse each condition's samples for comparison and display. Sort destinations again only after changes to the list or names. Skip cleared Warp Drive readings, including tachyon density.
7. [x] **Module boundaries.** At review time `gate.lua` had 2,126 lines and `railway.lua` had 2,234. [Gate visuals](../../stargate/scripts/gate_visuals.lua) now own rendering. [Station infrastructure](../../stargate/scripts/rail_station.lua) owns tracks and signals. Public entry points and existing saved fields remain available. The emulator reads constants from both files in each pair.

## Measurements

These are milliseconds per call at a fixed tick. Both checks run every three ticks. Each number is the median of three warm batches. The measurements exclude other simulation work.

| `Gate.update`, 100 idle gates, 500 calls per batch | `9f79318` | `c17852d` | `c0198ee` | After changes |
| --- | ---: | ---: | ---: | ---: |
| Unwired, empty | 0.046 | 0.084 | 0.217 | 0.087 |
| Red wire, empty | 0.046 | 0.085 | 0.216 | 0.088 |
| Red wire, drained after publishing | 0.046 | 0.390 | 0.343 | 0.086 |
| Outputs off | 0.046 | 0.081 | 0.079 | 0.080 |

The December 6 version had fewer circuit features. In a temporary copy, checking for old requests before clearing them reduced the first two cases from 0.221 and 0.220 ms to 0.104 ms each.

| `Railway.check`, 100 station gates, 150 calls per batch | `c0198ee` | After changes |
| --- | ---: | ---: |
| No trains | 0.099 | 0.095 |
| 5 accepted trains | 0.127 | 0.114 |
| 25 accepted trains | 0.385 | 0.181 |
| 50 accepted trains | 1.001 | 0.258 |

The station test used 50 open one-way pairs on single tracks. It placed one manual locomotive per active entrance and measured admission checks while the accepted locomotives were still in their departure blocks.

| Graphics probe | Before | After |
| --- | ---: | ---: |
| Stargate window, 100 gates | 0.458 ms | 0.202 ms |
| Destination list alone, 100 gates | 0.141 ms | 0.033 ms |
| Warp Drive window, fast refresh | 0.396 ms | 0.129 ms |
| Warp Drive outputs, density cleared | 2.77 µs | 1.74 µs |
| Warp Drive outputs, only `W` selected | 2.50 µs | 0.59 µs |

The graphics probe repeated each window refresh and list lookup 200 times per batch. It measured publication on a stationary platform with Practical Warp Drive researched, 20,000 calls per batch. The Stargate window timing includes the destination list.

### Repeating the measurements

Use an isolated [Factorio test run](testing-and-probes.md) for each revision. Build the fixture and call the modules in the same mod so they share `storage`. Run the batches within one handler. Log the profiler only after it stops. Divide the median duration by the call count. Keep profiler results out of the simulation state.

```lua
local function measure(label, count, update)
  for i = 1, 30 do update() end
  for batch = 1, 3 do
    local timer = helpers.create_profiler()
    for i = 1, count do update() end
    timer.stop()
    log({"", label, " batch ", batch, ": ", timer})
  end
end
```

- **Idle gates:** Place a 10 by 10 grid of closed, unpowered gates, 20 tiles apart, on lab tiles. Research circuit control. Measure `Gate.update(Transfer.start)` before wiring, then connect an empty constant combinator to each gate with red wire. For the drained case, set each bank to 100 MJ, poll, then set it to zero and poll again. Keep the wire connected. For the last case, switch off the readouts.
- **Station gates:** Use the same grid with readouts and the deadly burst off. Enable single tracks, charge the senders, and wait for all connections to open. Add the locomotives in groups, facing north, three tiles south of each sender's center. Call `Railway.check()` once to accept them before each batch. Verify the number of transfers.
- **Windows:** Use a graphics run with one player. Open the gate window with all 100 gates on the same force. Measure `Gui.update()` and `Gate.candidates(record)` separately. For Warp Drive measure `Gui.refresh_open_windows(true)` with the drive window open. Measure the output calculations separately with `Drive.update_output_signals(record, platform, Research.tachyon_density)`.

## Validation

Before changes, the Lua checks and both headless runtime suites passed, including Stargate with and without Space Age. The paste and rapid reopening probes exposed cases outside that coverage. The new tests reproduced both failures before the fixes.

`tests/run-all-tests.sh` stopped at the small-screen check. A 2400×1350 window at 125% still had 1,080 logical pixels of height. The dialog fit, but the test requires at most 850. Factorio also changed the window height between launches. The runner now uses the display height as an upper bound when available. Both the size limit and the fit check remain in place. The remaining suites ran separately.

| Check | Result |
| --- | --- |
| LuaLS, 176 files in 37 workspaces | Passed |
| Prototypes, all mod combinations and bill override | Passed |
| Warp Drive and Stargate headless runtime suites | Passed |
| Stargate window and rider, LTN, and Cybersyn 2 | Passed individually |
| Warp Drive window and paste with a player | Passed |
| Warp Drive window with 24 extra item groups | Passed separately at 175% scale, 1,376 pixels high (about 786 logical pixels) |
| Emulator data, TypeScript, unit, and browser tests | Passed individually |
| Shared module comparisons and `git diff --check` | Passed |
