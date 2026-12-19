extends SceneTree
## Pruebas sin interfaz de la cuadrícula lógica, la generación y la navegación.
## Ejecutar: godot --headless --path . -s res://tests/test_world_grid.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const CROW_DEF := preload("res://data/organisms/crow.tres")

var _failures := 0


func _initialize() -> void:
	_test_generation_is_deterministic()
	_test_coordinates()
	_test_path_avoids_rocks()
	_test_unreachable_goal()
	_test_terrain_cost_slows_movement()
	_test_path_prefers_cheap_terrain()
	_test_sources_spawn_on_terrain()
	_test_grid_roundtrip()
	_test_trees()
	_test_player_terrain()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _terrains() -> Array[TerrainDef]:
	return SETUP.world_gen.terrains


func _flat_grid(w: int, h: int) -> WorldGrid:
	var g := WorldGrid.new(w, h, 16, _terrains())
	for y in h:
		for x in w:
			g.set_terrain(Vector2i(x, y), &"grass")
	return g


func _test_generation_is_deterministic() -> void:
	print("La generación depende solo de la semilla")
	var a := SETUP.world_gen.generate(SimRng.new(5).stream("world_layout"))
	var b := SETUP.world_gen.generate(SimRng.new(5).stream("world_layout"))
	var c := SETUP.world_gen.generate(SimRng.new(6).stream("world_layout"))
	_check(a.cells == b.cells, "misma semilla, mismo terreno")
	_check(a.cells != c.cells, "otra semilla, otro terreno")
	var kinds := {}
	for v in a.cells:
		kinds[v] = true
	_check(kinds.size() >= 4, "hay variedad de terrenos (%d tipos)" % kinds.size())


func _test_coordinates() -> void:
	print("Conversión mundo <-> celda")
	var g := _flat_grid(10, 10)
	_check(g.world_to_cell(Vector2(17, 33)) == Vector2i(1, 2), "punto a celda")
	_check(g.cell_to_world(Vector2i(1, 2)) == Vector2(24, 40), "celda a centro")
	_check(g.world_to_cell(Vector2(-1, 0)) == Vector2i(-1, 0), "fuera de rango hacia negativo")
	_check(g.cells_in_radius(Vector2(80, 80), 16).size() == 4, "celdas en un radio")


func _test_path_avoids_rocks() -> void:
	print("A* rodea obstáculos")
	var g := _flat_grid(10, 10)
	for y in range(0, 9):
		g.set_terrain(Vector2i(5, y), &"rock")
	var nav := GridNavigator.new(g)
	var target := g.cell_to_world(Vector2i(8, 1))
	var path := nav.find_path(g.cell_to_world(Vector2i(1, 1)), target)
	_check(not path.is_empty(), "encuentra camino")
	_check(path[path.size() - 1] == target, "termina en el destino")
	var crosses_rock := false
	for p in path:
		if not g.is_passable(g.world_to_cell(p)):
			crosses_rock = true
	_check(not crosses_rock, "no atraviesa roca")
	_check(path.has(g.cell_to_world(Vector2i(5, 9))), "pasa por el hueco")


func _test_unreachable_goal() -> void:
	print("Destino encerrado")
	var g := _flat_grid(10, 10)
	for y in 10:
		g.set_terrain(Vector2i(5, y), &"rock")
	var eco := EcosystemState.new()
	eco.set_grid(g)
	var path := eco.find_path(g.cell_to_world(Vector2i(1, 1)), g.cell_to_world(Vector2i(8, 1)))
	_check(path.is_empty() or g.world_to_cell(path[path.size() - 1]).x < 5, "no cruza el muro")
	var crow := eco.add_crow(CROW_DEF, g.cell_to_world(Vector2i(4, 1)))
	var ok := crow.travel_to(eco, g.cell_to_world(Vector2i(8, 1)))
	var steps := 0
	while ok and steps < 50:
		ok = crow.travel_to(eco, g.cell_to_world(Vector2i(8, 1)))
		steps += 1
	_check(not ok, "travel_to informa que no puede llegar")


func _travel_ticks(terrain: StringName) -> int:
	var g := _flat_grid(20, 1)
	for x in 20:
		g.set_terrain(Vector2i(x, 0), terrain)
	var eco := EcosystemState.new()
	eco.set_grid(g)
	var crow := eco.add_crow(CROW_DEF, g.cell_to_world(Vector2i(0, 0)))
	var target := g.cell_to_world(Vector2i(19, 0))
	var ticks := 0
	while crow.position != target and ticks < 10000:
		crow.travel_to(eco, target)
		ticks += 1
	return ticks


