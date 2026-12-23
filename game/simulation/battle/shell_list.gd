class_name ShellList extends RefCounted
## Struct-of-arrays gunner shells (ADR-0021), in id order. canonical row(i) is [id, x, z, fuse, owner].
## fuse > 0: aiming (lane fixed at x, not moving yet). fuse == 0: flying toward -z at SHELL_SPEED.

var id: PackedInt32Array = PackedInt32Array()
var x: PackedInt32Array = PackedInt32Array()
var z: PackedInt32Array = PackedInt32Array()
var fuse: PackedInt32Array = PackedInt32Array()
var owner: PackedInt32Array = PackedInt32Array()

func size() -> int:
	return id.size()

func is_empty() -> bool:
	return id.is_empty()

func add(p_id: int, p_x: int, p_z: int, p_fuse: int, p_owner: int) -> void:
	id.append(p_id)
	x.append(p_x)
	z.append(p_z)
	fuse.append(p_fuse)
	owner.append(p_owner)

## Keeps shell i when keep[i] != 0, in order.
func compact(keep: PackedByteArray) -> void:
	var w: int = 0
	for r: int in id.size():
		if keep[r] == 0:
			continue
		if w != r:
			id[w] = id[r]; x[w] = x[r]; z[w] = z[r]; fuse[w] = fuse[r]; owner[w] = owner[r]
		w += 1
	id.resize(w); x.resize(w); z.resize(w); fuse.resize(w); owner.resize(w)

func rows() -> Array:
	var out: Array = []
	for i: int in id.size():
		out.append([id[i], x[i], z[i], fuse[i], owner[i]])
	return out
