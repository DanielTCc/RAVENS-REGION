extends SceneTree
## Pruebas sin interfaz de las interacciones del cuervo con objetos del mundo:
## nueces, rocas, ramitas, escondites y lo que aprende de la experiencia.
## Ejecutar: godot --headless --path . -s res://tests/test_crow_interactions.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const CROW_DEF := preload("res://data/organisms/crow.tres")
const POND := preload("res://data/resources/water_pond.tres")
## Mediodía del primer día de otoño.
const AUTUMN := SimTime.TICKS_PER_DAY * SimTime.DAYS_PER_SEASON * 2 + SimTime.TICKS_PER_HOUR * 12
const SPRING := SimTime.TICKS_PER_HOUR * 12

var _failures := 0


func _initialize() -> void:
	_test_oaks_drop_nuts_in_autumn()
	_test_knowledge_learns_what_works()
	_test_crow_opens_nuts_and_learns()
	_test_crow_uses_twigs_for_grubs()
	_test_crow_caches_and_retrieves()
	_test_watcher_steals_and_owner_learns()
	_test_roundtrip()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


## Pasto con una franja de roca a la derecha y robles alrededor del centro.
func _world(oaks := true, rock := true, extra_trees := false) -> EcosystemState:
	var eco := EcosystemState.new()
	eco.seed = 11
	var w := 30
	var h := 16
	var g := WorldGrid.new(w, h, 16, SETUP.world_gen.terrains)
	for y in h:
		for x in w:
			g.set_terrain(Vector2i(x, y), &"grass")
	if rock:
		for y in h:
			g.set_terrain(Vector2i(20, y), &"rock")
	for cell in [Vector2i(10, 6), Vector2i(12, 9), Vector2i(8, 10), Vector2i(14, 5)]:
		g.trees[cell] = 0 if oaks else 1
	if extra_trees:
		for cell in [Vector2i(6, 4), Vector2i(16, 11), Vector2i(5, 12), Vector2i(17, 3)]:
			g.trees[cell] = 1
	eco.set_grid(g)
	eco.add_source(POND, g.cell_to_world(Vector2i(11, 12)))
	return eco


func _set_need(crow: CrowState, need: StringName, v: float) -> void:
	crow.needs.change(need, v - crow.needs.get_value(need))


func _run(eco: EcosystemState, from: int, ticks: int) -> int:
	for t in range(from, from + ticks):
		eco.step(t)
	return from + ticks


func _count(eco: EcosystemState, kind: StringName) -> int:
	return eco.items.filter(func(i): return i.kind == kind).size()


func _test_oaks_drop_nuts_in_autumn() -> void:
	print("Los robles sueltan nueces en otoño y no en primavera")
	var eco := _world()
	eco.current_tick = SPRING
	_run(eco, SPRING, SimTime.TICKS_PER_DAY * 2)
	_check(_count(eco, WorldItem.NUT) == 0, "en primavera no hay nueces (%d)" % _count(eco, WorldItem.NUT))
	var eco2 := _world()
	_run(eco2, AUTUMN, SimTime.TICKS_PER_DAY * 2)
	var nuts := _count(eco2, WorldItem.NUT)
	_check(nuts > 0 and nuts <= 4 * EcosystemState.MAX_NUTS_PER_TREE, "en otoño caen nueces (%d)" % nuts)
	var pines := _world(false)
	_run(pines, AUTUMN, SimTime.TICKS_PER_DAY * 2)
	_check(_count(pines, WorldItem.NUT) == 0, "los pinos no dan nueces")


func _test_knowledge_learns_what_works() -> void:
	print("Lo aprendido sigue a los resultados")
	var k := CrowKnowledge.new(CROW_DEF.interactions)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var options := [CrowKnowledge.NUT_PECK, CrowKnowledge.NUT_DROP_ROCK]
	var learned := false
	for i in 30:
		var m := k.choose(options, rng)
		var ok := m == CrowKnowledge.NUT_DROP_ROCK or i % 4 == 0
		learned = k.record(m, 0.7 if ok else 0.0, ok, i) or learned
	_check(k.tries(CrowKnowledge.NUT_DROP_ROCK) > k.tries(CrowKnowledge.NUT_PECK), "termina prefiriendo la roca")
	_check(k.preferred(&"open_nut") == CrowKnowledge.NUT_DROP_ROCK, "la roca es su técnica preferida")
	_check(learned and k.learned.has(CrowKnowledge.NUT_DROP_ROCK), "lo da por aprendido")
	var wary := CrowKnowledge.new(CROW_DEF.interactions)
	_check(not wary.is_wary(), "sin experiencia no desconfía")
	wary.record(CrowKnowledge.CACHE_WATCHED, 0.0, false, 0)
	wary.record(CrowKnowledge.CACHE_WATCHED, 0.0, false, 1)
	for i in 3:
		wary.record(CrowKnowledge.CACHE_ALONE, 1.0, true, 2 + i)
	_check(wary.is_wary(), "tras perder escondites a la vista, desconfía")
	_check(wary.learned.has(CrowKnowledge.CACHE_ALONE), "aprendió a esconder a escondidas")


