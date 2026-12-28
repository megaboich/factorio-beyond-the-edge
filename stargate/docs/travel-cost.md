# Stargate: Travel energy cost

Technical reference for the optional cost of crossings and for mods that change it. Player rules are in the [manual](../README.md#travel-energy-cost).

## Cost

```text
cost = weight × energy per tonne × distance factor
```

- **Weight:** A fixed value for characters, vehicles, and carriages. Only wagons add their cargo and fluid. Creatures weigh 0, so they cannot drain a gate. Inventories are not read for anything but wagons.
- **Distance factor:** The shortest path along the space connections, divided by 15,000 km, and at least 1. It is 1 on one surface, on surfaces without a planet, and when no route exists. Hidden connections are skipped: mods with moving planets add them as shorter and longer variants of a route. Another mod can [supply the distance](#distance-source).

`scripts/travel_cost.lua` only computes costs. The `bte-stargate-travel-cost` map setting turns the feature on. It changes nothing on existing gates, so the settings review applies it at once.

## Payment

`Gate.spend` takes the energy from the bank and leaves direct-draw mode. It never takes the last 1 GJ (`Gate.travel_reserve`, one second of upkeep), so a payment cannot close the connection. The sending gate pays. A receiving gate never does.

- **Travelers** pay in `Transfer.start`, or as much as the bank can spare.
- **Trains** pay once in `start` (`scripts/railway.lua`), when the gate accepts them. A train is therefore never cut for lack of travel energy. `fare` caps the cost at `Gate.travel_limit`, the store at 99.9% less the reserve. Without the cap, a train heavier than that could never cross.

## Trains

The entry signal is green as usual. `funded` checks each train once, when it reserves the signal and still has room to brake:

1. `Railway.check` sees the signal turn `reserved`, at most 3 ticks late. The game does not tell which train reserved it. If several trains are moving toward the gate, `has_reserved` follows the path of each: only the right one has nothing but reserved signals up to the entry signal. The lengths of the lanes do not matter.
2. If the bank holds the train's cost and the reserve, the train loses no time. `record.cleared` sets its cost aside, so travelers that cross before it cannot spend it.
3. If not, the entry signal's circuit closes. A train ignores that once it has reserved the signal, so at the next check `turn_away` replaces a hidden rail behind the ring. The train drops its reservation and brakes at its normal rate. It stops at the entry signal, or at a chain signal before it, so a stacker's junction stays free.
4. `record.refused` keeps the train and its cost, also for the window. The cost is worked out again once a second, because the cargo or the distance can change. The signal opens when the bank holds enough, or when the train is gone or heads elsewhere. If another train goes first, it is checked in the same way.

Replacing the rail stops every train bound for the gate, wherever it is. `turn_away` gives each its path and speed back in the same tick, so only the one at the signal notices. This includes trains that stand at a signal: without it, players get a "no path" alert. Switching just that train to manual and back frees the signal too, but Cybersyn 2 then fails its delivery. The [measurements](../../docs/dev/factorio-runtime.md) are in the runtime guide.

Some trains reach the edge without passing the signal in this way. `admit` checks them there:

- **Driven by hand:** the train stops before the ring, and `record.energy_barrier` keeps the barrier up until there is enough energy.
- **Held at the edge** (automatic, but the gate could not take it when it arrived): it stays held.
- **Still coming out of another gate:** it cannot be refused. It waits like a train at a closed gate (`waiting_at`). Its cost includes the carriages still in transit and those that have not entered the first gate.

An automatic train can also get there without enough energy, such as after a power cut, or if the setting was turned on when it was already past the signal. `admit` then holds it before the ring, and gives it its schedule back when it crosses. No train crosses without paying its full cost, up to the cap.

## Changing weights

Change the `bte-stargate-travel-cost` `mod-data` prototype in `data-updates.lua`. Weights are in kilograms.

| Field | Default | Meaning |
| --- | --- | --- |
| `energy_per_tonne` | 100,000,000 | Joules for one tonne up to the reference distance. |
| `reference_distance` | 15,000 | Longest route, in km, that costs the plain rate. |
| `character` | 500 | A character. |
| `vehicle` | 1,000 | A car, tank, or Spidertron. |
| `carriage` | 1,000 | A locomotive or an empty wagon. |
| `fluid` | 0.1 | One unit of fluid in a wagon. 10 units of molten iron make an iron plate of 1 kg. |

## Remote interface

Costs are in joules, and 0 while the map setting is off. The functions return `nil` for a gate without a destination and for any entity that is not a finished Stargate.

| `remote.call("bte-stargate", ...)` | Returns |
| --- | --- |
| `"version"` | `1`. Raised by a change that breaks callers. |
| `"travel_cost_per_tonne", gate` | Cost of one tonne to the gate's destination. |
| `"travel_cost", gate, entity` | Cost of one character, vehicle, or carriage. |
| `"train_travel_cost", gate, train` | Cost of a whole train, with the cap. |
| `"set_travel_distance_source", interface, method` | Nothing. Registers the distance source and replaces any other. |
| `"remove_travel_distance_source", interface, method` | Nothing. |

### Distance source

A mod that moves planets can supply the current distance. The function gets `{gate, destination, distance}`, where `distance` is the gate's own value in km or `nil`, and returns kilometers.

- The gate divides the answer by the reference distance. Unlike the gate's own distance, a shorter one lowers the cost below the plain rate, and 0 makes the crossing free.
- `nil`, or anything but a finite number of at least 0, keeps the gate's own distance.
- The function is not asked about gates on one surface.
- Each gate keeps its factor for one second, so a change can take that long to apply.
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
