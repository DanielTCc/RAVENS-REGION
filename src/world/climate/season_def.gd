class_name SeasonDef
extends Resource
## Efectos de una estación sobre el mundo y probabilidad de cada clima.

@export var display_name: String = ""
## Regeneración de comida y agua (cosecha, sequía, invierno...).
@export var food_regen_mult: float = 1.0
@export var water_regen_mult: float = 1.0
## Multiplicadores del decaimiento de cada necesidad: frío gasta energía,
## calor da sed.
@export var hunger_decay_mult: float = 1.0
@export var thirst_decay_mult: float = 1.0
@export var energy_decay_mult: float = 1.0
## Temperatura media (°C) y amplitud entre el día y la noche.
@export var temperature: float = 15.0
@export var temperature_swing: float = 5.0
## Peso de cada clima (id de WeatherDef -> peso relativo).
@export var weather_weights: Dictionary = {}
