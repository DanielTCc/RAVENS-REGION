class_name CrowState
extends RefCounted
## Estado mutable de un cuervo individual y su ciclo por tick:
## necesidades -> percepción -> memoria -> decisión -> conducta -> muerte.
##
## El cuervo no conoce el mundo: solo lo que percibe en su radio y lo que
## recuerda, con una fiabilidad que decae. Puede equivocarse (volar a una
## fuente que ya se vació), quedarse sin recursos y morir para siempre.

## Actividad física visible (para la vista y el registro).
## HANDLING: usa algo con el pico (abre una nuez, saca larvas, entierra).
enum Action { IDLE, MOVING, CONSUMING, RESTING, DEAD, EXPLORING, HANDLING }
## Resultado de ejecutar un tick de conducta.
enum Status { RUNNING, DONE, FAILED }

const BEHAVIOR_SEEK := &"seek_resource"
const BEHAVIOR_REST := &"rest"
const BEHAVIOR_EXPLORE := &"explore"
const BEHAVIOR_IDLE := &"idle"
## Fuente de la comida en curso cuando pasta (no es una ResourceSource).
const PASTURE := -2

var id: int = 0
var name: String = ""
var def: CrowDef
var needs: NeedsState
var memory: SpatialMemory
## Lo aprendido usando objetos del mundo y los lugares que le sirven.
var knowledge: CrowKnowledge
## Lo que lleva en el pico: &"" nada, &"nut" una nuez, &"twig" una ramita.
var carrying: StringName = &""
## Tarea en curso de una conducta de interacción (ver CrowInteractions).
var task_phase: StringName = &""
var task_method: StringName = &""
var task_target: Vector2 = Vector2.INF
var task_item: int = -1
var task_tree: Vector2i = Vector2i(-1, -1)
var task_ticks: int = 0
var task_since: int = 0
var task_attempts: int = 0
var task_gain: float = 0.0
## Objetos sueltos a la vista y árboles del último repaso (no se persisten).
var perceived_items: Array[WorldItem] = []
var seen_trees: Array[Vector2i] = []
## Flujo aleatorio propio (decisiones, exploración). Determinista por semilla.
var rng := RandomNumberGenerator.new()
var position: Vector2 = Vector2.ZERO
var action: Action = Action.IDLE

## Intención actual: id de la acción elegida por el decisor (&"" si ninguna).
var intent: StringName = &""
## Conducta que ejecuta la intención y su parámetro (p. ej. la necesidad).
var behavior: StringName = &""
var behavior_param: StringName = &""
## Necesidad que se está atendiendo (&"" si ninguna). Atajo de behavior_param.
var goal_need: StringName = &""
## Id de la fuente objetivo, -1 si ninguna.
var target_source_id: int = -1
## Destino de exploración, INF si ninguno.
var explore_target: Vector2 = Vector2.INF
## Tick en que empezó la intención actual.
var intent_since: int = 0

## Camino actual (puntos de mundo) y destino para el que se calculó.
var path: PackedVector2Array = PackedVector2Array()
var path_goal: Vector2 = Vector2.INF
## Multiplicadores de velocidad y gasto al moverse (galope). No se persisten:
## cada conducta los fija en cada tick.
var speed_mult: float = 1.0
var move_cost_mult: float = 1.0
## Observaciones del último escaneo de percepción (no se persisten).
var perceived: Array[Dictionary] = []
var perception_radius: float = 0.0
## Cache de la entrada "unexplored" del decisor (no se persiste).
var unexplored_cache: float = 0.0
var unexplored_tick: int = -1
## Puntajes de la última decisión, para depurar y mostrar (no se persisten).
var last_scores: Dictionary = {}

