extends Node3D
# Close-up of the humans (model + Mixamo animation + props), for visual checks (windowed):
#   godot --path . --write-movie /tmp/p.png --fixed-fps 30 --quit-after 45 res://tests/people_check.tscn [-- angle [distance]]
# Row: Ba Mười walking (slung rifle), Chị Tư digging, Hai Lúa aiming, Hai Lúa crouched (armed),
#      soldier A walking armed, soldier B aiming, Chị Tư crawling.

var _walkers: Array[Node3D] = []

func _ready():
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.52)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	ground.material_override = WorldRenderer.make_soil_material("excavated_soil_wall")
	add_child(ground)
	var people := [
		["guerrilla", "ba_muoi", "walk"], ["guerrilla", "chi_tu", "dig"], ["guerrilla", "hai_lua", "aim"],
		["guerrilla", "hai_lua", "crouch"], ["soldier", "soldier_a", "walk"], ["soldier", "soldier_b", "aim"], ["guerrilla", "chi_tu", "crawl"],
	]
	for i in people.size():
		var holder := Node3D.new()  # moves for walkers (Humanoid picks the clip from real movement)
		add_child(holder)
		holder.position = Vector3(-3.0 + i * 1.2, 0, 0)
		var h := Humanoid.new()
		holder.add_child(h)
		h.set_look(people[i][0], Color.WHITE, people[i][1])
		match people[i][2]:
			"walk": _walkers.append(holder)
			"crawl":
				h.crawling = true
				_walkers.append(holder)
			"dig": h.action = "dig"
			"aim": h.aim_for(999.0)
			"crouch":
				h.crouching = true
				h.armed = true
	var args := OS.get_cmdline_user_args()
	var angle := float(args[0]) if args.size() > 0 else 20.0
	var dist := float(args[1]) if args.size() > 1 else 5.2
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.3, 0) + Vector3(sin(deg_to_rad(angle)), 0, cos(deg_to_rad(angle))) * dist
	cam.fov = 45
	add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))

func _process(_delta: float):
	for w in _walkers:  # walk back and forth over 1.5 m, facing the way they go
		var t := Time.get_ticks_msec() / 1000.0 * 0.6
		w.position.z = sin(t) * 0.75
		w.rotation.y = 0.0 if cos(t) > 0.0 else PI
