class_name ResponseCurve
extends Resource
## Curva de respuesta de una consideración: transforma una entrada
## normalizada [0, 1] en una utilidad [0, 1].
##
##   LINEAR    y = m * (x - c) + b
##   POWER     y = m * max(x - c, 0)^k + b
##   LOGISTIC  y = 1 / (1 + e^(-m * (x - c))) + b   (m = pendiente, c = centro)
##   STEP      y = 1 si x >= c, si no b
## El resultado se recorta a [0, 1] y, si [member invert], se usa 1 - y.

enum Type { LINEAR, POWER, LOGISTIC, STEP }

@export var type: Type = Type.LINEAR
@export var m: float = 1.0
@export var k: float = 1.0
@export var c: float = 0.0
@export var b: float = 0.0
@export var invert: bool = false


func evaluate(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var y := 0.0
	match type:
		Type.LINEAR:
			y = m * (x - c) + b
		Type.POWER:
			y = m * pow(maxf(x - c, 0.0), k) + b
		Type.LOGISTIC:
			y = 1.0 / (1.0 + exp(-m * (x - c))) + b
		Type.STEP:
			y = 1.0 if x >= c else b
	y = clampf(y, 0.0, 1.0)
	return 1.0 - y if invert else y
