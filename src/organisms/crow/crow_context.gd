class_name CrowContext
extends RefCounted
## Entradas normalizadas [0, 1] que el decisor por utilidad puede leer de un
## cuervo. Todas salen de lo que el cuervo siente, ve o recuerda.
##
##   need            param=necesidad  carencia: 1 - valor / máximo
##   need_drive      param=necesidad  la mayor entre la carencia actual y la
##                                    prevista al amanecer (si la noche está
##                                    cerca: anticipa); mientras consume para
##                                    esa necesidad no baja de consume_commitment
##                                    hasta saciarse
##   need_forecast   param=necesidad  carencia prevista al próximo amanecer si
##                                    faltan menos de forecast_hours para la
##                                    noche o ya es de noche; si no, la actual
##   max_need        -                la mayor carencia entre todas
##   is_night        -                1 de noche, 0 de día
##   known_source    param=necesidad  atractivo de la mejor fuente recordada
##                                    (llenado esperado / distancia), 0 si ninguna
##   has_known_source param=necesidad 1 si recuerda alguna fuente útil
##   unexplored      -                fracción del mapa poco vista
##   current_intent  param=acción     1 si es la intención actual
##   nuts_known      param=own|""     qué tan a mano tiene una nuez (con own
##                                    cuenta sus escondites y los ajenos vistos)
##   bark_known      -                1 si ve un árbol que no revisó hace poco
##   skill           param=grupo      lo que espera rendir con lo mejor que
##                                    aprendió (open_nut, grubs, cache)
##   cache_drive     -                ganas de guardar comida para después
##   carrying        param=objeto     1 si lleva eso en el pico
##   constant        -                siempre 1

var crow: CrowState
var world
var tick: int


func _init(crow_state: CrowState, world_state, tick_index: int) -> void:
	crow = crow_state
	world = world_state
	tick = tick_index


## Valores ya calculados en esta decisión (varias acciones leen las mismas entradas).
var _memo := {}


func get_input(input: StringName, param: StringName) -> float:
	var key := String(input) + ":" + String(param)
	if _memo.has(key):
		return _memo[key]
	var v := _raw_input(input, param)
	_memo[key] = v
	return v


## Calcula una entrada. Los contextos de otras especies la amplían.
func _raw_input(input: StringName, param: StringName) -> float:
	match input:
		&"need":
			return _deficit(param)
		&"need_drive":
			var d := maxf(_deficit(param), _forecast(param))
			if crow.action == CrowState.Action.CONSUMING and crow.behavior_param == param \
					and not crow.needs.is_satisfied(param):
				d = maxf(d, crow.def.consume_commitment)
			return d
		&"need_forecast":
			return _forecast(param)
		&"max_need":
			var m := 0.0
			for id in crow.needs.defs:
				m = maxf(m, _deficit(id))
			return m
		&"is_night":
			return 1.0 if SimTime.is_night(tick) else 0.0
		&"known_source":
			var best := _best(param)
			return clampf(best.score, 0.0, 1.0) if not best.is_empty() else 0.0
		&"has_known_source":
			return 0.0 if _best(param).is_empty() else 1.0
		&"unexplored":
			return _unexplored()
		&"current_intent":
			return 1.0 if crow.intent == param else 0.0
		&"constant":
			return 1.0
		&"nuts_known":
			return CrowInteractions.nuts_known(crow, world, tick, param == &"own")
		&"bark_known":
			return CrowInteractions.bark_known(crow, tick)
		&"skill":
			return crow.knowledge.expected(param) if crow.def.interactions != null else 0.0
		&"cache_drive":
			return CrowInteractions.cache_drive(crow, tick)
		&"carrying":
			return 1.0 if crow.carrying == param else 0.0
	push_warning("CrowContext: entrada desconocida '%s'" % input)
	return 0.0


func _deficit(need: StringName) -> float:
	if not crow.needs.defs.has(need):
		return 0.0
	return 1.0 - crow.needs.get_value(need) / crow.needs.defs[need].max_value


## Hora del amanecer y anticipación (horas antes de la noche) para need_forecast.
const DAWN_HOUR := 6
const DUSK_HOUR := 20


func _forecast(need: StringName) -> float:
	if not crow.needs.defs.has(need):
		return 0.0
	var hours_ahead: float = crow.def.forecast_hours
	var hour := SimTime.day_fraction(tick) * 24.0
	if hour < DAWN_HOUR or hour >= DUSK_HOUR - hours_ahead:
		var until_dawn := fposmod(DAWN_HOUR - hour, 24.0)
		var ticks := until_dawn * SimTime.TICKS_PER_HOUR
		var n: NeedDef = crow.needs.defs[need]
		var projected := crow.needs.get_value(need) - n.decay_per_tick * ticks
		return clampf(1.0 - projected / n.max_value, 0.0, 1.0)
	return _deficit(need)


func _best(need: StringName) -> Dictionary:
	var scale: float = crow.def.memory.exploration_distance_scale if crow.def.memory else 160.0
	return crow.memory.best_source(need, crow.position, tick, scale)


## 1 - promedio de "frescura" de las regiones del mapa. Sin cuadrícula, 0.5.
## Las especies que deciden cada varios ticks lo recalculan cada 30 (cambia lento).
func _unexplored() -> float:
	if crow.def.decide_interval_ticks > 1:
		@warning_ignore("integer_division")
		var bucket := tick / 30
		if crow.unexplored_tick != bucket:
			crow.unexplored_cache = _compute_unexplored()
			crow.unexplored_tick = bucket
		return crow.unexplored_cache
	return _compute_unexplored()


func _compute_unexplored() -> float:
	if world.grid == null:
		return 0.5
	var mem := crow.memory
	var size: int = mem.def.region_size_cells
	var cols := ceili(float(world.grid.width) / size)
	var rows := ceili(float(world.grid.height) / size)
	var total := cols * rows
	if total <= 0:
		return 0.0
	var fresh := 0.0
	for r in mem.regions:
		if r.x >= 0 and r.y >= 0 and r.x < cols and r.y < rows:
			fresh += 1.0 - mem.novelty((Vector2(r) + Vector2(0.5, 0.5)) * size * world.grid.cell_size, world.grid.cell_size, tick)
	return clampf(1.0 - fresh / total, 0.0, 1.0)
