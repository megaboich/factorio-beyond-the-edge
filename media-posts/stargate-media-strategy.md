# Stargate media strategy

How the Stargate video, Reddit post, and other materials are made, and why. Each decision comes from the response to the first Beyond the Edge post or from what was tried while filming the opening. The workflow and tools are in the [video README](video-demo/README.md#stargate-clips-filmed-in-separate-takes-joined-in-sync).

## Where it comes from

The first Reddit post presented Warp Drive and Space Lab together, with two narrated videos. Its comments shaped this strategy.

What worked:

- **The premise.** The top comments (96, 32, and 25 upvotes) were about the empty Shattered Planet and wanting a way home. "Making the Shattered Planet useful" got 22. People reacted to why the mods exist, not to their feature lists.
- **The way home.** Players already want it: Space Exploration ends with a portal home, and Nexus goes back to Sol. Stargate is the first piece of that.
- **The hand-rewritten post.** It was received better ("more legible and personal").

What did not:

- **Videos that read like a README.** The most useful critic (saevon) called the Space Lab video "a list of random parts of the mod, seemingly out of order". Features were named and then dropped, and too much was on screen at once.
- **The AI voiceover.** It was disliked.
- **AI-sounding text.** It was recognised at once and read as low effort. The disclosure itself was not the problem.
- **Defending AI use in the comments.** Those replies were downvoted and turned the thread into a debate about AI instead of the mods.

The same critic asked two questions the next materials should answer: what excites the author about the mod, and what created interesting automation challenges.

## Principles

1. **Show, then name.** The picture carries the video. A caption names only what is on screen at that moment.
2. **One idea per fragment.** Each fragment shows one thing, from start to finish.
3. **Give the viewer time.** A viewer must see where they are and what happens. Animations play out in full, and the camera rests before and after each event.
4. **The best part first.** Trains travelling between planets open the video.
5. **Own words.** The author writes the captions and the post. AI helps with grammar and with production: filming, timing, and editing.
6. **Disclose once, do not debate.**

## Video decisions

### No voice, captions only

The video has game sound and burned-in captions, and no narration. Reddit plays videos muted by default, so the video must work silently anyway, and an AI voice is what viewers disliked. Captions are written by hand once the picture is final.

Caption rules, so that every caption can be read comfortably:

- One line of about 40 characters, occasionally two.
- At most about 12 characters a second: a 40-character line stays at least 3.5 s, and none stays under 2 s.
- Short phrases rather than sentences.
- Captions only where something needs naming. Many fragments need none.
- One caption at a time, never across a cut.

### Fragments filmed by a director, not by hand

Each fragment is filmed by a script (the director mod) in its own take from a real save, and retaken until it is right. Hand-recorded videos had jumping cameras and wrong timing. With a director, camera moves are smooth, every take is the same, and a failed take costs one fragment, not the whole video.

The save is the author's real factory with real train lines, not a test map. A real factory shows that the mod works in an actual game.

### The game is deterministic, so takes stay in sync

Every take from the same save plays out the same, tick for tick. A fragment on Nauvis and a fragment on Vulcanus filmed in two takes therefore show the same moment. This makes the split screen possible.

Fragments are timed by logged game events (a train sent, its last carriage gone in), not by seconds of recording. The game loads at a different speed each time, but the events always fall on the same tick.

### Split screen for a passage through the gate

The first plan was a cut on the veil: end on Nauvis as the train goes in, start on Vulcanus as it comes out. A split screen showed it better. Nauvis on the left and Vulcanus on the right, at the same moment, show that one train is in two places at once.

- The second planet slides in from the side as the train nears the gate, and the first collapses once the whole train is through. Each move takes 1 s with eased motion.
- Each panel stays centred on its gate, rather than squeezed.
- A thin dark line marks the divider and moves with it.

The version with one split screen is kept as an alternative, in case the second split screen turns out too busy.

### Pace over brevity

The first plan aimed at 60 to 90 seconds. That was too short to show a full trip and let viewers follow it. The video now shows whole events:

- 3 quiet seconds on a gate before a train arrives and after it has gone, so the veil's animations settle and a caption has room.
- The camera stays on the gate until the whole train is out, then glides after it over about 2 s.
- The approach to the gate is kept short (about 3 s). Driving along a line is not the interesting part.

### What the director changes in the world

The director changes the world only where the real factory would get in the way of the picture:

- It removes vehicles standing on the tracks (a tank outside the Vulcanus gate was run over in every take).
- It sets daylight on both planets.
- It fills the iron train's fluid wagons one second after it stops, instead of waiting more than 20 s for them to fill.
- It sends trains at chosen ticks, so that the copper train comes out of the gate while the iron train goes back in. That shows the gate working in both directions.

It does not change how the mod behaves. Automatic trains brake for a gate's hidden stop and enter at about 90 km/h; the video shows that as it is.

### A clean picture

No GUI, mod buttons, chat messages, FPS counter, or item icons over the wagons. The first frame is action, with no logo or intro. The mod name appears at the end.

## The video

Status: published on YouTube (<https://www.youtube.com/watch?v=GeVcboYy4k0>), 4:39 at 1440p with captions, overlays, and closing titles burned in, and the `.srt` uploaded. Reddit gets a link to the YouTube video, with a first comment from the author, rather than a separate upload. The script, cut list, time map, and render steps are in [`video-demo/README.md`](video-demo/README.md); the final captions are in [`video-demo/stargate/captions.md`](video-demo/stargate/captions.md).

| Part | Content | Status |
| --- | --- | --- |
| 1. A trip both ways (31 s) | The iron train goes from Nauvis to Vulcanus in a split screen, loads, and goes back in while the copper train comes out. | Done (`opening.mp4`) |
| 2. How a gate is made (73 s) | The kit placed, robots filling the site, the gate assembling, unpowered, then powered by a big pole and charging. Pairing it with Gleba and walking through. | Done (`v1-build/build.mp4`) |
| 2b. A journey (38 s) | From Gleba back to Nauvis by car, then by Spidertron to Fulgora beside a train that waits at the gate's red signal until the far side clears. | Done (`v3-journey/journey.mp4`) |
| 2c. By train to Aquilo (31 s) | The Spidertron through to Fulgora, the character boarding a waiting train, and the train through to Aquilo, across Fulgora at night. End of the chapter. | Done (`v2-ride/ride.mp4`) |
| 2d. An LTN delivery (3:25 uncut) | On Aquilo the character ticks "requester" on an LTN combinator. The dispatched train is followed through four gates, loading on Vulcanus and unloading on Aquilo, back to its depot. | Done (`v1-ltn/ltn.mp4`); sped up in the stage 1 edit |
| 3. A real rail network | Covered by parts 2b to 2d: a train waiting at a gate's red signal, many trains through gates, and an LTN delivery through four gates. No separate clip. | Dropped |
| 4. The one rule | Too little track on the far side: the wagons still in the gate are destroyed (`train-collisions.mp4`). | Clip exists |
| 5. The end (33 s) | The character crosses Aquilo to the charging gate, waits facing the camera while it opens, and walks through to Fulgora. Ten seconds for closing captions. | Done (`v1-end/end.mp4`); closing titles scroll on the right third |

Left out, because it belongs in the README: recipes, power bank figures, technology costs, unpaired random jumps, and wildlife and enemy transfer.

## The Reddit post

A text post with the Modded flair, video first:

1. The video.
2. Two or three personal sentences on why the mod exists, linking back to the "way home" comments.
3. At most five bullets: gates between planets, walking and driving through, whole trains on normal schedules, several gates in one route, and LTN and Cybersyn 2.
4. One paragraph on what was hard to make, such as a train half on one planet and half on another that still follows its schedule and takes the right junction.
5. One or two questions for feedback, such as the gate's cost.
6. One line disclosing AI use.
7. Links: Mod Portal, GitHub, and YouTube.

The post is written by hand, with a grammar check only.

In the comments: answer questions about the mod, with a clip where possible. Do not reply to "slop" comments or defend AI use. Thank detailed critics and say what will change.

## Other materials

- **README video:** a short clip uploaded to GitHub plays inside the README (the collision clip in the signalling rules). GitHub plays only uploaded attachments, not videos committed to the repository.
- **Teaser:** the opening alone (31 s) works as a short clip for the Mod Portal gallery or a GIF.
- **YouTube:** the full video at 1440p with the caption file uploaded. Reddit links to it, with a first comment from the author.

## Checklist before posting

- [ ] Each fragment shows one idea; the first frame is action.
- [ ] Every caption passes the reading rules and matches what is on screen.
- [ ] Watched muted: understandable with captions alone.
- [ ] Shown to one person who does not know the mod.
- [ ] Captions and post written by hand, grammar check only.
- [ ] Mod Portal page and README up to date with the version shown.
