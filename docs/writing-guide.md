# Writing guide

These rules apply to every text in this repository: manuals, in-game text, Mod Portal pages, posts, technical docs, and plans. Each mod also has a glossary with its own terms and approved descriptions:

- [Space Lab](../spacelab/docs/glossary.md)
- [Warp Drive](../warp-drive/docs/glossary.md)
- [Stargate](../stargate/docs/glossary.md)

If two rules disagree, the glossary takes priority over this guide.

## How to change a text

1. Read this guide and the glossary of the mod.
2. Check the facts in the code or the tests, not in another text.
3. Write the text with the glossary terms.
4. Search the repository for the old wording and for other texts about the same thing. Update all of them in the same change. The usual places are:
   - the mod's `README.md` and the root `README.md`
   - `info.json` and `locale/en/strings.cfg`
   - `media-posts/<mod>/mod-portal/portal.md`
   - `<mod>/docs/`, diagrams, `PLAN.md`, and `VISION.md`
5. Read the result as a player who does not know the mod. Remove everything that player does not need.

**Corrections become rules.** When the user corrects a wording, apply the correction everywhere, not only on the line with the comment. Then add it to the glossary if it concerns one mod, or to this guide if it concerns all of them. Do this in the same change.

**Published texts do not change.** This covers changelog entries of released versions, published posts, and video captions. The Mod Portal page and unreleased changelog entries stay up to date.

## Types of text

| Text | Reader | Voice | Content |
| --- | --- | --- | --- |
| Mod manual (`<mod>/README.md`) | Players | Third person: "players", never "you", except in a **Tip** | How to use the mod, all rules, and the numbers needed for planning |
| Root `README.md` | Players choosing a mod | Third person | What each mod adds, without details or formulas |
| Descriptions in `info.json` and the locale | Players | One or two sentences, may use "your" | What the mod or building does |
| GUI labels, tooltips, and messages | Players in the game | Short statements and commands | What the button does, or why it is disabled |
| Mod Portal page, posts, and videos | Players choosing a mod | May use "you" | What the mod adds and how to start |
| Changelog | Players who update | Past tense or plain statements | What is different for the player |
| Technical docs (`<mod>/docs/`, `docs/`) | Maintainers | Plain engineering prose | Every fact, number, and reason |
| `PLAN.md`, `VISION.md` | Maintainers | Plain prose | Only what is not implemented yet |

Engine workarounds, prototype names, tick counts, and commands belong only in technical docs and plans.

## Words and sentences

Write like the official Factorio Wiki: plain, factual, and short.

- Write one idea per sentence. Split long chains of clauses.
- Use literal verbs that say what really happens. Do not use figurative or poetic verbs.
- Name who or what acts. Avoid noun stacks.
- Use one name for each concept, in every text and diagram. Do not vary words for style.
- Match the names of buttons and fields exactly, in bold.
- Do not use em dashes. Use a full stop, a comma, or parentheses. Existing titles keep theirs.
- Do not use exclamation marks, slang, buzzwords, or marketing language.
- Do not use shorthand such as `1st`, `&`, `w/`, slash lists, or `~` for "about". Axis labels in narrow GUI charts may use `~`.
- Use the serial comma and American spelling (color, center, behavior, traveler, kilometer). Code names and proper names stay as they are.
- Capitalize game names as Factorio does: Mod Portal, Spidertron, Shattered Planet.

Examples from earlier corrections:

| Do not write | Write | Reason |
| --- | --- | --- |
| The kit carries the electronics. | The kit contains the electronics. | Literal verb |
| Each surface can hold only one gate. | Players can build only one gate per surface. | Name who acts |
| The disengage condition holds the drive off. | The disengage condition is true. | State the fact |
| The drive moves the platform through subspace. | The drive lets the platform enter subspace. | Thrusters move the platform |
| The platform flies to the Shattered Planet. | The platform travels to the Shattered Planet. | Platforms do not fly |
| The site collects materials. | Materials are delivered to the site. | Say what happens |
| Charging occurs at the sending gate. | The sending gate charges. | Name who acts |
| Then travel at warp: | Once **Practical Warp Drive** is researched: | State when a step applies |
| Bulk stone recovery alongside metallic ores. | (leave out) | The recipe already shows it |

## What to include and leave out

