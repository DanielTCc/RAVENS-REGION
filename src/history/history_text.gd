class_name HistoryText
extends RefCounted
## Traduce los eventos de la simulación a frases en español para la historia
## de cada cuervo o animal. Es solo presentación: no cambia el estado del mundo.

const NEED_NAMES := {"hunger": "hambre", "thirst": "sed", "energy": "agotamiento", "lightning": "un rayo"}
const KIND_NAMES := {"hunger": "comida", "thirst": "agua", "energy": "descanso"}
const INTENT_NAMES := {
	"seek_hunger": "buscar comida",
	"seek_thirst": "buscar agua",
	"rest": "descansar",
	"sleep": "dormir",
	"explore": "explorar",
	"idle": "quedarse quieto",
	"graze": "pastar",
	"peck": "picotear semillas",
	"drink": "ir a beber",
	"ruminate": "rumiar",
	"follow_herd": "volver con su manada",
	"go_home": "volver al gallinero",
	"gallop": "galopar",
	"": "nada",
}
## Eventos que cuentan la vida del cuervo sin el detalle de cada decisión.
const IMPORTANT := ["crow_born", "crow_died", "animal_born", "animal_died", "remains_gone", "player_spawned",
		"source_discovered", "found_empty_source", "fed", "source_forgotten"]
## Eventos que se destacan en la historia (nacimiento, muerte, fin del cuerpo).
const LIFE_EVENTS := ["crow_born", "crow_died", "animal_born", "animal_died", "remains_gone"]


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
		"crow_born", "animal_born":
			return "Nació %s." % e.get("name", "un cuervo")
		"crow_died", "animal_died":
			return "Murió de %s a los %s." % [need_name(e.cause), age_text(int(e.age_ticks))]
		"player_spawned":
			return "Lo soltaste en el mundo."
		"remains_gone":
			return "Su cuerpo terminó de descomponerse."
		"source_discovered":
			return "Descubrió %s." % _source_phrase(eco, int(e.source), String(e.kind))
		"source_forgotten":
			return "Olvidó dónde estaba %s." % _source_phrase(eco, int(e.source), "")
		"found_empty_source":
			return "Llegó a %s y la encontró vacía." % _source_phrase(eco, int(e.source), String(e.get("kind", "")))
		"fed":
			if e.get("pasture", false):
				var who := eco.get_organism(int(e.get("crow", -1)))
				var graze_verb: String = who.def.graze_verb if who is AnimalState else "Pastó"
				return "%s (+%d, quedó en %d)." % [graze_verb, int(e.gain), int(e.value)]
			if int(e.get("source", -1)) == AnimalState.WATER_BODY:
				return "Bebió en la orilla (+%d, quedó en %d)." % [int(e.gain), int(e.value)]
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


## Estado del cuerpo según cuánto se descompuso.
static func remains_text(decomposition: float) -> String:
	if decomposition >= 1.0:
		return "ya no quedan restos"
	if decomposition < 0.25:
		return "cuerpo reciente"
	if decomposition < 0.5:
		return "cuerpo en descomposición"
	if decomposition < 0.75:
		return "quedan restos"
	return "solo quedan huesos"


## Resumen de la vida del cuervo o animal.
static func summary(crow: CrowState) -> String:
	var st := crow.stats
	var state := "Vivo" if crow.alive else "Murió de %s (%s)" % [need_name(crow.death_cause), remains_text(crow.decomposition)]
	if crow is AnimalState:
		state = "%s · %s" % [crow.def.display_name, state]
	return "%s · edad %s · comió %d veces, bebió %d · descubrió %d fuentes · %d veces encontró una vacía · recorrió %d casillas" % [
		state, age_text(crow.age_ticks), st.meals, st.drinks, st.discovered, st.found_empty, int(st.distance / 16.0)]
