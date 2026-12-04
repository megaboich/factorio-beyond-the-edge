# Power bank mechanics

Two buildings in the **Beyond the Edge** family operate at gigawatt power scales far exceeding ordinary production machines: the [Warp Drive](../warp-drive/README.md) and the [Stargate](../stargate/README.md). Rather than connecting as fixed-wattage consumers—which would drag down electric network satisfaction across an entire factory or space platform whenever power is tight—both machines draw power through an internal **superconducting power bank**.

This document explains how a power bank stores energy, self-discharges, activates, shares surplus grid generation without browning out neighboring machines, and settles into zero-overhead steady operation.

## Capacitor storage and self-discharge

Each power bank holds up to a maximum **capacity** $C$ in joules. Unlike a standard Factorio accumulator, a power bank belongs exclusively to its host machine: stored energy cannot flow back into the electric network, and the bank does not appear in the network's accumulator charge bar.

Because superconducting storage requires active cryogenic containment, the bank loses **0.5% of its current charge every second** whether the machine is idle or running:

$$
P_{\mathrm{leak}} = \lambda E, \qquad \lambda = 0.005\ \mathrm{s^{-1}}
$$

Self-discharge scales proportionally with stored energy $E$: a full bank loses the most power, whereas a nearly empty bank loses almost nothing. Left disconnected from power, stored charge decays exponentially:

$$
E(t) = E_0\,e^{-\lambda t}
$$

An unpowered bank falls to **37%** charge after **200 s** and to **5%** after **10 minutes** (600 s). Keeping an idle bank ready at **100%** capacity continuously draws $\lambda C$ from the grid.

While active, the bank supplies the machine's continuous **operating load** $L$ (wormhole upkeep for a Stargate, or subspace field support for a Warp Drive) alongside self-discharge, replenished by whatever power $P_{\mathrm{in}}$ the electric network delivers:

$$
\frac{dE}{dt} = P_{\mathrm{in}} - L - \lambda E, \qquad 0 \leq E \leq C
$$

## Activation and outage reserve

Both machines require a **full** capacitor ($E = C$) and spend **80%** of capacity on activation. Warp Drive spends it immediately. Stargate draws it from the store over two seconds with no grid refill. The veil then forms for two seconds with only leakage replacement. Ignoring leakage, the operating reserve is:

$$
E_{\mathrm{initial}} = (1 - \alpha)\,C = 0.2\,C
$$

If grid power fails completely ($P_{\mathrm{in}} = 0$), the machine continues operating from its remaining charge $E$ until the capacitor reaches 0 J, lasting:

$$
t_{\mathrm{cover}} = \frac{1}{\lambda}\ln\!\left(1 + \frac{\lambda E}{L}\right) \;\approx\; \frac{E}{L + \tfrac{1}{2}\lambda E}
$$

As surplus grid power refills the capacitor back toward $C$ during operation, $t_{\mathrm{cover}}$ grows—allowing a well-supplied gate or drive to ride out progressively longer power interruptions.

## Stargate and Warp Drive parameters

A bank never requests more power from the electric network than its maximum draw ceiling:

$$
P_{\max} = L + \lambda C + R
$$

where $R$ is the **refill allowance** governing how rapidly spent activation energy is restored above running upkeep and full-bank leakage. Demand is also capped by remaining capacitor headroom, so once the bank reaches 100% charge its draw settles to $L + \lambda C$.

