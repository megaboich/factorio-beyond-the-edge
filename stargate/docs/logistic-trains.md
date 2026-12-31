# Stargate: Logistic train dispatcher integration

Technical reference for the **Beyond the Edge: Stargate** integrations with two logistic train mods. Both need no configuration.

- [LTN – Logistic Train Network](https://mods.factorio.com/mod/LogisticTrainNetwork): `scripts/ltn.lua`.
- [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2): `scripts/cybersyn.lua` and `prototypes/cybersyn.lua`.
- Shared routing engine: `scripts/routes.lua`.

Player setup and rules are in the [Stargate manual](../README.md#logistic-train-networks). Station signals and carriage cloning are in [railway.md](railway.md).

## Design principles

1. **Automatic integration:** Station gates of the same force need a route in both directions between surfaces. Separate one-way pairs can provide the two directions. Gates have no dispatcher toggle or network ID field. Player network masks on depots, providers, and requesters stay in full control.
2. **Topology ignores gate state:** Gate power, circuit conditions, on and off switches, and Aquilo frost never remove dispatcher links or topologies. A train sent toward a closed or charging gate waits at its red entry signal. No network resync is triggered.
3. **No cost when inactive:** At module load, `control.lua` filters `DISPATCHERS = {Cybersyn, Ltn}` into `ACTIVE_DISPATCHERS` using `script.active_mods[...]`. Saves without a logistic train mod register no extra event handlers, remote interfaces, or railway hooks.

## Cached surface graph and multi-hop pathfinding (`scripts/routes.lua`)

![A dispatcher route through two gate pairs, from a Nauvis provider to an Aquilo requester](multi-hop-routing.svg)

### Event-invalidated graph and strongly connected networks

`Routes.get()` keeps a cached routing graph in `storage.routes`. It holds:

- directed station gate links (`storage.station_gates`). A gate that selected no destination gets a return link through the lowest-ID **two-way** station gate of the same force, on another surface, that selected it. A one-way gate cannot carry trains back, so it gives none;
- adjacency lists per force;
- Tarjan **strongly connected components** with `size >= 2`. Each one is a planetary rail network reachable in both directions.

Rules:

- **Unique station names:** Multi-hop temporary schedule records target gates by `station` name. A station gate whose name matches another `train-stop` of the same force on the same surface is left out of `build_links()` until the name is unique.
- **Cached graph:** Pairing, direction changes, station layout changes, gate removal, force merges, and train stop construction, removal, or renaming invalidate the graph. A `300`-tick fallback catches silent renames. Each rebuild indexes eligible return gates by destination in one pass. Normal refreshes advance `graph.revision` only when the link signature changes. The `30`-tick dispatcher syncs return immediately when the revision matches.

### Dispatch and entry

The dispatcher graph supplies temporary stops for the entrances along a route. `Railway.check` uses the open connection at entry, including for chained transfers. Each accepted transfer keeps that exit until it finishes. A later graph change affects new route requests. It does not redirect trains already scheduled or reserve an exit for a particular delivery.

### Tiered pathfinding (`Routes.best`)

`Routes.best` routes a train from a departure `LuaTrain` or `train-stop` to one or more destination stops on another surface.

1. **Hop tiers (`tiered_routes`):** Gate sequences without cycles are grouped by hop count, from `min_hops` up to `min_hops + 3`. Hops dominate travel cost, because each hop clones the whole train to another surface.
2. **Single route:** If exactly one candidate exists across all tiers, it is returned at once with **zero** engine pathfinder queries.
3. **Track cost scoring:** If several candidates share a hop tier, `Routes.best` calls `game.train_manager.request_train_path` (`type = "path"`). Surface segments shared between candidates are memoized.
   - From a live `LuaTrain`, it queries `request.train`.
   - From a departure `train-stop`, single-headed trains query only the stop's forward rail direction. Double-headed trains query both directions.
   - From an intermediate or final **arrival gate** (`link.partner`), `request.starts` uses the gate's cached southbound `arrive_rail`. It never uses `partner.station`: that stop sits on the northbound departure lane and has no forward path out on double-track gates.
4. **Fallbacks for isolated islands and broken rails:** If every `min_hops` candidate fails rail reachability, `Routes.best` moves to `min_hops + 1`. Example: a direct `1`-hop gate on an isolated Fulgora island, while a `2`-hop route reaches the main rail network. If **all** tiers fail because a rail is temporarily broken, it returns `tiers[min_hops][1]` instead of dropping the gate stops. The train then waits with Factorio's "No path" alert and recovers once construction robots repair the track.

Temporary gate stops use a `600`-tick (`10 s`) wait. LTN adds `not_at_station` on the gate itself as an alternative to match its cleanup convention. Both forms prevent a fast train reaching the recessed stop between checks from skipping the gate record too early.

## LTN integration (`scripts/ltn.lua`)

Requires `? LogisticTrainNetwork >= 2.7.1`. It uses only LTN's documented `logistic-train-network` remote interface and events.

- **Surface connections in both directions:** LTN's `connect_surfaces` registers undirected single-hop pairs, and LTN does not chain them. `Ltn.sync` registers one connection (`network_id = -1`, all networks) for every unordered surface pair reachable both ways. It disconnects live gates when routes change. LTN handles destroyed gates so it can clear their references from active deliveries too.
- **O(1) schedule injection:** The mod listens to `on_dispatcher_updated`. It does not subscribe to LTN's expensive full-table `on_stops_updated` event. `route_delivery` resolves `delivery.from_id` and `to_id` in $O(1)$ with `game.get_entity_by_unit_number`. It routes up to three cross-surface legs in reverse index order:
  - `requester → depot`;
  - `provider → requester`;
  - `depot → provider`, when LTN's **Advanced cross-surface delivery** setting is enabled.
- **Trains that moved before the event:** LTN fires `on_dispatcher_updated` at the end of its dispatch cycle, which spans several ticks. A fast train may already have left its depot. It may even have finished loading at a nearby provider on the same surface, with `get_next_logistic_stop` already at `"requester"`. `route_delivery` detects both cases. It resolves all candidate home depot bays from the schedule's first record and updates the active destination index when it pushes back the current stop.
- **Requester delivery reset:** With LTN's `ltn-dispatcher-requester-delivery-reset` setting active, LTN removes temporary stops when the train leaves the requester, just before firing `on_delivery_completed`. `storage.ltn.homes` records each cross-surface train's home depot. It is tracked across clones and chained gates through `storage.ltn.moving`. On `on_delivery_completed`, the return gate hops are inserted again.
- **Clone handoff:** `Ltn.parked` calls `reassign_delivery` with the train IDs from before and after uncoupling the leading carriage. Its parked clone carries the delivery during the `204`-tick wait. `Ltn.released` moves the delivery from the parked train to the arrival clone once placement succeeds. LTN sees a valid train throughout the wait and tracks later couplings itself. After the final gate, `Ltn.arrived` calls `get_or_create_next_temp_stop`.
- **Cut trains:** LTN's interface has no call to fail a delivery, and LTN does not react to manual mode. It does fail a delivery whose train no longer exists. When a failing gate has [cut a train](railway.md#cut-trains), `Ltn.cut` therefore reassigns the delivery to a hidden locomotive on a parking rail and destroys that locomotive. If the pool is full or the locomotive cannot be placed, `Ltn.check` retries the saved train IDs every 30 ticks. LTN sends its usual message and `on_delivery_failed`.

## Cybersyn 2 integration (`scripts/cybersyn.lua`)

Requires `? cybersyn2 >= 0.6.1`. `prototypes/cybersyn.lua` registers `bte-stargate-cybersyn` as a topology and route plugin. The original Project Cybersyn has no cross-surface plugin API and is not supported.

- **Component topologies:** `node_topology_callback` and `vehicle_topology_callback` place stops and trains on surfaces inside a strongly connected gate network (`size >= 2`) into a shared Cybersyn 2 topology (`bte-stargate-<root>`). They call `retopologize` whenever `graph.revision` increases. Isolated surfaces and player-assigned topology signals are left unchanged.
- **Plugin takeover and `renew()` ID isolation:** Cybersyn 2 calls the route callback before it dispatches `pickup`, `dropoff`, or `complete` across surfaces in the same gate topology. Cybersyn 2 fails any tracked train whose `LuaTrain` switches to `manual_mode`. Stargate's railway drives every train through the portal in `manual_mode`. So the plugin:
  1. removes the train from its `LuaTrainGroup` for now, keeping group records and interrupts;
  2. **uncouples and recouples the first two carriages (`renew()`)**, which creates a new `LuaTrain.id` unknown to Cybersyn 2's manual train monitor;
  3. keeps the train manual until `set_records` and `go_to_station(1)` are installed;
  4. restores its speed in `automatic` mode;
  5. returns `true` (`plugin_handoff`).
- **Multi-hop tracking and handoff:** `Cybersyn.parked` moves the tracking record onto each hop's leading carriage in limbo. `Cybersyn.released` moves it to that carriage's clone at the partner without counting another hop. On chained transfers that skip `arrived`, `parked` decrements `hops` directly. When `hops == 0` at `Cybersyn.arrived`:
  - the train's schedule is cleaned;
  - its `LuaTrainGroup` is restored, with group records recreated if it was the group's only train;
  - `route_plugin_handoff(delivery_id, train)` returns control to Cybersyn 2.
- **Destroyed train cleanup:** Every `30` ticks, `Cybersyn.check` looks for tracked trains or emerging carriages destroyed mid-route. It calls `route_plugin_handoff(delivery_id, nil)` and then `fail_delivery`. This disposes of Cybersyn 2's volatile `Cybersyn.Train` wrapper without triggering queued cross-surface `goto` operations on the next tick.
- **Cut trains:** `Cybersyn.parked` returns the original group schedule for the transfer to keep in `recovery`. The gate can then restore the rear half even if the first carriage is already several gates ahead. `Cybersyn.cut` restores the group of the half with the delivery and fails the delivery once. Both halves stay in manual mode.

## Adding another train-dispatcher adapter

`control.lua` handles every logistic train integration through the same small adapter table:

```lua
{
  active = boolean,                                     -- gated on script.active_mods[...]
  init_storage = function(),                            -- initialize storage.<adapter>
  register = function(),                                -- bind remote interfaces / mod events
  sync = function(graph, force_update),                 -- 30-tick O(1) revision check against Routes.get()
  gate_removed = function(gate_id),                     -- pre-destruction link cleanup
  parked = function(candidates, clone, car, nb),        -- returns whether tracked and an optional recovery schedule
  released = function(car, clone),                      -- first carriage successfully leaves limbo
  arrived = function(train),                            -- restore schedule / hand off completed consist
  cut = function(ids, train),                           -- a failing gate cut the train: fail its delivery
  check = function(),                                   -- optional 30-tick orphan/failure sweep
}
```

To add an adapter, implement this contract and append the module to `DISPATCHERS` in `stargate/control.lua`. It then shares `Routes.get()`, `Routes.best()`, `Routes.records()`, and all railway lifecycle hooks.
