class_name SpatialMemory
extends RefCounted
## Memoria espacial de un organismo: fuentes recordadas y regiones exploradas.
##
## Cada recuerdo guarda lo que se vio y cuándo. Su fiabilidad decae con la
## vida media de [member MemoryDef.half_life_ticks]; a medida que decae, la
## cantidad esperada se acerca a [member MemoryDef.prior_fill]. Los recuerdos
## poco fiables se olvidan. Lógica pura y persistible.

var def: MemoryDef
## source_id -> {source_id, kind, position, amount, capacity, seen_tick}
var entries: Dictionary = {}
## Región (Vector2i) -> último tick en que se vio.
var regions: Dictionary = {}


func _init(memory_def: MemoryDef = null) -> void:
	def = memory_def if memory_def != null else MemoryDef.new()


## Incorpora lo percibido en [param pos] con [param radius]. Los recuerdos
## dentro del radio que no se ven ya no existen y se borran.
## Devuelve {"discovered": [ids], "vanished": [ids]}.
func update_from_perception(observations: Array[Dictionary], pos: Vector2, radius: float, now: int) -> Dictionary:
	var discovered: Array[int] = []
	var vanished: Array[int] = []
	var seen := {}
	for obs in observations:
		seen[obs.source_id] = true
		if not entries.has(obs.source_id):
			discovered.append(obs.source_id)
		entries[obs.source_id] = {
			"source_id": obs.source_id,
			"kind": obs.kind,
			"position": obs.position,
			"amount": obs.amount,
			"capacity": obs.capacity,
			"seen_tick": now,
		}
	var r2 := radius * radius
	for id in entries.keys():
		if not seen.has(id) and entries[id].position.distance_squared_to(pos) <= r2:
			entries.erase(id)
			vanished.append(id)
	return {"discovered": discovered, "vanished": vanished}


## Fiabilidad [0, 1] de un recuerdo en [param now].
func reliability(entry: Dictionary, now: int) -> float:
	return _decay(now - int(entry.seen_tick), def.half_life_ticks)


## Fracción esperada de llenado: lo visto, mezclado con el supuesto a priori
## según la fiabilidad.
func expected_fill(entry: Dictionary, now: int) -> float:
	var seen_fill: float = entry.amount / maxf(entry.capacity, 0.001)
	return lerpf(def.prior_fill, seen_fill, reliability(entry, now))


## Olvida recuerdos poco fiables y los que exceden la capacidad.
## Devuelve los ids olvidados.
func forget(now: int) -> Array[int]:
	var out: Array[int] = []
	for id in entries.keys():
		if reliability(entries[id], now) < def.forget_below:
			entries.erase(id)
			out.append(id)
	while entries.size() > def.capacity:
		var worst := -1
		var worst_seen := 0x7FFFFFFFFFFFFFFF
		for id in entries:
			var s: int = entries[id].seen_tick
			if s < worst_seen or (s == worst_seen and id < worst):
				worst_seen = s
				worst = id
		entries.erase(worst)
		out.append(worst)
	return out


## Recuerdos que satisfacen [param kind].
func sources_of(kind: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in entries:
		if entries[id].kind == kind:
			out.append(entries[id])
	return out


## Mejor fuente recordada para [param kind] desde [param from]: maximiza
## llenado esperado / (1 + distancia / distance_scale). Ignora las que
## parecen tener menos de [param min_fill] (por defecto
## [member MemoryDef.min_expected_fill]). Devuelve
## {"entry", "score", "distance"} o {} si no recuerda ninguna útil.
func best_source(kind: StringName, from: Vector2, now: int, distance_scale: float = 160.0, min_fill: float = -1.0) -> Dictionary:
	if min_fill < 0.0:
		min_fill = def.min_expected_fill
	var best := {}
	var best_score := 0.0
	for entry in sources_of(kind):
		var fill := expected_fill(entry, now)
		if fill < min_fill or fill <= 0.0:
			continue
		var dist: float = from.distance_to(entry.position)
		var score := fill / (1.0 + dist / distance_scale)
		if score > best_score or (score == best_score and not best.is_empty() and entry.source_id < best.entry.source_id):
			best_score = score
			best = {"entry": entry, "score": score, "distance": dist}
	return best


# --- Exploración -----------------------------------------------------------

func region_of(pos: Vector2, cell_size: int) -> Vector2i:
	var size := float(def.region_size_cells * cell_size)
	return Vector2i(floori(pos.x / size), floori(pos.y / size))


## Marca como vistas las regiones cuyo centro cae en el radio (y la propia).
func mark_seen_area(pos: Vector2, radius: float, cell_size: int, now: int) -> void:
	var size := float(def.region_size_cells * cell_size)
	var center := region_of(pos, cell_size)
	regions[center] = now
	var span := ceili(radius / size)
	var r2 := radius * radius
	for y in range(center.y - span, center.y + span + 1):
		for x in range(center.x - span, center.x + span + 1):
			var mid := (Vector2(x, y) + Vector2(0.5, 0.5)) * size
			if mid.distance_squared_to(pos) <= r2:
				regions[Vector2i(x, y)] = now


## Novedad [0, 1] de la región que contiene [param pos]: 1 si nunca se vio.
func novelty(pos: Vector2, cell_size: int, now: int) -> float:
	var r := region_of(pos, cell_size)
	if not regions.has(r):
		return 1.0
	return 1.0 - _decay(now - int(regions[r]), def.region_half_life_ticks)


## Elige un destino de exploración entre puntos al azar: novedad alta y
## cercanía. [param candidates] son puntos válidos ya muestreados.
func pick_exploration_target(candidates: Array[Vector2], from: Vector2, cell_size: int, now: int, rng: RandomNumberGenerator) -> Vector2:
	var best := from
	var best_score := -1.0
	for p in candidates:
		var dist := from.distance_to(p)
		var score := novelty(p, cell_size, now) / (1.0 + dist / def.exploration_distance_scale)
		score += rng.randf() * 0.01  # desempate determinista
		if score > best_score:
			best_score = score
			best = p
	return best


static func _decay(elapsed: int, half_life: float) -> float:
	if half_life <= 0.0:
		return 0.0
	return pow(0.5, maxf(0.0, float(elapsed)) / half_life)


func to_dict() -> Dictionary:
	var src := []
	var ids := entries.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = entries[id]
		src.append({
			"source_id": e.source_id, "kind": String(e.kind),
			"x": e.position.x, "y": e.position.y,
			"amount": e.amount, "capacity": e.capacity, "seen_tick": e.seen_tick,
		})
	var reg := []
	for r in regions:
		reg.append([r.x, r.y, regions[r]])
	reg.sort()
	return {"sources": src, "regions": reg}


func load_dict(data: Dictionary) -> void:
	entries.clear()
	regions.clear()
	for e in data.get("sources", []):
		entries[int(e.source_id)] = {
			"source_id": int(e.source_id),
			"kind": StringName(e.kind),
			"position": Vector2(float(e.x), float(e.y)),
			"amount": float(e.amount),
			"capacity": float(e.capacity),
			"seen_tick": int(e.seen_tick),
		}
	for r in data.get("regions", []):
		regions[Vector2i(int(r[0]), int(r[1]))] = int(r[2])
