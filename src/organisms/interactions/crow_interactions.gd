class_name CrowInteractions
extends RefCounted
## Conductas con objetos del mundo que el cuervo elige con su decisor:
##
##   forage_nuts  conseguir una nuez (del suelo, de un escondite propio o de
##                uno ajeno que vio enterrar) y abrirla: a picotazos,
##                soltándola desde lo alto donde está o llevándola a una roca
##   probe_bark   sacar larvas de la corteza de un árbol con el pico o con una
##                ramita (que levanta del suelo o arranca del árbol y guarda)
##   cache_food   enterrar una nuez para después, a escondidas si aprendió que
##                otros cuervos le roban
##
## Cada intento termina en un resultado que alimenta lo aprendido
## (CrowKnowledge): qué técnica rinde más en su territorio. Funciones
## estáticas sobre el estado del cuervo; lógica pura y determinista.

const BEHAVIOR_NUTS := &"forage_nuts"
const BEHAVIOR_PROBE := &"probe_bark"
const BEHAVIOR_CACHE := &"cache_food"
const BEHAVIORS := [BEHAVIOR_NUTS, BEHAVIOR_PROBE, BEHAVIOR_CACHE]

## Fases de una tarea (CrowState.task_phase).
const PHASE_GET := &"get_nut"
const PHASE_DIG := &"dig"
const PHASE_OPEN := &"open"
const PHASE_TO_ROCK := &"to_rock"
const PHASE_GET_TWIG := &"get_twig"
const PHASE_BREAK := &"break_twig"
const PHASE_TO_TREE := &"to_tree"
const PHASE_PROBE := &"probe"
const PHASE_TO_SPOT := &"to_spot"
const PHASE_BURY := &"bury"

## Cada cuántos ticks repasa el terreno a la vista (robles, rocas, árboles).
const SCAN_INTERVAL := 10
## Cuánto da a cada estación la idea de guardar comida (primavera..invierno).
const CACHE_SEASON := [0.25, 0.6, 1.0, 0.35]


# --- Percepción ----------------------------------------------------------------

## Ve los objetos sueltos cerca y repasa el terreno: robles con nueces al pie,
## rocas donde partirlas y árboles para buscar larvas.
static func perceive(crow: CrowState, world, tick: int) -> void:
	if crow.def.interactions == null:
		return
	crow.perceived_items = world.visible_items(crow.position, crow.perception_radius)
	var grid: WorldGrid = world.grid
	if grid == null or (tick + crow.id) % SCAN_INTERVAL != 0:
		return
	var k: CrowKnowledge = crow.knowledge
	var trees: Array[Vector2i] = []
	for cell in grid.cells_in_radius(crow.position, crow.perception_radius):
		if grid.has_tree(cell):
			trees.append(cell)
		elif grid.is_passable(cell) and not grid.is_water(cell) and not k.rocks.has(cell):
			for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				var n: Vector2i = cell + d
				var t := grid.get_terrain(n)
				if t != null and t.id == &"rock":
					k.note_place(k.rocks, cell, grid.cell_to_world(n))
					break
	crow.seen_trees = trees
	for item in crow.perceived_items:
		if item.kind != WorldItem.NUT:
			continue
		var c := grid.world_to_cell(item.position)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var t := c + Vector2i(dx, dy)
				if grid.trees.get(t, -1) == EcosystemState.NUT_TREE and not k.nut_trees.has(t):
					k.note_place(k.nut_trees, t, tick)
					world.log_event(&"nut_tree_found", {"crow": crow.id, "x": t.x, "y": t.y})


# --- Entradas del decisor ------------------------------------------------------

## Qué tan a mano tiene una nuez [0, 1]. Con [param own] cuenta sus propios
## escondites y los ajenos (para comer); sin él, solo lo que está suelto.
static func nuts_known(crow: CrowState, world, tick: int, own: bool) -> float:
	if crow.def.interactions == null:
		return 0.0
	if crow.carrying == WorldItem.NUT:
		return 1.0
	for item in crow.perceived_items:
		if item.kind == WorldItem.NUT:
			return 1.0
	var k: CrowKnowledge = crow.knowledge
	if own and not k.own_caches().is_empty():
		return 0.85
	if own and not k.spotted_caches().is_empty():
		return 0.7
	if EcosystemState.NUT_DROP_CHANCE[SimTime.season(tick)] > 0.0 and world.grid != null \
			and k.nearest_place(k.nut_trees, crow.position, INF, world.cell_size(), tick).x >= 0:
		return 0.5
	return 0.0


