# Fulgoran script specification

**Status:** Design specification for the planned Homecoming Journey campaign. Nothing is implemented yet. All gameplay hooks are candidates until the Codex is prototyped.

This document specifies a complete writing system. It fixes the glyph set, the rules for building words, the grammar of statements, the base-8 numerals, and the way the Fulgoran Codex teaches the script. The 2,000 most frequent words are listed in [fulgoran-dictionary.md](fulgoran-dictionary.md).

## 1. Premise

The Fulgorans never developed speech. Fulgora's lightning storms never stop, and the thunder that rolls across the islands is felt through the ground far more than it is heard. Hearing gave them little, so their ancestors communicated with marks and with light. Writing is therefore not a record of a spoken language. It is the language.

Three facts follow from this:

- **No sound values.** A glyph has a meaning but no pronunciation. There are no letters, no spelling, and no silent glyphs. A Fulgoran name is a description, never a sound.
- **Showing is speaking.** The everyday verb for communicating is `𐋂ⵙ` (*signal + focus*), "to set a signal before someone". Reading, `ⵎ𐋂`, is "to receive a signal". There is no word for hearing. Thunder is `ⵔⴽ`, the world striking, a tremor.
- **Displays and inscriptions.** Living Fulgorans showed glyphs on light panels. Lasting texts were struck into metal (`𐋂ⴽ`, *signal + strike*, "to write"). Ruins, gate rings, and databanks keep the struck form.

## 2. The 32 glyphs

The script uses 32 glyphs. Glyphs 01 to 18 are **primitives**: forces, states, and objects. Glyphs 19 to 26 are **modifiers**: relations and degrees. Glyphs 27 to 32 are **markers**: time, law, change, the unknown, lineage, and signal. Each glyph has a number, which is its identity, and a keyword, which is its literal reading.

The code points are taken from the Unicode **Tifinagh** block (`U+2D30` to `U+2D7F`) and the **Carian** block (`U+102A0` to `U+102DF`). Documentation renders them with Noto Sans Tifinagh and Noto Sans Carian.

```text
ⴰ ⴱ ⴲ ⴳ ⴵ ⴹ ⴼ ⴽ ⵀ ⵡ ⵘ ⵉ ⵤ ⵍ ⵎ ⵏ ⴾ ⵔ ⵛ ⵙ ⵜ ⵓ ⵢ ⵐ ⵠ 𐊺 ⵂ ⵊ 𐊾 𐋈 𐊬 𐋂
```

### Group I: primitives

| No. | Glyph | Code point | Visual form | Meaning | Keyword | Digit |
| :-: | :-: | --- | --- | --- | --- | :-: |
| 01 | ⴰ | `U+2D30` | Small ring | Void, open, space | void | 0 |
| 02 | ⴱ | `U+2D31` | Ring cut by a horizontal bar | Split, divide, sever | split | 6 |
| 03 | ⴲ | `U+2D32` | Ring quartered by a cross | Seed, core, origin | core | 4 |
| 04 | ⴳ | `U+2D33` | Cross under a capping bar | Anchor, catch, hold | hold | |
| 05 | ⴵ | `U+2D35` | Closed hourglass | Shelter, enclose, vessel | vessel | |
| 06 | ⴹ | `U+2D39` | Three-toothed comb | Branch, diverge, radiate | radiate | |
| 07 | ⴼ | `U+2D3C` | Stave with two hooked crossbars | Bind, tether, orbit | bind | |
| 08 | ⴽ | `U+2D3D` | Stave with a struck flag | Strike, impact, force | strike | |
| 09 | ⵀ | `U+2D40` | Ring walled by a vertical bar | Barrier, wall, boundary | barrier | |
| 10 | ⵡ | `U+2D61` | Square cup | Gather, collect, basin | gather | |
| 11 | ⵘ | `U+2D58` | Five dots | Swarm, matter, plurality | swarm | 5 |
| 12 | ⵉ | `U+2D49` | Zigzag wave | Flow, current, drift | flow | |
| 13 | ⵤ | `U+2D64` | Stem with an offshoot | Grow, extend, reach | grow | |
| 14 | ⵍ | `U+2D4D` | Two stems joined by a diagonal | Path, conduit, alignment | path | |
| 15 | ⵎ | `U+2D4E` | Open square bracket | Receive, see, horizon | receive | 7 |
| 16 | ⵏ | `U+2D4F` | Single bar | Self, entity, axis | self | 1 |
| 17 | ⴾ | `U+2D3E` | Three dots in a triangle | Triad, structure, node | node | 3 |
| 18 | ⵔ | `U+2D54` | Large ring | Whole, cycle, world | world | |

