class_name AnimalDef
extends CrowDef
## Definición (datos) de una especie animal que no es el cuervo: vaca,
## caballo, oveja, gallina... Comparte necesidades, percepción, memoria y
## decisor con el cuervo, y agrega conductas propias: pastar, andar en
## manada, volver a casa y galopar. Cada especie las usa (o no) según sus
## datos y su decisor.

## Prefijo de los nombres individuales ("Vaca 1", "Vaca 2"...).
@export var name_prefix: String = ""

@export_group("Alimentación")
## Terrenos donde puede pastar o picotear (vacío = no pasta).
@export var graze_terrains: Array[StringName] = []
## Puntos de hambre que recupera por tick pastando en una celda llena.
@export var graze_per_tick: float = 0.6
## Fracción del pasto de la celda que se come por tick.
@export_range(0.0, 1.0, 0.001) var grass_bite: float = 0.01
## Por debajo de este pasto la celda no le sirve y busca otra.
@export_range(0.0, 1.0, 0.05) var min_grass: float = 0.25
## Cada cuántos ticks da unos pasos mientras pasta.
@export var graze_step_ticks: int = 30
## Recursos (ids de ResourceDef) que puede usar. Los demás ni los recuerda.
@export var usable_sources: Array[StringName] = [&"water_pond"]
## Verbo para la historia al terminar de pastar ("Pastó", "Picoteó semillas").
@export var graze_verb: String = "Pastó"

@export_group("Grupo y territorio")
## Distancia cómoda al centro de su manada (0 = solitario).
@export var herd_radius: float = 0.0
## Distancia a la que todavía ve a los de su especie para seguirlos.
@export var herd_sense_radius: float = 160.0
## Distancia máxima cómoda a su casa (0 = no tiene casa).
@export var home_radius: float = 0.0

@export_group("Galope")
## Multiplicador de velocidad al galopar o correr.
@export var gallop_speed_mult: float = 1.0
## Multiplicador del gasto de energía al galopar.
@export var gallop_energy_mult: float = 3.0

@export_group("Dibujo")
## Hoja de cuadros mirando a la derecha, 4 columnas. Filas: 0 quieto (4),
## 1 caminar (4), 2 comer o pastar (4), 3 dormir (2), 4 cadáver en 4 etapas
## de descomposición (fresco, hinchado, restos, huesos).
@export_file("*.png") var sprite_sheet: String = ""
@export var frame_size: Vector2i = Vector2i(32, 24)
## Punto de apoyo (patas) dentro del cuadro: centro horizontal, 3 px sobre el borde.
@export var sprite_anchor: Vector2 = Vector2(16, 21)
## Colores para dibujar sin sprites (cuerpo y manchas, crin o cresta).
@export var fallback_color: Color = Color.WHITE
@export var fallback_accent: Color = Color.BLACK