## 1 si ve algún árbol que no revisó hace poco.
static func bark_known(crow: CrowState, tick: int) -> float:
	if crow.def.interactions == null:
		return 0.0
	for cell in crow.seen_trees:
		if not crow.knowledge.recently_checked(cell, tick):
			return 1.0
	return 0.0


## Ganas de guardar comida: está satisfecho, es época (otoño sobre todo),
## tiene lugar en la memoria y esconder le ha servido.
static func cache_drive(crow: CrowState, tick: int) -> float:
	var idef: InteractionsDef = crow.def.interactions
	if idef == null or not crow.needs.defs.has(&"hunger"):
		return 0.0
	var fed: float = crow.needs.get_value(&"hunger") / crow.needs.defs[&"hunger"].max_value
	var room := 1.0 - float(crow.knowledge.own_caches().size()) / maxf(1.0, idef.max_caches)
	var worth := 0.5 + 0.5 * crow.knowledge.expected(&"cache")
	return clampf(fed * fed * CACHE_SEASON[SimTime.season(tick)] * room * worth, 0.0, 1.0)


# --- Conductas -----------------------------------------------------------------

## Ejecuta un tick de una conducta de interacción. Devuelve un CrowState.Status.
static func run(crow: CrowState, world, tick: int) -> int:
	if crow.def.interactions == null:
		crow.action = CrowState.Action.IDLE
		return CrowState.Status.FAILED
	match crow.behavior:
		BEHAVIOR_NUTS:
			return _forage_nuts(crow, world, tick)
		BEHAVIOR_PROBE:
			return _probe_bark(crow, world, tick)
		BEHAVIOR_CACHE:
			return _cache_food(crow, world, tick)
	return CrowState.Status.FAILED


static func _forage_nuts(crow: CrowState, world, tick: int) -> int:
	if crow.carrying != WorldItem.NUT:
		var got := _acquire_nut(crow, world, tick, true)
		if got != CrowState.Status.DONE:
			return got
	if crow.task_phase != PHASE_OPEN and crow.task_phase != PHASE_TO_ROCK:
		_start_opening(crow, world, tick)
	return _open_nut(crow, world, tick)


## Consigue una nuez. RUNNING mientras va o desentierra, DONE cuando la tiene
## en el pico, FAILED si no sabe de ninguna.
static func _acquire_nut(crow: CrowState, world, tick: int, from_caches: bool) -> int:
	var k: CrowKnowledge = crow.knowledge
	if crow.task_phase == PHASE_DIG:
		return _dig(crow, world, tick)
	if crow.task_phase != PHASE_GET or not _target_still_valid(crow, world):
		if not _pick_nut_target(crow, world, tick, from_caches):
			return CrowState.Status.FAILED
	if crow.position.distance_to(crow.task_target) > crow.def.reach_distance:
		crow.action = CrowState.Action.MOVING
		if not crow.travel_to(world, crow.task_target):
			_forget_target(crow, world, tick)
		return CrowState.Status.RUNNING
	# Llegó.
	if crow.task_item == -1:
		# Era un roble recordado y no hay nueces a la vista.
		k.mark_checked(world.grid.world_to_cell(crow.task_target) if world.grid != null else Vector2i.ZERO, tick)
		crow.task_phase = &""
		return CrowState.Status.RUNNING
	if k.caches.has(crow.task_item):
		crow.task_phase = PHASE_DIG
		crow.task_ticks = 0
		return _dig(crow, world, tick)
	var item: WorldItem = world.remove_item(crow.task_item)
	crow.task_phase = &""
	crow.task_item = -1
	if item == null:
		return CrowState.Status.RUNNING
	_take_in_beak(crow, world, WorldItem.NUT)
	return CrowState.Status.DONE


