extends SceneTree
## Pruebas sin interfaz de los animales (vaca, caballo, oveja, gallina), del
## lugar para dormir (nunca en el agua; en un árbol si vuela) y de la
## descomposición de los cuerpos.
## Ejecutar: godot --headless --path . -s res://tests/test_animals.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const CROW_DEF := preload("res://data/organisms/crow.tres")
const COW := preload("res://data/organisms/cow.tres")
const HORSE := preload("res://data/organisms/horse.tres")
const SHEEP := preload("res://data/organisms/sheep.tres")
const CHICKEN := preload("res://data/organisms/chicken.tres")
const BUSH := preload("res://data/resources/berry_bush.tres")
const POND := preload("res://data/resources/water_pond.tres")
const DAY := SimTime.TICKS_PER_DAY

var _failures := 0


func _initialize() -> void:
	_test_world_spawns_species()
	_test_never_rests_in_water()
	_test_crow_sleeps_in_tree()
	_test_rest_spot_from_water()
	_test_grazing_uses_and_regrows_pasture()
	_test_only_usable_sources()
	_test_animals_drink_at_shore()
	_test_sheep_return_to_flock()
	_test_horse_gallops_faster()
	_test_chicken_goes_home()
	_test_corpse_decomposes()
	_test_heat_speeds_decomposition()
	_test_save_roundtrip_and_migration()
	_test_history_texts()
	_test_lightning()
	_test_sheet()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


## Mundo de prueba: pasto con un lago a la izquierda y un bosque a la derecha.
func _small_world(w := 24, h := 12) -> EcosystemState:
	var eco := EcosystemState.new()
	eco.seed = 7
	var g := WorldGrid.new(w, h, 16, SETUP.world_gen.terrains)
	for y in h:
		for x in w:
			g.set_terrain(Vector2i(x, y), &"grass")
	for y in h:
		for x in 4:
			g.set_terrain(Vector2i(x, y), &"shallow_water")
	for y in h:
		for x in range(w - 5, w):
			g.set_terrain(Vector2i(x, y), &"forest_floor")
	g.generate_trees()
	eco.set_grid(g)
	return eco


func _species_count(eco: EcosystemState, id: StringName) -> int:
	return eco.animals.filter(func(a): return a.def.species_id == id).size()


func _test_world_spawns_species() -> void:
	print("El mundo nace con vacas, caballos, ovejas y gallinas")
	var a := SETUP.build(SimRng.new(3).stream("world_layout"))
	var b := SETUP.build(SimRng.new(3).stream("world_layout"))
	_check(_species_count(a, &"cow") == 4 and _species_count(a, &"horse") == 3, "4 vacas y 3 caballos")
	_check(_species_count(a, &"sheep") == 6 and _species_count(a, &"chicken") == 5, "6 ovejas y 5 gallinas")
	_check(a.animals.map(func(x): return x.position) == b.animals.map(func(x): return x.position), "misma semilla, mismos lugares")
	_check(a.animals[0].name == "Vaca 1", "nombres en español: %s" % a.animals[0].name)
	var water := 0
	for x in a.animals:
		if a.grid.is_water(a.grid.world_to_cell(x.position)):
			water += 1
	_check(water == 0, "ninguno nace en el agua")


func _test_never_rests_in_water() -> void:
	print("Nadie duerme ni descansa en el agua")
	var eco := SETUP.build(SimRng.new(11).stream("world_layout"))
	var resting := 0
	var in_water := 0
	for t in range(1, DAY * 2):
		eco.step(t)
		if t % 10 != 0:
			continue
		for o in eco.organisms():
			if o.alive and o.action == CrowState.Action.RESTING:
				resting += 1
				if eco.grid.is_water(eco.grid.world_to_cell(o.position)):
					in_water += 1
	_check(resting > 100, "descansaron (%d muestras)" % resting)
	_check(in_water == 0, "ninguno en una celda de agua (%d)" % in_water)


