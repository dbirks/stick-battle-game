class_name Troops extends RefCounted
## Struct-of-arrays soldiers of one army: the allies, or one enemy group (ADR-0015).
## Index order is slot order. Column i of every array is one soldier.
## canonical row(i) is [id, x, z, hp, cd, slot, foe, kind, gate] (schema 4).
## kind: enemy kind (BattleRules.GRUNT for allies). gate: the last strip this soldier crossed
## (ADR-0014): allies start at 0 and cross strips in increasing id order; enemies start at
## BattleRules.ENEMY_GATE_NONE and cross in decreasing id order.

var team: int
var group_id: int
var id: PackedInt32Array = PackedInt32Array()
var x: PackedInt32Array = PackedInt32Array()
var z: PackedInt32Array = PackedInt32Array()
var hp: PackedInt32Array = PackedInt32Array()
var cd: PackedInt32Array = PackedInt32Array()
var slot: PackedInt32Array = PackedInt32Array()
var tx: PackedInt32Array = PackedInt32Array()
var tz: PackedInt32Array = PackedInt32Array()
var foe: PackedInt32Array = PackedInt32Array()
var kind: PackedInt32Array = PackedInt32Array()
var gate: PackedInt32Array = PackedInt32Array()
## Not state: bumped whenever soldiers are added or removed (or melee overrides a target), so
## Formation.assign_slots can skip an unchanged ally layout. layout_key is its last input.
var layout_ver: int = 0
var layout_key: PackedInt32Array = PackedInt32Array()

func _init(p_team: int = BattleRules.ALLY, p_group_id: int = -1) -> void:
	team = p_team
	group_id = p_group_id

func size() -> int:
	return id.size()

func is_empty() -> bool:
	return id.is_empty()

## Appends a soldier at (p_x, p_z) with target = position, cd 0, no foe, slot = its index.
## gate defaults to "no strip crossed" for the team; kind defaults to grunt.
func add(p_id: int, p_x: int, p_z: int, p_hp: int, p_kind: int = BattleRules.GRUNT, p_gate: int = -1) -> int:
	var i: int = id.size()
	layout_ver += 1
	id.append(p_id)
	x.append(p_x)
	z.append(p_z)
	hp.append(p_hp)
	cd.append(0)
	slot.append(i)
	tx.append(p_x)
	tz.append(p_z)
	foe.append(-1)
	kind.append(p_kind)
	if p_gate == -1:
		p_gate = 0 if team == BattleRules.ALLY else BattleRules.ENEMY_GATE_NONE
	gate.append(p_gate)
	return i

## Drops soldiers from the end until n remain.
func truncate(n: int) -> void:
	if n < id.size():
		_resize_all(n)

## Keeps soldier i when keep[i] != 0, in order.
func compact(keep: PackedByteArray) -> void:
	var w: int = 0
	var n: int = id.size()
	for r: int in n:
		if keep[r] == 0:
			continue
		if w != r:
			id[w] = id[r]; x[w] = x[r]; z[w] = z[r]; hp[w] = hp[r]; cd[w] = cd[r]
			slot[w] = slot[r]; tx[w] = tx[r]; tz[w] = tz[r]; foe[w] = foe[r]
			kind[w] = kind[r]; gate[w] = gate[r]
		w += 1
	_resize_all(w)

## ADR-0023 stable spots (column-wise; slot = index, column = index % cols): drops soldier i when
## keep[i] == 0. Each column's survivors close up forward in order (only the soldiers behind a death step
## one row up; nobody slides sideways); then columns longer than the new layout gives their back-most
## soldiers to the short columns' tails, from the back. Returns old index -> new index (-1 gone).
func compact_cols(keep: PackedByteArray, cols: int) -> PackedInt32Array:
	var n0: int = id.size()
	var remap := PackedInt32Array()
	remap.resize(n0)
	remap.fill(-1)
	var c: int = maxi(1, cols)
	var lists: Array[PackedInt32Array] = []
	lists.resize(c)
	for k: int in c:
		lists[k] = PackedInt32Array()
	var m: int = 0
	for r: int in n0:
		if keep[r] != 0:
			lists[r % c].append(r)
			m += 1
	var q: int = m / c
	var rem: int = m % c
	# Donors: soldiers beyond their column's target length, back-most first.
	var spare: Array[int] = []
	for k: int in c:
		var want: int = q + (1 if k < rem else 0)
		var lk: PackedInt32Array = lists[k]
		while lk.size() > want:
			spare.append(lk[lk.size() - 1])
			lk.resize(lk.size() - 1)
		lists[k] = lk
	spare.sort()
	spare.reverse()  # back-most (highest old index) first
	var si: int = 0
	for k: int in c:
		var want2: int = q + (1 if k < rem else 0)
		var lk2: PackedInt32Array = lists[k]
		while lk2.size() < want2:
			lk2.append(spare[si])
			si += 1
		lists[k] = lk2
	var order := PackedInt32Array()
	order.resize(m)
	for k: int in c:
		var lk3: PackedInt32Array = lists[k]
		for rr: int in lk3.size():
			order[rr * c + k] = lk3[rr]
	_reorder(order)
	for ni: int in m:
		remap[order[ni]] = ni
	return remap

## Rewrites the columns so new index ni holds old soldier order[ni], then drops the rest. order[ni] >= ni
## always holds for compact_cols (soldiers only move to lower indices), so this copies in place, ascending,
## and touches only the soldiers that move.
func _reorder(order: PackedInt32Array) -> void:
	var m: int = order.size()
	for ni: int in m:
		var src: int = order[ni]
		if src == ni:
			continue
		id[ni] = id[src]; x[ni] = x[src]; z[ni] = z[src]; hp[ni] = hp[src]; cd[ni] = cd[src]
		slot[ni] = slot[src]; tx[ni] = tx[src]; tz[ni] = tz[src]; foe[ni] = foe[src]
		kind[ni] = kind[src]; gate[ni] = gate[src]
	_resize_all(m)

## Index of the soldier with this id, or -1. Linear; for tests and rare lookups.
func index_of(p_id: int) -> int:
	return id.find(p_id)

func any_dead() -> bool:
	for v: int in hp:
		if v <= 0:
			return true
	return false

func row(i: int) -> Array:
	return [id[i], x[i], z[i], hp[i], cd[i], slot[i], foe[i], kind[i], gate[i]]

func rows() -> Array:
	var out: Array = []
	for i: int in id.size():
		out.append(row(i))
	return out

func _resize_all(n: int) -> void:
	layout_ver += 1
	id.resize(n); x.resize(n); z.resize(n); hp.resize(n); cd.resize(n)
	slot.resize(n); tx.resize(n); tz.resize(n); foe.resize(n); kind.resize(n); gate.resize(n)
