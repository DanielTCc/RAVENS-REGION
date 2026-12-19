extends SceneTree
## Pruebas sin interfaz de estaciones y clima.
## Ejecutar: godot --headless --path . -s res://tests/test_climate.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const CLIMATE := preload("res://data/climate/climate.tres")
const BUSH_DEF := preload("res://data/resources/berry_bush.tres")
const CROW_DEF := preload("res://data/organisms/crow.tres")
const DAY := SimTime.TICKS_PER_DAY
const SEASON := SimTime.TICKS_PER_DAY * SimTime.DAYS_PER_SEASON

var _failures := 0


func _initialize() -> void:
	_test_weather_is_deterministic()
	_test_seasons_change_resources()
	_test_seasons_change_needs()
	_test_weather_changes_perception()
	_test_temperature()
	_test_events_and_roundtrip()
	_test_old_save_migrates()
	_test_year_rollover()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _weather_sequence(seed_value: int) -> Array:
	var c := ClimateState.new(CLIMATE, seed_value)
	var out := []
	for t in range(1, DAY * 28, 60):
		c.step(t)
		out.append(c.weather)
	return out


func _test_weather_is_deterministic() -> void:
	print("El clima depende solo de la semilla")
	_check(_weather_sequence(5) == _weather_sequence(5), "misma semilla, mismo clima")
	_check(_weather_sequence(5) != _weather_sequence(6), "otra semilla, otro clima")
	var winter := []
	var summer := []
	var c := ClimateState.new(CLIMATE, 9)
	for t in range(1, DAY * 28 * 4, 60):
		c.step(t)
		if SimTime.season(t) == SimTime.Season.WINTER:
			winter.append(c.weather)
		elif SimTime.season(t) == SimTime.Season.SUMMER:
			summer.append(c.weather)
	_check(winter.has(&"snow") and not summer.has(&"snow"), "nieva en invierno y nunca en verano")


func _test_seasons_change_resources() -> void:
	print("Las estaciones cambian la comida y el agua")
	var c := ClimateState.new(CLIMATE, 1)
	c.weather = &"clear"
	var autumn := 2 * SEASON + 10
	var winter := 3 * SEASON + 10
	var summer := SEASON + 10
	_check(c.regen_mult(&"hunger", autumn) > c.regen_mult(&"hunger", winter), "en otoño crece más comida que en invierno")
	_check(c.regen_mult(&"thirst", summer) < c.regen_mult(&"thirst", 10), "en verano el agua se repone menos que en primavera")
	c.weather = &"rain"
	_check(c.regen_mult(&"thirst", summer) > 1.0, "la lluvia llena las charcas")
	var a := ResourceSource.new(1, BUSH_DEF)
	var b := ResourceSource.new(2, BUSH_DEF)
	a.amount = 0.0
	b.amount = 0.0
	for i in 100:
		a.tick(1.4)
		b.tick(0.3)
	_check(a.amount > b.amount, "una fuente regenera según el multiplicador")


func _test_seasons_change_needs() -> void:
	print("Las estaciones cambian las necesidades")
	var c := ClimateState.new(CLIMATE, 1)
	c.weather = &"clear"
	_check(c.decay_mult(&"thirst", SEASON + 10) > 1.0, "en verano da más sed")
	_check(c.decay_mult(&"energy", 3 * SEASON + 10) > 1.0, "en invierno gasta más energía")
	var eco := EcosystemState.new()
	eco.set_climate(CLIMATE)
	eco.climate.weather = &"clear"
	eco.climate.weather_until = 1 << 40
	eco.current_tick = SEASON + 10
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var before := crow.needs.get_value(&"thirst")
	crow.needs.decay(eco.decay_multipliers(crow.needs.defs.keys()))
	var lost := before - crow.needs.get_value(&"thirst")
	_check(lost > CROW_DEF.get_need(&"thirst").decay_per_tick, "el cuervo pierde más agua en verano (%.3f)" % lost)


func _test_weather_changes_perception() -> void:
	print("El clima cambia la visión")
	var eco := EcosystemState.new()
	eco.set_climate(CLIMATE)
	var noon := SimTime.TICKS_PER_HOUR * 12
	eco.climate.weather = &"clear"
	var clear := Perception.effective_radius(CROW_DEF.perception, eco, Vector2.ZERO, noon)
	eco.climate.weather = &"storm"
	var storm := Perception.effective_radius(CROW_DEF.perception, eco, Vector2.ZERO, noon)
	_check(storm < clear, "en tormenta ve menos (%.0f < %.0f)" % [storm, clear])


func _test_temperature() -> void:
	print("Temperatura")
	var c := ClimateState.new(CLIMATE, 1)
	c.weather = &"clear"
	var summer_noon := SEASON + SimTime.TICKS_PER_HOUR * 15
	var winter_night := 3 * SEASON + SimTime.TICKS_PER_HOUR * 5
	_check(c.temperature(summer_noon) > 25.0, "verano al mediodía: %.0f °C" % c.temperature(summer_noon))
	_check(c.temperature(winter_night) < 0.0, "invierno de madrugada: %.0f °C" % c.temperature(winter_night))


func _test_events_and_roundtrip() -> void:
	print("Eventos y guardado del clima")
	var eco := SETUP.build(SimRng.new(4).stream("world_layout"))
	for t in range(1, SEASON + 100):
		eco.step(t)
	var types := {}
	for e in eco.events:
		types[e.type] = true
	_check(types.has("weather_changed"), "registra cambios de clima")
	_check(types.has("season_changed"), "registra el cambio de estación")
	var copy := EcosystemState.from_dict(JSON.parse_string(JSON.stringify(eco.to_dict(), "", true, true)), SETUP)
	_check(copy.climate.to_dict() == eco.climate.to_dict(), "el clima se guarda y se carga igual")
	for t in range(SEASON + 100, SEASON + 2000):
		eco.step(t)
		copy.step(t)
	_check(copy.climate.weather == eco.climate.weather, "y sigue igual después")


func _test_old_save_migrates() -> void:
	print("Una partida de la versión 1 se puede cargar")
	var eco := SETUP.build(SimRng.new(4).stream("world_layout"))
	var data := SaveGame.capture(eco, {"clock": {"tick": 0}, "rng": {"world_seed": 4, "streams": {}}})
	data.version = 1
	data.world.erase("climate")
	var parsed := SaveGame.parse(SaveGame.to_json(data))
	_check(parsed.ok and parsed.data.version == SaveGame.VERSION, "se migra a la versión %d" % SaveGame.VERSION)
	var restored := SaveGame.restore_world(parsed.data)
	_check(restored.climate != null, "con clima")
	restored.step(1)
	_check(restored.climate.weather != &"", "que funciona")


func _test_year_rollover() -> void:
	print("El año vuelve a empezar en primavera")
	var year := DAY * SimTime.DAYS_PER_YEAR
	_check(SimTime.season(year - 1) == SimTime.Season.WINTER, "el último minuto del año es invierno")
	_check(SimTime.season(year) == SimTime.Season.SPRING and SimTime.year(year) == 1, "el día 28 es primavera del año 2")
	_check(CLIMATE.season_def(year) == CLIMATE.season_def(0), "el clima usa la misma estación")
	var c := ClimateState.new(CLIMATE, 9)
	var changes := 0
	for t in range(0, year + SEASON + 1, SimTime.TICKS_PER_HOUR):
		for e in c.step(t):
			if e.type == "season_changed":
				changes += 1
	_check(changes == SimTime.SEASONS_PER_YEAR + 1, "avisa cada cambio de estación, también al pasar de año (%d)" % changes)
