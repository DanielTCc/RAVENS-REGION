class_name EcosystemState
extends RefCounted
## Estado completo de la simulación: cuervos, otros animales, fuentes, pasto
## y registro de acontecimientos. Los eventos de un organismo (cuervo o
## animal) lo nombran con la clave "crow" (su id, único en el mundo). Se avanza llamando a step(tick_index).
## No depende de nodos: la escena solo lo observa y lo dibuja.

signal event_logged(event: Dictionary)

var crows: Array[CrowState] = []
## Vacas, caballos, ovejas, gallinas... (ver AnimalState).
var animals: Array[AnimalState] = []
## Pasto comido: celda (Vector2i) -> fracción que queda [0, 1). Las celdas que
## no están tienen el pasto completo.
var pasture: Dictionary = {}
var sources: Array[ResourceSource] = []
## Objetos sueltos: nueces, ramitas y escondites de comida (ver WorldItem).
var items: Array[WorldItem] = []
## Larvas comidas de la corteza de cada árbol: celda -> fracción que queda
## [0, 1). Los árboles que no están tienen todas.
var bark_grubs: Dictionary = {}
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
var _decay_tick := -1
var _decay_cache := {}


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
## Son iguales para todos en el mismo tick: se calculan una vez por tick.
## El diccionario devuelto es compartido: no modificarlo.
func decay_multipliers(need_ids: Array) -> Dictionary:
	if climate == null:
		return {}
	if _decay_tick != current_tick:
		_decay_tick = current_tick
		_decay_cache = {}
	for id in need_ids:
		if not _decay_cache.has(id):
			_decay_cache[id] = climate.decay_mult(id, current_tick)
	return _decay_cache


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


## Agrega un animal. Su nombre es el prefijo de la especie y un número.
func add_animal(def: AnimalDef, pos: Vector2, animal_name: String = "") -> AnimalState:
	var animal := AnimalState.new(_next_id, def, pos)
	animal.rng.seed = SimRng.derive_seed(seed, "animal_%d" % _next_id)
	animals.append(animal)
	_next_id += 1
	if animal_name == "":
		var same := 0
		for a in animals:
			if a.def == def:
				same += 1
		animal_name = "%s %d" % [def.name_prefix if def.name_prefix != "" else def.display_name, same]
	animal.name = animal_name
	log_event(&"animal_born", {"crow": animal.id, "name": animal.name, "species": String(def.species_id),
			"x": pos.x, "y": pos.y})
	return animal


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
	_regrow_pasture(tick_index)
	_regrow_grubs(tick_index)
	if tick_index % SimTime.TICKS_PER_HOUR == 0:
		_drop_from_trees(tick_index)
		_age_items(tick_index)
	for crow in crows:
		crow.tick(self, tick_index)
	for animal in animals:
		animal.tick(self, tick_index)


# --- Pasto -------------------------------------------------------------------

## Fracción del pasto completo que tarda en volver a crecer por tick (2 días).
const GRASS_REGROW_PER_TICK := 1.0 / 2880.0


## Pasto que queda en [param cell], de 0 a 1.
func grass_at(cell: Vector2i) -> float:
	return pasture.get(cell, 1.0)


## Come hasta [param bite] del pasto de la celda. Devuelve lo que comió.
func graze(cell: Vector2i, bite: float) -> float:
	var g := grass_at(cell)
	var taken := minf(bite, g)
	if taken > 0.0:
		pasture[cell] = g - taken
	return taken


## El pasto comido vuelve a crecer según la estación y el clima.
func _regrow_pasture(tick_index: int) -> void:
	if pasture.is_empty():
		return
	var mult := climate.regen_mult(&"hunger", tick_index) if climate != null else 1.0
	for cell in pasture.keys():
		var g: float = pasture[cell] + GRASS_REGROW_PER_TICK * mult
		if g >= 1.0:
			pasture.erase(cell)
		else:
			pasture[cell] = g


# --- Objetos sueltos: nueces, ramitas, escondites ------------------------------

## Probabilidad por hora de que un roble suelte una nuez, por estación
## (primavera, verano, otoño, invierno).
const NUT_DROP_CHANCE := [0.0, 0.02, 0.12, 0.0]
## Probabilidad por hora de que un árbol suelte una ramita.
const TWIG_DROP_CHANCE := 0.006
## Máximo de nueces y de ramitas sueltas junto a un mismo árbol.
const MAX_NUTS_PER_TREE := 3
const MAX_TWIGS_PER_TREE := 1
## Una nuez en el suelo se pudre, una ramita se deshace y un escondite se
## echa a perder después de estos ticks.
const NUT_ROT_TICKS := SimTime.TICKS_PER_DAY * 6
const TWIG_ROT_TICKS := SimTime.TICKS_PER_DAY * 10
const CACHE_SPOIL_TICKS := SimTime.TICKS_PER_DAY * 14
## Especie de árbol que da nueces (ver WorldGrid.TREE_NAMES).
const NUT_TREE := 0
## Fracción de las larvas de un árbol que vuelve por tick (1 día).
const GRUB_REGROW_PER_TICK := 1.0 / 1440.0


