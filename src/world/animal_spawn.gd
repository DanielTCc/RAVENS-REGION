class_name AnimalSpawn
extends Resource
## Cuántos animales de una especie aparecen al crear el mundo y cómo.

@export var def: AnimalDef
@export var count: int = 3
## Si es true aparecen juntos, como una manada; si no, repartidos.
@export var as_group: bool = true
## Radio (unidades) en el que se reparte el grupo.
@export var group_radius: float = 40.0
## Terrenos donde pueden aparecer.
@export var spawn_terrains: Array[StringName] = [&"grass", &"dirt"]
## Si es true el grupo aparece cerca de una orilla (a hasta [member water_distance]).
@export var near_water: bool = false
@export var water_distance: float = 64.0