func _test_terrain_cost_slows_movement() -> void:
	print("El costo del terreno frena")
	var fast := _travel_ticks(&"grass")
	var slow := _travel_ticks(&"shallow_water")
	_check(slow > fast * 2, "agua (%d ticks) es más lenta que pasto (%d ticks)" % [slow, fast])


func _test_path_prefers_cheap_terrain() -> void:
	print("A* prefiere el terreno barato")
	var g := _flat_grid(20, 3)
	for x in 20:
		g.set_terrain(Vector2i(x, 1), &"deep_water")
	var nav := GridNavigator.new(g)
	var path := nav.find_path(g.cell_to_world(Vector2i(0, 1)), g.cell_to_world(Vector2i(19, 1)))
	var water := 0
	for p in path:
		if g.get_terrain(g.world_to_cell(p)).id == &"deep_water":
			water += 1
	_check(water <= 2, "bordea el agua profunda (%d de %d pasos en agua)" % [water, path.size()])


func _test_sources_spawn_on_terrain() -> void:
	print("Fuentes y cuervos aparecen en su terreno")
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	_check(eco.grid != null, "el prototipo tiene cuadrícula")
	var ok := true
	for s in eco.sources:
		var t := eco.grid.get_terrain(eco.grid.world_to_cell(s.position))
		if not s.def.spawn_terrains.is_empty() and not s.def.spawn_terrains.has(t.id):
			ok = false
	_check(ok, "cada fuente está en un terreno permitido (si existe en el mapa)")
	for crow in eco.crows:
		_check(eco.grid.is_passable(eco.grid.world_to_cell(crow.position)), "el cuervo nace en celda transitable")


func _test_grid_roundtrip() -> void:
	print("Persistencia de la cuadrícula")
	var a := SETUP.world_gen.generate(SimRng.new(9).stream("world_layout"))
	var data := a.to_dict()
	var b := WorldGrid.new(0, 0, 16, _terrains())
	b.load_dict(JSON.parse_string(JSON.stringify(data)))
	_check(a.cells == b.cells and a.width == b.width, "to_dict/load_dict conserva el terreno")


func _test_trees() -> void:
	print("Árboles: generación, plantar, talar y guardar")
	var a := SETUP.world_gen.generate(SimRng.new(9).stream("world_layout"))
	var b := SETUP.world_gen.generate(SimRng.new(9).stream("world_layout"))
	_check(not a.trees.is_empty() and a.trees == b.trees, "misma semilla, mismos árboles (%d)" % a.trees.size())
	var species := {}
	for c in a.trees:
		species[a.trees[c]] = true
		if not a.can_hold_tree(c):
			_check(false, "árbol en terreno inválido %s" % c)
	_check(species.size() >= 2, "hay más de una especie (%d)" % species.size())
	var g := _flat_grid(6, 3)
	g.set_terrain(Vector2i(5, 0), &"shallow_water")
	_check(g.plant_tree(Vector2i(1, 1), 1) and g.tree_species(Vector2i(1, 1)) == 1, "se planta un pino en el pasto")
	_check(not g.plant_tree(Vector2i(1, 1), 0), "no se planta dos veces en la misma celda")
	_check(not g.plant_tree(Vector2i(5, 0), 0), "ni en el agua")
	_check(g.cut_tree(Vector2i(1, 1)) and not g.has_tree(Vector2i(1, 1)) and g.stumps.has(Vector2i(1, 1)), "talar deja un tocón")
	g.plant_tree(Vector2i(2, 2), 2)
	var data: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict()))
	var r := WorldGrid.new(0, 0, 16, _terrains())
	r.load_dict(data)
	_check(r.trees == g.trees and r.stumps == g.stumps, "los árboles y tocones se guardan")
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(a.to_dict()))
	legacy.erase("trees")
	legacy.erase("stumps")
	var restored := WorldGrid.new(0, 0, 16, _terrains())
	restored.load_dict(legacy)
	_check(restored.trees == a.trees, "una partida vieja sin árboles guardados recupera los mismos")


