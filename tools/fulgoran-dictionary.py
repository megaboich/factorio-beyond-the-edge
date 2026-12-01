#!/usr/bin/env python3
"""Generates the Fulgoran dictionary (homecoming-journey/docs/fulgoran-dictionary.md).

The first 500 words are written by hand in CORE, in order of frequency. The next
1,500 are regular derivations of those words, built with the productive rules in
DERIVATIONS and ranked by how common their base is and how productive the rule is.
Every word is checked against the cluster rules of
homecoming-journey/docs/fulgoran-language.md before anything is written, so an
invalid entry fails the run instead of reaching the document.

Standard library only. Deterministic: rerunning over unchanged data leaves the
output byte-identical.

    python3 tools/fulgoran-dictionary.py
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "homecoming-journey" / "docs" / "fulgoran-dictionary.md"
HAND_COUNT = 500
TOTAL_COUNT = 2000
MAX_DERIVED_LENGTH = 4  # derivations stay compositional; 5 and 6 glyphs are idioms

# (number, authoring code, glyph, keyword, group). Groups: P primitive,
# M modifier, S structural marker. The keyword is the literal reading.
GLYPHS = [
    (1, "VO", "\u2D30", "void", "P"),
    (2, "SP", "\u2D31", "split", "P"),
    (3, "CO", "\u2D32", "core", "P"),
    (4, "HO", "\u2D33", "hold", "P"),
    (5, "VE", "\u2D35", "vessel", "P"),
    (6, "RA", "\u2D39", "radiate", "P"),
    (7, "BI", "\u2D3C", "bind", "P"),
    (8, "ST", "\u2D3D", "strike", "P"),
    (9, "BA", "\u2D40", "barrier", "P"),
    (10, "GA", "\u2D61", "gather", "P"),
    (11, "SW", "\u2D58", "swarm", "P"),
    (12, "FL", "\u2D49", "flow", "P"),
    (13, "GR", "\u2D64", "grow", "P"),
    (14, "PA", "\u2D4D", "path", "P"),
    (15, "RE", "\u2D4E", "receive", "P"),
    (16, "SE", "\u2D4F", "self", "P"),
    (17, "NO", "\u2D3E", "node", "P"),
    (18, "WO", "\u2D54", "world", "P"),
    (19, "IN", "\u2D5B", "within", "M"),
    (20, "FO", "\u2D59", "focus", "M"),
    (21, "ME", "\u2D5C", "meet", "M"),
    (22, "PR", "\u2D53", "pair", "M"),
    (23, "SU", "\u2D62", "surge", "M"),
    (24, "IV", "\u2D50", "invert", "M"),
    (25, "AS", "\u2D60", "ascend", "M"),
    (26, "LI", "\U000102BA", "limit", "M"),
    (27, "SQ", "\u2D42", "sequence", "S"),
    (28, "LA", "\u2D4A", "law", "S"),
    (29, "SH", "\U000102BE", "shift", "S"),
    (30, "AN", "\U000102C8", "anomaly", "S"),
    (31, "LN", "\U000102AC", "lineage", "S"),
    (32, "SG", "\U000102C2", "signal", "S"),
]
BY_CODE = {g[1]: g for g in GLYPHS}

# Base-8 digit glyphs, in value order 0 to 7. A number is the sequence marker
# followed by one to five digits, most significant first.
DIGITS = ["VO", "SE", "PR", "NO", "CO", "SW", "SP", "RE"]
NUMBER_MARKER = "SQ"
UNKNOWN_DIGIT = "AN"

CLASSES = {
    "part": "particle",
    "pron": "pronoun",
    "n": "noun",
    "v": "verb",
    "q": "quality",
    "num": "number",
    "name": "name",
}

# Hand-authored words, most frequent first:
# codes | class | meaning | domain | note (optional)
# Codes are two-letter glyph codes from GLYPHS; "#N" writes the number N.
CORE = """
SE | pron | I, me; self, one; axis | grammar
IV | part | not, no | grammar | Before an act it negates the clause. Inside a cluster it inverts the word.
ME | part | with; meets; trades with | grammar
FO | part | to, at, toward | grammar
LN | part | of, from, belonging to | grammar | Links a word to its owner or origin: the possessed comes first.
PR | part | and, also, both | grammar
SQ | part | did, was (past); earlier | grammar | Placed before the act.
WO | n | world, planet; whole, all; cycle, ring | place
IN | part | in, inside, within | grammar
SU | part | very, more, strongly | grammar
SH | part | will (future); becomes | grammar | Placed before the act.
AN | part | (question); maybe, unknown | grammar | Opening a statement, it turns it into a question.
LA | part | must, always; law | grammar
LI | part | only, until; end, limit | grammar
AS | part | up, above, over | grammar
SG | part | behold (opens a statement); signal | signal | Opens formal inscriptions, much as a seal heads a letter.
SESW | pron | we, us | grammar
SEPR | pron | you | grammar | Literally the mirrored self.
SEIV | pron | it, he, she; that one | grammar | Literally not-self.
FOSE | pron | this, this one | grammar
SW | n | matter, stuff; many | matter | Before a noun it marks the plural.
FL | v | flow, move, go; current | action
RE | v | see, perceive, read; horizon | mind | For a sighted people, to receive light is to see.
HO | v | hold, have, keep | action
ST | v | strike, act, do; force | action
GR | v | grow, extend, reach | life
VE | n | vessel, shelter, house | place
PA | n | path, way, road, conduit | place
RA | v | shine, radiate; light; branch | energy
NO | n | structure, frame, node | machine
CO | n | core, seed, centre, origin | matter
BI | v | bind, join, tie; orbit | action
SP | v | split, divide, cut, break | action
BA | n | wall, barrier, boundary | place
GA | v | gather, collect; basin | action
VO | n | void, emptiness, space; open | space
SEIVSW | pron | they, them | grammar
SEPRSW | pron | you (many) | grammar
FOVO | pron | that, that one; there | grammar
FOIN | pron | here | grammar
ANSW | pron | what | grammar
ANSE | pron | who | grammar
ANFO | pron | where | grammar
ANSQ | pron | when | grammar
ANPA | pron | how | grammar
ANLN | pron | why | grammar
#1 | num | one | number
SGFO | v | show, tell, say, mean | signal | The Fulgoran equivalent of speech: to set a signal before someone.
WOVO | n | gate, Stargate | gate | Literally the open ring.
#2 | num | two | number
SEWO | n | people, everyone, folk | people
RESG | v | read; see a signal | signal
SGNO | n | word, glyph cluster | signal
FLSE | v | come, approach | action
FLFO | v | send | action
NOFL | n | machine, engine | machine
WOSU | name | Fulgora | place | Literally the surging world, for its lightning.
SEWOSU | n | Fulgoran, the Fulgorans | people
SUFL | n | electricity, power, current | energy
SUIN | n | energy, charge | energy
RESQ | v | know; knowledge | mind
REIN | v | think; mind | mind
NOGR | v | build, make | action
#3 | num | three | number
SQFL | n | time | time
FOSQ | q | now | time
SQIV | q | before, earlier | time
SQAS | q | after, later; then | time
GRFO | v | want, desire, seek | mind
GRLA | v | need | mind
STIN | v | can, be able; ability | action
HONO | v | use, wield | action
STSQ | v | work, labour | action
COSQ | v | begin; beginning | time
WOLI | v | finish, complete; complete | time
FLPA | v | travel; journey | action
FLWO | v | return, come back | action
FLVO | v | leave, depart | action
FLIN | v | enter | action
FLIV | v | stop, halt, freeze; stillness, ice | action
HOFL | v | give, hand over | action
HOFO | v | take | action
HOIV | v | release, let go, allow | action
REHO | v | find | mind
HOVO | v | lose | action
REFO | v | look, watch, observe | mind
GRSU | q | big, large | quality
GRLI | q | small | quality
WOPR | q | good, right, balanced | quality | Good is the whole in balance.
WOPRIV | q | bad, wrong | quality
COGR | q | new | quality
SQGR | q | old | quality
RELA | q | true; truth | mind
REAN | q | false; error | mind
PRLA | q | same | quality
PRIV | q | different | quality
SWLI | q | some | quality
WOIV | n | nothing, none | quality
PRFO | part | yes; agree | grammar
REPR | part | thanks | people | Literally received and mirrored back.
SGPR | part | greeting, hello | people
#4 | num | four | number
#8 | num | eight | number | Written as 10 in base 8.
#0 | num | zero | number
VEWO | n | ship, starship; ark, habitat | space
CORA | n | star; beacon | space
NOSE | n | Mechanoid, machine being | machine
SEHO | n | guardian, keeper | people
SUST | n | lightning | energy
VOSU | n | storm | place
VOAS | n | sky | place
VESU | n | accumulator, capacitor | energy
FLGA | n | water | matter
FLSW | n | oil | matter
SWVO | n | gas, air | matter
FLRA | n | fire, flame | energy
FLCO | n | lava, molten rock | matter
SGST | v | write, inscribe | signal | Inscriptions were struck into metal.
SGCO | n | glyph | signal
SGSE | n | name; to name | signal
SGSQ | n | text, inscription | signal
SGWO | n | language | signal
SGPA | n | message | signal
SGAN | v | ask; question | signal
SGRE | v | answer, reply | signal
REGR | v | learn; research | mind
SGGR | v | teach | signal
STSW | v | craft, forge | action
GANO | v | assemble | action
NOHO | n | tool | machine
HOST | n | weapon | conflict
NOSP | q | broken, damaged | machine
NOSPIV | v | repair | machine
SPSU | v | destroy | conflict
GRSE | n | creature, living being | life
GRIN | n | life; to live | life
GRIV | n | death; to die | life
STGRIV | v | kill | conflict | Literally to strike growth into its undoing.
STPR | n | fight, battle | conflict
STPRSU | n | war | conflict
STFO | v | attack | conflict
BAHO | v | defend, guard | conflict
SEST | n | warrior, fighter | people
SEMEST | n | enemy | conflict
SEBI | n | friend, ally | people
BISE | n | love, bond | mind | Compare SEBI: the bound self is a friend, the binding of selves is love.
SELN | n | kin, family | people
SEGR | n | child, young one | people
SELNSQ | n | ancestor | people
BIWO | n | society, the collective | people
VESW | n | city | place
VESE | n | home, dwelling | place
VELI | n | room, chamber | place
VENO | n | factory, works | machine
PALA | n | rail, track | machine | Literally the path of law: a path that cannot be left.
VEPALA | n | train | machine
PAFL | n | belt, conveyor | machine
PASU | n | circuit | machine
NORE | n | computer, thinking machine | machine
VESQ | n | archive, databank | signal
SQIN | n | data, stored record | signal
RAIV | q | dark; darkness | energy
RASP | n | colour, spectrum | energy | Literally split light.
RECO | n | eye | life
RAIN | n | heat | energy
RAINIV | q | cold | energy
RASU | q | bright, hot | energy
RAWO | n | day | time
RAWOIV | n | night | time
LISQ | n | end, ending | time
LAIV | q | never | time
WOSQ | q | again; repeat | time
SQSU | n | age, era | time
LNSQ | q | ancient | time
WOFO | n | place, site | place
PALI | q | near, short | place
PAGR | q | far, long | place
PASQ | n | distance | measure
FOPASQ | n | coordinates | gate
FOPA | n | destination | gate
WOSG | n | map | place
VOSG | n | star chart | space
STSU | q | strong | quality
STLI | q | weak | quality
SGSU | n | alarm, warning | signal
STAN | n | danger | conflict
SGFL | n | pulse (unit of time) | measure
PASE | n | span (unit of distance) | measure
WOGR | name | Nauvis | place | Literally the growing world.
WOGRSW | name | Gleba | place | Literally the teeming world.
WOFLCO | name | Vulcanus | place | Literally the world of molten flow.
WOFLIV | name | Aquilo | place | Literally the frozen world.
WOSPSW | name | the Shattered Planet | space | Literally the world split into swarm.
CORAAS | n | sun | space
CORABI | n | star system | space
CORASW | n | galaxy | space
WOBI | n | moon | space
VEWOHO | n | space platform, station | space
VOSW | n | asteroid | space
SPSW | n | scrap | matter
WOSW | v | recycle | machine | Literally the cycle of matter.
VEWOSW | n | recycler | machine
SWSURA | n | holmium | matter | Literally the radiant surge matter, found in Fulgoran scrap.
SWST | n | metal, iron | matter
SWPA | n | copper | matter | Literally conduit matter.
SWSTSU | n | steel | matter
SWBA | n | stone | matter
SWRA | n | glass, crystal | matter
SWWO | n | ore | matter
NOSEFL | n | Skirmisher (Mechanoid) | conflict
NOSERE | n | Sentinel (Mechanoid) | conflict
NOSEBA | n | Bulwark (Mechanoid) | conflict
STSWFL | n | raid | conflict
SEHOSW | n | garrison | conflict
NOSPSQ | n | ruin | place
FLSQIV | n | tachyon | space | Literally flow against the sequence.
VOIN | n | subspace | space | Literally the void within.
WOVORA | n | portal, open gate | gate
WOVOBI | n | gate network | gate
SEWOVO | n | gatekeeper | gate
WOVOFO | v | dial (a gate) | gate
PABI | n | trajectory, lane | space
VEWOSH | n | jump ship | space
FLBA | n | filter, dam, sluice | machine
FLBAIV | n | breach, flood | conflict
CORASULI | n | containment frame | energy
SEVE | n | body | life
HOSE | n | hand, grip | life
SWGR | n | food, nutrient | life
GAIN | v | consume, eat | life
GRCO | n | plant | life
FLGASU | n | sea, ocean | place
WOBA | n | ground, land, surface | place
WOBALI | n | island | place
WOAS | n | mountain | place
SEAS | n | leader | people
SENO | n | engineer, builder | people
SEME | n | the Other, stranger; contact | people
SESQ | n | elder | people
SESG | n | scribe, messenger | people
SEFL | n | traveller | people
SEGA | n | council, assembly | people
SPFO | v | choose, decide | mind
VEME | n | market | people
HOIN | n | property, possession | people
BIST | v | help, assist | action
FLLI | v | wait; slow | action
FLSU | q | fast | quality
SWSQ | v | count; tally | number
SQSG | n | number, numeral | number
SQLI | n | measure, quantity | measure
SQPA | n | plan, procedure | mind
SGLA | n | command, order | signal
HOLA | v | obey | people
SGRA | n | beacon, light signal | signal
COSU | n | reactor | energy
COBI | n | fusion | energy
COSP | n | fission | energy
COLI | n | atom, particle | matter
GASU | v | charge (energy) | energy
VERE | n | laboratory | mind
RESQLA | n | science | mind
VESG | n | book, codex | signal
NOFLSH | n | warp engine | space
FLSH | v | jump, warp | space
GRAN | v | try, attempt | action
LALI | part | should | grammar
WOFL | v | turn, rotate | action
FLAS | v | rise, fly | action
FLASIV | v | fall | action
ASIV | q | down, below | place
HOPA | v | carry, transport | action
HOFLSE | v | bring | action
BARE | v | hide, conceal; screen | action
REINSQ | v | remember | mind
REINSQIV | v | forget | mind
BILA | v | trust, believe | mind
BAIN | n | fear | mind
GRAS | n | hope | mind
SPIN | n | grief, sorrow | mind
RASE | n | joy | mind
RAST | n | anger | mind
RAIVSE | n | shame | mind
FLIVIN | q | calm, dormant, asleep | mind
FLIVINIV | v | wake, awaken | mind
WOIN | q | full | quality
VEBA | q | safe, secure; shelter | quality
SWAN | q | rare, strange | quality
SPSE | n | part, piece | matter
WOSP | n | arc, ring segment | gate
NORA | n | emitter | gate
NOLA | n | stabilizer | gate
HOVOIN | n | anchor (subspace) | gate
SHLI | q | soon | time
WOSE | q | each, every one | quality
#5 | num | five | number
#6 | num | six | number
#7 | num | seven | number
#16 | num | sixteen | number | Written as 20 in base 8.
#64 | num | sixty-four | number | Written as 100 in base 8.
#512 | num | five hundred and twelve | number | Written as 1000 in base 8.
#4096 | num | four thousand and ninety-six | number | Written as 10000 in base 8; the largest round number one cluster can hold.
SQAN | num | how many | number | A number whose digit is unknown. An unknown digit also marks a blank in a coordinate.
SWCO | n | fuel | matter
SWRAIN | n | coal | matter
SWCOSU | n | uranium | matter
SWSTAS | n | tungsten | matter
SWPALA | n | superconductor | matter
PASWST | n | cable, wire | machine
VEPA | n | pipe, tube | machine
VEGA | n | tank, storage | machine
VERAIN | n | furnace | machine
STWO | v | mine, dig | action
NOSTWO | n | mining drill | machine
VEHO | n | chest, box | machine
NOFLAS | n | drone, flying machine | machine
NOST | n | turret | conflict
RAFO | n | laser | conflict
FLASSU | n | rocket | space
FLASST | v | launch | space
BASU | n | shield (energy) | conflict
BASE | n | armour | conflict
VERA | n | lamp | energy
VESUST | n | lightning collector | energy
BICO | n | year | time | Literally one binding round the core: an orbit of Fulgora.
BAVO | n | plane, flat sheet | space
SESH | n | inclination, tilt | space | Literally the axis shifted.
VOSWRA | n | nebula | space
RASPBA | n | spectral filter | space
CORAFL | n | stellar drift | space
REPAGR | n | telescope | space
SUVO | n | field (of force) | energy
HOCO | n | gravity | space | Literally the core holds.
SWHO | n | weight, mass | measure
FLSQ | n | speed | measure
PASH | n | offset | gate
SQLA | n | checksum | gate | Literally the law of the count.
LABI | v | lock, seal | gate
LAHO | n | key | gate
LASH | v | calibrate, adjust | gate
PAPR | v | align; alignment | gate
SGIV | v | erase | signal
WOLN | n | homeworld | place | Literally the world of the lineage.
FLINIV | v | exit, go out | action
GRPR | v | heal | life
SELA | n | judge | people
LASP | n | crime, transgression | people
STLA | v | punish | people
ASHO | v | rule, govern | people
INRA | n | idea | mind | Literally the inner light.
INRAFL | n | dream | mind
REWO | v | understand | mind
SGIN | n | meaning, sense | signal
SGBA | n | secret, cipher | signal
FOLA | n | goal, purpose | mind
LNST | n | cause, reason; because | mind
STLN | n | result, effect; therefore | mind
ANIN | n | doubt | mind
LAIN | q | certain, sure | mind
ANNO | n | puzzle, problem | mind
ANNOIV | n | solution | mind
NOSQ | n | pattern | mind
INGR | q | deep | quality
ASGR | q | high, tall | quality
SWSU | q | heavy | quality
SWAS | q | light (in weight) | quality
STHO | q | hard, tough | quality
STHOIV | q | soft | quality
SPSWIV | q | clean | quality
WOSPIN | n | pollution, poisoned land | place
RAPR | q | beautiful | quality | Balanced light: the core of Fulgoran aesthetics.
RAPRIV | q | ugly | quality
COFO | q | important, central | quality
NOLI | q | simple | quality
NOSW | q | complex | quality
BIIV | q | free, unbound | quality
SEVO | q | alone, lonely | quality
BIPR | q | together | quality
COSE | q | first, original | quality
LISE | q | last | quality
SPPR | n | half | number
PRSU | q | double, twice | number
INIV | part | out, outside | grammar
WOPA | part | around | grammar
INPA | part | through | grammar
MEPA | part | across | grammar
MEPR | part | between | grammar
PAIN | part | along | grammar
MEST | part | against | grammar
MEIV | part | without | grammar
FOBI | part | for, on behalf of | grammar
ANLA | part | if | grammar | Literally an unknown law: a condition.
PRAN | part | or | grammar
IVPR | part | but, however | grammar
PRRE | part | like, as, similar to | grammar
INSQ | part | during, while | grammar
SHSQ | n | future | time
SQLN | n | past | time
SQSGLN | n | history | time
STFL | v | push, drive | action
GAFL | v | pull, draw | action
BIPA | v | connect, link | action
SPBI | v | separate, disconnect | action
BISW | v | mix, alloy | action
RASW | v | burn | energy
SWFL | v | melt | matter
GAHO | v | store, stockpile | action
STIV | v | rest, cease | action
CONO | v | create, invent | action
FLPR | v | follow, accompany | action
ASFL | v | lead, guide | action
WOST | n | tremor, quake; thunder | place | Thunder is felt through the ground, never heard.
HORE | v | touch, feel | life
WONO | n | wheel, gear | machine
SHBA | n | switch | machine
BARA | n | screen, display | signal
NOREFO | n | sensor, detector | machine
SPRA | n | explosion, blast | conflict
SWSTFO | n | ammunition | conflict
VEFL | n | vehicle | machine
PAVO | n | bridge | place
VOFL | n | wind | place
BAFL | n | door, hatch | place
NOAS | n | tower, pylon | machine
NOSG | n | stele, monument | signal
VEGR | n | farm, garden | life
GRSEST | n | biter, native beast | life
GRSESU | n | demolisher | life
VECO | n | egg, pod, spore | life
GRSH | v | rot, spoil | life
FLGR | n | blood, sap | life
GRSP | n | wound, sickness | life
GRLN | n | birth | life
BALI | n | edge, border | place
BAWO | n | zone, territory | place
PAME | n | junction, crossing | place
SGME | n | conversation | signal
ANSG | v | lie, deceive | signal
PRSG | v | copy | signal
SGSH | v | translate | signal
SULI | n | spark | energy
HOSU | n | magnetism, magnet | energy
STAS | n | victory, triumph | conflict
STASIV | n | defeat | conflict
SESTSW | n | army | conflict
HOAN | n | trap | conflict
FLWOVO | n | transit (through a gate) | gate
ANSPPRSWSG | n | exile | idiom | One cut off from the collective. Read in the ruins as "unpaired from the signal".
LACOWOLNSQWO | n | accord, ancestral treaty | idiom | The first agreement between the island cities, kept as law.
SHVOANREIV | n | paradox | idiom | An event that cannot be observed and yet happened.
SQWOINSGRE | n | memory (lived) | idiom | Distinct from SQIN, data. Only a living self can hold this kind.
COVOSHLALI | n | singularity | idiom
FLVOLNIVSQSU | n | the Exodus | idiom | The departure of the Fulgorans through the orbital gate.
SGIVFOPALN | n | the Erasure | idiom | The deliberate erasing of the Exodus destination.
FLWOLNSEGA | n | homecoming | idiom | A return to the place one's lineage began.
FLIVSQSURA | n | death (in reverence) | idiom | "The light that waits": said of elders, never of enemies.
SEINRALALN | n | soul, inner self | idiom
RESQWOLAPR | n | wisdom | idiom
PALASHFOWO | n | fate, destiny | idiom
HOIVLNSEWO | n | sacrifice | idiom
RASELNLAAS | n | honour | idiom
STIVPRWOLA | n | peace | idiom
BIIVBAVOSH | n | freedom | idiom
LAPRSTWOSQ | n | justice | idiom
STLIHOSGAS | n | mercy | idiom
BISPANSGIV | n | betrayal | idiom
REINSQSPLN | n | regret | idiom
SGLAHOSEFO | n | oath | idiom
WOSQIVLISH | n | eternity | idiom
SQLIIVWOAN | n | infinity | idiom
GASUWOIVLN | n | greed | idiom
WOPRGRLASQ | n | the living balance, ecology | idiom
WOSPSWSQAN | n | the scrapyard curse | idiom | "What our world became": a lament for Fulgora, and an insult.
VEBAIVMESG | n | hospitality | idiom
SPINRASQLN | n | mourning | idiom
SQIVSTLASH | n | forgiveness | idiom
SGSHLAPRFO | n | promise | idiom
LNNOSHSQWO | n | legacy | idiom
REWOINSESG | n | consciousness | idiom
RAPRSGSWSH | n | light chorus (art) | idiom | Art made of timed light displays, the nearest thing the Fulgorans had to music.
SUSTRELASQ | n | storm vigil | idiom | A rite of watching the lightning through a whole storm.
CORALNASWO | n | the First Light | idiom | The closest Fulgoran word to a god.
RAIVSQSULN | n | the Long Night | idiom | The age of collapse before the Exodus.
VESELNWOIN | n | belonging | idiom
GRASFOSHSU | n | ambition | idiom
ANFLWOPRSH | n | luck, fortune | idiom
RESQBALAAN | n | forbidden knowledge | idiom
GAINSUWOSPSQ | n | overconsumption | idiom | "Eating the world": the error the Fulgorans blamed for their ruin.
FLBALIIVSHVO | n | beyond the edge | idiom | To leave the star system's bond. Carved on the orbital gate.
WOVOLAINSG | part | safe crossing | idiom | A blessing for travellers: may the ring stay open.
SEMESGLA | n | treaty-stranger, honoured guest | people
SPSWGA | v | salvage | machine
GRSEPR | n | mate, partner | people
SWPR | n | pair, couple | number
REBA | q | invisible, hidden | quality
REASFO | v | aim, target | conflict
PAWO | n | orbit route, circuit | space
STHOSE | n | strength (of a person) | people
LNCO | n | source, wellspring | place
SGSESW | n | crowd, the named many | people
"""

# Productive derivations: (position, code, weight, gloss templates by class,
# output class by base class). Templates use {} for the base headword, {s} for
# its third-person form, and {ing} for its gerund.
DERIVATIONS = [
    ("suffix", "IV", 0.50, {"n": "lack of {}", "v": "opposite of {ing}", "q": "not {}"}, {}),
    ("suffix", "SU", 0.48, {"n": "great {}", "v": "{} strongly", "q": "very {}"}, {}),
    ("prefix", "SE", 0.45, {"v": "one who {s}", "n": "{} keeper"}, {"v": "n"}),
    ("suffix", "LI", 0.40, {"n": "small {}", "v": "{} a little", "q": "slightly {}"}, {}),
    ("prefix", "VE", 0.36, {"n": "{} housing", "v": "place for {ing}"}, {"v": "n"}),
    ("suffix", "SG", 0.32, {"n": "{} signal", "v": "signal to {}", "q": "showing {}"}, {"q": "n"}),
    ("suffix", "SQ", 0.30, {"n": "record of {}", "v": "record of {ing}"}, {"v": "n"}),
    ("suffix", "LN", 0.28, {"n": "origin of {}", "v": "cause to {}"}, {}),
    ("suffix", "SH", 0.27, {"n": "changing {}", "v": "begin to {}", "q": "becoming {}"}, {}),
    ("suffix", "PR", 0.25, {"n": "twin {}", "v": "{} together", "q": "equally {}"}, {}),
    ("suffix", "AS", 0.24, {"n": "upper {}", "v": "{} upward", "q": "more {}"}, {}),
    ("prefix", "NO", 0.24, {"n": "{} machine", "v": "machine to {}"}, {"v": "n"}),
    ("suffix", "IN", 0.22, {"n": "stored {}", "v": "able to {}", "q": "inwardly {}"}, {"v": "q"}),
    ("suffix", "LA", 0.20, {"n": "standard {}", "v": "must {}", "q": "always {}"}, {}),
    ("suffix", "SW", 0.18, {"n": "mass of {}"}, {}),
    ("prefix", "PA", 0.16, {"n": "{} route", "v": "way to {}"}, {"v": "n"}),
    ("suffix", "AN", 0.15, {"n": "false {}", "v": "fail to {}", "q": "seemingly {}"}, {}),
    ("suffix", "FO", 0.14, {"n": "{} point", "v": "aim to {}"}, {}),
    ("prefix", "WO", 0.10, {"n": "realm of {}"}, {}),
]


def parse_codes(text):
    if text.startswith("#"):
        value = int(text[1:])
        return [NUMBER_MARKER] + [DIGITS[int(d)] for d in format(value, "o")]
    if len(text) % 2:
        raise ValueError(f"odd code string {text!r}")
    codes = [text[i:i + 2] for i in range(0, len(text), 2)]
    for code in codes:
        if code not in BY_CODE:
            raise ValueError(f"unknown glyph code {code!r} in {text!r}")
    return codes


def is_number(codes):
    """A number is the sequence marker followed only by digits or unknown digits."""
    tail = codes[1:]
    return (codes[0] == NUMBER_MARKER and 1 <= len(tail) <= 5
            and all(c in DIGITS or c == UNKNOWN_DIGIT for c in tail))


def tier(codes):
    n = len(codes)
    return 1 if n == 1 else 2 if n == 2 else 3 if n <= 4 else 4


def word(codes):
    return "".join(BY_CODE[c][2] for c in codes)


def literal(codes):
    if is_number(codes) and len(codes) > 1:
        digits = "".join("?" if c == UNKNOWN_DIGIT else str(DIGITS.index(c)) for c in codes[1:])
        return f"count: {digits} (base 8)"
    return " + ".join(BY_CODE[c][3] for c in codes)


def headword(gloss):
    head = re.split(r"[,;]", gloss)[0].strip()
    head = re.sub(r"\s*\(.*\)$", "", head)
    return head[3:] if head.startswith("to ") else head


def third_person(verb):
    first, _, rest = verb.partition(" ")
    if first == "be":
        first = "is"
    elif re.search(r"(s|sh|ch|x|z|o)$", first):
        first += "es"
    elif re.search(r"[^aeiou]y$", first):
        first = first[:-1] + "ies"
    else:
        first += "s"
    return f"{first} {rest}".strip()


GERUND_DOUBLES = {"cut", "split", "stop", "hit", "set", "sit", "dig", "spin", "forget", "begin", "plan"}


def gerund(verb):
    first, _, rest = verb.partition(" ")
    if first in GERUND_DOUBLES:
        first += first[-1] + "ing"
    elif first.endswith("ie"):
        first = first[:-2] + "ying"
    elif first.endswith("e") and not first.endswith(("ee", "ye", "oe")):
        first = first[:-1] + "ing"
    else:
        first += "ing"
    return f"{first} {rest}".strip()


# Core words that take no regular derivations: grammatical qualities, modal
# verbs, and words whose derived readings would be nonsense.
NO_DERIVE = {
    "FOSQ", "SQIV", "SQAS", "WOSQ", "LAIV", "SHLI", "LNSQ", "WOSE", "SWLI", "WOIV",
    "COSE", "LISE", "STIN", "GRLA", "ASIV", "PALI", "PAGR", "WOLI", "LAIN", "SPPR",
    "PRSU", "SWCOSU", "SWSTSU", "SWSTAS", "SWPALA", "SWSURA", "CORAAS", "WOGRSW",
}
# The head-glyph prefixes make sense only for things, not for people or feelings.
PREFIX_DOMAINS = {"machine", "gate", "place", "energy", "matter", "space", "signal", "life", "action", "conflict"}

# Natural English for derived words whose rule reading is stiff, keyed by
# authoring codes. Every key must be produced by a rule; main() checks.
DERIVED_GLOSS = {
    "WOSH": "season, turn of the world", "NOWO": "world engine", "SWIV": "vacuum",
    "WOLA": "natural law", "REIV": "blindness; to be blind", "RESU": "stare, gaze",
    "VEIV": "exposure, the unsheltered", "PAIV": "dead end", "RELI": "glimpse",
    "NOIV": "chaos, formlessness", "WOAN": "illusion", "HOLI": "grasp lightly",
    "COIV": "hollow", "NOSU": "megastructure", "SEPA": "pathfinder", "SERA": "luminary",
    "SPIV": "join, mend", "BISU": "clamp, bind fast", "BAIV": "open, unseal; opening",
    "SWSG": "assay, sample", "SECO": "reactor tender", "GAIV": "scatter, disperse",
    "VOIV": "fullness", "VEST": "forge, workshop", "FLSG": "order to move", "SESP": "cutter",
    "RALI": "glimmer", "SEBA": "sentry", "HOSG": "order to halt", "SWLN": "deposit, lode",
    "BILI": "loose tie", "STSG": "order to attack", "SWSH": "transmutation",
    "FLLN": "pump; to pump", "SPLI": "notch, scratch", "HOSQ": "inventory",
    "RELN": "reveal, illuminate", "GALI": "glean, pick", "RESH": "notice",
    "HOLN": "fasten", "PASG": "waymark, signpost", "VEBI": "dock, berth", "VOLI": "gap",
    "VESP": "breaker yard", "RASG": "flash signal", "SGFOIV": "withhold a signal, keep silent",
    "WOVOIV": "isolation, a world without gates", "SGFOSU": "proclaim",
    "SEWOIV": "desolation", "RASQ": "light image", "WOVOSU": "great gate",
    "VELN": "shipyard, cradle", "HOPR": "embrace, clasp", "VEVO": "vacuum chamber",
    "REAS": "look up to, admire", "RESGIV": "misread", "SWIN": "substance, content",
    "SGNOIV": "silence, wordlessness", "PALN": "trailhead", "VESH": "airlock",
    "SESGFO": "herald", "FLSEIV": "recede", "FLFOIV": "recall, send back",
    "RALN": "ignite, kindle", "SGNOSU": "keyword", "NOFLIV": "breakdown, machine failure",
    "BISQ": "contract", "FLSESU": "rush, charge", "NOLN": "blueprint", "GASG": "summons, rally",
    "RASH": "dawn", "FLFOSU": "hurl", "SEWOSUIV": "outsider, non-Fulgoran", "SWLA": "element",
    "SPSQ": "analysis", "VEPR": "twin hull", "SERESG": "reader", "NOFLSU": "great engine",
    "SUFLIV": "blackout, power failure", "COLN": "genesis", "NOSH": "conversion",
    "SESGNO": "lexicographer", "SUINIV": "depletion, flat charge", "BILN": "weld, fuse",
    "RESQIV": "ignorance", "NOVE": "hull, chassis", "WOVOLI": "small gate, wicket",
    "SPLN": "fracture", "SENOFL": "mechanic", "NOGRIV": "dismantle, deconstruct",
    "PAAS": "ramp, ascent", "RESQSU": "mastery", "BALN": "foundation",
    "REINSU": "ponder, concentrate", "SQFLIV": "timelessness", "SEWOLI": "clan",
    "RAAS": "beam", "SESUFL": "electrician", "GALN": "attract", "COPR": "binary star, twin core",
    "VEIN": "warehouse, storehouse", "SQFLSU": "aeon", "GRFOIV": "refuse, reject",
    "VEWOVO": "gate hall", "SENOGR": "constructor", "NOFLLI": "device",
    "HONOIV": "discard", "STSQIV": "idleness", "COSQIV": "abort", "VERESG": "library",
    "FLPAIV": "stay, remain", "FLWOIV": "depart for good", "FLVOIV": "arrive; arrival",
    "NOGA": "collector", "FLPASU": "voyage", "VENOFL": "engine room", "HOFLIV": "withhold",
    "HOFOIV": "give back", "FLINSU": "invade", "FLIVSU": "freeze solid",
    "HOVOIV": "recover, regain", "VESUFL": "substation", "REFOIV": "ignore, look away",
    "REHOIV": "overlook, miss", "STSQSU": "toil", "HOIVSU": "cast away",
    "SGSTIV": "strike out (text)", "SPSUIV": "restore; restoration", "GANOIV": "disassemble",
    "SGANIV": "settle (a question)", "REGRIV": "unlearn", "STSWIV": "unmake",
    "FLRAIV": "extinguish", "FLGAIV": "drought", "SUSTIV": "lull between storms",
    "VOSUIV": "clear weather", "RAAN": "flicker", "CORAIV": "starless dark",
    "FLSWSU": "oil sea", "SWVOSU": "atmosphere", "FLRASU": "blaze, inferno",
    "FLCOSU": "lava sea", "SEVOSU": "storm watcher", "SESUST": "lightning keeper",
    "VOASSU": "the heavens", "SEVEWO": "captain", "SECORA": "astronomer",
    "WOVOSG": "gate beacon", "WOVOSQ": "gate log", "WOVOLN": "the first gate",
    "WOVOSH": "phasing gate", "WOVOPR": "gate pair", "WOVOAS": "orbital gate",
    "WOVOIN": "dormant gate", "NOWOVO": "gate mechanism", "VEWOSU": "flagship",
    "CORASU": "giant star", "NOSESU": "war machine", "SEHOSU": "high guardian",
    "VEFLPA": "waystation", "VEFLVO": "port of departure", "VEFLIN": "entrance hall",
    "VEFLIV": "depot, terminus", "SUFLSQ": "power log", "SGSEIV": "nameless one",
    "NOSUFL": "generator", "RESGIN": "literate", "SESGST": "engraver",
    "SGSESU": "renown", "SGSQSU": "epic, great text", "SGWOSU": "high script",
    "SGPASU": "proclamation", "SQGRSU": "primeval", "PRIVSU": "opposite",
    "PRLASU": "identical", "RELASU": "absolute truth", "COGRSU": "brand new",
    "WOPRSU": "excellent", "WOPRIVSU": "terrible", "REANIV": "verified",
    "RELAIV": "untrue", "SGFOLN": "exhibit, display", "NOGRLN": "commission (a build)",
    "RESQLN": "inform", "REINLN": "inspire", "GRFOLN": "tempt", "FLSELN": "summon",
    "FLFOLN": "dispatch", "COSQSG": "start signal", "FLIVSG": "stop signal",
    "FLVOSG": "departure signal", "FLWOSU": "return in force", "VEHOFL": "supply post",
}


def validate(entry):
    codes, cls = entry["codes"], entry["class"]
    form = "".join(codes)
    if not 1 <= len(codes) <= 6:
        raise ValueError(f"{form}: {len(codes)} glyphs; a word has 1 to 6")
    number = is_number(codes) and len(codes) > 1
    if number != (cls == "num"):
        raise ValueError(f"{form}: only numbers may be the sequence marker followed by digits")
    if not number:
        for a, b in zip(codes, codes[1:]):
            if a == b:
                raise ValueError(f"{form}: a glyph may not repeat next to itself")
    if len(codes) >= 5 and not number:
        if not any(BY_CODE[c][4] == "S" for c in codes):
            raise ValueError(f"{form}: a 5 or 6 glyph idiom needs a structural marker")
        if entry["domain"] != "idiom":
            raise ValueError(f"{form}: 5 and 6 glyph words must be idioms")
    if entry["domain"] == "idiom" and len(codes) < 5:
        raise ValueError(f"{form}: idioms have 5 or 6 glyphs")


def load_core():
    entries = []
    for line in CORE.strip().splitlines():
        parts = [p.strip() for p in line.split("|")]
        if len(parts) not in (4, 5):
            raise ValueError(f"bad line: {line!r}")
        codes = parse_codes(parts[0])
        if parts[1] not in CLASSES:
            raise ValueError(f"bad class in {line!r}")
        entries.append({
            "codes": codes, "class": parts[1], "gloss": parts[2],
            "domain": parts[3], "note": parts[4] if len(parts) == 5 else "",
            "base": None,
        })
    return entries


def derive(core):
    taken = {"".join(e["codes"]) for e in core}
    candidates = []
    for rank, base in enumerate(core, 1):
        codes = base["codes"]
        if base["class"] not in ("n", "v", "q") or base["domain"] == "idiom":
            continue
        if len(codes) >= MAX_DERIVED_LENGTH or "".join(codes) in NO_DERIVE:
            continue
        head = headword(base["gloss"])
        for position, code, weight, templates, class_map in DERIVATIONS:
            template = templates.get(base["class"])
            if template is None or code in codes:
                continue
            if position == "prefix" and base["domain"] not in PREFIX_DOMAINS:
                continue
            if {code, *codes} >= {"SU", "LI"}:
                continue  # a surge that is also limited contradicts itself
            new = [code] + codes if position == "prefix" else codes + [code]
            if any(a == b for a, b in zip(new, new[1:])):
                continue
            if is_number(new):
                continue
            score = weight / rank ** 0.9
            form = "".join(new)
            gloss = DERIVED_GLOSS.get(form) or template.format(head, s=third_person(head), ing=gerund(head))
            candidates.append((-score, form, new, gloss, base, rank, code,
                               class_map.get(base["class"], base["class"])))
    candidates.sort(key=lambda c: (c[0], c[1]))
    derived = []
    for _, form, new, gloss, base, rank, code, cls in candidates:
        if form in taken:
            continue
        taken.add(form)
        derived.append({
            "codes": new, "class": cls, "gloss": gloss, "domain": base["domain"],
            "note": "", "base": (base, rank),
        })
        if len(derived) == TOTAL_COUNT - HAND_COUNT:
            break
    return derived


def render(entries):
    lines = [
        "# Fulgoran dictionary",
        "",
        "The 2,000 most frequent words of the Fulgoran script, ranked by how often they appear in the "
        "Fulgoran inscriptions and databanks of the Homecoming Journey campaign. The script itself "
        "(its glyphs, word rules, grammar, and numerals) is specified in "
        "[fulgoran-language.md](fulgoran-language.md).",
        "",
        "> Generated by [`tools/fulgoran-dictionary.py`](../../tools/fulgoran-dictionary.py). "
        "Edit the generator, not this file: `python3 tools/fulgoran-dictionary.py`.",
        "",
        f"Ranks 1 to {HAND_COUNT} are the core vocabulary, each word chosen by hand. "
        f"Ranks {HAND_COUNT + 1} to {TOTAL_COUNT} are regular derivations of core words, formed with "
        "the productive rules of the spec (a trailing modifier, or a leading head glyph). Their "
        "meanings are the plain reading of the rule. A writer may replace one with a more natural "
        "English word, but the glyphs stay the same.",
        "",
        "## Glyph key",
        "",
        "| No. | Glyph | Code point | Keyword | Group | Digit |",
        "| --: | :---: | --- | --- | --- | :-: |",
    ]
    groups = {"P": "primitive", "M": "modifier", "S": "marker"}
    for number, code, char, keyword, group in GLYPHS:
        digit = str(DIGITS.index(code)) if code in DIGITS else ""
        lines.append(f"| {number:02d} | {char} | `U+{ord(char):04X}` | {keyword} | {groups[group]} | {digit} |")
    lines += [
        "",
        "## Reading an entry",
        "",
        "- **Word:** the glyph cluster, read left to right. The first glyph is the head.",
        "- **Tier:** 1 for one glyph, 2 for two, 3 for three or four, and 4 for an idiom of five or six. "
        "Numbers are listed with tier 2 or 3 by length, but follow the number rules instead.",
        "- **Class:** how the word is mostly used. Fulgoran words do not change form between classes; "
        "position in the statement decides the role.",
        "- **Literal:** the keyword of each glyph. For tiers 1 to 3 this is how the meaning was built. "
        "For idioms it is shown only for completeness and does not give the meaning.",
        "- **Domain:** the subject area. It decides which databank teaches the word in the Codex "
        "(see the spec).",
        "- **From:** for derived words, the core word and rank it was built from.",
    ]
    for start in range(0, len(entries), 100):
        chunk = entries[start:start + 100]
        lines += [
            "",
            f"## Ranks {start + 1} to {start + len(chunk)}",
            "",
            "| Rank | Word | Tier | Class | Meaning | Literal | Domain | From |",
            "| --: | --- | :-: | --- | --- | --- | --- | --- |",
        ]
        for i, e in enumerate(chunk, start + 1):
            t = tier(e["codes"])
            tier_label = "4 (idiom)" if t == 4 and e["domain"] == "idiom" else str(t)
            meaning = e["gloss"] + (f". *{e['note']}*" if e["note"] else "")
            source = "core" if e["base"] is None else f"{word(e['base'][0]['codes'])} ({e['base'][1]})"
            lines.append(
                f"| {i} | {word(e['codes'])} | {tier_label} | {CLASSES[e['class']]} | {meaning} "
                f"| {literal(e['codes'])} | {e['domain']} | {source} |")
    return "\n".join(lines) + "\n"


def main():
    core = load_core()
    if len(core) != HAND_COUNT:
        sys.exit(f"CORE holds {len(core)} words; it must hold exactly {HAND_COUNT}")
    seen = {}
    for e in core:
        form = "".join(e["codes"])
        if form in seen:
            sys.exit(f"duplicate form {form}: {seen[form]!r} and {e['gloss']!r}")
        seen[form] = e["gloss"]
    entries = core + derive(core)
    if len(entries) != TOTAL_COUNT:
        sys.exit(f"only {len(entries)} words; the derivation rules ran out")
    unused = set(DERIVED_GLOSS) - {"".join(e["codes"]) for e in entries}
    if unused:
        sys.exit(f"DERIVED_GLOSS keys never derived: {', '.join(sorted(unused))}")
    try:
        for e in entries:
            validate(e)
    except ValueError as error:
        sys.exit(str(error))
    OUT.write_text(render(entries), encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}: {len(entries)} words")


if __name__ == "__main__":
    main()
