# Stargate: Travel energy cost

Technical reference for the optional cost of crossings and for mods that change it. Player rules are in the [manual](../README.md#travel-energy-cost).

## Cost

```text
cost = weight × energy per tonne × distance factor
```

- **Weight:** A fixed value for characters, vehicles, creatures, and carriages. Only wagons add their cargo and fluid. Inventories are not read for anything but wagons.
- **Distance factor:** The shortest path along the space connections, divided by 15,000 km, and at least 1. It is 1 on one surface, on surfaces without a planet, and when no route exists. Hidden connections are skipped: mods with moving planets add them as shorter and longer variants of a route. Another mod can [supply the distance](mod-interface.md#distance-source).

`scripts/travel_cost.lua` only computes costs. The `bte-stargate-travel-cost` map setting turns the feature on. It applies to existing gates at once. It destroys or converts none of them, so the settings review shows no conflict.

## Payment

The rule: past the entry signal nothing waits. It crosses, or it is destroyed.

- `Gate.spend` takes the energy from the sending gate's bank and leaves direct-draw mode. A receiving gate never pays.
- **Travelers** and creatures pay in `Transfer.start`.
- **Carriages** pay one by one in `step_in` (`scripts/railway.lua`), when they have passed the ring and would leave the surface.
- **Fixed rate:** `crossing_rate` works out the rate once, when the train starts to cross at the edge of the gate, and `transfer.rate` keeps it for all carriages. Planets that move apart during the crossing therefore cost no wagon. The rate can also rise in the few seconds between the check at the signal and the edge, when the train may have no room to brake. If the store cannot cover the new rate for the whole train, the train pays the rate it was let through with (`record.approved`). This does not apply to trains driven by hand or still coming out of another gate, as they were not checked. A power shortage or another traveler can still use up the energy.
- **Too little energy:** the bank is emptied, and what tried to cross dies with its riders (`Hazards.destroy`). `Gate.overdraw` then closes the connection like a power failure, with the reason `travel-energy`. `Gate.cut_train` destroys the carriage in the ring. Everything in transit is lost, also travelers that have paid. Both halves of the train end up standing in manual mode, see [a gate that fails](architecture.md#a-gate-that-fails).
- **Two-way:** both gates pay for what they send. If either runs out, the connection closes and a train going in at the other end is cut too.
- **After a normal shutdown:** a started train goes on paying from what the store has left. If the store runs out, `Gate.overdraw` cuts the train and, in two-way mode, any train still entering at the other end.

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

## Other mods

Cost quotes and the distance source are part of the [interface for other mods](mod-interface.md).