func _test_player_terrain() -> void:
	print("El jugador cambia el terreno")
	var eco := EcosystemState.new()
	var g := _flat_grid(8, 3)
	eco.set_grid(g)
	var cell := Vector2i(3, 1)
	var p := g.cell_to_world(cell)
	var changes := [0]
	g.changed.connect(func(): changes[0] += 1)
	_check(eco.paint_terrain(p, &"sand") and g.get_terrain(cell).id == &"sand", "pinta arena")
	_check(changes[0] == 1, "la cuadrícula avisa el cambio")
	_check(not eco.paint_terrain(p, &"sand"), "pintar lo mismo no cambia nada")
	# Roca: corta el camino del medio.
	for y in 3:
		eco.paint_terrain(g.cell_to_world(Vector2i(4, y)), &"rock")
	var path := eco.find_path(g.cell_to_world(Vector2i(0, 1)), g.cell_to_world(Vector2i(7, 1)))
	var reached := not path.is_empty() and g.world_to_cell(path[path.size() - 1]) == Vector2i(7, 1)
	_check(not reached, "una pared de roca corta la navegación")
	eco.paint_terrain(g.cell_to_world(Vector2i(4, 1)), &"grass")
	path = eco.find_path(g.cell_to_world(Vector2i(0, 1)), g.cell_to_world(Vector2i(7, 1)))
	_check(not path.is_empty() and g.world_to_cell(path[path.size() - 1]) == Vector2i(7, 1), "abrir un hueco la reabre")
	# La roca no tapa a un organismo ni una fuente.
	var crow := eco.add_crow(CROW_DEF, g.cell_to_world(Vector2i(1, 0)))
	_check(not eco.paint_terrain(crow.position, &"rock"), "no pone roca encima de un cuervo")
	# El agua ahoga un arbusto y el árbol.
	var bush := eco.add_source(SETUP.food_def, g.cell_to_world(Vector2i(6, 0)))
	_check(not eco.paint_terrain(bush.position, &"rock"), "ni encima de un arbusto")
	_check(eco.paint_terrain(bush.position, &"shallow_water") and eco.get_source(bush.id) == null, "el agua ahoga el arbusto")
	g.plant_tree(Vector2i(6, 2), 0)
	eco.paint_terrain(g.cell_to_world(Vector2i(6, 2)), &"deep_water")
	_check(not g.has_tree(Vector2i(6, 2)), "y el árbol")
	# Secar: profunda -> poco profunda -> arena; quita la charca.
	var wet := g.cell_to_world(Vector2i(6, 2))
	_check(eco.paint_terrain(wet, EcosystemState.DRY) and g.get_terrain(Vector2i(6, 2)).id == &"shallow_water", "secar el agua profunda la deja poco profunda")
	_check(eco.paint_terrain(wet, EcosystemState.DRY) and g.get_terrain(Vector2i(6, 2)).id == &"sand", "y después queda arena")
	_check(not eco.can_paint_terrain(wet, EcosystemState.DRY), "la arena no se seca más")
	var pond := eco.add_source(SETUP.water_def, g.cell_to_world(Vector2i(0, 2)))
	_check(eco.paint_terrain(pond.position, EcosystemState.DRY) and eco.get_source(pond.id) == null, "secar quita la charca")
	# Árboles desde el ecosistema, con evento.
	var spot := g.cell_to_world(Vector2i(2, 2))
	_check(eco.plant_tree(spot, 2) and eco.events[-1].type == "tree_planted", "plantar un abedul queda en el registro")
	_check(not eco.can_place_source(spot), "no se pone una fuente debajo de un árbol")
	_check(eco.cut_tree(spot) and eco.events[-1].type == "tree_cut", "talarlo también")
	# Pasto comido: al cambiar el terreno se olvida.
	var grass_cell := Vector2i(0, 0)
	eco.graze(grass_cell, 0.5)
	eco.paint_terrain(g.cell_to_world(grass_cell), &"dirt")
	_check(not eco.pasture.has(grass_cell), "el pasto comido de la celda se olvida")
	# Guardar y cargar conserva el terreno pintado.
	var back := EcosystemState.from_dict(JSON.parse_string(JSON.stringify(eco.to_dict())), SETUP)
	_check(back.grid.get_terrain(Vector2i(4, 0)).id == &"rock" and back.grid.stumps.has(Vector2i(2, 2)), "guardar conserva el terreno y los tocones")
