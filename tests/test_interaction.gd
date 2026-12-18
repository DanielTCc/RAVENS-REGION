extends SceneTree
## Pruebas sin interfaz de las acciones del jugador sobre el ecosistema.
## Ejecutar: godot --headless --path . -s res://tests/test_interaction.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const BUSH_DEF := preload("res://data/resources/berry_bush.tres")
const SETUP := preload("res://data/worlds/prototype.tres")
const NOON := SimTime.TICKS_PER_HOUR * 12

var _failures := 0


func _initialize() -> void:
	_test_place_rules()
	_test_remove_source()
	_test_crow_learns_source_was_removed()
	_test_crow_finds_placed_food()
	_test_pick_at_point()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _test_place_rules() -> void:
	print("Dónde se puede poner una fuente")
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	var rock: Array[Vector2i] = eco.grid.cells_with_terrain([&"rock"])
	_check(not eco.can_place_source(eco.grid.cell_to_world(rock[0])), "no en roca")
	var taken := eco.sources[0].position
	_check(not eco.can_place_source(taken + Vector2(3, 3)), "no en una celda ocupada")
	var free := Vector2.INF
	for c in eco.grid.cells_with_terrain([&"grass"]):
		if eco.can_place_source(eco.grid.cell_to_world(c)):
			free = eco.grid.cell_to_world(c)
			break
	_check(free != Vector2.INF, "sí en pasto libre")
	_check(eco.snap_to_cell(free + Vector2(5, -6)) == free, "ajusta al centro de la celda")


func _test_remove_source() -> void:
	print("Quitar una fuente")
	var eco := EcosystemState.new()
	var bush := eco.add_source(BUSH_DEF, Vector2(10, 0))
	_check(eco.remove_source(bush.id), "la quita")
	_check(eco.get_source(bush.id) == null and eco.sources.is_empty(), "ya no existe")
	_check(not eco.remove_source(bush.id), "quitarla dos veces falla")
	_check(eco.events.back().type == "source_removed", "registra el evento")


func _test_crow_learns_source_was_removed() -> void:
	print("El cuervo descubre que la fuente ya no está")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var bush := eco.add_source(BUSH_DEF, Vector2(60, 0))
	eco.step(NOON)
	_check(crow.memory.entries.has(bush.id), "la recuerda")
	crow.position = Vector2(-300, 0)
	eco.remove_source(bush.id)
	crow.needs.change(&"hunger", -60.0)
	for t in range(NOON + 1, NOON + 400):
		eco.step(t)
		if not crow.memory.entries.has(bush.id):
			break
	_check(not crow.memory.entries.has(bush.id), "la borra de su memoria al volver a mirar")
	_check(crow.alive, "sigue vivo")


func _test_crow_finds_placed_food() -> void:
	print("Una fuente nueva cerca se descubre y se usa")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	eco.step(NOON)
	crow.needs.change(&"hunger", -60.0)
	var bush := eco.add_source(BUSH_DEF, Vector2(40, 0))
	var ate := false
	for t in range(NOON + 1, NOON + 200):
		eco.step(t)
		if crow.action == CrowState.Action.CONSUMING and crow.target_source_id == bush.id:
			ate = true
			break
	_check(ate, "come de la fuente puesta por el jugador")


func _test_pick_at_point() -> void:
	print("Elegir con el puntero")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2(100, 100))
	var bush := eco.add_source(BUSH_DEF, Vector2(10, 0))
	_check(eco.crow_at(Vector2(104, 98), 10.0) == crow, "encuentra el cuervo cercano")
	_check(eco.crow_at(Vector2(150, 100), 10.0) == null, "nada si está lejos")
	_check(eco.source_at(Vector2(12, 2), 9.0) == bush, "encuentra la fuente cercana")
