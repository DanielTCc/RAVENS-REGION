class_name ResourceSource
extends RefCounted
## Instancia de una fuente de recursos en el mundo (estado mutable).

var id: int = 0
var def: ResourceDef
var position: Vector2 = Vector2.ZERO
var amount: float = 0.0
var cooldown_left: int = 0


func _init(source_id: int = 0, resource_def: ResourceDef = null, pos: Vector2 = Vector2.ZERO) -> void:
	id = source_id
	def = resource_def
	position = pos
	if def:
		amount = clampf(def.initial_amount, 0.0, def.capacity)


func is_empty() -> bool:
	return amount <= 0.0


## Extrae hasta `requested` unidades. Devuelve lo que realmente se obtuvo.
func consume(requested: float) -> float:
	var taken := minf(requested, amount)
	amount -= taken
	if amount <= 0.0:
		amount = 0.0
		cooldown_left = def.depleted_cooldown_ticks
	return taken


## Regenera un tick ([param regen_mult] viene de la estación y el clima). Devuelve true si la fuente pasó de vacía a disponible.
func tick(regen_mult: float = 1.0) -> bool:
	if cooldown_left > 0:
		cooldown_left -= 1
		return false
	var was_empty := is_empty()
	amount = minf(def.capacity, amount + def.regen_per_tick * regen_mult)
	return was_empty and not is_empty()


func to_dict() -> Dictionary:
	return {
		"id": id,
		"def": String(def.id),
		"x": position.x,
		"y": position.y,
		"amount": amount,
		"cooldown_left": cooldown_left,
	}


func load_dict(data: Dictionary) -> void:
	id = int(data.get("id", id))
	position = Vector2(float(data.get("x", position.x)), float(data.get("y", position.y)))
	amount = clampf(float(data.get("amount", amount)), 0.0, def.capacity)
	cooldown_left = int(data.get("cooldown_left", 0))
