# Mod Portal entry: Beyond the Edge: Stargate

Fields to enter at https://mods.factorio.com when uploading `bte-stargate_<version>.zip`. Name, title, version, and dependencies come from `info.json`.

| Field | Value |
| --- | --- |
| Summary | Build Stargates on your planets and open a wormhole between paired gates. Characters, cars, tanks, Spidertrons, and even whole trains pass through and arrive instantly at the other gate. |
| Category | Content |
| Tags | Transportation, Trains, Planets, Logistics |
| License | MIT |
| Source URL | https://github.com/megaboich/factorio-beyond-the-edge/tree/main/stargate |
| Homepage | https://github.com/megaboich/factorio-beyond-the-edge |
| Thumbnail | `stargate/thumbnail.png` (also inside the zip) |
| Gallery | `gallery/*.jpg`, in file-name order |

## Description

Paste everything below the line into the Description field (Markdown). Check in the editor's preview that both video thumbnails link to YouTube.

---

Build Stargates on your planets and open a wormhole between paired gates. Characters, cars, tanks, Spidertrons, and even whole **trains** pass through and arrive instantly at the other gate.

![An open Stargate](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/stargate/docs/stargate-active.gif)

### Demo videos

| Opening burst, circuits, and trains (version 0.2.0) | Building a gate, Spidertron, and LTN (old demo) |
| :---: | :---: |
| [![Watch the Stargate 0.2.0 video on YouTube](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/media-posts/stargate/video/video2/thumbnail-small.jpg)](https://www.youtube.com/watch?v=Tc-ihxS6nJE) | [![Watch the first Stargate demo on YouTube](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/media-posts/stargate/video/video1/thumbnail-small.jpg)](https://www.youtube.com/watch?v=GeVcboYy4k0) |
| [Watch the 5.5-minute video on YouTube](https://www.youtube.com/watch?v=Tc-ihxS6nJE) | [Watch the 4.5-minute demo on YouTube](https://www.youtube.com/watch?v=GeVcboYy4k0) |

### How it works

Research **Stargate artifact decryption**, build gates on two planets, and power the sending gate. It needs a lot of energy: a 10 GJ charge to open, then about 1 GW while open. Choose the other gate as the destination and activate it. Keep clear of both gates while they open: the opening burst is deadly, unless you turn off the **Deadly opening burst** map setting.

At first, you can build one gate per planet. Travel is one-way, and a connection stays open for up to 5 minutes. Research unlocks:

- Longer connections, up to unlimited time.
- Two-way travel.
- Train stations with single or double tracks.
- Circuit control.
- More than one gate per planet.

This is a late-game mod. Mine 10,000 scrap on Fulgora, or 10,000 stone without Space Age, to unlock the research. When it is complete, you can craft the **Stargate Construction Kit**. Construction needs advanced materials.

Each gate stores energy in its own capacitors. They provide the discharge that opens the wormhole, and they keep the gate open through short power shortages.

Station gates work with the LTN and Cybersyn 2 train logistics mods. When there is no direct connection, trains take a route through several gates.

### Full manual

Recipes, costs, and detailed rules are in the manual on GitHub:
https://github.com/megaboich/factorio-beyond-the-edge/tree/main/stargate

### Compatibility

- Works with or without Space Age.
- Optional [LTN](https://mods.factorio.com/mod/LogisticTrainNetwork) and [Cybersyn 2](https://mods.factorio.com/mod/cybersyn2) support.
- Works with [Winter is Coming](https://mods.factorio.com/mod/winter-is-coming).
- Safe to add to existing saves.
- Multiplayer is experimental: it has not been tested with several connected players.
- Other **Beyond the Edge** mods: [Space Lab](https://mods.factorio.com/mod/bte-spacelab) and [Warp Drive](https://mods.factorio.com/mod/bte-warp-drive).

Bug reports and ideas are welcome on [GitHub Issues](https://github.com/megaboich/factorio-beyond-the-edge/issues) or the Discussion tab.

---

**About AI use:** Yes, AI was heavily involved, both in the code and in building the 3D models. I provided the designs, ideas, and direction, and I reviewed and playtested every change through many iterations. The graphics are 3D models built in code and rendered in Blender, not image generation. I made sure the code, documentation, automated tests, and UPS meet my standards as a software engineer, and I'm really proud of how this mod turned out.