## Estadísticas de vida (para la historia). Claves: meals, drinks,
## discovered, found_empty, distance, decisions.
## Con objetos: nuts_opened, nuts_failed, grubs, tools_made, cached,
## caches_retrieved, caches_lost, caches_stolen (robados a otros).
var stats := {"meals": 0, "drinks": 0, "discovered": 0, "found_empty": 0, "distance": 0.0, "decisions": 0,
		"nuts_opened": 0, "nuts_failed": 0, "grubs": 0, "tools_made": 0, "cached": 0,
		"caches_retrieved": 0, "caches_lost": 0, "caches_stolen": 0}
## Lo consumido en la comida o bebida en curso y de qué fuente.
var _session_gain := 0.0
var _session_source := -1
var _session_need: StringName = &""

## Lugar elegido para dormir o descansar (árbol o tierra firme), INF si ninguno.
var rest_spot: Vector2 = Vector2.INF
var _rest_fallback := false

var alive: bool = true
var death_cause: StringName = &""
var death_tick: int = -1
var age_ticks: int = 0
## Descomposición del cuerpo después de morir: 0 = recién muerto, 1 = ya no queda nada.
var decomposition: float = 0.0
## True cuando el cuerpo terminó de descomponerse (ya no se dibuja).
var remains_gone: bool = false


func _init(crow_id: int = 0, crow_def: CrowDef = null, pos: Vector2 = Vector2.ZERO) -> void:
	id = crow_id
	def = crow_def
	position = pos
	needs = NeedsState.new(def.needs if def else [])
	memory = SpatialMemory.new(def.memory if def else null)
	knowledge = CrowKnowledge.new(def.interactions if def else null)


## Avanza un tick. `world` es un EcosystemState. Devuelve false si está muerto.
func tick(world, tick_index: int) -> bool:
	if not alive:
		_decompose(world)
		return false
	age_ticks += 1
	needs.decay(world.decay_multipliers(needs.defs.keys()))
	perceive(world, tick_index)
	_decide(world, tick_index)
	var was_consuming := action == Action.CONSUMING
	var status := _run_behavior(world, tick_index)
	if was_consuming and action != Action.CONSUMING:
		_end_meal(world)
	if status != Status.RUNNING:
		_end_intent()
	var cause := needs.depleted_need()
	if cause != &"":
		_die(world, cause, tick_index)
		return false
	return true


# --- Percepción y memoria --------------------------------------------------

## Escanea el entorno según la percepción de la especie y lo recuerda.
func perceive(world, tick_index: int) -> void:
	if def.perception == null:
		return
	if def.perception.interval_ticks > 1 and (tick_index + id) % def.perception.interval_ticks != 0:
		return
	perception_radius = Perception.effective_radius(def.perception, world, position, tick_index)
	perceived = filter_usable(Perception.scan(world, position, perception_radius, tick_index))
	var changes := memory.update_from_perception(perceived, position, perception_radius, tick_index)
	memory.mark_seen_area(position, perception_radius, world.cell_size(), tick_index)
	for source_id in changes.discovered:
		stats.discovered += 1
		var e: Dictionary = memory.entries[source_id]
		world.log_event(&"source_discovered", {
			"crow": id, "source": source_id, "kind": String(e.kind),
			"x": e.position.x, "y": e.position.y})
	for source_id in memory.forget(tick_index):
		world.log_event(&"source_forgotten", {"crow": id, "source": source_id})
	CrowInteractions.perceive(self, world, tick_index)


## Lo que le sirve de lo percibido. El cuervo usa todas las fuentes; otras
## especies ignoran las que no pueden aprovechar (ver AnimalState).
func filter_usable(observations: Array[Dictionary]) -> Array[Dictionary]:
	return observations


## Necesidad que está saciando ahora (vacío si no come ni bebe). Solo lectura.
func consuming_need() -> StringName:
	return _session_need if action == Action.CONSUMING else &""


# --- Decisión --------------------------------------------------------------

