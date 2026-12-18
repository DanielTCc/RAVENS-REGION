class_name ClimateDef
extends Resource
## Clima del mundo: una SeasonDef por estación (en el orden de SimTime.Season)
## y los climas posibles. Todo es dato: se ajusta sin tocar código.

@export var seasons: Array[SeasonDef] = []
@export var weathers: Array[WeatherDef] = []
## Cada cuántas horas puede cambiar el clima.
@export var weather_change_hours: int = 6


func season_def(tick: int) -> SeasonDef:
	if seasons.is_empty():
		return null
	return seasons[SimTime.season(tick) % seasons.size()]


func weather_def(id: StringName) -> WeatherDef:
	for w in weathers:
		if w.id == id:
			return w
	return weathers[0] if not weathers.is_empty() else null


## Elige el próximo clima según los pesos de la estación.
func pick_weather(tick: int, rng: RandomNumberGenerator) -> StringName:
	var season := season_def(tick)
	var weights: Dictionary = season.weather_weights if season != null else {}
	var total := 0.0
	for w in weathers:
		total += float(weights.get(String(w.id), 0.0))
	if total <= 0.0:
		return weathers[0].id if not weathers.is_empty() else &""
	var roll := rng.randf() * total
	for w in weathers:
		roll -= float(weights.get(String(w.id), 0.0))
		if roll <= 0.0:
			return w.id
	return weathers.back().id
