# Stargate: Interface for other mods

Technical reference for mods that work together with Stargate: the remote interface, the events, and the distance source for the [travel energy cost](travel-cost.md). To change weights and rates, see [Changing weights](travel-cost.md#changing-weights). The construction materials are described in [Architecture](architecture.md).

## Remote interface

| `remote.call("bte-stargate", ...)` | Returns |
| --- | --- |
| `"version"` | `1`. Raised by a change that breaks callers. |
| `"get_gates", force_index` | [All finished gates](#gates-and-connections) of one force, or of every force without an index. |
| `"get_gate", gate` | The same table for one gate, or `nil` for any other entity. |
| `"travel_cost_per_tonne", gate` | Cost of one tonne to the gate's destination. |
| `"travel_cost", gate, entity` | Cost of one character, vehicle, or carriage. |
| `"train_travel_cost", gate, train` | Cost of a whole train. |
| `"set_travel_distance_source", interface, method` | Nothing. Registers the [distance source](#distance-source) and replaces any other. |
| `"remove_travel_distance_source", interface, method` | Nothing. |

Costs are in joules, and 0 while the map setting is off. The cost functions return `nil` for a gate without a destination and for any entity that is not a finished Stargate. While a gate is connected, its costs are for the other end of the connection.

### Gates and connections

`get_gates` returns a list with one table for each finished Stargate. The tables are copies, so changing them does not change a gate.

| Field | Meaning |
| --- | --- |
| `gate` | The Stargate entity. Another mod can [replace it](#replaced-buildings). |
| `gate_id` | The gate ID shown in the gate window. It never changes and is never used again. |
| `name` | The name of the gate. |
| `destination` | The Stargate selected as destination, or `nil`. A connection from another gate does not change it. |
| `connection` | The current connection, or `nil`. |
| `connection.gate` | The Stargate at the other end. It can belong to another force. |
| `connection.gate_id` | The ID of that gate. |
| `connection.direction` | `"sending"`, `"receiving"`, or `"two-way"`, as seen from `gate`. |
| `connection.open` | `false` while the gates charge and open, then `true`. |
| `connection.closes_at` | The tick at which the operating time ends. `nil` while the gates open, and without a time limit. |

Both ends of a connection list it. With a force index, the other end can be missing from the list.

## Events

The events are `custom-event` prototypes (`prototypes/events.lua`), so other mods subscribe to them by name. Every event also has the usual `name`, `tick`, and `mod_name`.

| Event | Raised when | Fields |
| --- | --- | --- |
| `bte-on-stargate-changed` | A gate is built, removed, or renamed, or has another destination or building. | `change`, `gate`, `gate_id`, `unit_number`, `gate_name` |
| `bte-on-stargate-connection-changed` | Two gates start to open a connection, it is open, or it closes. | `change`, `from`, `to`, `from_gate_id`, `to_gate_id`, `from_unit_number`, `to_unit_number`, `two_way`, `reason` |
| `bte-on-stargate-traveler-crossed` | A character, vehicle, or creature has arrived. | `entity`, `from`, `to`, `from_gate_id`, `to_gate_id` |
| `bte-on-stargate-train-crossed` | A train is through with its last carriage and has its schedule back. | `train`, `old_train_id`, `from`, `to`, `from_gate_id`, `to_gate_id` |

- **`change` of a gate:** `"built"`, `"removed"`, `"renamed"`, `"destination"`, or [`"replaced"`](#replaced-buildings). More can be added, so handle unknown ones. A gate loses its destination when that gate is removed, which also raises the event.
- **`change` of a connection:** `"opening"`, `"open"`, or `"closed"`. A connection can close without having been open.
- **`from` and `to`:** The sending and the receiving gate. With `two_way`, `from` is the gate that was activated.
- **`reason`:** Only with `"closed"`. `"manual"`, `"circuit"`, `"timeout"` (the operating time is over), `"power"`, `"frozen"`, `"travel-energy"`, `"ignition"` (the gates could not finish opening), `"destroyed"`, or `"lost"` (a gate was removed). More can be added, so handle unknown ones.
- **Entities can be missing:** `gate`, `from`, and `to` are `nil` if the gate no longer exists when the event is raised. Keep gates by `gate_id`.
- **`old_train_id`:** The game gives a train a new ID when it crosses. This is the ID from before. Carriages that were lost or stayed behind are not part of `train`. If the sending gate failed and cut the train, `train` stands behind the receiving gate in manual mode. A train that passes through several gates at once raises one event, after the last of them, with its ID from before the first.
- **Drivers and passengers:** Only their vehicle or train raises an event.
- **Timing:** `scripts/events.lua` collects the events and raises them at the end of the tick, or in the next one. Handlers can therefore change or destroy gates.
- **No event:** A changed force, for example after two forces are merged, and a changed travel energy cost.

`defines.events` has the event only if Stargate is installed. Subscribing to an unknown name is an error, so check it first. Events only report changes: read `get_gates` once in `on_init` and `on_configuration_changed`.

```lua
local function read_all()
  storage.gates = {}
  if not remote.interfaces["bte-stargate"] then return end
  for _, info in pairs(remote.call("bte-stargate", "get_gates")) do
    storage.gates[info.gate_id] = info
  end
end
script.on_init(read_all)
script.on_configuration_changed(read_all)

local function read_one(gate, gate_id)
  storage.gates[gate_id] = gate and remote.call("bte-stargate", "get_gate", gate)
end
if defines.events["bte-on-stargate-changed"] then
  script.on_event("bte-on-stargate-changed", function(event)
    read_one(event.gate, event.gate_id)
  end)
  script.on_event("bte-on-stargate-connection-changed", function(event)
    read_one(event.from, event.from_gate_id)
    read_one(event.to, event.to_gate_id)
  end)
end
```

## Replaced buildings

A mod can replace the building of a finished gate with its own version, for example to change its need for heat with the season. The gate keeps its ID, name, destination, tracks, charge, connection, and trains in transit.

- **What counts as a gate:** Every building with the fixed recipe `bte-stargate-portal`. A copy of the `bte-stargate` prototype has it.
- **How to replace it:** Create the new building at the same position with `fast_replace = true`, which also keeps the wires. Without it, the wires have to be connected again.
- **Events:** `script_raised_destroy` and `script_raised_built` are welcome in either order, but not needed. After `script_raised_destroy` alone, the gate is removed at the start of the next tick.
- **A new gate in the same place:** If a script destroys a gate and builds one of the same force there in the same tick, it counts as the same gate. A gate of another force is a new gate, and so is a gate cloned onto the place.
- **`unit_number`, `from_unit_number`, and `to_unit_number`:** The unit number of the first building of the gate. `gate.unit_number` can differ.
- **Heat:** The building decides whether the gate freezes. If a copy with `heating_energy = "0W"` exists, construction sites show frost only on planets that required heating before the final fixes stage.

## Distance source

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
