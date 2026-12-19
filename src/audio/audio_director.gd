extends Node
## Autoload "Audio": el único que reproduce sonido.
##
## Observa la simulación sin modificarla: escucha los eventos del ecosistema
## (EcosystemState.event_logged) y el estado de los organismos, y los traduce
## a sonidos según los datos de data/audio/ (SoundBank, AmbienceSet, MusicSet).
## Usa su propio generador aleatorio, así que nunca cambia lo que pasa en el mundo.

const GENERAL_BANK := "res://data/audio/world_sounds.tres"
const AMBIENCE := "res://data/audio/ambience.tres"
const MUSIC := "res://data/audio/music.tres"
## Buses que se crean debajo de Master (los nombres son los del proyecto).
const BUSES := [&"Music", &"Ambience", &"SFX", &"UI"]
const WORLD_VOICES := 16
const UI_VOICES := 4
## Cada cuánto se revisa el estado de los organismos y el ambiente (segundos).
const POLL_INTERVAL := 0.25
## A partir de esta velocidad solo suenan los sonidos importantes.
const FAST_SPEED := 20.0

var general_bank: SoundBank
var ambience: AmbienceSet
var music: MusicSet
## Ecosistema que se está escuchando (lo indica la vista del mundo).
var world: EcosystemState
## Si es false no suena nada del mundo (pruebas, menú).
var world_enabled := true

var _rng := RandomNumberGenerator.new()
var _world_root: Node2D
var _world_players: Array[AudioStreamPlayer2D] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _last_played := {}  # SoundCue -> msec
var _poll_left := 0.0
var _crow_actions := {}  # id de organismo -> acción anterior
var _state_timers := {}  # "id:índice" -> segundos que faltan
var _layer_players := {}  # AmbienceLayer -> {"player", "gain", "target"}
var _music_player: AudioStreamPlayer
var _music_context: StringName = &""
var _music_track: MusicTrack
var _music_gap := 0.0
var _music_fade := 0.0  # > 0: bajando para cambiar de contexto
var _last_lightning := -1
var _thunder_in := -1.0
var _closing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	ensure_buses()
	general_bank = _load_or_null(GENERAL_BANK) as SoundBank
	ambience = _load_or_null(AMBIENCE) as AmbienceSet
	music = _load_or_null(MUSIC) as MusicSet
	_world_root = Node2D.new()
	_world_root.name = "WorldSounds"
	add_child(_world_root)
	for i in WORLD_VOICES:
		var p := AudioStreamPlayer2D.new()
		p.bus = &"SFX"
		p.panning_strength = 0.6
		p.attenuation = 1.5
		_world_root.add_child(p)
		_world_players.append(p)
	for i in UI_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"UI"
		add_child(p)
		_ui_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = &"Music"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)
	get_tree().node_added.connect(_on_node_added)
	Settings.changed.connect(apply_volumes)
	apply_volumes()
	# Al cerrar la ventana se corta el sonido antes de salir (ver quit_game).
	get_tree().auto_accept_quit = false


## Detiene todo lo que suena. Se llama al cerrar para que no queden
## reproducciones vivas (el motor las reporta como recursos en uso).
func stop_all_sounds() -> void:
	var players: Array[Node] = []
	players.append_array(_world_players)
	players.append_array(_ui_players)
	if _music_player:
		players.append(_music_player)
	for layer in _layer_players.keys():
		players.append(_layer_players[layer]["player"])
	for p in players:
		p.stop()
		p.stream = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Sale del juego sin cortar sonidos a medias: calla todo, deja que el motor
## libere las reproducciones y recién entonces cierra.
func quit_game() -> void:
	shutdown()
	get_tree().create_timer(0.2, true, false, true).timeout.connect(get_tree().quit)


## Calla todo y no deja que vuelva a sonar nada (antes de salir).
func shutdown() -> void:
	_closing = true
	stop_all_sounds()


static func _load_or_null(path: String) -> Resource:
	return load(path) if ResourceLoader.exists(path) else null


# --- Buses y volúmenes -------------------------------------------------------

## Crea los buses que falten (así no hace falta un archivo de buses).
static func ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


## Aplica los volúmenes de Opciones (0..1) a cada bus.
func apply_volumes() -> void:
	var volumes := {
		&"Master": Settings.volume_master, &"Music": Settings.volume_music,
		&"Ambience": Settings.volume_ambience, &"SFX": Settings.volume_sfx, &"UI": Settings.volume_ui,
	}
	for bus_name in volumes:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			continue
		var v: float = clampf(volumes[bus_name], 0.0, 1.0)
		AudioServer.set_bus_mute(idx, v <= 0.001)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))


