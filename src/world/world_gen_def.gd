class_name WorldGenDef
extends Resource
## Parámetros (datos) para generar la cuadrícula del mundo a partir de la semilla.
##
## Se combinan dos ruidos: elevación (agua, orilla, roca) y humedad (bosque,
## pasto, tierra). Los umbrales están en el rango [-1, 1] del ruido.

@export var width: int = 40
@export var height: int = 22
## Tamaño de una celda en unidades de mundo (píxeles).
@export var cell_size: int = 16
@export var terrains: Array[TerrainDef] = []

@export_group("Elevación")
@export var elevation_frequency: float = 0.06
@export var deep_water_below: float = -0.4
@export var shallow_water_below: float = -0.25
@export var shore_below: float = -0.17
@export var rock_above: float = 0.42

@export_group("Humedad")
@export var moisture_frequency: float = 0.09
@export var forest_above: float = 0.15
@export var dirt_below: float = -0.35

@export_group("Terrenos por rol")
@export var deep_water: StringName = &"deep_water"
@export var shallow_water: StringName = &"shallow_water"
@export var shore: StringName = &"sand"
@export var rock: StringName = &"rock"
@export var forest: StringName = &"forest_floor"
@export var grass: StringName = &"grass"
@export var dirt: StringName = &"dirt"


## Genera una cuadrícula nueva. [param rng] solo se usa para derivar semillas de ruido.
func generate(rng: RandomNumberGenerator) -> WorldGrid:
	var grid := WorldGrid.new(width, height, cell_size, terrains)
	var elevation := _noise(rng.randi(), elevation_frequency)
	var moisture := _noise(rng.randi(), moisture_frequency)
	for y in height:
		for x in width:
			var e := elevation.get_noise_2d(x, y)
			var m := moisture.get_noise_2d(x, y)
			grid.set_terrain(Vector2i(x, y), _classify(e, m))
	_add_shores(grid)
	grid.generate_trees()
	return grid


## Deja siempre orilla entre el agua y la tierra firme (8 vecinos), así el
## borde de arena dibuja la espuma. La roca queda como acantilado.
func _add_shores(grid: WorldGrid) -> void:
	var to_shore: Array[Vector2i] = []
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var t := grid.get_terrain(cell)
			if t.is_water or t.id == shore or t.id == rock:
				continue
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if grid.is_water(cell + Vector2i(dx, dy)):
						to_shore.append(cell)
						break
				if not to_shore.is_empty() and to_shore[-1] == cell:
					break
	for cell in to_shore:
		grid.set_terrain(cell, shore)


func _classify(e: float, m: float) -> StringName:
	if e < deep_water_below:
		return deep_water
	if e < shallow_water_below:
		return shallow_water
	if e < shore_below:
		return shore
	if e > rock_above:
		return rock
	if m > forest_above:
		return forest
	if m < dirt_below:
		return dirt
	return grass


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = noise_seed & 0x7FFFFFFF
	n.frequency = frequency
	n.fractal_octaves = 3
	return n
