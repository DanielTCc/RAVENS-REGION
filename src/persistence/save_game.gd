class_name SaveGame
extends RefCounted
## Guardado y carga del mundo entre sesiones.
##
## Una partida es un JSON con cabecera versionada:
##     {"format": "ravens_region_save", "version": 1, "saved_at": ..., "summary": {...},
##      "setup": "res://data/worlds/prototype.tres", "simulation": {...}, "world": {...}}
## "simulation" es el reloj y los flujos aleatorios; "world" es
## [method EcosystemState.to_dict]. Al cargar, [method parse] valida la cabecera
## y aplica [method migrate] para traer archivos viejos al formato actual.
## Cuando cambie el formato: subir [constant VERSION] y agregar el paso en migrate().

const FORMAT := "ravens_region_save"
const VERSION := 3
const SLOT_COUNT := 3
const DIR := "user://partidas"
const DEFAULT_SETUP := "res://data/worlds/prototype.tres"


# --- Armar y leer el contenido ------------------------------------------------

## Contenido de una partida a partir del estado actual.
static func capture(eco: EcosystemState, sim_state: Dictionary, setup_path: String = DEFAULT_SETUP) -> Dictionary:
	var tick := int(sim_state.get("clock", {}).get("tick", eco.current_tick))
	return {
		"format": FORMAT,
		"version": VERSION,
		"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"saved_unix": int(Time.get_unix_time_from_system()),
		"summary": {
			"tick": tick,
			"time": SimTime.format(tick),
			"seed": str(sim_state.get("rng", {}).get("world_seed", 0)),
			"crows_alive": eco.living_crows().size(),
			"crows_total": eco.crows.size(),
			"animals_alive": eco.living_animals().size(),
		},
		"setup": setup_path,
		"simulation": _sim_to_json_safe(sim_state),
		"world": exact_floats(eco.to_dict()),
	}


## Texto JSON. Con precisión completa para que las posiciones vuelvan exactas.
static func to_json(data: Dictionary) -> String:
	return JSON.stringify(data, "", true, true)


## Interpreta un JSON de partida. Devuelve {"ok": bool, "error": String, "data": Dictionary}.
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return _fail("El archivo está dañado (línea %d: %s)." % [json.get_error_line(), json.get_error_message()])
	if not (json.data is Dictionary):
		return _fail("El archivo no es una partida.")
	var data: Dictionary = json.data
	if data.get("format", "") != FORMAT:
		return _fail("El archivo no es una partida de Ravens Region.")
	var version := int(data.get("version", 0))
	if version > VERSION:
		return _fail("La partida es de una versión más nueva del juego (formato %d, este lee hasta %d)." % [version, VERSION])
	if version < 1:
		return _fail("Versión de partida desconocida.")
	# Se valida antes de migrar: la migración escribe dentro de "world".
	if not (data.get("world") is Dictionary) or not (data.get("simulation") is Dictionary):
		return _fail("A la partida le faltan datos.")
	data = migrate(data)
	data.world = restore_floats(data.world)
	return {"ok": true, "error": "", "data": data}


## El lector de JSON de Godot redondea mal cerca del 10 % de los números con
## 17 cifras, y un mundo cargado tiene que seguir exactamente igual. Los float
## que no vuelven idénticos se guardan como {"__f": "<8 bytes en base64>"}; los
## demás quedan legibles.
static func exact_floats(v: Variant) -> Variant:
	if v is float:
		if JSON.stringify(v, "", true, true).to_float() == v:
			return v
		return {"__f": Marshalls.raw_to_base64(PackedFloat64Array([v]).to_byte_array())}
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = exact_floats(v[k])
		return out
	if v is Array:
		return v.map(func(x): return exact_floats(x))
	return v


## Inverso de [method exact_floats].
static func restore_floats(v: Variant) -> Variant:
	if v is Dictionary:
		if v.size() == 1 and v.has("__f") and v.__f is String:
			var raw := Marshalls.base64_to_raw(v.__f)
			return raw.to_float64_array()[0] if raw.size() == 8 else 0.0
		var out := {}
		for k in v:
			out[k] = restore_floats(v[k])
		return out
	if v is Array:
		return v.map(func(x): return restore_floats(x))
	return v