static func _pick_nut_target(crow: CrowState, world, tick: int, from_caches: bool) -> bool:
	var k: CrowKnowledge = crow.knowledge
	crow.task_phase = PHASE_GET
	crow.task_ticks = 0
	crow.clear_path()
	var best: WorldItem = null
	for item in crow.perceived_items:
		if item.kind == WorldItem.NUT and (best == null or \
				item.position.distance_squared_to(crow.position) < best.position.distance_squared_to(crow.position)):
			best = item
	if best != null:
		crow.task_item = best.id
		crow.task_target = best.position
		return true
	if from_caches:
		for pool in [k.own_caches(), k.spotted_caches()]:
			var near := -1
			for id in pool:
				if near == -1 or k.caches[id].position.distance_squared_to(crow.position) \
						< k.caches[near].position.distance_squared_to(crow.position):
					near = id
			if near != -1:
				crow.task_item = near
				crow.task_target = k.caches[near].position
				return true
	if world.grid != null and EcosystemState.NUT_DROP_CHANCE[SimTime.season(tick)] > 0.0:
		var tree := k.nearest_place(k.nut_trees, crow.position, INF, world.cell_size(), tick)
		if tree.x >= 0:
			crow.task_item = -1
			crow.task_target = world.grid.cell_to_world(tree)
			return true
	crow.task_phase = &""
	return false


## El objetivo sigue ahí (si es una nuez a la vista) o sigue en la memoria.
static func _target_still_valid(crow: CrowState, world) -> bool:
	if crow.task_item == -1:
		return true
	if crow.knowledge.caches.has(crow.task_item):
		return true
	var item: WorldItem = world.get_item(crow.task_item)
	return item != null and item.kind == WorldItem.NUT


static func _forget_target(crow: CrowState, world, tick: int) -> void:
	if crow.knowledge.caches.has(crow.task_item):
		crow.knowledge.caches.erase(crow.task_item)
	elif crow.task_item == -1 and world.grid != null:
		crow.knowledge.mark_checked(world.grid.world_to_cell(crow.task_target), tick)
	crow.task_phase = &""
	crow.task_item = -1


## Desentierra un escondite. Lo que encuentra le enseña si esconder sirvió.
static func _dig(crow: CrowState, world, tick: int) -> int:
	var idef: InteractionsDef = crow.def.interactions
	var k: CrowKnowledge = crow.knowledge
	crow.action = CrowState.Action.HANDLING
	crow.task_ticks += 1
	if crow.task_ticks < idef.cache_ticks:
		return CrowState.Status.RUNNING
	var cache_id := crow.task_item
	var entry: Dictionary = k.caches.get(cache_id, {})
	k.caches.erase(cache_id)
	crow.task_phase = &""
	crow.task_item = -1
	var own := bool(entry.get("own", true))
	var technique := CrowKnowledge.CACHE_WATCHED if bool(entry.get("watched", false)) else CrowKnowledge.CACHE_ALONE
	var item: WorldItem = world.get_item(cache_id)
	if item == null or item.kind != WorldItem.CACHE:
		if own:
			crow.stats.caches_lost += 1
			world.log_event(&"cache_lost", {"crow": crow.id, "item": cache_id, "watched": technique == CrowKnowledge.CACHE_WATCHED,
					"x": crow.position.x, "y": crow.position.y})
			_learn(crow, world, technique, 0.0, false, tick)
		else:
			world.log_event(&"cache_raid_empty", {"crow": crow.id, "item": cache_id})
		return CrowState.Status.RUNNING
	world.remove_item(cache_id)
	_take_in_beak(crow, world, WorldItem.NUT)
	if own:
		crow.stats.caches_retrieved += 1
		world.log_event(&"cache_retrieved", {"crow": crow.id, "item": cache_id, "x": crow.position.x, "y": crow.position.y})
		_learn(crow, world, technique, 1.0, true, tick)
	else:
		crow.stats.caches_stolen += 1
		world.log_event(&"cache_pilfered", {"crow": crow.id, "item": cache_id, "owner": item.owner,
				"x": crow.position.x, "y": crow.position.y})
	return CrowState.Status.DONE


## Pone [param kind] en el pico. Si llevaba otra cosa, la deja en el suelo.
static func _take_in_beak(crow: CrowState, world, kind: StringName) -> void:
	if crow.carrying != &"" and crow.carrying != kind:
		world.add_item(crow.carrying, crow.position + Vector2(2, 1), crow.id)
	crow.carrying = kind


