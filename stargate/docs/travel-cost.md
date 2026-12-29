# Stargate: Travel energy cost

Technical reference for the optional cost of crossings and for mods that change it. Player rules are in the [manual](../README.md#travel-energy-cost).

## Cost

```text
cost = weight × energy per tonne × distance factor
```

- **Weight:** A fixed value for characters, vehicles, creatures, and carriages. Only wagons add their cargo and fluid. Inventories are not read for anything but wagons.
- **Distance factor:** The shortest path along the space connections, divided by 15,000 km, and at least 1. It is 1 on one surface, on surfaces without a planet, and when no route exists. Hidden connections are skipped: mods with moving planets add them as shorter and longer variants of a route. Another mod can [supply the distance](#distance-source).

`scripts/travel_cost.lua` only computes costs. The `bte-stargate-travel-cost` map setting turns the feature on. It applies to existing gates at once. It destroys or converts none of them, so the settings review shows no conflict.

## Payment

The rule: past the entry signal nothing waits. It crosses, or it is destroyed.

- `Gate.spend` takes the energy from the sending gate's bank and leaves direct-draw mode. A receiving gate never pays.
- **Travelers** and creatures pay in `Transfer.start`.
- **Carriages** pay one by one in `step_in` (`scripts/railway.lua`), when they have passed the ring and would leave the surface.
- **Fixed rate:** `crossing_rate` works out the rate once, when the train starts to cross at the edge of the gate, and `transfer.rate` keeps it for all carriages. Planets that move apart during the crossing therefore cost no wagon. The rate can also rise in the few seconds between the check at the signal and the edge, when the train may have no room to brake. If the store cannot cover the new rate for the whole train, the train pays the rate it was let through with (`record.approved`). This does not apply to trains driven by hand or still coming out of another gate, as they were not checked. A power shortage or another traveler can still use up the energy.
- **Too little energy:** the bank is emptied, and what tried to cross dies with its riders (`Hazards.destroy`). `Gate.overdraw` then closes the connection like a power failure, with the reason `travel-energy`. `Gate.cut_train` destroys the carriage in the ring and leaves those behind it cut off, in manual mode.
- **Two-way:** both gates pay for what they send. If either runs out, the connection closes and a train going in at the other end is cut too.
- **After a normal shutdown:** a started train goes on paying from what the store has left. `Gate.overdraw` then only cuts the train, as there is no connection to close.

The bank refills at 200 MW while the gate is open. In a headless test, a locomotive and 8 wagons crossed in 136 ticks, during which the gate took in 0.5 GJ.

## Trains

The entry signal is green as usual. `funded` checks each train once, when it reserves the signal and still has room to brake:

1. `Railway.check` sees the signal turn `reserved`, at most 3 ticks late. The game does not tell which train reserved it. If several trains are moving toward the gate, `has_reserved` follows the path of each: only the right one has nothing but reserved signals up to the entry signal. The lengths of the lanes do not matter.
2. If the bank holds the train's cost, the train loses no time.
3. If not, the entry signal's circuit closes. A train ignores that once it has reserved the signal, so at the next check `turn_away` replaces a hidden rail behind the ring. The train drops its reservation and brakes at its normal rate. It stops at the entry signal, or at a chain signal before it, so a stacker's junction stays free.
4. `record.refused` keeps the train and its cost, also for the window. The cost is worked out again once a second with the current distance, because that or the cargo can change. The signal opens when the bank holds enough, or when the train is gone or heads elsewhere. If another train goes first, it is checked in the same way.

Replacing the rail stops every train bound for the gate, wherever it is. `turn_away` gives each its path and speed back in the same tick, so only the one at the signal notices. This includes trains that stand at a signal: without it, players get a "no path" alert. Switching just that train to manual and back frees the signal too, but Cybersyn 2 then fails its delivery. The [measurements](../../docs/dev/factorio-runtime.md) are in the runtime guide.

A train that costs more than a full bank holds stays at the signal until it is unloaded or removed, and the signal stays red for others. The gate window says so.

Trains driven by hand and trains still coming out of another gate do not get this check. They go in and pay carriage by carriage.

## Script time

Measured in 2.1.28, headless, with `LuaProfiler`, on 21 open station gates:

| Work | How often | Time |
| --- | --- | --- |
| `Railway.check` with the setting off | Every 3 ticks | 0.071 ms |
| `Railway.check` with the setting on | Every 3 ticks | 0.080 ms |
| Finding the train that reserved the signal, 30 trains bound for the gate | Once per approach | 0.05 to 0.2 ms |
| Turning a train away, 30 trains bound for the gate | Once per train turned away | 0.4 to 1.0 ms |

Turning a train away finds a new path for every train bound for the gate, so it grows with their number. The test track was a single straight line. A larger network takes longer.

## Changing weights

Change the `bte-stargate-travel-cost` `mod-data` prototype in `data-updates.lua`. Weights are in kilograms.

| Field | Default | Meaning |
| --- | --- | --- |
| `energy_per_tonne` | 100,000,000 | Joules for one tonne up to the reference distance. |
| `reference_distance` | 15,000 | Longest route, in km, that costs the plain rate. |
| `character` | 500 | A character. |
| `car` | 1,000 | A car, or any other vehicle of the type `car`. |
| `spidertron` | 2,000 | A Spidertron. |
| `locomotive` | 2,000 | A locomotive. |
| `wagon` | 1,000 | An empty wagon. |
| `creature` | 1,000 | A biter or any other unit. |
| `small_creature` | 500 | A unit with little health. |
| `small_creature_health` | 100 | The most health a small creature has. |
| `names` | Tank 2,000 | Weights of single entities by name, instead of the value of their kind. |
| `fluid` | 0.1 | One unit of fluid in a wagon. 10 units of molten iron make an iron plate of 1 kg. |

The game gives units no weight, so their maximum health decides. Higher quality raises it. Creatures from other mods need no change. Tanks have the same type as cars, so add those of another mod to `names`.

## Remote interface

Costs are in joules, and 0 while the map setting is off. The cost functions return `nil` for a gate without a destination and for any entity that is not a finished Stargate.

| `remote.call("bte-stargate", ...)` | Returns |
| --- | --- |
| `"version"` | `1`. Raised by a change that breaks callers. |
| `"get_gates", force_index` | [All finished gates](#gates-and-connections) of one force, or of every force without an index. |
| `"travel_cost_per_tonne", gate` | Cost of one tonne to the gate's destination. |
| `"travel_cost", gate, entity` | Cost of one character, vehicle, or carriage. |
| `"train_travel_cost", gate, train` | Cost of a whole train. |
| `"set_travel_distance_source", interface, method` | Nothing. Registers the distance source and replaces any other. |
| `"remove_travel_distance_source", interface, method` | Nothing. |

### Gates and connections

`get_gates` returns a list with one table for each finished Stargate. It works with the map setting on or off. The tables are copies, so changing them does not change a gate.

| Field | Meaning |
| --- | --- |
| `gate` | The Stargate entity. |
| `name` | The name of the gate. |
| `destination` | The Stargate selected as destination, or `nil`. A connection from another gate does not change it. |
| `connection` | The current connection, or `nil`. |
| `connection.gate` | The Stargate at the other end. It can belong to another force. |
| `connection.direction` | `"sending"`, `"receiving"`, or `"two-way"`, as seen from `gate`. |
| `connection.open` | `false` while the gates charge and open, then `true`. |

Both ends of a connection list it. To draw each connection once, skip a gate whose `unit_number` is higher than that of the other end. With a force index, the other end can be missing from the list. No event reports a change, so call the function when the map is shown and about once a second while it stays open.

```lua
for _, info in pairs(remote.call("bte-stargate", "get_gates", player.force_index)) do
  if info.connection and info.connection.open then
    draw_line(info.gate.surface, info.connection.gate.surface, info.connection.direction)
  end
end
```

### Distance source

A mod that moves planets can supply the current distance. The function gets `{gate, destination, distance}`, where `distance` is the gate's own value in km or `nil`, and returns kilometers.

- The gate divides the answer by the reference distance. Unlike the gate's own distance, a shorter one lowers the cost below the plain rate, and 0 makes the crossing free.
- `nil`, or anything but a finite number of at least 0, keeps the gate's own distance.
- The function is not asked about gates on one surface.
- Each gate keeps its factor for up to one second, so a change can take that long to apply to travelers, quotes, and signal `M`. A gate asks again when it checks a train and when a train starts to cross.
- The registration is saved with the game and dropped when its mod is removed.
- The function must depend only on the game state, or multiplayer games desync.
- A cost requested inside the function uses the gate's own distance.

```lua
remote.add_interface("my-orbits", {
  stargate_distance = function(crossing)
    local from, to = crossing.gate.surface.planet, crossing.destination.surface.planet
    return from and to and current_kilometers(from.name, to.name) or nil
  end
})
-- In on_init and on_configuration_changed:
if remote.interfaces["bte-stargate"] then
  remote.call("bte-stargate", "set_travel_distance_source", "my-orbits", "stargate_distance")
end
```
