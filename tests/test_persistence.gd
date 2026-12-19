extends SceneTree
## Pruebas sin interfaz del guardado y la carga del mundo.
## Ejecutar: godot --headless --path . -s res://tests/test_persistence.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const TEST_FILE := "user://pruebas/partida_prueba.json"

var _failures := 0


func _initialize() -> void:
	_test_roundtrip_continues_identically()
	_test_simulation_state_keeps_big_numbers()
	_test_header_validation()
	_test_file_roundtrip()
	_test_history_survives()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _run(eco: EcosystemState, from_tick: int, to_tick: int) -> void:
	for t in range(from_tick, to_tick + 1):
		eco.step(t)


## Forma comparable: lo que se escribiría en disco.
func _canon(eco: EcosystemState) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(eco.to_dict(), "", true, true)), "", true, true)


func _sim_state(sim: SimRng, tick: int) -> Dictionary:
	return {"clock": {"tick": tick, "ticks_per_second": 10.0, "time_scale": 1.0}, "rng": sim.get_state()}


func _test_roundtrip_continues_identically() -> void:
	print("Un mundo cargado sigue exactamente igual que el original")
	var sim := SimRng.new(42)
	var eco := SETUP.build(sim.stream("world_layout"))
	_run(eco, 1, 3000)
	var text := SaveGame.to_json(SaveGame.capture(eco, _sim_state(sim, 3000)))
	var r := SaveGame.parse(text)
	_check(r.ok, "la partida se lee (%s)" % r.error)
	var loaded := SaveGame.restore_world(r.data, SETUP)
	_check(_canon(loaded) == _canon(eco), "el estado cargado es igual al guardado")
	_check(loaded.crows.size() == eco.crows.size() and loaded.sources.size() == eco.sources.size(),
			"mismos cuervos (%d) y fuentes (%d)" % [loaded.crows.size(), loaded.sources.size()])
	_check(loaded.grid != null and loaded.grid.cells == eco.grid.cells, "mismo terreno")
	_run(eco, 3001, 6000)
	_run(loaded, 3001, 6000)
	_check(_canon(loaded) == _canon(eco), "3000 ticks después siguen idénticos")
	_check(typeof(loaded.events[0].tick) == TYPE_INT, "los ticks de los eventos vuelven como enteros")


func _test_simulation_state_keeps_big_numbers() -> void:
	print("El reloj y los flujos aleatorios se recuperan sin perder precisión")
	var sim := SimRng.new(987654321)
	for i in 7:
		sim.stream("crow_ai").randi()
		sim.stream("weather").randf()
	var eco := SETUP.build(SimRng.new(1).stream("world_layout"))
	var r := SaveGame.parse(SaveGame.to_json(SaveGame.capture(eco, _sim_state(sim, 1234))))
	var state := SaveGame.simulation_state(r.data)
	var restored := SimRng.new()
	restored.set_state(state.rng)
	_check(restored.world_seed == 987654321, "semilla del mundo")
	_check(restored.stream("crow_ai").randi() == sim.stream("crow_ai").randi(), "el flujo crow_ai sigue igual")
	_check(restored.stream("weather").randi() == sim.stream("weather").randi(), "el flujo weather sigue igual")
	_check(int(state.clock.tick) == 1234, "tick del reloj")


func _test_header_validation() -> void:
	print("La cabecera versionada se valida")
	var eco := SETUP.build(SimRng.new(2).stream("world_layout"))
	var data := SaveGame.capture(eco, _sim_state(SimRng.new(2), 0))
	_check(int(data.version) == SaveGame.VERSION and data.format == SaveGame.FORMAT, "lleva formato y versión")
	var newer := data.duplicate(true)
	newer.version = SaveGame.VERSION + 1
	_check(not SaveGame.parse(SaveGame.to_json(newer)).ok, "rechaza una versión más nueva")
	var foreign := data.duplicate(true)
	foreign.format = "otro_juego"
	_check(not SaveGame.parse(SaveGame.to_json(foreign)).ok, "rechaza otro formato")
	var broken := SaveGame.parse("{\"format\": \"ravens_region_save\", ")
	_check(not broken.ok and broken.error != "", "informa un archivo dañado (%s)" % broken.error)
	var missing := data.duplicate(true)
	missing.erase("world")
	_check(not SaveGame.parse(SaveGame.to_json(missing)).ok, "rechaza si falta el mundo")
	var old_missing := missing.duplicate(true)
	old_missing.version = 1
	_check(not SaveGame.parse(SaveGame.to_json(old_missing)).ok, "rechaza una versión 1 sin mundo (sin error al migrar)")
	var wrong := data.duplicate(true)
	wrong.world = []
	_check(not SaveGame.parse(SaveGame.to_json(wrong)).ok, "rechaza un mundo que no es un diccionario")
	wrong = data.duplicate(true)
	wrong.simulation = "x"
	_check(not SaveGame.parse(SaveGame.to_json(wrong)).ok, "rechaza una simulación que no es un diccionario")
	_check(not SaveGame.parse("[1, 2]").ok, "rechaza un JSON que no es una partida")
	_check(SaveGame.parse(SaveGame.to_json(data)).ok, "acepta la versión actual")


func _test_file_roundtrip() -> void:
	print("Se escribe y se lee del disco")
	var sim := SimRng.new(5)
	var eco := SETUP.build(sim.stream("world_layout"))
	_run(eco, 1, 500)
	var err := SaveGame.write_file(TEST_FILE, SaveGame.capture(eco, _sim_state(sim, 500)))
	_check(err == OK, "escribe el archivo (%s)" % error_string(err))
	_check(not FileAccess.file_exists(TEST_FILE + ".tmp"), "no deja el temporal")
	var r := SaveGame.read_file(TEST_FILE)
	_check(r.ok, "lo vuelve a leer")
	_check(r.ok and _canon(SaveGame.restore_world(r.data, SETUP)) == _canon(eco), "con el mismo contenido")
	_check(not SaveGame.read_file("user://pruebas/no_existe.json").ok, "un archivo que no existe da error")
	DirAccess.remove_absolute(TEST_FILE)


func _test_history_survives() -> void:
	print("La historia de los cuervos se conserva")
	var sim := SimRng.new(3)
	var eco := SETUP.build(sim.stream("world_layout"))
	_run(eco, 1, SimTime.TICKS_PER_DAY)
	var crow := eco.crows[0]
	var r := SaveGame.parse(SaveGame.to_json(SaveGame.capture(eco, _sim_state(sim, SimTime.TICKS_PER_DAY))))
	var loaded := SaveGame.restore_world(r.data, SETUP)
	var before := HistoryText.events_for(eco, crow.id, true)
	var after := HistoryText.events_for(loaded, crow.id, true)
	_check(after.size() == before.size() and after.size() > 0, "mismos hechos importantes (%d)" % after.size())
	_check(HistoryText.describe(after[0], loaded) == HistoryText.describe(before[0], eco), "con el mismo texto")
	_check(HistoryText.summary(loaded.crows[0]) == HistoryText.summary(crow), "y el mismo resumen")
