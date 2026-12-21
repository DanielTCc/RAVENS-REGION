class_name WorldItem
extends RefCounted
## Objeto suelto en el mundo que un organismo puede levantar y usar: una nuez
## caída de un roble, una ramita o un escondite de comida enterrado.
## Estado puro y persistible; la escena solo lo dibuja.

const NUT := &"nut"
const TWIG := &"twig"
## Comida enterrada por un cuervo. Nadie la ve: solo la conoce quien la
## enterró y quien lo vio hacerlo.
const CACHE := &"cache"

const NAMES := {"nut": "nuez", "twig": "ramita", "cache": "escondite"}

var id: int = 0
var kind: StringName = &""
var position: Vector2 = Vector2.ZERO
## Quién lo dejó ahí (-1 = cayó solo, de un árbol).
var owner: int = -1
## Tick en que apareció o se enterró (las nueces se pudren con el tiempo).
var since_tick: int = 0


func _init(item_id: int = 0, item_kind: StringName = &"", pos: Vector2 = Vector2.ZERO, owner_id: int = -1, tick: int = 0) -> void:
	id = item_id
	kind = item_kind
	position = pos
	owner = owner_id
	since_tick = tick


static func display_name(item_kind) -> String:
	return NAMES.get(String(item_kind), String(item_kind))


func to_dict() -> Dictionary:
	return {"id": id, "kind": String(kind), "x": position.x, "y": position.y, "owner": owner, "since": since_tick}


static func from_dict(data: Dictionary) -> WorldItem:
	return WorldItem.new(int(data.get("id", 0)), StringName(data.get("kind", "")),
			Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0))),
			int(data.get("owner", -1)), int(data.get("since", 0)))