## Elige la intención con el decisor por utilidad de la especie. Sin
## decisor, regla mínima: atender la necesidad urgente más baja.
func _decide(world, tick_index: int) -> void:
	if def.decide_interval_ticks > 1 and intent != &"" and (tick_index + id) % def.decide_interval_ticks != 0:
		return
	if def.brain != null:
		var choice := UtilityBrain.choose(def.brain, make_context(world, tick_index), intent, rng)
		last_scores = choice.scores
		var chosen: ActionDef = choice.action
		if chosen != null and chosen.id != intent:
			_start_intent(world, chosen.id, chosen.behavior, chosen.param, tick_index, choice.score)
		return
	var urgent := needs.most_urgent()
	if intent != &"":
		# Solo interrumpe si otra necesidad está mucho peor que la actual.
		if urgent == &"" or urgent == goal_need or goal_need == &"":
			return
		if _ratio(urgent) * 2.0 > _ratio(goal_need):
			return
	if urgent == &"":
		_start_intent(world, &"idle", BEHAVIOR_IDLE, &"", tick_index, 0.0)
	elif urgent == def.rest_need:
		_start_intent(world, &"rest", BEHAVIOR_REST, urgent, tick_index, 0.0)
	else:
		_start_intent(world, StringName("seek_%s" % urgent), BEHAVIOR_SEEK, urgent, tick_index, 0.0)


## Entradas del decisor. Las especies con conductas propias lo reemplazan.
func make_context(world, tick_index: int) -> CrowContext:
	return CrowContext.new(self, world, tick_index)


func _ratio(need: StringName) -> float:
	return needs.get_value(need) / needs.defs[need].max_value


func _start_intent(world, intent_id: StringName, behavior_id: StringName, param: StringName, tick_index: int, score: float) -> void:
	var previous := intent
	intent = intent_id
	behavior = behavior_id
	behavior_param = param
	goal_need = param if behavior_id == BEHAVIOR_SEEK or behavior_id == BEHAVIOR_REST else &""
	if CrowInteractions.BEHAVIORS.has(behavior_id) and param != &"":
		goal_need = param
	_reset_task()
	target_source_id = -1
	explore_target = Vector2.INF
	intent_since = tick_index
	_clear_rest_spot()
	clear_path()
	if previous != intent_id and behavior_id != BEHAVIOR_IDLE:
		stats.decisions += 1
		world.log_event(&"decision", {
			"crow": id, "intent": String(intent_id), "from": String(previous),
			"score": snappedf(score, 0.001)})


## Cierra la comida o bebida en curso y la registra.
func _end_meal(world) -> void:
	if _session_source != -1 and _session_gain > 0.0:
		if _session_need == &"thirst":
			stats.drinks += 1
		else:
			stats.meals += 1
		var data := {"crow": id, "need": String(_session_need), "source": _session_source,
				"gain": snappedf(_session_gain, 0.1), "value": snappedf(needs.get_value(_session_need), 0.1)}
		if _session_source == PASTURE:
			data["pasture"] = true
		world.log_event(&"fed", data)
	_session_gain = 0.0
	_session_source = -1
	_session_need = &""


func _end_intent() -> void:
	intent = &""
	behavior = &""
	behavior_param = &""
	goal_need = &""
	target_source_id = -1
	explore_target = Vector2.INF
	_reset_task()
	_clear_rest_spot()
	clear_path()


## Deja la tarea de interacción a medias (lo que lleva en el pico lo conserva).
func _reset_task() -> void:
	task_phase = &""
	task_method = &""
	task_target = Vector2.INF
	task_item = -1
	task_tree = Vector2i(-1, -1)
	task_ticks = 0
	task_attempts = 0
	task_gain = 0.0


func _clear_rest_spot() -> void:
	rest_spot = Vector2.INF
	_rest_fallback = false


# --- Conductas -------------------------------------------------------------