| Parameter | Stargate | Warp Drive (platform of mass $m$ in kg) |
| --- | --- | --- |
| **Capacity ($C$)** | 10 GJ | $m \cdot 100\ \mathrm{J/kg}$ |
| **Full self-discharge ($\lambda C$)** | 50 MW | $m \cdot 0.5\ \mathrm{W/kg}$ |
| **Idle trickle (keep charged)** | 50 MW | — |
| **Charging closed ($L = 0$)** | $R = 1\ \mathrm{GW}$ → up to 1.05 GW | $R = m \cdot 10\ \mathrm{W/kg}$ → up to $m \cdot 10.5\ \mathrm{W/kg}$ |
| **Activation expenditure (80%)** | 8 GJ spent, 2 GJ retained | $m \cdot 80\ \mathrm{J/kg}$ spent, $m \cdot 20\ \mathrm{J/kg}$ retained |
| **Operating load ($L$)** | 1 GW (open wormhole) | $m \cdot 10\ \mathrm{W/kg}$ per warp level $\ell$ |
| **Operating refill ($R$)** | 200 MW → up to 1.25 GW | $m \cdot 10\ \mathrm{W/kg}$ (plus next level's support while climbing) |
| **Steady draw when full ($L + \lambda C$)** | 1.05 GW | $(\ell \cdot 10 + 0.5)\,m\ \mathrm{W/kg}$ |

With ample surplus power, charging an empty bank from 0% to 100% takes $\frac{1}{\lambda}\ln\!\left(\frac{R + \lambda C}{R}\right) \approx 9.8\ \mathrm{s}$ on both machines. Replenishing the 80% activation expenditure while running takes roughly **37 s** on a Stargate and **8 s** on a Warp Drive.

![Stargate power cycle](power/stargate-cycle.svg)

*Stargate power cycle: the gate holds full at 50 MW until engagement at 15 s. Discharge ends at 17 s with about 2 GJ left. The portal opens for traffic at 19 s. The gate draws up to 1.25 GW while refilling and settles to 1.05 GW once full.*

![Warp Drive power cycle](power/warp-drive-cycle.svg)

*Warp Drive power cycle on a 10,000 t platform: charges its 1 GJ capacitor at 105 MW, breaches subspace, and climbs 0.5 levels/s to Warp-5 while refilling the reserve, settling at 505 MW (500 MW support + 5 MW leakage).*

## Adaptive surplus grid sharing

In Factorio's electric network, all secondary-priority consumers receive the exact same satisfaction fraction whenever total demand exceeds generation. If a Stargate requested **1.25 GW** instantaneously on a **500 MW** factory grid, every assembler, inserter, and pump on that grid would immediately slow down.

Instead, each power bank **probes** available surplus capacity dynamically by adjusting an internal power request $Q$ every tick (1/60 s):

- **Fully satisfied ($P_{\mathrm{in}} \geq 0.999\,Q$):** Demand steps upward by $s$, and the step size accelerates by 10% per satisfied tick from **10 MW** up to **50 MW**:

$$
Q \leftarrow Q + s, \qquad s \leftarrow \min(1.1\,s,\ 50\ \mathrm{MW})
$$

- **Grid shortfall ($P_{\mathrm{in}} < 0.999\,Q$):** The grid was overloaded. Demand backs off below delivered power by the greater of $s$ or twice the shortfall (floored at half of delivered power), resets $s$ to **10 MW**, and **holds steady for 2 s** before probing upward again:

$$
Q \leftarrow \max\!\Big(\tfrac{1}{2}P_{\mathrm{in}},\ \min\!\big(P_{\mathrm{in}},\ Q - \max(s,\ 2\,(Q - P_{\mathrm{in}}))\big)\Big), \qquad s \leftarrow 10\ \mathrm{MW}
$$

Backing off by twice the bank's own shortfall compensates for the proportional loss experienced simultaneously by factory machines, restoring 100% factory satisfaction within one or two ticks. Upon warp activation, $s$ resets to **50 MW**. Stargate instead resumes the adaptive request when its veil settles.

![Three gates sharing spare power](power/shared-gates.svg)

*Three Stargates engaging 0.33 s apart beside a 300 MW factory with 200 MW of spare generation. Factory satisfaction experiences only single-tick probe dips every 2 s while the three gates divide the surplus.*

In headless in-game verification with three Stargates competing for **100 MW** of surplus alongside a **300 MW** factory load, the factory retains **99.97%** of its required energy while the gates capture roughly **80%** of the tight surplus (95–99% on single-gate or high-headroom grids).

## Practical grid behavior

- **Steam turbines, nuclear, and fusion generators** throttle output to match demand, so their unused capacity counts as available surplus: a charging bank ramps them up without slowing factory machines.
- **Solar panels** contribute whatever power remains above active factory demand.
- **Accumulators** sit at tertiary priority below secondary consumers. When generators alone cannot cover $Q$, accumulators discharge to satisfy the power bank just like any other machine—so leaving a Stargate open on a solar-accumulator grid at night will drain its accumulators unless gated by circuit logic.
- **Arrival order:** Because banks back off proportionally to current draw, an earlier-activated gate retains a larger share of limited surplus power than gates switched on later, though their combined draw tracks total grid headroom closely.
- **Steady-state handoff:** Once a bank has remained 100% full and fully satisfied for **5 s**, per-tick script probing suspends completely and Factorio's native C++ electric network handles the constant $L + \lambda C$ draw directly. Network power statistics are checked once per second (10 ticks during active warp); if any shortfall occurs, the deficit is deducted from $E$ and per-tick adaptive probing resumes within a second.

## Implementation notes

The power bank is implemented in `warp-drive/scripts/power_bank.lua` and mirrored verbatim in `stargate/scripts/power_bank.lua` (since Factorio mods are packaged independently; charts are generated from the same equations by `tools/power-charts.py`, and sharing dynamics are modeled in `stargate/tests/power-model.py`):

- **Hidden `secondary-input` interface:** Factorio displays any `tertiary` electric interface buffer inside the network's accumulator bar even when `output_flow_limit = 0`. Both mods therefore use a hidden `electric-energy-interface` configured as `secondary-input` with a `1`-tick `electric_buffer_size`, drained into `bank.charge` in script `storage` each active tick. Using a multi-tick buffer drained less frequently caused `input_flow_limit` spikes that dipped grid satisfaction.
- **Direct steady mode:** In steady draw, the interface's `power_usage` is set to the exact steady load with a `1`-tick buffer so active gates and steady `1 GW` tachyon detectors leave `on_tick` entirely. Network delivery is verified by comparing summed `PowerBank.expected` joules against `electric_network.parent_network.statistics.get_input_count(...)`. Switched-off gates zero their interface immediately and evaluate exponential self-discharge analytically from `decay_from` when inspected or re-enabled.
- **Why local probing beats reading `flow_last_tick`:** Querying network spare capacity directly caused multiple banks on the same grid to observe identical spare headroom on the same tick and oscillate against one another. Independent additive-increase / multiplicative-backoff probing converges without cross-entity coordination.