# --- Mundo -------------------------------------------------------------------

## La vista del mundo avisa qué ecosistema se está mostrando.
func attach_world(eco: EcosystemState) -> void:
	if world != null and world.event_logged.is_connected(_on_world_event):
		world.event_logged.disconnect(_on_world_event)
	world = eco
	_crow_actions.clear()
	_state_timers.clear()
	if world != null:
		world.event_logged.connect(_on_world_event)
		for crow in world.organisms():
			_crow_actions[crow.id] = crow.action


func detach_world(eco: EcosystemState) -> void:
	if world == eco:
		attach_world(null)
		_update_ambience(0.0, true)


## Datos del evento más lo que el director sabe de él: especie y tipo de fuente.
func event_context(event: Dictionary) -> Dictionary:
	var ctx := event.duplicate()
	if world == null:
		return ctx
	var crow := _crow(event.get("crow", event.get("by", -1)))
	if crow != null:
		ctx["species"] = String(crow.def.species_id)
	var src := _source(event.get("source", -1))
	if src != null:
		ctx["source_def"] = String(src.def.id)
	elif event.has("def"):
		ctx["source_def"] = String(event.def)
	return ctx


## Señal que corresponde al evento: primero el banco de la especie, después el general.
func cue_for_event(event: Dictionary) -> SoundCue:
	var ctx := event_context(event)
	var crow := _crow(event.get("crow", -1))
	if crow != null and crow.def.sound_bank != null:
		var cue := crow.def.sound_bank.cue_for(ctx)
		if cue != null:
			return cue
	return general_bank.cue_for(ctx) if general_bank != null else null


func _on_world_event(event: Dictionary) -> void:
	if not world_enabled:
		return
	var cue := cue_for_event(event)
	if cue != null:
		play_cue(cue, _event_position(event))
	if String(event.get("type", "")) == "lightning_strike":
		# El trueno llega un instante después del chasquido.
		get_tree().create_timer(0.25, true, false, true).timeout.connect(func(): play_named(&"thunder"))


func _event_position(event: Dictionary) -> Vector2:
	var crow := _crow(event.get("crow", -1))
	if crow != null:
		return crow.position
	var src := _source(event.get("source", -1))
	if src != null:
		return src.position
	if event.has("x") and event.has("y"):
		return Vector2(float(event.x), float(event.y))
	return Vector2.INF  # sin lugar: suena sin posición


## Cuervo o animal con ese id (los eventos lo nombran con la clave "crow").
func _crow(id) -> CrowState:
	if world == null or not (id is int or id is float):
		return null
	return world.get_organism(int(id))


func _source(id) -> ResourceSource:
	if world == null or not (id is int or id is float):
		return null
	for s in world.sources:
		if s.id == int(id):
			return s
	return null


# --- Reproducción ------------------------------------------------------------

## Toca una señal. [param at] en coordenadas del mundo, o INF para sonar sin
## posición. Devuelve true si sonó (falla si no hay archivos, si se repite
## demasiado rápido, si está muy lejos o si no hay voces libres).
func play_cue(cue: SoundCue, at: Vector2 = Vector2.INF) -> bool:
	if _closing or cue == null or not cue.has_streams():
		return false
	if not cue.important and _is_fast():
		return false
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(cue, -1000000)) < int(cue.cooldown * 1000.0):
		return false
	var positional := cue.positional and at != Vector2.INF and cue.bus != &"UI"
	if positional and listener_position().distance_to(at) > cue.max_distance:
		return false
	var player: Node
	if cue.bus == &"UI":
		player = _free_player(_ui_players, cue)
	else:
		player = _free_player(_world_players, cue)
	if player == null:
		return false
	var streams := cue.get_streams()
	player.stream = streams[_rng.randi_range(0, streams.size() - 1)]
	player.bus = cue.bus
	player.pitch_scale = _rng.randf_range(cue.pitch_min, maxf(cue.pitch_min, cue.pitch_max))
	player.volume_db = cue.volume_db - _rng.randf_range(0.0, cue.volume_jitter_db)
	if player is AudioStreamPlayer2D:
		var p2 := player as AudioStreamPlayer2D
		p2.max_distance = cue.max_distance if positional else 1e9
		p2.global_position = at if positional else listener_position()
		p2.volume_db += linear_to_db(zoom_gain()) if positional else 0.0
	player.set_meta("cue", cue)
	player.play()
	_last_played[cue] = now
	return true


