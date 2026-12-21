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
  memoria; *Arbusto* y *Agua* crean fuentes en una celda libre; *Borrar* quita una fuente; *Criaturas*
  abre una paleta (cuervo, vaca, caballo, oveja, gallina, con el primer cuadro de cada hoja como ícono)
  y suelta la elegida donde se toque; los animales solo en tierra firme y su casa es ese lugar. Esc vuelve a *Ver*. Todo queda registrado como eventos de la simulación.
- **Rayo** (herramienta): mata de un rayazo a los cuervos y animales que estén a menos de 12 unidades
  del punto tocado (`EcosystemState.strike_lightning`, causa `lightning`), quema el pasto de la celda
  y suena el chasquido (`lightning_strike`) seguido del trueno. Evento `lightning_strike`.
- **Ficha** (botón o tecla I; se abre sola al tocar un animal con *Ver*): estado, necesidades, qué
  piensa hacer (puntajes del decisor) y lo que sabe: fuentes que recuerda con su fiabilidad, cuánto
  del mapa conoce, dónde duerme, su gallinero, el agua que recuerda, su manada y el pasto donde está
  (`OrganismSheet`, `scenes/ui/inspect_panel.gd`).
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
src/organisms/animals/ Vacas, caballos, ovejas y gallinas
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

## Objetos del mundo y aprendizaje por experiencia

- **Objetos sueltos** (`WorldItem`, en `EcosystemState.items`): nueces, ramitas y escondites.
  Cada hora los robles (especie 0) sueltan nueces según la estación (`NUT_DROP_CHANCE`, sobre
  todo en otoño) y cualquier árbol alguna ramita; el azar sale de la semilla, el tick y la celda
  (`_roll`), así un mundo cargado sigue igual. Las nueces se pudren a los 6 días, las ramitas a
  los 10 y los escondites se echan a perder a los 14. La corteza de cada árbol tiene larvas
  (`bark_grubs`) que se gastan y vuelven en un día.
- **Conductas** (`CrowInteractions`, elegidas por el decisor del cuervo):
  `forage_nuts` consigue una nuez (del suelo, de un escondite propio o de uno ajeno que vio
  enterrar, o yendo a un roble recordado) y la abre: picoteando, soltándola desde lo alto donde
  está (la probabilidad depende del terreno) o llevándola a una roca. `probe_bark` saca larvas
  con el pico o con una ramita (la levanta del suelo o la arranca del árbol y la sigue llevando).
  `cache_food` entierra una nuez en tierra blanda; los otros cuervos que lo ven recuerdan dónde.
- **Aprendizaje** (`CrowKnowledge`): cada técnica guarda intentos, aciertos y un valor aprendido
  (promedio móvil de `1 / (1 + ticks / patience_ticks)` si salió bien, 0 si no). Para elegir,
  compara valores con un bono de curiosidad por lo poco probado, así primero prueba y después
  se queda con lo que rinde en su territorio. Una técnica se da por aprendida (evento
  `technique_learned`) tras unos intentos, si es la mejor de su grupo y salió bien al menos la
  mitad de las veces. Esconder a la vista (`cache_watched`) o a escondidas (`cache_alone`)
  también se aprende: si le roban, desconfía y busca dónde no lo vean.
- **Decisor**: entradas `nuts_known`, `bark_known`, `skill` (lo mejor que aprendió de un grupo),
  `cache_drive` y `carrying` en `CrowContext`; acciones en `data/ai/crow_brain.tres`.
  Parámetros en `InteractionsDef` (`CrowDef.interactions`; los animales no lo usan).
- Todo se guarda: objetos, larvas, lo aprendido, lo que lleva en el pico y la tarea en curso.
- Sprites: `assets/sprites/props/items.png`, cuadros de 8x8 con la paleta del juego (nuez,
  ramita, escondite, nuez en el pico, ramita en el pico). Si falta, se dibujan con primitivas.

## Otros animales: vacas, caballos, ovejas y gallinas

Viven con el mismo ciclo que el cuervo (necesidades, percepción, memoria, decisor por utilidad,
muerte) y suman conductas propias. `AnimalDef` extiende `CrowDef` y `AnimalState` extiende
`CrowState` (`src/organisms/animals/`); el decisor y sus entradas siguen siendo datos.

- **Datos**: `data/organisms/{cow,horse,sheep,chicken}.tres` y su decisor en
  `data/ai/<especie>_brain.tres`. `EcosystemSetup.animal_spawns` (`AnimalSpawn`) dice cuántos
  nacen, si en grupo y dónde (las gallinas cerca del agua, alrededor de su gallinero).
