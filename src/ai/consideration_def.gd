class_name ConsiderationDef
extends Resource
## Un factor de una acción: lee una entrada del contexto y la pasa por una curva.
## Las entradas disponibles las define cada contexto (ver CrowContext).

@export var input: StringName = &""
## Parámetro de la entrada (p. ej. el id de la necesidad).
@export var param: StringName = &""
@export var curve: ResponseCurve
## Nombre legible para depuración.
@export var label: String = ""


func score(context) -> float:
	var x: float = context.get_input(input, param)
	return curve.evaluate(x) if curve != null else clampf(x, 0.0, 1.0)
