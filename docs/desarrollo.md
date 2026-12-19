# Ravens Region: guía para desarrolladores

Detalles técnicos del proyecto (Godot 4.8, código en GDScript). La guía para
jugadores está en el [README](../README.md).

## Abrir el proyecto

1. Instalar Godot 4.8 estable.
2. En el gestor de proyectos: *Importar* → elegir `project.godot`.
3. F5 abre la pantalla de inicio (`scenes/menu/title_screen.tscn`): *Nuevo mundo* (con semilla opcional;
   vacía = al azar), *Opciones* y *Salir*. Las opciones se guardan en `user://opciones.cfg`
   (autoload `Settings`).

### Controles

- **Velocidad** (arriba a la derecha): `||` pausa, x1, x2, x5, x20, x50. Teclado: Espacio pausa,
  1 a 6 eligen la velocidad.
- **Cámara**: rueda del mouse o pellizco para acercar; arrastrar (clic izquierdo con "Ver", o clic
  derecho/medio con cualquier herramienta, o un dedo) para moverse.
- **Herramientas** (columna derecha): *Ver* selecciona un cuervo o una fuente y muestra su estado y su
  memoria; *Arbusto* y *Agua* crean fuentes en una celda libre; *Borrar* quita una fuente; *Cuervo*
  suelta un cuervo nuevo. Esc vuelve a *Ver*. Todo queda registrado como eventos de la simulación.
- **Menú de pausa**: Esc, el botón de menú o "atrás" en Android. Continuar, Opciones, Nuevo mundo,
  Menú principal y Salir.
- **Historia** (botón o tecla H): la vida del cuervo seleccionado, del hecho más reciente al más
  antiguo, con un resumen (edad, comidas, bebidas, descubrimientos, distancia). El filtro "Solo lo
  importante" oculta las decisiones.
- **Seguir** (botón o tecla F): con zoom, la cámara sigue al cuervo seleccionado.
- El movimiento se dibuja interpolado entre ticks, así se ve fluido a cualquier FPS aunque la lógica
  avance a 10 ticks por segundo (x1).

Semilla del mundo: `godot --path . -- --seed=42` (sin argumento usa `Simulation.DEFAULT_SEED`).

## Exportar (Windows y Android)

`export_presets.cfg` trae las configuraciones **Windows** (`build/windows/RavensRegion.exe`, un solo
archivo) y **Android** (`build/android/RavensRegion.apk`, arm64, horizontal, sin permisos). Hay que
instalar una vez las plantillas de exportación y, para Android, el JDK 17 y el SDK (Godot 4.8 los
descarga con el botón *Setup Android Build*). Pasos completos en [docs/exportar.md](exportar.md).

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
- **Reglas**: cada necesidad es una reserva (100 = satisfecha). Baja por tick; moverse gasta energía extra
  (multiplicada por el costo del terreno). Si cualquier reserva llega a 0, muere para siempre y se
  registra un evento `crow_died` con la causa. Las fuentes se agotan, esperan su enfriamiento y se
  regeneran hasta su capacidad.

## Mundo: cuadrícula lógica y navegación

- `WorldGrid` (`src/world/world_grid.gd`): terreno por celda de 16 px; el movimiento sigue siendo continuo.
- `TerrainDef` (`data/terrains/*.tres`): transitable, costo de movimiento, visibilidad, fila del tileset.
  Roca es intransitable; agua y bosque son más lentos; el bosque reduce la vista.
- `WorldGenDef` (`data/worlds/prototype_gen.tres`): genera el mapa con ruido de elevación y humedad a
  partir de la semilla (mismo número, mismo mundo).
- `GridNavigator` (`src/world/navigation/`): A* (`AStarGrid2D`) con el costo de cada terreno.
- `EcosystemSetup` reparte arbustos en pasto/bosque y pone una fuente de agua por cada lago o charca
  (`water_per_body`). Cada cuervo nace conociendo su territorio (`initial_knowledge_radius`).

## Percepción, memoria y decisión del cuervo

El cuervo ya no conoce el mundo: cada tick sigue el ciclo
**necesidades → percepción → memoria → decisión → conducta → muerte** (`CrowState.tick`).

- **Percepción** (`src/organisms/perception/`, `PerceptionDef` en `crow.tres`): ve las fuentes dentro de
  un radio que se reduce de noche y en el bosque. Lo visto son copias: pueden quedar desactualizadas.
- **Memoria espacial** (`src/organisms/memory/`, `MemoryDef`): recuerda fuentes (cantidad vista y cuándo)
  y regiones exploradas. La fiabilidad decae con una vida media; la cantidad esperada tiende a un
  supuesto a priori, así una fuente vista vacía vuelve a parecer prometedora con el tiempo. Olvida lo
  poco fiable, tiene capacidad limitada y borra lo que ya no encuentra al mirar.
- **Decisor por utilidad** (`src/ai/`, datos en `data/ai/crow_brain.tres`): genérico, no sabe nada del
  cuervo. Cada `ActionDef` tiene consideraciones (`ConsiderationDef`: entrada + `ResponseCurve`) que se
  multiplican con compensación; gana la de mayor puntaje, con inercia para la acción en curso y un
  ruido mínimo con el RNG del cuervo. Las entradas las da `CrowContext` (carencia, previsión para la
  noche, si es de noche, fuente recordada, mapa sin explorar…). Para cambiar el comportamiento se
  editan los datos, no el código.
