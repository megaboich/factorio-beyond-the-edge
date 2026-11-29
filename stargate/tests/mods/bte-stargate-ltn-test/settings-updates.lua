-- The advanced case needs a depot serving a provider on another surface.
data.raw["bool-setting"]["ltn-advanced-cross-surface-delivery"].default_value = true
-- A slow dispatcher, as in a large game: LTN raises on_dispatcher_updated only at the end of its
-- cycle, so a train given a delivery has left its depot by then (a player's save: the gate stop
-- added before the provider was skipped, and the train looked for a path to another surface).
data.raw["int-setting"]["ltn-dispatcher-nth_tick"].default_value = 30
-- Resets the schedule when leaving the requester, which must not strip the return gates to a depot
-- on another surface.
data.raw["bool-setting"]["ltn-dispatcher-requester-delivery-reset"].default_value = true
