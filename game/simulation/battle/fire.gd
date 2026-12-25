class_name Fire extends RefCounted
## Worker `v2-fire`: ally auto-fire, bullets, hits (contract "Fire (always firing, v2)").
## Struct-of-arrays (ADR-0015): allies are a Troops, bullets a Shots. Weapon params come
## from BattleRules' WEAPON_* tables; hits use HIT_RADIUS + KIND_RADIUS per target soldier.
## Hot path (fire-perf): buckets are an Array of PackedInt32Array indexed by
## bucket - min_bucket (no per-bucket Dictionary lookups), insertion-sorted by (z, id)
## (soldiers are in slot order, near z order, so this is near-linear); the ally loop
## skips the order array when ids are already in order; a bullet skips the whole group
## scan when its z window misses the union of the group boxes that have buckets.
## Hit order, events and state are unchanged.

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
	# ADR-0021: the army fires (buffed while FRENZY lasts), then FRENZY counts down, so the
	# trigger tick and the next FRENZY_TICKS - 1 ticks are all buffed (FRENZY_TICKS in all).
	_fire_allies(state)
	if state.frenzy_ticks > 0:
		state.frenzy_ticks -= 1
		if state.frenzy_ticks == 0:
			state.emit("frenzy_end")
	if state.bullets.is_empty():
		return
	var shots: Shots = state.bullets
	# Contract keeps bullets in id order; hand-built fixtures may not. Process in id order.
	if shots.pierce.size() != shots.size() or shots.armor.size() != shots.size():
		# Hand-built fixtures may set the base columns only (ADR-0023 columns default to 0).
		shots.pierce.resize(shots.size())
		shots.splash.resize(shots.size())
		shots.armor.resize(shots.size())
	if not _ids_ordered(shots.id):
		_reorder_by_id(shots)
	var bn: int = shots.size()
	# Per-group bounding boxes (widened by the kind radius), x-bucket index lists, and one
	# local hp column per group, so hits within this tick are visible to later bullets
	# without copying the column on every hit. The union of the z ranges of the groups
	# that have buckets lets a bullet skip the whole group scan when its z window misses
	# all of them (a group whose box misses every bullet window has empty buckets and
	# can never be hit this tick, so it need not widen the union).
	var zs: PackedInt32Array = shots.z
	var bucket_indexes: Array[Dictionary] = []
	var bounds: Array[PackedInt32Array] = []
	var hp_locals: Array[PackedInt32Array] = []
	var hp_dirty: Array[bool] = []
	# Span of every bullet's post-move z window, computed once: a group whose box misses
	# the span misses every window, so it gets no buckets (a group whose box meets the
	# span but no single window builds buckets for nothing; the per-bullet scan below
	# still applies the exact window, so results are unchanged).
	var span := PackedInt32Array()
	if bn > 0:
		var span_min: int = zs[0] - BattleRules.ENEMY_MAX_SPEED
		var span_max: int = zs[0] + BattleRules.BULLET_SPEED
		for si: int in range(1, bn):
			var wz_min: int = zs[si] - BattleRules.ENEMY_MAX_SPEED
			var wz_max: int = zs[si] + BattleRules.BULLET_SPEED
			if wz_min < span_min:
				span_min = wz_min
			if wz_max > span_max:
				span_max = wz_max
		span = PackedInt32Array([span_min, span_max])
	var group_count: int = state.groups.size()
	for gi: int in range(group_count):
		var g: EnemyGroup = state.groups[gi]
		var data: Array = _group_data(g.soldiers, zs, bn, g.hit_kind(), span)
		bucket_indexes.append(data[0])
		bounds.append(data[1])
		hp_locals.append(g.soldiers.hp.duplicate())
		hp_dirty.append(false)
	# Hit-search context for the groups with buckets, built once per tick (fire-perf),
	# and the union of their z ranges: a bullet whose z window misses the union skips
	# the whole scan. A group whose box misses every bullet window has empty buckets
	# and can never be hit this tick, so it does not widen the union.
	var ctx: Array = _hit_ctx(state.groups, bucket_indexes, bounds, hp_locals,
			group_count)
	var ctx_gids: Array[int] = ctx[0]
	var ctx_boxes: Array[PackedInt32Array] = ctx[3]
	var union_any: bool = not ctx_boxes.is_empty()
	var union_min_z: int = 0
	var union_max_z: int = 0
	for k: int in range(ctx_boxes.size()):
		var box: PackedInt32Array = ctx_boxes[k]
		if k == 0:
			union_min_z = box[2]
			union_max_z = box[3]
		else:
			union_min_z = mini(union_min_z, box[2])
			union_max_z = maxi(union_max_z, box[3])
	# Bullet movement and hits, in id order. The hit scan is inlined (fire-perf): the
	# context arrays are hoisted once per tick and there is no per-bullet call. The
	# algorithm is identical to _first_hit_scan, which the probe path uses; keep them
	# in sync.
	var h_lists: Array = ctx[1]
	var h_minbs: Array[int] = ctx[2]
	var h_boxes: Array[PackedInt32Array] = ctx[3]
	var h_zs: Array[PackedInt32Array] = ctx[4]
	var h_xs: Array[PackedInt32Array] = ctx[5]
	var h_ids: Array[PackedInt32Array] = ctx[6]
	var h_kinds: Array[PackedInt32Array] = ctx[7]
	var h_hps: Array[PackedInt32Array] = ctx[8]
	var h_rs: Array[int] = ctx[9]
	var h_n: int = h_lists.size()
	var bz: PackedInt32Array = shots.z
	var bz0: PackedInt32Array = shots.z0
	var bx: PackedInt32Array = shots.x
	var bid: PackedInt32Array = shots.id
	var bdmg: PackedInt32Array = shots.dmg
	var bpierce: PackedInt32Array = shots.pierce
	var bsplash: PackedInt32Array = shots.splash
	var barmor: PackedInt32Array = shots.armor
	var pierce_dirty: bool = false
	var keep := PackedByteArray()
	keep.resize(bn)
	var kept: int = 0
	for i: int in range(bn):
		var z_before: int = bz[i]
		var z_after: int = z_before + BattleRules.BULLET_SPEED
		bz[i] = z_after
		var hit: int = -1
		if union_any and union_max_z >= z_before - BattleRules.ENEMY_MAX_SPEED \
				and union_min_z <= z_after:
			var bullet_x: int = bx[i]
			var bmin_z: int = z_before - BattleRules.ENEMY_MAX_SPEED
			var bmin_x: int = bullet_x - BattleRules.HIT_RADIUS
			var bmax_x: int = bullet_x + BattleRules.HIT_RADIUS
			var best: int = -1
			var target_z: int = 0
			var target_id: int = 0
			for k: int in range(h_n):
				var box: PackedInt32Array = h_boxes[k]
				if box[1] < bmin_x or box[0] > bmax_x \
						or box[3] < bmin_z or box[2] > z_after:
					continue
				# Bucket scan widened by this group's kind radius (its soldiers share
				# group.kind).
				var lo_x: int = bullet_x - BattleRules.HIT_RADIUS - h_rs[k]
				var hi_x: int = bullet_x + BattleRules.HIT_RADIUS + h_rs[k]
				var minb: int = h_minbs[k]
				var g_lists: Array = h_lists[k]
				var first: int = (lo_x / X_BUCKET_SIZE if lo_x >= 0 \
						else -((-lo_x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)) - minb
				var last: int = (hi_x / X_BUCKET_SIZE if hi_x >= 0 \
						else -((-hi_x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)) - minb
				var ll: int = g_lists.size()
				if first < 0:
					first = 0
				if last >= ll:
					last = ll - 1
				var gzs: PackedInt32Array = h_zs[k]
				var gxs: PackedInt32Array = h_xs[k]
				var gids: PackedInt32Array = h_ids[k]
				var gkinds: PackedInt32Array = h_kinds[k]
				var ghps: PackedInt32Array = h_hps[k]
				for b: int in range(first, last + 1):
					var idxs: PackedInt32Array = g_lists[b]
					var ln: int = idxs.size()
					if ln == 0:
						continue
					# Head/tail z checks: a whole bucket below bmin_z is skipped, a whole
					# bucket above bmin_z needs no binary search; the split case searches.
					var index: int = 0
					if gzs[idxs[0]] >= bmin_z:
						pass
					elif gzs[idxs[ln - 1]] < bmin_z:
						continue
					else:
						var lo: int = 0
						var hi: int = ln
						while lo < hi:
							var mid: int = (lo + hi) / 2
							if gzs[idxs[mid]] < bmin_z:
								lo = mid + 1
							else:
								hi = mid
						index = lo
					if best != -1 and gzs[idxs[index]] > target_z:
						continue
					while index < ln:
						var si: int = idxs[index]
						var sz: int = gzs[si]
						if sz > z_after:
							break
						index += 1
						if ghps[si] <= 0:
							continue
						var dx: int = gxs[si] - bullet_x
						if dx < 0:
							dx = -dx
						if dx > BattleRules.HIT_RADIUS \
								+ BattleRules.KIND_RADIUS[gkinds[si]]:
							continue
						if best == -1 or sz < target_z \
								or (sz == target_z and gids[si] < target_id):
							target_z = sz
							target_id = gids[si]
							best = (k << GROUP_SHIFT) | si
						break
				hit = best
		if hit != -1:
			var gi: int = ctx_gids[hit >> GROUP_SHIFT]
			var si: int = hit & GROUP_MASK
			var t: Troops = state.groups[gi].soldiers
			var hps: PackedInt32Array = hp_locals[gi]
			hps[si] -= _hit_damage(bdmg[i], t.kind[si], barmor[i])
			hp_dirty[gi] = true
			state.emit("hit", {"bullet": bid[i], "target": t.id[si]})
			if bsplash[i] > 0:
				_splash(state, t, hps, si, bsplash[i], barmor[i])
			if bpierce[i] <= 0:
				continue
			# ADR-0023 laser: the bullet goes on past this soldier (its window starts beyond it next tick).
			bpierce[i] -= 1
			pierce_dirty = true
			# v7 review: + SOLDIER_SPEED too, so a soldier stepping back (+z) next tick is still behind the window.
			bz[i] = maxi(z_after, t.z[si] + BattleRules.ENEMY_MAX_SPEED + BattleRules.SOLDIER_SPEED + 1)
			z_after = bz[i]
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
	if pierce_dirty:
		shots.pierce = bpierce
	if kept != bn:
		shots.compact(keep)

## ADR-0023: a shield soldier takes armor percent of bullet damage (0 = half), at least 1.
static func _hit_damage(dmg: int, kind: int, armor: int = 0) -> int:
	if kind != BattleRules.SHIELD:
		return dmg
	return maxi(1, dmg / 2) if armor <= 0 else maxi(1, dmg * armor / 100)

## ADR-0023 rocket splash: every other living soldier of the hit group within SPLASH_R (x and z) of
## the hit soldier takes splash damage (hit order: index order).
static func _splash(state: BattleState, t: Troops, hps: PackedInt32Array, si: int, dmg: int, armor: int) -> void:
	var hx: int = t.x[si]
	var hz: int = t.z[si]
	var hits: int = 0
	for j: int in hps.size():
		if j == si or hps[j] <= 0:
			continue
		if absi(t.x[j] - hx) <= BattleRules.SPLASH_R and absi(t.z[j] - hz) <= BattleRules.SPLASH_R:
			hps[j] -= _hit_damage(dmg, t.kind[j], armor)
			hits += 1
	state.emit("splash", {"x": hx, "z": hz, "hits": hits})

## Front-rank allies fire in id order when foe == -1 and the cadence matches, whether
## or not enemies are near (contract "Fire (always firing, v2)").
static func _fire_allies(state: BattleState) -> void:
	var allies: Troops = state.allies
	var n: int = allies.size()
	if n == 0:
		return
	# Slots are compact and in order, so the eligible allies are a prefix of the columns.
	var fire_count: int = mini(n, BattleRules.FIRE_ROWS * Formation.cols_for(n))  # ADR-0023: a squeezed column keeps its firepower
	var ids: PackedInt32Array = allies.id
	var xs: PackedInt32Array = allies.x
	var zs: PackedInt32Array = allies.z
	var foes: PackedInt32Array = allies.foe
	var hps: PackedInt32Array = allies.hp  # ADR-0022 review: allies the clash killed this tick do not fire
	# The army's current weapon drives interval, bullets per shot, spread and damage.
	var weapon: int = state.weapon
	var interval: int = BattleRules.WEAPON_INTERVAL[weapon]
	var count: int = BattleRules.WEAPON_BULLETS[weapon]
	var spread_dx: int = BattleRules.WEAPON_SPREAD_DX[weapon]
	var dmg: int = BattleRules.WEAPON_DAMAGE[weapon]
	var pierce: int = BattleRules.WEAPON_PIERCE[weapon]
	var splash: int = BattleRules.WEAPON_SPLASH[weapon]
	var armor: int = BattleRules.WEAPON_SHIELD_PCT[weapon]
	if state.frenzy_ticks > 0:
		interval = maxi(1, interval * 3 / 4)
		dmg = dmg * 3 / 2
	var tick: int = state.tick
	# Valid armies rely on contract slot/id order: loop the ally columns directly.
	if _ids_ordered(ids):
		var bullets: Shots = state.bullets
		var next_id: int = state.next_id
		# (tick + id * 7) % interval == 0 <=> (id * 7) % interval == need. ids are
		# sorted, so (id * 7) % interval is tracked incrementally (most steps need no
		# modulo) and the foe test runs only for due allies.
		var need: int = (interval - tick % interval) % interval
		var v: int = (ids[0] * 7) % interval
		var prev_id: int = ids[0]
		for i: int in range(fire_count):
			var ally_id: int = ids[i]
			if ally_id != prev_id:
				v += (ally_id - prev_id) * 7
				if v >= interval:
					v %= interval
				prev_id = ally_id
			if v != need:
				continue
			if foes[i] != -1 or hps[i] <= 0:
				continue
			for b: int in range(count):
				# x + (b - (count - 1) / 2) * SPREAD_DX, clamped to the track (integer math).
				var off: int = (b - (count - 1) / 2) * spread_dx
				bullets.add(next_id, clampi(xs[i] + off, 0, BattleRules.TRACK_W),
						zs[i], ally_id, dmg, pierce, splash, armor)
				state.emit("shot", {"id": next_id, "owner": ally_id})
				next_id += 1
		state.next_id = next_id
		return
	if state.blitz:
		# ADR-0023 stable spots fill holes from the back, so ids are not in index order: fire in index order.
		var bl: Shots = state.bullets
		var nid: int = state.next_id
		for i: int in range(fire_count):
			if foes[i] != -1 or hps[i] <= 0:
				continue
			if (tick + ids[i] * 7) % interval != 0:
				continue
			for b: int in range(count):
				var off: int = (b - (count - 1) / 2) * spread_dx
				bl.add(nid, clampi(xs[i] + off, 0, BattleRules.TRACK_W), zs[i], ids[i], dmg, pierce, splash, armor)
				state.emit("shot", {"id": nid, "owner": ids[i]})
				nid += 1
		state.next_id = nid
		return
	# Hand-built fixtures may violate the order invariant; fire in id order anyway.
	var by_id: Dictionary = {}
	for i: int in range(fire_count):
		by_id[ids[i]] = i
	var sorted_ids: PackedInt32Array = ids.duplicate()
	sorted_ids.resize(fire_count)
	sorted_ids.sort()
	var bullets: Shots = state.bullets
	var next_id: int = state.next_id
	for k: int in range(fire_count):
		var i: int = by_id[sorted_ids[k]]
		if foes[i] != -1 or hps[i] <= 0:
			continue
		if (tick + ids[i] * 7) % interval != 0:
			continue
		for b: int in range(count):
			var off: int = (b - (count - 1) / 2) * spread_dx
			bullets.add(next_id, clampi(xs[i] + off, 0, BattleRules.TRACK_W),
					zs[i], ids[i], dmg, pierce, splash, armor)
			state.emit("shot", {"id": next_id, "owner": ids[i]})
			next_id += 1
	state.next_id = next_id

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
	var new_pierce := PackedInt32Array()
	var new_splash := PackedInt32Array()
	var new_armor := PackedInt32Array()
	new_pierce.resize(n); new_splash.resize(n); new_armor.resize(n)
	for k: int in range(n):
		var i: int = by_id[sorted_ids[k]]
		new_id[k] = ids[i]
		new_x[k] = shots.x[i]
		new_z[k] = shots.z[i]
		new_z0[k] = shots.z0[i]
		new_owner[k] = shots.owner[i]
		new_dmg[k] = shots.dmg[i]
		new_pierce[k] = shots.pierce[i]
		new_splash[k] = shots.splash[i]
		new_armor[k] = shots.armor[i]
	shots.pierce = new_pierce
	shots.splash = new_splash
	shots.armor = new_armor
	shots.id = new_id
	shots.x = new_x
	shots.z = new_z
	shots.z0 = new_z0
	shots.owner = new_owner
	shots.dmg = new_dmg

## Returns [buckets, box: PackedInt32Array]. The box is [min_x, max_x, min_z, max_z]
## over soldiers alive at build time, widened by KIND_RADIUS[group_kind] (contract
## "Fire": check the group's bounding box before its soldiers), empty if none. buckets
## is {"minb": int, "lists": Array of PackedInt32Array indexed by bucket - minb, each
## sorted by (z, id)}; it stays empty when the box misses every bullet's post-move z
## window or every soldier is dead. `span` (optional, from update) is
## [min window z, max window z] over all bullets: a superset filter for the window
## overlap check, so a miss skips the per-bullet loop; empty means check per bullet.
static func _group_data(t: Troops, bullet_zs: PackedInt32Array, bullet_count: int,
		group_kind: int, span: PackedInt32Array = PackedInt32Array()) -> Array:
	var xs: PackedInt32Array = t.x
	var zs: PackedInt32Array = t.z
	var hps: PackedInt32Array = t.hp
	var n: int = t.size()
	var min_x: int = 0
	var max_x: int = 0
	var min_z: int = 0
	var max_z: int = 0
	var found: bool = false
	for i: int in range(n):
		if hps[i] <= 0:
			continue
		var sx: int = xs[i]
		var sz: int = zs[i]
		if not found:
			min_x = sx; max_x = sx; min_z = sz; max_z = sz
			found = true
		else:
			if sx < min_x:
				min_x = sx
			if sx > max_x:
				max_x = sx
			if sz < min_z:
				min_z = sz
			if sz > max_z:
				max_z = sz
	if not found:
		return [{}, PackedInt32Array()]
	var r: int = BattleRules.KIND_RADIUS[group_kind]
	var box := PackedInt32Array([min_x - r, max_x + r, min_z - r, max_z + r])
	if span.is_empty():
		if not _overlaps_bullet(box, bullet_zs, bullet_count):
			return [{}, box]
	elif box[3] < span[0] or box[2] > span[1]:
		return [{}, box]
	# _bucket_index is monotonic in x, so the soldiers' bucket range is the box range;
	# no per-soldier bucket index is needed here (the append pass below computes it).
	var min_b: int = _bucket_index(min_x)
	var max_b: int = _bucket_index(max_x)
	# Live soldier indexes per x bucket, sorted by (z, id). Packed arrays inside a plain
	# Array mutate in place, so appends and the sorts below need no write-back.
	var nb: int = max_b - min_b + 1
	var lists: Array = []
	lists.resize(nb)
	for k: int in range(nb):
		lists[k] = PackedInt32Array()
	var ids: PackedInt32Array = t.id
	for ai: int in range(n):
		if hps[ai] <= 0:
			continue
		var ax: int = xs[ai]
		var ab: int
		if ax >= 0:
			ab = ax / X_BUCKET_SIZE
		else:
			ab = -((-ax + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)
		var bucket: PackedInt32Array = lists[ab - min_b]
		bucket.append(ai)
	for b: int in range(nb):
		var bucket: PackedInt32Array = lists[b]
		var ln: int = bucket.size()
		if ln < 2:
			continue
		# Insertion sort by (z, id): slot order is near z order, so this is near-linear.
		for k: int in range(1, ln):
			var v: int = bucket[k]
			var zv: int = zs[v]
			var iv: int = ids[v]
			var j: int = k - 1
			while j >= 0:
				var u: int = bucket[j]
				var zu: int = zs[u]
				if zu > zv or (zu == zv and ids[u] > iv):
					bucket[j + 1] = u
					j -= 1
				else:
					break
			bucket[j + 1] = v
	return [{"minb": min_b, "lists": lists}, box]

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

## Builds the hit-search context: parallel per-group arrays for the groups whose
## buckets are non-empty. ctx = [gid, lists, minb, box, zs, xs, ids, kinds, hps, r];
## gid maps a context slot back to the group index (hp write-back and hit events).
static func _hit_ctx(groups: Array[EnemyGroup], bucket_indexes: Array[Dictionary],
		bounds: Array[PackedInt32Array], hp_locals: Array[PackedInt32Array],
		group_count: int) -> Array:
	var gids: Array[int] = []
	var lists: Array = []
	var minbs: Array[int] = []
	var boxes: Array[PackedInt32Array] = []
	var zs_all: Array[PackedInt32Array] = []
	var xs_all: Array[PackedInt32Array] = []
	var ids_all: Array[PackedInt32Array] = []
	var kinds_all: Array[PackedInt32Array] = []
	var hps_all: Array[PackedInt32Array] = []
	var rs: Array[int] = []
	for gi: int in range(group_count):
		var buckets: Dictionary = bucket_indexes[gi]
		if buckets.is_empty():
			continue
		var g: EnemyGroup = groups[gi]
		var t: Troops = g.soldiers
		gids.append(gi)
		lists.append(buckets["lists"])
		minbs.append(buckets["minb"])
		boxes.append(bounds[gi])
		zs_all.append(t.z)
		xs_all.append(t.x)
		ids_all.append(t.id)
		kinds_all.append(t.kind)
		hps_all.append(hp_locals[gi])
		rs.append(BattleRules.KIND_RADIUS[g.hit_kind()])
	return [gids, lists, minbs, boxes, zs_all, xs_all, ids_all, kinds_all, hps_all, rs]

## Returns (ctx slot << GROUP_SHIFT) | soldier index of the first living enemy in hit
## order (z, id), or -1. A soldier is hit when abs(dx) <= HIT_RADIUS + KIND_RADIUS[kind]
## (its kind column) and its z is in [z_before - ENEMY_MAX_SPEED, z_after]. hp is read
## from the per-group local columns, so hits from earlier bullets in the same tick are
## visible (a soldier at hp <= 0 cannot be hit again).
static func _first_hit_scan(ctx: Array, bullet_x: int, z_before: int, z_after: int) -> int:
	var best: int = -1
	var target_z: int = 0
	var target_id: int = 0
	var min_z: int = z_before - BattleRules.ENEMY_MAX_SPEED
	var min_bullet_x: int = bullet_x - BattleRules.HIT_RADIUS
	var max_bullet_x: int = bullet_x + BattleRules.HIT_RADIUS
	var lists: Array = ctx[1]
	var minbs: Array[int] = ctx[2]
	var boxes: Array[PackedInt32Array] = ctx[3]
	var zs_all: Array[PackedInt32Array] = ctx[4]
	var xs_all: Array[PackedInt32Array] = ctx[5]
	var ids_all: Array[PackedInt32Array] = ctx[6]
	var kinds_all: Array[PackedInt32Array] = ctx[7]
	var hps_all: Array[PackedInt32Array] = ctx[8]
	var rs: Array[int] = ctx[9]
	var gn: int = lists.size()
	for k: int in range(gn):
		var box: PackedInt32Array = boxes[k]
		if box[1] < min_bullet_x or box[0] > max_bullet_x \
				or box[3] < min_z or box[2] > z_after:
			continue
		# Bucket scan widened by this group's kind radius (its soldiers share group.kind).
		var lo_x: int = bullet_x - BattleRules.HIT_RADIUS - rs[k]
		var hi_x: int = bullet_x + BattleRules.HIT_RADIUS + rs[k]
		var minb: int = minbs[k]
		var g_lists: Array = lists[k]
		var first: int = (lo_x / X_BUCKET_SIZE if lo_x >= 0 \
				else -((-lo_x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)) - minb
		var last: int = (hi_x / X_BUCKET_SIZE if hi_x >= 0 \
				else -((-hi_x + X_BUCKET_SIZE - 1) / X_BUCKET_SIZE)) - minb
		var ll: int = g_lists.size()
		if first < 0:
			first = 0
		if last >= ll:
			last = ll - 1
		var zs: PackedInt32Array = zs_all[k]
		var xs: PackedInt32Array = xs_all[k]
		var ids: PackedInt32Array = ids_all[k]
		var kinds: PackedInt32Array = kinds_all[k]
		var hps: PackedInt32Array = hps_all[k]
		for b: int in range(first, last + 1):
			var idxs: PackedInt32Array = g_lists[b]
			var ln: int = idxs.size()
			if ln == 0:
				continue
			# Head/tail z checks: a whole bucket below min_z is skipped, a whole bucket
			# above min_z needs no binary search; the split case binary searches.
			var index: int = 0
			if zs[idxs[0]] >= min_z:
				pass
			elif zs[idxs[ln - 1]] < min_z:
				continue
			else:
				var lo: int = 0
				var hi: int = ln
				while lo < hi:
					var mid: int = (lo + hi) / 2
					if zs[idxs[mid]] < min_z:
						lo = mid + 1
					else:
						hi = mid
				index = lo
			if best != -1 and zs[idxs[index]] > target_z:
				continue
			while index < ln:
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
					best = (k << GROUP_SHIFT) | si
				break
	return best

## Probe/reference entry point (game/dev/fire_probe.gd): builds the context per call
## and scans with it. BattleWorld.step goes through update -> _first_hit_scan with the
## context built once per tick; both share the same scan.
static func _first_hit(groups: Array[EnemyGroup], bucket_indexes: Array[Dictionary],
		bounds: Array[PackedInt32Array], hp_locals: Array[PackedInt32Array],
		bullet_x: int, z_before: int, z_after: int) -> int:
	var ctx: Array = _hit_ctx(groups, bucket_indexes, bounds, hp_locals, groups.size())
	return _first_hit_scan(ctx, bullet_x, z_before, z_after)