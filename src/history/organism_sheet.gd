class_name OrganismSheet
extends RefCounted
## Ficha de un cuervo o animal para la interfaz: estado, necesidades, qué
## piensa hacer y lo que sabe del mundo (memoria). Solo lee; texto en BBCode.

const KIND_PLACE := {"hunger": "comida", "thirst": "agua"}
const MAX_MEMORIES := 8


static func _cells(d: float) -> int:
	return int(round(d / 16.0))


static func _need_color(ratio: float) -> String:
	if ratio < 0.25:
		return "#e07060"
	if ratio < 0.5:
		return "#e0c070"
	return "#90d080"


## Edad o tiempo transcurrido en texto corto.
static func _ago(ticks: int) -> String:
	if ticks < SimTime.TICKS_PER_HOUR:
		return "recién"
	return "hace %s" % HistoryText.age_text(ticks)


static func title(o: CrowState) -> String:
	var species: String = o.def.display_name if o.def.display_name != "" else "Cuervo"
	if o.name.begins_with(species):
		return o.name
	return "%s (%s)" % [o.name, species.to_lower()]


static func text(o: CrowState, eco: EcosystemState, action_label: String = "") -> String:
	var tick := eco.current_tick
	var out: PackedStringArray = []
	if o.alive:
		var doing := HistoryText.intent_name(o.intent)
		if action_label != "":
			doing += " (%s)" % action_label
		out.append("[color=#e0c070]Vivo[/color] · edad %s · %s" % [HistoryText.age_text(o.age_ticks), doing])
	else:
		out.append("[color=#e07060]Murió de %s[/color] · %s · %s" % [HistoryText.need_name(o.death_cause),
				SimTime.format(o.death_tick), HistoryText.remains_text(o.decomposition)])
	# Necesidades
	var needs: PackedStringArray = []
	for id in o.needs.defs:
		var n: NeedDef = o.needs.defs[id]
		var v := o.needs.get_value(id)
		var name: String = {"hunger": "Hambre", "thirst": "Sed", "energy": "Energía"}.get(String(id), String(id))
		needs.append("%s [color=%s]%d[/color]" % [name, _need_color(v / n.max_value), int(v)])
	out.append(" · ".join(needs) + "  [color=#8a8a80](100 = satisfecho)[/color]")
	var st := o.stats
	out.append("Comió %d veces · bebió %d · descubrió %d fuentes · recorrió %d casillas" % [
			st.meals, st.drinks, st.discovered, int(st.distance / 16.0)])
	# Qué piensa
	if o.alive and not o.last_scores.is_empty():
		var ids := o.last_scores.keys()
		ids.sort_custom(func(a, b): return o.last_scores[a] > o.last_scores[b])
		var parts: PackedStringArray = []
		for id in ids.slice(0, 4):
			parts.append("%s %d %%" % [HistoryText.intent_name(id), int(clampf(o.last_scores[id], 0.0, 1.0) * 100.0)])
		out.append("")
		out.append("[b]Lo que piensa[/b]")
		out.append(" · ".join(parts))
	# Lo que sabe
	out.append("")
	out.append("[b]Lo que sabe[/b]")
	var known := o.memory.entries.values()
	known.sort_custom(func(a, b): return o.memory.reliability(a, tick) > o.memory.reliability(b, tick))
	if known.is_empty():
		out.append("No recuerda ninguna fuente.")
	else:
		out.append("Recuerda %d %s:" % [known.size(), "fuente" if known.size() == 1 else "fuentes"])
		for e in known.slice(0, MAX_MEMORIES):
			var src := eco.get_source(int(e.source_id))
			var label: String = KIND_PLACE.get(String(e.kind), String(e.kind))
			if src != null and src.def.display_name != "":
				label = src.def.display_name.to_lower()
			out.append("  • %s #%d, a %d casillas, vista %s · fiable %d %% · espera %d %% llena" % [
					label, e.source_id, _cells(o.position.distance_to(e.position)), _ago(tick - int(e.seen_tick)),
					int(o.memory.reliability(e, tick) * 100.0), int(o.memory.expected_fill(e, tick) * 100.0)])
		if known.size() > MAX_MEMORIES:
			out.append("  … y %d más." % (known.size() - MAX_MEMORIES))
	if eco.grid != null:
		var seen := 1.0 - CrowContext.new(o, eco, tick)._compute_unexplored()
		out.append("Conoce bien el %d %% del mapa." % int(seen * 100.0))
	if o.def.interactions != null:
		out.append_array(_learned_lines(o))
	var spot := "en un árbol" if o.def.sleep_spot == &"tree" else "en tierra firme"
	out.append("Duerme %s, nunca en el agua." % spot)
	if o is AnimalState:
		var a := o as AnimalState
		var ad := a.def as AnimalDef
		if ad.home_radius > 0.0:
			out.append("Su gallinero está a %d casillas." % _cells(a.position.distance_to(a.home)))
		if a.last_water != Vector2.INF:
			out.append("Recuerda agua a %d casillas." % _cells(a.position.distance_to(a.last_water)))
		if ad.herd_radius > 0.0 and a.alive:
			var mates := 0
			var r2 := ad.herd_sense_radius * ad.herd_sense_radius
			for other in eco.animals:
				if other != a and other.alive and other.def == a.def and other.position.distance_squared_to(a.position) <= r2:
					mates += 1
			out.append("Ve a %d de su manada." % mates if mates > 0 else "No ve a nadie de su manada.")
		if not ad.graze_terrains.is_empty() and a.alive:
			out.append("Pasto donde está: %d %%." % int(a.pasture_here(eco) * 100.0))
	return "\n".join(out)


## Lo que aprendió usando objetos: técnicas probadas, escondites y lugares.
static func _learned_lines(o: CrowState) -> PackedStringArray:
	var out: PackedStringArray = []
	var k := o.knowledge
	out.append("")
	out.append("[b]Lo que aprendió[/b]")
	if o.carrying != &"":
		out.append("Lleva %s en el pico." % ("una nuez" if o.carrying == WorldItem.NUT else "una ramita"))
	var any := false
	for group in CrowKnowledge.GROUPS:
		for id in CrowKnowledge.GROUPS[group]:
			if k.tries(id) == 0:
				continue
			any = true
			var star := " [color=#e0c070]★ lo domina[/color]" if k.learned.has(id) else ""
			out.append("  • %s: %d %s, %d %% le salió bien · rinde %d %%%s" % [
					HistoryText.TECHNIQUE_NAMES.get(String(id), String(id)), k.tries(id),
					"intento" if k.tries(id) == 1 else "intentos",
					int(100.0 * k.successes(id) / k.tries(id)), int(k.value(id) * 100.0), star])
	if not any:
		out.append("Todavía no probó nada con nueces, ramitas ni escondites.")
	var own := k.own_caches().size()
	var spotted := k.spotted_caches().size()
	if own > 0 or spotted > 0:
		out.append("Recuerda %d %s propios y %d ajenos." % [own, "escondite" if own == 1 else "escondites", spotted])
	if k.is_wary():
		out.append("Desconfía: no esconde comida si otro cuervo lo mira.")
	if not k.nut_trees.is_empty() or not k.rocks.is_empty():
		out.append("Conoce %d robles con nueces y %d lugares junto a rocas." % [k.nut_trees.size(), k.rocks.size()])
	return out
