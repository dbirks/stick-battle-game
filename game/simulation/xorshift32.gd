class_name Xorshift32 extends RefCounted
## Deterministic xorshift32 PRNG per docs/contracts/poc.md.
## State is an int masked to 32 bits; seed 0 maps to 0x9E3779B9.

const MASK := 0xFFFFFFFF
const ZERO_SEED_MAP := 0x9E3779B9

var state: int

func _init(seed: int) -> void:
	state = seed & MASK
	if state == 0:
		state = ZERO_SEED_MAP

func next() -> int:
	state = (state ^ (state << 13)) & MASK
	state = (state ^ (state >> 17)) & MASK
	state = (state ^ (state << 5)) & MASK
	return state