func _test_crow_sleeps_in_tree() -> void:
	print("El cuervo duerme en un árbol y los animales de tierra en tierra firme")
	var eco := _small_world()
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(12, 6)))
	var spot := crow.find_rest_spot(eco, &"tree")
	_check(eco.grid.has_tree(eco.grid.world_to_cell(spot)), "elige una celda con árbol")
	crow.needs.values[&"energy"] = 40.0
	crow._start_intent(eco, &"sleep", CrowState.BEHAVIOR_REST, &"energy", 1, 1.0)
	for t in range(1, 400):
		crow._run_behavior(eco, t)
		if crow.action == CrowState.Action.RESTING:
			break
	_check(crow.action == CrowState.Action.RESTING and crow.is_perched(eco), "llega y duerme posado")
	var cow := eco.add_animal(COW, eco.grid.cell_to_world(Vector2i(8, 6)))
	_check(cow.find_rest_spot(eco, COW.sleep_spot) == cow.position, "la vaca duerme donde está si es tierra")


func _test_rest_spot_from_water() -> void:
	print("Si está en el agua, busca la orilla para dormir")
	var eco := _small_world()
	var sheep := eco.add_animal(SHEEP, eco.grid.cell_to_world(Vector2i(1, 5)))
	var spot := sheep.find_rest_spot(eco, &"land")
	var cell := eco.grid.world_to_cell(spot)
	_check(not eco.grid.is_water(cell) and eco.grid.is_passable(cell), "lugar en tierra firme %s" % cell)
	_check(cell.x == 4, "la tierra más cercana (columna %d)" % cell.x)
	# Un cuervo sin árboles cerca y muy cansado duerme en tierra, no en el agua.
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(2, 5)))
	crow.needs.values[&"energy"] = 5.0
	var c_spot := crow.find_rest_spot(eco, &"tree")
	_check(not eco.grid.is_water(eco.grid.world_to_cell(c_spot)), "agotado y sin árbol cerca: tierra firme")


func _test_grazing_uses_and_regrows_pasture() -> void:
	print("Pastar gasta el pasto de la celda, que vuelve a crecer")
	var eco := _small_world()
	var cow := eco.add_animal(COW, eco.grid.cell_to_world(Vector2i(10, 6)))
	cow.needs.values[&"hunger"] = 30.0
	cow._start_intent(eco, &"graze", AnimalState.BEHAVIOR_GRAZE, &"hunger", 1, 1.0)
	var cell := eco.grid.world_to_cell(cow.position)
	for t in range(1, 20):
		cow._run_behavior(eco, t)
	_check(cow.needs.get_value(&"hunger") > 30.0, "recupera hambre pastando (%.1f)" % cow.needs.get_value(&"hunger"))
	_check(eco.grass_at(cell) < 1.0, "la celda tiene menos pasto (%.2f)" % eco.grass_at(cell))
	eco.pasture[cell] = 0.5
	for t in range(1, DAY):
		eco._regrow_pasture(t)
	_check(eco.grass_at(cell) > 0.9, "en un día vuelve a crecer (%.2f)" % eco.grass_at(cell))
	var pecker := eco.add_animal(CHICKEN, eco.grid.cell_to_world(Vector2i(4, 2)))
	_check(pecker.pasture_here(eco) > 0.0, "la gallina picotea en el pasto")


func _test_only_usable_sources() -> void:
	print("Cada especie recuerda solo las fuentes que puede usar")
	var eco := _small_world()
	var pos := eco.grid.cell_to_world(Vector2i(10, 6))
	eco.add_source(BUSH, pos + Vector2(16, 0))
	eco.add_source(POND, eco.grid.cell_to_world(Vector2i(2, 6)))
	var cow := eco.add_animal(COW, pos)
	var hen := eco.add_animal(CHICKEN, pos)
	cow.perception_radius = 400.0
	var all_seen := Perception.scan(eco, pos, 400.0, 0)
	_check(cow.filter_usable(all_seen).all(func(o): return o.def == &"water_pond"), "la vaca no recuerda arbustos")
	_check(hen.filter_usable(all_seen).any(func(o): return o.def == &"berry_bush"), "la gallina sí come bayas")


