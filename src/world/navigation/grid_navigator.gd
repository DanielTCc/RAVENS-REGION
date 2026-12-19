class_name GridNavigator
extends RefCounted
## Navegación A* sobre la [WorldGrid]. Devuelve caminos en unidades de mundo
## para que el movimiento siga siendo continuo. El costo de cada celda sale
## de [member TerrainDef.move_cost]; las celdas no transitables son sólidas.

var grid: WorldGrid
var _astar := AStarGrid2D.new()


func _init(world_grid: WorldGrid) -> void:
	grid = world_grid
	_astar.region = Rect2i(0, 0, grid.width, grid.height)
	_astar.cell_size = Vector2(grid.cell_size, grid.cell_size)
	_astar.offset = Vector2(grid.cell_size, grid.cell_size) * 0.5
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	refresh()


## Vuelve a leer el terreno (llamar si la cuadrícula cambia).
func refresh() -> void:
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			_astar.set_point_solid(cell, not grid.is_passable(cell))
			_astar.set_point_weight_scale(cell, grid.move_cost(cell))


## Vuelve a leer una sola celda (el jugador cambió su terreno).
func refresh_cell(cell: Vector2i) -> void:
	if not grid.in_bounds(cell):
		return
	_astar.set_point_solid(cell, not grid.is_passable(cell))
	_astar.set_point_weight_scale(cell, grid.move_cost(cell))


## Camino desde [param from] hasta [param to] como puntos de mundo, terminando
## exactamente en [param to]. Vacío si no hay camino. Si el destino no es
## transitable, llega a la celda transitable más cercana.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := grid.world_to_cell(from)
	var goal := grid.world_to_cell(to)
	if not grid.in_bounds(start) or not grid.in_bounds(goal):
		return PackedVector2Array()
	var ids := _astar.get_id_path(start, goal, true)
	var out := PackedVector2Array()
	if ids.is_empty():
		return out
	# El primer punto es la celda actual: se omite para no retroceder.
	for i in range(1, ids.size()):
		out.append(grid.cell_to_world(ids[i]))
	var reached: Vector2i = ids[ids.size() - 1]
	if reached == goal:
		if out.is_empty():
			out.append(to)
		else:
			out[out.size() - 1] = to
	return out