- **Main feature first.** Start every description and list with the main reason to use the mod. Each glossary says which feature that is. Put secondary features after it.
- **State each rule once**, in the section where players look for it. Link to it from other sections.
- **Leave out what players can see or work out.** This includes basic Factorio mechanics, obvious consequences, how a building looks or sounds, and rare edge cases.
- **Keep special cases in their own section.** For example, heating and freezing matter only on Aquilo, so only the Aquilo section mentions them.
- **Keep the numbers players need for planning.** Give one worked example instead of several tables. Use units players see in the game, such as MW per 1,000 t instead of W/kg.
- **Name the condition.** If a rule depends on research or a map setting, name it in the same sentence.
- **Deliberately vague warnings stay vague.** Some in-game messages let players find out for themselves. The glossary lists them.
- **Do not compare** the mod with films, TV series, or other mods in player texts.

## Structure of a manual

1. **Lead:** one short paragraph on what the mod is and requires, then a list of what it adds.
2. **Demo video:** the image `media-posts/<mod>/video/thumbnail-small.jpg`, which includes the play button, linked to YouTube. Stargate has two videos, in `video/video2/` and `video/video1/`. Its manual and Mod Portal page show both, the newer one first, and the root `README.md` shows only the newer one.
3. **How it works:** numbered steps from the first research to normal use. Leave it out if the mod only adds recipes.
4. **Buildings, technologies, and features**, in the order players need them.
5. **Compatibility and technical details:** dependencies, existing saves, links to technical docs, and asset attribution.

Within a section:

- **Explain use as steps:** what to select, what to press, and what to check when a button is disabled.
- **Put a heading or sentence before each group of steps** that says when they apply.
- **Specification tables** contain only facts that players need and that do not fit in a sentence.
- **Recipe tables** contain time, ingredients, and products. They have no column for comments.
- **Headings** use sentence case.

## Structure of a changelog entry

- **One line per change a player notices**, in one or two short sentences. Group small related changes into one line.
- **Give each new technology and each new map setting its own line**, with its name and what it does. For a map setting, add its default.
- **Summarize large features.** The manual has the rules, numbers, and special cases. For a reworked window or section, say that it was reworked instead of describing each control.
- **Do not state a default as a fixed rule.** If research or a map setting can change it, say so in the same line.
- **Always keep** changes that can affect an existing save: new limits, changed behavior, and circuit conditions to check.
- **Leave out** visual details, changes to features that were not released before, and internal changes.
- Compare with the last released version, not with the last commit.

## Formatting

- **Icons:** In mod manuals, put an icon before every item, fluid, building, and science pack in lists and tables, including the list at the top. In running text, one icon at the first mention in a section is enough. Use `<img src="../docs/icons/<prototype-name>.png" width="24" height="24" alt="">`. Technology icons are in `../docs/icons/technology/` and use a size of `48`. Generate missing icons with `python3 tools/readme-icons.py`.
- **"All 12 science packs"** does not need a list of the packs.
- **Formulas:** GitHub rejects `\operatorname`. Use `\mathrm{...}`.
- **Root `README.md` sections** follow one pattern:
  1. Status line: `✅ Latest version: <version> (<date>).` with a link to the Mod Portal, or `🚧 In development`.
  2. One lead sentence.
  3. A list of what the mod adds.
  4. The media table.
  5. At most one short paragraph on what the mod makes possible.
  6. One line with the link to the manual.

## Terms shared by all mods

| Concept | Use | Avoid | Notes |
| --- | --- | --- | --- |
| Power that other machines do not need | **spare power** | surplus, headroom | |
| The people who play | **players** | the force, the user | Use **force** only in sentences about multiplayer, introduced with "In multiplayer". A heading or link about forces also names multiplayer, so that single players know they can skip it. |
| Where things are built | **planet**, **space platform** | world, planetary surface | Use **surface** only when the difference matters, such as for surfaces added by other mods. |
| How a space platform moves | **travel**, **trip** | fly, flight, sail, cruise | Name the platform as the one that moves, or write "send the platform toward". |
| Speed from thrusters | **thruster speed** | engine speed | |
| Production on platforms | **on space platforms**, **in orbit** | off-world, in zero gravity | |
| The shared energy store | the mod's own term | power bank (in player texts) | [Power bank](power.md) is the technical name. Stargate says "capacitor bank" and Warp Drive says "warp reserve". |
| Moments in time | **the same moment** | the same tick | In player texts. |

## Structure of a glossary

Every implemented mod has `<mod>/docs/glossary.md` with the same sections:

1. **Approved descriptions:** texts to use word for word, each with the list of places that use it. The one-line summary is required.
2. **Preferred terms:** a table with the columns Concept, Use, Avoid, and Notes.
3. **Describing what the mod does:** the main feature, and rules for this mod only.

A glossary does not repeat rules from this guide. When a new mod gets its first player text, write its glossary in the same change.
