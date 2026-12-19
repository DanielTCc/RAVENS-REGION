class_name AnimalState
extends CrowState
## Un animal del ecosistema (vaca, caballo, oveja, gallina...). Vive con el
## mismo ciclo que el cuervo (necesidades, percepción, memoria, decisión,
## conducta, muerte y descomposición) y suma conductas propias que su
## decisor elige según los datos de la especie:
##
##   graze        pastar o picotear en su terreno; el pasto se gasta y vuelve
##                a crecer, así la manada tiene que moverse
##   follow_herd  volver junto a los suyos cuando se aleja de la manada
##   go_home      volver a su casa (la gallina a su gallinero al atardecer)
##   gallop       correr hacia un lugar lejano (el caballo cuando le sobra energía)
##   drink        beber en la orilla de cualquier lago o charca que vea o
##                recuerde (los animales grandes no dependen de las fuentes)

const BEHAVIOR_GRAZE := &"graze"
const BEHAVIOR_HERD := &"follow_herd"
const BEHAVIOR_HOME := &"go_home"
const BEHAVIOR_GALLOP := &"gallop"
const BEHAVIOR_DRINK := &"drink"
## Fuente de la bebida en curso cuando toma de un lago (no es una ResourceSource).
const WATER_BODY := -3

## Su casa: donde nació. La usan las especies con home_radius > 0.
var home: Vector2 = Vector2.ZERO
## Lugar al que se dirige para pastar o beber, INF si ninguno.
var graze_target: Vector2 = Vector2.INF
## Última orilla donde vio agua, INF si nunca vio.
var last_water: Vector2 = Vector2.INF


func _init(animal_id: int = 0, animal_def: AnimalDef = null, pos: Vector2 = Vector2.ZERO) -> void:
	super(animal_id, animal_def, pos)
	home = pos


func adef() -> AnimalDef:
	return def as AnimalDef


func make_context(world, tick_index: int) -> CrowContext:
	return AnimalContext.new(self, world, tick_index)


func death_event() -> StringName:
	return &"animal_died"


## Solo recuerda las fuentes que puede usar (una vaca no come bayas).
func filter_usable(observations: Array[Dictionary]) -> Array[Dictionary]:
	var usable := adef().usable_sources
	var out: Array[Dictionary] = []
	for obs in observations:
		if usable.has(StringName(obs.get("def", &""))):
			out.append(obs)
	return out


func _start_intent(world, intent_id: StringName, behavior_id: StringName, param: StringName, tick_index: int, score: float) -> void:
	graze_target = Vector2.INF
	super(world, intent_id, behavior_id, param, tick_index, score)
	if behavior_id == BEHAVIOR_GRAZE or behavior_id == BEHAVIOR_DRINK:
		goal_need = param


func _end_intent() -> void:
	graze_target = Vector2.INF
	super()


func _run_species_behavior(world, tick_index: int) -> Status:
	match behavior:
		BEHAVIOR_GRAZE:
			return _graze(world, tick_index)
		BEHAVIOR_HERD:
			return _follow_herd(world)
		BEHAVIOR_HOME:
			return _go_home(world)
		BEHAVIOR_DRINK:
			return _drink(world, tick_index)
		BEHAVIOR_GALLOP:
			speed_mult = adef().gallop_speed_mult
			move_cost_mult = adef().gallop_energy_mult
			return _explore(world, tick_index)
	return super(world, tick_index)


# --- Pastar ------------------------------------------------------------------

## Pasto disponible [0, 1] en su celda si puede pastar ahí; 0 si no.
func pasture_here(world) -> float:
	if world.grid == null or adef().graze_terrains.is_empty():
		return 0.0
	var cell: Vector2i = world.grid.world_to_cell(position)
	if not _can_graze_cell(world, cell):
		return 0.0
	return world.grass_at(cell)


func _can_graze_cell(world, cell: Vector2i) -> bool:
	var t: TerrainDef = world.grid.get_terrain(cell)
	return t != null and adef().graze_terrains.has(t.id)


