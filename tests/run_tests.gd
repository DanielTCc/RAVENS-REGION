extends SceneTree
## Tests headless del núcleo de simulación.
## Uso: godot --headless --path . -s res://tests/run_tests.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_clock_is_frame_rate_independent()
	_test_clock_caps_ticks_per_frame()
	_test_clock_pause_and_scale()
	_test_rng_reproducible()
	_test_rng_streams_independent()
	_test_rng_state_roundtrip()
	_test_sim_time()
	print("%d/%d comprobaciones OK" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("FALLO: " + msg)


func _run_clock(fps: float, seconds: float) -> int:
	var c := SimClock.new()
	var frames := int(round(seconds * fps))
	for i in frames:
		for t in c.consume(1.0 / fps):
			c.advance_tick()
	return c.tick


func _test_clock_is_frame_rate_independent() -> void:
	var a := _run_clock(30.0, 10.0)
	var b := _run_clock(144.0, 10.0)
	_check(abs(a - 100) <= 1, "30 FPS en 10 s debería dar ~100 ticks, dio %d" % a)
	_check(abs(b - 100) <= 1, "144 FPS en 10 s debería dar ~100 ticks, dio %d" % b)


func _test_clock_caps_ticks_per_frame() -> void:
	var c := SimClock.new()
	c.max_ticks_per_frame = 5
	_check(c.consume(10.0) == 5, "un frame largo debe limitarse a max_ticks_per_frame")
	_check(c.consume(0.0) == 0, "el sobrante se descarta tras el límite")


func _test_clock_pause_and_scale() -> void:
	var c := SimClock.new()
	c.paused = true
	_check(c.consume(1.0) == 0, "pausado no produce ticks")
	c.paused = false
	c.time_scale = 4.0
	_check(c.consume(1.0) == 40, "x4 durante 1 s debería dar 40 ticks")


func _sequence(rng: RandomNumberGenerator, n: int) -> Array:
	var out := []
	for i in n:
		out.append(rng.randi())
	return out


func _test_rng_reproducible() -> void:
	var a := SimRng.new(42)
	var b := SimRng.new(42)
	var c := SimRng.new(43)
	_check(_sequence(a.stream("x"), 10) == _sequence(b.stream("x"), 10), "misma semilla, misma secuencia")
	_check(_sequence(SimRng.new(42).stream("x"), 10) != _sequence(c.stream("x"), 10), "otra semilla, otra secuencia")


func _test_rng_streams_independent() -> void:
	var a := SimRng.new(7)
	var ref := _sequence(a.stream("weather"), 5)
	var b := SimRng.new(7)
	_sequence(b.stream("crow"), 50)  # consumir otro flujo no debe afectar a weather
	_check(_sequence(b.stream("weather"), 5) == ref, "los flujos son independientes")
	_check(SimRng.derive_seed(7, "a") != SimRng.derive_seed(7, "b"), "nombres distintos, semillas distintas")


func _test_rng_state_roundtrip() -> void:
	var a := SimRng.new(99)
	_sequence(a.stream("crow"), 3)
	var saved := a.get_state()
	var expected := _sequence(a.stream("crow"), 5)
	var b := SimRng.new()
	b.set_state(saved)
	_check(_sequence(b.stream("crow"), 5) == expected, "el estado guardado reanuda la misma secuencia")


func _test_sim_time() -> void:
	_check(SimTime.hour(0) == 0 and SimTime.day(0) == 0, "tick 0 es medianoche del día 0")
	_check(SimTime.hour(SimTime.TICKS_PER_HOUR * 13 + 5) == 13, "hora 13")
	_check(SimTime.minute(SimTime.TICKS_PER_HOUR * 13 + 5) == 5, "minuto 5")
	_check(SimTime.season(0) == SimTime.Season.SPRING, "empieza en primavera")
	_check(SimTime.season(SimTime.TICKS_PER_DAY * SimTime.DAYS_PER_SEASON) == SimTime.Season.SUMMER, "luego verano")
	_check(SimTime.year(SimTime.TICKS_PER_DAY * SimTime.DAYS_PER_YEAR) == 1, "año 1 tras un año")
	_check(SimTime.is_night(SimTime.TICKS_PER_HOUR * 2), "las 2:00 es de noche")
	_check(not SimTime.is_night(SimTime.TICKS_PER_HOUR * 12), "las 12:00 es de día")
