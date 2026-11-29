# Stargate: Logistic train dispatcher integration

Technical reference for **Beyond the Edge: Stargate**'s zero-configuration cross-planetary integrations with [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork) (`scripts/ltn.lua`) and [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) (`scripts/cybersyn.lua`, `prototypes/cybersyn.lua`), along with their shared routing engine (`scripts/routes.lua`). Player setup and rules are in the [Stargate manual](../README.md#logistic-train-networks); station signaling and carriage cloning are in [railway.md](railway.md).

## Design principles

1. **Zero gate configuration:** Pairing two station-mode Stargates on different surfaces of the same force is the entire setup. Gates carry no dispatcher toggle or network ID field; player network masks on ordinary depots, providers, and requesters remain in full control.
2. **State-independent topology:** Gate power, circuit conditions, on/off switches, and Aquilo frost never tear down dispatcher links or topologies. Trains dispatched toward a closed or charging gate wait naturally at its red entry signal without triggering expensive network re-synchronizations.
3. **Zero inactive UPS overhead:** `control.lua` filters `DISPATCHERS = {Cybersyn, Ltn}` into `ACTIVE_DISPATCHERS` at module load via `script.active_mods[...]`. Saves without a logistic-train mod register no extra event listeners, remote interfaces, or railway hooks.

## Cached surface graph and multi-hop pathfinding (`scripts/routes.lua`)

### Event-invalidated graph and strongly connected networks

`Routes.get()` maintains a cached routing graph in `storage.routes` containing directed station-gate links (`storage.station_gates`), per-force adjacency lists, and Tarjan **strongly connected components** (`size >= 2`) representing bidirectional planetary rail networks.

- **Station-name uniqueness filter:** Because multi-hop temporary schedule records target gates by `station` name, any station gate whose name collides with another `train-stop` of the same force on the same surface is excluded from `build_links()` until the duplicate name is resolved.
- **O(1) steady-state sync:** The cache invalidates immediately on gate pair/unpair, station-mode change, gate rename, gate removal, force merge, and any `train-stop` build/mine/destroy/rename event (backed by a `300`-tick fallback for silent third-party script renames). `graph.revision` increments **only** when the computed link signature actually changes, so `30`-tick `Ltn.sync(graph)` and `Cybersyn.sync(graph)` calls return immediately in steady state.

### Tiered pathfinding (`Routes.best`)

When routing a train from a departure `LuaTrain` or `train-stop` to one or more destination stops on another surface:

1. **Hop tiers (`tiered_routes`):** Cycle-free gate sequences are grouped by hop count from `min_hops` up to `min_hops + 3`. Gate hops dominate travel cost because each hop clones an entire train consist across surfaces.
2. **Single-route fast path:** When exactly one candidate route exists across all tiers, `Routes.best` returns it immediately with **zero** C++ pathfinder queries.
3. **Native track-cost scoring:** When multiple candidates share a hop tier, `Routes.best` queries `game.train_manager.request_train_path` (`type = "path"`, memoizing shared surface segments across candidates):
   - From a live `LuaTrain`, `request.train` is queried directly.
   - From a departure `train-stop`, single-headed trains query only the stop's forward rail direction while double-headed trains query both directions.
   - From an intermediate or final **arrival gate** (`link.partner`), `request.starts` queries the gate's cached southbound `arrive_rail`—never `partner.station`, which sits on the northbound departure lane and has no forward path out on double-track gates.
4. **Disconnected-island and broken-rail fallbacks:** If every `min_hops` candidate fails rail reachability (for instance, a direct `1`-hop gate sitting on an isolated Fulgora island while a `2`-hop route connects to the main rail network), `Routes.best` advances to `min_hops + 1`. If **all** tiers fail due to a temporarily broken rail, `Routes.best` falls back to `tiers[min_hops][1]` rather than dropping the gate stops—allowing the train to wait with Factorio's native "No path" alert and recover automatically once construction robots repair the track.

Temporary gate stops use `Routes.WAIT` (`not_at_station` on the gate itself `OR` `600` ticks / `10 s`), preventing hyper-fast trains that reach the recessed stop between `3`-tick checks from skipping the gate record prematurely while matching LTN's cleanup convention.

## LTN integration (`scripts/ltn.lua`)

Requires `? LogisticTrainNetwork >= 2.7.1` and interacts strictly through LTN's documented `logistic-train-network` remote interface and events:

