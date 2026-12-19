class_name SimTime
extends RefCounted
## Conversión de ticks a tiempo del mundo: hora, día, estación y año.
## 1 tick = 1 minuto simulado. Valores pensados para el prototipo; ajustables.

enum Season { SPRING, SUMMER, AUTUMN, WINTER }

const MINUTES_PER_TICK := 1
@warning_ignore("integer_division")
const TICKS_PER_HOUR := 60 / MINUTES_PER_TICK
const HOURS_PER_DAY := 24
const TICKS_PER_DAY := TICKS_PER_HOUR * HOURS_PER_DAY
const DAYS_PER_SEASON := 7
const SEASONS_PER_YEAR := 4
const DAYS_PER_YEAR := DAYS_PER_SEASON * SEASONS_PER_YEAR

const SEASON_NAMES := ["Primavera", "Verano", "Otoño", "Invierno"]


## Día absoluto, empezando en 0.
static func day(tick: int) -> int:
	@warning_ignore("integer_division")
	return tick / TICKS_PER_DAY


static func hour(tick: int) -> int:
	@warning_ignore("integer_division")
	return (tick % TICKS_PER_DAY) / TICKS_PER_HOUR


static func minute(tick: int) -> int:
	return (tick % TICKS_PER_HOUR) * MINUTES_PER_TICK


## Fracción del día en [0, 1): 0 = medianoche, 0.5 = mediodía.
static func day_fraction(tick: int) -> float:
	return float(tick % TICKS_PER_DAY) / float(TICKS_PER_DAY)


static func year(tick: int) -> int:
	@warning_ignore("integer_division")
	return day(tick) / DAYS_PER_YEAR


static func season(tick: int) -> Season:
	@warning_ignore("integer_division")
	return ((day(tick) % DAYS_PER_YEAR) / DAYS_PER_SEASON) as Season


static func is_night(tick: int) -> bool:
	var h := hour(tick)
	return h < 6 or h >= 20


static func format(tick: int) -> String:
	return "Año %d · %s · Día %d · %02d:%02d" % [
		year(tick) + 1,
		SEASON_NAMES[season(tick)],
		(day(tick) % DAYS_PER_SEASON) + 1,
		hour(tick),
		minute(tick),
	]