func _test_crow_opens_nuts_and_learns() -> void:
	print("Un cuervo con hambre y sin arbustos vive de nueces y aprende a abrirlas")
	var eco := _world()
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(12, 7)))
	_set_need(crow, &"hunger", 35.0)
	var t := _run(eco, AUTUMN, SimTime.TICKS_PER_DAY * 4)
	var k := crow.knowledge
	print("    abiertas %d · fallidas %d · picotear %d (%.2f) · roca %d (%.2f) · suelo %d (%.2f) · rocas conocidas %d" % [
		crow.stats.nuts_opened, crow.stats.nuts_failed,
		k.tries(CrowKnowledge.NUT_PECK), k.value(CrowKnowledge.NUT_PECK),
		k.tries(CrowKnowledge.NUT_DROP_ROCK), k.value(CrowKnowledge.NUT_DROP_ROCK),
		k.tries(CrowKnowledge.NUT_DROP_GROUND), k.value(CrowKnowledge.NUT_DROP_GROUND), k.rocks.size()])
	_check(crow.alive, "sigue vivo (hambre %d)" % crow.needs.get_value(&"hunger"))
	_check(crow.stats.nuts_opened >= 3, "abrió nueces (%d)" % crow.stats.nuts_opened)
	_check(not k.nut_trees.is_empty(), "recuerda robles con nueces")
	_check(not k.rocks.is_empty(), "recuerda dónde hay rocas")
	var methods := 0
	for m in CrowKnowledge.GROUPS[&"open_nut"]:
		if k.tries(m) > 0:
			methods += 1
	_check(methods >= 2, "probó más de una forma de abrirlas (%d)" % methods)
	_check(k.preferred(&"open_nut") == CrowKnowledge.NUT_DROP_ROCK,
			"con una roca cerca, prefiere soltarlas sobre la roca (%s)" % k.preferred(&"open_nut"))
	var opened := eco.events.filter(func(e): return e.type == "nut_opened" and e.crow == crow.id)
	_check(not opened.is_empty() and HistoryText.describe(opened[0], eco) != "", "la historia lo cuenta")
	_check(t > AUTUMN, "corrió la simulación")


func _test_crow_uses_twigs_for_grubs() -> void:
	print("En un pinar busca larvas y aprende que con una ramita rinde más")
	var eco := _world(false, false, true)
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(11, 8)))
	_set_need(crow, &"hunger", 35.0)
	_run(eco, SPRING, SimTime.TICKS_PER_DAY * 4)
	var k := crow.knowledge
	print("    larvas %d · ramitas hechas %d · pico %d (%.2f) · ramita %d (%.2f) · lleva '%s'" % [
		crow.stats.grubs, crow.stats.tools_made, k.tries(CrowKnowledge.GRUB_BEAK), k.value(CrowKnowledge.GRUB_BEAK),
		k.tries(CrowKnowledge.GRUB_TWIG), k.value(CrowKnowledge.GRUB_TWIG), crow.carrying])
	_check(crow.alive, "sigue vivo (%s)" % crow.death_cause)
	_check(crow.stats.grubs >= 3, "comió larvas (%d)" % crow.stats.grubs)
	_check(k.tries(CrowKnowledge.GRUB_TWIG) > 0, "usó una ramita")
	_check(k.value(CrowKnowledge.GRUB_TWIG) > k.value(CrowKnowledge.GRUB_BEAK), "la ramita le rinde más que el pico")
	_check(k.preferred(&"grubs") == CrowKnowledge.GRUB_TWIG, "prefiere la ramita")


