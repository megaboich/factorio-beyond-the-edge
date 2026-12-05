# Stargate: Logistic train dispatcher integration

Technical reference for the **Beyond the Edge: Stargate** integrations with two logistic train mods. Both need no configuration.

- [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork): `scripts/ltn.lua`.
- [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2): `scripts/cybersyn.lua` and `prototypes/cybersyn.lua`.
- Shared routing engine: `scripts/routes.lua`.

Player setup and rules are in the [Stargate manual](../README.md#logistic-train-networks). Station signals and carriage cloning are in [railway.md](railway.md).

## Design principles

1. **No gate configuration:** Pairing two station-mode Stargates of the same force on different surfaces is the whole setup. Gates have no dispatcher toggle and no network ID field. Player network masks on ordinary depots, providers, and requesters stay in full control.
2. **Topology ignores gate state:** Gate power, circuit conditions, on and off switches, and Aquilo frost never remove dispatcher links or topologies. A train sent toward a closed or charging gate waits at its red entry signal. No network resync is triggered.
3. **No cost when inactive:** At module load, `control.lua` filters `DISPATCHERS = {Cybersyn, Ltn}` into `ACTIVE_DISPATCHERS` using `script.active_mods[...]`. Saves without a logistic train mod register no extra event handlers, remote interfaces, or railway hooks.

## Cached surface graph and multi-hop pathfinding (`scripts/routes.lua`)

![A dispatcher route through two gate pairs, from a Nauvis provider to an Aquilo requester](multi-hop-routing.svg)

### Event-invalidated graph and strongly connected networks

`Routes.get()` keeps a cached routing graph in `storage.routes`. It holds:

- directed station gate links (`storage.station_gates`);
- adjacency lists per force;
- Tarjan **strongly connected components** with `size >= 2`. Each one is a planetary rail network reachable in both directions.

Rules:

- **Unique station names:** Multi-hop temporary schedule records target gates by `station` name. A station gate whose name matches another `train-stop` of the same force on the same surface is left out of `build_links()` until the name is unique.
- **O(1) steady state:** The cache is invalidated at once on gate pairing and unpairing, station mode change, gate rename, gate removal, force merge, and any `train-stop` build, mine, destroy, or rename event. A `300`-tick fallback catches silent renames by other mods' scripts. `graph.revision` increases **only** when the computed link signature changes. The `30`-tick `Ltn.sync(graph)` and `Cybersyn.sync(graph)` calls therefore return at once in steady state.

### Tiered pathfinding (`Routes.best`)

`Routes.best` routes a train from a departure `LuaTrain` or `train-stop` to one or more destination stops on another surface.

1. **Hop tiers (`tiered_routes`):** Gate sequences without cycles are grouped by hop count, from `min_hops` up to `min_hops + 3`. Hops dominate travel cost, because each hop clones the whole train to another surface.
2. **Single route:** If exactly one candidate exists across all tiers, it is returned at once with **zero** engine pathfinder queries.
3. **Track cost scoring:** If several candidates share a hop tier, `Routes.best` calls `game.train_manager.request_train_path` (`type = "path"`). Surface segments shared between candidates are memoized.
   - From a live `LuaTrain`, it queries `request.train`.
   - From a departure `train-stop`, single-headed trains query only the stop's forward rail direction. Double-headed trains query both directions.
   - From an intermediate or final **arrival gate** (`link.partner`), `request.starts` uses the gate's cached southbound `arrive_rail`. It never uses `partner.station`: that stop sits on the northbound departure lane and has no forward path out on double-track gates.
4. **Fallbacks for isolated islands and broken rails:** If every `min_hops` candidate fails rail reachability, `Routes.best` moves to `min_hops + 1`. Example: a direct `1`-hop gate on an isolated Fulgora island, while a `2`-hop route reaches the main rail network. If **all** tiers fail because a rail is temporarily broken, it returns `tiers[min_hops][1]` instead of dropping the gate stops. The train then waits with Factorio's "No path" alert and recovers once construction robots repair the track.

Temporary gate stops use `Routes.WAIT`: `not_at_station` on the gate itself, `OR` `600` ticks (`10 s`). This stops very fast trains that reach the recessed stop between `3`-tick checks from skipping the gate record too early. It also matches LTN's cleanup convention.

## LTN integration (`scripts/ltn.lua`)

Requires `? LogisticTrainNetwork >= 2.7.1`. It uses only LTN's documented `logistic-train-network` remote interface and events.

- **Surface connections in both directions:** LTN's `connect_surfaces` registers undirected single-hop pairs, and LTN does not chain them. `Ltn.sync` registers one connection (`network_id = -1`, all networks) for every unordered surface pair in the same strongly connected component (reachable **both** ways). `Ltn.gate_removed` disconnects stale entity references before a gate entity is destroyed.
- **O(1) schedule injection:** The mod listens to `on_dispatcher_updated`. It does not subscribe to LTN's expensive full-table `on_stops_updated` event. `route_delivery` resolves `delivery.from_id` and `to_id` in $O(1)$ with `game.get_entity_by_unit_number`. It routes up to three cross-surface legs in reverse index order:
  - `requester → depot`;
  - `provider → requester`;
  - `depot → provider`, when LTN's **Advanced cross-surface delivery** setting is enabled.
- **Trains that moved before the event:** LTN fires `on_dispatcher_updated` at the end of its dispatch cycle, which spans several ticks. A fast train may already have left its depot. It may even have finished loading at a nearby provider on the same surface, with `get_next_logistic_stop` already at `"requester"`. `route_delivery` detects both cases. It resolves all candidate home depot bays from the schedule's first record and updates the active destination index when it pushes back the current stop.
- **Requester delivery reset:** With LTN's `ltn-dispatcher-requester-delivery-reset` setting active, LTN removes temporary stops when the train leaves the requester, just before firing `on_delivery_completed`. `storage.ltn.homes` records each cross-surface train's home depot. It is tracked across clones and chained gates through `storage.ltn.moving`. On `on_delivery_completed`, the return gate hops are inserted again.
- **Clone handoff:** When the leading carriage is cloned, `Ltn.carriage_sent` calls `reassign_delivery` from the candidate train IDs before uncoupling onto the new clone. LTN tracks later couplings itself. After the final gate, `Ltn.arrived` calls `get_or_create_next_temp_stop`.

## Cybersyn 2 integration (`scripts/cybersyn.lua`)

Requires `? cybersyn2 >= 0.6.1`. `prototypes/cybersyn.lua` registers `bte-stargate-cybersyn` as a topology and route plugin. The original Project Cybersyn has no cross-surface plugin API and is not supported.

- **Component topologies:** `node_topology_callback` and `vehicle_topology_callback` place stops and trains on surfaces inside a strongly connected gate network (`size >= 2`) into a shared Cybersyn 2 topology (`bte-stargate-<root>`). They call `retopologize` whenever `graph.revision` increases. Isolated surfaces and player-assigned topology signals are left unchanged.
- **Plugin takeover and `renew()` ID isolation:** Cybersyn 2 calls the route callback before it dispatches `pickup`, `dropoff`, or `complete` across surfaces in the same gate topology. Cybersyn 2 fails any tracked train whose `LuaTrain` switches to `manual_mode`. Stargate's railway drives every train through the portal in `manual_mode`. So the plugin:
  1. removes the train from its `LuaTrainGroup` for now, keeping group records and interrupts;
  2. **uncouples and recouples the first two carriages (`renew()`)**, which creates a new `LuaTrain.id` unknown to Cybersyn 2's manual train monitor;
  3. keeps the train manual until `set_records` and `go_to_station(1)` are installed;
  4. restores its speed in `automatic` mode;
  5. returns `true` (`plugin_handoff`).
- **Multi-hop tracking and handoff:** `Cybersyn.carriage_sent` moves the tracking record onto each hop's leading clone. On chained transfers that skip `arrived`, it decrements `hops` directly. When `hops == 0` at `Cybersyn.arrived`:
  - the train's schedule is cleaned;
  - its `LuaTrainGroup` is restored, with group records recreated if it was the group's only train;
  - `route_plugin_handoff(delivery_id, train)` returns control to Cybersyn 2.
- **Destroyed train cleanup:** Every `30` ticks, `Cybersyn.check` looks for tracked trains or emerging carriages destroyed mid-route. It calls `route_plugin_handoff(delivery_id, nil)` and then `fail_delivery`. This disposes of Cybersyn 2's volatile `Cybersyn.Train` wrapper without triggering queued cross-surface `goto` operations on the next tick.

## Adding another train-dispatcher adapter

`control.lua` handles every logistic train integration through the same small adapter table:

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

To add an adapter, implement this contract and append the module to `DISPATCHERS` in `stargate/control.lua`. It then shares `Routes.get()`, `Routes.best()`, `Routes.records()`, and all railway lifecycle hooks.
