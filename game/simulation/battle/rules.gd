class_name BattleRules extends RefCounted
## Authoritative battle constants (docs/contracts/battle.md "Rules"). Integers only.

const TRACK_W := 10000
const SPACING := 450
const HALF_SPACING := 225
const MAX_COLS := 18
const SQUAD_SPEED := 140
const SOLDIER_SPEED := 200
const ARMY_CAP := 300
const GROUP_CAP := 200
const START_ALLIES := 5
const START_X := 5000
const ALLY_FRONT_Z := 0
const CONTACT_Z := 600
const MELEE_GAP := 150
const SPAWN_Z := 60000
const STRIP_SPAWN_Z := 45000
const GATE_SPEED := 50
const DESPAWN_Z := -6000
const FIRE_INTERVAL := 40
const FIRE_RANGE := 40000
const BULLET_SPEED := 1200
const HIT_RADIUS := 300
const ENEMY_MAX_SPEED := 150
const BULLET_DAMAGE := 10
const ALLY_HP := 30
const ALLY_DAMAGE := 10
const ALLY_ATTACK_INTERVAL := 30
const ENEMY_HP := 30
const ENEMY_DAMAGE := 10
const ENEMY_ATTACK_INTERVAL := 33
const WAVE_GAP := 120
const GROUP_LEAD := 480  # generated waves 0-1: groups start after the strip has a head start
const MAX_ALIVE_ENEMIES := 600  # ADR-0013: due groups wait while spawning would exceed this

const ALLY := 0
const ENEMY := 1
const OPS: Array[String] = ["add", "sub", "mul", "div"]