## Suelta lo que lleva en el pico donde está (al morir, por ejemplo).
static func drop_carried(crow: CrowState, world) -> void:
	if crow.carrying != &"" and world != null:
		world.add_item(crow.carrying, crow.position, crow.id)
	crow.carrying = &""


# --- Abrir nueces ----------------------------------------------------------------

static func _start_opening(crow: CrowState, world, tick: int) -> void:
	var k: CrowKnowledge = crow.knowledge
	var options := [CrowKnowledge.NUT_PECK, CrowKnowledge.NUT_DROP_GROUND]
	var rock := _nearest_rock(crow, world, tick)
	if rock.x >= 0:
		options.append(CrowKnowledge.NUT_DROP_ROCK)
	crow.task_method = k.choose(options, crow.rng)
	crow.task_since = tick
	crow.task_ticks = 0
	crow.task_attempts = 0
	crow.clear_path()
	if crow.task_method == CrowKnowledge.NUT_DROP_ROCK:
		crow.task_phase = PHASE_TO_ROCK
		crow.task_target = world.grid.cell_to_world(rock)
	else:
		crow.task_phase = PHASE_OPEN
		crow.task_target = crow.position
	world.log_event(&"nut_attempt", {"crow": crow.id, "method": String(crow.task_method)})


static func _nearest_rock(crow: CrowState, world, tick: int) -> Vector2i:
	if world.grid == null:
		return Vector2i(-1, -1)
	var k: CrowKnowledge = crow.knowledge
	return k.nearest_place(k.rocks, crow.position, crow.def.interactions.rock_search_radius, world.cell_size(), tick)


static func _open_nut(crow: CrowState, world, tick: int) -> int:
	var idef: InteractionsDef = crow.def.interactions
	if crow.task_phase == PHASE_TO_ROCK:
		if crow.position.distance_to(crow.task_target) > crow.def.reach_distance:
			crow.action = CrowState.Action.MOVING
			if not crow.travel_to(world, crow.task_target):
				crow.knowledge.rocks.erase(world.grid.world_to_cell(crow.task_target))
				crow.task_phase = &""
			return CrowState.Status.RUNNING
		crow.task_phase = PHASE_OPEN
		crow.task_ticks = 0
	crow.action = CrowState.Action.HANDLING
	crow.task_ticks += 1
	var cracked := false
	var gave_up := false
	if crow.task_method == CrowKnowledge.NUT_PECK:
		crow.needs.change(crow.def.rest_need, -idef.peck_energy_cost)
		cracked = crow.rng.randf() < idef.peck_crack_chance
		gave_up = not cracked and crow.task_ticks >= idef.peck_max_ticks
	else:
		if crow.task_ticks < idef.drop_ticks:
			return CrowState.Status.RUNNING
		crow.task_ticks = 0
		crow.task_attempts += 1
		crow.needs.change(crow.def.rest_need, -idef.drop_energy_cost)
		cracked = crow.rng.randf() < _crack_chance(crow, world)
		gave_up = not cracked and crow.task_attempts >= idef.drop_max_attempts
	if not cracked and not gave_up:
		return CrowState.Status.RUNNING
	var spent := tick - crow.task_since + 1
	var method := crow.task_method
	crow.task_phase = &""
	crow.task_method = &""
	if gave_up:
		# No pudo: la deja y lo anota. Otra vez probará distinto, quizás.
		drop_carried(crow, world)
		crow.stats.nuts_failed += 1
		world.log_event(&"nut_failed", {"crow": crow.id, "method": String(method), "ticks": spent})
		_learn(crow, world, method, 0.0, false, tick)
		return CrowState.Status.DONE
	crow.carrying = &""
	var gain := idef.nut_nutrition
	crow.needs.change(&"hunger", gain)
	crow.stats.nuts_opened += 1
	world.log_event(&"nut_opened", {"crow": crow.id, "method": String(method), "ticks": spent,
			"gain": gain, "value": snappedf(crow.needs.get_value(&"hunger"), 0.1)})
	_learn(crow, world, method, 1.0 / (1.0 + float(spent) / idef.patience_ticks), true, tick)
	return CrowState.Status.DONE


