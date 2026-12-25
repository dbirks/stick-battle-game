class_name TugRules extends RefCounted
## Tug of Gates constants (docs/modes/tug.md). Integers only: 1000 units = 1 m, 60 ticks = 1 s.
## The rules are fixed; every number here is a starting value the batch may tune.

const SCHEMA: int = 1
const TICKS_PER_SECOND: int = 60
const NEVER: int = 1 << 30

const BLUE: int = 0
const RED: int = 1
const TEAM_NAMES: Array[String] = ["blue", "red"]

## Rule 1: the field. A position is measured along a lane from the blue base (0) to the red base.
const LANES: int = 3
const LANE_LEN: int = 12000
const GATE_POS: int = 6000
const LANE_NAMES: Array[String] = ["left", "middle", "right"]

## Rule 2: squads.
const MARCH: int = 20
const LANE_CAP: int = 120  # soldiers of one team in one lane, forming squad excluded
const MAX_SQUADS: int = 96  # a bound on state, far above what launches can produce

## The thumb: reserve pen and forming squad.
const RESERVE_CAP: int = 40
const START_RESERVE: int = 12
const MUSTER_TICKS: int = 20
const FORM_START: int = 5
const FORM_GROW_TICKS: int = 2
const MAX_PENDING: int = 8  # commands kept between two steps; a gesture never needs more than 2

## Rule 3: fire and melee. Only the lead squad of a team in a lane fights (the 8-wide front).
const SOLDIER_HP: int = 30
const FIRE_RANGE: int = 2500
const FIRE_WIDTH: int = 8
const FIRE_DAMAGE: int = 10
const FIRE_PERIOD: int = 30
const MELEE_RANGE: int = 300
const MELEE_WIDTH: int = 8
const MELEE_DAMAGE: int = 15
const MELEE_PERIOD: int = 30

## Rule 4: a lone squad moves the front only once it is past this distance from its own base, so
## launching into an empty lane does not hand the launcher's half to the enemy. 0 is the fully
## literal "the lead squad's position against an empty lane".
const LONE_FRONT_MIN: int = 6000

## Rule 5: gates.
const OP_ADD: int = 0
const OP_MUL: int = 1
const OP_SUB: int = 2
const OP_DIV: int = 3
const OP_NAMES: Array[String] = ["add", "mul", "sub", "div"]
const OP_SIGNS: Array[String] = ["+", "×", "−", "÷"]
const GATE_CHARGES: int = 3
const GATE_LIFE: int = 900
const GATE_PREVIEW: int = 120
const ADD_MIN: int = 6
const ADD_MAX: int = 14
const SUB_MIN: int = 4
const SUB_MAX: int = 10
const MUL_N: int = 2
const MUL_BIG_N: int = 3
const MUL_BIG_RUNG: int = 3
const MUL_BIG_PCT: int = 34  # share of mul gates that are x3 from MUL_BIG_RUNG on
const DIV_N: int = 2
## Rule 12 pacing: the opening gates are +, x and - ; the first "÷" can only roll from here on.
const DIV_FROM_TICK: int = 1800

## Rule 6: walls. A squad standing at the enemy end with no enemy squad in fire range sends one
## soldier through the wall every BREACH_TICKS (1 would be the whole squad almost at once).
const WALL_HP: int = 30
const BREACH_TICKS: int = 12

## Rule 7: comebacks.
const HOME_THIRD: int = 4000
const HOME_STEP: int = 2
const BANNER_LOSSES: int = 30
const BANNER_HP_MULT: int = 2

## Rule 8: clock.
const REGULATION_TICKS: int = 150 * TICKS_PER_SECOND
const HARD_STOP_TICKS: int = 240 * TICKS_PER_SECOND
const FLOOD_MULT: int = 2

## Rule 10: ladder and score.
const MAX_RUNG: int = 99
const SCORE_PER_RUNG: int = 300
const SCORE_PER_WALL: int = 5
const MEDAL_THRESHOLDS: Array[int] = [300, 900, 1500]
const MEDAL_NAMES: Array[String] = ["bronze", "silver", "gold"]

