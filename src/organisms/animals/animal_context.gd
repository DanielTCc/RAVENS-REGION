class_name AnimalContext
extends CrowContext
## Entradas del decisor para los animales: las del cuervo más
##
##   herd_distance  -  lejanía del centro de su manada (0 = junto a ella o sin
##                     manada a la vista, 1 = a 3 radios o más)
##   far_from_home  -  lejanía de su casa (0 = en casa, 1 = a 2 radios o más)
##   pasture        -  pasto disponible donde está (0 si no puede pastar ahí)
##   can_graze      -  1 si la especie pasta


func _raw_input(input: StringName, param: StringName) -> float:
	var animal := crow as AnimalState
	var adef := animal.def as AnimalDef
	match input:
		&"herd_distance":
			if adef.herd_radius <= 0.0:
				return 0.0
			var center: Vector2 = animal.herd_center(world)
			if center == Vector2.INF:
				return 0.0
			return clampf(animal.position.distance_to(center) / (adef.herd_radius * 3.0), 0.0, 1.0)
		&"far_from_home":
			if adef.home_radius <= 0.0:
				return 0.0
			return clampf(animal.position.distance_to(animal.home) / (adef.home_radius * 2.0), 0.0, 1.0)
		&"pasture":
			return animal.pasture_here(world)
		&"can_graze":
			return 0.0 if adef.graze_terrains.is_empty() else 1.0
	return super._raw_input(input, param)
