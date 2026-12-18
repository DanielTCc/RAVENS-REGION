class_name EcosystemState
extends RefCounted
## Estado completo de la simulación de necesidades: cuervos, fuentes y
## registro de acontecimientos. Se avanza llamando a step(tick_index).
## No depende de nodos: la escena solo lo observa y lo dibuja.

signal event_logged(event: Dictionary)

var crows: Array[CrowState] = []
var sources: Array[ResourceSource] = []
var events: Array[Dictionary] = []
var current_tick: int = 0
## Semilla de la que se derivan los flujos aleatorios de cada organismo.
var seed: int = 0
## Cuadrícula lógica del mundo; null en mundos abstractos (tests sin terreno).
var grid: WorldGrid
var navigator: GridNavigator
var _next_id: int = 1


func set_grid(world_grid: WorldGrid) -> void:
	grid = world_grid
	navigator = GridNavigator.new(grid) if grid != null else null


## Camino en unidades de mundo. Sin cuadrícula es una línea recta.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if navigator == null:
		return PackedVector2Array([to])
	return navigator.find_path(from, to)


## Tamaño de celda (16 si no hay cuadrícula).
func cell_size() -> int:
	return grid.cell_size if grid != null else 16


## [param count] puntos transitables al azar: centros de celda en el mapa o,
## sin cuadrícula, puntos a hasta 200 unidades de [param from].
func random_points(from: Vector2, count: int, rng: RandomNumberGenerator) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if grid == null:
		for i in count:
			out.append(from + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(32.0, 200.0))
		return out
	var tries := count * 8
	while out.size() < count and tries > 0:
		tries -= 1
		var cell := Vector2i(rng.randi_range(0, grid.width - 1), rng.randi_range(0, grid.height - 1))
		if grid.is_passable(cell):
			out.append(grid.cell_to_world(cell))
	return out


## Costo de movimiento del terreno en [param pos] (1 sin cuadrícula).
func move_cost_at(pos: Vector2) -> float:
	return grid.move_cost(grid.world_to_cell(pos)) if grid != null else 1.0


func add_crow(def: CrowDef, pos: Vector2, crow_name: String = "") -> CrowState:
	var crow := CrowState.new(_next_id, def, pos)
	crow.rng.seed = SimRng.derive_seed(seed, "crow_%d" % _next_id)
	crows.append(crow)
	_next_id += 1
	crow.name = crow_name if crow_name != "" else "Cuervo %d" % crows.size()
	log_event(&"crow_born", {"crow": crow.id, "name": crow.name, "x": pos.x, "y": pos.y})
	return crow


func add_source(def: ResourceDef, pos: Vector2) -> ResourceSource:
	var source := ResourceSource.new(_next_id, def, pos)
	_next_id += 1
	sources.append(source)
	return source


## Avanza un tick: primero regeneran los recursos, luego actúan los cuervos.
func step(tick_index: int) -> void:
	current_tick = tick_index
	for source in sources:
		if source.tick():
			log_event(&"resource_regenerated", {"source": source.id})
	for crow in crows:
		crow.tick(self, tick_index)


func get_source(source_id: int) -> ResourceSource:
	if source_id < 0:
		return null
	for source in sources:
		if source.id == source_id:
			return source
	return null


## Fuentes cuyo centro está a distancia <= [param radius], en orden de id.
func sources_in_radius(pos: Vector2, radius: float) -> Array[ResourceSource]:
	var out: Array[ResourceSource] = []
	var r2 := radius * radius
	for source in sources:
		if source.position.distance_squared_to(pos) <= r2:
			out.append(source)
	return out


func living_crows() -> Array[CrowState]:
	var out: Array[CrowState] = []
	for crow in crows:
		if crow.alive:
			out.append(crow)
	return out


func log_event(type: StringName, data: Dictionary = {}) -> void:
	var event := {"tick": current_tick, "type": String(type)}
	event.merge(data)
	events.append(event)
	event_logged.emit(event)


func to_dict() -> Dictionary:
	return {
		"grid": grid.to_dict() if grid != null else {},
		"current_tick": current_tick,
		"seed": seed,
		"next_id": _next_id,
		"crows": crows.map(func(r): return r.to_dict()),
		"sources": sources.map(func(s): return s.to_dict()),
		"events": events.duplicate(true),
	}
