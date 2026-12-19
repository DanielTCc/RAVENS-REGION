class_name NeedsState
extends RefCounted
## Estado mutable de las necesidades de un organismo. Lógica pura, sin nodos.

var defs: Dictionary = {}    # StringName -> NeedDef
var values: Dictionary = {}  # StringName -> float


func _init(need_defs: Array = []) -> void:
	for d in need_defs:
		defs[d.id] = d
		values[d.id] = clampf(d.initial_value, 0.0, d.max_value)


func get_value(id: StringName) -> float:
	return values.get(id, 0.0)


func change(id: StringName, delta: float) -> void:
	if not defs.has(id):
		return
	values[id] = clampf(values[id] + delta, 0.0, defs[id].max_value)


## Aplica el decaimiento de un tick a todas las necesidades.
## [param mults] (opcional) multiplica el decaimiento de cada una (estación, clima).
func decay(mults: Dictionary = {}) -> void:
	for id in defs:
		change(id, -defs[id].decay_per_tick * float(mults.get(id, 1.0)))


func is_urgent(id: StringName) -> bool:
	return defs.has(id) and values[id] < defs[id].urgent_threshold


func is_satisfied(id: StringName) -> bool:
	return defs.has(id) and values[id] >= defs[id].satisfied_threshold


## Devuelve la primera necesidad agotada (causa de muerte) o &"" si ninguna.
func depleted_need() -> StringName:
	for id in defs:
		if values[id] <= 0.0:
			return id
	return &""


## Necesidad urgente más baja en proporción a su máximo, o &"" si ninguna es urgente.
func most_urgent() -> StringName:
	var best: StringName = &""
	var best_ratio := INF
	for id in defs:
		if not is_urgent(id):
			continue
		var ratio: float = values[id] / defs[id].max_value
		if ratio < best_ratio:
			best_ratio = ratio
			best = id
	return best


func to_dict() -> Dictionary:
	var out := {}
	for id in values:
		out[String(id)] = values[id]
	return out


func load_dict(data: Dictionary) -> void:
	for key in data:
		var id := StringName(key)
		if defs.has(id):
			values[id] = clampf(float(data[key]), 0.0, defs[id].max_value)