- **Conductas** (`AnimalState`): `graze` (pastar o picotear; el pasto de cada celda se gasta y vuelve
  a crecer en unos 2 días según la estación, guardado en `EcosystemState.pasture`), `drink` (beben
  en la orilla de cualquier lago que vean o recuerden, sin vaciar las charcas de los cuervos),
  `follow_herd`, `go_home` y `gallop` (explorar más rápido gastando más energía). Cada especie solo
  recuerda las fuentes que puede usar (`usable_sources`: la gallina come bayas, la vaca no).
- **Entradas nuevas del decisor** (`AnimalContext`): `herd_distance`, `far_from_home`, `pasture`,
  `can_graze`.
- **Especies**: la vaca pasta, bebe mucho y rumia echada con la panza llena; el caballo es rápido,
  galopa cuando le sobra energía y duerme poco; la oveja no se separa del rebaño ni de noche; la
  gallina picotea semillas y bayas, vuelve al gallinero y duerme en un árbol.
- **Rendimiento**: los animales deciden cada 8 ticks y miran cada 6, escalonados por id
  (`decide_interval_ticks`, `PerceptionDef.interval_ticks`); quietos o ya junto a su manada siguen
  así hasta la próxima decisión. Cada decisión calcula una sola vez cada entrada, `unexplored` se
  recalcula cada 30 ticks y los multiplicadores de clima de las necesidades una vez por tick.
- **Eventos**: `animal_born`, `animal_died`. Igual que los del cuervo, nombran al organismo con la
  clave `crow` (su id, único en el mundo), así la historia funciona igual para todos.
- Balance (6 mundos, 28 días): sobreviven el 93 % de las vacas, todos los caballos, el 93 % de las
  gallinas y el 72 % de las ovejas; las muertes son casi todas en invierno.

## Dónde duermen

`CrowDef.sleep_spot` dice dónde descansa cada especie: `tree` (el cuervo y la gallina, en el árbol
más cercano dentro de `sleep_search_radius`) o `land` (tierra firme). **Nadie duerme en el agua**
(`TerrainDef.is_water`): si está en una celda de agua, primero va a la orilla. Si no hay árbol cerca,
no llega o está agotado, duerme en tierra firme. Los árboles salen de `WorldGrid.has_tree`
(`TerrainDef.tree_one_in`), así la lógica y la vista ven los mismos. El que duerme en un árbol se
dibuja en la copa.

## Descomposición

Al morir, el cuerpo queda en el mapa y se descompone (`CrowState.decomposition`, de 0 a 1) en
`corpse_decay_ticks` (cuervo y gallina 3 días, oveja 6, vaca y caballo 10) a 15 °C. La velocidad
se duplica cada 10 °C más (`EcosystemState.decomposition_rate`) y casi se detiene con helada. La
vista usa 4 etapas (fresco, hinchado con moscas, restos, huesos; `assets/sprites/crow/crow_corpse.png`
y la fila 4 de cada hoja de animal) y al final se desvanece. Evento `remains_gone`.

## Sonidos de los animales

Cada especie tiene su banco (`data/audio/animals/<especie>_sounds.tres`): voz al nacer o al soltarla y
de vez en cuando quieta o caminando, al comer, y al morir. Las señales buscan
`assets/audio/sfx/animals/<especie>/{call,eat,death}_N.wav`; si un archivo no está, no suena.

## Sprites de los animales

`assets/sprites/animals/<especie>.png`, mirando a la derecha, 4 columnas. Cuadros: vaca y caballo
32x32, oveja 24x24, gallina 16x16. Filas: 0 quieto, 1 caminar, 2 comer o pastar, 3 dormir (2
cuadros), 4 cadáver en 4 etapas. Ancla en las patas (`AnimalDef.sprite_anchor`). Sin el archivo se
dibuja un marcador provisorio.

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
- **Float exactos**: el lector de JSON de Godot redondea mal algunos números de 17 cifras, así que los
  que no vuelven idénticos se guardan como `{"__f": "<8 bytes en base64>"}` (`exact_floats` y
  `restore_floats`). Formato v3: animales, pasto comido, lugar de descanso y descomposición.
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
godot --headless --path . -s res://tests/test_animals.gd
godot --headless --path . -s res://tests/test_crow_interactions.gd
```

Revisión de todos los scripts (errores y, con `tools/lint_override.cfg` copiado como `override.cfg`,
también advertencias): `godot --headless --path . -s res://tools/lint.gd`

Captura sin abrir el editor: `godot --path . -s res://tools/screenshot.gd -- 600 captura.png`
