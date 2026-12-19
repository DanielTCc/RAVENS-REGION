# Sonido

El sonido escucha la simulación sin tocarla. El autoload `Audio`
(`src/audio/audio_director.gd`) recibe los eventos del ecosistema y mira qué hace
cada cuervo, y los traduce a sonidos según los datos de `data/audio/`. Agregar
sonidos, especies, acciones o climas nuevos es sumar archivos, no cambiar código.

## Archivos de audio

| Tipo | Carpeta y nombre | Formato |
|---|---|---|
| Efectos | `assets/audio/sfx/<categoría>/<nombre>_<n>.wav` (n desde 1) | WAV mono, 16 bit, 44,1 kHz |
| Ambiente | `assets/audio/ambient/<nombre>.ogg` | OGG Vorbis estéreo, bucle sin cortes |
| Música | `assets/audio/music/<nombre>.ogg` | OGG Vorbis estéreo |

El origen y la licencia de cada archivo se anotan en `assets/audio/CREDITS.md`.

Si un archivo no existe, ese sonido no suena y no da error. El bucle del ambiente se activa
desde el código, aunque el archivo no lo tenga marcado al importarlo.

## Recursos de datos (`data/audio/`)

| Recurso | Para qué |
|---|---|
| `cues/<id>.tres` (`SoundCue`) | Un sonido: carpeta y prefijo de sus archivos, bus, volumen, tono al azar, prioridad, copias a la vez, espera entre repeticiones, si suena en una posición y hasta qué distancia, y si suena a x20 y x50 (`important`) |
| `world_sounds.tres` (`SoundBank`) | Reglas generales (fuentes, estaciones) y señales con nombre (interfaz, trueno) |
| `crow_sounds.tres` (`SoundBank`) | Reglas y sonidos de estado del cuervo; lo usa `data/organisms/crow.tres` en `sound_bank` |
| `ambience.tres` (`AmbienceSet`) | Capas de ambiente con sus estaciones, climas y hora |
| `music.tres` (`MusicSet`) | Temas por contexto (`menu`, `day`, `night`, `winter`) y silencio entre temas |

Una `SoundRule` dice qué evento hace sonar una señal. Puede pedir condiciones sobre los datos
del evento, comparadas como texto. Además de los datos del evento, sirven `species` (especie del
organismo) y `source_def` (tipo de fuente, como `berry_bush` o `water_pond`).

Un `StateSound` suena según la acción del organismo (`CrowState.Action`): al empezar (`ENTER`),
al terminar (`EXIT`) o cada tanto mientras dura (`WHILE`, entre `interval_min` e
`interval_max` segundos). Con `need` se limita a cuando come (`hunger`) o bebe (`thirst`).

## Cómo agregar

**Otra variante de un sonido.** Copiar el archivo con el número siguiente, por ejemplo
`assets/audio/sfx/crow/caw_5.wav`. No hay que tocar nada más.

**Un sonido para un evento que ya existe.**
1. Crear un `SoundCue` en `data/audio/cues/` con su carpeta y prefijo.
2. Agregar una `SoundRule` con el tipo de evento al banco que corresponda: el de la especie
   si el evento es de un organismo, o `world_sounds.tres` si no.

Los tipos de evento están en `HistoryText` y en las llamadas a `log_event`.

**Una especie nueva.** Crear su banco, por ejemplo `fox_sounds.tres`, y ponerlo en
`sound_bank` de su definición. Los eventos de esa especie buscan primero ahí y después en el
banco general.

**Una acción nueva.** Agregar un `StateSound` con esa acción al banco de la especie.

**Un clima o una estación nueva.** Agregar una `AmbienceLayer` a `ambience.tres` con sus
condiciones. Las listas vacías significan "siempre".

**Un tema musical.** Agregar un `MusicTrack` a `music.tres` con su contexto. Si hay varios
temas del mismo contexto, se elige uno al azar.

**Un sonido desde el código** (algo que no es un evento de la simulación). Agregar el
`SoundCue` a `named` de `world_sounds.tres` y llamar a `Audio.play_named(&"<id>")` o, para la
interfaz, a `Audio.play_ui(&"<id>")`.

**Un botón.** Suena solo, sin hacer nada: `ui_click`, o `ui_toggle` si es de alternar. Para
usar otro sonido, ponerle el meta `sound` con el id. Con `&""` queda mudo.

**Un evento nuevo de la simulación.** Es el único caso que necesita código: llamar a
`world.log_event(&"<tipo>", {...})` donde ocurre, con `crow` o `source` y su id si tiene lugar.
Después se le asigna sonido con una regla.

## Buses y límites

- Los buses son `Master` y, debajo, `Music`, `Ambience`, `SFX` y `UI`. Los crea `Audio` al
  arrancar. Sus volúmenes están en Opciones y se guardan en `user://opciones.cfg`.
- Suenan como mucho 16 efectos a la vez en el mundo y 4 en la interfaz. Un sonido de más
  prioridad puede ocupar la voz de uno de menos.
- A x20 y x50 solo suenan los sonidos marcados como `important` y el ambiente.
- Los efectos bajan con la distancia al centro de la cámara. Si están más lejos que
  `max_distance`, no se tocan. Con la cámara alejada los efectos suenan más bajos y el
  ambiente un poco más alto.
- El sonido usa su propio generador aleatorio: un mundo suena distinto cada vez, pero la
  simulación sigue exactamente igual (lo comprueba `tests/test_audio.gd`).

## Niveles

Los archivos vienen normalizados por pico, así que el volumen base de cada
señal (`volume_db`) compensa la sonoridad real (RMS) de sus archivos. Niveles
efectivos de referencia (RMS + `volume_db`):

| Grupo | Nivel efectivo |
|---|---|
| Graznidos y acciones del jugador | -22 a -25 dB |
| Acciones repetidas (aleteo, picoteo, beber, dormir) | -28 a -31 dB |
| Muerte, truenos, cambio de estación | -17 a -20 dB |
| Interfaz | -24 a -27 dB |
| Ambiente | -29 a -33 dB (tormenta -26) |
| Música | unos -24,5 dB (`volume_db` = -7) |

Medir un archivo: `ffmpeg -i archivo -af astats=measure_overall=RMS_level -f null -`.

Ambientes y música vienen cortados para loop: el `.import` tiene `loop=true`.

## Salir del juego

Para salir se usa `Audio.quit_game()` (también al cerrar la ventana): calla
todo y espera un instante para que el motor libere las reproducciones antes de
cerrar. Así no aparecen avisos de "resources still in use" al salir.
