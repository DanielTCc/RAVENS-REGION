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
@warning_ignore("shadowed_global_identifier")
var seed: int = 0
## Cuadrícula lógica del mundo; null en mundos abstractos (tests sin terreno).
var grid: WorldGrid
var navigator: GridNavigator
## Estaciones y clima; null = sin efectos (mundos de prueba).
var climate: ClimateState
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


func set_climate(climate_def: ClimateDef) -> void:
	climate = ClimateState.new(climate_def, seed) if climate_def != null else null


## Multiplicadores de decaimiento de las necesidades por estación y clima.
func decay_multipliers(need_ids: Array) -> Dictionary:
	var out := {}
	if climate == null:
		return out
	for id in need_ids:
		out[id] = climate.decay_mult(id, current_tick)
	return out


## Multiplicador del radio de percepción por el clima (1 sin clima).
func perception_multiplier() -> float:
	return climate.perception_mult() if climate != null else 1.0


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
	if climate != null:
		for ev in climate.step(tick_index):
			log_event(ev.type, ev.data)
	for source in sources:
		var mult := climate.regen_mult(source.def.satisfies, tick_index) if climate != null else 1.0
		if source.tick(mult):
			log_event(&"resource_regenerated", {"source": source.id})
	for crow in crows:
		crow.tick(self, tick_index)


## Quita una fuente del mundo (p. ej. el jugador la borra). Los cuervos que la
## recordaban lo descubren al volver a mirar. Devuelve false si no existía.
func remove_source(source_id: int, cause: StringName = &"player") -> bool:
	for i in sources.size():
		if sources[i].id == source_id:
			var s := sources[i]
			sources.remove_at(i)
			log_event(&"source_removed", {"source": source_id, "def": String(s.def.id), "by": String(cause)})
			return true
	return false


## True si se puede poner una fuente en [param pos]: celda transitable y libre.
func can_place_source(pos: Vector2) -> bool:
	if grid != null:
		var cell := grid.world_to_cell(pos)
		if not grid.is_passable(cell):
			return false
		for s in sources:
			if grid.world_to_cell(s.position) == cell:
				return false
		return true
	return source_at(pos, 4.0) == null


## Fuente más cercana a [param pos] dentro de [param radius], o null.
func source_at(pos: Vector2, radius: float) -> ResourceSource:
	var best: ResourceSource = null
	var best_d := radius * radius
	for s in sources:
		var d := s.position.distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = s
	return best


## Cuervo más cercano a [param pos] dentro de [param radius], o null.
func crow_at(pos: Vector2, radius: float) -> CrowState:
	var best: CrowState = null
	var best_d := radius * radius
	for c in crows:
		var d := c.position.distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = c
	return best


## Centra [param pos] en su celda si hay cuadrícula.
func snap_to_cell(pos: Vector2) -> Vector2:
	return grid.cell_to_world(grid.world_to_cell(pos)) if grid != null else pos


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
		"climate": climate.to_dict() if climate != null else {},
	}


## Reconstruye un ecosistema guardado con [method to_dict]. Las definiciones
## (especie, recursos, terrenos) salen de [param setup]: el archivo solo guarda
## sus ids, así los datos del juego pueden ajustarse sin romper partidas.
static func from_dict(data: Dictionary, setup: EcosystemSetup) -> EcosystemState:
	var eco := EcosystemState.new()
	eco.seed = String(str(data.get("seed", 0))).to_int()
	eco.current_tick = int(data.get("current_tick", 0))
	eco._next_id = int(data.get("next_id", 1))
	var grid_data: Dictionary = data.get("grid", {})
	if not grid_data.is_empty() and setup.world_gen != null:
		var g := WorldGrid.new(int(grid_data.get("width", 0)), int(grid_data.get("height", 0)),
				int(grid_data.get("cell_size", 16)), setup.world_gen.terrains)
		g.load_dict(grid_data)
		eco.set_grid(g)
	if setup.climate != null:
		eco.set_climate(setup.climate)
		eco.climate.load_dict(data.get("climate", {}))
	for s in data.get("sources", []):
		var def := setup.resource_def(StringName(s.get("def", "")))
		if def == null:
			push_warning("Fuente con recurso desconocido '%s': se omite." % s.get("def", ""))
			continue
		var src := ResourceSource.new(int(s.get("id", 0)), def)
		src.load_dict(s)
		eco.sources.append(src)
	for c in data.get("crows", []):
		var crow := CrowState.new(int(c.get("id", 0)), setup.crow_def)
		crow.load_dict(c)
		eco.crows.append(crow)
	for e in data.get("events", []):
		eco.events.append(_integral_numbers(e))
	return eco


## JSON lee todos los números como float; devuelve a int los que son enteros
## (ticks, ids) para que el resto del código los trate igual que antes de guardar.
static func _integral_numbers(e: Dictionary) -> Dictionary:
	var out := {}
	for k in e:
		var v = e[k]
		out[k] = int(v) if v is float and v == floorf(v) and absf(v) < 9.0e15 else v
	return out
