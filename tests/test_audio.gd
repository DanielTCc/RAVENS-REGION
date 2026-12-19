extends SceneTree
## Pruebas del sistema de sonido (sin interfaz). Ejecutar:
## godot --headless --path . -s res://tests/test_audio.gd

const SETUP := preload("res://data/worlds/prototype.tres")
const CROW_BANK := preload("res://data/audio/crow_sounds.tres")
const WORLD_BANK := preload("res://data/audio/world_sounds.tres")
const AMBIENCE := preload("res://data/audio/ambience.tres")
const DAY := SimTime.TICKS_PER_DAY
const SEASON := SimTime.TICKS_PER_DAY * SimTime.DAYS_PER_SEASON
const NOON := SimTime.TICKS_PER_HOUR * 12
const MIDNIGHT := 0

var _failures := 0
var audio: Node


var _frame := 0


func _initialize() -> void:
	pass


# Los autoloads terminan de prepararse en el primer cuadro.
func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_run()
	return false


func _run() -> void:
	audio = root.get_node("Audio")
	_test_buses()
	_test_rules()
	_test_data_is_complete()
	_test_missing_files_are_silent()
	_test_limits()
	_test_fast_speed()
	_test_ambience()
	_test_state_sounds()
	_test_volumes()
	_test_sound_does_not_change_the_world()
	print("RESULTADO: %s" % ("OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		_failures += 1
		printerr("  FALLO ", msg)


## Medio segundo de silencio: alcanza para que una voz quede ocupada.
func _silence() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050)  # 0,5 s en 16 bits mono
	wav.data = data
	return wav


func _test_cue(opts := {}) -> SoundCue:
	var c := SoundCue.new()
	c.streams = [_silence()] as Array[AudioStream]
	c.cooldown = 0.0
	c.max_instances = 16
	c.positional = false
	for k in opts:
		c.set(k, opts[k])
	return c


func _test_buses() -> void:
	print("Buses")
	for bus in [&"Music", &"Ambience", &"SFX", &"UI"]:
		_check(AudioServer.get_bus_index(bus) != -1, "existe el bus %s" % bus)


func _test_rules() -> void:
	print("Cada evento elige su sonido")
	var eco := SETUP.build(SimRng.new(5).stream("world_layout"))
	audio.attach_world(eco)
	var crow: CrowState = eco.crows[0]
	var bush := eco.sources.filter(func(s): return s.def.id == &"berry_bush")[0] as ResourceSource
	var cue := func(ev: Dictionary) -> StringName:
		var c: SoundCue = audio.cue_for_event(ev)
		return c.id if c != null else &""
	_check(cue.call({"type": "crow_died", "crow": crow.id}) == &"crow_death", "muerte -> graznido de muerte (banco del cuervo)")
	_check(cue.call({"type": "source_discovered", "crow": crow.id, "source": bush.id}) == &"crow_caw_short", "descubrir -> graznido corto")
	_check(cue.call({"type": "player_placed_source", "def": "water_pond", "source": -1}) == &"place_water", "crear charca")
	_check(cue.call({"type": "player_placed_source", "def": "berry_bush", "source": -1}) == &"place_bush", "plantar arbusto")
	_check(cue.call({"type": "source_removed", "by": "player", "source": -1}) == &"erase", "quitar una fuente")
	_check(cue.call({"type": "resource_depleted", "source": bush.id, "by": crow.id}) == &"bush_empty", "arbusto vacío (tipo de fuente deducido)")
	_check(cue.call({"type": "season_changed", "season": "Invierno"}) == &"season_winter", "llega el invierno")
	_check(cue.call({"type": "decision", "crow": crow.id}) == &"", "una decisión no suena")
	# El banco de la especie gana sobre el general.
	var general := SoundBank.new()
	var r := SoundRule.new()
	r.event_type = &"crow_died"
	r.cue = _test_cue({"id": &"general"})
	general.rules = [r] as Array[SoundRule]
	var saved: SoundBank = audio.general_bank
	audio.general_bank = general
	_check(cue.call({"type": "crow_died", "crow": crow.id}) == &"crow_death", "la especie tiene prioridad sobre el banco general")
	audio.general_bank = saved
	audio.detach_world(eco)


func _test_data_is_complete() -> void:
	print("Datos")
	var named := ["ui_click", "ui_toggle", "ui_open", "ui_close", "ui_save", "ui_load", "ui_delete", "ui_error", "thunder"]
	var ok := true
	for n in named:
		ok = ok and WORLD_BANK.cue_named(StringName(n)) != null
	_check(ok, "el banco general tiene todas las señales con nombre")
	var all_have_prefix := true
	for st in CROW_BANK.states:
		all_have_prefix = all_have_prefix and st.cue != null and st.cue.prefix != ""
	_check(all_have_prefix, "cada sonido de estado del cuervo apunta a archivos")
	_check(AMBIENCE.layers.size() == 8, "8 capas de ambiente")


func _test_missing_files_are_silent() -> void:
	print("Archivos que faltan")
	var c := SoundCue.new()
	c.folder = "res://assets/audio/sfx/no_existe"
	c.prefix = "nada"
	_check(not c.has_streams(), "sin archivos no hay variantes")
	_check(not audio.play_cue(c), "y no suena (sin error)")
	_check(not audio.play_named(&"no_existe"), "un nombre desconocido tampoco")


func _test_limits() -> void:
	print("Límites")
	var c := _test_cue({"cooldown": 5.0})
	_check(audio.play_cue(c), "suena la primera vez")
	_check(not audio.play_cue(c), "no se repite antes de su espera")
	var two := _test_cue({"max_instances": 2})
	_check(audio.play_cue(two) and audio.play_cue(two), "dos copias a la vez")
	_check(not audio.play_cue(two), "no una tercera")
	var low: Array[SoundCue] = []
	for i in 20:
		var l := _test_cue({"priority": 0, "max_instances": 1})
		low.append(l)
		audio.play_cue(l)
	_check(audio.world_voices_in_use() == audio.WORLD_VOICES, "como mucho %d voces en el mundo" % audio.WORLD_VOICES)
	_check(not audio.play_cue(_test_cue({"priority": 0})), "sin voces libres no entra uno de igual prioridad")
	_check(audio.play_cue(_test_cue({"priority": 3})), "uno más importante ocupa la voz de uno menor")
	var far := _test_cue({"positional": true, "max_distance": 100.0})
	_check(not audio.play_cue(far, Vector2(5000, 5000)), "lejos de la cámara no suena")
	for p in audio._world_players:
		p.stop()


func _test_fast_speed() -> void:
	print("A x50")
	var clock: SimClock = root.get_node("Simulation").clock
	var was := [clock.time_scale, clock.paused]
	clock.time_scale = 50.0
	clock.paused = false
	_check(not audio.play_cue(_test_cue()), "un sonido común no suena")
	_check(audio.play_cue(_test_cue({"important": true})), "uno importante sí")
	clock.time_scale = was[0]
	clock.paused = was[1]


func _layer_ids(season: int, hour_tick: int, weather: StringName) -> Array:
	var eco := SETUP.build(SimRng.new(6).stream("world_layout"))
	eco.current_tick = season * SEASON + hour_tick
	eco.climate.weather = weather
	audio.attach_world(eco)
	var ids := []
	for l in audio.wanted_layers():
		ids.append(String(l.id))
	audio.detach_world(eco)
	ids.sort()
	return ids


func _test_ambience() -> void:
	print("Ambiente según estación, clima y hora")
	_check(_layer_ids(0, NOON, &"clear") == ["birds_day"], "primavera, día despejado: pájaros")
	_check(_layer_ids(1, MIDNIGHT, &"cloudy") == ["crickets_night"], "verano, noche: grillos")
	_check(_layer_ids(2, NOON, &"clear") == ["autumn_wind"], "otoño, día: viento y hojas")
	_check(_layer_ids(3, NOON, &"rain") == ["rain", "winter_wind"], "invierno con lluvia: viento y lluvia")
	_check(_layer_ids(2, MIDNIGHT, &"storm") == ["storm"], "tormenta de noche: solo tormenta")
	_check(_layer_ids(3, MIDNIGHT, &"snow") == ["snow", "winter_wind"], "nieve en invierno")
	audio.world_enabled = false
	_check(audio.wanted_layers().is_empty(), "sin mundo no hay ambiente")
	audio.world_enabled = true


func _test_state_sounds() -> void:
	print("Sonidos de lo que hace el cuervo")
	var eat: StateSound = null
	var drink: StateSound = null
	for st in CROW_BANK.states:
		if st.cue.id == &"crow_peck":
			eat = st
		elif st.cue.id == &"crow_drink":
			drink = st
	_check(eat.applies_to(CrowState.Action.CONSUMING, &"hunger") and not eat.applies_to(CrowState.Action.CONSUMING, &"thirst"), "picotea solo al comer")
	_check(drink.applies_to(CrowState.Action.CONSUMING, &"thirst") and not drink.applies_to(CrowState.Action.MOVING, &"thirst"), "sorbe solo al beber")
	var eco := SETUP.build(SimRng.new(8).stream("world_layout"))
	var crow: CrowState = eco.crows[0]
	var seen := {}
	for t in range(1, DAY):
		eco.step(t)
		if crow.action == CrowState.Action.CONSUMING:
			seen[crow.consuming_need()] = true
		elif crow.consuming_need() != &"":
			seen["error"] = true
	_check(not seen.has("error"), "fuera de comer o beber no hay necesidad en curso")
	_check(seen.has(&"hunger") or seen.has(&"thirst"), "mientras consume se sabe qué sacia (%s)" % [seen.keys()])


func _test_volumes() -> void:
	print("Volúmenes")
	var settings := root.get_node("Settings")
	var before: float = settings.volume_music
	settings.set_option("volume_music", 0.25)
	var idx := AudioServer.get_bus_index(&"Music")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(idx), linear_to_db(0.25)), "el bus de música baja al 25 %")
	settings.set_option("volume_music", 0.0)
	_check(AudioServer.is_bus_mute(idx), "en 0 queda en silencio")
	settings.load_settings()
	_check(is_equal_approx(settings.volume_music, 0.0), "el volumen se guarda en opciones.cfg")
	settings.set_option("volume_music", before)


func _test_sound_does_not_change_the_world() -> void:
	print("El sonido no cambia la simulación")
	var a := SETUP.build(SimRng.new(12).stream("world_layout"))
	var b := SETUP.build(SimRng.new(12).stream("world_layout"))
	audio.attach_world(a)
	for t in range(1, DAY * 2):
		a.step(t)
		b.step(t)
		if t % 50 == 0:
			audio._poll_states(0.25)
	audio.detach_world(a)
	_check(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "un mundo con sonido y otro sin sonido terminan iguales")