## Probabilidad de que la nuez se parta al caer donde está el cuervo.
static func _crack_chance(crow: CrowState, world) -> float:
	var idef: InteractionsDef = crow.def.interactions
	if crow.task_method == CrowKnowledge.NUT_DROP_ROCK:
		return idef.crack_on_rock
	if world.grid == null:
		return idef.crack_on_soft
	var t: TerrainDef = world.grid.get_terrain(world.grid.world_to_cell(crow.position))
	if t != null and idef.hard_terrains.has(t.id):
		return idef.crack_on_hard
	return idef.crack_on_soft


# --- Larvas en la corteza --------------------------------------------------------

static func _probe_bark(crow: CrowState, world, tick: int) -> int:
	var idef: InteractionsDef = crow.def.interactions
	var k: CrowKnowledge = crow.knowledge
	var grid: WorldGrid = world.grid
	if grid == null or crow.needs.is_satisfied(&"hunger") and crow.task_phase != PHASE_PROBE:
		return CrowState.Status.FAILED
	if crow.task_phase == &"":
		var tree := _pick_tree(crow, world, tick)
		if tree.x < 0:
			return CrowState.Status.FAILED
		crow.task_tree = tree
		crow.task_since = tick
		var options := [CrowKnowledge.GRUB_BEAK, CrowKnowledge.GRUB_TWIG]
		crow.task_method = k.choose(options, crow.rng)
		if crow.carrying == WorldItem.TWIG and k.value(CrowKnowledge.GRUB_TWIG) + 0.2 >= k.value(CrowKnowledge.GRUB_BEAK):
			crow.task_method = CrowKnowledge.GRUB_TWIG
		crow.task_phase = PHASE_TO_TREE
		if crow.task_method == CrowKnowledge.GRUB_TWIG and crow.carrying != WorldItem.TWIG:
			crow.task_phase = PHASE_GET_TWIG
			crow.task_item = -1
			for item in crow.perceived_items:
				if item.kind == WorldItem.TWIG and (crow.task_item == -1 or \
						item.position.distance_squared_to(crow.position) < crow.task_target.distance_squared_to(crow.position)):
					crow.task_item = item.id
					crow.task_target = item.position
			if crow.task_item == -1:
				crow.task_phase = PHASE_BREAK  # no hay ramitas: la arranca del árbol
		crow.task_ticks = 0
		crow.clear_path()
	match crow.task_phase:
		PHASE_GET_TWIG:
			if world.get_item(crow.task_item) == null:
				crow.task_phase = PHASE_BREAK
				return CrowState.Status.RUNNING
			if crow.position.distance_to(crow.task_target) > crow.def.reach_distance:
				crow.action = CrowState.Action.MOVING
				if not crow.travel_to(world, crow.task_target):
					crow.task_phase = PHASE_BREAK
				return CrowState.Status.RUNNING
			world.remove_item(crow.task_item)
			crow.task_item = -1
			_take_in_beak(crow, world, WorldItem.TWIG)
			world.log_event(&"twig_picked", {"crow": crow.id})
			crow.task_phase = PHASE_TO_TREE
			return CrowState.Status.RUNNING
		PHASE_BREAK, PHASE_TO_TREE:
			var at := grid.cell_to_world(crow.task_tree)
			if crow.position.distance_to(at) > crow.def.reach_distance:
				crow.action = CrowState.Action.MOVING
				if not crow.travel_to(world, at):
					k.mark_checked(crow.task_tree, tick)
					crow.task_phase = &""
				return CrowState.Status.RUNNING
			if not grid.has_tree(crow.task_tree):
				k.mark_checked(crow.task_tree, tick)
				crow.task_phase = &""
				return CrowState.Status.RUNNING
			if crow.task_phase == PHASE_BREAK:
				crow.action = CrowState.Action.HANDLING
				crow.task_ticks += 1
				if crow.task_ticks < idef.twig_break_ticks:
					return CrowState.Status.RUNNING
				_take_in_beak(crow, world, WorldItem.TWIG)
				crow.stats.tools_made += 1
				world.log_event(&"twig_made", {"crow": crow.id, "x": crow.task_tree.x, "y": crow.task_tree.y})
			crow.task_phase = PHASE_PROBE
			crow.task_ticks = 0
			crow.task_gain = 0.0
			return CrowState.Status.RUNNING
		PHASE_PROBE:
			return _probe(crow, world, tick)
	return CrowState.Status.FAILED