### Group II: modifiers

| No. | Glyph | Code point | Visual form | Meaning | Keyword | Digit |
| :-: | :-: | --- | --- | --- | --- | :-: |
| 19 | ⵛ | `U+2D5B` | Bracket holding two small rings | Internal, within, latent | within | |
| 20 | ⵙ | `U+2D59` | Ring with a centre dot | Focus, target, point | focus | |
| 21 | ⵜ | `U+2D5C` | Crosshair | Intersect, exchange, meet | meet | |
| 22 | ⵓ | `U+2D53` | Two stacked rings | Pair, mirror, symmetry | pair | 2 |
| 23 | ⵢ | `U+2D62` | Flagged chevron, a bolt | Amplify, surge, project | surge | |
| 24 | ⵐ | `U+2D50` | Two bars struck through | Invert, reverse, negate | invert | |
| 25 | ⵠ | `U+2D60` | Delta | Ascend, elevate, peak | ascend | |
| 26 | 𐊺 | `U+102BA` | Small square | Limit, frame, threshold | limit | |

### Group III: markers

| No. | Glyph | Code point | Visual form | Meaning | Keyword |
| :-: | :-: | --- | --- | --- | --- |
| 27 | ⵂ | `U+2D42` | Column of four dots | Sequence, archive, strata, count | sequence |
| 28 | ⵊ | `U+2D4A` | Barred pillar | Law, constant, lock | law |
| 29 | 𐊾 | `U+102BE` | Double chevron | Shift, phase, transition | shift |
| 30 | 𐋈 | `U+102C8` | Broken stave | Anomaly, paradox, unknown | anomaly |
| 31 | 𐊬 | `U+102AC` | Rounded hook | Lineage, origin link, trace | lineage |
| 32 | 𐋂 | `U+102C2` | Two arcs back to back | Resonance, pulse, signal | signal |

### Choosing the glyphs

Each glyph uses the code point that best shows its visual form, under three tests: no two glyphs may look alike, none may read as a Latin letter, and none may be a strong real-world symbol. A replacement glyph must pass the same tests.

Two glyphs differ only in size, on purpose: the small ring ⴰ (void) and the large ring ⵔ (world). Renderers must never scale one glyph of a cluster, or the pair becomes ambiguous.

## 3. Words

A **word** is a cluster of 1 to 6 glyphs written with no gap. Words are separated by a gap (a space in Unicode text).

### Cluster rules

1. **Length:** 1 to 6 glyphs. Seven or more is never a word.
2. **Head first:** the first glyph is the **head** and names the kind of thing. The glyphs after it narrow it down. `ⴵⵏ` (*vessel + self*) is a home, a vessel for a self. `ⵏⴵ` (*self + vessel*) is a body, a self that is a vessel.
3. **No doubled glyphs:** the same glyph never stands twice in a row inside a word. Repetition is reserved for whole words (section 4). Numbers are the only exception.
4. **One form, one entry:** every cluster has one dictionary entry. An entry may hold several related senses, as `ⵉⵀ` "filter, dam, sluice" does.
5. **Number shape is reserved:** a cluster made of `ⵂ` followed only by digit glyphs is always a number (section 5). Ordinary words that begin with `ⵂ` must contain at least one glyph that is not a digit, as `ⵂⵉ` (time) does.
6. **Idioms carry a marker:** every 5 or 6 glyph word contains at least one Group III marker. The marker tells a reader to stop parsing glyph by glyph.

