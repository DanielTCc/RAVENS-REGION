class_name WeatherDef
extends Resource
## Un tipo de clima (despejado, lluvia, nieve...) y sus efectos en el mundo.

@export var id: StringName = &""
@export var display_name: String = ""
## Multiplicador de la regeneración de las fuentes de comida y de agua.
@export var food_regen_mult: float = 1.0
@export var water_regen_mult: float = 1.0
## Multiplicador del radio de percepción.
@export var perception_mult: float = 1.0
## Multiplicador extra del gasto de energía.
@export var energy_decay_mult: float = 1.0
## Grados que suma a la temperatura de la estación.
@export var temperature_offset: float = 0.0
## Columna en weather_icons.png.
@export var icon_index: int = 0
