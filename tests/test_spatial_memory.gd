extends SceneTree
## Pruebas sin interfaz de la memoria espacial.
## Ejecutar: godot --headless --path . -s res://tests/test_spatial_memory.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const BUSH_DEF := preload("res://data/resources/berry_bush.tres")
const NOON := SimTime.TICKS_PER_HOUR * 12

var _failures := 0


func _initialize() -> void:
	_test_remembers_and_decays()
	_test_expected_fill_regresses_to_prior()
	_test_forgets_unreliable()
	_test_capacity_limit()
	_test_vanished_sources_are_erased()
	_test_best_source_prefers_full_and_close()
	_test_exploration_prefers_novel_regions()
	_test_roundtrip()
	_test_crow_uses_memory_out_of_sight()
	_test_crow_discovers_by_exploring()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _obs(id: int, pos: Vector2, amount: float, tick: int, kind: StringName = &"hunger") -> Dictionary:
	return {"source_id": id, "kind": kind, "position": pos, "amount": amount, "capacity": 100.0, "tick": tick}


func _mem() -> SpatialMemory:
	return SpatialMemory.new(CROW_DEF.memory)


func _test_remembers_and_decays() -> void:
	print("Recuerda y la fiabilidad decae")
	var m := _mem()
	var changes := m.update_from_perception([_obs(1, Vector2(10, 0), 100.0, 0)], Vector2.ZERO, 50.0, 0)
	_check(changes.discovered == [1], "informa el descubrimiento")
	var e: Dictionary = m.entries[1]
	var hl := int(CROW_DEF.memory.half_life_ticks)
	_check(is_equal_approx(m.reliability(e, 0), 1.0), "recién visto: fiabilidad 1")
	_check(is_equal_approx(m.reliability(e, hl), 0.5), "tras una vida media: 0.5")
	_check(m.reliability(e, hl * 2) < m.reliability(e, hl), "sigue bajando")


func _test_expected_fill_regresses_to_prior() -> void:
	print("Lo esperado tiende al supuesto a priori")
	var m := _mem()
	m.update_from_perception([_obs(1, Vector2.ZERO, 0.0, 0), _obs(2, Vector2(5, 0), 100.0, 0)], Vector2.ZERO, 50.0, 0)
	var prior := CROW_DEF.memory.prior_fill
	_check(m.expected_fill(m.entries[1], 0) == 0.0, "vista vacía: espera 0")
	var later := int(CROW_DEF.memory.half_life_ticks * 6)
	_check(absf(m.expected_fill(m.entries[1], later) - prior) < 0.02, "vacía vieja: vuelve a parecer prometedora")
	_check(absf(m.expected_fill(m.entries[2], later) - prior) < 0.02, "llena vieja: ya no es segura")


func _test_forgets_unreliable() -> void:
	print("Olvida lo poco fiable")
	var m := _mem()
	m.update_from_perception([_obs(1, Vector2.ZERO, 50.0, 0)], Vector2.ZERO, 50.0, 0)
	_check(m.forget(10).is_empty(), "no olvida lo reciente")
	var forgotten := m.forget(int(CROW_DEF.memory.half_life_ticks * 10))
	_check(forgotten == [1] and m.entries.is_empty(), "olvida tras mucho tiempo")


func _test_capacity_limit() -> void:
	print("Capacidad limitada")
	var m := _mem()
	var cap := CROW_DEF.memory.capacity
	for i in cap + 3:
		m.update_from_perception([_obs(i + 1, Vector2(1000 * i, 0), 50.0, i)], Vector2(1000 * i, 0), 10.0, i)
	var forgotten := m.forget(cap + 3)
	_check(m.entries.size() == cap, "no pasa de %d recuerdos" % cap)
	_check(forgotten == [1, 2, 3], "olvida los más viejos")


