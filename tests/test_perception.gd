extends SceneTree
## Pruebas sin interfaz de la percepción por radio.
## Ejecutar: godot --headless --path . -s res://tests/test_perception.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const BUSH_DEF := preload("res://data/resources/berry_bush.tres")
const SETUP := preload("res://data/worlds/prototype.tres")
const NOON := SimTime.TICKS_PER_HOUR * 12
const MIDNIGHT := SimTime.TICKS_PER_DAY

var _failures := 0


func _initialize() -> void:
	_test_sees_only_within_radius()
	_test_night_reduces_radius()
	_test_forest_reduces_radius()
	_test_observation_is_a_snapshot()
	_test_crow_perceives_each_tick()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _ids(obs: Array[Dictionary]) -> Array:
	return obs.map(func(o): return o.source_id)


func _test_sees_only_within_radius() -> void:
	print("Solo ve dentro del radio")
	var eco := EcosystemState.new()
	var near := eco.add_source(BUSH_DEF, Vector2(50, 0))
	var far := eco.add_source(BUSH_DEF, Vector2(500, 0))
	var obs := Perception.scan(eco, Vector2.ZERO, 96.0, NOON)
	_check(_ids(obs).has(near.id), "ve la fuente cercana")
	_check(not _ids(obs).has(far.id), "no ve la lejana")


func _test_night_reduces_radius() -> void:
	print("De noche ve menos")
	var eco := EcosystemState.new()
	var p: PerceptionDef = CROW_DEF.perception
	var day_r := Perception.effective_radius(p, eco, Vector2.ZERO, NOON)
	var night_r := Perception.effective_radius(p, eco, Vector2.ZERO, MIDNIGHT)
	_check(is_equal_approx(day_r, p.radius), "de día usa el radio completo")
	_check(is_equal_approx(night_r, p.radius * p.night_multiplier), "de noche se reduce")


func _test_forest_reduces_radius() -> void:
	print("El bosque tapa la vista")
	var g := WorldGrid.new(4, 1, 16, SETUP.world_gen.terrains)
	g.set_terrain(Vector2i(0, 0), &"grass")
	g.set_terrain(Vector2i(1, 0), &"forest_floor")
	var eco := EcosystemState.new()
	eco.set_grid(g)
	var p: PerceptionDef = CROW_DEF.perception
	var open_r := Perception.effective_radius(p, eco, g.cell_to_world(Vector2i(0, 0)), NOON)
	var forest_r := Perception.effective_radius(p, eco, g.cell_to_world(Vector2i(1, 0)), NOON)
	_check(forest_r < open_r, "radio en bosque (%.0f) < radio en pasto (%.0f)" % [forest_r, open_r])


func _test_observation_is_a_snapshot() -> void:
	print("Lo observado es una copia")
	var eco := EcosystemState.new()
	var bush := eco.add_source(BUSH_DEF, Vector2(10, 0))
	var obs := Perception.scan(eco, Vector2.ZERO, 96.0, NOON)
	bush.consume(1000.0)
	_check(obs[0].amount == BUSH_DEF.capacity, "la observación no cambia con el mundo")
	_check(obs[0].kind == &"hunger", "registra qué necesidad satisface")


func _test_crow_perceives_each_tick() -> void:
	print("El cuervo percibe al avanzar")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var bush := eco.add_source(BUSH_DEF, Vector2(60, 0))
	eco.step(NOON)
	_check(_ids(crow.perceived).has(bush.id), "lo ve de día")
	eco.step(MIDNIGHT)
	_check(not _ids(crow.perceived).has(bush.id), "no lo ve de noche a 60 unidades")
