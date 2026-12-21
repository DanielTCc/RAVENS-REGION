class_name CrowKnowledge
extends RefCounted
## Lo que un cuervo aprendió haciendo cosas con el mundo, y los lugares que
## le sirven para eso: robles donde caen nueces, rocas donde partirlas y los
## escondites de comida (los suyos y los ajenos que vio enterrar).
##
## Cada técnica guarda cuántas veces la probó, cuántas le salió bien y un
## valor aprendido (promedio móvil de lo que rindió, de 0 a 1). Al elegir cómo
## hacer algo, compara esos valores con un poco de curiosidad por lo que
## probó poco: así al principio prueba de todo y con el tiempo se queda con lo
## que le funciona. Lógica pura y persistible.

## Abrir una nuez.
const NUT_PECK := &"nut_peck"
const NUT_DROP_ROCK := &"nut_drop_rock"
const NUT_DROP_GROUND := &"nut_drop_ground"
## Sacar larvas de la corteza.
const GRUB_BEAK := &"grub_beak"
const GRUB_TWIG := &"grub_twig"
## Esconder comida: con otro cuervo mirando o a escondidas. El valor es la
## fracción de escondites que después encontró intactos.
const CACHE_WATCHED := &"cache_watched"
const CACHE_ALONE := &"cache_alone"

const GROUPS := {
	&"open_nut": [NUT_PECK, NUT_DROP_ROCK, NUT_DROP_GROUND],
	&"grubs": [GRUB_BEAK, GRUB_TWIG],
	&"cache": [CACHE_WATCHED, CACHE_ALONE],
}
## Ticks que no vuelve a un árbol sin larvas o a un roble sin nueces.
const RECHECK_TICKS := SimTime.TICKS_PER_DAY
## Lugares que recuerda de cada tipo.
const MAX_PLACES := 16

var def: InteractionsDef
## id -> {tries, successes, value, last}
var techniques: Dictionary = {}
## Técnicas que ya domina: id -> tick en que lo aprendió.
var learned: Dictionary = {}
## Escondites: id del objeto -> {position, own, watched, tick}
var caches: Dictionary = {}
## Robles donde vio nueces: celda -> tick.
var nut_trees: Dictionary = {}
## Rocas: celda transitable junto a una roca -> posición de la roca.
var rocks: Dictionary = {}
## Árboles revisados sin larvas, o robles sin nueces: celda -> tick.
var checked: Dictionary = {}


func _init(interactions_def: InteractionsDef = null) -> void:
	def = interactions_def if interactions_def != null else InteractionsDef.new()


# --- Técnicas ------------------------------------------------------------------

func tries(id: StringName) -> int:
	return int(techniques[id].tries) if techniques.has(id) else 0


func successes(id: StringName) -> int:
	return int(techniques[id].successes) if techniques.has(id) else 0


## Valor aprendido [0, 1]; si nunca la probó, lo que espera por curiosidad.
func value(id: StringName) -> float:
	return float(techniques[id].value) if techniques.has(id) else def.untried_value


## Elige entre [param options] la de mayor valor más curiosidad. [param rng]
## desempata y agrega un poco de variedad (determinista por semilla).
func choose(options: Array, rng: RandomNumberGenerator) -> StringName:
	var best: StringName = &""
	var best_score := -INF
	for id in options:
		var s := value(id) + def.curiosity_bonus / sqrt(1.0 + tries(id)) + rng.randf() * 0.03
		if s > best_score:
			best_score = s
			best = id
	return best


## Anota el resultado de usar [param id]: [param outcome] de 0 (no sirvió) a
## 1 (excelente). Devuelve true si con esto la técnica quedó aprendida.
func record(id: StringName, outcome: float, success: bool, tick: int) -> bool:
	var t: Dictionary = techniques.get(id, {"tries": 0, "successes": 0, "value": def.untried_value, "last": tick})
	outcome = clampf(outcome, 0.0, 1.0)
	if int(t.tries) == 0:
		t.value = lerpf(def.untried_value, outcome, maxf(def.learning_rate, 0.5))
	else:
		t.value = lerpf(float(t.value), outcome, def.learning_rate)
	t.tries = int(t.tries) + 1
	if success:
		t.successes = int(t.successes) + 1
	t.last = tick
	techniques[id] = t
	return _check_learned(id, tick)


## Técnica preferida de un grupo (la de mayor valor entre las probadas), o "".
func preferred(group: StringName) -> StringName:
	var best: StringName = &""
	var best_v := -1.0
	for id in GROUPS.get(group, []):
		if tries(id) > 0 and value(id) > best_v:
			best_v = value(id)
			best = id
	return best


## Lo que espera rendir con lo mejor que sabe de un grupo [0, 1]. Sin
## experiencia, lo que espera por curiosidad.
func expected(group: StringName) -> float:
	var best := -1.0
	for id in GROUPS.get(group, []):
		if tries(id) > 0:
			best = maxf(best, value(id))
	return best if best >= 0.0 else def.untried_value


func _check_learned(id: StringName, tick: int) -> bool:
	if learned.has(id) or id == CACHE_WATCHED or tries(id) < def.learned_after_tries:
		return false
	if float(successes(id)) / tries(id) < 0.5:
		return false
	var group := group_of(id)
	if preferred(group) != id:
		return false
	if id == CACHE_ALONE:
		# Solo es una lección si antes perdió algo escondiendo a la vista.
		if tries(CACHE_WATCHED) == 0 or value(CACHE_ALONE) < value(CACHE_WATCHED) + 0.2:
			return false
	learned[id] = tick
	return true


