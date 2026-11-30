extends Node3D
# Plays one Mixamo animation on every character model (windowed):
#   godot --path . --write-movie /tmp/a.png --fixed-fps 30 --quit-after 40 res://tests/anim_check.tscn -- <anim> [angle] [distance] [mode]
# mode: direct (remap paths only) | retarget (Godot humanoid retarget, once set up)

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
	var args := OS.get_cmdline_user_args()
	var anim_name := args[0] if args.size() > 0 else "rifle_walk"
	var src: Node = load("res://assets/animations/mixamo/%s.fbx" % anim_name).instantiate()
	var src_player: AnimationPlayer = src.get_node("AnimationPlayer")
	var anim: Animation = src_player.get_animation(src_player.get_animation_list()[0]).duplicate()
	anim.loop_mode = Animation.LOOP_LINEAR
	for t in anim.get_track_count():
		anim.track_set_path(t, NodePath("Human_rig/" + String(anim.track_get_path(t))))
	var lib := AnimationLibrary.new()
	lib.add_animation("a", anim)
	var files := Array(DirAccess.get_files_at("res://assets/characters")).filter(func(f): return f.ends_with(".glb"))
	var x := -(files.size() - 1) / 2.0
	for f in files:
		var m: Node3D = load("res://assets/characters/" + f).instantiate()
		m.position = Vector3(x, 0, 0)
		add_child(m)
		var p := AnimationPlayer.new()
		m.add_child(p)
		p.add_animation_library("", lib)
		p.play("a")
		x += 1.0
	var angle := float(args[1]) if args.size() > 1 else 30.0
	var dist := float(args[2]) if args.size() > 2 else 4.6
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.3, 0) + Vector3(sin(deg_to_rad(angle)), 0, cos(deg_to_rad(angle))) * dist
	cam.fov = 45
	add_child(cam)
	cam.look_at(Vector3(0, 0.9, 0))
