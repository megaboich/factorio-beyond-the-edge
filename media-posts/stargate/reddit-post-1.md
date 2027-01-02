# Reddit post (r/factorio)

Posted on r/factorio (https://www.reddit.com/r/factorio/comments/1yibelv/factorio_stargate_yes_even_trains_and_spidertrons/).

A link post to the YouTube video (<https://www.youtube.com/watch?v=GeVcboYy4k0>) with the Modded flair, and the text below as the first comment from the author. See the plan in [media-strategy.md](media-strategy.md#the-reddit-post).

Paste the comment in Markdown mode, so the table and bullets keep their formatting.

## Title

Factorio Stargate: Yes, Even Trains and Spidertrons

## Leading comment

Hello everyone. This is "Beyond the Edge: Stargate", a Factorio mod that adds teleportation gates between planets. While there are already a number of mods with similar ideas, I believe this one still has its own blend of features and visuals (which I am particularly proud of).

The idea is quite simple: a teleportation portal for all vehicles and players. Belts are out of the picture, because teleporting belts would make trains redundant, and I love trains.

So, to make this idea practical, I came up with these requirements:

- Possibility of two-way train travel at the same time, on two separate tracks
- All vehicles allowed, including tanks and Spidertrons
- Nice animation and visual effects

Then, to offset all those great possibilities with a bit of difficulty:

- Huge energy consumption: each gate has its own energy buffer, which it needs to charge before activation, and it consumes 1 GW while open
- A big building (14×14 tiles), to let trains and Spidertrons through
- Gates are slow to build and cannot be moved afterwards (only destroyed)

**Some extras**

- Biters or pentapods can wander in and be transported as well.
- An unpaired gate sends you to a random place on a random visited planet. After the first such jump, you can research pairing.
- LTN and Cybersyn 2 are supported, with the ability to build multi-hop routes (like Nauvis ↔ Fulgora ↔ Aquilo).
- Building a gate starts with deploying a special construction kit. Then you deliver extra materials to finish the construction.
- Works with or without Space Age.

**Some insights from the process**

Quite a lot of time went into thinking this all over, prototyping, and experimenting. The gates had to accept trains and huge Spidertrons, and also look nice. That was quite an interesting challenge because of the Factorio camera view and its building geometry. I also wanted it to look close to the existing sci-fi lore, mixed with the Factorio signature style.

Another challenge was making the teleportation process look nice and smooth, especially for trains. Their wagons needed to gradually vanish into the veil or emerge from it, instead of suddenly disappearing or popping out as a whole. The vertical ring has to be drawn correctly around Spidertrons and other vehicles, because they can move through and/or behind it. After trying lots of different approaches (quite limited by the Factorio engine), I eventually ended up with two differently z-ordered gradient overlays for the veil. The top arc of the ring is a separate entity, with the same flags as elevated rails. I am still not sure the current result is the best one. But it finally looks good enough.

**How it differs from RiftRail and the Space Exploration space elevator**

You would think that internally it is just a clone of RiftRail or the Space Elevator. And you would be mostly correct. This mod uses the same technique for train cloning, but with a number of differences. Most of them were needed to overcome limitations and edge cases I didn't want to compromise on. For example, in RiftRail a train fully stops before entering the portal, and its portals are one-way, so a return trip needs a second pair. The space elevator lets trains roll through in both directions, but it only links a planet with its own orbit, and it is part of the Space Exploration overhaul. In this mod:

- Trains go through without stopping, in both directions, on single or double track.
- Any two gates can be linked, on any planets.
- LTN and Cybersyn 2 deliveries can go through several gates in a row (Nauvis → Fulgora → Aquilo) when there is no direct link, with nothing to set up. As far as I could find, no other train teleport mod does this.

**The end result**

So, talking about the end result: I am very pleased with it. I think this is an awesome extension for endgame logistics which totally turns the tables. Mostly it makes limitless iron, copper, and stone from Vulcanus available everywhere by train. Another good case is express delivery of science packs from Gleba to your main research labs. And it does not replace your space fleet either. The platforms can still hop around with all the other goods you don't want to set up trains for. And they can still mine the rest of the resources from asteroids.

**Multiplayer**

Theoretically it should work, but I never tested it myself. I am a bit ashamed to admit it: I have never played Factorio in multiplayer. And I am afraid that if I start, it might consume too much time, which I don't have much of.

**Known limitations and future plans**

The video has been up for a couple of days, and the comments there and on the Mod Portal already gave me a good list. Thanks to everyone who wrote. Here is what came up most, and what I think about it:

- **Sound:** the train passing sound is too loud and aggressive, and in a busy rail base it would go off nearly all the time. Several people said this, and I agree. The next release gets a reworked sound and a volume setting.
- **Destination by circuit signals:** the most requested feature. Right now a circuit condition can only switch a gate on and off. Technically, changing the partner is easy. The tricky part is trains already on their way with a fixed schedule: they could end up on a planet where their next stop doesn't exist. LTN trains can at least try to reroute when a gate changes. I'm still thinking about how this should work, so ideas are welcome.
- **Dialing and chevrons, like in the show:** I like it too, but these gates are built by the engineer, and no other machine in the factory uses alien symbols and dialing. My next planned mod, where gates are found on planets as ancient artifacts, is a much better place for it. More in the draft [vision](https://github.com/megaboich/factorio-beyond-the-edge/blob/main/homecoming-journey/VISION.md).
- **One orientation only:** trains always enter a gate heading north and come out of the partner heading south, so they look "reflected". As far as I can tell, the Factorio API can't hide just part of a wagon. The current angle works because the ring itself hides the wagon, with two veil gradients, before it disappears. From the sides, wagons would just pop in and out as whole entities. And a train entering from behind the gate? That doesn't look right either. Maybe trains could come out of the gate heading north, but that needs some experimentation. I don't think trains going in and out at the same time would look good or plausible in this case.
- **Automatic track selection:** the gate automatically picks the correct track on the receiving gate (single track, or right-hand or left-hand double track). Some people want it more hardcore, where a wrong setup derails your trains. That could become an option in the settings.
- **Looks:** the gate could look more like something an engineer welded together from scraps. The visuals can definitely be improved to be more Factorio style, but then they also need to stay Stargate style. A hybrid? Ideas?

**Feedback**

If you are willing to try it, please let me know how it goes. Bug reports are welcome. But I would also be happy to get any honest feedback.

**About AI use:** Yes, AI was heavily involved, both in the code and in building the 3D models. I provided the designs, ideas, and direction, and I reviewed and playtested every change through many iterations. The graphics are 3D models built in code and rendered in Blender, not image generation. I made sure the code, documentation, automated tests, and UPS meet my standards as a software engineer, and I'm really proud of how this mod turned out.

**Links**

- Mod Portal: <https://mods.factorio.com/mod/bte-stargate>
- GitHub: <https://github.com/megaboich/factorio-beyond-the-edge>

My other mods on the Mod Portal:

- [Space Lab](https://mods.factorio.com/mod/bte-spacelab)
- [Warp Drive](https://mods.factorio.com/mod/bte-warp-drive)