### Tiers

| Length | Tier | Behaviour | How the player learns it |
| :-: | --- | --- | --- |
| 1 | **Primitive** | One glyph. A primitive is a content word (`ⵉ`, flow, go). A modifier or marker alone is a particle (`ⵐ`, not). | From the glyph table in the Codex. |
| 2 | **Fusion** | A head and one glyph: two primitives (`ⵉⵀ`, *flow + barrier*: filter, dam), or a primitive and a modifier (`ⵉⵐ`, *flow + invert*: stop, freeze). | Deducible once both glyphs are known. |
| 3 to 4 | **Compound** | A fusion narrowed by one or two more glyphs (`ⵉⵀⵐ`, *filter + invert*: breach, flood). | Deducible with effort. Pattern recognition pays. |
| 5 to 6 | **Idiom** | Fixed cultural meaning that cannot be read from the parts (`𐋈ⴱⵓⵘ𐋂`, exile). | Only from lore: a translated inscription, a databank note, or context. |

The ceiling exists because a cluster longer than four glyphs is too dense to parse at a glance. Fulgoran writers kept literal words short and let five and six glyph clusters become fixed expressions, the way a proverb becomes one word.

### Head glyphs

The head decides the field a word belongs to. These are the most productive heads:

| Head | Field | Examples |
| --- | --- | --- |
| `ⵏ` self | People, roles, pronouns | `ⵏⴳ` guardian, `ⵏⴽ` warrior, `ⵏⵓ` you |
| `ⴵ` vessel | Buildings, rooms, containers, ships | `ⴵⵘ` city, `ⴵⴾ` factory, `ⴵⵔ` ship |
| `ⵔ` world | Worlds, wholes, cycles, rings, gates | `ⵔⵢ` Fulgora, `ⵔⴰ` gate, `ⵔⵓ` good |
| `ⵉ` flow | Motion, fluids, travel | `ⵉⵛ` enter, `ⵉⵡ` water, `ⵉⵍ` travel |
| `ⵘ` swarm | Materials and substances | `ⵘⴽ` metal, `ⵘⵍ` copper, `ⵘⴹ` glass |
| `ⴾ` node | Machines and constructs | `ⴾⵉ` machine, `ⴾⵏ` Mechanoid, `ⴾⵎ` computer |
| `ⵎ` receive | Perception and knowledge | `ⵎⵂ` know, `ⵎⵛ` think, `ⵎⴲ` eye |
| `ⴲ` core | Centres, stars, reactors | `ⴲⴹ` star, `ⴲⵢ` reactor, `ⴲⴼ` fusion |
| `ⴹ` radiate | Light, heat, emotion shown as light | `ⴹⵛ` heat, `ⴹⴱ` colour, `ⴹⵏ` joy |
| `𐋂` signal | Writing and communication | `𐋂ⴾ` word, `𐋂ⵔ` language, `𐋂ⵍ` message |
| `ⵂ` sequence | Numbers, time, records | `ⵂⵉ` time, `ⵂⵢ` era, `ⵂⴲ` four |
| `𐋈` anomaly | Questions and the unknown | `𐋈ⵏ` who, `𐋈ⵙ` where, `𐋈ⵊ` if |

### Regular derivation

A trailing modifier or marker changes a word in a predictable way. These rules are productive: any Fulgoran reader can form and understand them, which is how the dictionary's ranks 501 to 2,000 were built.

