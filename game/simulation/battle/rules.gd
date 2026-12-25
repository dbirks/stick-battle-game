class_name BattleRules extends RefCounted
## Authoritative battle constants (docs/contracts/battle.md "Rules"). Integers only.

const TRACK_W := 10000
const SPACING := 450
const HALF_SPACING := 225
const MAX_COLS := 14  # ADR-0021 (was 18): a full army can still steer and dodge
const SQUAD_SPEED := 185  # ADR-0021 (was 140)
const SOLDIER_SPEED := 250  # ADR-0021 (was 200)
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
const ENEMY_MAX_SPEED := 320  # ADR-0021 (was 150): blitz enemies outpace the road; inside the bullet sweep
const ALLY_HP := 30
const ALLY_DAMAGE := 10
const ALLY_ATTACK_INTERVAL := 30
const ENEMY_HP := 30
const ENEMY_DAMAGE := 10
const ENEMY_ATTACK_INTERVAL := 33
const WAVE_GAP := 30  # ADR-0021 (ADR-0019: 50, before: 90)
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
const GUNNER := 4  # ADR-0021: stands off at GUNNER_STAND_Z and fires shells
const SHIELD := 5  # ADR-0023: rifle-class bullets do half damage (WEAPON_SHIELD_PCT)
const BOMBER := 6  # ADR-0023: charges the army, never evades, explodes on contact
const KIND_NAMES: Array[String] = ["grunt", "brute", "giant", "boss", "gunner", "shield", "bomber"]
const KIND_HP: Array[int] = [30, 300, 1000, 3000, 240, 90, 50]
const KIND_DAMAGE: Array[int] = [10, 30, 60, 100, 10, 15, 0]
const KIND_INTERVAL: Array[int] = [33, 45, 60, 60, 45, 40, 33]
const KIND_SIZE: Array[int] = [1, 2, 3, 4, 2, 2, 2]  # formation spacing and view scale multiplier
const KIND_RADIUS: Array[int] = [0, 300, 600, 900, 300, 250, 250]  # extra bullet hit radius
const KIND_SPEED: Array[int] = [0, 130, 110, 100, 140, 120, 160]  # ADR-0019 (was 110, 90, 80)  # generated big groups' speed (grunts draw theirs)
## Most soldiers in one group of each kind, so a group of big enemies always fits on the track
## (independent review 2026-12-20: a 200-brute group stood off the track, out of bullet reach).
const KIND_GROUP_CAP: Array[int] = [200, 48, 12, 4, 4, 16, 6]

## Weapons (ADR-0016), indexed by weapon: fire interval, bullets per shot, x step between them, damage.
const RIFLE := 0
const RAPID := 1
const SPREAD := 2
const HEAVY := 3
const LASER := 4  # ADR-0023: pierces
const ROCKET := 5  # ADR-0023: splash
const WEAPON_NAMES: Array[String] = ["rifle", "rapid", "spread", "heavy", "laser", "rocket"]
const WEAPON_INTERVAL: Array[int] = [40, 16, 40, 60, 32, 72]
const WEAPON_BULLETS: Array[int] = [1, 1, 3, 1, 1, 1]
const WEAPON_SPREAD_DX: Array[int] = [0, 0, 400, 0, 0, 0]
const WEAPON_DAMAGE: Array[int] = [10, 10, 10, 40, 12, 35]
## ADR-0023 shield armor: percent of bullet damage a shield soldier takes, per weapon (heavy, laser and
## rocket punch through; the rest half). Bullets carry their weapon's percent as `armor`.
## 0 means the default half (so rifle bullets keep the plain canonical row).
const WEAPON_SHIELD_PCT: Array[int] = [0, 0, 0, 100, 100, 100]
const WEAPON_PIERCE: Array[int] = [0, 0, 0, 0, 3, 0]  # extra soldiers a bullet hits after the first
const WEAPON_SPLASH: Array[int] = [0, 0, 0, 0, 0, 20]  # damage to the hit group's soldiers within SPLASH_R
const SPLASH_R := 950
const BOMB_CHAIN_R := 900
const BOMB_CHAIN_DMG := 60
## ADR-0023 bomber blast: each living bomber reaching CONTACT_Z hits allies with |x - its x| <= BOMB_R
## and z >= ALLY_FRONT_Z - BOMB_DEPTH for BOMB_DMG, then dies. Unengaged bombers steer toward squad_x.
const BOMB_R := 650
const BOMB_DEPTH := 1350
const BOMB_DMG := 30
const BOMBER_STEER := 50
const WEAPON_TICKS := 900  # a pickup's weapon lasts this long, then the army returns to the rifle
const PICKUP_W := 2400  # pickup lane width in x
## ADR-0020: difficulty follows the wave and the player's army, so a capped army can't coast.
const HP_GROWTH_PCT := 10  # enemy hp = KIND_HP * (100 + HP_GROWTH_PCT * max(wave - 1, 0)) / 100
const ARMY_BUDGET_DIV := 8  # generated grunt budget += allies * (1 + wave) / ARMY_BUDGET_DIV
const ARMY_BUDGET_WAVES := 5  # ADR-0022: the army term stops growing after this wave (no wave-9 wall)
const SUB_ARMY_DIV := 4  # a generated sub panel's n += allies / SUB_ARMY_DIV
const MUL3_WAVE := 4  # x3 panels appear from this wave (0-based); before it every mul is x2

