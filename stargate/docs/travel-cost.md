# Stargate: Travel energy cost

Technical reference for the optional cost of crossings and for mods that change it. Player rules are in the [manual](../README.md#travel-energy-cost).

## Cost

```text
cost = weight × rate × distance factor × modifiers
```

- **Weight:** The empty weight plus the contents of every inventory and fluid tank. Equipment grids and crews are free.
- **Rate:** The `bte-stargate-travel-cost` map setting, in MJ per tonne. 0 turns the feature off.
- **Distance factor:** The shortest path along the space connections, divided by 15,000 km, and at least 1. It is 1 on one surface, on surfaces without a planet, and when no route exists. Hidden connections are skipped: mods with moving planets add them as shorter and longer variants of a route. Another mod can [supply the distance](#distance-source).
- **Modifiers:** Remote functions of other mods, multiplied together.

`scripts/travel_cost.lua` only computes costs. `Gate.spend` takes the energy from the bank and leaves direct-draw mode. `Gate.overdraw` closes the connection with the reason `travel-energy`.

## Payment

| | Wait setting off | Wait setting on |
| --- | --- | --- |
| **Traveler** | Pays on entry. Without enough energy, the connection closes and the traveler stays. | Stays until the bank holds the cost and 1 GJ of reserve. |
| **Train** | Each carriage pays in `step_in` as it goes into limbo. The first one the gate cannot pay for is wrecked by `Gate.cut_train`. | The whole train pays in `start`, as it is accepted. |

- The sending gate pays. A receiving gate never does.
- After a normal shutdown, a train that has started still pays for its carriages from what the bank has left.
- `record.energy_needed` holds the cost of a waiting train. It keeps the entry signal red. `Railway.check` clears it once the bank has enough, the block is empty, or the setting changes.
- A train still coming out of another gate cannot be refused. It waits like a train at a closed gate (`waiting_at`). Its cost includes the carriages still in transit and those that have not entered the first gate.

The settings never alter existing gates, so they skip the settings review and apply at once.

## Changing weights

Change the `bte-stargate-travel-cost` `mod-data` prototype in `data-updates.lua`. Weights are in kilograms.

| Field | Meaning |
| --- | --- |
| `entity_weights` | Empty weight by prototype name. Checked first. |
| `type_weights` | Empty weight by prototype type. Without an entry, a vehicle uses its own `weight`. |
| `default_weight` | Anything else. |
| `item_weights` | Weight by item name, instead of the item's own. |
| `fluid_weight` | One unit of fluid. |
| `reference_distance` | Longest route, in km, that costs the plain rate. |

```lua
local cost = data.raw["mod-data"]["bte-stargate-travel-cost"].data
cost.entity_weights["my-heavy-wagon"] = 5000
```

## Remote interface

Costs are in joules. The functions return `nil` for a gate without a destination and for any entity that is not a finished Stargate.

| `remote.call("bte-stargate", ...)` | Returns |
| --- | --- |
| `"version"` | `1`. Raised by a change that breaks callers. |
| `"travel_cost", gate, entity` | Cost of one character, vehicle, creature, or carriage. |
| `"train_travel_cost", gate, train` | Cost of a whole train. |
| `"travel_rates", gate` | `{person, wagon, tonne}`: a character without cargo, an empty cargo wagon, and a tonne of cargo. |
| `"add_travel_cost_modifier", interface, method` | Nothing. Registers a modifier. |
| `"remove_travel_cost_modifier", interface, method` | Nothing. |
| `"set_travel_distance_source", interface, method` | Nothing. Registers the distance source and replaces any other. |
| `"remove_travel_distance_source", interface, method` | Nothing. |

### Cost modifier

A modifier gets `{gate, destination, distance}` and returns a multiplier. `distance` is in km, 0 on one surface, or `nil` when unknown. An answer that is not a finite number of at least 0 counts as 1.

```lua
remote.add_interface("my-mod", {
  stargate_cost = function(crossing)
    return crossing.gate.force.technologies["my-efficient-gates"].researched and 0.5 or 1
  end
})

script.on_init(function()
  if remote.interfaces["bte-stargate"] then
    remote.call("bte-stargate", "add_travel_cost_modifier", "my-mod", "stargate_cost")
  end
end)
```

### Distance source

A mod that moves planets can supply the current distance. The function gets the same `{gate, destination, distance}`, where `distance` is the gate's own value, and returns kilometers.

- The gate divides the answer by 15,000 km. Unlike the gate's own distance, a shorter one lowers the cost below the plain rate, and 0 makes the crossing free.
- `nil`, or anything but a finite number of at least 0, keeps the gate's own distance.
- The function is not asked about gates on one surface. The **Travel energy cost rises with distance** map setting still applies.
- A waiting train's cost is checked again as the distance changes.

```lua
remote.add_interface("my-orbits", {
  stargate_distance = function(crossing)
    local from, to = crossing.gate.surface.planet, crossing.destination.surface.planet
    return from and to and current_kilometers(from.name, to.name) or nil
  end
})
-- In on_init and on_configuration_changed:
remote.call("bte-stargate", "set_travel_distance_source", "my-orbits", "stargate_distance")
```

### Rules for both

- Registrations are saved with the game and dropped when their mod is removed.
- Each gate keeps its factor for one second, so a change can take that long to apply.
- The functions must depend only on the game state, or multiplayer games desync.
- A quote requested inside one of them leaves out all modifiers and the distance source.
