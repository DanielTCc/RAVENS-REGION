extends SceneTree
## Pruebas sin interfaz del decisor por utilidad y del comportamiento del cuervo.
## Ejecutar: godot --headless --path . -s res://tests/test_utility_ai.gd

const CROW_DEF := preload("res://data/organisms/crow.tres")
const POND_DEF := preload("res://data/resources/water_pond.tres")
const SETUP := preload("res://data/worlds/prototype.tres")
const NOON := SimTime.TICKS_PER_HOUR * 12
const MIDNIGHT := SimTime.TICKS_PER_DAY

var _failures := 0


class FakeContext:
	var values := {}
	func get_input(input: StringName, _param: StringName) -> float:
		return values.get(input, 0.0)


func _initialize() -> void:
	_test_curves()
	_test_scoring_and_compensation()
	_test_momentum()
	_test_choice_is_deterministic()
	_test_crow_sleeps_at_night()
	_test_thirsty_crow_goes_to_known_water()
	_test_comfortable_crow_explores_by_day()
	_test_behavior_comes_from_data()
	_test_survives_a_week_in_prototype()
	_test_crow_roundtrip()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


func _curve(type: ResponseCurve.Type, m := 1.0, k := 1.0, c := 0.0, b := 0.0, invert := false) -> ResponseCurve:
	var r := ResponseCurve.new()
	r.type = type; r.m = m; r.k = k; r.c = c; r.b = b; r.invert = invert
	return r


func _action(id: StringName, weight: float, inputs: Array) -> ActionDef:
	var a := ActionDef.new()
	a.id = id
	a.weight = weight
	for input in inputs:
		var cd := ConsiderationDef.new()
		cd.input = input
		cd.curve = _curve(ResponseCurve.Type.LINEAR)
		a.considerations.append(cd)
	return a


func _test_curves() -> void:
	print("Curvas de respuesta")
	_check(is_equal_approx(_curve(ResponseCurve.Type.LINEAR).evaluate(0.3), 0.3), "lineal identidad")
	_check(is_equal_approx(_curve(ResponseCurve.Type.POWER, 1.0, 2.0).evaluate(0.5), 0.25), "potencia x^2")
	_check(is_equal_approx(_curve(ResponseCurve.Type.LOGISTIC, 10.0, 1.0, 0.5).evaluate(0.5), 0.5), "logística centrada")
	_check(_curve(ResponseCurve.Type.STEP, 1.0, 1.0, 0.5).evaluate(0.6) == 1.0, "escalón arriba")
	_check(_curve(ResponseCurve.Type.STEP, 1.0, 1.0, 0.5).evaluate(0.4) == 0.0, "escalón abajo")
	_check(_curve(ResponseCurve.Type.LINEAR, 2.0).evaluate(0.9) == 1.0, "recorta a 1")
	_check(is_equal_approx(_curve(ResponseCurve.Type.LINEAR, 1.0, 1.0, 0.0, 0.0, true).evaluate(0.3), 0.7), "invertida")


func _test_scoring_and_compensation() -> void:
	print("Puntaje de acciones")
	var ctx := FakeContext.new()
	ctx.values = {&"a": 0.8, &"b": 0.8, &"zero": 0.0}
	var one := UtilityBrain.score_action(_action(&"one", 1.0, [&"a"]), ctx)
	var two := UtilityBrain.score_action(_action(&"two", 1.0, [&"a", &"b"]), ctx)
	_check(is_equal_approx(one, 0.8), "una consideración = su valor")
	_check(two > 0.64 and two < 0.8, "la compensación evita castigar por cantidad (%.3f)" % two)
	_check(UtilityBrain.score_action(_action(&"z", 1.0, [&"a", &"zero"]), ctx) == 0.0, "un factor 0 anula la acción")
	_check(is_equal_approx(UtilityBrain.score_action(_action(&"w", 0.5, [&"a"]), ctx), 0.4), "el peso multiplica")


func _test_momentum() -> void:
	print("Inercia de la acción en curso")
	var brain := BrainDef.new()
	brain.noise = 0.0
	brain.momentum = 1.3
	brain.actions = [_action(&"x", 1.0, [&"a"]), _action(&"y", 1.0, [&"b"])]
	var ctx := FakeContext.new()
	ctx.values = {&"a": 0.5, &"b": 0.6}
	var rng := RandomNumberGenerator.new()
	_check(UtilityBrain.choose(brain, ctx, &"", rng).action.id == &"y", "sin inercia gana la mayor")
	_check(UtilityBrain.choose(brain, ctx, &"x", rng).action.id == &"x", "la acción en curso resiste diferencias chicas")
	ctx.values[&"b"] = 0.9
	_check(UtilityBrain.choose(brain, ctx, &"x", rng).action.id == &"y", "pero cede ante una clara mejora")