| Added glyph | Effect | Example |
| --- | --- | --- |
| `ⵐ` invert | Opposite or absence | `ⵉⵙ` send, `ⵉⵙⵐ` recall |
| `ⵢ` surge | Great, strong, very | `ⵔⴰ` gate, `ⵔⴰⵢ` great gate |
| `𐊺` limit | Small, slight, controlled | `ⵔⴰ` gate, `ⵔⴰ𐊺` small gate |
| `ⵛ` within | Stored, latent, able | `ⵘ` matter, `ⵘⵛ` substance |
| `ⵙ` focus | Point or aim of it | `ⵍ` path, `ⵍⵙ` path point |
| `ⵓ` pair | Twin, mutual, together | `ⵔⴰ` gate, `ⵔⴰⵓ` gate pair |
| `ⵠ` ascend | Upper, more | `ⵔⴰ` gate, `ⵔⴰⵠ` orbital gate |
| `𐊾` shift | Becoming, beginning, changing | `ⴹ` shine, `ⴹ𐊾` dawn |
| `ⵂ` sequence | Record of it | `ⵔⴰ` gate, `ⵔⴰⵂ` gate log |
| `ⵊ` law | Standard, fixed, must | `ⵔ` world, `ⵔⵊ` natural law |
| `𐋈` anomaly | False, failed | `ⵔ` world, `ⵔ𐋈` illusion |
| `𐊬` lineage | Origin of it, or cause to do it | `ⵉ` flow, `ⵉ𐊬` pump |
| `𐋂` signal | Signal of it, order to do it | `ⴳ` hold, `ⴳ𐋂` order to halt |
| `ⵘ` swarm | Mass of it | `ⵀ` wall, `ⵀⵘ` mass of walls |

A leading head glyph does the same from the front: `ⵏ` + verb is the one who does it (`ⵏⵎ𐋂`, reader), `ⴵ` + word is a place or housing for it (`ⴵⵎ𐋂`, library), `ⴾ` + word is a machine for it (`ⴾⵡ`, collector), and `ⵍ` + word is a way or route.

Two limits keep derivation honest. A derived word is never longer than four glyphs, because five and six belong to idioms. A word never takes both `ⵢ` and `𐊺`, which would contradict each other.

## 4. Grammar

### Word classes

Fulgoran words never change form. The same cluster is a noun, a verb, or a quality depending on its place in the statement. `ⵉ` is "a current" as a subject and "flows" as the act.

### Statements

A statement is a row of words ending with the separator mark **`⵰`** (`U+2D70`). The mark is punctuation, not one of the 32 glyphs, and has no meaning of its own. On a light display it is the moment the panel goes dark.

Words follow **scene order**, the order in which an observer would see an event:

> **Agent** · *particles* · **Act** · **Patient** · *circumstances*

Particles that qualify the act stand directly before it, in this order: time, then mood, then negation. Particles that relate a word to the scene (to, in, along, with) stand directly before that word. Inside a cluster the head comes first. Across clusters the qualifier comes first. A reader keeps the two apart by the gap.

| Slot | Particle | Meaning |
| --- | --- | --- |
| Time | `ⵂ` | Past: it happened. |
| Time | `𐊾` | Future: it will happen. |
| Time | none | Present or timeless. |
| Mood | `ⵊ` | Must, always. |
| Mood | `ⵊ𐊺` | Should. |
| Mood | `𐋈` | Maybe. |
| Negation | `ⵐ` | Not. |
| Degree | `ⵢ`, `𐊺` | Very, only. |

There is **no verb "to be"**. Two words side by side state that one is the other: `ⵔⵢ ⵔ𐊬` is "Fulgora [is] the homeworld". A quality after a noun describes it: `ⵔⴰ ⴰ` is "the gate [is] open".

### Relations

A relation particle stands directly before the word it relates to the scene: `ⵉⴰ ⵙ ⵔⴰⵠ` is "depart to the orbital gate". Most are built on three modifiers: `ⵙ` (focus) for aim, `ⵛ` (within) for inside, and `ⵜ` (meet) for contact.

