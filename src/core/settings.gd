extends Node
## Autoload "Settings": opciones del jugador, guardadas en user://opciones.cfg.

signal changed

const PATH := "user://opciones.cfg"

var fullscreen := false
## Radio de visión, camino y recuerdos del cuervo seleccionado.
var show_debug := true
## Índice en main.gd SPEEDS (1 = x1).
var start_speed := 1
var camera_follow := true
var show_hints := true
## Volúmenes de 0 a 1 (los aplica el autoload Audio a cada bus).
var volume_master := 0.8
var volume_music := 0.6
var volume_ambience := 0.7
var volume_sfx := 0.8
var volume_ui := 0.7


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	fullscreen = cfg.get_value("pantalla", "pantalla_completa", fullscreen)
	show_debug = cfg.get_value("juego", "ayudas_visuales", show_debug)
	start_speed = cfg.get_value("juego", "velocidad_inicial", start_speed)
	camera_follow = cfg.get_value("juego", "camara_sigue", camera_follow)
	show_hints = cfg.get_value("juego", "sugerencias", show_hints)
	volume_master = cfg.get_value("sonido", "general", volume_master)
	volume_music = cfg.get_value("sonido", "musica", volume_music)
	volume_ambience = cfg.get_value("sonido", "ambiente", volume_ambience)
	volume_sfx = cfg.get_value("sonido", "efectos", volume_sfx)
	volume_ui = cfg.get_value("sonido", "interfaz", volume_ui)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("pantalla", "pantalla_completa", fullscreen)
	cfg.set_value("juego", "ayudas_visuales", show_debug)
	cfg.set_value("juego", "velocidad_inicial", start_speed)
	cfg.set_value("juego", "camara_sigue", camera_follow)
	cfg.set_value("juego", "sugerencias", show_hints)
	cfg.set_value("sonido", "general", volume_master)
	cfg.set_value("sonido", "musica", volume_music)
	cfg.set_value("sonido", "ambiente", volume_ambience)
	cfg.set_value("sonido", "efectos", volume_sfx)
	cfg.set_value("sonido", "interfaz", volume_ui)
	cfg.save(PATH)


## Aplica las opciones, las guarda y avisa a quien escuche.
func apply() -> void:
	if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	changed.emit()


func set_option(key: String, value) -> void:
	set(key, value)
	apply()
	save()
