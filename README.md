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

## Necesidades, recursos y muerte

Lógica pura (RefCounted) avanzada por `Simulation.ticked`; los nodos solo observan y dibujan.

- **Datos** (`data/`, Resources `.tres` editables en el inspector):
  - `data/organisms/crow.tres` (`CrowDef`): necesidades `hunger`, `thirst`, `energy` (`NeedDef`:
    máximo, valor inicial, caída por tick, umbral urgente y de saciedad), velocidad, consumo, descanso.
  - `data/resources/berry_bush.tres`, `water_pond.tres` (`ResourceDef`): capacidad, regeneración
    por tick, enfriamiento tras agotarse, necesidad que satisfacen.
  - `data/worlds/prototype.tres` (`EcosystemSetup`): cuántos cuervos y fuentes, y en qué área.
- **Estado**: `NeedsState`, `CrowState` (`src/organisms/`), `ResourceSource`, `EcosystemState` (`src/world/`).
  Cada clase tiene `to_dict()` para persistencia.
- **Reglas**: cada necesidad es una reserva (100 = satisfecha). Baja por tick; moverse gasta energía extra.
  El cuervo atiende la necesidad urgente más baja, vuela a la fuente no vacía más cercana y consume
  hasta saciarse; la energía se recupera descansando. Si cualquier reserva llega a 0, muere para
  siempre y se registra un evento `crow_died` con la causa. Las fuentes se agotan, esperan su
  enfriamiento y se regeneran hasta su capacidad.
- **Provisional**: el cuervo conoce todas las fuentes; la percepción y la memoria espacial lo reemplazarán.

Tests: `godot --headless --path . -s res://tests/test_needs_simulation.gd`

## Tests

```
godot --headless --path . -s res://tests/run_tests.gd
```