func add_item(kind: StringName, pos: Vector2, owner_id: int = -1) -> WorldItem:
	var item := WorldItem.new(_next_id, kind, pos, owner_id, current_tick)
	_next_id += 1
	items.append(item)
	return item


func get_item(item_id: int) -> WorldItem:
	for item in items:
		if item.id == item_id:
			return item
	return null


func remove_item(item_id: int) -> WorldItem:
	for i in items.size():
		if items[i].id == item_id:
			var item := items[i]
			items.remove_at(i)
			return item
	return null


## Objetos a la vista (no los escondites) de [param kind] (o de cualquier
## tipo si es vacío) a distancia <= [param radius], en orden de id.
func visible_items(pos: Vector2, radius: float, kind: StringName = &"") -> Array[WorldItem]:
	var out: Array[WorldItem] = []
	var r2 := radius * radius
	for item in items:
		if item.kind == WorldItem.CACHE or (kind != &"" and item.kind != kind):
			continue
		if item.position.distance_squared_to(pos) <= r2:
			out.append(item)
	return out


## Larvas que quedan en la corteza del árbol de [param cell], de 0 a 1.
func grubs_at(cell: Vector2i) -> float:
	return bark_grubs.get(cell, 1.0)


## Saca hasta [param amount] de las larvas del árbol. Devuelve lo que sacó.
func take_grubs(cell: Vector2i, amount: float) -> float:
	var g := grubs_at(cell)
	var taken := minf(amount, g)
	if taken > 0.0:
		bark_grubs[cell] = g - taken
	return taken


func _regrow_grubs(tick_index: int) -> void:
	if bark_grubs.is_empty():
		return
	var mult := climate.regen_mult(&"hunger", tick_index) if climate != null else 1.0
	for cell in bark_grubs.keys():
		var g: float = bark_grubs[cell] + GRUB_REGROW_PER_TICK * mult
		if g >= 1.0 or grid == null or not grid.has_tree(cell):
			bark_grubs.erase(cell)
		else:
			bark_grubs[cell] = g


## Cada hora los robles sueltan nueces (sobre todo en otoño) y cualquier
## árbol, alguna ramita. Sin usar el RNG de nadie: el azar sale de la semilla,
## el tick y la celda, así un mundo cargado sigue igual.
func _drop_from_trees(tick_index: int) -> void:
	if grid == null or grid.trees.is_empty():
		return
	var nut_chance: float = NUT_DROP_CHANCE[SimTime.season(tick_index)]
	var near := {}  # celda del árbol -> {kind: cuántos}
	for item in items:
		if item.kind == WorldItem.CACHE or item.owner != -1:
			continue
		var c := grid.world_to_cell(item.position)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var t := c + Vector2i(dx, dy)
				if grid.trees.has(t):
					var counts: Dictionary = near.get(t, {})
					counts[item.kind] = int(counts.get(item.kind, 0)) + 1
					near[t] = counts
	for cell in grid.trees:
		var counts: Dictionary = near.get(cell, {})
		if grid.trees[cell] == NUT_TREE and nut_chance > 0.0 \
				and int(counts.get(WorldItem.NUT, 0)) < MAX_NUTS_PER_TREE \
				and _roll(tick_index, cell, 1) < nut_chance:
			_drop_near(cell, WorldItem.NUT, tick_index)
		if int(counts.get(WorldItem.TWIG, 0)) < MAX_TWIGS_PER_TREE and _roll(tick_index, cell, 2) < TWIG_DROP_CHANCE:
			_drop_near(cell, WorldItem.TWIG, tick_index)


func _drop_near(tree: Vector2i, kind: StringName, tick_index: int) -> void:
	var h := int(_roll(tick_index, tree, 3) * 1000000.0)
	var offset := Vector2i(h % 3 - 1, floori(h / 3.0) % 3 - 1)
	var cell := tree + offset
	if not grid.in_bounds(cell) or not grid.is_passable(cell) or grid.is_water(cell):
		cell = tree
	var jitter := Vector2(float(h % 7) - 3.0, float(floori(h / 7.0) % 7) - 3.0)
	add_item(kind, grid.cell_to_world(cell) + jitter)


