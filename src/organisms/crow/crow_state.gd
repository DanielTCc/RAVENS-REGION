class_name CrowState
extends RefCounted
## Estado mutable de un cuervo individual y su lógica de necesidades por tick.
##
## Toma de decisiones mínima (provisional): atiende la necesidad más urgente,
## va hacia la fuente no vacía más cercana que la satisface y la consume hasta
## quedar satisfecho. La energía se recupera descansando. Si cualquier
## necesidad llega a 0, el cuervo muere de forma permanente.
## La percepción y la memoria espacial reemplazarán el conocimiento total de
## las fuentes en una etapa posterior.

enum Action { IDLE, MOVING, CONSUMING, RESTING, DEAD }

var id: int = 0
var name: String = ""
var def: CrowDef
var needs: NeedsState
var position: Vector2 = Vector2.ZERO
var action: Action = Action.IDLE
## Necesidad que se está atendiendo (&"" si ninguna).
var goal_need: StringName = &""
## Id de la fuente objetivo, -1 si ninguna.
var target_source_id: int = -1
var alive: bool = true
var death_cause: StringName = &""
var death_tick: int = -1
var age_ticks: int = 0


func _init(crow_id: int = 0, crow_def: CrowDef = null, pos: Vector2 = Vector2.ZERO) -> void:
	id = crow_id
	def = crow_def
	position = pos
	needs = NeedsState.new(def.needs if def else [])


## Avanza un tick. `world` debe exponer find_nearest_source(kind, pos) y
## get_source(id), y log_event(type, data). Devuelve false si el cuervo está muerto.
func tick(world, tick_index: int) -> bool:
	if not alive:
		return false
	age_ticks += 1
	needs.decay()
	_choose_action(world)
	_perform_action(world)
	var cause := needs.depleted_need()
	if cause != &"":
		_die(world, cause, tick_index)
		return false
	return true


func _choose_action(world) -> void:
	# Seguir con la necesidad actual hasta satisfacerla.
	if goal_need != &"" and not needs.is_satisfied(goal_need):
		if goal_need == def.rest_need:
			action = Action.RESTING
			return
		var current = world.get_source(target_source_id)
		if current != null and not current.is_empty():
			return
		# La fuente se agotó: buscar otra.
		if _target_nearest(world, goal_need):
			return
	goal_need = needs.most_urgent()
	target_source_id = -1
	if goal_need == &"":
		action = Action.IDLE
	elif goal_need == def.rest_need:
		action = Action.RESTING
	elif not _target_nearest(world, goal_need):
		# No conoce ninguna fuente disponible: espera.
		action = Action.IDLE


func _target_nearest(world, need_id: StringName) -> bool:
	var source = world.find_nearest_source(need_id, position)
	if source == null:
		target_source_id = -1
		return false
	target_source_id = source.id
	action = Action.MOVING
	return true


func _perform_action(world) -> void:
	match action:
		Action.RESTING:
			needs.change(def.rest_need, def.rest_recovery_per_tick)
		Action.MOVING, Action.CONSUMING:
			var source = world.get_source(target_source_id)
			if source == null:
				action = Action.IDLE
				return
			var dist := position.distance_to(source.position)
			if dist > def.reach_distance:
				action = Action.MOVING
				position = position.move_toward(source.position, def.move_speed)
				needs.change(def.rest_need, -def.move_energy_cost_per_tick)
			else:
				action = Action.CONSUMING
				var taken: float = source.consume(def.intake_per_tick)
				needs.change(goal_need, taken * source.def.nutrition_per_unit)
				if source.is_empty():
					world.log_event(&"resource_depleted", {"source": source.id, "by": id})


func _die(world, cause: StringName, tick_index: int) -> void:
	alive = false
	action = Action.DEAD
	death_cause = cause
	death_tick = tick_index
	goal_need = &""
	target_source_id = -1
	world.log_event(&"crow_died", {
		"crow": id,
		"name": name,
		"cause": String(cause),
		"age_ticks": age_ticks,
		"x": position.x,
		"y": position.y,
	})


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"species": String(def.species_id),
		"x": position.x,
		"y": position.y,
		"action": action,
		"goal_need": String(goal_need),
		"target_source_id": target_source_id,
		"alive": alive,
		"death_cause": String(death_cause),
		"death_tick": death_tick,
		"age_ticks": age_ticks,
		"needs": needs.to_dict(),
	}


func load_dict(data: Dictionary) -> void:
	id = int(data.get("id", id))
	name = String(data.get("name", name))
	position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	action = int(data.get("action", Action.IDLE)) as Action
	goal_need = StringName(data.get("goal_need", ""))
	target_source_id = int(data.get("target_source_id", -1))
	alive = bool(data.get("alive", true))
	death_cause = StringName(data.get("death_cause", ""))
	death_tick = int(data.get("death_tick", -1))
	age_ticks = int(data.get("age_ticks", 0))
	needs.load_dict(data.get("needs", {}))
