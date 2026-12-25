class_name KnotRules extends RefCounted
## Every number of Roadknot Rally (docs/modes/knot.md). The rules are fixed; these values are
## starting points for the bot sweep. Lengths: 1000 units = 1 m. Time: 60 ticks = 1 s.

const BLUE: int = 0
const RED: int = 1

## Band kinds (rule 2). The first three band slots are fixed: column, garrison, guard.
const COLUMN: int = 0
const POST: int = 1
const HAUL: int = 2
const REJOIN: int = 3
const GARRISON: int = 4
const RAID: int = 5
const GUARD: int = 6
const KIND_NAMES: PackedStringArray = ["column", "post", "haul", "rejoin", "garrison", "raid", "guard"]

## Units (what one stick of a band is).
const STICK: int = 0
const GRUNT: int = 1
const BRUTE: int = 2
const UNIT_NAMES: PackedStringArray = ["stick", "grunt", "brute"]
const UNIT_HP: PackedInt32Array = [2, 2, 8]

## RoadGraph.node_kind values.
const NODE_JUNCTION: int = 0
const NODE_BLUE_CAMP: int = 1
const NODE_RED_CAMP: int = 2
const NODE_STUMP: int = 3
const NODE_SPUR: int = 4

## Gate operations (rule 4).
const OP_ADD: int = 0
const OP_SUB: int = 1
const OP_MUL: int = 2
const OP_DIV: int = 3
const OP_KEYS: PackedStringArray = ["+", "-", "x", "/"]
const OP_SIGNS: PackedStringArray = ["+", "−", "×", "÷"]
const GATE_PIPS_MAX: int = 3

## Crate states (rule 5).
const CRATE_HOME: int = 0
const CRATE_HAULED: int = 1
const CRATE_DELIVERED: int = 2

## Day phases (rule 13).
const DAY: int = 0
const DUSK: int = 1
const NIGHT: int = 2
const DAY_NAMES: PackedStringArray = ["day", "dusk", "night"]

const START_COLUMN: int = 12
const GARRISON_START: int = 4
const GARRISON_KEEP: int = 4  # a rally at the camp leaves this many behind (rule 6)
const BLUE_CAP: int = 200
## Not in the spec: a ceiling on one red band so a chain of multiply gates cannot outgrow the renderer.
const RAID_CAP: int = 300

const SPEED_COLUMN: int = 60
const SPEED_REJOIN: int = 90
const SPEED_HAUL: int = 30
const SPEED_RAID: int = 34
const SPEED_BRUTE: int = 26

const PLANT_COUNT: int = 5
const PLANT_REACH: int = 600
const POST_CAP: int = 30
const WHISTLE_GROW: int = 100
const WHISTLE_MAX: int = 10000

const POST_RANGE: int = 5000
const POST_SHOOTERS: int = 10
const POST_EVERY: int = 20
const STUMP_EVERY: int = 12
const FIRE_RANGE: int = 4500
const COLUMN_SHOOTERS: int = 8
const FIRE_EVERY: int = 30  # marching; a braced column counts its cooldown down twice as fast (15)
## A shooter with nothing in range looks again after this many ticks instead of every tick. A raid
## walks 136 units in that time, so the first shot is at most 3 ticks late; it keeps the tick cheap.
const SCAN_EVERY: int = 4

const MELEE_REACH: int = 400
const MELEE_EVERY: int = 12
const MELEE_FRONT: int = 6

const PICKUP_REACH: int = 400  # flag to crate junction, by road
const JOIN_REACH: int = 120  # a rejoin band this close to the flag folds into the column
const MERGE_REACH: int = 120  # same-kind bands this close on one road become one band

const WAVE_FIRST: int = 600
const WAVE_EVERY: int = 1200
const WAVE_BASE: int = 6
const WAVE_GROW: int = 4
const BRUTE_MOD: int = 3  # one brute on waves with k % 3 == 2
const LURE_DIST: int = 9000

const HEARTS: int = 20
## Red sticks file into an undefended camp one at a time, so a breach is a drain the player can still
## answer, not a single frame. The spec only fixes one heart per stick.
const CAMP_ENTER_EVERY: int = 6

const RED_HP: int = 120
const GUARDS: int = 10
const GUARD_REGROW: int = 300
const RAZE_EVERY: int = 30
const RAZE_FRONT: int = 12

const DAY_TICKS: int = 14400
const DUSK_TICK: int = 10800
const DUSK_WAVE_EVERY: int = 600
const NIGHT_WAVE_EVERY: int = 300

const MEDALS: Array[int] = [150, 250, 350]
const MEDAL_NAMES: PackedStringArray = ["bronze", "silver", "gold"]
const TIMELINE_MAX: int = 360
const MARKS_MAX: int = 12
const PLANT_QUEUE: int = 6  # plant presses remembered between two ticks
const STEER_MAX: int = 1000  # steer components are clamped to this, so steering dot products stay small

## The view's conga line follows the flag's walked path; this much of it is remembered.
const TRAIL_MAX: int = 16000

## Smallest road a map or fixture may contain. Melee reach is checked along one road or around one
## shared junction, which is exact only while every road is longer than two reaches.
const MIN_EDGE: int = 1000


static func day_at(tick: int) -> int:
	if tick >= DAY_TICKS:
		return NIGHT
	return DUSK if tick >= DUSK_TICK else DAY


## The tick of the wave after one that left at `t` (rules 10 and 13). A phase change pulls the next
## wave forward to the new, shorter gap, so dusk and night each open with a wave.
static func next_wave_after(t: int) -> int:
	var gap: int = WAVE_EVERY
	if t >= DAY_TICKS:
		gap = NIGHT_WAVE_EVERY
	elif t >= DUSK_TICK:
		gap = DUSK_WAVE_EVERY
	var n: int = t + gap
	if t < DUSK_TICK and n > DUSK_TICK:
		n = maxi(DUSK_TICK, t + DUSK_WAVE_EVERY)
	if t < DAY_TICKS and n > DAY_TICKS:
		n = maxi(DAY_TICKS, t + NIGHT_WAVE_EVERY)
	return n


static func wave_grunts(k: int) -> int:
	return WAVE_BASE + WAVE_GROW * k


static func wave_brutes(k: int) -> int:
	return 1 if k % BRUTE_MOD == BRUTE_MOD - 1 else 0


static func speed_of(kind: int, unit: int) -> int:
	match kind:
		COLUMN:
			return SPEED_COLUMN
		REJOIN:
			return SPEED_REJOIN
		HAUL:
			return SPEED_HAUL
		RAID:
			return SPEED_BRUTE if unit == BRUTE else SPEED_RAID
	return 0


## The count a band of `count` leaves a gate with (rule 4). `room` is how many more sticks the team
## may gain (blue cap minus blue total; pass the raid cap minus count for red).
static func gate_after(count: int, op: int, n: int, room: int) -> int:
	var after: int = count
	match op:
		OP_ADD:
			after = count + n
		OP_SUB:
			after = maxi(1, count - n)
		OP_MUL:
			after = count * n
		OP_DIV:
			after = maxi(1, count / n)
	return mini(after, count + maxi(0, room))


static func gate_label(op: int, n: int) -> String:
	return "%s%d" % [OP_SIGNS[op], n]


## m:ss for a tick count.
static func clock(tick: int) -> String:
	var secs: int = tick / 60
	return "%d:%02d" % [secs / 60, secs % 60]
