class_name InteractionsDef
extends Resource
## Parámetros (datos) de cómo una especie usa los objetos del mundo y aprende
## de la experiencia: abrir nueces, sacar larvas de la corteza con o sin una
## ramita y esconder comida para después.
##
## Ninguna técnica está programada como "la buena": cada intento deja un
## resultado (comida conseguida por tick invertido) y el organismo prefiere,
## con el tiempo, lo que mejor le funcionó.

@export_group("Aprendizaje")
## Cuánto pesa el último intento al actualizar lo aprendido (0 = no aprende).
@export_range(0.0, 1.0, 0.01) var learning_rate: float = 0.3
## Lo que espera de una técnica que nunca probó (curiosidad).
@export_range(0.0, 1.0, 0.01) var untried_value: float = 0.45
## Bono de curiosidad: las técnicas poco probadas parecen mejores de lo que
## dicen sus resultados (se divide por la raíz de los intentos).
@export_range(0.0, 1.0, 0.01) var curiosity_bonus: float = 0.25
## Intentos mínimos antes de dar por aprendida una técnica.
@export var learned_after_tries: int = 3
## Paciencia: un intento que consigue su comida en estos ticks vale la mitad
## que uno instantáneo. Así lo aprendido premia lo que rinde rápido.
@export var patience_ticks: float = 60.0

@export_group("Nueces")
## Puntos de hambre que da una nuez abierta.
@export var nut_nutrition: float = 22.0
## Probabilidad por tick de partir la cáscara a picotazos.
@export_range(0.0, 1.0, 0.001) var peck_crack_chance: float = 0.012
## Ticks que insiste a picotazos antes de rendirse.
@export var peck_max_ticks: int = 45
## Energía que gasta por tick picoteando la cáscara.
@export var peck_energy_cost: float = 0.12
## Ticks que tarda en subir y soltar la nuez una vez.
@export var drop_ticks: int = 6
## Energía que gasta en cada vuelo para soltarla.
@export var drop_energy_cost: float = 0.6
## Veces que la suelta antes de rendirse.
@export var drop_max_attempts: int = 6
## Probabilidad de que se parta al caer sobre roca.
@export_range(0.0, 1.0, 0.01) var crack_on_rock: float = 0.85
## ... sobre tierra o arena (dura).
@export_range(0.0, 1.0, 0.01) var crack_on_hard: float = 0.3
## ... sobre pasto u hojarasca (blanda).
@export_range(0.0, 1.0, 0.01) var crack_on_soft: float = 0.06
## Terrenos duros (no roca) donde una nuez puede partirse.
@export var hard_terrains: Array[StringName] = [&"dirt", &"sand"]
## Distancia máxima a la que va a buscar una roca para soltarla.
@export var rock_search_radius: float = 320.0

@export_group("Larvas en la corteza")
## Puntos de hambre por tick con el pico, en un árbol lleno de larvas.
@export var grub_beak_per_tick: float = 0.25
## Puntos de hambre por tick con una ramita.
@export var grub_twig_per_tick: float = 0.9
## Fracción de las larvas del árbol que saca por punto de hambre ganado.
@export var grub_depletion: float = 0.015
## Ticks máximos sondeando un árbol.
@export var probe_max_ticks: int = 90
## Ticks que tarda en arrancar una ramita de un árbol.
@export var twig_break_ticks: int = 15
## Por debajo de estas larvas el árbol no vale la pena.
@export_range(0.0, 1.0, 0.05) var min_grubs: float = 0.2

@export_group("Escondites")
## Escondites propios que puede recordar a la vez.
@export var max_caches: int = 10
## Ticks que tarda en enterrar o desenterrar.
@export var cache_ticks: int = 10
## Distancia a la que busca dónde enterrar.
@export var cache_search_radius: float = 128.0
## Terrenos donde entierra (blandos).
@export var cache_terrains: Array[StringName] = [&"grass", &"forest_floor", &"dirt"]
## Escondites ajenos (vistos) que puede recordar a la vez.
@export var max_spotted_caches: int = 6
