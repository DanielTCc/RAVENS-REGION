class_name UtilityBrain
extends RefCounted
## Decisor por utilidad genérico. No sabe nada del cuervo: evalúa las
## acciones de un [BrainDef] contra cualquier contexto que implemente
## get_input(input: StringName, param: StringName) -> float.


## Puntúa una acción. Usa el factor de compensación de Dave Mark para que
## las acciones con más consideraciones no queden penalizadas.
static func score_action(action: ActionDef, context) -> float:
	var total := action.weight
	var n := action.considerations.size()
	if n == 0:
		return total
	var mod := 1.0 - 1.0 / n
	for consideration in action.considerations:
		var v: float = consideration.score(context)
		v += (1.0 - v) * mod * v
		total *= v
		if total <= 0.0:
			return 0.0
	return total


## Elige la mejor acción. [param current] es el id de la acción en curso.
## Devuelve {"action": ActionDef|null, "score": float, "scores": {id: float}}.
static func choose(brain: BrainDef, context, current: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var best: ActionDef = null
	var best_score := -1.0
	var scores := {}
	for action in brain.actions:
		var s := score_action(action, context)
		if action.id == current:
			s *= action.momentum if action.momentum >= 0.0 else brain.momentum
		if brain.noise > 0.0:
			s += rng.randf() * brain.noise
		scores[action.id] = s
		if s > best_score:
			best_score = s
			best = action
	return {"action": best, "score": best_score, "scores": scores}
