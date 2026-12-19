class_name ClimateState
extends RefCounted
## Estado del clima de un mundo: el clima actual, hasta cuándo dura y su
## flujo aleatorio propio. Calcula los multiplicadores que usan las fuentes,
## las necesidades y la percepción.

var def: ClimateDef
var weather: StringName = &""
## Tick en que se vuelve a sortear el clima.
var weather_until: int = 0
var rng := RandomNumberGenerator.new()
var _last_season := -1


func _init(climate_def: ClimateDef = null, seed_value: int = 0) -> void:
	def = climate_def
	rng.seed = SimRng.derive_seed(seed_value, "weather")
	if def != null and not def.weathers.is_empty():
		weather = def.weathers[0].id


## Avanza un tick. Devuelve eventos a registrar ([{type, data}]).
func step(tick: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if def == null:
		return out
	var season := SimTime.season(tick)
	if season != _last_season:
		if _last_season != -1:
			out.append({"type": &"season_changed", "data": {"season": SimTime.SEASON_NAMES[season]}})
		_last_season = season
	if tick >= weather_until:
		var next := def.pick_weather(tick, rng)
		weather_until = tick + def.weather_change_hours * SimTime.TICKS_PER_HOUR
		if next != weather:
			weather = next
			out.append({"type": &"weather_changed", "data": {"weather": String(weather)}})
	return out


## Estación vigente en [param tick].
func season_at(tick: int) -> SeasonDef:
	return def.season_def(tick) if def != null else null


func weather_def() -> WeatherDef:
	return def.weather_def(weather) if def != null else null


## Multiplicador de regeneración para una fuente que satisface [param need].
func regen_mult(need: StringName, tick: int) -> float:
	if def == null:
		return 1.0
	var s := def.season_def(tick)
	var w := weather_def()
	var m := 1.0
	if need == &"thirst":
		m *= (s.water_regen_mult if s else 1.0) * (w.water_regen_mult if w else 1.0)
	else:
		m *= (s.food_regen_mult if s else 1.0) * (w.food_regen_mult if w else 1.0)
	return m


## Multiplicador del decaimiento de una necesidad.
func decay_mult(need: StringName, tick: int) -> float:
	if def == null:
		return 1.0
	var s := def.season_def(tick)
	var w := weather_def()
	match need:
		&"hunger":
			return s.hunger_decay_mult if s else 1.0
		&"thirst":
			return s.thirst_decay_mult if s else 1.0
		&"energy":
			return (s.energy_decay_mult if s else 1.0) * (w.energy_decay_mult if w else 1.0)
	return 1.0


func perception_mult() -> float:
	var w := weather_def()
	return w.perception_mult if w else 1.0


## Temperatura (°C) en [param tick]: media de la estación, ciclo diario y clima.
func temperature(tick: int) -> float:
	if def == null:
		return 15.0
	var s := def.season_def(tick)
	var w := weather_def()
	# Mínimo a las 5 h, máximo a las 15 h.
	var phase := cos((SimTime.day_fraction(tick) * 24.0 - 15.0) / 24.0 * TAU)
	return s.temperature + s.temperature_swing * phase + (w.temperature_offset if w else 0.0)


func to_dict() -> Dictionary:
	return {
		"weather": String(weather),
		"weather_until": weather_until,
		"last_season": _last_season,
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
	}


func load_dict(data: Dictionary) -> void:
	weather = StringName(data.get("weather", weather))
	weather_until = int(data.get("weather_until", 0))
	_last_season = int(data.get("last_season", -1))
	rng.seed = String(str(data.get("rng_seed", rng.seed))).to_int()
	rng.state = String(str(data.get("rng_state", rng.state))).to_int()
