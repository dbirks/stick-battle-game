class_name Fire extends RefCounted
## Worker `v2-fire`: ally auto-fire, bullets, hits (contract "Fire (always firing, v2)").
## Struct-of-arrays (ADR-0015): allies are a Troops, bullets a Shots. Weapon params come
## from BattleRules' WEAPON_* tables; hits use HIT_RADIUS + KIND_RADIUS per target soldier.

const X_BUCKET_SIZE: int = BattleRules.HIT_RADIUS * 2 + 1
## _first_hit packs (group index, soldier index) into one int; -1 means no hit.
const GROUP_SHIFT: int = 20
const GROUP_MASK: int = (1 << GROUP_SHIFT) - 1

static func update(state: BattleState) -> void:
	# Weapon timer first (contract "Fire"): the army fires with the weapon it has left.
	if state.weapon_ticks > 0:
		state.weapon_ticks -= 1
		if state.weapon_ticks == 0:
			state.weapon = BattleRules.RIFLE
	_fire_allies(state)
	if state.bullets.is_empty():
		return
	var shots: Shots = state.bullets
	# Contract keeps bullets in id order; hand-built fixtures may not. Process in id order.
	if not _ids_ordered(shots.id):
		_reorder_by_id(shots)
	var bn: int = shots.size()
	# Per-group bounding boxes (widened by the kind radius), x-bucket index lists, and one
	# local hp column per group, so hits within this tick are visible to later bullets
	# without copying the column on every hit.
	var zs: PackedInt32Array = shots.z
	var bucket_indexes: Array[Dictionary] = []
	var bounds: Array[PackedInt32Array] = []
	var hp_locals: Array[PackedInt32Array] = []
	var hp_dirty: Array[bool] = []
	for g: EnemyGroup in state.groups:
		var data: Array = _group_data(g.soldiers, zs, bn, g.kind)
		bucket_indexes.append(data[0])
		bounds.append(data[1])
		hp_locals.append(g.soldiers.hp.duplicate())
		hp_dirty.append(false)
	# Bullet movement and hits, in id order.
	var bz: PackedInt32Array = shots.z
	var bz0: PackedInt32Array = shots.z0
	var bx: PackedInt32Array = shots.x
	var bid: PackedInt32Array = shots.id
	var bdmg: PackedInt32Array = shots.dmg
	var keep := PackedByteArray()
	keep.resize(bn)
	var kept: int = 0
	for i: int in range(bn):
		var z_before: int = bz[i]
		var z_after: int = z_before + BattleRules.BULLET_SPEED
		bz[i] = z_after
		var hit: int = _first_hit(state.groups, bucket_indexes, bounds, hp_locals,
				bx[i], z_before, z_after)
		if hit != -1:
			var gi: int = hit >> GROUP_SHIFT
			var si: int = hit & GROUP_MASK
			var t: Troops = state.groups[gi].soldiers
			var hps: PackedInt32Array = hp_locals[gi]
			hps[si] -= bdmg[i]
			hp_dirty[gi] = true
			state.emit("hit", {"bullet": bid[i], "target": t.id[si]})
			continue
		if z_after - bz0[i] > BattleRules.FIRE_RANGE or z_after < BattleRules.DESPAWN_Z \
				or z_after > BattleRules.SPAWN_Z + 20000:
			continue
		keep[i] = 1
		kept += 1
	# Assign each changed hp column back once, after the whole bullet loop.
	for gi: int in range(hp_dirty.size()):
		if hp_dirty[gi]:
			state.groups[gi].soldiers.hp = hp_locals[gi]
	shots.z = bz
	if kept != bn:
		shots.compact(keep)