static func group_of(id: StringName) -> StringName:
	for g in GROUPS:
		if GROUPS[g].has(id):
			return g
	return &""


## True si aprendió que esconder comida a la vista de otros termina mal.
func is_wary() -> bool:
	return tries(CACHE_WATCHED) > 0 and value(CACHE_WATCHED) < value(CACHE_ALONE) - 0.15


# --- Escondites ----------------------------------------------------------------

func add_cache(item_id: int, pos: Vector2, own: bool, watched: bool, tick: int) -> void:
	caches[item_id] = {"position": pos, "own": own, "watched": watched, "tick": tick}
	var limit := def.max_caches if own else def.max_spotted_caches
	var same := caches.keys().filter(func(k): return bool(caches[k].own) == own)
	while same.size() > limit:
		var oldest: int = same[0]
		for k in same:
			if int(caches[k].tick) < int(caches[oldest].tick):
				oldest = k
		caches.erase(oldest)
		same.erase(oldest)


func own_caches() -> Array:
	return caches.keys().filter(func(k): return bool(caches[k].own))


func spotted_caches() -> Array:
	return caches.keys().filter(func(k): return not bool(caches[k].own))


# --- Lugares -------------------------------------------------------------------

## Anota un lugar. Si ya recuerda demasiados, olvida el más lejano a este
## (no depende del orden en que los anotó: igual tras cargar la partida).
func note_place(places: Dictionary, cell: Vector2i, data) -> void:
	places[cell] = data
	if places.size() > MAX_PLACES:
		var far := cell
		var far_d := -1
		for c in places:
			var d: int = (c - cell).length_squared()
			if d > far_d or (d == far_d and (c.y < far.y or (c.y == far.y and c.x < far.x))):
				far_d = d
				far = c
		places.erase(far)


func recently_checked(cell: Vector2i, now: int) -> bool:
	return checked.has(cell) and now - int(checked[cell]) < RECHECK_TICKS


func mark_checked(cell: Vector2i, now: int) -> void:
	checked[cell] = now
	for c in checked.keys():
		if now - int(checked[c]) >= RECHECK_TICKS:
			checked.erase(c)


## Celda (de [param places]) más cercana a [param from] dentro de
## [param radius] que no revisó hace poco, o Vector2i(-1, -1).
func nearest_place(places: Dictionary, from: Vector2, radius: float, cell_size: int, now: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := radius * radius
	for cell in places:
		if recently_checked(cell, now):
			continue
		var p := (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size
		var d := p.distance_squared_to(from)
		if d < best_d or (d == best_d and best.x >= 0 and (cell.y < best.y or (cell.y == best.y and cell.x < best.x))) \
				or (d == best_d and best.x < 0):
			best_d = d
			best = cell
	return best


# --- Persistencia --------------------------------------------------------------

func to_dict() -> Dictionary:
	var tech := []
	var ids := techniques.keys()
	ids.sort()
	for id in ids:
		var t: Dictionary = techniques[id]
		tech.append({"id": String(id), "tries": t.tries, "successes": t.successes, "value": t.value, "last": t.last})
	var learn := []
	for id in learned:
		learn.append([String(id), learned[id]])
	learn.sort()
	var cache_list := []
	var cache_ids := caches.keys()
	cache_ids.sort()
	for k in cache_ids:
		var c: Dictionary = caches[k]
		cache_list.append({"item": k, "x": c.position.x, "y": c.position.y, "own": c.own, "watched": c.watched, "tick": c.tick})
	return {
		"techniques": tech,
		"learned": learn,
		"caches": cache_list,
		"nut_trees": _cells(nut_trees),
		"checked": _cells(checked),
		"rocks": _rocks_to_array(),
	}


func load_dict(data: Dictionary) -> void:
	techniques.clear()
	learned.clear()
	caches.clear()
	for t in data.get("techniques", []):
		techniques[StringName(t.id)] = {"tries": int(t.tries), "successes": int(t.successes),
				"value": float(t.value), "last": int(t.last)}
	for l in data.get("learned", []):
		learned[StringName(l[0])] = int(l[1])
	for c in data.get("caches", []):
		caches[int(c.item)] = {"position": Vector2(float(c.x), float(c.y)), "own": bool(c.own),
				"watched": bool(c.watched), "tick": int(c.tick)}
	nut_trees = _from_cells(data.get("nut_trees", []))
	checked = _from_cells(data.get("checked", []))
	rocks.clear()
	var r: Array = data.get("rocks", [])
	for i in range(0, r.size() - 3, 4):
		rocks[Vector2i(int(r[i]), int(r[i + 1]))] = Vector2(float(r[i + 2]), float(r[i + 3]))


static func _cells(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var out := []
	for c in keys:
		out.append_array([c.x, c.y, d[c]])
	return out


static func _from_cells(a: Array) -> Dictionary:
	var out := {}
	for i in range(0, a.size() - 2, 3):
		out[Vector2i(int(a[i]), int(a[i + 1]))] = int(a[i + 2])
	return out


func _rocks_to_array() -> Array:
	var keys := rocks.keys()
	keys.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var out := []
	for c in keys:
		out.append_array([c.x, c.y, rocks[c].x, rocks[c].y])
	return out