func _run_behavior(world, tick_index: int) -> Status:
	speed_mult = 1.0
	move_cost_mult = 1.0
	match behavior:
		BEHAVIOR_SEEK:
			return _seek_resource(world, tick_index)
		BEHAVIOR_REST:
			if not _go_to_rest_spot(world):
				return Status.RUNNING
			action = Action.RESTING
			needs.change(def.rest_need, def.rest_recovery_per_tick)
			# Con decisor, descansar sigue hasta que otra acción gane;
			# sin decisor, hasta quedar satisfecho.
			if def.brain == null and needs.is_satisfied(def.rest_need):
				return Status.DONE
			return Status.RUNNING
		BEHAVIOR_EXPLORE:
			return _explore(world, tick_index)
		CrowInteractions.BEHAVIOR_NUTS, CrowInteractions.BEHAVIOR_PROBE, CrowInteractions.BEHAVIOR_CACHE:
			return CrowInteractions.run(self, world, tick_index) as Status
		BEHAVIOR_IDLE, &"":
			action = Action.IDLE
			# Las especies que deciden cada varios ticks se quedan quietas hasta
			# la próxima decisión (si no, volverían a decidir en cada tick).
			if behavior == BEHAVIOR_IDLE and def.decide_interval_ticks > 1:
				return Status.RUNNING
			return Status.DONE
	return _run_species_behavior(world, tick_index)


## Conductas propias de otras especies (ver AnimalState). El cuervo no tiene.
func _run_species_behavior(_world, _tick_index: int) -> Status:
	action = Action.IDLE
	return Status.DONE


# --- Dormir y descansar ------------------------------------------------------

## Va al lugar de descanso. Devuelve true cuando ya está ahí.
func _go_to_rest_spot(world) -> bool:
	if world.grid == null:
		return true
	if rest_spot == Vector2.INF:
		rest_spot = find_rest_spot(world, def.sleep_spot)
	elif _exhausted() and not _rest_fallback:
		# Sin fuerzas para llegar al árbol: se queda en la tierra firme más cercana.
		_rest_fallback = true
		rest_spot = find_rest_spot(world, &"land")
		clear_path()
	if position.distance_to(rest_spot) <= def.reach_distance:
		return true
	action = Action.MOVING
	if not travel_to(world, rest_spot):
		# No llega: prueba en tierra firme y, si tampoco, descansa donde está.
		if not _rest_fallback:
			_rest_fallback = true
			rest_spot = find_rest_spot(world, &"land")
		else:
			rest_spot = position
		clear_path()
	return false


## Lugar para dormir según [param kind]: el árbol más cercano (&"tree") o la
## tierra firme más cercana (&"land"). Nunca una celda de agua. Sin árbol a
## mano, tierra firme; sin nada, donde está.
func find_rest_spot(world, kind: StringName) -> Vector2:
	var grid: WorldGrid = world.grid
	if grid == null:
		return position
	var radius := def.sleep_search_radius
	if _exhausted():
		radius = minf(radius, 48.0)
	if kind == &"tree":
		var tree := grid.nearest_cell(position, radius, grid.has_tree)
		if tree.x >= 0:
			return grid.cell_to_world(tree)
	var here := grid.world_to_cell(position)
	if grid.is_passable(here) and not grid.is_water(here):
		return position
	var land := grid.nearest_cell(position, radius * 2.0,
			func(c: Vector2i) -> bool: return grid.is_passable(c) and not grid.is_water(c))
	return grid.cell_to_world(land) if land.x >= 0 else position


## Muy cansado: ya no puede ir lejos a buscar dónde dormir.
func _exhausted() -> bool:
	var n: NeedDef = needs.defs.get(def.rest_need)
	return n != null and needs.get_value(def.rest_need) < n.urgent_threshold * 0.5


## True si está descansando en un árbol (la vista lo dibuja en la copa).
func is_perched(world) -> bool:
	if action != Action.RESTING or world.grid == null or def.sleep_spot != &"tree":
		return false
	return world.grid.has_tree(world.grid.world_to_cell(position))