## Allies fire in id order when foe == -1 and the cadence matches, whether or not
## enemies are near (contract "Fire (always firing, v2)").
static func _fire_allies(state: BattleState) -> void:
	var allies: Troops = state.allies
	var n: int = allies.size()
	if n == 0:
		return
	var ids: PackedInt32Array = allies.id
	var xs: PackedInt32Array = allies.x
	var zs: PackedInt32Array = allies.z
	var foes: PackedInt32Array = allies.foe
	# The army's current weapon drives interval, bullets per shot, spread and damage.
	var weapon: int = state.weapon
	var interval: int = BattleRules.WEAPON_INTERVAL[weapon]
	var count: int = BattleRules.WEAPON_BULLETS[weapon]
	var spread_dx: int = BattleRules.WEAPON_SPREAD_DX[weapon]
	var dmg: int = BattleRules.WEAPON_DAMAGE[weapon]
	# Valid armies rely on contract slot/id order; retain the old fallback for
	# hand-built fixtures that violate that invariant.
	var order: PackedInt32Array = PackedInt32Array()
	order.resize(n)
	for i: int in range(n):
		order[i] = i
	if not _ids_ordered(ids):
		var by_id: Dictionary = {}
		for i: int in range(n):
			by_id[ids[i]] = i
		var sorted_ids: PackedInt32Array = ids.duplicate()
		sorted_ids.sort()
		for k: int in range(n):
			order[k] = by_id[sorted_ids[k]]
	var tick: int = state.tick
	for k: int in range(n):
		var i: int = order[k]
		if foes[i] != -1:
			continue
		if (tick + ids[i] * 7) % interval != 0:
			continue
		for b: int in range(count):
			# x + (b - (count - 1) / 2) * SPREAD_DX, clamped to the track (integer math).
			var off: int = (b - (count - 1) / 2) * spread_dx
			var shot_id: int = state.new_id()
			state.bullets.add(shot_id, clampi(xs[i] + off, 0, BattleRules.TRACK_W),
					zs[i], ids[i], dmg)
			state.emit("shot", {"id": shot_id, "owner": ids[i]})

static func _ids_ordered(ids: PackedInt32Array) -> bool:
	for i: int in range(1, ids.size()):
		if ids[i - 1] > ids[i]:
			return false
	return true

## Rewrites a Shots' columns in id order (the old code sorted the bullet array).
static func _reorder_by_id(shots: Shots) -> void:
	var n: int = shots.size()
	var ids: PackedInt32Array = shots.id
	var by_id: Dictionary = {}
	for i: int in range(n):
		by_id[ids[i]] = i
	var sorted_ids: PackedInt32Array = ids.duplicate()
	sorted_ids.sort()
	var new_id := PackedInt32Array()
	var new_x := PackedInt32Array()
	var new_z := PackedInt32Array()
	var new_z0 := PackedInt32Array()
	var new_owner := PackedInt32Array()
	var new_dmg := PackedInt32Array()
	new_id.resize(n); new_x.resize(n); new_z.resize(n); new_z0.resize(n)
	new_owner.resize(n); new_dmg.resize(n)
	for k: int in range(n):
		var i: int = by_id[sorted_ids[k]]
		new_id[k] = ids[i]
		new_x[k] = shots.x[i]
		new_z[k] = shots.z[i]
		new_z0[k] = shots.z0[i]
		new_owner[k] = shots.owner[i]
		new_dmg[k] = shots.dmg[i]
	shots.id = new_id
	shots.x = new_x
	shots.z = new_z
	shots.z0 = new_z0
	shots.owner = new_owner
	shots.dmg = new_dmg

## Returns [buckets: Dictionary[int, PackedInt32Array], box: PackedInt32Array].
## The box is [min_x, max_x, min_z, max_z] over soldiers alive at build time, widened by
## KIND_RADIUS[group_kind] (contract "Fire": check the group's bounding box before its
## soldiers), empty if none. Buckets stay empty when the box misses every bullet's
## post-move z window.
static func _group_data(t: Troops, bullet_zs: PackedInt32Array, bullet_count: int,
		group_kind: int) -> Array:
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var hps: PackedInt32Array = t.hp
	var min_x: int = 0
	var max_x: int = 0
	var min_z: int = 0
	var max_z: int = 0
	var found: bool = false
	for i: int in range(t.size()):
		if hps[i] <= 0:
			continue
		if not found:
			min_x = xs[i]; max_x = xs[i]; min_z = zs[i]; max_z = zs[i]
			found = true
		else:
			min_x = mini(min_x, xs[i]); max_x = maxi(max_x, xs[i])
			min_z = mini(min_z, zs[i]); max_z = maxi(max_z, zs[i])
	var box := PackedInt32Array()
	if not found:
		return [{}, box]
	var r: int = BattleRules.KIND_RADIUS[group_kind]
	box = PackedInt32Array([min_x - r, max_x + r, min_z - r, max_z + r])
	if not _overlaps_bullet(box, bullet_zs, bullet_count):
		return [{}, box]
	return [_buckets(t, xs, zs, hps), box]