func _test_animals_drink_at_shore() -> void:
	print("Los animales beben en la orilla de cualquier lago")
	var eco := _small_world()
	var horse := eco.add_animal(HORSE, eco.grid.cell_to_world(Vector2i(9, 6)))
	horse.needs.values[&"thirst"] = 30.0
	horse._start_intent(eco, &"drink", AnimalState.BEHAVIOR_DRINK, &"thirst", 1, 1.0)
	for t in range(1, 300):
		horse._run_behavior(eco, t)
	var cell := eco.grid.world_to_cell(horse.position)
	_check(horse.needs.get_value(&"thirst") > 90.0, "se sació (%.1f)" % horse.needs.get_value(&"thirst"))
	_check(cell.x == 4 and not eco.grid.is_water(cell), "bebió desde la orilla, sin meterse (%s)" % cell)


func _test_sheep_return_to_flock() -> void:
	print("La oveja que se aleja vuelve con el rebaño")
	var eco := _small_world(40, 12)
	for i in 3:
		eco.add_animal(SHEEP, eco.grid.cell_to_world(Vector2i(6 + i, 6)))
	var lost := eco.add_animal(SHEEP, eco.grid.cell_to_world(Vector2i(20, 6)))
	var ctx := lost.make_context(eco, 1)
	var far := ctx.get_input(&"herd_distance", &"")
	_check(far > 0.5, "nota que está lejos (%.2f)" % far)
	lost._start_intent(eco, &"follow_herd", AnimalState.BEHAVIOR_HERD, &"", 1, 1.0)
	var before := lost.position.distance_to(lost.herd_center(eco))
	for t in range(1, 200):
		if lost._run_behavior(eco, t) != CrowState.Status.RUNNING:
			break
	var after := lost.position.distance_to(lost.herd_center(eco))
	_check(after < before * 0.3 and after <= SHEEP.herd_radius, "se acercó (%.0f -> %.0f)" % [before, after])


func _test_horse_gallops_faster() -> void:
	print("El caballo galopa más rápido que al caminar")
	var eco := _small_world(40, 12)
	var a := eco.add_animal(HORSE, eco.grid.cell_to_world(Vector2i(6, 6)))
	var b := eco.add_animal(HORSE, eco.grid.cell_to_world(Vector2i(6, 8)))
	a.explore_target = eco.grid.cell_to_world(Vector2i(30, 6))
	b.explore_target = eco.grid.cell_to_world(Vector2i(30, 8))
	a._start_intent(eco, &"gallop", AnimalState.BEHAVIOR_GALLOP, &"", 1, 1.0)
	a.explore_target = eco.grid.cell_to_world(Vector2i(30, 6))
	b._start_intent(eco, &"explore", CrowState.BEHAVIOR_EXPLORE, &"", 1, 1.0)
	b.explore_target = eco.grid.cell_to_world(Vector2i(30, 8))
	var e0 := a.needs.get_value(&"energy")
	for t in range(1, 40):
		a._run_behavior(eco, t)
		b._run_behavior(eco, t)
	_check(a.position.x > b.position.x * 1.5 - 48.0, "recorre más (%.0f contra %.0f)" % [a.position.x, b.position.x])
	_check(e0 - a.needs.get_value(&"energy") > e0 - b.needs.get_value(&"energy"), "y gasta más energía")


