extends Node3D
# Close-up of the imported character models (windowed):
#   godot --path . --write-movie /tmp/m.png --fixed-fps 30 --quit-after 10 res://tests/model_check.tscn [-- angle distance]

func _ready():
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.58)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	ground.material_override = WorldRenderer.make_soil_material("excavated_soil_wall")
	add_child(ground)
	var files := Array(DirAccess.get_files_at("res://assets/characters")).filter(func(f): return f.ends_with(".glb"))
	var x := -(files.size() - 1) / 2.0
	for f in files:
		var m: Node3D = load("res://assets/characters/" + f).instantiate()
		m.position = Vector3(x, 0, 0)
		add_child(m)
		x += 1.0
	var args := OS.get_cmdline_user_args()
	var angle := float(args[0]) if args.size() > 0 else 15.0
	var dist := float(args[1]) if args.size() > 1 else 3.2
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.4, 0) + Vector3(sin(deg_to_rad(angle)), 0, cos(deg_to_rad(angle))) * dist
	cam.fov = 45
	add_child(cam)
	cam.look_at(Vector3(0, 1.0, 0))
