# Reddit post (r/factorio)

A link post to the YouTube video (<https://www.youtube.com/watch?v=GeVcboYy4k0>) with the Modded flair, and the text below as the first comment from the author. See the plan in [media-strategy.md](media-strategy.md#the-reddit-post).

Paste the comment in Markdown mode, so the table and bullets keep their formatting.

## Title

Factorio Stargate: Yes, Even Trains and Spidertrons

## Leading comment

Hello everyone. This is "Beyond the Edge: Stargate", a Factorio mod that adds teleportation gates between planets. While there are already a number of mods with similar ideas, I believe this one still has its own blend of features and visuals.

The idea is quite simple: a teleportation portal for all vehicles and players. Belts are out of the picture, because teleporting belts would make trains redundant, and I love trains.

So to make this idea practical, I came up with requirements:

- Two-way train travel at the same time, on two separate tracks
- All vehicles allowed, including tanks and Spidertrons
- Nice animation and visual effects

Then, to offset all those great possibilities a little:

- Huge energy consumption: each gate has its own 10 GJ buffer, spends 8 GJ to activate, and consumes 1 GW while open
- A big building (14×14 tiles), to let trains and Spidertrons through
- Gates are slow to build and cannot be moved afterwards (only destroyed)

**What the mod adds**

- Characters, cars, tanks, and Spidertrons walk or drive through, with their cargo, fuel, and equipment. Biters or pentapods can wander in and be transported as well.
- An unpaired gate sends you to a random place on a random visited planet. After the first such jump, you can research pairing.
- A gate can become a train station (single or double track). Whole trains go through on their normal schedules. Interrupts and train groups are kept.
- Several gates can be on one route (Nauvis ↔ Fulgora ↔ Aquilo). LTN and Cybersyn 2 are supported.
- Building a gate starts with deploying a special construction kit. Then you deliver extra materials to finish the construction.
- Needs Factorio 2.1. Works with or without Space Age.

**Some insights from the process**

Quite a lot of time went into thinking this all over, prototyping, and experimenting. The gates had to accept trains and huge Spidertrons, and also look nice. That was quite an interesting challenge because of the Factorio camera view and its building geometry. I also wanted it to look close to the existing sci-fi lore, mixed with the Factorio signature style.

Another challenge was z-ordering. The vertical ring has to be drawn correctly around Spidertrons and other vehicles, because they can move through and/or behind it. The hardest part was making train wagons gradually vanish into the veil or emerge from it. After trying lots of different approaches (quite limited by the Factorio engine), I eventually ended up with two differently z-ordered gradient overlays for the veil. The top arc of the ring is a separate entity, with the same flags as elevated rails. I am still not sure the current result is the best one. But it finally looks good enough.

A totally different aspect was teleporting trains as they go. For a few seconds, the train is half on one planet and half on another. It still has to follow its schedule, keep its speed, and take the right junction after the gate. The one rule I could not avoid: leave enough free track after the arrival gate. If the train stops while wagons are still in the gate, those wagons are destroyed.

**How it differs from RiftRail and the Space Exploration space elevator**

You would think that internally it is just a clone of RiftRail or the Space Elevator. And you would be mostly correct. This mod uses the same technique for train cloning, but with a number of differences. Most of them were needed to overcome limitations and edge cases I didn't want to compromise on. For example, in RiftRail a train fully stops before entering the portal, and its portals are one-way. The space elevator (TBD). In this mod:

- Trains go through without stopping, in both directions.
- TBD

It handles all the edge cases I could identify.

**The end result**

So, talking about the end result: I am very pleased with it. I think this is an awesome extension for endgame logistics which totally turns the tables. Mostly it makes limitless iron, copper, and stone from Vulcanus available everywhere by train. Another good case is express delivery of science packs from Gleba to your main research labs. And it does not replace your space fleet either. The platforms can still hop around with all the other goods you don't want to set up trains for. And they can still mine the rest of the resources from asteroids.

**Multiplayer**

Theoretically it should work, but I never tested it myself. I am a bit ashamed to admit it: I have never played Factorio in multiplayer. And I am afraid that if I start, it might consume too much time, which I don't have.

**Feedback**

If you are willing to try it, please let me know how it goes. Bug reports are welcome. But I would also be happy to get any honest feedback.

**AI use disclaimer:** Yes, various models were heavily involved via OpenCode. I provided the designs, specifications, ideas, and directions. I did lots of reviewing and playtesting with lots of iterations. I specifically ensured that the quality of code, documentation, automated tests, and UPS meet my criteria.

**Links**

- Mod Portal: <https://mods.factorio.com/mod/bte-stargate>
- GitHub: <https://github.com/megaboich/factorio-beyond-the-edge>

My other mods on modportal:

- [Space Lab](https://mods.factorio.com/mod/bte-spacelab)
- [Warp Drive](https://mods.factorio.com/mod/bte-warp-drive)
