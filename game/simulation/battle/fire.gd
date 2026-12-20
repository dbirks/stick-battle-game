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
		# Valid armies rely on contract slot/id order; retain the old fallback for
		# hand-built fixtures that violate that invariant.
		var allies: Array[BSoldier] = state.allies
		if not _allies_ordered(allies):
			allies = allies.duplicate()
			allies.sort_custom(func(a: BSoldier, b: BSoldier) -> bool: return a.id < b.id)
		for ally: BSoldier in allies:
			if ally.foe_id == -1 and (state.tick + ally.id * 7) % BattleRules.FIRE_INTERVAL == 0:
				var shot: Bullet = Bullet.new(state.new_id(), ally.x, ally.z, ally.id)
				state.bullets.append(shot)
				state.emit("shot", {"id": shot.id, "owner": ally.id})
	if state.bullets.is_empty():
		return
	# Bullet ids are ordered, and newly allocated ids are appended in that order.
	var bullets: Array[Bullet] = state.bullets
	if not _bullets_ordered(bullets):
		bullets = bullets.duplicate()
		bullets.sort_custom(func(a: Bullet, b: Bullet) -> bool: return a.id < b.id)
	var bucket_indexes: Array = []
	var bounds: Array = []
	var ordered_flags: PackedByteArray = PackedByteArray()
	for g: EnemyGroup in state.groups:
		var data: Array = _group_data(g.soldiers, bullets)
		bucket_indexes.append(data[0])
		bounds.append(data[1])
		if data[2]:
			ordered_flags.append(1)
		else:
			ordered_flags.append(0)
	var bullet_count: int = bullets.size()
	var write_index: int = 0
	for read_index: int in range(bullet_count):
		var b: Bullet = bullets[read_index]
		var z_before: int = b.z
		b.z += BattleRules.BULLET_SPEED
		var target: BSoldier = _first_hit(state.groups, bucket_indexes, bounds, ordered_flags,
			b.x, z_before, b.z)
		if target != null:
			target.hp -= BattleRules.BULLET_DAMAGE
			state.emit("hit", {"bullet": b.id, "target": target.id})
			continue
		if b.z - b.z0 > BattleRules.FIRE_RANGE or b.z < BattleRules.DESPAWN_Z \
				or b.z > BattleRules.SPAWN_Z + 20000:
			continue
		bullets[write_index] = b
		write_index += 1
	bullets.resize(write_index)
	state.bullets = bullets


static func _allies_ordered(allies: Array[BSoldier]) -> bool:
	for i: int in range(1, allies.size()):
		if allies[i - 1].id > allies[i].id:
			return false
	return true


static func _bullets_ordered(bullets: Array[Bullet]) -> bool:
	for i: int in range(1, bullets.size()):
		if bullets[i - 1].id > bullets[i].id:
			return false
	return true


static func _group_data(soldiers: Array[BSoldier], bullets: Array[Bullet]) -> Array:
	var min_x: int = 0; var max_x: int = 0; var min_z: int = 0; var max_z: int = 0
	var found: bool = false
	var previous_z: int = 0; var previous_id: int = 0
	var has_previous: bool = false
	var ordered: bool = true
	for s: BSoldier in soldiers:
		if has_previous and (previous_z > s.z or (previous_z == s.z and previous_id > s.id)):
			ordered = false
		previous_z = s.z; previous_id = s.id; has_previous = true
		if s.hp <= 0:
			continue
		if not found:
			min_x = s.x; max_x = s.x; min_z = s.z; max_z = s.z
			found = true
		else:
			min_x = mini(min_x, s.x); max_x = maxi(max_x, s.x)
			min_z = mini(min_z, s.z); max_z = maxi(max_z, s.z)
	var box: Array[int] = []
	if found:
		box = [min_x, max_x, min_z, max_z]
	if not _overlaps_bullet(box, bullets):
		return [{}, box, false]
	return [_buckets(soldiers), box, ordered]


static func _buckets(soldiers: Array[BSoldier]) -> Dictionary:
	var buckets: Dictionary = {}
	for s: BSoldier in soldiers:
		if s.hp <= 0:
			continue
		var bucket_id: int = _bucket_index(s.x)
		if not buckets.has(bucket_id):
			var new_bucket: Array[BSoldier] = []
			buckets[bucket_id] = new_bucket
		var bucket: Array[BSoldier] = buckets[bucket_id]
		bucket.append(s)
	return buckets


static func _bucket_index(x: int) -> int:
	if x >= 0:
		return x / X_BUCKET_SIZE
	return -((-x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)


static func _overlaps_bullet(box: Array[int], bullets: Array[Bullet]) -> bool:
	if box.is_empty():
		return false
	for b: Bullet in bullets:
		var min_z: int = b.z - BattleRules.ENEMY_MAX_SPEED
		var z_after: int = b.z + BattleRules.BULLET_SPEED
		if box[3] >= min_z and box[2] <= z_after:
			return true
	return false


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
		ordered_flags: PackedByteArray, bullet_x: int, z_before: int, z_after: int) -> BSoldier:
	var target: BSoldier = null
	var min_z: int = z_before - BattleRules.ENEMY_MAX_SPEED
	var min_bullet_x: int = bullet_x - BattleRules.HIT_RADIUS
	var max_bullet_x: int = bullet_x + BattleRules.HIT_RADIUS
	var first_bucket: int = _bucket_index(min_bullet_x)
	var last_bucket: int = _bucket_index(max_bullet_x)
	for gi: int in groups.size():
		var buckets: Dictionary = bucket_indexes[gi]
		var box: Array[int] = bounds[gi]
		var ordered: bool = ordered_flags[gi] != 0
		if buckets.is_empty() or box.is_empty() or box[1] < min_bullet_x \
				or box[0] > max_bullet_x or box[3] < min_z or box[2] > z_after:
			continue
		if ordered:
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
					if target == null or s.z < target.z or (s.z == target.z and s.id < target.id):
						target = s
					break
		else:
			for bucket_id: int in range(first_bucket, last_bucket + 1):
				if not buckets.has(bucket_id):
					continue
				var soldiers: Array[BSoldier] = buckets[bucket_id]
				for s: BSoldier in soldiers:
					if s.z < min_z or s.z > z_after:
						continue
					if target != null and (s.z > target.z or (s.z == target.z and s.id >= target.id)):
						continue
					if s.hp <= 0:
						continue
					var dx: int = s.x - bullet_x
					if dx < 0:
						dx = -dx
					if dx > BattleRules.HIT_RADIUS:
						continue
					if target == null or s.z < target.z or (s.z == target.z and s.id < target.id):
						target = s
	return target
