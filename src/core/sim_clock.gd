class_name SimClock
extends RefCounted
## Reloj de simulación de paso fijo, desacoplado de la tasa de frames.
##
## No ejecuta lógica por sí mismo: recibe tiempo real con [method consume]
## y devuelve cuántos ticks hay que simular. Así la simulación avanza igual
## a 30 o a 144 FPS, y también puede avanzarse a mano con [method advance_tick]
## (tests, modo headless, simulación acelerada sin render).

## Ticks por segundo real cuando [member time_scale] es 1.
var ticks_per_second: float = 10.0
## Multiplicador de velocidad (0.5 = lento, 4.0 = rápido).
var time_scale: float = 1.0
## Límite de ticks por llamada a [method consume], evita la "espiral de la muerte"
## si un frame tarda mucho. El tiempo sobrante se descarta.
var max_ticks_per_frame: int = 240
var paused: bool = false

## Número del último tick simulado. Empieza en 0 (ningún tick aún).
var tick: int = 0

var _accumulator: float = 0.0


## Acumula [param delta] segundos reales y devuelve cuántos ticks deben correrse.
## No incrementa [member tick]; quien llama debe usar [method advance_tick] por cada uno.
func consume(delta: float) -> int:
	if paused or ticks_per_second <= 0.0 or time_scale <= 0.0:
		return 0
	var step := 1.0 / ticks_per_second
	_accumulator += delta * time_scale
	var count := int(floor(_accumulator / step))
	if count > max_ticks_per_frame:
		count = max_ticks_per_frame
		_accumulator = 0.0
	else:
		_accumulator -= count * step
	return count


## Avanza un tick y devuelve su número.
func advance_tick() -> int:
	tick += 1
	return tick


## Fracción [0, 1) del próximo tick ya acumulada; útil para interpolar visuales.
func interpolation_alpha() -> float:
	if ticks_per_second <= 0.0:
		return 0.0
	return clampf(_accumulator * ticks_per_second, 0.0, 1.0)


func get_state() -> Dictionary:
	return {
		"tick": tick,
		"ticks_per_second": ticks_per_second,
		"time_scale": time_scale,
	}


func set_state(state: Dictionary) -> void:
	tick = int(state.get("tick", 0))
	ticks_per_second = float(state.get("ticks_per_second", ticks_per_second))
	time_scale = float(state.get("time_scale", time_scale))
	_accumulator = 0.0