## Busca y consume una fuente recordada de [member behavior_param]. Si no
## recuerda ninguna útil, explora para encontrarla.
func _seek_resource(world, tick_index: int) -> Status:
	var need := behavior_param
	if needs.is_satisfied(need):
		return Status.DONE
	_retarget(need, tick_index)
	if target_source_id == -1:
		var st := _explore(world, tick_index)
		return Status.RUNNING if st != Status.FAILED else Status.FAILED
	var entry: Dictionary = memory.entries[target_source_id]
	if position.distance_to(entry.position) > def.reach_distance:
		action = Action.MOVING
		if not travel_to(world, entry.position):
			# Inalcanzable: lo descarta de la memoria para no insistir.
			memory.entries.erase(target_source_id)
			target_source_id = -1
		return Status.RUNNING
	# Llegó: lo que encuentra es la realidad, no el recuerdo.
	var source: ResourceSource = world.get_source(target_source_id)
	if source == null or source.is_empty():
		action = Action.IDLE
		stats.found_empty += 1
		world.log_event(&"found_empty_source", {"crow": id, "source": target_source_id,
				"kind": String(entry.kind), "x": entry.position.x, "y": entry.position.y})
		target_source_id = -1
		return Status.RUNNING
	if action != Action.CONSUMING or _session_source != source.id:
		_end_meal(world)
		_session_source = source.id
		_session_need = need
	action = Action.CONSUMING
	var taken: float = source.consume(def.intake_per_tick)
	needs.change(need, taken * source.def.nutrition_per_unit)
	_session_gain += taken * source.def.nutrition_per_unit
	entry.amount = source.amount
	entry.seen_tick = tick_index
	if source.is_empty():
		world.log_event(&"resource_depleted", {"source": source.id, "by": id})
	return Status.RUNNING


## Elige o cambia la fuente objetivo según la memoria. Cambia de objetivo
## solo si el actual parece vacío o hay uno claramente mejor.
func _retarget(need: StringName, tick_index: int) -> void:
	var scale := def.memory.exploration_distance_scale if def.memory else 160.0
	# Cuanto más apremia la necesidad, menos exigente con lo que espera encontrar.
	var min_fill := memory.def.min_expected_fill * _ratio(need)
	var best := memory.best_source(need, position, tick_index, scale, min_fill)
	if best.is_empty():
		target_source_id = -1
		return
	if target_source_id == best.entry.source_id:
		return
	if target_source_id != -1 and memory.entries.has(target_source_id):
		var cur: Dictionary = memory.entries[target_source_id]
		var cur_fill := memory.expected_fill(cur, tick_index)
		var cur_score := cur_fill / (1.0 + position.distance_to(cur.position) / scale)
		if cur_fill >= min_fill and cur_fill > 0.0 and best.score < cur_score * 1.25:
			return
	target_source_id = best.entry.source_id
	explore_target = Vector2.INF
	clear_path()


## Vuela hacia una región poco vista. DONE al llegar.
func _explore(world, tick_index: int) -> Status:
	if explore_target == Vector2.INF:
		var samples := def.memory.exploration_samples if def.memory else 12
		var candidates: Array[Vector2] = world.random_points(position, samples, rng)
		if candidates.is_empty():
			return Status.FAILED
		explore_target = memory.pick_exploration_target(candidates, position, world.cell_size(), tick_index, rng)
	action = Action.EXPLORING
	if position.distance_to(explore_target) <= def.reach_distance:
		explore_target = Vector2.INF
		return Status.DONE
	if not travel_to(world, explore_target):
		explore_target = Vector2.INF
	return Status.RUNNING


# --- Movimiento ------------------------------------------------------------