static func _pick_tree(crow: CrowState, world, tick: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for cell in crow.seen_trees:
		if crow.knowledge.recently_checked(cell, tick) or not world.grid.has_tree(cell):
			continue
		var d: float = world.grid.cell_to_world(cell).distance_squared_to(crow.position)
		if d < best_d:
			best_d = d
			best = cell
	return best


static func _probe(crow: CrowState, world, tick: int) -> int:
	var idef: InteractionsDef = crow.def.interactions
	var use_twig := crow.task_method == CrowKnowledge.GRUB_TWIG and crow.carrying == WorldItem.TWIG
	crow.action = CrowState.Action.HANDLING
	crow.task_ticks += 1
	var grubs: float = world.grubs_at(crow.task_tree)
	var per_tick := (idef.grub_twig_per_tick if use_twig else idef.grub_beak_per_tick) * grubs
	var gain := per_tick
	world.take_grubs(crow.task_tree, gain * idef.grub_depletion)
	crow.needs.change(&"hunger", gain)
	crow.task_gain += gain
	var empty: bool = world.grubs_at(crow.task_tree) < idef.min_grubs
	if not (empty or crow.needs.is_satisfied(&"hunger") or crow.task_ticks >= idef.probe_max_ticks):
		return CrowState.Status.RUNNING
	if empty:
		crow.knowledge.mark_checked(crow.task_tree, tick)
	var spent := tick - crow.task_since + 1
	var method := crow.task_method
	var got := crow.task_gain
	crow.task_phase = &""
	crow.task_method = &""
	crow.stats.grubs += 1
	world.log_event(&"grubs_eaten", {"crow": crow.id, "method": String(method), "gain": snappedf(got, 0.1),
			"ticks": spent, "value": snappedf(crow.needs.get_value(&"hunger"), 0.1)})
	# Rinde lo que comió (en nueces) con la paciencia que le costó.
	var outcome := (got / idef.nut_nutrition) / (1.0 + float(spent) / idef.patience_ticks)
	_learn(crow, world, method, outcome, got >= idef.nut_nutrition * 0.5, tick)
	return CrowState.Status.DONE


# --- Esconder comida ---------------------------------------------------------------

static func _cache_food(crow: CrowState, world, tick: int) -> int:
	var idef: InteractionsDef = crow.def.interactions
	if crow.carrying != WorldItem.NUT:
		var got := _acquire_nut(crow, world, tick, false)
		if got != CrowState.Status.DONE:
			return got
	if crow.task_phase != PHASE_TO_SPOT and crow.task_phase != PHASE_BURY:
		if not _pick_cache_spot(crow, world):
			return CrowState.Status.FAILED
	if crow.task_phase == PHASE_TO_SPOT:
		if crow.position.distance_to(crow.task_target) > crow.def.reach_distance:
			crow.action = CrowState.Action.MOVING
			if not crow.travel_to(world, crow.task_target):
				crow.task_phase = &""
			return CrowState.Status.RUNNING
		# Si aprendió que le roban, no entierra con otro mirando: busca otro lugar.
		if crow.knowledge.is_wary() and not _watchers(crow, world, crow.position).is_empty() \
				and crow.task_attempts < 3:
			crow.task_attempts += 1
			world.log_event(&"cache_hidden_from", {"crow": crow.id})
			_pick_cache_spot(crow, world)
			return CrowState.Status.RUNNING
		crow.task_phase = PHASE_BURY
		crow.task_ticks = 0
	crow.action = CrowState.Action.HANDLING
	crow.task_ticks += 1
	if crow.task_ticks < idef.cache_ticks:
		return CrowState.Status.RUNNING
	var item: WorldItem = world.add_item(WorldItem.CACHE, crow.position, crow.id)
	crow.carrying = &""
	crow.task_phase = &""
	var watchers := _watchers(crow, world, crow.position)
	crow.knowledge.add_cache(item.id, item.position, true, not watchers.is_empty(), tick)
	crow.stats.cached += 1
	world.log_event(&"food_cached", {"crow": crow.id, "item": item.id, "watched": not watchers.is_empty(),
			"x": item.position.x, "y": item.position.y})
	for w in watchers:
		w.knowledge.add_cache(item.id, item.position, false, false, tick)
		world.log_event(&"cache_spotted", {"crow": w.id, "owner": crow.id, "item": item.id})
	return CrowState.Status.DONE


## Otros cuervos que alcanzan a ver [param pos] (y saben de escondites).
static func _watchers(crow: CrowState, world, pos: Vector2) -> Array[CrowState]:
	var out: Array[CrowState] = []
	for other in world.crows:
		if other == crow or not other.alive or other.def.interactions == null:
			continue
		var r: float = other.perception_radius if other.perception_radius > 0.0 else other.def.perception.radius
		if other.position.distance_squared_to(pos) <= r * r:
			out.append(other)
	return out


## Elige dónde enterrar: tierra blanda cerca y sin nada. Si aprendió a
## desconfiar, lejos de la vista de los otros cuervos.
static func _pick_cache_spot(crow: CrowState, world) -> bool:
	var idef: InteractionsDef = crow.def.interactions
	crow.task_phase = PHASE_TO_SPOT
	crow.clear_path()
	if world.grid == null:
		crow.task_target = crow.position + Vector2.from_angle(crow.rng.randf() * TAU) * crow.rng.randf_range(16.0, idef.cache_search_radius)
		return true
	var grid: WorldGrid = world.grid
	var wary := crow.knowledge.is_wary()
	var others: Array[CrowState] = []
	if wary:
		for other in world.crows:
			if other != crow and other.alive and other.def.interactions != null:
				others.append(other)
	var best := Vector2.INF
	var best_score := -INF
	for i in 14:
		var p := crow.position + Vector2.from_angle(crow.rng.randf() * TAU) * crow.rng.randf_range(16.0, idef.cache_search_radius)
		var cell := grid.world_to_cell(p)
		if not grid.in_bounds(cell) or not grid.is_passable(cell) or grid.has_tree(cell):
			continue
		var t := grid.get_terrain(cell)
		if not idef.cache_terrains.has(t.id) or _item_in(world, cell):
			continue
		var at := grid.cell_to_world(cell)
		var score := -at.distance_to(crow.position)
		for o in others:
			var r: float = o.def.perception.radius
			if o.position.distance_to(at) <= r:
				score -= 1000.0
		if score > best_score:
			best_score = score
			best = at
	if best == Vector2.INF:
		crow.task_phase = &""
		return false
	crow.task_target = best
	return true


static func _item_in(world, cell: Vector2i) -> bool:
	for item in world.items:
		if world.grid.world_to_cell(item.position) == cell:
			return true
	return false


# --- Aprendizaje ------------------------------------------------------------------

static func _learn(crow: CrowState, world, technique: StringName, outcome: float, success: bool, tick: int) -> void:
	if crow.knowledge.record(technique, outcome, success, tick):
		world.log_event(&"technique_learned", {"crow": crow.id, "technique": String(technique),
				"tries": crow.knowledge.tries(technique)})


# --- Para la interfaz -------------------------------------------------------------

## Qué está haciendo con las manos (el pico), en palabras.
static func activity_label(crow: CrowState) -> String:
	match crow.task_phase:
		PHASE_DIG:
			return "desenterrando comida"
		PHASE_BURY:
			return "enterrando una nuez"
		PHASE_BREAK:
			return "arrancando una ramita"
		PHASE_PROBE:
			return "sacando larvas con una ramita" if crow.carrying == WorldItem.TWIG \
					and crow.task_method == CrowKnowledge.GRUB_TWIG else "sacando larvas con el pico"
		PHASE_OPEN:
			if crow.task_method == CrowKnowledge.NUT_PECK:
				return "picoteando una nuez"
			if crow.task_method == CrowKnowledge.NUT_DROP_ROCK:
				return "soltando una nuez sobre la roca"
			return "soltando una nuez desde lo alto"
	return "manipulando algo"
