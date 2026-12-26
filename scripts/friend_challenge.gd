extends RefCounted

const PREFIX := "STACKEM1:"
const MAX_CODE := 1000000
const Groups = preload("res://architecture_groups.json")

static func encode(pieces: Array, height: int, variant: int, auto_lock := false) -> String:
	var data := {"pieces":pieces, "height":height, "variant":variant, "auto_lock":auto_lock}
	data.merge(preload("res://game_modes.gd").legacy_rules(variant))
	if not _valid(data):
		return ""
	var code := PREFIX + Marshalls.raw_to_base64(var_to_bytes(data))
	return code if code.length() <= MAX_CODE else ""

static func decode(code: String) -> Dictionary:
	code = code.strip_edges()
	if not code.begins_with(PREFIX) or code.length() > MAX_CODE:
		return {}
	var payload := Marshalls.base64_to_raw(code.trim_prefix(PREFIX))
	if payload.is_empty():
		return {}
	var data = bytes_to_var(payload)
	return data if data is Dictionary and _valid(data) else {}

static func _valid(data: Dictionary) -> bool:
	if not preload("res://game_modes.gd").compatible_legacy(data):
		return false
	if data.has("auto_lock") and not data.auto_lock is bool:
		return false
	if not data.get("pieces") is Array or data.pieces.is_empty() or data.pieces.size() > 2000:
		return false
	if not data.get("height") is int or data.height < 0 or data.height > 999900 or data.get("variant") not in [1, 2]:
		return false
	var shapes := ["Rectangular slab"]
	for group in Groups.data.values():
		shapes.append_array(group)
	for piece in data.pieces:
		if not piece is Dictionary or not piece.has_all(["shape", "size", "scale", "angle", "basis", "band"]):
			return false
		if not piece.shape is String or piece.shape not in shapes or not piece.scale is Vector3 or not piece.basis is Basis:
			return false
		if not (piece.size is float or piece.size is int) or not (piece.angle is float or piece.angle is int) or not piece.band is int or piece.band < 0 or piece.band > 4:
			return false
		if not is_finite(piece.size) or piece.size <= 0.0 or piece.size > 10.0 or not is_finite(piece.angle) or absf(piece.angle) > 360.0:
			return false
		if not piece.scale.is_finite() or piece.scale.min_axis_index() < 0 or minf(piece.scale.x, minf(piece.scale.y, piece.scale.z)) <= 0.0 or maxf(piece.scale.x, maxf(piece.scale.y, piece.scale.z)) > 10.0:
			return false
		if not piece.basis.is_finite() or absf(piece.basis.determinant() - 1.0) > 0.01:
			return false
	return true