- **Bidirected surface connections:** LTN's `connect_surfaces` registers undirected single-hop pairs that LTN does not chain internally. `Ltn.sync` registers one connection (`network_id = -1`, all networks) for every unordered surface pair belonging to the same strongly connected component (reachable **both** ways), disconnecting stale entity references cleanly in `Ltn.gate_removed` before a gate entity is destroyed.
- **O(1) delivery schedule injection:** On `on_dispatcher_updated` (without subscribing to LTN's expensive full-table `on_stops_updated` event), `route_delivery` resolves `delivery.from_id` and `to_id` in $O(1)$ via `game.get_entity_by_unit_number`, routing up to three cross-surface legs in reverse index order (`requester → depot`, `provider → requester`, and `depot → provider` when LTN's **Advanced cross-surface delivery** setting is enabled).
  - **Slow-cycle train advancement:** Because LTN fires `on_dispatcher_updated` at the end of its multi-tick dispatch cycle, fast trains may already have left their depot—or even finished loading at a nearby same-surface provider (`get_next_logistic_stop` already advancing to `"requester"`). `route_delivery` detects both cases, resolves all candidate home-depot bays from the schedule's first record, and updates the active destination index when pushing back the current stop.
  - **Requester delivery reset recovery:** When LTN's `ltn-dispatcher-requester-delivery-reset` setting is active, LTN strips temporary stops upon requester departure right before firing `on_delivery_completed`. `storage.ltn.homes` (tracked across clones and chained gates via `storage.ltn.moving`) records each cross-surface train's home depot so `on_delivery_completed` re-inserts the return gate hops automatically.
- **Clone handoff:** When the leading carriage is cloned, `Ltn.carriage_sent` calls `reassign_delivery` across pre-uncouple candidate train IDs onto the new clone; subsequent couplings are tracked natively by LTN, and `Ltn.arrived` calls `get_or_create_next_temp_stop` once the consist completes its final gate.

## Cybersyn 2 integration (`scripts/cybersyn.lua`)

Requires `? cybersyn2 >= 0.6.1` and registers `bte-stargate-cybersyn` in `prototypes/cybersyn.lua` as a topology and route plugin (original Project Cybersyn lacks a cross-surface plugin API and is unsupported):

- **Component topologies:** `node_topology_callback` and `vehicle_topology_callback` assign stops and trains on surfaces inside a strongly connected gate network (`size >= 2`) to a shared Cybersyn 2 topology (`bte-stargate-<root>`), calling `retopologize` whenever `graph.revision` advances while leaving isolated surfaces and player-assigned topology signals untouched.
- **Plugin take-over and `renew()` ID isolation:** Before dispatching `pickup`, `dropoff`, or `complete` across surfaces in the same gate topology, Cybersyn 2 invokes the route callback. Because Cybersyn 2 immediately fails any tracked train whose `LuaTrain` switches to `manual_mode`—and Stargate's railway drives every consist through the portal in `manual_mode`—`Cybersyn` temporarily removes the train from its `LuaTrainGroup` (preserving group records/interrupts), **uncouples and recouples its first two carriages (`renew()`)** to mint a fresh `LuaTrain.id` unknown to Cybersyn 2's manual-train monitor while holding it manual until `set_records` and `go_to_station(1)` are installed, restores its velocity in `automatic` mode, and returns `true` (`plugin_handoff`).
- **Multi-hop tracking and handoff:** `Cybersyn.carriage_sent` transfers the tracking record onto each hop's leading clone (decrementing `hops` directly on handed-over chained transfers where `arrived` is bypassed). Once `hops == 0` at `Cybersyn.arrived`, the train's schedule is cleaned, its `LuaTrainGroup` is restored (recreating group records if this was the group's sole train), and `route_plugin_handoff(delivery_id, train)` returns control to Cybersyn 2.
- **Destroyed-train cleanup:** Every `30` ticks (`Cybersyn.check`), if a tracked train or emerging carriage was destroyed mid-route, calling `route_plugin_handoff(delivery_id, nil)` followed by `fail_delivery` cleanly disposes of Cybersyn 2's volatile `Cybersyn.Train` wrapper without triggering queued next-tick cross-surface `goto` operations.

## Adding another train-dispatcher adapter

`control.lua` treats every logistic-train integration uniformly through a small adapter table:

```lua
{
  active = boolean,                                     -- gated on script.active_mods[...]
  init_storage = function(),                            -- initialize storage.<adapter>
  register = function(),                                -- bind remote interfaces / mod events
  sync = function(graph, force_update),                 -- 30-tick O(1) revision check against Routes.get()
  gate_removed = function(gate_id),                     -- pre-destruction link cleanup
  carriage_sent = function(candidates, clone, car, nb), -- follow first-carriage clone & chained hops
  arrived = function(train),                            -- restore schedule / hand off completed consist
  check = function(),                                   -- optional 30-tick orphan/failure sweep
}
```

Implementing this contract and appending the module to `DISPATCHERS` in `stargate/control.lua` automatically shares `Routes.get()`, `Routes.best()`, `Routes.records()`, and all railway lifecycle hooks.