## ADR-0021 blitz rules. Gunners and their shells.
const GUNNER_STAND_Z := 22000  # a gunner group stops here and never engages
const GUNNER_DRIFT := 20  # max x step per tick toward its post while standing
const GUNNER_OFFSET := 2200  # a standing gunner's post: squad_x +/- this, on its own side (review: don't walk into the rifles)
const GUNNER_INTERVAL := 180  # a standing gunner aims when (tick + id * 7) % GUNNER_INTERVAL == 0
const MAX_SHELLS := 8
const SHELL_FUSE := 30  # aiming ticks: the lane is shown, the shell has not launched
const SHELL_SPEED := 260
const BLAST_R := 480  # |ally.x - shell.x| <= BLAST_R ...
const BLAST_DEPTH := 900  # ... and ally.z >= ALLY_FRONT_Z - BLAST_DEPTH takes SHELL_DMG
const SHELL_DMG := 30
## Escalating march (generated waves of a blitz game): min(MARCH_START + MARCH_RAMP * wave, MARCH_MAX).
const MARCH_START := 150
const MARCH_RAMP := 10
const MARCH_MAX := 250
## A generated group's speed is march_speed + its kind's relative speed (grunts draw 30 + rng % 26).
const KIND_REL_SPEED: Array[int] = [30, 20, 15, 10, 25, 20, 65]
## Evasion: an unengaged non-gunner group in (TRACK_STOP_Z, TRACK_START_Z] inside the army's fire
## lanes slides out of them by at most KIND_TRACK_SPEED per tick (EVADE_MARGIN beyond both half-widths).
const EVADE_MARGIN := 600
## An engaged blitz group closes toward squad_x by at most this per tick, so a horde that evaded
## to the side fights in front of the guns instead of grinding in melee out of every fire lane.
const CLOSE_SPEED := 120  # ADR-0022 review (was 60): clashing armies meet face to face fast
const TRACK_START_Z := 56000
const TRACK_STOP_Z := 4000
const KIND_TRACK_SPEED: Array[int] = [38, 22, 12, 0, 0, 0, 0]
## Streak and FRENZY.
const FRENZY_STREAK := 4
const FRENZY_TICKS := 240
const FRENZY_SQUAD_SPEED := 250

## ADR-0022 Crossroads (blitz only). Clash: while a group is engaged every soldier of both sides
## pushes. Per tick each ally adds CLASH_ALLY centi-hp to the ally pool (x3/2 in FRENZY), each engaged
## enemy soldier adds KIND_CLASH[kind]; pools kill the other side front-first (slot order).
const CLASH_ALLY := 30
const KIND_CLASH: Array[int] = [10, 50, 120, 400, 0, 18, 0]
## Forks: once a forks game's wave has spawned every event, the fork for the next wave spawns at
## STRIP_SPAWN_Z (spaced like a strip); the next wave starts only after the army has crossed it.
const FORK_FROM_WAVE := 1  # the first wave that has a route (its fork spawns during wave FORK_FROM_WAVE - 1)
const FORK_THREE_WAVE := 4  # three routes from this wave (0-based), two before
const SAFE := 0
const RICH := 1
const ARMORY := 2
const AMBUSH := 3
const BOUNTY := 4
const ROUTE_NAMES: Array[String] = ["safe", "rich", "armory", "ambush", "bounty"]
const ROUTE_BUDGET_PCT: Array[int] = [65, 125, 75, 145, 70]
const BOUNTY_ALLIES := 25  # a BOUNTY target pays max(BOUNTY_ALLIES, allies / 3) recruits and FRENZY
const ARMORY_WEAPON_TICKS := 1800  # the ARMORY pickup lasts twice as long (carries into the next wave)

## ADR-0023 feel. Flowing columns: lateral step max(FLOW_MIN, SOLDIER_SPEED - row * FLOW_DROP) in blitz.
const FLOW_MIN := 130
const FLOW_DROP := 8
## Branch roads: entered at the fork crossing, BRANCH_LEN long (moves with the road); the army squeezes to
## (TRACK_W / k - BRANCH_MARGIN) / SPACING + 1 columns and stays inside its branch.
const BRANCH_LEN := 75000  # long enough that the wave's first gates and pickups meet the army on its branch
const BRANCH_REJOIN_GAP := 8000  # a branch always rejoins this far before the next fork
const BRANCH_STRIP_SLACK := 2000  # a strip/pickup is built on the branch road when it arrives this far before the rejoin
const BRANCH_MARGIN := 200  # slack between the squeezed formation and its branch road's edges
const BRANCH_MEDIAN_W := 1200  # the grass median between two branch roads (no soldier stands on it)
const BRANCH_COL_SPACING := 300  # column spacing in a branch (shoulder to shoulder)
## Blitz ally rows compress so a big army stays about MAX_ARMY_DEPTH deep (row spacing never below ROW_SP_MIN).
const MAX_ARMY_DEPTH := 13500
const ROW_SP_MIN := 160

static func kind_hp(kind: int, wave: int) -> int:
	return KIND_HP[kind] * (100 + HP_GROWTH_PCT * maxi(wave - 1, 0)) / 100
const ENEMY_GATE_NONE := 2147483647  # Troops.gate for an enemy that has crossed no strip