| Particle | Meaning | Literal |
| --- | --- | --- |
| `ⵙ` | to, at, toward | focus |
| `𐊬` | of, from, belonging to | lineage |
| `ⵛ` | in, inside, within | within |
| `ⵛⵐ` | out, outside | within + invert |
| `ⵛⵍ` | through | within + path |
| `ⵛⵂ` | during, while | within + sequence |
| `ⵜ` | with | meet |
| `ⵜⵐ` | without | meet + invert |
| `ⵜⵍ` | across | meet + path |
| `ⵜⵓ` | between | meet + pair |
| `ⵜⴽ` | against | meet + strike |
| `ⵍⵛ` | along | path + within |
| `ⵔⵍ` | around | world + path |
| `ⵠ` | up, above, over | ascend |
| `𐊺` | until | limit |
| `ⵙⴼ` | for, on behalf of | focus + bind |
| `ⵓⵎ` | like, as | pair + receive |

Words of place and time act as relations in the same position, since position decides a word's role: `ⵠⵐ` (below), `ⵍ𐊺` (near), `ⵂⵐ` (before), and `ⵂⵠ` (after). Some particles are also acts. Between agent and patient, `ⵜ` is "meets", as in the jump ship sample of section 8. Before an act, `𐊺` is the degree particle "only". Before a word of the scene, it is "until".

### Questions

A yes-or-no question opens with `𐋈`: `𐋈 ⵔⴰ ⴰ ⵰` is "Is the gate open?" A question word stays where its answer would go: `ⵏⵓ ⵉ ⵙ 𐋈ⵙ ⵰` is "You go to where?"

### Pronouns and pointing

| Word | Meaning | Literal |
| --- | --- | --- |
| `ⵏ` | I, me | self |
| `ⵏⵓ` | you | mirrored self |
| `ⵏⵐ` | it, he, she, that one | not-self |
| `ⵏⵘ` | we | many selves |
| `ⵏⵓⵘ` | you (many) | many mirrored selves |
| `ⵏⵐⵘ` | they | many not-selves |
| `ⵏⵜ` | the Other, a stranger | the self one meets |
| `ⵙⵏ` | this | the pointed self |
| `ⵙⴰ` | that, there | the pointed distance |
| `ⵙⵛ` | here | the pointed inside |

`ⵏⵜ` is how Fulgoran machines refer to the engineer. It is respectful in old texts and hostile in Mechanoid ones.

### Number, possession, and linking

- **Plural:** `ⵘ` before a noun marks many (`ⵘ ⵔⴰ`, gates). A number before a noun counts it (`ⵂⵏⴰ ⵔⴰ`, eight gates). Unmarked nouns may be one or many.
- **Every:** writing a word twice means every one of them, `ⵔⴰ ⵔⴰ`, "every gate". This is the only place a word repeats.
- **Possession and origin:** `𐊬` links a thing to its owner or source, with the thing first: `ⵙⵍ 𐊬 ⵏⵔⵢ`, "the destination of the Fulgorans".
- **Linking clauses:** `ⵓ` (and), `ⵓ𐋈` (or), `ⵐⵓ` (but), `𐋈ⵊ` (if), `ⵂⵠ` (then, after), and `𐊬ⴽ` (because) stand between clauses.
- **Address:** `𐋂` at the start of a statement calls for attention, like a seal at the top of a letter. Monuments always open with it.

## 5. Numerals

The Fulgorans counted in **base 8**. Eight is `ⵔ`, the whole ring: one full cycle of digits. Eight of the glyphs double as digits, chosen so that most can be counted by eye:

| Value | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| Digit | ⴰ | ⵏ | ⵓ | ⴾ | ⴲ | ⵘ | ⴱ | ⵎ |
| Why | empty ring | one bar | two rings | three dots | four quarters | five dots | ring cut in two halves of three | the ring with one side open, one short of whole |

A **number** is the sequence marker `ⵂ` followed by one to five digits, most significant first. Adjacent repeats are allowed inside a number.

| Number | Base 8 | Written |
| --: | --: | --- |
| 1 | 1 | ⵂⵏ |
| 7 | 7 | ⵂⵎ |
| 8 | 10 | ⵂⵏⴰ |
| 9 | 11 | ⵂⵏⵏ |
| 64 | 100 | ⵂⵏⴰⴰ |
| 1,000 | 1750 | ⵂⵏⵎⵘⴰ |
| 4,096 | 10000 | ⵂⵏⴰⴰⴰⴰ |
| 32,767 | 77777 | ⵂⵎⵎⵎⵎⵎ |

