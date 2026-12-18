# Ravens Region

Simulación de ecosistema 2D (top-down, pixel art) en **Godot 4.8**, centrada en un cuervo autónomo.

## Abrir el proyecto

1. Instalar Godot 4.8 estable.
2. En el gestor de proyectos: *Importar* → elegir `project.godot`.
3. F5 ejecuta `scenes/main/main.tscn`. Espacio pausa, ← / → cambian la velocidad.

Semilla del mundo: `godot --path . -- --seed=42` (sin argumento usa `Simulation.DEFAULT_SEED`).

## Estructura

```
src/core/            Reloj, RNG con semilla, tiempo del mundo, autoload Simulation
src/world/           Mapa, biomas, recursos, clima, estaciones
src/organisms/crow/  El cuervo: necesidades, percepción, memoria
src/ai/              Toma de decisiones (utility AI, etc.)
src/persistence/     Guardado/carga y registro histórico
data/                Resources .tres de configuración (especies, biomas...)
scenes/              Escenas .tscn
assets/              Sprites, tilesets, audio
tests/               Tests headless
docs/                Documentación de diseño
```

## Núcleo de simulación

La lógica del mundo **no** usa `_process`/`delta`. Avanza por ticks de paso fijo:

- **`Simulation`** (autoload, `src/core/simulation.gd`)
  - `signal ticked(tick: int)` se emite una vez por tick, en orden, empezando en 1.
  - `rng(nombre: String) -> RandomNumberGenerator` devuelve un flujo determinista por sistema.
  - `step(n)` simula `n` ticks al instante (tests, avance rápido headless).
  - `start(seed)`, `get_tick()`, `get_state()` / `set_state()` para persistencia.
  - `clock.paused`, `clock.time_scale` controlan la velocidad.
- **`SimClock`**: acumulador de paso fijo, 10 ticks/s reales a x1, con tope de ticks por frame.
- **`SimRng`**: semilla de mundo + flujos con nombre. Cada flujo deriva su semilla del nombre,
  así agregar un sistema nuevo no cambia la secuencia de los demás.
- **`SimTime`**: 1 tick = 1 minuto simulado; día de 24 h, estaciones de 7 días, año de 4 estaciones.

Ejemplo de sistema:

```gdscript
var _rng: RandomNumberGenerator

func _ready() -> void:
	_rng = Simulation.rng("crow_needs")
	Simulation.ticked.connect(_on_tick)

func _on_tick(tick: int) -> void:
	if SimTime.is_night(tick):
		pass
```

## Tests

```
godot --headless --path . -s res://tests/run_tests.gd
```
