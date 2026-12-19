class_name WorldGrid
extends RefCounted
## Cuadrícula lógica invisible del mundo. El movimiento es continuo, pero el
## terreno, la navegación y la distribución espacial se resuelven por celdas.
## Lógica pura: no depende de nodos.

var width: int = 0
var height: int = 0
var cell_size: int = 16
var terrains: Array[TerrainDef] = []
## Índice en [member terrains] por celda, fila por fila.
var cells: PackedByteArray = PackedByteArray()

var _index_by_id: Dictionary = {}  # StringName -> int


func _init(w: int = 0, h: int = 0, size: int = 16, terrain_defs: Array[TerrainDef] = []) -> void:
	width = w
	height = h
	cell_size = size
	terrains = terrain_defs
	for i in terrains.size():
		_index_by_id[terrains[i].id] = i
	cells.resize(width * height)
	cells.fill(0)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func get_terrain(cell: Vector2i) -> TerrainDef:
	if not in_bounds(cell) or terrains.is_empty():
		return null
	return terrains[cells[cell.y * width + cell.x]]


func set_terrain(cell: Vector2i, terrain_id: StringName) -> void:
	if in_bounds(cell) and _index_by_id.has(terrain_id):
		cells[cell.y * width + cell.x] = _index_by_id[terrain_id]


func is_passable(cell: Vector2i) -> bool:
	var t := get_terrain(cell)
	return t != null and t.passable


func move_cost(cell: Vector2i) -> float:
	var t := get_terrain(cell)
	return t.move_cost if t != null else 1.0


## True si la celda es agua (nadie duerme ahí).
func is_water(cell: Vector2i) -> bool:
	var t := get_terrain(cell)
	return t != null and t.is_water


## True si la celda tiene un árbol. Es estable por celda y no usa el RNG de la
## simulación, así la vista y la lógica ven los mismos árboles.
func has_tree(cell: Vector2i) -> bool:
	var t := get_terrain(cell)
	if t == null or t.tree_one_in <= 0 or not t.passable:
		return false
	return absi((cell.x * 92837111) ^ (cell.y * 689287499)) % t.tree_one_in == 0


## Celda más cercana a [param pos] (dentro de [param radius]) que cumple
## [param accept], o Vector2i(-1, -1) si no hay ninguna.
func nearest_cell(pos: Vector2, radius: float, accept: Callable) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for cell in cells_in_radius(pos, radius):
		if not accept.call(cell):
			continue
		var d := cell_to_world(cell).distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = cell
	return best


func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / cell_size), floori(pos.y / cell_size))


## Centro de la celda en unidades de mundo.
func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * cell_size, (cell.y + 0.5) * cell_size)


func world_size() -> Vector2:
	return Vector2(width * cell_size, height * cell_size)


func bounds() -> Rect2:
	return Rect2(Vector2.ZERO, world_size())


## Todas las celdas cuyo terreno está en [param terrain_ids], en orden de fila.
func cells_with_terrain(terrain_ids: Array) -> Array[Vector2i]:
	var wanted := {}
	for tid in terrain_ids:
		if _index_by_id.has(StringName(tid)):
			wanted[_index_by_id[StringName(tid)]] = true
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			if wanted.has(cells[y * width + x]):
				out.append(Vector2i(x, y))
	return out


## Grupos conectados (4 vecinos) de celdas con terreno en [param terrain_ids],
## cada uno en orden de fila. Sirve para lagos, bosques, etc.
func terrain_bodies(terrain_ids: Array) -> Array[Array]:
	var cells_of := cells_with_terrain(terrain_ids)
	var member := {}
	for c in cells_of:
		member[c] = true
	var seen := {}
	var out: Array[Array] = []
	for start in cells_of:
		if seen.has(start):
			continue
		var body: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		seen[start] = true
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			body.append(c)
			for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				var n: Vector2i = c + d
				if member.has(n) and not seen.has(n):
					seen[n] = true
					queue.append(n)
		body.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
		out.append(body)
	return out


func passable_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			if is_passable(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


## Celdas cuyo centro está a distancia <= [param radius] de [param pos].
func cells_in_radius(pos: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r_cells := ceili(radius / cell_size)
	var c := world_to_cell(pos)
	var r2 := radius * radius
	for y in range(c.y - r_cells, c.y + r_cells + 1):
		for x in range(c.x - r_cells, c.x + r_cells + 1):
			var cell := Vector2i(x, y)
			if in_bounds(cell) and cell_to_world(cell).distance_squared_to(pos) <= r2:
				out.append(cell)
	return out


func to_dict() -> Dictionary:
	var ids: Array[String] = []
	for t in terrains:
		ids.append(String(t.id))
	return {
		"width": width,
		"height": height,
		"cell_size": cell_size,
		"terrain_ids": ids,
		"cells": Marshalls.raw_to_base64(cells),
	}


## Restaura las celdas guardadas. Los TerrainDef deben venir de los datos.
func load_dict(data: Dictionary) -> void:
	width = int(data.get("width", width))
	height = int(data.get("height", height))
	cell_size = int(data.get("cell_size", cell_size))
	var saved_ids: Array = data.get("terrain_ids", [])
	var raw := Marshalls.base64_to_raw(String(data.get("cells", "")))
	cells.resize(width * height)
	for i in cells.size():
		var saved_index := raw[i] if i < raw.size() else 0
		var tid := StringName(saved_ids[saved_index]) if saved_index < saved_ids.size() else &""
		cells[i] = _index_by_id.get(tid, 0)