func _graze(world, tick_index: int) -> Status:
	var need := behavior_param if behavior_param != &"" else &"hunger"
	if needs.is_satisfied(need):
		return Status.DONE
	if world.grid == null:
		return Status.FAILED
	var d := adef()
	if graze_target != Vector2.INF:
		if position.distance_to(graze_target) > def.reach_distance:
			action = Action.MOVING
			if not travel_to(world, graze_target):
				graze_target = Vector2.INF
			return Status.RUNNING
		graze_target = Vector2.INF
	var cell: Vector2i = world.grid.world_to_cell(position)
	if not _can_graze_cell(world, cell) or world.grass_at(cell) < d.min_grass:
		graze_target = _find_pasture(world)
		if graze_target == Vector2.INF:
			# No ve pasto: explora para encontrarlo.
			var st := _explore(world, tick_index)
			return Status.RUNNING if st != Status.FAILED else Status.FAILED
		return Status.RUNNING
	if action != Action.CONSUMING or _session_source != PASTURE:
		_end_meal(world)
		_session_source = PASTURE
		_session_need = need
	action = Action.CONSUMING
	var taken: float = world.graze(cell, d.grass_bite)
	var gain := d.graze_per_tick * taken / maxf(d.grass_bite, 0.0001)
	needs.change(need, gain)
	_session_gain += gain
	# Da unos pasos de vez en cuando, como hace el ganado al pastar.
	if d.graze_step_ticks > 0 and (tick_index + id) % d.graze_step_ticks == 0:
		var next := _neighbor_pasture(world, cell)
		if next.x >= 0:
			graze_target = world.grid.cell_to_world(next) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
	return Status.RUNNING


## Celda de pasto cercana con suficiente pasto, preferida junto a su manada.
func _find_pasture(world) -> Vector2:
	var grid: WorldGrid = world.grid
	var d := adef()
	# El pasto no se mueve: lo encuentra aunque de noche vea poco.
	var radius := maxf(_sight(world), d.perception.radius if d.perception else 96.0)
	var center := herd_center(world)
	var anchor := center if center != Vector2.INF else position
	if d.home_radius > 0.0:
		anchor = position.lerp(home, 0.5)
	var best := Vector2i(-1, -1)
	var best_score := -INF
	for c in grid.cells_in_radius(position, radius):
		if not _can_graze_cell(world, c):
			continue
		var g: float = world.grass_at(c)
		if g < d.min_grass:
			continue
		var p := grid.cell_to_world(c)
		var score := g * 2.0 - position.distance_to(p) / radius - anchor.distance_to(p) / (radius * 2.0)
		if score > best_score:
			best_score = score
			best = c
	return grid.cell_to_world(best) if best.x >= 0 else Vector2.INF


func _neighbor_pasture(world, cell: Vector2i) -> Vector2i:
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP,
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	var start := rng.randi_range(0, dirs.size() - 1)
	var best := Vector2i(-1, -1)
	var best_g: float = world.grass_at(cell)
	for i in dirs.size():
		var n: Vector2i = cell + dirs[(start + i) % dirs.size()]
		if not world.grid.is_passable(n) or not _can_graze_cell(world, n):
			continue
		var g: float = world.grass_at(n)
		if g > best_g:
			best_g = g
			best = n
	return best


# --- Beber -------------------------------------------------------------------

func _drink(world, tick_index: int) -> Status:
	var need := behavior_param if behavior_param != &"" else &"thirst"
	if needs.is_satisfied(need):
		return Status.DONE
	if world.grid == null:
		return Status.FAILED
	var grid: WorldGrid = world.grid
	var here := grid.world_to_cell(position)
	if _is_shore(grid, here) or grid.is_water(here):
		last_water = position
		graze_target = Vector2.INF
		if action != Action.CONSUMING or _session_source != WATER_BODY:
			_end_meal(world)
			_session_source = WATER_BODY
			_session_need = need
		action = Action.CONSUMING
		needs.change(need, def.intake_per_tick)
		_session_gain += def.intake_per_tick
		return Status.RUNNING
	if graze_target == Vector2.INF:
		graze_target = _find_shore(world)
	if graze_target == Vector2.INF:
		var st := _explore(world, tick_index)
		return Status.RUNNING if st != Status.FAILED else Status.FAILED
	action = Action.MOVING
	if position.distance_to(graze_target) <= def.reach_distance or not travel_to(world, graze_target):
		if position.distance_to(graze_target) <= def.reach_distance and not _is_shore(grid, grid.world_to_cell(position)):
			last_water = Vector2.INF  # ya no hay agua ahí (o era un recuerdo viejo)
		graze_target = Vector2.INF
	return Status.RUNNING