## Squad flags.
const FLAG_BANNER: int = 1
const FLAG_GATED: int = 2

## What a squad did this tick (view only).
const MODE_MARCH: int = 0
const MODE_FIRE: int = 1
const MODE_MELEE: int = 2
const MODE_SIEGE: int = 3

## Rule 9: the red commander. Tables are indexed by personality (rung, capped at KIND_MIRROR).
const KIND_RECRUIT: int = 0
const KIND_RUSHER: int = 1
const KIND_HOARDER: int = 2
const KIND_HOG: int = 3
const KIND_MIRROR: int = 4
const COMMANDER_NAMES: Array[String] = ["Recruit", "Rusher", "Hoarder", "Gate Hog", "Mirror"]
const MIRROR_BONUS_PCT: int = 10  # muster per rung above KIND_MIRROR
## Offence: squad size drawn from MIN..MAX once the reserve holds MAX; then a pause of MIN..MAX ticks.
const CMD_SIZE_MIN: Array[int] = [5, 5, 30, 10, 5]
const CMD_SIZE_MAX: Array[int] = [8, 6, 30, 10, 40]
const CMD_PAUSE_MIN: Array[int] = [100, 0, 0, 0, 0]
const CMD_PAUSE_MAX: Array[int] = [220, 12, 0, 10, 0]
## Defence: a blue lead at or past LINE with red holding under PCT% of blue's count in that lane is
## answered, as long as the reserve holds DEFEND_MIN or blue is within URGENT_DIST of the wall.
const CMD_DEFEND_LINE: Array[int] = [9000, 7000, 8000, 6500, 6000]
const CMD_DEFEND_PCT: Array[int] = [60, 100, 100, 110, 120]
const CMD_DEFEND_MIN: int = 3
const CMD_URGENT_DIST: int = 2600
const HOG_BANK: int = 24  # Gate Hog banks this much before walking into a "×"
const HOG_PUSH: int = 10  # its squad when no good gate is on offer
const MIRROR_MARGIN: int = 2


static func enemy(team: int) -> int:
	return RED - team


## The lane mouth of a team: where its squads enter.
static func mouth(team: int) -> int:
	return 0 if team == BLUE else LANE_LEN


## How far along the lane a position is for a team, measured from its own base.
static func advance(team: int, pos: int) -> int:
	return pos if team == BLUE else LANE_LEN - pos


static func op_label(op: int, n: int) -> String:
	if op < 0 or op >= OP_SIGNS.size():
		return ""
	return OP_SIGNS[op] + str(n)


static func op_name(op: int) -> String:
	if op < 0 or op >= OP_NAMES.size():
		return ""
	return OP_NAMES[op]


static func is_good(op: int) -> bool:
	return op == OP_ADD or op == OP_MUL


## Personality of a rung: 0..3 by rung, Mirror from 4 on.
static func kind_of(rung: int) -> int:
	return clampi(rung, 0, KIND_MIRROR)


## "Mirror", then "Mirror II", "Mirror III"... so each rung of the ladder has its own name.
static func commander_name(rung: int) -> String:
	if rung <= KIND_MIRROR:
		return COMMANDER_NAMES[maxi(rung, 0)]
	return "Mirror " + _roman(rung - KIND_MIRROR + 1)


## Red's muster bonus in percent at a rung (rule 9: +10% per rung above 4).
static func muster_bonus_pct(rung: int) -> int:
	return MIRROR_BONUS_PCT * maxi(0, rung - KIND_MIRROR)


## "2:31" from a tick count.
static func clock(ticks: int) -> String:
	var seconds: int = maxi(ticks, 0) / TICKS_PER_SECOND
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func _roman(n: int) -> String:
	var out: String = ""
	var left: int = clampi(n, 1, 399)
	var values: Array[int] = [100, 90, 50, 40, 10, 9, 5, 4, 1]
	var marks: Array[String] = ["C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"]
	for i: int in values.size():
		while left >= values[i]:
			out += marks[i]
			left -= values[i]
	return out