func _test_crow_caches_and_retrieves() -> void:
	print("Satisfecho en otoño esconde nueces y con hambre vuelve a buscarlas")
	var eco := _world(true, false)
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(11, 8)))
	eco.current_tick = AUTUMN
	for i in 9:
		eco.add_item(WorldItem.NUT, eco.grid.cell_to_world(Vector2i(9 + i % 3, 7 + floori(i / 3.0))))
	var t := AUTUMN
	for i in 600:
		_set_need(crow, &"hunger", 100.0)
		_set_need(crow, &"thirst", 100.0)
		_set_need(crow, &"energy", 100.0)
		eco.step(t)
		t += 1
	_check(crow.stats.cached >= 2, "escondió nueces (%d)" % crow.stats.cached)
	_check(_count(eco, WorldItem.CACHE) == crow.knowledge.own_caches().size(), "recuerda sus escondites")
	# Ahora no hay nueces sueltas: con hambre, desentierra.
	for item in eco.items.duplicate():
		if item.kind == WorldItem.NUT:
			eco.remove_item(item.id)
	eco.grid.trees.clear()
	t = AUTUMN + SimTime.TICKS_PER_DAY  # a la mañana siguiente
	_set_need(crow, &"hunger", 50.0)
	_run(eco, t, SimTime.TICKS_PER_HOUR * 6)
	_check(crow.stats.caches_retrieved >= 1, "recuperó escondites (%d)" % crow.stats.caches_retrieved)
	_check(crow.knowledge.tries(CrowKnowledge.CACHE_ALONE) >= 1, "aprendió que esconder sirvió")


func _test_watcher_steals_and_owner_learns() -> void:
	print("Otro cuervo ve dónde entierra, le roba y el dueño aprende")
	var eco := _world(false, false)
	var owner := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(10, 8)))
	var thief := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(13, 8)))
	owner.carrying = WorldItem.NUT
	owner.perception_radius = 96.0
	thief.perception_radius = 96.0
	owner.intent = &"cache_food"
	owner.behavior = CrowInteractions.BEHAVIOR_CACHE
	var status := CrowState.Status.RUNNING
	var t := AUTUMN
	while status == CrowState.Status.RUNNING and t < AUTUMN + 300:
		status = CrowInteractions.run(owner, eco, t) as CrowState.Status
		t += 1
	_check(owner.stats.cached == 1, "el dueño enterró la nuez")
	_check(thief.knowledge.spotted_caches().size() == 1, "el otro lo vio y lo recuerda")
	_check(owner.knowledge.caches.values()[0].watched, "el dueño sabe que lo miraban")
	_set_need(thief, &"hunger", 30.0)
	thief.intent = &"forage_nuts"
	thief.behavior = CrowInteractions.BEHAVIOR_NUTS
	status = CrowState.Status.RUNNING
	while thief.carrying != WorldItem.NUT and t < AUTUMN + 600:
		CrowInteractions.run(thief, eco, t)
		t += 1
	_check(thief.stats.caches_stolen == 1, "el ladrón se llevó la nuez")
	owner._reset_task()
	owner.behavior = CrowInteractions.BEHAVIOR_NUTS
	_set_need(owner, &"hunger", 30.0)
	while owner.stats.caches_lost == 0 and t < AUTUMN + 900:
		CrowInteractions.run(owner, eco, t)
		t += 1
	_check(owner.stats.caches_lost == 1, "el dueño encontró el escondite vacío")
	_check(owner.knowledge.value(CrowKnowledge.CACHE_WATCHED) < CROW_DEF.interactions.untried_value,
			"aprendió que enterrar a la vista sale mal")


func _test_roundtrip() -> void:
	print("Objetos, lo aprendido y la tarea en curso sobreviven al guardado")
	var eco := _world()
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(12, 7)))
	_set_need(crow, &"hunger", 35.0)
	var t := _run(eco, AUTUMN, SimTime.TICKS_PER_DAY)
	var setup: EcosystemSetup = SETUP.duplicate()
	setup.crow_def = CROW_DEF
	setup.climate = null  # el mundo de prueba no tiene clima
	var copy := EcosystemState.from_dict(SaveGame.restore_floats(JSON.parse_string(SaveGame.to_json(SaveGame.exact_floats(eco.to_dict())))), setup)
	_check(copy.items.size() == eco.items.size(), "mismos objetos sueltos (%d)" % eco.items.size())
	var c2: CrowState = copy.crows[0]
	_check(c2.knowledge.to_dict() == crow.knowledge.to_dict(), "mismo conocimiento")
	_check(c2.carrying == crow.carrying and c2.task_phase == crow.task_phase, "misma tarea en curso")
	_run(eco, t, 500)
	_run(copy, t, 500)
	_check(c2.position.is_equal_approx(crow.position), "sigue exactamente igual después de cargar")
	_check(c2.stats.nuts_opened == crow.stats.nuts_opened, "mismas nueces abiertas")