## Orilla más cercana que ve; si no ve agua, la última que recuerda o una fuente
## de agua recordada. INF si no sabe de ninguna.
func _find_shore(world) -> Vector2:
	var grid: WorldGrid = world.grid
	var radius := _sight(world)
	var cell := grid.nearest_cell(position, radius, func(c: Vector2i) -> bool: return _is_shore(grid, c))
	if cell.x >= 0:
		last_water = grid.cell_to_world(cell)
		return last_water
	if last_water != Vector2.INF:
		return last_water
	var best := memory.best_source(&"thirst", position, world.current_tick, 160.0, 0.0)
	return best.entry.position if not best.is_empty() else Vector2.INF


## Cuánto ve ahora. Se calcula al momento (no se usa el último escaneo, que
## puede ser de hace unos ticks y no se guarda en la partida).
func _sight(world) -> float:
	if def.perception == null:
		return 96.0
	return Perception.effective_radius(def.perception, world, position, world.current_tick)


## Tierra firme junto al agua: se puede beber sin meterse.
static func _is_shore(grid: WorldGrid, cell: Vector2i) -> bool:
	if not grid.is_passable(cell) or grid.is_water(cell):
		return false
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if grid.is_water(cell + d):
			return true
	return false


# --- Manada y casa -----------------------------------------------------------

## Centro de los de su especie que ve (sin contarse), INF si no ve ninguno.
func herd_center(world) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	var r2 := adef().herd_sense_radius * adef().herd_sense_radius
	for other in world.animals:
		if other == self or not other.alive or other.def != def:
			continue
		if other.position.distance_squared_to(position) <= r2:
			sum += other.position
			n += 1
	return sum / n if n > 0 else Vector2.INF


func _follow_herd(world) -> Status:
	var center := herd_center(world)
	if center == Vector2.INF:
		return Status.DONE
	if position.distance_to(center) <= adef().herd_radius * 0.5:
		# Ya está con los suyos: se queda ahí hasta la próxima decisión.
		action = Action.IDLE
		clear_path()
		return Status.RUNNING
	action = Action.MOVING
	var goal: Vector2 = world.snap_to_cell(center) if world.grid != null else center
	if not travel_to(world, goal):
		return Status.FAILED
	return Status.RUNNING


func _go_home(world) -> Status:
	if position.distance_to(home) <= maxf(adef().home_radius * 0.3, def.reach_distance):
		return Status.DONE
	action = Action.MOVING
	if not travel_to(world, home):
		return Status.FAILED
	return Status.RUNNING


# --- Persistencia ------------------------------------------------------------

func to_dict() -> Dictionary:
	var out := super()
	out["home"] = [home.x, home.y]
	@warning_ignore("incompatible_ternary")
	out["last_water"] = [last_water.x, last_water.y] if last_water != Vector2.INF else null
	@warning_ignore("incompatible_ternary")
	out["graze_target"] = [graze_target.x, graze_target.y] if graze_target != Vector2.INF else null
	return out


func load_dict(data: Dictionary) -> void:
	super(data)
	if behavior == BEHAVIOR_GRAZE:
		goal_need = behavior_param
	var h = data.get("home")
	if h is Array and h.size() == 2:
		home = Vector2(float(h[0]), float(h[1]))
	var lw = data.get("last_water")
	last_water = Vector2(float(lw[0]), float(lw[1])) if lw is Array and lw.size() == 2 else Vector2.INF
	if behavior == BEHAVIOR_DRINK:
		goal_need = behavior_param
	var g = data.get("graze_target")
	graze_target = Vector2(float(g[0]), float(g[1])) if g is Array and g.size() == 2 else Vector2.INF
