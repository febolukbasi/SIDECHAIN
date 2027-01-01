class_name Tunables
## Lists, saves and loads any object's @export_range numbers and @export bools.
## Loaded values are type-checked and clamped, so saved files can be untrusted.


static func list(obj: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var group := ""
	for p: Dictionary in obj.get_property_list():
		if p.usage & PROPERTY_USAGE_GROUP:
			group = p.name
		elif p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR:
			if p.type == TYPE_BOOL:
				out.append({name = p.name, group = group, is_bool = true})
			elif p.hint == PROPERTY_HINT_RANGE:
				var h: PackedStringArray = p.hint_string.split(",")
				out.append({name = p.name, group = group, is_bool = false,
					min = h[0].to_float(), max = h[1].to_float(), step = h[2].to_float()})
	return out


static func to_dict(obj: Object) -> Dictionary:
	var d := {}
	for t in list(obj):
		d[t.name] = obj.get(t.name)
	return d


static func from_dict(obj: Object, data: Variant) -> void:
	if data is not Dictionary:
		return
	for t in list(obj):
		var v: Variant = data.get(t.name)
		if t.is_bool and v is bool:
			obj.set(t.name, v)
		elif not t.is_bool and (v is float or v is int) and is_finite(v):
			obj.set(t.name, clampf(v, t.min, t.max))
