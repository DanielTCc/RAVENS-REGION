class_name MemoryDef
extends Resource
## Parámetros (datos) de la memoria espacial de una especie.

## Ticks para que la fiabilidad de un recuerdo de fuente baje a la mitad.
@export var half_life_ticks: float = 720.0
## Por debajo de esta fiabilidad el recuerdo se olvida.
@export_range(0.0, 1.0, 0.01) var forget_below: float = 0.05
## Máximo de fuentes recordadas; al pasarse se olvida la menos fiable.
@export var capacity: int = 24
## Lo que el organismo supone de una fuente cuando su recuerdo ya no es
## fiable (fracción de capacidad). Con el tiempo, una fuente vista vacía
## vuelve a parecer prometedora y una vista llena deja de parecerlo tanto.
@export_range(0.0, 1.0, 0.05) var prior_fill: float = 0.5

## Llenado esperado mínimo para que valga la pena volver a una fuente.
@export_range(0.0, 1.0, 0.01) var min_expected_fill: float = 0.15

@export_group("Exploración")
## Tamaño en celdas de una región del mapa de exploración.
@export var region_size_cells: int = 4
## Ticks para que una región vista vuelva a ser "medio nueva".
@export var region_half_life_ticks: float = 2880.0
## Candidatos al elegir un destino de exploración.
@export var exploration_samples: int = 12
## Distancia (unidades) a la que el interés de un destino cae a la mitad.
@export var exploration_distance_scale: float = 160.0