## Toca por nombre una señal del banco general (interfaz, truenos...).
func play_named(cue_id: StringName, at: Vector2 = Vector2.INF) -> bool:
	if general_bank == null:
		return false
	return play_cue(general_bank.cue_named(cue_id), at)


## Atajo para la interfaz.
func play_ui(cue_id: StringName) -> bool:
	return play_named(cue_id)


## Voz libre; si no hay, la de menor prioridad por debajo de la señal. Respeta
## el máximo de copias de la señal.
func _free_player(pool: Array, cue: SoundCue) -> Node:
	var copies := 0
	var free_one: Node = null
	var weakest: Node = null
	for p in pool:
		if p.playing:
			var other: SoundCue = p.get_meta("cue", null)
			if other == cue:
				copies += 1
			if other != null and other.priority < cue.priority and (weakest == null or other.priority < (weakest.get_meta("cue") as SoundCue).priority):
				weakest = p
		elif free_one == null:
			free_one = p
	if copies >= cue.max_instances:
		return null
	if free_one != null:
		return free_one
	if weakest != null:
		weakest.stop()
	return weakest


## Voces del mundo sonando ahora.
func world_voices_in_use() -> int:
	var n := 0
	for p in _world_players:
		if p.playing:
			n += 1
	return n


func _is_fast() -> bool:
	return Simulation.clock.time_scale >= FAST_SPEED and not Simulation.clock.paused


func _camera() -> Camera2D:
	var vp := get_viewport()
	return vp.get_camera_2d() if vp != null else null


## Centro de lo que se ve (desde ahí se mide la distancia de los sonidos).
func listener_position() -> Vector2:
	var cam := _camera()
	return cam.get_screen_center_position() if cam != null else Vector2.ZERO


## Con la cámara alejada los efectos suenan más bajos; con zoom, más fuertes.
func zoom_gain() -> float:
	var cam := _camera()
	var z := cam.zoom.x if cam != null else 1.0
	return clampf(0.45 + 0.15 * z, 0.55, 1.0)


# --- Botones de la interfaz --------------------------------------------------

## Todo botón que aparezca suena al tocarlo, sin código extra. Un botón con
## meta "sound" usa esa señal; con meta "sound" = &"" queda mudo.
func _on_node_added(node: Node) -> void:
	# node_added se repite si el botón sale y vuelve a entrar al árbol.
	if node is BaseButton and not node.has_meta("_audio_hooked"):
		node.set_meta("_audio_hooked", true)
		node.pressed.connect(_on_button_pressed.bind(node))


func _on_button_pressed(button: BaseButton) -> void:
	var cue_id: StringName = button.get_meta("sound", &"ui_toggle" if button.toggle_mode else &"ui_click")
	if cue_id != &"":
		play_ui(cue_id)


# --- Estados, ambiente, música y truenos -------------------------------------

func _process(delta: float) -> void:
	if _closing:
		return
	_poll_left -= delta
	if _poll_left <= 0.0:
		var step := POLL_INTERVAL - _poll_left
		_poll_left = POLL_INTERVAL
		_poll_states(step)
	_update_ambience(delta)
	_update_music(delta)
	_update_thunder(delta)


func _poll_states(elapsed: float) -> void:
	if world == null or not world_enabled:
		return
	var paused := Simulation.clock.paused
	var listen := listener_position()
	for crow in world.organisms():
		var prev: int = _crow_actions.get(crow.id, crow.action)
		_crow_actions[crow.id] = crow.action
		var bank: SoundBank = crow.def.sound_bank
		if bank == null or paused or not crow.alive:
			continue
		var near := listen.distance_to(crow.position) < 480.0
		for i in bank.states.size():
			var st := bank.states[i]
			if st == null or st.cue == null:
				continue
			var need: StringName = crow.consuming_need()
			match st.trigger:
				StateSound.Trigger.ENTER:
					if prev != crow.action and st.applies_to(crow.action, need) and near:
						play_cue(st.cue, crow.position)
				StateSound.Trigger.EXIT:
					if prev != crow.action and st.applies_to(prev, need) and near:
						play_cue(st.cue, crow.position)
				StateSound.Trigger.WHILE:
					var key := "%d:%d" % [crow.id, i]
					if not st.applies_to(crow.action, need):
						_state_timers.erase(key)
						continue
					var left: float = _state_timers.get(key, _rng.randf_range(0.0, st.interval_max))
					left -= elapsed
					if left <= 0.0:
						if near:
							play_cue(st.cue, crow.position)
						left = _rng.randf_range(st.interval_min, maxf(st.interval_min, st.interval_max))
					_state_timers[key] = left


