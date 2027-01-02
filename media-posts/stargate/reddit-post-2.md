# Second Reddit post (r/factorio), for 0.2.0

Posted on r/factorio (https://www.reddit.com/r/factorio/comments/1yzmyb9/factorio_stargate_kawoosh_biters_circuits_and/). Continues the [first post](reddit-post-1.md).

A link post to the YouTube video (<https://www.youtube.com/watch?v=Tc-ihxS6nJE>) with the Modded flair, and the text below as the first comment from the author.

Paste the comment in Markdown mode, so the lists keep their formatting.

## Title

Factorio Stargate: Kawoosh, Biters, Circuits, and Trains, of Course

## Leading comment

Hello everyone. This is a big update to my mod "Beyond the Edge: Stargate", which lets you build teleportation gates between planets. The main concept is in my earlier post: [Factorio Stargate: Yes, Even Trains and Spidertrons](https://www.reddit.com/r/factorio/comments/1yibelv/factorio_stargate_yes_even_trains_and_spidertrons/). Thanks, everyone, for the insightful comments. Many of them shaped this update.

**New in 0.2.0**

- Circuits select the destination, open and close the gate, and read its current state
- Deadly kawoosh (can be turned off in mod settings)
- Updated graphics of the gate, new animation effects and sounds
- Research tree: gradually unlock gate functionality with 11 technologies
- Power failure closes both gates at once and destroys everything in transit
- Advanced option: every trip costs energy (by [351n](https://github.com/351n), thanks for the contribution!)
- New gate dialog UI and map settings

**Some implementation details**

**Graphics:** The new graphics were made by improving the old 3D models: I added more details and improved the textures. I also measured the color profiles of vanilla entities like the nuclear reactor and rocket silo and made sure that the resulting colors match. After rendering, there is now an extra sharpening pass, which also deepens the shadows.

**Kawoosh:** This is the animated gate opening with an expanding and collapsing burst. I cut 4 short clips of the gate opening from the original movie and the SG-1 series as a reference, and tried to match them closely while still maintaining the game style. Early versions looked like jelly, an iceberg, and a bunch of grapes. What finally worked is a stretching surface covered in 840 patches of spray.

**Sounds:** I also tried to make them close to the TV series. The kawoosh was relatively easy to match with filtered noise, shaped by a Python script. But the crossings in the series are less consistent: sometimes you hear a loud bubble or whoosh, sometimes they are nearly silent. So I went with a mix of a medium whoosh and a bubbling sound (real underwater recordings I found on Freesound, slowed down and muffled, full credits on GitHub).

**Some ideas for the future, many from your comments**

- Ancient gates that you find and repair, with a rotating ring, a whirring sound, and proper dialing
- Limit active connections per planet, instead of the number of gates
- LTN routes through gates on the same planet

What would you like to see first? Bug reports and honest feedback are welcome.

**About AI use:** Yes, AI was heavily involved: coding, 3D modeling and graphics processing (no image generation), sound engineering, tools, automated testing, video recording, etc. I provided the designs, ideas, and direction, and I reviewed and playtested every change through many iterations. I made sure the code, documentation, automated tests, and performance (UPS) meet my standards as a software engineer, and I'm really proud of how this mod turned out.

**Links:** [Mod Portal](https://mods.factorio.com/mod/bte-stargate) · [GitHub](https://github.com/megaboich/factorio-beyond-the-edge) · my other mods: [Space Lab](https://mods.factorio.com/mod/bte-spacelab), [Warp Drive](https://mods.factorio.com/mod/bte-warp-drive)