func _test_chicken_goes_home() -> void:
	print("La gallina vuelve al gallinero")
	var eco := _small_world(40, 12)
	var hen := eco.add_animal(CHICKEN, eco.grid.cell_to_world(Vector2i(8, 6)))
	hen.position = eco.grid.cell_to_world(Vector2i(25, 6))
	_check(hen.make_context(eco, 1).get_input(&"far_from_home", &"") > 0.9, "sabe que está lejos de casa")
	hen._start_intent(eco, &"go_home", AnimalState.BEHAVIOR_HOME, &"", 1, 1.0)
	for t in range(1, 400):
		if hen._run_behavior(eco, t) != CrowState.Status.RUNNING:
			break
	_check(hen.position.distance_to(hen.home) <= CHICKEN.home_radius * 0.3 + 1.0, "llegó cerca de casa")


func _test_corpse_decomposes() -> void:
	print("El cuerpo se descompone y desaparece")
	var eco := _small_world()
	var cow := eco.add_animal(COW, eco.grid.cell_to_world(Vector2i(10, 6)))
	var crow := eco.add_crow(CROW_DEF, eco.grid.cell_to_world(Vector2i(12, 6)))
	cow.needs.values[&"thirst"] = 0.01
	crow.needs.values[&"thirst"] = 0.01
	var t := 1
	eco.step(t)
	_check(not cow.alive and not crow.alive, "mueren")
	_check(eco.events.any(func(e): return e.type == "animal_died") and eco.events.any(func(e): return e.type == "crow_died"),
			"eventos de muerte de animal y de cuervo")
	_check(eco.organism_at(cow.position, 4.0) == cow, "el cuerpo se puede seleccionar")
	while not crow.remains_gone and t < CROW_DEF.corpse_decay_ticks * 2:
		t += 1
		eco.step(t)
	_check(crow.remains_gone, "el cuervo se descompuso en %d ticks" % t)
	_check(cow.decomposition > 0.2 and cow.decomposition < 1.0, "la vaca tarda más (%.2f)" % cow.decomposition)
	_check(eco.events.any(func(e): return e.type == "remains_gone" and int(e.crow) == crow.id), "se registra el final")
	_check(eco.organism_at(crow.position, 4.0) != crow, "ya no se puede seleccionar")


func _test_heat_speeds_decomposition() -> void:
	print("El calor acelera la descomposición y la helada la frena")
	var eco := SETUP.build(SimRng.new(2).stream("world_layout"))
	var rates := []
	for tick in [SimTime.TICKS_PER_DAY * 7 * 1 + 15 * 60, SimTime.TICKS_PER_DAY * 7 * 3 + 5 * 60]:  # verano 15 h, invierno 5 h
		eco.current_tick = tick
		rates.append(eco.decomposition_rate())
	_check(rates[0] > 1.0, "en verano más rápido (%.2f)" % rates[0])
	_check(rates[1] < 0.5, "en invierno de madrugada casi nada (%.2f)" % rates[1])


func _test_save_roundtrip_and_migration() -> void:
	print("Los animales, el pasto y los cuerpos se guardan")
	var sim := SimRng.new(5)
	var eco := SETUP.build(sim.stream("world_layout"))
	for t in range(1, 1500):
		eco.step(t)
	eco.animals[0].needs.values[&"thirst"] = 0.01
	eco.step(1500)
	for t in range(1501, 1600):
		eco.step(t)
	var data := SaveGame.capture(eco, {"clock": {"tick": 1600}, "rng": sim.get_state()})
	var r := SaveGame.parse(SaveGame.to_json(data))
	_check(r.ok, "se lee")
	var loaded := SaveGame.restore_world(r.data, SETUP)
	_check(loaded.animals.size() == eco.animals.size(), "mismos animales (%d)" % loaded.animals.size())
	_check(loaded.pasture.size() == eco.pasture.size() and loaded.pasture.size() > 0, "mismo pasto comido (%d celdas)" % loaded.pasture.size())
	_check(not loaded.animals[0].alive and is_equal_approx(loaded.animals[0].decomposition, eco.animals[0].decomposition),
			"el cuerpo sigue descomponiéndose desde donde estaba")
	_check(loaded.animals[3].home == eco.animals[3].home, "recuerda su casa")
	# Una partida de la versión 2 (sin animales) se carga igual.
	var old := data.duplicate(true)
	old.version = 2
	old.world.erase("animals")
	old.world.erase("pasture")
	var r2 := SaveGame.parse(SaveGame.to_json(old))
	_check(r2.ok and r2.data.version == SaveGame.VERSION, "una partida v2 se migra")
	_check(SaveGame.restore_world(r2.data, SETUP).animals.is_empty(), "y queda sin animales")