## Capas que deberían sonar ahora según estación, clima y hora.
func wanted_layers() -> Array[AmbienceLayer]:
	if ambience == null or world == null or not world_enabled:
		return []
	var tick := world.current_tick
	var weather: StringName = world.climate.weather if world.climate != null else &"clear"
	return ambience.active_layers(SimTime.season(tick), weather, SimTime.is_night(tick))


func _update_ambience(delta: float, stop_all := false) -> void:
	var wanted: Array[AmbienceLayer] = []
	if not stop_all:
		wanted = wanted_layers()
	var level := 0.5 if Simulation.clock.paused else 1.0
	# Alejado se oye más el ambiente; con zoom, menos.
	var zoom_level := clampf(1.15 - 0.1 * (_camera().zoom.x if _camera() != null else 1.0), 0.7, 1.05)
	for layer in wanted:
		if not _layer_players.has(layer) and layer.get_stream() != null:
			var p := AudioStreamPlayer.new()
			p.bus = &"Ambience"
			p.stream = layer.get_stream()
			p.volume_db = -80.0
			add_child(p)
			p.play(_rng.randf_range(0.0, maxf(0.0, p.stream.get_length() - 1.0)))
			_layer_players[layer] = {"player": p, "gain": 0.0}
	var fade := ambience.fade_time if ambience != null else 2.0
	for layer in _layer_players.keys():
		var entry: Dictionary = _layer_players[layer]
		var target := level * zoom_level if wanted.has(layer) else 0.0
		entry.gain = move_toward(entry.gain, target, delta / maxf(fade, 0.01) if not stop_all else 1.0)
		var p: AudioStreamPlayer = entry.player
		p.volume_db = layer.volume_db + linear_to_db(maxf(entry.gain, 0.0001))
		if entry.gain <= 0.0 and target <= 0.0:
			p.queue_free()
			_layer_players.erase(layer)


## Capas sonando ahora (para pruebas y depuración).
func playing_layers() -> Array:
	return _layer_players.keys()


## Contexto de la música: &"menu" en la pantalla de inicio, &"game" jugando.
func set_music_context(context: StringName) -> void:
	if context == _music_context:
		return
	_music_context = context
	if _music_player.playing:
		_music_fade = music.fade_time if music != null else 1.0
	else:
		_music_gap = 1.0


func _game_music_context() -> StringName:
	if world == null:
		return &"day"
	var tick := world.current_tick
	if SimTime.season(tick) == SimTime.Season.WINTER:
		return &"winter"
	return &"night" if SimTime.is_night(tick) else &"day"


func _update_music(delta: float) -> void:
	if music == null or _music_context == &"":
		return
	if _music_fade > 0.0:
		_music_fade -= delta
		var t := clampf(_music_fade / maxf(music.fade_time, 0.01), 0.0, 1.0)
		_music_player.volume_db = (_music_track.volume_db if _music_track else 0.0) + linear_to_db(maxf(t, 0.0001))
		if _music_fade <= 0.0:
			_music_player.stop()
			_music_gap = 1.0
		return
	if _music_player.playing:
		return
	_music_gap -= delta
	if _music_gap > 0.0:
		return
	var ctx := _music_context if _music_context == &"menu" else _game_music_context()
	_music_track = music.pick(ctx, _rng)
	if _music_track == null:
		_music_gap = 5.0  # todavía sin archivo: se vuelve a intentar
		return
	_music_player.stream = _music_track.get_stream()
	_music_player.volume_db = _music_track.volume_db
	_music_player.play()


func _on_music_finished() -> void:
	if music != null:
		_music_gap = _rng.randf_range(music.gap_min, maxf(music.gap_min, music.gap_max))


func _update_thunder(delta: float) -> void:
	if world == null or not world_enabled or world.climate == null or world.climate.weather != &"storm":
		_thunder_in = -1.0
		return
	var window := WeatherLayer.lightning_window()
	if window != -1 and window != _last_lightning:
		_last_lightning = window
		_thunder_in = _rng.randf_range(0.3, 1.4)  # el sonido llega después del rayo
	if _thunder_in > 0.0:
		_thunder_in -= delta
		if _thunder_in <= 0.0:
			play_named(&"thunder")
