class_name EcosystemSetup
extends Resource
## Datos para poblar un ecosistema inicial: especie, cantidades y área.

@export var crow_def: CrowDef
@export var crow_count: int = 1
@export var food_def: ResourceDef
@export var food_count: int = 3
@export var water_def: ResourceDef
@export var water_count: int = 2
## Área rectangular en unidades de mundo donde se reparten fuentes y cuervos.
@export var area: Rect2 = Rect2(16, 48, 608, 296)


## Crea un EcosystemState nuevo usando [param rng] para las posiciones.
func build(rng: RandomNumberGenerator) -> EcosystemState:
	var eco := EcosystemState.new()
	for i in food_count:
		eco.add_source(food_def, _random_point(rng))
	for i in water_count:
		eco.add_source(water_def, _random_point(rng))
	for i in crow_count:
		eco.add_crow(crow_def, _random_point(rng))
	return eco


func _random_point(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(
		rng.randf_range(area.position.x, area.end.x),
		rng.randf_range(area.position.y, area.end.y))
