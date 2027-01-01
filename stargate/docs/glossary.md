# Stargate glossary

This glossary fixes the terms and descriptions used for Stargate in every text. The [writing guide](../../docs/writing-guide.md) has the general rules on style, structure, and shared terms.

## Approved descriptions

Use these texts word for word. When one changes, update every place listed with it in the same change.

**One-line summary.** Used in `info.json` (`description`), `strings.cfg` (`[mod-description]`), and the Mod Portal summary. The opening line of the Mod Portal description repeats it and may set **trains** in bold.

> Build Stargates on your planets and open a wormhole between paired gates. Characters, cars, tanks, Spidertrons, and even whole trains pass through and arrive instantly at the other gate.

**Manual lead.** Used as the first paragraph of `stargate/README.md`.

> **Beyond the Edge: Stargate** is a standalone mod for **Factorio**, with or without the **Space Age** expansion. It adds Stargates that players build on their planets. Activating a gate opens a wormhole to its paired gate. Characters, vehicles, wildlife, and trains (manual or automated) cross it instantly. Travel is one-way, from the sending gate to the receiving gate, until two-way travel is researched. Without Space Age, gates connect places on Nauvis and surfaces added by other mods.

**Root README lead.** Used as the first sentence of the Stargate section in the root `README.md`, followed by its bullet list.

> Adds Stargates that open wormholes between planets, for one-way travel or two-way travel after research.

**Artifact technology descriptions.** Used in `strings.cfg` (`[technology-description]`). They hint at the Fulgorans but never name them or their planet, because the technologies also exist without Space Age and other mods can change how they are unlocked. The story stays vague on purpose.

**Ancient Stargate artifacts:**

> Strange machine fragments lie buried in the ground, left behind by an ancient civilization. It mastered electricity, used up everything around it, and then departed. Nobody knows where. A first brief analysis suggests an incredible device: a ring that opens a portal to distant worlds, like a gate to the stars. The records engraved on the fragments are encrypted.

**Stargate artifact decryption:**

> Decrypts the records engraved on the ancient fragments. They describe how the ring opens, how much power it takes, and why it needs a second ring at the other end. They do not say where their authors went. This is enough knowledge to build a Stargate. Pair two gates for one-way travel on foot or in vehicles. A connection stays open for up to 5 minutes.

## No references to the TV series

Do not mention the films or TV series, and do not compare the mod with them. Avoid phrases such as "as in the series", "like in the show", or "canon". Fans recognize the references on their own, and other players do not need them.

This also rules out show terms the mod does not use (see the table below), quotes, character names, and logos.

## Preferred terms

