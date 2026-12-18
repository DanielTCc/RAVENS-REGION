extends SceneTree
## Captura la escena principal tras simular N ticks (para revisar la vista sin abrir el editor).
## Uso (Linux sin pantalla): xvfb-run godot --path . --rendering-driver opengl3 \
##     -s res://tools/screenshot.gd -- <ticks> <salida.png>
var frames := 0
func _initialize() -> void:
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
func _process(_d: float) -> bool:
	frames += 1
	if frames == 2:
		var sim = root.get_node("Simulation")
		sim.clock.paused = true
		sim.step(int(OS.get_cmdline_user_args()[0]))
	if frames == 6:
		root.get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[1])
		return true
	return false
