-- Cybersyn 2 waits for a train to have been seen for its vehicle warm-up time (20 s) before it
-- dispatches it: one second lets the moving case's train be dispatched while it is still on its way.
data.raw["double-setting"]["cybersyn2-setting-vehicle-warmup-time"].default_value = 1