- **Large numbers:** the six-glyph ceiling holds five digits, so 32,767 is the largest single number. A number followed by a power of eight multiplies it: `ⵂⴾ ⵂⵏⴰⴰⴰⴰ` is 3 times 4,096, or 12,288. Two number words in a row that are not a power of eight are a list.
- **Ordinals:** a number followed by the particle `ⵙ` is an ordinal: `ⵂⵓ ⵙ`, "the second". "First" and "last" have their own words, `ⴲⵏ` and `𐊺ⵏ`.
- **Unknown digits:** `𐋈` in place of a digit marks a digit that is not known. `ⵂ𐋈` alone means "how many". The Fulgoran Codex dialer uses this form for blanks the player must fill.

## 6. Names

Without sounds, every name is a description, and most names are compounds of the world head `ⵔ`:

| Name | Fulgoran | Literal |
| --- | --- | --- |
| Fulgora | ⵔⵢ | the surging world |
| Nauvis | ⵔⵤ | the growing world |
| Vulcanus | ⵔⵉⴲ | the world of molten flow |
| Gleba | ⵔⵤⵘ | the teeming world |
| Aquilo | ⵔⵉⵐ | the frozen world |
| The Shattered Planet | ⵔⴱⵘ | the world split into swarm |
| The sun | ⴲⴹⵠ | the high star |
| A Stargate | ⵔⴰ | the open ring |
| The orbital gate | ⵔⴰⵠ | the upper gate |

A person's name is a short description followed by their lineage, `ⵏⵍ 𐊬 ⵔⵢ` ("pathfinder of Fulgora"). The ruins name roles far more often than individuals.

## 7. Registers

The same words serve three registers. Factions differ in how often they use literal words against idioms.

| Register | Where it appears | Character |
| --- | --- | --- |
| **Builder** | Databanks, machine plates, gate control panels | Tiers 1 to 3, many numbers, almost no idioms. Precise and dry. |
| **Monument** | Gate rings, steles, the orbital gate | Opens with `𐋂`. Rich in idioms and in the past particle `ⵂ`. Gate rings are read clockwise from the top. |
| **Machine** | Mechanoid warnings and logs | Tiers 1 and 2, commands, numbers. No idioms and no `ⵏ` (I): a Mechanoid names itself by its function. |

## 8. Examples

Each example shows the text, a word-by-word gloss, and a translation.

**A jump ship record.**

```text
ⴵⵔ𐊾 ⵜ ⴲⴹⵢ𐊺 ⵍⵛ ⵍⴼ ⵰ ⵉⵀⵐ ⵰ 𐋈ⴱⵓⵘ𐋂 ⵰
```

`[jump ship] [meets] [containment frame] [along] [trajectory]. [breach]. [exile].` "The jump ship meets the containment frame along the trajectory. Breach. Exile."

**The Exodus inscription on the Nauvis→Fulgora ring.**

```text
𐋂 ⵏⵔⵢ ⵂ ⵉⴰ ⵙ ⵔⴰⵠ ⵰ ⵏⵔⵢ ⵂ ⵐ ⵉⵔ ⵰
```

`[behold] [Fulgorans] [past] [depart] [to] [orbital gate]. [Fulgorans] [past] [not] [return].` "Behold: the Fulgorans departed through the orbital gate. The Fulgorans did not return."

**The Erasure, from DB 3.**

```text
ⵏⵘ ⵂ 𐋂ⵐ ⵙⵍ ⵰ 𐋂ⵐⵙⵍ𐊬 ⵰
```

`[we] [past] [erase] [destination]. [the Erasure].` "We erased the destination. [This was] the Erasure." The second statement names the act with its idiom, the way a chronicle titles an event.

