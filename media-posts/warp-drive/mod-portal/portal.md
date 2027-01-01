# Mod Portal entry: Beyond the Edge: Warp Drive

Fields to enter at https://mods.factorio.com when uploading `bte-warp-drive_<version>.zip`. Name, title, version, and dependencies come from `info.json`. Publish Space Lab first, because this mod lists it as an optional dependency.

| Field | Value |
| --- | --- |
| Summary | Adds the Warp Drive, a space platform building that lets the platform enter subspace and travel at 10 or more times its thruster speed. It also speeds up research with deep-space tachyons. |
| Category | Content |
| Tags | Planets, Transportation, Circuit network, Power |
| License | MIT |
| Source URL | https://github.com/megaboich/factorio-beyond-the-edge/tree/main/warp-drive |
| Homepage | https://github.com/megaboich/factorio-beyond-the-edge |
| Thumbnail | `warp-drive/thumbnail.png` (also inside the zip) |
| Gallery | `gallery/*.jpg`, in file-name order |

## Description

Paste everything below the line into the Description field (Markdown). Check in the editor's preview that the video thumbnail links to YouTube.

---

Adds the Warp Drive, a space platform building with two modes. As a warp drive, it lets the platform enter subspace and travel at 10 or more times its thruster speed, with no asteroids in the way. As a tachyon detector, it speeds up research, and the bonus grows as the platform travels deeper into space.

![Warp Drive in warp](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/warp-drive/docs/warp-drive-warp.gif)

### Demo video

[![Watch the Warp Drive demo on YouTube](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/media-posts/warp-drive/video/thumbnail-small.jpg)](https://www.youtube.com/watch?v=i347-PD4jQw)

[Watch the 5.5-minute demo on YouTube](https://www.youtube.com/watch?v=i347-PD4jQw)

### How it works

First, unlock warp travel by researching **Practical Warp Drive**:

1. Research **Theoretical Warp Drive**, then build a Warp Drive on a space platform. It starts as a tachyon detector.
2. Select **Practical Warp Drive** as the active research. It costs a billion science units, so it needs the detector's bonus.
3. Send the platform toward the Shattered Planet. The bonus grows with distance, speed, and detector power.

Once **Practical Warp Drive** is researched:

- **Enter warp:** Set the drive to warp mode and press **Engage warp drive**. The warp level rises with thruster speed and power: 10 times faster at Warp-1, 50 times at Warp-5.
- **Collect resources:** No asteroids appear in warp, so your platform has to leave warp from time to time to collect them. Circuit conditions can automate this.
- **Boost other research:** Outside warp, the detector speeds up any research, in laboratories on the platform or on planets.

Your platform still needs thrusters, fuel, and enough power. The heavier it is, the more power warp takes. Each platform can have one Warp Drive.

### Full manual

Costs, formulas, and circuit signals are in the manual on GitHub:
https://github.com/megaboich/factorio-beyond-the-edge/tree/main/warp-drive

### Compatibility

- Requires Factorio 2.1 with Space Age.
- Needs no mod other than Space Age.
- Other Beyond the Edge mods: [Space Lab](https://mods.factorio.com/mod/bte-spacelab) and [Stargate](https://mods.factorio.com/mod/bte-stargate).
- Can be added to an existing save. It does not change existing recipes, technologies, or buildings.

Bug reports and ideas are welcome on [GitHub Issues](https://github.com/megaboich/factorio-beyond-the-edge/issues) or the Discussion tab.

---

**About AI use:** Yes, AI was heavily involved, both in the code and in building the 3D models. I provided the designs, ideas, and direction, and I reviewed and playtested every change through many iterations. The graphics are 3D models built in code and rendered in Blender, not image generation. I made sure the code, documentation, automated tests, and UPS meet my standards as a software engineer, and I'm really proud of how this mod turned out.
