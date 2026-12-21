class_name Milestones
extends RefCounted

## Data-driven historical milestone catalogue.
##
## Adding a milestone never requires touching gameplay code: append an entry
## here. Each entry is checked against a per-game snapshot
## { level, score, lines, tetrises, tspins, combo }.
##
## All "fact" lines are documented, verifiable history. Nothing here claims a
## player broke a world record — milestones celebrate personal achievements and
## explain why the numbers matter in the genre's history.

const ENTRIES := [
	# ---------------------------------------------------------- CLASSIC
	{
		"id": "orig_first_tetris",
		"mode": "classic",
		"stat": "tetrises",
		"value": 1,
		"title": "FIRST FOUR-LINE CLEAR",
		"text": "Four lines in a single drop.",
		"fact": "Clearing four rows at once is the move that gave the genre its nickname. Alexey Pajitnov created the first falling-block puzzle game in 1984.",
	},
	{
		"id": "orig_score_10k",
		"mode": "classic",
		"stat": "score",
		"value": 10000,
		"title": "10,000 POINTS",
		"text": "A serious classic score.",
		"fact": "Classic scoring multiplies every clear by the current level, so most points come from clears made at high speed.",
	},
	{
		"id": "orig_lines_50",
		"mode": "classic",
		"stat": "lines",
		"value": 50,
		"title": "50 LINES",
		"text": "Halfway to the speed wall.",
		"fact": "Classic levels advance every 10 lines. Level 19 is where the gravity table reaches its hardest normal speed.",
	},
	{
		"id": "orig_level_19",
		"mode": "classic",
		"stat": "level",
		"value": 19,
		"title": "THE SPEED WALL",
		"text": "Level 19 — the fastest normal tier.",
		"fact": "From level 19 the field advances two frames per row. Competitive classic play often starts at this level or higher.",
	},
	{
		"id": "orig_score_100k",
		"mode": "classic",
		"stat": "score",
		"value": 100000,
		"title": "100,000 POINTS",
		"text": "Six figures on the classic counter.",
		"fact": "The classic score display holds six digits, so 999,999 is its ceiling — players call filling it a 'max-out'.",
	},
	{
		"id": "orig_level_29",
		"mode": "classic",
		"stat": "level",
		"value": 29,
		"title": "TOP SPEED",
		"text": "Level 29 — one row per frame.",
		"fact": "At one row per frame a piece crosses the field in about a fifth of a second. Historical hardware was designed to overwhelm players here.",
	},
	{
		"id": "orig_score_999999",
		"mode": "classic",
		"stat": "score",
		"value": 999999,
		"title": "MAX-OUT",
		"text": "The classic counter is full: 999,999.",
		"fact": "999,999 is the largest value the six-digit display can show. This is a personal achievement, not a verified world record.",
	},

	# --------------------------------------------------------- CHAMPIONS
	{
		"id": "champ_first_tetris",
		"mode": "champions",
		"stat": "tetrises",
		"value": 1,
		"title": "FIRST FOUR-LINE CLEAR",
		"text": "Four lines in one drop.",
		"fact": "The four-line clear gave the genre its nickname. Tetris was created by Alexey Pajitnov in 1984.",
	},
	{
		"id": "champ_lines_100",
		"mode": "champions",
		"stat": "lines",
		"value": 100,
		"title": "100 LINES",
		"text": "A hundred rows erased.",
		"fact": "Modern Guideline games raise the level every 10 lines, with no maximum level.",
	},
	{
		"id": "champ_level_10",
		"mode": "champions",
		"stat": "level",
		"value": 10,
		"title": "LEVEL 10",
		"text": "Speed is climbing.",
		"fact": "In the Tetris Guideline, gravity accelerates continuously; good players learn to place pieces without relying on the drop.",
	},
	{
		"id": "champ_score_100k",
		"mode": "champions",
		"stat": "score",
		"value": 100000,
		"title": "100,000 POINTS",
		"text": "Six figures.",
		"fact": "Modern scoring rewards difficult clears: Tetrises, T-spins and back-to-back chains multiply your score.",
	},
	{
		"id": "champ_level_20",
		"mode": "champions",
		"stat": "level",
		"value": 20,
		"title": "LEVEL 20",
		"text": "Past the classic speed wall.",
		"fact": "Early hardware topped out around level 19. Modern games keep accelerating far beyond it.",
	},
	{
		"id": "champ_tspins_10",
		"mode": "champions",
		"stat": "tspins",
		"value": 10,
		"title": "T-SPIN MASTERY",
		"text": "Ten T-spins in one game.",
		"fact": "T-spins were discovered as an unintended consequence of the SRS rotation system and are now central to competitive play.",
	},
	{
		"id": "champ_lines_500",
		"mode": "champions",
		"stat": "lines",
		"value": 500,
		"title": "500 LINES",
		"text": "A marathon stack.",
		"fact": "Endurance play is a long tradition: high-level players maintain clean stacks for thousands of lines.",
	},
	{
		"id": "champ_level_30",
		"mode": "champions",
		"stat": "level",
		"value": 30,
		"title": "BEYOND THE SPEED WALL",
		"text": "Level 30 — past the historical limit.",
		"fact": "Historic releases became unplayable at their final speed tier by design. Modern competitive rules have no such ceiling.",
	},
	{
		"id": "champ_combo_10",
		"mode": "champions",
		"stat": "combo",
		"value": 10,
		"title": "10-COMBO",
		"text": "Ten consecutive clears.",
		"fact": "Combo chains add 50 × combo × level points and are a staple of modern competitive scoring.",
	},
	{
		"id": "champ_lines_1000",
		"mode": "champions",
		"stat": "lines",
		"value": 1000,
		"title": "1,000 LINES",
		"text": "Four digits of endurance.",
		"fact": "The Classic Tetris World Championship began in 2010, helping turn the genre's endurance play into a spectator sport.",
	},
	{
		"id": "champ_score_1m",
		"mode": "champions",
		"stat": "score",
		"value": 1000000,
		"title": "SEVEN FIGURES",
		"text": "One million points.",
		"fact": "Modern games use 64-bit score counters, so scores can keep growing past classic display limits.",
	},
	{
		"id": "champ_level_50",
		"mode": "champions",
		"stat": "level",
		"value": 50,
		"title": "LEVEL 50",
		"text": "Half a century of levels.",
		"fact": "At extreme speeds gravity approaches the frame rate. Some competitive formats use 20G, where a piece crosses the board in a single frame.",
	},
	{
		"id": "champ_tetrises_100",
		"mode": "champions",
		"stat": "tetrises",
		"value": 100,
		"title": "100 TETRISES",
		"text": "One hundred four-line clears.",
		"fact": "Back-to-back Tetrises receive a ×1.5 bonus — a cornerstone of competitive scoring.",
	},
	{
		"id": "champ_lines_10000",
		"mode": "champions",
		"stat": "lines",
		"value": 10000,
		"title": "10,000 LINES",
		"text": "An epic session.",
		"fact": "Marathon Tetris sessions are supported by modern implementations with no artificial level ceiling.",
	},
	{
		"id": "champ_level_100",
		"mode": "champions",
		"stat": "level",
		"value": 100,
		"title": "LEVEL 100",
		"text": "Gravity is at its floor.",
		"fact": "Champions Edition floors gravity at one frame per row so the stack stays playable even at level 100 and beyond.",
	},
	{
		"id": "champ_score_10m",
		"mode": "champions",
		"stat": "score",
		"value": 10000000,
		"title": "TEN MILLION",
		"text": "An enormous score.",
		"fact": "With no maximum level and 64-bit scores, Champions Edition has no built-in score ceiling.",
	},
]


## Checks a snapshot against the catalogue. Newly achieved entries are added to
## `achieved` and returned (in catalogue order).
static func check(mode: String, snapshot: Dictionary, achieved: Dictionary) -> Array:
	var out: Array = []
	for entry in ENTRIES:
		if entry["mode"] != mode:
			continue
		if achieved.has(entry["id"]):
			continue
		var value: int = int(snapshot.get(entry["stat"], 0))
		if value >= int(entry["value"]):
			achieved[entry["id"]] = true
			out.append(entry)
	return out


static func by_id(id: String) -> Dictionary:
	for entry in ENTRIES:
		if entry["id"] == id:
			return entry
	return {}


static func for_mode(mode: String) -> Array:
	var out: Array = []
	for entry in ENTRIES:
		if entry["mode"] == mode:
			out.append(entry)
	return out
