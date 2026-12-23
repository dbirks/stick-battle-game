class_name BattleRules extends RefCounted
## Authoritative battle constants (docs/contracts/battle.md "Rules"). Integers only.

const TRACK_W := 10000
const SPACING := 450
const HALF_SPACING := 225
const MAX_COLS := 18
const SQUAD_SPEED := 140
const SOLDIER_SPEED := 200
const ARMY_CAP := 1000  # v2: owner asked for more than 300 (ADR-0015)
const GROUP_CAP := 200
const START_ALLIES := 5
const START_X := 5000
const ALLY_FRONT_Z := 0
const CONTACT_Z := 600
const MELEE_GAP := 150
const SPAWN_Z := 70000
const STRIP_SPAWN_Z := 54000
const STRIP_MIN_GAP := 9000  # a strip event waits while the newest strip is above STRIP_SPAWN_Z - this
const GATE_SPEED := 90  # fixture default for march_speed (ADR-0019)
const GEN_MARCH_SPEED := 150  # ADR-0019: generated games march strips and pickups faster
const DESPAWN_Z := -6000
const FIRE_RANGE := 45000
const FIRE_ROWS := 4  # ADR-0017: only allies with slot < FIRE_ROWS * cols(allies) fire
const BULLET_SPEED := 1200
const HIT_RADIUS := 300
const ENEMY_MAX_SPEED := 150
const ALLY_HP := 30
const ALLY_DAMAGE := 10
const ALLY_ATTACK_INTERVAL := 30
const ENEMY_HP := 30
const ENEMY_DAMAGE := 10
const ENEMY_ATTACK_INTERVAL := 33
const WAVE_GAP := 50  # ADR-0019 (was 90)
const GROUP_LEAD := 100  # ADR-0019 (was 240)  # generated waves 0-1: groups start after the strip has a head start
const MAX_ALIVE_ENEMIES := 600  # ADR-0013: due groups wait while spawning would exceed this

const ALLY := 0
const ENEMY := 1
const OPS: Array[String] = ["add", "sub", "mul", "div"]

## Enemy kinds (ADR-0016), indexed by kind. Grunt stats equal ENEMY_HP/DAMAGE/ATTACK_INTERVAL.
const GRUNT := 0
const BRUTE := 1
const GIANT := 2
const BOSS := 3
const KIND_NAMES: Array[String] = ["grunt", "brute", "giant", "boss"]
const KIND_HP: Array[int] = [30, 300, 1000, 3000]
const KIND_DAMAGE: Array[int] = [10, 30, 60, 100]
const KIND_INTERVAL: Array[int] = [33, 45, 60, 60]
const KIND_SIZE: Array[int] = [1, 2, 3, 4]  # formation spacing and view scale multiplier
const KIND_RADIUS: Array[int] = [0, 300, 600, 900]  # extra bullet hit radius
const KIND_SPEED: Array[int] = [0, 130, 110, 100]  # ADR-0019 (was 110, 90, 80)  # generated big groups' speed (grunts draw theirs)
## Most soldiers in one group of each kind, so a group of big enemies always fits on the track
## (independent review 2026-12-20: a 200-brute group stood off the track, out of bullet reach).
const KIND_GROUP_CAP: Array[int] = [200, 48, 12, 4]

## Weapons (ADR-0016), indexed by weapon: fire interval, bullets per shot, x step between them, damage.
const RIFLE := 0
const RAPID := 1
const SPREAD := 2
const HEAVY := 3
const WEAPON_NAMES: Array[String] = ["rifle", "rapid", "spread", "heavy"]
const WEAPON_INTERVAL: Array[int] = [40, 16, 40, 60]
const WEAPON_BULLETS: Array[int] = [1, 1, 3, 1]
const WEAPON_SPREAD_DX: Array[int] = [0, 0, 400, 0]
const WEAPON_DAMAGE: Array[int] = [10, 10, 10, 40]
const WEAPON_TICKS := 900  # a pickup's weapon lasts this long, then the army returns to the rifle
const PICKUP_W := 2400
## ADR-0020: difficulty follows the wave and the player's army, so a capped army can't coast.
const HP_GROWTH_PCT := 15  # enemy hp = KIND_HP * (100 + HP_GROWTH_PCT * max(wave - 1, 0)) / 100
const ARMY_BUDGET_DIV := 8  # generated grunt budget += allies * (1 + wave) / ARMY_BUDGET_DIV
const SUB_ARMY_DIV := 4  # a generated sub panel's n += allies / SUB_ARMY_DIV
const MUL3_WAVE := 4  # x3 panels appear from this wave (0-based); before it every mul is x2

static func kind_hp(kind: int, wave: int) -> int:
	return KIND_HP[kind] * (100 + HP_GROWTH_PCT * maxi(wave - 1, 0)) / 100  # pickup lane width in x
const ENEMY_GATE_NONE := 2147483647  # Troops.gate for an enemy that has crossed no strip