## Per group: live soldier indexes as packed index lists, sorted by (bucket, z, id).
static func _buckets(t: Troops, xs: PackedInt32Array, zs: PackedInt32Array,
		hps: PackedInt32Array) -> Dictionary:
	var raw: Dictionary = {}
	for i: int in range(t.size()):
		if hps[i] <= 0:
			continue
		var bucket_id: int = _bucket_index(xs[i])
		if not raw.has(bucket_id):
			raw[bucket_id] = []
		var list: Array = raw[bucket_id]
		list.append(i)
	var ids: PackedInt32Array = t.id
	var buckets: Dictionary = {}
	for bucket_id: int in raw:
		var list: Array = raw[bucket_id]
		list.sort_custom(func(a: int, b: int) -> bool:
			return zs[a] < zs[b] or (zs[a] == zs[b] and ids[a] < ids[b]))
		var packed := PackedInt32Array()
		packed.resize(list.size())
		for k: int in range(list.size()):
			packed[k] = list[k]
		buckets[bucket_id] = packed
	return buckets

static func _bucket_index(x: int) -> int:
	if x >= 0:
		return x / X_BUCKET_SIZE
	return -((-x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)

static func _overlaps_bullet(box: PackedInt32Array, bullet_zs: PackedInt32Array,
		bullet_count: int) -> bool:
	for i: int in range(bullet_count):
		var min_z: int = bullet_zs[i] - BattleRules.ENEMY_MAX_SPEED
		var z_after: int = bullet_zs[i] + BattleRules.BULLET_SPEED
		if box[3] >= min_z and box[2] <= z_after:
			return true
	return false

## First position in idxs whose soldier z is >= z (idxs sorted by z, then id).
static func _lower_bound(idxs: PackedInt32Array, zs: PackedInt32Array, z: int) -> int:
	var lo: int = 0
	var hi: int = idxs.size()
	while lo < hi:
		var mid: int = (lo + hi) / 2
		if zs[idxs[mid]] < z:
			lo = mid + 1
		else:
			hi = mid
	return lo

## Returns (group << GROUP_SHIFT) | soldier index of the first living enemy in hit
## order (z, id), or -1. A soldier is hit when abs(dx) <= HIT_RADIUS + KIND_RADIUS[kind]
## (its kind column) and its z is in [z_before - ENEMY_MAX_SPEED, z_after]. hp is read
## from the per-group local columns, so hits from earlier bullets in the same tick are
## visible (a soldier at hp <= 0 cannot be hit again).
static func _first_hit(groups: Array[EnemyGroup], bucket_indexes: Array[Dictionary],
		bounds: Array[PackedInt32Array], hp_locals: Array[PackedInt32Array],
		bullet_x: int, z_before: int, z_after: int) -> int:
	var best: int = -1
	var target_z: int = 0
	var target_id: int = 0
	var min_z: int = z_before - BattleRules.ENEMY_MAX_SPEED
	var min_bullet_x: int = bullet_x - BattleRules.HIT_RADIUS
	var max_bullet_x: int = bullet_x + BattleRules.HIT_RADIUS
	for gi: int in range(groups.size()):
		var buckets: Dictionary = bucket_indexes[gi]
		if buckets.is_empty():
			continue
		var box: PackedInt32Array = bounds[gi]
		if box.is_empty() or box[1] < min_bullet_x or box[0] > max_bullet_x \
				or box[3] < min_z or box[2] > z_after:
			continue
		# Bucket scan widened by this group's kind radius (its soldiers share group.kind).
		var r: int = BattleRules.KIND_RADIUS[groups[gi].kind]
		var first_bucket: int = _bucket_index(bullet_x - BattleRules.HIT_RADIUS - r)
		var last_bucket: int = _bucket_index(bullet_x + BattleRules.HIT_RADIUS + r)
		var t: Troops = groups[gi].soldiers
		var zs: PackedInt32Array = t.z
		var xs: PackedInt32Array = t.x
		var ids: PackedInt32Array = t.id
		var kinds: PackedInt32Array = t.kind
		var hps: PackedInt32Array = hp_locals[gi]
		for bucket_id: int in range(first_bucket, last_bucket + 1):
			if not buckets.has(bucket_id):
				continue
			var idxs: PackedInt32Array = buckets[bucket_id]
			var index: int = _lower_bound(idxs, zs, min_z)
			if index >= idxs.size():
				continue
			if best != -1 and zs[idxs[index]] > target_z:
				continue
			while index < idxs.size():
				var si: int = idxs[index]
				var sz: int = zs[si]
				if sz > z_after:
					break
				index += 1
				if hps[si] <= 0:
					continue
				var dx: int = xs[si] - bullet_x
				if dx < 0:
					dx = -dx
				if dx > BattleRules.HIT_RADIUS + BattleRules.KIND_RADIUS[kinds[si]]:
					continue
				if best == -1 or sz < target_z or (sz == target_z and ids[si] < target_id):
					target_z = sz
					target_id = ids[si]
					best = (gi << GROUP_SHIFT) | si
				break
	return best