- **Conductas** (`CrowState`): `seek_resource` (va a la mejor fuente recordada o explora para encontrar
  una; al llegar puede encontrarla vacía), `rest`, `explore` (regiones poco vistas), `idle`.
- **Eventos**: `source_discovered`, `source_forgotten`, `found_empty_source`, `decision`,
  `resource_depleted`, `crow_died`.

Balance: ver "Estaciones y clima".

## Guardar y cargar

- **Desde el juego**: menú de pausa → *Guardar partida* / *Cargar partida*. Hay 3 ranuras; para pisar una
  ocupada hay que tocarla dos veces. Al cargar, el mundo queda en pausa.
- **Desde el inicio**: *Continuar* retoma la partida más reciente; *Cargar partida* deja elegir la ranura.
- **Archivos**: `user://partidas/ranura_N.json` (en Windows, `%APPDATA%/Godot/app_userdata/Ravens Region/`).
  Se escriben primero a un `.tmp` y después se renombran, así un corte no deja la ranura dañada.
- **Formato** (`SaveGame`, `src/persistence/save_game.gd`): JSON con cabecera `format` + `version`, un
  `summary` para el menú, la ruta del `EcosystemSetup`, el estado de `Simulation` (reloj y flujos
  aleatorios, con los enteros de 64 bits como texto) y `EcosystemState.to_dict()`. Las definiciones
  (especie, recursos, terrenos) se guardan por id y se toman de los datos al cargar.
- **Versiones**: `parse()` rechaza archivos de otro juego, dañados o de una versión más nueva, y
  `migrate()` trae los viejos al formato actual paso a paso. Al cambiar el formato hay que subir
  `SaveGame.VERSION` y agregar el paso en `migrate()`.
- Un mundo cargado sigue **exactamente** igual que si no se hubiera guardado (lo verifica
  `tests/test_persistence.gd`): por eso también se guardan el camino en curso y la comida a medias.

## Estaciones y clima

`data/climate/climate.tres` (`ClimateDef`) define una `SeasonDef` por estación y los climas posibles
(`WeatherDef`: despejado, nublado, lluvia, nieve, tormenta). `ClimateState` sortea el clima cada 6 h
con su propio flujo aleatorio (según los pesos de la estación) y aplica:

- **Regeneración** de comida y agua: más bayas en otoño, pocas en invierno y con nieve; las charcas
  se secan en verano y se llenan con lluvia o tormenta.
- **Necesidades**: más sed en verano, más gasto de energía con frío, nieve o tormenta.
- **Visión**: lluvia y tormenta reducen el radio de percepción.
- **Temperatura** para mostrar (media de la estación, ciclo diario y clima).

Eventos: `season_changed`, `weather_changed`. El clima se guarda en las partidas (formato v2; las de v1
se migran). La vista muestra lluvia, nieve u hojas, oscurece con nubes o tormenta y el HUD indica el
clima y la temperatura. Balance: en 20 mundos, 17 cuervos sobreviven un año completo (28 días);
las muertes son en invierno.

## Sonido

El autoload `Audio` traduce los eventos de la simulación y lo que hace cada cuervo en sonidos,
según los datos de `data/audio/`. También pone el ambiente según la estación, el clima y la hora,
y la música del menú y de la partida. Tiene volúmenes por bus en Opciones, límite de voces y
atenuación por distancia y zoom. Para agregar sonidos, especies o climas nuevos, ver
[docs/sonido.md](sonido.md).

## Vista

`scenes/world/ecosystem_view.gd` dibuja terreno, fuentes y cuervos, tiñe por estación y oscurece de
noche. Si existen los PNG de `assets/` los usa (`tilesets/terrain.png`, `sprites/crow/crow.png` con
cuadros de 24x24, `sprites/resources/berry_bush.png`, `sprites/props/tree.png`); si no, dibuja con
primitivas. Con `debug_overlay` muestra el radio de visión, el camino y los recuerdos (la opacidad es la
fiabilidad). El HUD muestra la intención del cuervo y los puntajes de las mejores acciones.

Escalado: estiramiento `canvas_items` con escala libre y aspecto `expand`. El texto se dibuja a la
resolución real de la pantalla (nítido en monitores grandes) y la vista llena la ventana en cualquier
relación de aspecto, sin barras (la escala entera de Godot deja márgenes cuando la ventana no es un
múltiplo exacto, por ejemplo en 1366x768). El zoom mínimo de la cámara
hace que el mapa cubra toda la pantalla; la interfaz se acomoda al tamaño en `main.gd::_layout()`.

## Tests

```
godot --headless --path . -s res://tests/run_tests.gd
godot --headless --path . -s res://tests/test_needs_simulation.gd
godot --headless --path . -s res://tests/test_world_grid.gd
godot --headless --path . -s res://tests/test_perception.gd
godot --headless --path . -s res://tests/test_spatial_memory.gd
godot --headless --path . -s res://tests/test_utility_ai.gd
godot --headless --path . -s res://tests/test_interaction.gd
godot --headless --path . -s res://tests/test_history.gd
godot --headless --path . -s res://tests/test_climate.gd
godot --headless --path . -s res://tests/test_persistence.gd
godot --headless --path . -s res://tests/test_layout.gd
godot --headless --path . -s res://tests/test_audio.gd
```

Revisión de todos los scripts (errores y, con `tools/lint_override.cfg` copiado como `override.cfg`,
también advertencias): `godot --headless --path . -s res://tools/lint.gd`

Captura sin abrir el editor: `godot --path . -s res://tools/screenshot.gd -- 600 captura.png`
