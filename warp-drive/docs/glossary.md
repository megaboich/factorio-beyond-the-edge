# Warp Drive glossary

This glossary fixes the terms and descriptions used for Warp Drive in every text. The [writing guide](../../docs/writing-guide.md) has the general rules on style, structure, and shared terms.

## Approved descriptions

Use these texts word for word. When one changes, update every place listed with it in the same change.

**One-line summary.** Used in `info.json` (`description`), `strings.cfg` (`[mod-description]`), and the Mod Portal summary.

> Adds the Warp Drive, a space platform building that lets the platform enter subspace and travel at 10 or more times its thruster speed. It also speeds up research with deep-space tachyons.

**Building description.** Used in `strings.cfg` for the item. The entity description adds "Each space platform can have only one."

> Lets its platform enter and stay in subspace after Practical Warp Drive research. It also works as a tachyon detector that speeds up research.

## Preferred terms

| Concept | Use | Avoid | Notes |
| --- | --- | --- | --- |
| The building | **Warp Drive**, or **drive** after the first mention | core, reactor, engine | "Engine" is easily confused with thrusters. |
| The two modes | **operating mode**: **Warp drive** and **Tachyon detector (science boost)** | experimental mode, practical mode | These are the GUI labels. **Warp drive** comes first. The short forms are "detector" and "warp mode". |
| Starting warp | **engage**, **enter warp** | activate, jump, breach subspace | **Engage warp drive** is the GUI button. |
| Ending warp | **disengage**, **leave warp** | deactivate, drop out, exit | **Disengage** is the GUI button. |
| What the drive does | **lets the platform enter subspace**, **lets it stay in subspace** | moves, carries, propels the platform | Thrusters move the platform. The drive opens the way into subspace and keeps the platform there, which multiplies its speed. |
| Being in subspace | **in warp**, **during warp** | at warp, warp flight, teleport, slipstream | |
| Speed step | **warp level**, **Warp-1**, **Warp-5** | warp factor, gear | |
| Speed including warp | **speed in warp**, or **current speed** for the live value | effective speed, subspace velocity | |
| Energy store | **warp reserve** | capacitor, support reserve, battery | The shared model is the [power bank](../../docs/power.md). Use "power bank" and "capacitor" only in technical docs. |
| Filling the reserve before warp | **charging** | spooling, spin-up | |
| Wait after leaving warp | **re-entry lockout** | cooldown | "Cooldown" is the internal state name. |
| Conditions for warp | **entry requirements** | prerequisites, preconditions | |
| Ends of a route | **both ends of the route**, **the destination** | endpoints, endpoint clearance | |
| What the detector detects | **tachyons**; **tachyon density** in particles/s | tachyon field, flux | |
| Effect on Practical Warp Drive | **research bonus**, **bonus** | acceleration, multiplier (except in formulas) | |
| Effect on other research | **science boost**, **boost** | Tachyon Science Boost | Available after **Practical Warp Drive** research. |
| Laboratories that receive the bonus | **laboratories on the platform**, **onboard laboratories**, **laboratories on planets** | local branch, relay branch, remote transfer | "Relay" appears only as the name of a factor in the formula. |
| Circuit conditions | **Engage if**, **Disengage if**, **Start detector if**, **Stop detector if**, **Start boost if**, **Stop boost if** | "if condition" | These are the GUI labels, in the same form as **Activate if** in Stargate. |
| Circuit outputs | **output**, **signal** | telemetry | The GUI checkbox is **Read warp drive signals**. The GUI panel is **Circuit connection**, as in the base game. |

## Describing what the mod does

- **Main feature:** subspace travel. Mention the research bonus second.
- Mention that warp requires **Practical Warp Drive** research whenever both uses appear together.
- State the trade-off once: no asteroids appear in warp, so the platform cannot collect resources there.
- Give speeds with the thruster speed they need. For example: "Warp-5 at 250 km/s: 12,500 km/s".
- Give power per 1,000 t of platform mass, with one worked example. Keep J/kg and W/kg for the technical docs. The GUI reserve size is the only exception.
- Describe setup in two parts: unlocking **Practical Warp Drive** with the detector, then using warp once it is researched.
