# Mod Portal entry: Beyond the Edge: Stargate

Fields to enter at https://mods.factorio.com when uploading `bte-stargate_<version>.zip`. Name, title, version, and dependencies come from `info.json`.

| Field | Value |
| --- | --- |
| Summary | Build gates that link planets. Characters, cars, tanks, Spidertrons, and whole trains on normal schedules pass between paired gates. Works with or without Space Age, with LTN and Cybersyn 2 support. |
| Category | Content |
| Tags | Transportation, Trains, Planets, Logistics |
| License | MIT |
| Source URL | https://github.com/megaboich/factorio-beyond-the-edge/tree/main/stargate |
| Homepage | https://github.com/megaboich/factorio-beyond-the-edge |
| Thumbnail | `stargate/thumbnail.png` (also inside the zip) |
| Gallery | `gallery/*.jpg`, in file-name order |

## Description

Paste everything below the line into the Description field (Markdown). Check in the editor's preview that the video thumbnail links to YouTube.

---

Stargate adds player-built gates that link planetary surfaces. Characters, vehicles, and trains on normal schedules travel between paired gates.

![An open Stargate](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/stargate/docs/stargate-active.gif)

### Demo video

[![Watch the Stargate demo on YouTube](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/media-posts/stargate/video/thumbnail-small.jpg)](https://www.youtube.com/watch?v=GeVcboYy4k0)

[Watch the 4.5-minute demo on YouTube](https://www.youtube.com/watch?v=GeVcboYy4k0)

### How it works

- **Construction:** research **Experimental Gates**, craft a **Stargate Construction Kit** (one rocket), and place it on a planet. Deliver plates and components to the **Construction Site**, and the gate assembles itself in 60 seconds. Once assembled, a gate is permanent.
- **Power:** each gate has a 10 GJ capacitor bank. It charges from spare power, opens when full, and needs 1 GW to stay open.
- **Travel:** walk or drive into the open ring. Characters, cars, tanks, Spidertrons, and wandering enemies travel with their crew, cargo, fuel, and equipment.
- **Random jumps:** a gate with no partner sends travellers to an unexplored spot on a random visited world. Make one such jump to unlock **Controllable Stargate Jumps** research and pair gates into fixed routes.
- **Trains:** with **Stargate Rail Transit**, a paired gate becomes a train station on single or double track. Trains pass carriage by carriage and keep their cargo, fuel, schedule, interrupts, and train group.
- **Logistic train networks:** LTN and Cybersyn 2 deliveries route across gates on their own, through planets in between, with nothing to set up.

### Full manual

Recipes, technology costs, power figures, train signal rules, and logistic network setup are in the manual on GitHub:
https://github.com/megaboich/factorio-beyond-the-edge/tree/main/stargate

### Compatibility

- Requires Factorio 2.1. Space Age is optional. Without it, the kit, the site, and the technologies use base game materials and science, and gates link Nauvis with itself and with surfaces added by other mods.
- Optional support for [LTN](https://mods.factorio.com/mod/LogisticTrainNetwork) 2.7.1 or newer and [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) 0.6.1 or newer.
- Needs no other mod.
- Other **Beyond the Edge** mods: [Space Lab](https://mods.factorio.com/mod/bte-spacelab) and [Warp Drive](https://mods.factorio.com/mod/bte-warp-drive).
- Safe to add to an existing save: it changes no existing recipe, technology, or building.

Bug reports and ideas are welcome on [GitHub Issues](https://github.com/megaboich/factorio-beyond-the-edge/issues) or the Discussion tab.
