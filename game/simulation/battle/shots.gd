class_name Shots extends RefCounted
## Struct-of-arrays bullets (ADR-0015), in id order. canonical row(i) is [id, x, z, z0, owner, dmg].

var id: PackedInt32Array = PackedInt32Array()
var x: PackedInt32Array = PackedInt32Array()
var z: PackedInt32Array = PackedInt32Array()
var z0: PackedInt32Array = PackedInt32Array()
var owner: PackedInt32Array = PackedInt32Array()
var dmg: PackedInt32Array = PackedInt32Array()
var pierce: PackedInt32Array = PackedInt32Array()  # ADR-0023: hits left after the next one
var splash: PackedInt32Array = PackedInt32Array()  # ADR-0023: splash damage on hit
var armor: PackedInt32Array = PackedInt32Array()  # ADR-0023: percent dealt to shields (0 = a quarter)

func size() -> int:
	return id.size()

func is_empty() -> bool:
	return id.is_empty()

func add(p_id: int, p_x: int, p_z: int, p_owner: int, p_dmg: int = 10, p_pierce: int = 0, p_splash: int = 0, p_armor: int = 0) -> int:
	pierce.append(p_pierce)
	splash.append(p_splash)
	armor.append(p_armor)
	id.append(p_id)
	x.append(p_x)
	z.append(p_z)
	z0.append(p_z)
	owner.append(p_owner)
	dmg.append(p_dmg)
	return id.size() - 1

## Keeps bullet i when keep[i] != 0, in order.
func compact(keep: PackedByteArray) -> void:
	var w: int = 0
	for r: int in id.size():
		if keep[r] == 0:
			continue
		if w != r:
			id[w] = id[r]; x[w] = x[r]; z[w] = z[r]; z0[w] = z0[r]; owner[w] = owner[r]; dmg[w] = dmg[r]
			pierce[w] = pierce[r]; splash[w] = splash[r]; armor[w] = armor[r]
		w += 1
	id.resize(w); x.resize(w); z.resize(w); z0.resize(w); owner.resize(w); dmg.resize(w)
	pierce.resize(w); splash.resize(w); armor.resize(w)

func row(i: int) -> Array:
	if pierce[i] != 0 or splash[i] != 0 or armor[i] != 0:
		return [id[i], x[i], z[i], z0[i], owner[i], dmg[i], pierce[i], splash[i], armor[i]]
	return [id[i], x[i], z[i], z0[i], owner[i], dmg[i]]

func rows() -> Array:
	var out: Array = []
	for i: int in id.size():
		out.append(row(i))
	return out