func _test_vanished_sources_are_erased() -> void:
	print("Lo que ya no está se borra al mirar")
	var m := _mem()
	m.update_from_perception([_obs(1, Vector2(10, 0), 50.0, 0)], Vector2.ZERO, 50.0, 0)
	var changes := m.update_from_perception([], Vector2.ZERO, 50.0, 5)
	_check(changes.vanished == [1] and not m.entries.has(1), "borra la fuente desaparecida")
	m.update_from_perception([_obs(2, Vector2(300, 0), 50.0, 6)], Vector2(300, 0), 50.0, 6)
	m.update_from_perception([], Vector2.ZERO, 50.0, 7)
	_check(m.entries.has(2), "no borra lo que está fuera de la vista")


func _test_best_source_prefers_full_and_close() -> void:
	print("Elige la mejor fuente recordada")
	var m := _mem()
	m.update_from_perception([
		_obs(1, Vector2(30, 0), 100.0, 0),
		_obs(2, Vector2(300, 0), 100.0, 0),
		_obs(3, Vector2(20, 0), 0.0, 0),
		_obs(4, Vector2(10, 0), 100.0, 0, &"thirst"),
	], Vector2.ZERO, 10.0, 0)
	var best := m.best_source(&"hunger", Vector2.ZERO, 0)
	_check(not best.is_empty() and best.entry.source_id == 1, "llena y cercana, no vacía ni de otra necesidad")
	_check(m.best_source(&"energy", Vector2.ZERO, 0).is_empty(), "nada para lo que no recuerda")


func _test_exploration_prefers_novel_regions() -> void:
	print("Explorar prefiere lo no visto")
	var m := _mem()
	m.mark_seen_area(Vector2(32, 32), 64.0, 16, 0)
	_check(m.novelty(Vector2(32, 32), 16, 0) == 0.0, "región recién vista: novedad 0")
	_check(m.novelty(Vector2(600, 600), 16, 0) == 1.0, "región nunca vista: novedad 1")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var target := m.pick_exploration_target([Vector2(40, 40), Vector2(200, 40)], Vector2(32, 32), 16, 0, rng)
	_check(target == Vector2(200, 40), "elige el punto en región nueva")


func _test_roundtrip() -> void:
	print("Persistencia de la memoria")
	var m := _mem()
	m.update_from_perception([_obs(1, Vector2(10, 5), 42.0, 3)], Vector2.ZERO, 50.0, 3)
	m.mark_seen_area(Vector2.ZERO, 50.0, 16, 3)
	var copy := _mem()
	copy.load_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	_check(copy.to_dict() == m.to_dict(), "to_dict/load_dict conserva fuentes y regiones")


func _test_crow_uses_memory_out_of_sight() -> void:
	print("El cuervo vuelve a una fuente que ya no ve")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var bush := eco.add_source(BUSH_DEF, Vector2(60, 0))
	eco.step(NOON)
	crow.position = Vector2(-150, 0)  # se aleja: ya no lo ve
	crow.needs.change(&"hunger", -60.0)
	var ate := false
	for t in range(NOON + 1, NOON + 400):
		eco.step(t)
		if crow.action == CrowState.Action.CONSUMING:
			ate = true
			break
	_check(ate and crow.target_source_id == bush.id, "llega y come de memoria")


func _test_crow_discovers_by_exploring() -> void:
	print("Sin recuerdos, explora y descubre")
	var setup: EcosystemSetup = load("res://data/worlds/prototype.tres")
	var eco := setup.build(SimRng.new(42).stream("world_layout"))
	var crow: CrowState = eco.crows[0]
	crow.needs.change(&"thirst", -40.0)
	for t in range(NOON, NOON + 400):
		eco.step(t)
	var found := eco.events.filter(func(e): return e.type == "source_discovered")
	_check(found.size() >= 1, "descubre fuentes (%d)" % found.size())
	_check(crow.memory.regions.size() > 6, "recorre varias regiones (%d)" % crow.memory.regions.size())