func _test_choice_is_deterministic() -> void:
	print("Decisión determinista con semilla")
	var picks := []
	for run in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var ctx := FakeContext.new()
		var seq := []
		for i in 50:
			ctx.values = {&"a": 0.5, &"b": 0.505}
			var brain := BrainDef.new()
			brain.noise = 0.05
			brain.actions = [_action(&"x", 1.0, [&"a"]), _action(&"y", 1.0, [&"b"])]
			seq.append(UtilityBrain.choose(brain, ctx, &"", rng).action.id)
		picks.append(seq)
	_check(picks[0] == picks[1], "misma semilla, mismas elecciones")


func _test_crow_sleeps_at_night() -> void:
	print("De noche, sin apuros, duerme")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	eco.step(MIDNIGHT + 60)
	_check(crow.intent == &"sleep" and crow.action == CrowState.Action.RESTING, "duerme (intención: %s)" % crow.intent)


func _test_thirsty_crow_goes_to_known_water() -> void:
	print("Con sed va al agua que recuerda")
	var eco := EcosystemState.new()
	var crow := eco.add_crow(CROW_DEF, Vector2.ZERO)
	var pond := eco.add_source(POND_DEF, Vector2(80, 0))
	eco.step(NOON)
	crow.needs.change(&"thirst", -60.0)
	var drank := false
	for t in range(NOON + 1, NOON + 200):
		eco.step(t)
		if crow.intent == &"seek_thirst" and crow.action == CrowState.Action.CONSUMING:
			drank = true
	_check(drank, "bebe de la charca %d" % pond.id)
	_check(crow.needs.get_value(&"thirst") > 80.0, "sacia la sed (%.0f)" % crow.needs.get_value(&"thirst"))


func _test_comfortable_crow_explores_by_day() -> void:
	print("De día y sin carencias, explora")
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	var crow: CrowState = eco.crows[0]
	for id in crow.needs.defs:
		crow.needs.change(id, 100.0)
	eco.step(NOON)
	_check(crow.intent == &"explore", "elige explorar (intención: %s)" % crow.intent)


func _test_behavior_comes_from_data() -> void:
	print("El comportamiento sale de los datos")
	var lazy_def: CrowDef = CROW_DEF.duplicate()
	var lazy_brain: BrainDef = CROW_DEF.brain.duplicate()
	lazy_brain.actions = lazy_brain.actions.filter(func(a): return a.id != &"explore")
	lazy_def.brain = lazy_brain
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	var crow := eco.add_crow(lazy_def, eco.crows[0].position)
	for id in crow.needs.defs:
		crow.needs.change(id, 100.0)
	eco.step(NOON)
	_check(crow.intent != &"explore", "sin la acción explore en los datos, no explora (%s)" % crow.intent)
	_check(CROW_DEF.brain.actions.size() == 6, "los datos originales no se tocaron")


func _test_survives_a_week_in_prototype() -> void:
	print("Sobrevive una semana en el mundo prototipo (semilla 42)")
	var eco := SETUP.build(SimRng.new(42).stream("world_layout"))
	var crow: CrowState = eco.crows[0]
	var intents := {}
	for t in range(1, SimTime.TICKS_PER_DAY * 7):
		eco.step(t)
		intents[crow.intent] = true
	_check(crow.alive, "vivo tras 7 días (causa: %s)" % crow.death_cause)
	for id in [&"seek_hunger", &"seek_thirst", &"sleep", &"explore"]:
		_check(intents.has(id), "usó %s" % id)


func _test_crow_roundtrip() -> void:
	print("Persistencia del cuervo con memoria y RNG")
	var eco := SETUP.build(SimRng.new(3).stream("world_layout"))
	for t in range(1, 1500):
		eco.step(t)
	var crow: CrowState = eco.crows[0]
	var copy := CrowState.new(crow.id, CROW_DEF, Vector2.ZERO)
	copy.load_dict(JSON.parse_string(JSON.stringify(crow.to_dict())))
	var a := crow.to_dict()
	var b := copy.to_dict()
	a.erase("action"); b.erase("action")
	_check(JSON.stringify(a) == JSON.stringify(b), "to_dict/load_dict conserva el estado")
