class_name EcosystemSetup
extends Resource
## Datos para poblar un ecosistema inicial: especie, cantidades y área.

@export var crow_def: CrowDef
@export var crow_count: int = 1
@export var food_def: ResourceDef
@export var food_count: int = 3
@export var water_def: ResourceDef
@export var water_count: int = 2
## Si es true, en vez de [member water_count] fuentes al azar se pone una
## fuente de agua en cada cuerpo de agua (lago, charca) del mapa con al menos
## [member min_water_body_cells] celdas.
@export var water_per_body: bool = false
@export var min_water_body_cells: int = 2
## Área rectangular en unidades de mundo donde se reparten fuentes y cuervos
## cuando no hay [member world_gen].
@export var area: Rect2 = Rect2(16, 48, 608, 296)
## Generador de la cuadrícula del mundo. Si es null no hay terreno ni navegación.
@export var world_gen: WorldGenDef
## Estaciones y clima. Si es null no tienen efecto.
@export var climate: ClimateDef
## Radio (unidades) del territorio que cada cuervo ya conoce al nacer: recuerda
## las fuentes que hay en él. 0 = nace sin saber nada.
@export var initial_knowledge_radius: float = 0.0
## Terrenos donde pueden aparecer los cuervos.
@export var crow_spawn_terrains: Array[StringName] = [&"grass", &"dirt", &"forest_floor"]


## Crea un EcosystemState nuevo usando [param rng] para las posiciones.
func build(rng: RandomNumberGenerator) -> EcosystemState:
	var eco := EcosystemState.new()
	eco.seed = rng.randi()
	eco.set_climate(climate)
	if world_gen != null:
		eco.set_grid(world_gen.generate(rng))
	var used := {}
	for i in food_count:
		eco.add_source(food_def, _spawn_point(eco, rng, food_def.spawn_terrains, used))
	if water_per_body and eco.grid != null:
		for body in eco.grid.terrain_bodies(water_def.spawn_terrains):
			if body.size() >= min_water_body_cells:
				var cell: Vector2i = body[rng.randi_range(0, body.size() - 1)]
				used[cell] = true
				eco.add_source(water_def, eco.grid.cell_to_world(cell))
	else:
		for i in water_count:
			eco.add_source(water_def, _spawn_point(eco, rng, water_def.spawn_terrains, used))
	for i in crow_count:
		var crow := eco.add_crow(crow_def, _spawn_point(eco, rng, crow_spawn_terrains, used))
		if initial_knowledge_radius > 0.0:
			var known := Perception.scan(eco, crow.position, initial_knowledge_radius, 0)
			crow.memory.update_from_perception(known, crow.position, initial_knowledge_radius, 0)
			crow.memory.mark_seen_area(crow.position, initial_knowledge_radius, eco.cell_size(), 0)
	return eco


## Punto en el centro de una celda libre del terreno pedido; si no hay grid o
## no existe ese terreno, cae a un punto al azar del área.
func _spawn_point(eco: EcosystemState, rng: RandomNumberGenerator, terrain_ids: Array, used: Dictionary) -> Vector2:
	if eco.grid == null:
		return _random_point(rng)
	var candidates: Array[Vector2i] = []
	var pool := eco.grid.cells_with_terrain(terrain_ids) if not terrain_ids.is_empty() else eco.grid.passable_cells()
	for cell in pool:
		if not used.has(cell) and eco.grid.is_passable(cell):
			candidates.append(cell)
	if candidates.is_empty():
		candidates = eco.grid.passable_cells()
	var cell: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
	used[cell] = true
	return eco.grid.cell_to_world(cell)


func _random_point(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(
		rng.randf_range(area.position.x, area.end.x),
		rng.randf_range(area.position.y, area.end.y))


## Definición de recurso con ese id entre las que usa este mundo, o null.
func resource_def(id: StringName) -> ResourceDef:
	for def in [food_def, water_def]:
		if def != null and def.id == id:
			return def
	return null