func _test_history_texts() -> void:
	print("La historia de los animales se cuenta en español")
	var eco := _small_world()
	var cow := eco.add_animal(COW, eco.grid.cell_to_world(Vector2i(10, 6)))
	_check(HistoryText.describe({"type": "animal_born", "name": "Vaca 1"}, eco) == "Nació Vaca 1.", "nacimiento")
	_check(HistoryText.describe({"type": "remains_gone", "crow": cow.id}, eco) == "Su cuerpo terminó de descomponerse.", "fin del cuerpo")
	_check(HistoryText.describe({"type": "fed", "crow": cow.id, "need": "hunger", "source": -2, "gain": 12.0, "value": 80.0, "pasture": true}, eco)
			== "Pastó (+12, quedó en 80).", "pastar")
	_check(HistoryText.intent_name("follow_herd") == "volver con su manada", "intención de manada")
	_check(HistoryText.summary(cow).begins_with("Vaca · Vivo"), "resumen con la especie")


func _test_lightning() -> void:
	print("Un rayo del cielo mata a los que están justo ahí")
	var eco := _small_world()
	var cow := eco.add_animal(COW, eco.grid.cell_to_world(Vector2i(10, 6)))
	var crow := eco.add_crow(CROW_DEF, cow.position + Vector2(6, 0))
	var far := eco.add_animal(SHEEP, eco.grid.cell_to_world(Vector2i(16, 6)))
	var killed := eco.strike_lightning(cow.position)
	_check(killed.size() == 2 and not cow.alive and not crow.alive, "mató a la vaca y al cuervo de al lado")
	_check(far.alive, "la oveja lejana sigue viva")
	_check(cow.death_cause == &"lightning", "causa: rayo")
	_check(eco.events.any(func(e): return e.type == "lightning_strike"), "se registra el rayo")
	_check(eco.grass_at(eco.grid.world_to_cell(cow.position)) == 0.0, "quema el pasto de la celda")
	var died: Dictionary = eco.events.filter(func(e): return e.type == "animal_died")[0]
	_check(HistoryText.describe(died, eco).begins_with("Murió de un rayo"), "la historia dice: %s" % HistoryText.describe(died, eco))
	_check(eco.strike_lightning(cow.position).is_empty(), "un muerto no muere dos veces")


func _test_sheet() -> void:
	print("La ficha muestra estadísticas y lo que sabe")
	var eco := SETUP.build(SimRng.new(9).stream("world_layout"))
	for t in range(1, 400):
		eco.step(t)
	var cow: AnimalState = eco.animals[0]
	var text := OrganismSheet.text(cow, eco)
	_check(text.contains("Hambre") and text.contains("Sed") and text.contains("Energía"), "necesidades")
	_check(text.contains("Lo que sabe") and text.contains("del mapa"), "lo que sabe")
	_check(text.contains("manada"), "su manada")
	_check(text.contains("Lo que piensa"), "lo que piensa hacer")
	var hen: AnimalState = eco.animals.filter(func(a): return a.def.species_id == &"chicken")[0]
	_check(OrganismSheet.text(hen, eco).contains("gallinero"), "la gallina sabe dónde está su gallinero")
	var crow: CrowState = eco.crows[0]
	_check(OrganismSheet.text(crow, eco).contains("en un árbol"), "el cuervo duerme en un árbol")
	_check(OrganismSheet.title(cow) == cow.name, "título: %s" % OrganismSheet.title(cow))
