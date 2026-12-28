# Stargate 0.2.0 trailer: plan

A trailer of about 90 s for the 0.2.0 release, in four parts. It follows the principles and caption rules of the [media strategy](../media-strategy.md). The recording steps are in the [video README](README.md). Captions below are drafts: the author writes the final ones once the picture is done.

**Story:** the opening burst kills biters. One gate then serves three planets on a schedule, and trains queue for it. Research removes the queue. The last burst destroys a locomotive.

| Part | Content | Length | Status |
| --- | --- | --- | --- |
| 1. Biters | A character leads biters to the gate, and the survivors follow it to Aquilo. | about 20 s | **Filmed**, 29 s, to be trimmed |
| 2. One gate, three planets | One-way gates on a rotating schedule, run by circuits. | about 30 s | Built in a save, not filmed |
| 3. Everything unlocked | The technology tree, then two-way double-track gates side by side. | about 25 s | To build |
| 4. The locomotive | A locomotive stands too close when the gate opens. | about 10 s | To test |

Film with **Deadly opening burst** on in every part, so that the rule is the same from start to end. Updating a save from 0.1 can turn the setting off, so check it before each take.

## Part 1: biters (filmed)

The finished clip is `video-demo-output/stargate/v5-lure/lure-split.mp4` (29.1 s, 2560x1440, with sound). Its two takes, logs, and director are in the same folder. How it was filmed is under [Clip 7](README.md#clip-7-biters-through-the-gate-trailer).

| Time (s) | What is seen |
| --- | --- |
| 0 to 5.7 | The character walks behind the Nauvis gate. Room for captions. |
| 5.7 to 8.6 | It wakes the biters and leads them to the gate. |
| 9.0 to 10.0 | Aquilo slides in while arcs run over the Nauvis gate. |
| 10.1 to 13.4 | Both gates burst. The burst on Nauvis kills about 12 biters. |
| 11.6 to 18.0 | The character enters the gate and comes out on Aquilo. The biters follow. |
| 18.0 to 19.1 | Aquilo slides to the full frame. |
| 19.1 to 29.0 | The biters chase the character, which flies out to sea. |

Left to do:

- [ ] Trim to about 20 s. Proposed cut: 4.0 to 24.0 s, which shortens the walk at the start and the chase at the end.
- [ ] Compare the gate with the release build. The clip was filmed on December 25, and later commits changed the lamps and the burst. Film it again only if the difference is visible.
- [ ] Add captions.

## Part 2: one gate, three planets

**Save:** `Continents - trains demo 5.zip`. A survey of it found:

- **Nauvis Terminal**, one gate that serves **Vulcanus Terminal**, **Fulgora Terminal**, and **Gleba Terminal**. **Aquilo Terminal** is reached from Fulgora.
- Holding stations named **To Vulcanus**, **To Fulgora**, **To Gleba**, and **To Aquilo**.
- Five trains that use the terminals. Two of them, with iron and copper for Vulcanus, have 10 carriages.

| Shot | Length | What is seen | Draft caption |
| --- | --- | --- | --- |
| 2.1 | 3 s | Cut from the biters to the combinators beside the gate. | That gate was on a timer |
| 2.2 | 6 s | The gate window next to the gate. The destination changes, the **Activate if** row turns green, and the status goes from charging to active. | Circuits choose the destination |
| 2.3 | 4 s | The whole terminal at night, with trains in the holding stations and a lamp for each planet. | One gate, three planets |
| 2.4 | 8 s | One round trip at normal speed: the lamp turns green, the gate opens, the train leaves, the gate closes, and a train comes back. | One way at a time |
| 2.5 | 7 s | The full rotation, sped up. Nauvis is on the left and three planet strips are on the right. Each strip lights up in turn. | |
| 2.6 | 2 s | Every holding station is full. | Trains have to wait |

Shot 2.5 is the main shot of the trailer. It needs one take per planet from the same save, joined as in `lure_split.py`.

**Schedule:** with 1 minute in each direction, a full rotation takes more than 6 minutes. Shorten the connections to about 20 s for filming, or speed up shot 2.5.

**Circuit rules** (0.2.0 signals):

- **Release a train** when `D` is the ID of its planet's gate and `A>0`. `D` is 0 while the gate receives, so a return trip never releases a train. Add an upper limit on `A`, so that no train leaves just before the gate closes.
- **Return trips** need no signal from Nauvis. The other gate reads `A` too, and can activate when `A` falls back to 0. Nauvis can receive during its cooldown.
- **Keep the single track clear.** A train that waits at the gate blocks arrivals, so trains wait in the holding stations.
- **Invalid destinations:** if `G` is 0 or a wrong ID, the destination is **None**, and the gate does not open.

Left to do:

- [ ] Run the save for one full rotation and log when each gate opens and closes, and which trains cross.
- [ ] Check spare power. A sending gate needs up to 1.25 GW while it refills, and 1.05 GW after that.
- [ ] Add a lamp or display panel for each planet, if there is none yet.
- [ ] Film as clips 8 (Nauvis) and 8b to 8d (the three planets).

## Part 3: everything unlocked

| Shot | Length | What is seen | Draft caption |
| --- | --- | --- | --- |
| 3.1 | 2 s | The Stargate technologies in the game's technology screen. | Then research more |
| 3.2 | 4 s | **Stargate duplex mode**, then the gate window as **Direction** changes to **Two-way**. | Two-way travel |
| 3.3 | 4 s | **Double track Stargates**, then two trains that cross in opposite directions at the same moment. | Double tracks |
| 3.4 | 4 s | **Multiple gates per surface**, then a second gate beside the first. | More gates per planet |
| 3.5 | 3 s | **Unlimited Stargate operating time**, then an open gate with no time limit. | No time limit |
| 3.6 | 8 s | One still, wide shot of three or four double-track gates with constant traffic. | No more waiting |

- **Technology tree:** show it briefly, then one technology at a time. The whole tree has too much text to read in a trailer.
- **Build:** use a separate copy of the save. The five gates on Nauvis are too far apart for one shot.
- **Traffic:** use short trains and long, clear exit tracks. The entry signal stays red until the arrival track at the other gate is clear.
- **Power:** four two-way pairs need up to 5 GW on each planet while they refill, and 4.2 GW after that. Use editor power in the copy.
- **Zoom:** stay above 0.3, where remote view changes to the map.

Left to do:

- [ ] Decide between three and four gates, once the zoom has been tested.
- [ ] Build the gates and tracks on Nauvis and on the other planets.
- [ ] Film as clip 9.

## Part 4: the locomotive

**An automatic train does not work here.** It stops at the entry signal with its first carriage one tile outside the burst, and a runtime test checks that it survives. A train driven by hand ignores the signal and stops just before the ring. By the code's measurements, its locomotive is then inside the burst, and the first wagon is about 2 tiles outside.

| Shot | Length | What is seen | Draft caption |
| --- | --- | --- | --- |
| 4.1 | 3 s | The character drives a train past the red signal to the closed gate, gets out, and steps aside. | |
| 4.2 | 2 s | Arcs run over the gate. The locomotive stands in front of the ring. | |
| 4.3 | 1 s | The gate opens and the burst destroys the locomotive. | |
| 4.4 | 2 s | The character stands next to the wagons that are left. | Deadly opening burst: a map setting |
| 4.5 | 2 s | The title. | Beyond the Edge: Stargate |

- The character must leave the locomotive, because the burst also kills the driver. It must also stand clear of the burst and more than 2 tiles from the ring.
- The caption in 4.4 names the setting, so that players know they can turn the burst off.
- Use the Nauvis terminal, if possible. The gate then opens on its own schedule.

Left to do:

- [ ] Test that the burst destroys only the locomotive.
- [ ] Film as clip 10.

## Order of work

1. Test part 4, because the ending depends on it.
2. Log one rotation in `trains demo 5`, then film part 2.
3. Build and film part 3, which needs the most work.
4. Film part 4.
5. Trim part 1, join the parts, and write the captions.

## Open questions

- Music, or game sound only as in the demo video?
- Does part 3 use a purpose-built copy, as proposed here, or the real factory, as in the demo video?
