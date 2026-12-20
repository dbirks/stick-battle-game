class_name Fire extends RefCounted
## Worker `fire`: ally auto-fire, bullets, hits (contract "Fire").

const X_BUCKET_SIZE: int = BattleRules.HIT_RADIUS * 2 + 1

static func update(state: BattleState) -> void:
	var in_range: bool = false
	for g: EnemyGroup in state.groups:
		if g.z <= BattleRules.FIRE_RANGE:
			in_range = true
			break

	if in_range:
		# Allies are stored in slot order; firing and id allocation are id ordered.
		var allies: Array[BSoldier] = state.allies.duplicate()
		var allies_ordered: bool = true
		for i: int in range(1, allies.size()):
			if allies[i - 1].id > allies[i].id:
				allies_ordered = false
				break
		if not allies_ordered:
			allies.sort_custom(func(a: BSoldier, b: BSoldier) -> bool: return a.id < b.id)
		for ally: BSoldier in allies:
			if ally.foe_id == -1 and (state.tick + ally.id * 7) % BattleRules.FIRE_INTERVAL == 0:
				var shot: Bullet = Bullet.new(state.new_id(), ally.x, ally.z, ally.id)
				state.bullets.append(shot)
				state.emit("shot", {"id": shot.id, "owner": ally.id})

	var bullets: Array[Bullet] = state.bullets.duplicate()
	var bullets_ordered: bool = true
	for i: int in range(1, bullets.size()):
		if bullets[i - 1].id > bullets[i].id:
			bullets_ordered = false
			break
	if not bullets_ordered:
		bullets.sort_custom(func(a: Bullet, b: Bullet) -> bool: return a.id < b.id)
	if bullets.is_empty():
		state.bullets = bullets
		return

	# Positions do not change during Fire.update. Index soldiers by x bucket,
	# then sort each bucket by (z, id), so bullets inspect only nearby soldiers.
	var bucket_indexes: Array = []
	var bounds: Array = []
	for g: EnemyGroup in state.groups:
		bounds.append(_bounds(g.soldiers))
		bucket_indexes.append(_buckets(g.soldiers))

	var kept: Array[Bullet] = []
	for b: Bullet in bullets:
		var z_before: int = b.z
		b.z += BattleRules.BULLET_SPEED
		var target: BSoldier = _first_hit(state.groups, bucket_indexes, bounds,
			b.x, z_before, b.z)
		if target != null:
			target.hp -= BattleRules.BULLET_DAMAGE
			state.emit("hit", {"bullet": b.id, "target": target.id})
			continue
		if b.z - b.z0 > BattleRules.FIRE_RANGE or b.z < BattleRules.DESPAWN_Z \
				or b.z > BattleRules.SPAWN_Z + 20000:
			continue
		kept.append(b)
	state.bullets = kept


static func _bounds(soldiers: Array[BSoldier]) -> Array[int]:
	var min_x: int = 0
	var max_x: int = 0
	var min_z: int = 0
	var max_z: int = 0
	var found: bool = false
	for s: BSoldier in soldiers:
		if s.hp <= 0:
			continue
		if not found:
			min_x = s.x
			max_x = s.x
			min_z = s.z
			max_z = s.z
			found = true
		else:
			min_x = mini(min_x, s.x)
			max_x = maxi(max_x, s.x)
			min_z = mini(min_z, s.z)
			max_z = maxi(max_z, s.z)
	if not found:
		return []
	var box: Array[int] = [min_x, max_x, min_z, max_z]
	return box


static func _bucket_index(x: int) -> int:
	# Floor division without ever dividing a negative integer.
	if x >= 0:
		return x / X_BUCKET_SIZE
	return -((-x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)


static func _buckets(soldiers: Array[BSoldier]) -> Dictionary:
	var buckets: Dictionary = {}
	for s: BSoldier in soldiers:
		if s.hp <= 0:
			continue
		var key: int = _bucket_index(s.x)
		if not buckets.has(key):
			var new_bucket: Array[BSoldier] = []
			buckets[key] = new_bucket
		var bucket: Array[BSoldier] = buckets[key]
		bucket.append(s)
	var order: Callable = func(a: BSoldier, b: BSoldier) -> bool:
		if a.z == b.z:
			return a.id < b.id
		return a.z < b.z
	for key: Variant in buckets.keys():
		var bucket: Array[BSoldier] = buckets[key]
		bucket.sort_custom(order)
	return buckets


static func _lower_bound(soldiers: Array[BSoldier], z: int) -> int:
	var lo: int = 0
	var hi: int = soldiers.size()
	while lo < hi:
		var mid: int = (lo + hi) / 2
		if soldiers[mid].z < z:
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _first_hit(groups: Array[EnemyGroup], bucket_indexes: Array, bounds: Array,
		bullet_x: int, z_before: int, z_after: int) -> BSoldier:
	var target: BSoldier = null
	var min_z: int = z_before - BattleRules.ENEMY_MAX_SPEED
	var min_bullet_x: int = bullet_x - BattleRules.HIT_RADIUS
	var max_bullet_x: int = bullet_x + BattleRules.HIT_RADIUS
	var first_bucket: int = _bucket_index(min_bullet_x)
	var last_bucket: int = _bucket_index(max_bullet_x)
	for gi: int in groups.size():
		var box: Array[int] = bounds[gi]
		if box.is_empty():
			continue
		# The group box is a conservative reject test for both axes.
		if box[1] < min_bullet_x or box[0] > max_bullet_x:
			continue
		if box[3] < min_z or box[2] > z_after:
			continue
		var buckets: Dictionary = bucket_indexes[gi]
		for bucket_id: int in range(first_bucket, last_bucket + 1):
			if not buckets.has(bucket_id):
				continue
			var soldiers: Array[BSoldier] = buckets[bucket_id]
			var index: int = _lower_bound(soldiers, min_z)
			if index >= soldiers.size():
				continue
			if target != null and soldiers[index].z > target.z:
				continue
			while index < soldiers.size():
				var s: BSoldier = soldiers[index]
				if s.z > z_after:
					break
				index += 1
				if s.hp <= 0:
					continue
				var dx: int = s.x - bullet_x
				if dx < 0:
					dx = -dx
				if dx > BattleRules.HIT_RADIUS:
					continue
				if target == null or s.z < target.z \
						or (s.z == target.z and s.id < target.id):
					target = s
				# Later soldiers in this bucket cannot improve on its first
				# match in (z, id) order.
				break
	return target
