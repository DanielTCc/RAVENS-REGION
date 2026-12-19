extends SceneTree
## Pruebas sin interfaz de necesidades, recursos y muerte.
## Ejecutar: godot --headless --path . -s res://tests/test_needs_simulation.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const BUSH_DEF := preload("res://data/resources/berry_bush.tres")
const POND_DEF := preload("res://data/resources/water_pond.tres")

var _failures := 0


func _initialize() -> void:
	_test_needs_decay()
	_test_resource_depletes_and_regenerates()
	_test_crow_dies_without_resources()
	_test_crow_survives_with_resources()
	_test_scarcity_kills_by_depletion()
	_test_data_not_mutated()
	_test_setup_is_deterministic()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _test_needs_decay() -> void:
	print("Necesidades bajan por tick")
	var needs := NeedsState.new(CROW_DEF.needs)
	var h0 := needs.get_value(&"hunger")
	var t0 := needs.get_value(&"thirst")
	for i in 10:
		needs.decay()
	_check(is_equal_approx(needs.get_value(&"hunger"), h0 - 0.8), "hambre baja 0.08 por tick")
	_check(is_equal_approx(needs.get_value(&"thirst"), t0 - 1.2), "sed baja 0.12 por tick")
	needs.change(&"hunger", -1000.0)
	_check(needs.get_value(&"hunger") == 0.0, "no baja de 0")
	_check(needs.depleted_need() == &"hunger", "detecta necesidad agotada")


func _test_resource_depletes_and_regenerates() -> void:
	print("Recursos se agotan y regeneran")
	var bush := ResourceSource.new(1, BUSH_DEF, Vector2.ZERO)
	var taken := bush.consume(1000.0)
	_check(is_equal_approx(taken, BUSH_DEF.capacity), "entrega solo lo disponible")
	_check(bush.is_empty(), "queda vacío")
	for i in BUSH_DEF.depleted_cooldown_ticks:
		bush.tick()
	_check(bush.is_empty(), "no regenera durante el enfriamiento")
	_check(bush.tick(), "avisa al volver a estar disponible")
	for i in 100000:
		bush.tick()
	_check(is_equal_approx(bush.amount, BUSH_DEF.capacity), "regenera hasta la capacidad")


func _test_crow_dies_without_resources() -> void:
	print("Muerte sin recursos")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var t := 0
	while crow.alive and t < 100000:
		t += 1
		eco.step(t)
	_check(not crow.alive, "muere")
	_check(crow.death_cause == &"thirst", "la causa es la sed (decae más rápido)")
	var deaths := eco.events.filter(func(e): return e.type == "crow_died")
	_check(deaths.size() == 1, "registra un evento de muerte")
	var energy := crow.needs.get_value(&"energy")
	eco.step(t + 1)
	_check(crow.needs.get_value(&"energy") == energy, "un cuervo muerto no cambia")


func _test_crow_survives_with_resources() -> void:
	print("Supervivencia con recursos cerca")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	eco.add_source(BUSH_DEF, Vector2(40, 0))
	eco.add_source(POND_DEF, Vector2(-40, 0))
	var saw := {}
	for t in range(1, 20001):
		eco.step(t)
		saw[crow.action] = true
	_check(crow.alive, "sigue vivo tras 20000 ticks (causa: %s, tick %d)" % [crow.death_cause, crow.death_tick])
	_check(saw.has(CrowState.Action.CONSUMING), "llegó a comer o beber")
	_check(saw.has(CrowState.Action.RESTING), "llegó a descansar")
	_check(saw.has(CrowState.Action.MOVING), "se movió hacia recursos")


func _test_scarcity_kills_by_depletion() -> void:
	print("Escasez: recurso que se agota mata")
	# Un arbusto sin regeneración: el cuervo lo agota y termina muriendo de hambre.
	var poor_bush: ResourceDef = BUSH_DEF.duplicate()
	poor_bush.regen_per_tick = 0.0
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	eco.add_source(poor_bush, Vector2(20, 0))
	eco.add_source(POND_DEF, Vector2(-20, 0))
	var t := 0
	while crow.alive and t < 200000:
		t += 1
		eco.step(t)
	_check(not crow.alive, "muere")
	_check(crow.death_cause == &"hunger", "la causa es el hambre")
	var depleted := eco.events.filter(func(e): return e.type == "resource_depleted")
	_check(depleted.size() >= 1, "registra el agotamiento del recurso")


func _test_data_not_mutated() -> void:
	print("Los datos de especie no se modifican")
	_check(CROW_DEF.get_need(&"hunger").initial_value == 80.0, "initial_value intacto")


func _test_setup_is_deterministic() -> void:
	print("El ecosistema inicial depende solo de la semilla")
	var setup: EcosystemSetup = load("res://data/worlds/prototype.tres")
	var a := setup.build(SimRng.new(42).stream("world_layout"))
	var b := setup.build(SimRng.new(42).stream("world_layout"))
	for t in range(1, 3001):
		a.step(t)
		b.step(t)
	_check(a.to_dict() == b.to_dict(), "misma semilla, mismo estado tras 3000 ticks")
	var water := a.sources.filter(func(s): return s.def == setup.water_def).size()
	var food := a.sources.filter(func(s): return s.def == setup.food_def).size()
	_check(food == setup.food_count, "crea todas las fuentes de comida")
	_check(water >= 1 and (setup.water_per_body or water == setup.water_count), "crea agua (%d fuentes)" % water)