## Número en [0, 1) estable para (semilla, tick, celda, canal).
func _roll(tick_index: int, cell: Vector2i, channel: int) -> float:
	var h := 0x811C9DC5
	for v in [seed & 0xFFFFFFFF, tick_index, cell.x, cell.y, channel]:
		for i in 4:
			h = ((h ^ ((v >> (i * 8)) & 0xFF)) * 0x01000193) & 0xFFFFFFFF
	return float(h) / 4294967296.0


## Las nueces se pudren, las ramitas se deshacen y los escondites se echan a perder.
func _age_items(tick_index: int) -> void:
	for i in range(items.size() - 1, -1, -1):
		var item := items[i]
		var limit := NUT_ROT_TICKS
		match item.kind:
			WorldItem.TWIG:
				limit = TWIG_ROT_TICKS
			WorldItem.CACHE:
				limit = CACHE_SPOIL_TICKS
		if tick_index - item.since_tick >= limit:
			items.remove_at(i)
			if item.kind == WorldItem.CACHE:
				log_event(&"cache_spoiled", {"item": item.id, "owner": item.owner})


## Velocidad relativa de descomposición de los cuerpos: se duplica cada 10 °C
## sobre 15 °C y casi se detiene con helada.
func decomposition_rate() -> float:
	var t := climate.temperature(current_tick) if climate != null else 15.0
	if t <= 0.0:
		return 0.1
	return clampf(pow(2.0, (t - 15.0) / 10.0), 0.15, 3.0)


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
		if not grid.is_passable(cell) or grid.has_tree(cell):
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


# --- Cambios del jugador en el terreno ----------------------------------------

## Pincel especial de líquidos: seca el agua un paso (profunda -> poco
## profunda -> orilla) y quita la charca de la celda.
const DRY := &"dry"


## True si el jugador puede poner [param terrain_id] (o [constant DRY]) en la
## celda de [param pos]. La roca no se pone donde hay alguien o una fuente.
func can_paint_terrain(pos: Vector2, terrain_id: StringName) -> bool:
	if grid == null:
		return false
	var cell := grid.world_to_cell(pos)
	if not grid.in_bounds(cell):
		return false
	var target := _paint_target(cell, terrain_id)
	if target == &"" or target == grid.get_terrain(cell).id:
		return terrain_id == DRY and _pond_in(cell) != null
	var def := grid.terrain_def(target)
	if not def.passable:
		if _pond_in(cell) != null or _food_in(cell) != null:
			return false
		for o in organisms():
			if o.alive and grid.world_to_cell(o.position) == cell:
				return false
	return true


## Pone [param terrain_id] (o seca con [constant DRY]) en la celda de [param pos].
## El agua ahoga el arbusto que había; el pasto comido de la celda se olvida.
## Devuelve si cambió algo.
func paint_terrain(pos: Vector2, terrain_id: StringName) -> bool:
	if not can_paint_terrain(pos, terrain_id):
		return false
	var cell := grid.world_to_cell(pos)
	var changed := false
	if terrain_id == DRY:
		var pond := _pond_in(cell)
		if pond != null:
			remove_source(pond.id)
			changed = true
	var target := _paint_target(cell, terrain_id)
	if target != &"" and grid.paint_terrain(cell, target):
		changed = true
		pasture.erase(cell)
		if navigator != null:
			navigator.refresh_cell(cell)
		var def := grid.terrain_def(target)
		var food := _food_in(cell)
		if food != null and (def.is_water or not def.passable):
			remove_source(food.id, &"flood")
		if def.is_water or not def.passable:
			for i in range(items.size() - 1, -1, -1):
				if grid.world_to_cell(items[i].position) == cell:
					items.remove_at(i)
	return changed


## Terreno que deja el pincel en la celda ("" si no cambia nada).
func _paint_target(cell: Vector2i, terrain_id: StringName) -> StringName:
	if terrain_id != DRY:
		return terrain_id if grid.has_terrain_id(terrain_id) else &""
	match grid.get_terrain(cell).id:
		&"deep_water":
			return &"shallow_water"
		&"shallow_water":
			return &"sand"
	return &""


func _food_in(cell: Vector2i) -> ResourceSource:
	for s in sources:
		if s.def.satisfies != &"thirst" and grid.world_to_cell(s.position) == cell:
			return s
	return null


func _pond_in(cell: Vector2i) -> ResourceSource:
	for s in sources:
		if s.def.satisfies == &"thirst" and grid.world_to_cell(s.position) == cell:
			return s
	return null


## True si se puede plantar un árbol en [param pos]: tierra firme, sin árbol ni fuente.
func can_plant_tree(pos: Vector2) -> bool:
	if grid == null:
		return false
	var cell := grid.world_to_cell(pos)
	return grid.can_hold_tree(cell) and not grid.has_tree(cell) \
			and _food_in(cell) == null and _pond_in(cell) == null