| Concept | Use | Avoid | Notes |
| --- | --- | --- | --- |
| The building | **Stargate**, or **gate** after the first mention | portal, ring (for the whole building) | "Ring" means only the circular part between the towers. |
| Two gates that work together | **paired gate**, **partner gate**, **destination** (GUI field) | linked gate, connected gate | "Pair" is also the verb: "pair it with another gate". |
| Starting a connection | **activate**, **open** | dial, dialling, engage | **Activate** and **Deactivate** are the GUI buttons. |
| Ending a connection | **deactivate**, **close**, **shutdown** (noun) | hang up, disengage | |
| The link between two open gates | **wormhole** in descriptions; **connection** for its gameplay state (timer, operating time, cooldown) | portal, tunnel, bridge | "The connection closes after 5 minutes", not "the wormhole closes". |
| The open gate | **open gate**, **ring** (where travelers enter), **wormhole** (what forms when the gate opens) | veil, event horizon, puddle, portal surface | Players walk or drive "into the open gate" or "into the ring". For the look, say "rippling blue surface" or "rippling blue light". "Veil" stays an internal name in code and technical docs only. |
| The signal with the open gate icon | **Active Stargate** | portal signal | Shown before gate names in chat messages. |
| The dangerous opening effect | **opening burst** | kawoosh (in rules and settings), explosion | The setting is **Deadly opening burst**. |
| The opening vortex | **kawoosh**, **unstable vortex** | water column, column of water | It looks like water, but it is a surge of raw energy. Use "kawoosh" only to describe the opening itself, as in the manual's activation section and [`kawoosh.md`](kawoosh.md). |
| Roles in a connection | **sending gate** (sender), **receiving gate** (receiver) | origin gate, outgoing gate, incoming gate | |
| Travel direction | **one-way**, **two-way** | duplex (except in the technology name), bidirectional | **Stargate duplex mode** is the technology name only. |
| Passing through a gate | **cross**, **pass through**, **crossing** (noun), **in transit** | teleport, warp, jump (in descriptions), step through (for trains or vehicles) | Characters walk, vehicles drive, and trains pass through. "Step" applies only to characters. |
| Anything that crosses | **traveler** for characters and vehicles; **train** and **carriage** for rolling stock | object, entity | `I` "Incoming objects" is an existing circuit label and stays as it is. |
| Energy store | **capacitor bank** or **capacitors**; **charge**; **stored energy** (GUI) | battery, accumulator | The shared model is the [power bank](../../docs/power.md). Use "power bank" only in technical docs. |
| Energy spent on crossings | **travel energy cost**; "the gate **spends** stored energy" | fee, toll, price, fuel | The map setting is **Hardcore: travel energy cost**. Weights are in tonnes (t), rates in MJ per tonne. Trains **wait** at the entry signal for enough stored energy. Past it, what cannot be paid for is **destroyed**, and the connection closes. |
| Time limit | **operating time** | duration, uptime | Matches the technology names. |
| A train cut by a gate that runs out of energy or freezes | **cut in two**, **front half** (what was already out), **rear half** (what stayed) | split, severed, decoupled | Use "half" also when the parts are not equal. |
| What happens to things that cross when a gate closes, fails, or has no room | **laws of crossing**, "law 3" | rules of transit | The numbered list in the manual is the only place that states them. Other sections link to it. Add a law at the end, or update every "law" reference. |
| A map setting that would destroy or convert gates, or close their connections | **conflicts with existing gates** | affects, changes existing gates | Other settings, such as the travel energy cost, also apply to existing gates, but without a conflict. |
| Rest after shutdown | **cooldown** | recharge time | |
| Rail feature | **train station mode**, **station gate**, **single track**, **double track** | rail gate, train gate | |
| The panel in the bottom left corner of the gate | **control panel** | console, west tower | It has a **large screen** (the gate's role), a **small screen** (arrivals), and a **bar** (the charge). Circuit wires connect next to it. |
| Building process | **Stargate construction kit** (item), **Stargate construction site**, **Assembling Stargate** | blueprint, ghost | The manual capitalizes these names in bold prose. The locale uses Factorio's sentence case. |

## Describing what the mod does

- **Main feature:** gates that players build and what crosses them: characters, vehicles, wildlife, and trains.
- Name the vehicle types players know: cars, tanks, and Spidertrons. Name wagons only when it matters.
- Say "instantly" or "arrive at the other gate". Each crossing still takes 3.4 s of cutscene, so do not promise zero travel time in rules text.
- One-way travel is the default and two-way travel is a research upgrade. Say so whenever both modes appear in a summary.
- For a return trip, say that the connection must close first (by deactivation at the sending gate or at the time limit), and that the other gate then activates.
- A setup step that activates a gate also gives its power needs: a full 10 GJ charge from spare power at up to 1 GW, then 1 GW while open.
- Mention heat only in the Aquilo section. The only exceptions are the status messages of a frozen gate and the note on Winter is Coming under **Compatibility and technical details**.
- The opening burst is dangerous only with **Deadly opening burst** on. Name the setting when describing the danger.
- The in-game hazard warning (`hazard-tip`) is vague on purpose, so that players find out for themselves. Do not add details to it.
- Give each map setting one short sentence about what it allows. Say once, not per setting, that an "Allow" setting hides its research when off. Mod settings and the settings review use the same description text.
- Do not mention in player texts that the crossing cutscene can be skipped.