## Trae una partida de una versión anterior al formato actual, paso a paso.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	while version < VERSION:
		match version:
			1:
				# v2 agrega estaciones y clima: sin estado guardado, el clima
				# arranca despejado y se sortea en el próximo tick.
				data.world["climate"] = {}
			2:
				# v3 agrega otros animales, el pasto comido, el lugar de
				# descanso y la descomposición de los cuerpos. Las partidas
				# viejas siguen sin animales.
				data.world["animals"] = []
				data.world["pasture"] = []
			_:
				pass
		version += 1
	data["version"] = VERSION
	return data


## Ecosistema listo para simular a partir del contenido de una partida.
static func restore_world(data: Dictionary, fallback_setup: EcosystemSetup = null) -> EcosystemState:
	return EcosystemState.from_dict(data.get("world", {}), setup_for(data, fallback_setup))


## Estado del reloj y de los flujos aleatorios, con los enteros grandes recuperados.
static func simulation_state(data: Dictionary) -> Dictionary:
	var sim: Dictionary = data.get("simulation", {})
	var rng: Dictionary = sim.get("rng", {})
	var streams := {}
	var saved_streams: Dictionary = rng.get("streams", {})
	for name in saved_streams:
		streams[name] = String(str(saved_streams[name])).to_int()
	return {
		"clock": sim.get("clock", {}),
		"rng": {"world_seed": String(str(rng.get("world_seed", 0))).to_int(), "streams": streams},
	}


## Configuración del mundo que usaba la partida (o la de respaldo si ya no existe).
static func setup_for(data: Dictionary, fallback: EcosystemSetup = null) -> EcosystemSetup:
	var path := String(data.get("setup", DEFAULT_SETUP))
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is EcosystemSetup:
			return res
	return fallback if fallback != null else load(DEFAULT_SETUP)


# --- Ranuras en disco ----------------------------------------------------------

static func slot_path(slot: int) -> String:
	return "%s/ranura_%d.json" % [DIR, slot + 1]


static func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


## Escribe la partida en la ranura. Primero a un archivo temporal y luego lo
## renombra, así un corte a mitad de camino no deja la ranura dañada.
static func write_slot(slot: int, data: Dictionary) -> Error:
	return write_file(slot_path(slot), data)


static func write_file(path: String, data: Dictionary) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var mk := DirAccess.make_dir_recursive_absolute(dir)
		if mk != OK:
			return mk
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json(data))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path)


## Lee una partida. Devuelve lo mismo que [method parse].
static func read_slot(slot: int) -> Dictionary:
	return read_file(slot_path(slot))


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("La ranura está vacía.")
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return _fail("No se pudo leer el archivo (%s)." % error_string(FileAccess.get_open_error()))
	return parse(text)


static func delete_slot(slot: int) -> void:
	if has_slot(slot):
		DirAccess.remove_absolute(slot_path(slot))


## Resumen de una ranura para mostrar en el menú: {"empty", "ok", "text", "saved_unix"}.
static func slot_info(slot: int) -> Dictionary:
	if not has_slot(slot):
		return {"empty": true, "ok": false, "text": "Vacía", "saved_unix": 0}
	var r := read_slot(slot)
	if not r.ok:
		return {"empty": false, "ok": false, "text": r.error, "saved_unix": 0}
	var s: Dictionary = r.data.get("summary", {})
	var crows := "%d de %d cuervos vivos" % [int(s.get("crows_alive", 0)), int(s.get("crows_total", 0))]
	return {
		"empty": false,
		"ok": true,
		"text": "%s\n%s · semilla %s · guardada %s" % [s.get("time", "?"), crows, s.get("seed", "?"),
				String(r.data.get("saved_at", "?")).replace("T", " ").left(16)],
		"saved_unix": int(r.data.get("saved_unix", 0)),
	}


## Ranura guardada más recientemente, o -1 si no hay ninguna válida.
static func latest_slot() -> int:
	var best := -1
	var best_time := -1
	for i in SLOT_COUNT:
		var info := slot_info(i)
		if info.ok and info.saved_unix > best_time:
			best_time = info.saved_unix
			best = i
	return best


# --- Interno ---------------------------------------------------------------------

## JSON pierde precisión con enteros de 64 bits: los estados de RNG van como texto.
static func _sim_to_json_safe(sim_state: Dictionary) -> Dictionary:
	var rng: Dictionary = sim_state.get("rng", {})
	var streams := {}
	var raw: Dictionary = rng.get("streams", {})
	for name in raw:
		streams[name] = str(raw[name])
	return {
		"clock": sim_state.get("clock", {}).duplicate(),
		"rng": {"world_seed": str(rng.get("world_seed", 0)), "streams": streams},
	}


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "data": {}}