**A Mechanoid warning plate.**

```text
ⴳ𐋂 ⵰ ⵏⵜ ⵊ ⵐ ⵉⵛ ⵰ ⵀⴳ ⵰
```

`[order to halt]. [stranger] [must] [not] [enter]. [defend].` "Halt. The stranger must not enter. Defend."

**A condition, from a gate control panel.**

```text
𐋈ⵊ ⵔⴰ ⵉⵠⵐ ⵂⵠ ⵘ ⵏⴳ 𐊾 ⵉⵐⵛⵐ ⵰
```

`[if] [gate] [falls] [then] [many] [guardian] [future] [wake].` "If the gate falls, the guardians will wake."

**A coordinate line, from DB 4.**

```text
ⵙⵍⵂ ⵂⴾⵎⵏ ⵂⵓⵘ ⵂ𐋈 ⵰
```

`[coordinates] [371₈ = 249] [25₈ = 21] [unknown].` "Coordinates: 249, 21, and one unknown."

**A blessing for travellers.**

```text
ⵔⴰⵊⵛ𐋂 ⵏⵓ ⵰
```

`[safe crossing] [you].` "May the ring stay open for you."

## 9. In the game

All of this is a candidate design for the Fulgoran Codex in [PLAN.md](../PLAN.md#4-hardware-databanks-research-and-the-fulgoran-codex).

### Rendering

- Factorio's bundled fonts are not expected to cover Tifinagh or Carian. Confirm this in `H1`. The dependable path is 32 sprite prototypes, `bte-homecoming-journey-glyph-01` to `-32`, drawn in one stroke weight on a common baseline. GUI text shows them with rich text, `[img=bte-homecoming-journey-glyph-12]`, and a gap between clusters.
- Sprites can be generated from Noto Sans Tifinagh and Noto Sans Carian (SIL Open Font License, with attribution in the README) or drawn in the same forms. They follow the rule for every generated asset: a script in this repository makes them, and the output is never edited by hand.
- Fulgoran strings live in Lua data as glyph numbers, not in locale files. Only the translations are localised, so inscriptions look the same in every language, as the dialer requires.

### Progressive translation

The Codex shows every inscription the player has found, and translates it word by word as knowledge grows.

| Source | What it teaches |
| --- | --- |
| **DB 1: Lingua & Base-8 Codex** | All 32 glyph meanings, the digits, the particles, and the cluster and grammar rules. Words in the domains grammar, number, people, action, quality, mind, life, signal, matter, energy, machine, place, time, and conflict become readable. |
| **DB 2: Galactic Ecliptic Telemetry** | The space domain: stars, the galaxy, planes, inclination, drift. |
| **DB 3: Interstellar Scale Metrics** | The measure domain: the pulse and the span, distance, speed, quantity. |
| **DB 4: Phase Offset & Checksum Data** | The gate domain: coordinates, offsets, checksums, locks, and dialing. |
| **Lore fragments** | One idiom each. Found on monuments, in databanks, and in Mechanoid logs. |

A word appears in one of three states:

- **Unknown:** the glyphs are shown without a translation.
- **Readable:** tiers 1 to 3 whose glyphs and domain are known show their literal reading (`flow + barrier`), highlighted for the player to confirm.
- **Translated:** the meaning is shown. Idioms reach this state only through their lore fragment.

The dictionary's `Domain` column assigns every word to one of these sources.

### Validation

`tools/fulgoran-dictionary.py` enforces the cluster rules in section 3 and the number rules in section 5 when it builds the dictionary. The runtime should keep the same checks in `tests/prototypes.py` or a runtime test, so no inscription in the mod breaks them.

## 10. Open questions

- Whether gate-ring inscriptions are drawn into the ancient gate sprites or overlaid with `LuaRendering`.
- How many inscriptions each site carries, and which idioms they teach.
- Whether the player can compose Fulgoran text, for example by naming a player-built gate.
- Whether Mechanoid logs, in the machine register, give hints about raid timing.
