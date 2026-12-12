# Mod Portal entry: Beyond the Edge: Warp Drive

Fields to enter at https://mods.factorio.com when uploading `bte-warp-drive_<version>.zip`. Name, title, version, and dependencies come from `info.json`. Publish Space Lab first, because this mod lists it as an optional dependency.

| Field | Value |
| --- | --- |
| Summary | Tired of crawling to the Shattered Planet? Research a Warp Drive with deep-space tachyons, then jump your platform into subspace: no asteroids, and many times the speed on the long route out and back. |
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

Warp Drive adds one space platform building with two modes. As a tachyon detector, it speeds up research of **Practical Warp Drive**, more so the deeper the platform flies. As a warp drive, it carries the platform through subspace at 10 times its thruster speed or more, out of reach of asteroids.

![Warp Drive at warp](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/warp-drive/docs/warp-drive-warp.gif)

### Demo video

[![Watch the Warp Drive demo on YouTube](https://raw.githubusercontent.com/megaboich/factorio-beyond-the-edge/main/media-posts/warp-drive/video/thumbnail-small.jpg)](https://www.youtube.com/watch?v=i347-PD4jQw)

[Watch the 5.5-minute demo on YouTube](https://www.youtube.com/watch?v=i347-PD4jQw)

### How it works

- **Two modes:** the drive works either as a tachyon detector or as a warp drive. A switch in its window picks the mode.
- **Tachyon detector:** build the Warp Drive on a platform and it observes subspace tachyons. Their signal grows stronger the further you fly into deep space, and it speeds up research of the enormously expensive **Practical Warp Drive**.
- **Warp travel:** once researched, the same building charges up and breaches subspace with a shockwave. At warp the platform travels 10 times faster or more, climbing warp levels as engine speed and power allow, and asteroids cannot reach it.
- **The trade-off:** no asteroids also means no raw materials. Long flights become an automation puzzle: warp, drop out, collect, repeat.
- **Circuit control:** engage and disengage warp, or run the detector, from circuit conditions, and read warp telemetry signals.
- **Science boost:** after research, the detector boosts science in onboard labs, or remotely in planetary labs.

Thrusters, fuel, platform weight and power generation all still matter. Warp is faster travel, not teleportation. One Warp Drive per platform.

### Full manual

Technology costs, energy formulas, circuit signals and tuning tips are in the manual on GitHub:
https://github.com/megaboich/factorio-beyond-the-edge/tree/main/warp-drive

### Compatibility

- Requires Factorio 2.1 with Space Age.
- Needs no mod other than Space Age.
- Other Beyond the Edge mods: [Space Lab](https://mods.factorio.com/mod/bte-spacelab) and [Stargate](https://mods.factorio.com/mod/bte-stargate).
- Safe to add to an existing late-game save: it changes no existing recipe, technology or building, and does nothing until you research it and place a drive.
- Adds no new labs, science packs or items besides the drive itself.

Bug reports and ideas are welcome on [GitHub Issues](https://github.com/megaboich/factorio-beyond-the-edge/issues) or the Discussion tab.

---

**About AI use:** Yes, AI was heavily involved, both in the code and in building the 3D models. I provided the designs, ideas, and direction, and I reviewed and playtested every change through many iterations. The graphics are 3D models built in code and rendered in Blender, not image generation. I made sure the code, documentation, automated tests, and UPS meet my standards as a software engineer, and I'm really proud of how this mod turned out.
