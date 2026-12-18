extends SceneTree
## Pruebas sin interfaz de la historia de los cuervos.
## Ejecutar: godot --headless --path . -s res://tests/test_history.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const SETUP := preload("res://data/worlds/prototype.tres")

var _failures := 0


func _initialize() -> void:
	_test_life_is_recorded()
	_test_death_is_recorded()
	_test_stats_roundtrip()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _test_life_is_recorded() -> void:
	print("La vida queda registrada")
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	var crow: CrowState = eco.crows[0]
	for t in range(1, SimTime.TICKS_PER_DAY * 2):
		eco.step(t)
	var all := HistoryText.events_for(eco, crow.id, false)
	var important := HistoryText.events_for(eco, crow.id, true)
	var types := {}
	for e in all:
		types[e.type] = true
	_check(types.has("crow_born") and types.has("fed") and types.has("decision"), "nacimiento, comidas y decisiones (%s)" % [types.keys()])
	_check(important.size() < all.size(), "el filtro deja solo lo importante")
	_check(not important.any(func(e): return e.type == "decision"), "sin decisiones en el filtro")
	_check(crow.stats.meals > 0 and crow.stats.drinks > 0, "cuenta comidas (%d) y bebidas (%d)" % [crow.stats.meals, crow.stats.drinks])
	_check(crow.stats.distance > 0.0, "cuenta la distancia recorrida")
	var empty_text := all.filter(func(e): return HistoryText.describe(e, eco) == "")
	_check(empty_text.is_empty(), "cada evento del cuervo tiene una frase en español")
	var fed: Dictionary = all.filter(func(e): return e.type == "fed")[0]
	var text := HistoryText.describe(fed, eco)
	_check(text.begins_with("Comió") or text.begins_with("Bebió"), "frase de comida: %s" % text)


func _test_death_is_recorded() -> void:
	print("La muerte queda registrada")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var t := 0
	while crow.alive and t < 100000:
		t += 1
		eco.step(t)
	var last: Dictionary = HistoryText.events_for(eco, crow.id, true).back()
	_check(last.type == "crow_died", "el último evento es la muerte")
	_check(HistoryText.describe(last, eco).begins_with("Murió de sed"), HistoryText.describe(last, eco))
	_check(HistoryText.summary(crow).begins_with("Murió de sed"), "el resumen lo dice")


func _test_stats_roundtrip() -> void:
	print("Las estadísticas se guardan")
	var eco := SETUP.build(SimRng.new(3).stream("world_layout"))
	for t in range(1, 2000):
		eco.step(t)
	var crow: CrowState = eco.crows[0]
	var copy := CrowState.new(crow.id, CROW_DEF, Vector2.ZERO)
	copy.load_dict(JSON.parse_string(JSON.stringify(crow.to_dict())))
	var same := true
	for k in crow.stats:
		if k == "distance":
			same = same and absf(copy.stats[k] - crow.stats[k]) < 0.01
		else:
			same = same and copy.stats[k] == crow.stats[k]
	_check(same, "to_dict/load_dict conserva las estadísticas")