## Avanza un tick hacia [param target] siguiendo un camino de la cuadrícula.
## La velocidad se divide por el costo del terreno actual. Devuelve false si
## no existe camino.
func travel_to(world, target: Vector2) -> bool:
	if path_goal != target or path.is_empty():
		path = world.find_path(position, target)
		path_goal = target
		if path.is_empty():
			path_goal = Vector2.INF
			return false
	var cost: float = world.move_cost_at(position)
	var start := position
	var budget := def.move_speed * speed_mult / cost
	while budget > 0.0 and not path.is_empty():
		var waypoint := path[0]
		var d := position.distance_to(waypoint)
		if d <= budget:
			position = waypoint
			budget -= d
			path.remove_at(0)
		else:
			position = position.move_toward(waypoint, budget)
			budget = 0.0
	needs.change(def.rest_need, -def.move_energy_cost_per_tick * cost * move_cost_mult)
	stats.distance += start.distance_to(position)
	return true


func clear_path() -> void:
	path = PackedVector2Array()
	path_goal = Vector2.INF


# --- Muerte y persistencia -------------------------------------------------

func _die(world, cause: StringName, tick_index: int) -> void:
	_end_meal(world)
	CrowInteractions.drop_carried(self, world)
	alive = false
	action = Action.DEAD
	death_cause = cause
	death_tick = tick_index
	_end_intent()
	world.log_event(death_event(), {
		"crow": id,
		"name": name,
		"cause": String(cause),
		"age_ticks": age_ticks,
		"x": position.x,
		"y": position.y,
	})


## Lo mata algo de afuera (un rayo del jugador, por ejemplo). Devuelve si estaba vivo.
func kill(world, cause: StringName) -> bool:
	if not alive:
		return false
	_die(world, cause, world.current_tick)
	return true


## Tipo del evento de muerte (cada especie puede tener el suyo).
func death_event() -> StringName:
	return &"crow_died"


## El cuerpo se descompone más rápido con calor y casi nada con helada.
func _decompose(world) -> void:
	if remains_gone or def.corpse_decay_ticks <= 0:
		return
	decomposition = minf(1.0, decomposition + world.decomposition_rate() / float(def.corpse_decay_ticks))
	if decomposition >= 1.0:
		remains_gone = true
		world.log_event(&"remains_gone", {"crow": id, "name": name, "x": position.x, "y": position.y})


func to_dict() -> Dictionary:
	# null marca "sin destino"; el ternario mezcla tipos a propósito.
	@warning_ignore("incompatible_ternary")
	return {
		"id": id,
		"name": name,
		"species": String(def.species_id),
		"x": position.x,
		"y": position.y,
		"action": action,
		"intent": String(intent),
		"behavior": String(behavior),
		"behavior_param": String(behavior_param),
		"intent_since": intent_since,
		"target_source_id": target_source_id,
		"explore_x": explore_target.x if explore_target != Vector2.INF else null,
		"explore_y": explore_target.y if explore_target != Vector2.INF else null,
		"alive": alive,
		"death_cause": String(death_cause),
		"death_tick": death_tick,
		"age_ticks": age_ticks,
		"decomposition": decomposition,
		"remains_gone": remains_gone,
		"rest_spot": [rest_spot.x, rest_spot.y] if rest_spot != Vector2.INF else null,
		"rest_fallback": _rest_fallback,
		"needs": needs.to_dict(),
		"memory": memory.to_dict(),
		"knowledge": knowledge.to_dict(),
		"carrying": String(carrying),
		"task": _task_to_dict(),
		"stats": stats.duplicate(),
		# Camino y comida en curso: sin ellos, un mundo cargado no seguiría
		# exactamente igual que el original.
		"path": _path_to_array(),
		"path_goal": [path_goal.x, path_goal.y] if path_goal != Vector2.INF else null,
		"session": {"gain": _session_gain, "source": _session_source, "need": String(_session_need)},
		# Como texto: JSON guarda números como float y perdería precisión.
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
	}


