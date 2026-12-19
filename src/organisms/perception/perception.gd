class_name Perception
extends RefCounted
## Percepción por radio: qué fuentes ve un organismo en este tick.
##
## El radio efectivo depende de la hora (noche) y de la visibilidad del
## terreno donde está el observador (el bosque tapa la vista). Devuelve
## observaciones (copias de lo visto), nunca referencias al estado real:
## lo que el organismo sabe puede quedar desactualizado.


## Radio efectivo en [param tick] para alguien en [param pos].
static func effective_radius(def: PerceptionDef, world, pos: Vector2, tick: int) -> float:
	var r := def.radius
	if SimTime.is_night(tick):
		r *= def.night_multiplier
	r *= world.perception_multiplier()
	if world.grid != null:
		var t: TerrainDef = world.grid.get_terrain(world.grid.world_to_cell(pos))
		if t != null:
			r *= t.visibility
	return r


## Observaciones de las fuentes dentro de [param radius] de [param pos].
static func scan(world, pos: Vector2, radius: float, tick: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for source in world.sources_in_radius(pos, radius):
		out.append(observe(source, tick))
	return out


## Lo que se percibe de una fuente en un instante.
static func observe(source: ResourceSource, tick: int) -> Dictionary:
	return {
		"source_id": source.id,
		"kind": source.def.satisfies,
		"def": source.def.id,
		"position": source.position,
		"amount": source.amount,
		"capacity": source.def.capacity,
		"tick": tick,
	}