func plant_tree(pos: Vector2, species: int, cause: StringName = &"player") -> bool:
	if not can_plant_tree(pos):
		return false
	var cell := grid.world_to_cell(pos)
	if not grid.plant_tree(cell, species):
		return false
	log_event(&"tree_planted", {"x": cell.x, "y": cell.y, "species": species, "by": String(cause)})
	return true


## Tala el árbol de la celda de [param pos] (queda el tocón). Devuelve si había.
func cut_tree(pos: Vector2, cause: StringName = &"player") -> bool:
	if grid == null:
		return false
	var cell := grid.world_to_cell(pos)
	if not grid.cut_tree(cell):
		return false
	log_event(&"tree_cut", {"x": cell.x, "y": cell.y, "by": String(cause)})
	return true


## Radio (unidades) en el que mata un rayo.
const LIGHTNING_RADIUS := 12.0


## Un rayo cae en [param pos]: mata a los que estén vivos a menos de
## [param radius] y quema el pasto de la celda. Devuelve los que mató.
func strike_lightning(pos: Vector2, radius: float = LIGHTNING_RADIUS, cause: StringName = &"player") -> Array[CrowState]:
	log_event(&"lightning_strike", {"x": pos.x, "y": pos.y, "by": String(cause)})
	var killed: Array[CrowState] = []
	var r2 := radius * radius
	for o in organisms():
		if o.alive and o.position.distance_squared_to(pos) <= r2 and o.kill(self, &"lightning"):
			killed.append(o)
	if grid != null:
		var cell := grid.world_to_cell(pos)
		if grid.in_bounds(cell) and not grid.is_water(cell):
			pasture[cell] = 0.0
	return killed


## Cuervo o animal más cercano a [param pos] dentro de [param radius] (sin
## contar los que ya se descompusieron), o null.
func organism_at(pos: Vector2, radius: float) -> CrowState:
	var best: CrowState = null
	var best_d := radius * radius
	for c in organisms():
		if c.remains_gone:
			continue
		var d := c.position.distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = c
	return best


## Cuervos y animales, en ese orden.
func organisms() -> Array[CrowState]:
	var out: Array[CrowState] = crows.duplicate()
	out.append_array(animals)
	return out


func get_organism(organism_id: int) -> CrowState:
	for c in crows:
		if c.id == organism_id:
			return c
	for a in animals:
		if a.id == organism_id:
			return a
	return null


func living_animals() -> Array[AnimalState]:
	var out: Array[AnimalState] = []
	for a in animals:
		if a.alive:
			out.append(a)
	return out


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
		"animals": animals.map(func(a): return a.to_dict()),
		"pasture": _pasture_to_array(),
		"sources": sources.map(func(s): return s.to_dict()),
		"items": items.map(func(i): return i.to_dict()),
		"bark_grubs": _cells_to_float_array(bark_grubs),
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
	for a in data.get("animals", []):
		var adef := setup.animal_def(StringName(a.get("species", "")))
		if adef == null:
			push_warning("Animal de especie desconocida '%s': se omite." % a.get("species", ""))
			continue
		var animal := AnimalState.new(int(a.get("id", 0)), adef)
		animal.load_dict(a)
		eco.animals.append(animal)
	for i in data.get("items", []):
		eco.items.append(WorldItem.from_dict(i))
	var bark: Array = data.get("bark_grubs", [])
	for i in range(0, bark.size() - 2, 3):
		eco.bark_grubs[Vector2i(int(bark[i]), int(bark[i + 1]))] = float(bark[i + 2])
	var past: Array = data.get("pasture", [])
	for i in range(0, past.size() - 2, 3):
		eco.pasture[Vector2i(int(past[i]), int(past[i + 1]))] = float(past[i + 2])
	for e in data.get("events", []):
		eco.events.append(_integral_numbers(e))
	return eco


## Pasto comido como lista plana [x, y, valor, ...] en orden de celda.
func _pasture_to_array() -> Array:
	return _cells_to_float_array(pasture)


static func _cells_to_float_array(d: Dictionary) -> Array:
	var cells := d.keys()
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var out := []
	for c in cells:
		out.append_array([c.x, c.y, d[c]])
	return out


## JSON lee todos los números como float; devuelve a int los que son enteros
## (ticks, ids) para que el resto del código los trate igual que antes de guardar.
static func _integral_numbers(e: Dictionary) -> Dictionary:
	var out := {}
	for k in e:
		var v = e[k]
		out[k] = int(v) if v is float and v == floorf(v) and absf(v) < 9.0e15 else v
	return out
