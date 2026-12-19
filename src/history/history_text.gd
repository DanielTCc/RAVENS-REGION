class_name HistoryText
extends RefCounted
## Traduce los eventos de la simulación a frases en español para la historia
## de cada cuervo. Es solo presentación: no cambia el estado del mundo.

const NEED_NAMES := {"hunger": "hambre", "thirst": "sed", "energy": "agotamiento"}
const KIND_NAMES := {"hunger": "comida", "thirst": "agua", "energy": "descanso"}
const INTENT_NAMES := {
	"seek_hunger": "buscar comida",
	"seek_thirst": "buscar agua",
	"rest": "descansar",
	"sleep": "dormir",
	"explore": "explorar",
	"idle": "quedarse quieto",
	"": "nada",
}
## Eventos que cuentan la vida del cuervo sin el detalle de cada decisión.
const IMPORTANT := ["crow_born", "crow_died", "source_discovered", "found_empty_source", "fed", "source_forgotten"]


static func need_name(id) -> String:
	return NEED_NAMES.get(String(id), String(id))


static func intent_name(id) -> String:
	return INTENT_NAMES.get(String(id), String(id))


## Eventos del cuervo [param crow_id], en orden. Con [param important_only]
## se omiten las decisiones.
static func events_for(eco: EcosystemState, crow_id: int, important_only: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in eco.events:
		if int(e.get("crow", -1)) != crow_id:
			continue
		if important_only and not IMPORTANT.has(e.type):
			continue
		out.append(e)
	return out


## Frase en español para un evento, o "" si no se muestra.
static func describe(e: Dictionary, eco: EcosystemState) -> String:
	match e.type:
		"crow_born":
			return "Nació %s." % e.get("name", "un cuervo")
		"crow_died":
			return "Murió de %s a los %s." % [need_name(e.cause), age_text(int(e.age_ticks))]
		"source_discovered":
			return "Descubrió %s." % _source_phrase(eco, int(e.source), String(e.kind))
		"source_forgotten":
			return "Olvidó dónde estaba %s." % _source_phrase(eco, int(e.source), "")
		"found_empty_source":
			return "Llegó a %s y la encontró vacía." % _source_phrase(eco, int(e.source), String(e.get("kind", "")))
		"fed":
			var verb := "Bebió" if e.need == "thirst" else "Comió"
			return "%s en %s (+%d, quedó en %d)." % [verb, _source_phrase(eco, int(e.source), ""), int(e.gain), int(e.value)]
		"decision":
			return "Decidió %s." % intent_name(e.intent)
	return ""


static func _source_phrase(eco: EcosystemState, source_id: int, kind: String) -> String:
	var src := eco.get_source(source_id)
	if src != null:
		var name := src.def.display_name if src.def.display_name != "" else String(src.def.id)
		return "%s #%d" % [name.to_lower(), source_id]
	if kind != "":
		return "una fuente de %s (#%d)" % [KIND_NAMES.get(kind, kind), source_id]
	return "la fuente #%d" % source_id


## Duración en días y horas a partir de ticks.
static func age_text(ticks: int) -> String:
	@warning_ignore("integer_division")
	var days := ticks / SimTime.TICKS_PER_DAY
	@warning_ignore("integer_division")
	var hours := (ticks % SimTime.TICKS_PER_DAY) / SimTime.TICKS_PER_HOUR
	if days == 0:
		return "%d h" % hours
	return "%d %s y %d h" % [days, "día" if days == 1 else "días", hours]


## Resumen de la vida del cuervo.
static func summary(crow: CrowState) -> String:
	var st := crow.stats
	var state := "Vivo" if crow.alive else "Murió de %s" % need_name(crow.death_cause)
	return "%s · edad %s · comió %d veces, bebió %d · descubrió %d fuentes · %d veces encontró una vacía · recorrió %d casillas" % [
		state, age_text(crow.age_ticks), st.meals, st.drinks, st.discovered, st.found_empty, int(st.distance / 16.0)]
