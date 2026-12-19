class_name WeatherLayer
extends Node2D
## Partículas de clima en pantalla (lluvia, nieve, hojas en otoño). Solo
## visual: no usa el RNG de la simulación. Usa
## assets/sprites/fx/weather_particles.png (8x8: gota, copo, hoja x2) si existe.

const PARTICLES := "res://assets/sprites/fx/weather_particles.png"
const COUNTS := {&"rain": 120, &"storm": 220, &"snow": 90}
const LEAVES := 18

var weather: StringName = &""
var season: int = 0
var _tex: Texture2D
var _drops: Array[Vector3] = []  # x, y, fase
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 12345
	if ResourceLoader.exists(PARTICLES):
		_tex = load(PARTICLES)
	for i in 240:
		_drops.append(Vector3(_rng.randf() * 800.0, _rng.randf() * 800.0, _rng.randf() * TAU))


func _process(delta: float) -> void:
	var size := get_viewport_rect().size
	var fall := 0.0
	var wind := 0.0
	match weather:
		&"rain":
			fall = 220.0; wind = 40.0
		&"storm":
			fall = 320.0; wind = 110.0
		&"snow":
			fall = 28.0; wind = 8.0
	var leaves := season == SimTime.Season.AUTUMN and fall == 0.0
	if leaves:
		fall = 18.0; wind = 22.0
	for i in _drops.size():
		var d := _drops[i]
		var sway := sin(d.z + Time.get_ticks_msec() * 0.002) * (12.0 if weather == &"snow" or leaves else 0.0)
		d.x += (wind + sway) * delta
		d.y += fall * delta
		if d.y > size.y:
			d.y -= size.y + 8.0
			d.x = _rng.randf() * size.x
		d.x = fposmod(d.x, size.x)
		_drops[i] = d
	queue_redraw()


func _draw() -> void:
	var leaves := season == SimTime.Season.AUTUMN and not COUNTS.has(weather)
	var count: int = COUNTS.get(weather, LEAVES if leaves else 0)
	for i in count:
		var d := _drops[i]
		var p := Vector2(d.x, d.y).round()
		match weather:
			&"rain", &"storm":
				if _tex != null:
					draw_texture_rect_region(_tex, Rect2(p, Vector2(8, 8)), Rect2(0, 0, 8, 8), Color(1, 1, 1, 0.7))
				else:
					draw_line(p, p + Vector2(-2, 6), Color(0.7, 0.8, 1.0, 0.55), 1.0)
			&"snow":
				if _tex != null:
					draw_texture_rect_region(_tex, Rect2(p, Vector2(8, 8)), Rect2(8, 0, 8, 8))
				else:
					draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 1, 0.9))
			_:
				if _tex != null:
					@warning_ignore("integer_division")
					var frame := 2 + (int(d.z * 10.0 + Time.get_ticks_msec() / 300) % 2)
					draw_texture_rect_region(_tex, Rect2(p, Vector2(8, 8)), Rect2(frame * 8, 0, 8, 8))
				else:
					draw_rect(Rect2(p, Vector2(2, 1)), Color(0.8, 0.45, 0.15, 0.9))
	if weather == &"storm" and lightning_window() != -1:
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(1, 1, 1, 0.25))  # relámpago


## Número de la ventana de 100 ms en que cae un rayo, o -1 si ahora no hay
## rayo. Lo usa también el sonido para que el trueno siga al relámpago.
static func lightning_window() -> int:
	@warning_ignore("integer_division")
	var w := int(Time.get_ticks_msec() / 100)
	return w if w % 97 == 0 else -1
