class_name TrekRules extends RefCounted
## Switchback Hunt numbers (docs/modes/trek.md). The rules live in the sim files; every number
## that a bot sweep may tune lives here. Lengths: 1000 units = 1 m. Time: 60 ticks = 1 s.

const TICKS_PER_S: int = 60

const BLUE: int = 0
const RED: int = 1

## Column roles. Ids 0, 1 and 2 are always the player, the hunter and the Beacon garrison.
const PLAYER: int = 0
const HUNTER: int = 1
const GARRISON: int = 2
const PATROL: int = 3
const PICKET: int = 4
const ROLE_NAMES: PackedStringArray = ["player", "hunter", "garrison", "patrol", "picket"]
const COL_PLAYER: int = 0
const COL_HUNTER: int = 1
const COL_GARRISON: int = 2

## Junction kinds (RoadGraph.node_kind).
const PLAIN: int = 0
const CAMP: int = 1
const BEACON: int = 2
const RING: int = 3
const PATCH: int = 4
const KIND_NAMES: PackedStringArray = ["plain", "camp", "beacon", "ring", "patch"]

## Gate operations.
const ADD: int = 0
const SUB: int = 1
const MUL: int = 2
const DIV: int = 3
const OP_NAMES: PackedStringArray = ["add", "sub", "mul", "div"]
const OP_SIGNS: PackedStringArray = ["+", "−", "×", "÷"]

## Soldier kinds in `kill` events.
const GRUNT: int = 0
const BRUTE: int = 1
const GRUNT_HP: int = 3
const BRUTE_HP: int = 12

# Rule 1: the map.
const MAP_W: int = 12000
const ROWS: int = 12
const ROW_GAP_MIN: int = 4500
const ROW_GAP_MAX: int = 6500
const JITTER_X: int = 600
const JITTER_Z: int = 250
## cos^2(35 degrees) * 10000: two trails at one junction must be at least this far apart in angle.
const FORK_COS2_E4: int = 6710
const ROPE_BRIDGES: int = 2
const WATCH_RINGS: int = 3
const RECRUIT_PATCHES: int = 3
const PATROLS_MIN: int = 2
const PATROLS_MAX: int = 3
## A rope bridge keeps this far from the junctions of the row it skips.
const ROPE_CLEARANCE: int = 1500
const GEN_ATTEMPTS: int = 400

# Rule 2: columns.
const START_ARMY: int = 12
const ARMY_CAP: int = 150
const RED_CAP: int = 999
const PLAYER_SPEED: int = 40
const TRAIL_LEN: int = 64
## The selected branch glows from this far before a junction.
const GLOW_DIST: int = 2500

# Rule 3: gates.
const GATE_ADD_MIN: int = 5
const GATE_ADD_MAX: int = 40
const GATE_SUB_MIN: int = 5
const GATE_SUB_MAX: int = 20
const GATE_STEP: int = 5
## Out of 6 row-to-row edges, this many carry an arch.
const GATE_DENSITY_6: int = 5
## Division only shows up from this fraction (per mille) of the way up, so it reads as a new threat.
const DIV_FROM_PM: int = 500

# Rule 4: the hunter.
const HUNTER_START_TICK: int = 600
const HUNTER_START: int = 30
const HUNTER_STAGE_ADD: int = 15
const HUNTER_SPEED: int = 34
const HUNTER_GROW_TICKS: int = 180

# Rule 5: patrols.
const PATROL_MIN: int = 4
const PATROL_MAX: int = 16
const PATROL_SPEED: int = 20
## Patrols turn this far short of a junction; less than MELEE_REACH so they still fight what stands on it.
const PATROL_MARGIN: int = 300
## Patrols and bridges start this many rows up, so the first seconds teach marching and gates only.
const PATROL_FROM_ROW: int = 2
const ROPE_FROM_ROW: int = 3

# Rule 6: fire.
const FIRE_GUNS: int = 6
const FIRE_RANGE: int = 9000
const PICKET_RANGE: int = 7000
const FIRE_PERIOD_MARCH: int = 60
const FIRE_PERIOD_BRACED: int = 20
## Charge needed for one volley; a column gains FIRE_CHARGE / period per tick, so lifting for a
## single tick cannot buy a braced volley.
const FIRE_CHARGE: int = 3600

# Rule 7: melee.
const MELEE_REACH: int = 500
const MELEE_PERIOD: int = 12
## One melee hit: kills a grunt or a blue soldier, a quarter of a brute.
const MELEE_HIT: int = 3

# Rules 9 and 10: recruit patches and pickets.
const PATCH_REACH: int = 600
const PATCH_SIZE: int = 14
const PLUCK_PERIOD: int = 12
const PLANT_REACH: int = 600
const PLANT_MIN_ARMY: int = 8
const PICKET_SIZE: int = 6

# Rules 11 and 12: the Beacon, stages and score.
const BEACON_PRICE: int = 44
const BEACON_STAGE_ADD: int = 20
const BEACON_BRUTES: int = 2
## A brute counts this much toward the printed Beacon price (40 grunts + 2 brutes = 44).
const BRUTE_PRICE: int = 2
const STAGE_SCORE: int = 500
const SURVIVOR_SCORE: int = 10
const PAR_SECONDS: int = 150
const MEDALS: Array[int] = [400, 900, 1600]
const TIMELINE_MAX: int = 360
const MAX_STAGE: int = 40


static func apply_op(op: int, n: int, count: int, cap: int) -> int:
	var out: int = count
	match op:
		ADD:
			out = count + n
		SUB:
			out = maxi(1, count - n)
		MUL:
			out = count * n
		DIV:
			out = maxi(1, count / n)
	return clampi(out, 1, cap)


static func hunter_start_count(stage: int) -> int:
	return mini(RED_CAP, HUNTER_START + HUNTER_STAGE_ADD * stage)


static func beacon_price(stage: int) -> int:
	return BEACON_PRICE + BEACON_STAGE_ADD * stage


static func beacon_brutes(stage: int) -> int:
	return BEACON_BRUTES + stage


static func beacon_grunts(stage: int) -> int:
	return maxi(0, beacon_price(stage) - BRUTE_PRICE * beacon_brutes(stage))


static func rows_for(stage: int) -> int:
	return ROWS + stage


## "1:42" for a tick count.
static func clock(ticks: int) -> String:
	var s: int = ticks / TICKS_PER_S
	return "%d:%02d" % [s / 60, s % 60]


static func ordinal(n: int) -> String:
	const WORDS: PackedStringArray = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh",
		"eighth", "ninth", "tenth", "eleventh", "twelfth"]
	if n >= 1 and n <= WORDS.size():
		return WORDS[n - 1]
	return "%dth" % n


static func gate_text(op: int, n: int) -> String:
	return "%s%d" % [OP_SIGNS[op], n]
