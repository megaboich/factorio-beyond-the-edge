# Stargate video: captions and effects (stage 2)

Working notes for the stage 2 render of `stage1/journey.mov` (4:39). Times are minutes:seconds in that file; the same timeline in seconds, with how each part was cut, is in [`README.md`](README.md#stage-1-one-seamless-journey).

Part 1 (to 1:27) is set: its exact times and placement are in `overlays.txt`, rendered by `stage2.py`. Fill in the **Caption** column with on-screen text and the **Effect** column with overlays (highlight boxes, arrows), chapter titles, or other effects. Add rows for new moments as needed.

| Time | What is seen | Caption | Effect |
| --- | --- | --- | --- |
| 0:00.0 to 0:31.1 | Opening, faded in from black over 2 s (the sound over 3 s), and out to black over its last 1 s (the sound over 1.5 s). | Title 0:01 to 0:05 "Stargate / A mod for Factorio: Space Age". 0:05.3 "An iron train goes through to Vulcanus". 0:10 "A short stop at its station". 0:15 "Then back through the gate to Nauvis". 0:21.8 "Two tracks: trains pass both ways at once". | Title bottom left; planet tags NAUVIS and VULCANUS in the top corners while the screen is split (0:03.8 to 0:08, 0:20 to 0:29.9). |
| 0:31.1 to 0:32.1 | Black. Nauvis is heard rising under its last 0.5 s (a J-cut). | Chapter title "Building a gate" (0:31.1 to 0:34.9). | Centred over the black and the fade-in. |
| 0:32.1 to 0:42.0 | Clip 2, faded in over 1 s: the kit placed, the site's window, robots delivering. | 0:35.2 "Step 1: Place the construction site". 0:38.8 "Step 2: Robots bring the materials". | Right side, beside the window. |
| 0:42.0 to 0:45.0 | Assembly, squeezed into 3 s. | "Step 3: The gate assembles". | |
| 0:47.9 to 0:52.9 | The gate window: no power. | "Its window shows the status: no power" (0:48 to 0:52.6). | |
| 0:54.6 to 1:07.5 | The big pole placed; charging, and the veil opens. | 0:54.8 "Connect it to the power network". 1:01.4 "Fully charged, the gate opens". | |
| 1:09.7 to 1:16.8 | The gate window; partner list overlay at 1:11.2 to 1:12.8; Gleba gate 2 chosen. | "Choose the destination: a paired gate" (1:10.2 to 1:16.6). | Yellow arrow from the right, pointing at Paired gate, bobbing (1:10.5 to 1:16.4). |
| 1:20.4 | The character walks into Nauvis gate 1. | "Then walk through" (1:18.8 to 1:22.2, ends at the cut). | |
| 1:22.3 | Join. Clip 3: Gleba gate 2. | "Out on Gleba, at the paired gate" (1:23 to 1:26.8). | Planet tag GLEBA, top left. |
| 1:29.4 to 1:40.9 | The car through Gleba gate 2 back to Nauvis; the character gets out. | Lets try travelling inside the car. Arriving safely. Next vehicle Spidertron. | |
| 1:42.6 | Into the Spidertron; the camera zooms out. | Lets try diffeernt destination. | |
| 1:45.5 to 1:49.5 | The train waits at the red signal: caption pause. | Here we have train waiting on signal waiting for target tracks availability. | |
| 1:49.5 to 1:51.4 | Green; the Spidertron and the train go in together. | Simultaneous tarnsfer is possible. | |
| 1:52.6 | Join. Clip 4: Fulgora, at night. | | |
| 1:56.5 to 2:00.8 | The Spidertron walks to the yellow train; the character boards it. | Lets board a train heading into a different gate. As train goes along mention that at night gates look illuminating. | |
| 2:01.8 to 2:17.7 | The train crosses Fulgora to the Fulgora -> Aquilo gate. | | |
| 2:17.7 | Join. Clip 5: the train comes out on Aquilo. | | |
| 2:26.6 to 2:31.4 | The character walks to the LTN combinator: caption pause. | This is Aquilo requester station for stone. It is using LTN mod to automatically build train schedules and dispatches. | |
| 2:31.4 to 2:35.1 | The LTN window, "requester" ticked, the train dispatched, the locomotive window. | Lets activate the requester here | Show animated yellow arrow on the left side of checkbox. |
| 2:36.3 to 2:41.3 | Eased up to 1.5x and back: the Nauvis depot to the Vulcanus gate. | The train departed from LTN Depot on Nauvis. | |
| 2:41.3 to 2:50.2 | As recorded: through to Vulcanus (164.3) and on to the stone stop. | It needs to make a long journey.   | |
| 2:50.2 to 2:53.3 | Loading stone on Vulcanus, squeezed into 3 s. | Loading stones. Then going all the way to Aquilo. | |
| 2:53.3 to 3:14.3 | As recorded: through Nauvis (180.1) and Fulgora (190.3); too little rolling between to speed up. | Using intermetiate transfers because there is no direct gate pair to Aquilo. | |
| 3:14.3 to 3:18.5 | Eased: across Fulgora. | Stargate calculates all the routes and ensured train reaches its destination. | |
| 3:18.5 to 3:28.9 | As recorded: through to Aquilo (201.6) and on to the request stop. | Finally ariving and unloading. | |
| 3:28.9 to 3:31.9 | Unloading on Aquilo, squeezed into 3 s. | | |
| 3:31.9 to 3:37.7 | Eased: across Aquilo. | | |
| 3:37.7 to 3:44.7 | As recorded: through to Fulgora (220.7). | Now train goes back to its LTN depot. | |
| 3:44.7 to 3:48.5 | Eased: across Fulgora. | | |
| 3:48.5 to 3:55.5 | As recorded: through to Nauvis (231.5). | | |
| 3:55.5 to 4:03.0 | Eased: across Nauvis to the depot. | | |
| 4:03.0 to 4:05.9 | At the depot, lamp green. | Full delivery completed. | |
| 4:05.9 | Cut. Clip 6: the character on Aquilo. | No titles until gate activation starts. | |
| 4:11.0 to 4:22.8 | In front of the Aquilo -> Fulgora gate while it charges and opens. | Final titles - scroll on the right 3rd of the screen like in movies all the way to the end of the video. Final titles content: Thanks for watching. This was stargate mod trailer. It is already available in Factorio Mod portal as "Beyond the Edge: Stargate". Created by olek9000/megaboich. Thanks section: *) Factorio developers for great game and modding API.  *) Erendel and its Space Exploration mod for inspiration and ideas.  *) RiftRail mod for crossreferencing implementation details.  *) OpenCode and various AI models for superpowers.
| 4:25.1 to 4:28.5 | Through to Fulgora. | Maybe I forgot something - then add it as well in the best way.| |
| 4:28.5 to 4:38.7 | Ten seconds for closing captions. | | |