func load_dict(data: Dictionary) -> void:
	id = int(data.get("id", id))
	name = String(data.get("name", name))
	position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	action = int(data.get("action", Action.IDLE)) as Action
	intent = StringName(data.get("intent", ""))
	behavior = StringName(data.get("behavior", ""))
	behavior_param = StringName(data.get("behavior_param", ""))
	goal_need = behavior_param if behavior == BEHAVIOR_SEEK or behavior == BEHAVIOR_REST else &""
	intent_since = int(data.get("intent_since", 0))
	target_source_id = int(data.get("target_source_id", -1))
	var ex = data.get("explore_x")
	var ey = data.get("explore_y")
	explore_target = Vector2(float(ex), float(ey)) if ex != null and ey != null else Vector2.INF
	alive = bool(data.get("alive", true))
	death_cause = StringName(data.get("death_cause", ""))
	death_tick = int(data.get("death_tick", -1))
	age_ticks = int(data.get("age_ticks", 0))
	decomposition = float(data.get("decomposition", 0.0))
	remains_gone = bool(data.get("remains_gone", false))
	var rs = data.get("rest_spot")
	rest_spot = Vector2(float(rs[0]), float(rs[1])) if rs is Array and rs.size() == 2 else Vector2.INF
	_rest_fallback = bool(data.get("rest_fallback", false))
	needs.load_dict(data.get("needs", {}))
	memory.load_dict(data.get("memory", {}))
	knowledge.load_dict(data.get("knowledge", {}))
	carrying = StringName(data.get("carrying", ""))
	_task_from_dict(data.get("task", {}))
	var st: Dictionary = data.get("stats", {})
	for k in stats:
		if st.has(k):
			if k == "distance":
				stats[k] = float(st[k])
			else:
				stats[k] = int(st[k])
	rng.seed = String(str(data.get("rng_seed", rng.seed))).to_int()
	rng.state = String(str(data.get("rng_state", rng.state))).to_int()
	clear_path()
	var pts: Array = data.get("path", [])
	for i in range(0, pts.size() - 1, 2):
		path.append(Vector2(float(pts[i]), float(pts[i + 1])))
	var goal = data.get("path_goal")
	if goal is Array and goal.size() == 2:
		path_goal = Vector2(float(goal[0]), float(goal[1]))
	var session: Dictionary = data.get("session", {})
	_session_gain = float(session.get("gain", 0.0))
	_session_source = int(session.get("source", -1))
	_session_need = StringName(session.get("need", ""))


func _task_to_dict() -> Dictionary:
	@warning_ignore("incompatible_ternary")
	return {
		"phase": String(task_phase), "method": String(task_method),
		"target": [task_target.x, task_target.y] if task_target != Vector2.INF else null,
		"item": task_item, "tree": [task_tree.x, task_tree.y], "ticks": task_ticks,
		"since": task_since, "attempts": task_attempts, "gain": task_gain,
		"seen_trees": seen_trees.map(func(c): return [c.x, c.y]),
	}


func _task_from_dict(t: Dictionary) -> void:
	_reset_task()
	task_phase = StringName(t.get("phase", ""))
	task_method = StringName(t.get("method", ""))
	var tt = t.get("target")
	task_target = Vector2(float(tt[0]), float(tt[1])) if tt is Array and tt.size() == 2 else Vector2.INF
	task_item = int(t.get("item", -1))
	var tree_cell = t.get("tree", [-1, -1])
	task_tree = Vector2i(int(tree_cell[0]), int(tree_cell[1])) if tree_cell is Array and tree_cell.size() == 2 else Vector2i(-1, -1)
	task_ticks = int(t.get("ticks", 0))
	task_since = int(t.get("since", 0))
	task_attempts = int(t.get("attempts", 0))
	task_gain = float(t.get("gain", 0.0))
	seen_trees.clear()
	for c in t.get("seen_trees", []):
		seen_trees.append(Vector2i(int(c[0]), int(c[1])))


func _path_to_array() -> Array:
	var out := []
	for p in path:
		out.append(p.x)
		out.append(p.y)
	return out
