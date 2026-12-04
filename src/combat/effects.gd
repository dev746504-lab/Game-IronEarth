class_name Effects
extends RefCounted

# Short-lived effects: light, glow, smoke, and positional sound.
# shortcut: light + glowing sphere + simple smoke particles; a real VFX pass can replace these

const GUNSHOT := "res://assets/audio/sfx/gunshot_sks.wav"
const GUNSHOT_AK := "res://assets/audio/sfx/gunshot_ak.wav"
const GUNSHOT_MOSIN := "res://assets/audio/sfx/gunshot_mosin.wav"
const EXPLOSION := "res://assets/audio/sfx/explosion.wav"

# One-shot 3D sound that frees itself. bus "Surface" = muffled when the player is underground.
static func sound(parent: Node, pos: Vector3, path: String, bus: String = "Master", volume_db: float = 0.0):
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.bus = bus
	p.volume_db = volume_db
	p.unit_size = 8.0
	p.max_distance = 120.0
	p.pitch_scale = randf_range(0.92, 1.08)
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

static func explosion(parent: Node, pos: Vector3):
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + Vector3(0, 0.5, 0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 12.0
	light.omni_range = 12.0
	root.add_child(light)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.2
	sphere.height = 2.4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.55, 0.2)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.5, 0.15)
	material.emission_energy_multiplier = 4.0
	sphere.material = material
	ball.mesh = sphere
	root.add_child(ball)
	sound(parent, pos, EXPLOSION, GameAudio.SURFACE_BUS, 4.0)
	_smoke(root)
	var tween := root.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.6)
	tween.parallel().tween_property(ball, "scale", Vector3.ONE * 2.2, 0.35)
	tween.parallel().tween_property(ball, "transparency", 1.0, 0.6)
	tween.tween_interval(3.0)  # let the smoke drift before freeing
	tween.tween_callback(root.queue_free)

static func _smoke(parent: Node3D):
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.amount = 24
	smoke.lifetime = 3.0
	smoke.direction = Vector3.UP
	smoke.spread = 60.0
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 4.0
	smoke.gravity = Vector3(0.3, 0.6, 0)
	smoke.damping_min = 1.5
	smoke.damping_max = 2.5
	smoke.scale_amount_min = 1.5
	smoke.scale_amount_max = 3.0
	var quad := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.3, 0.27, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = m
	smoke.mesh = quad
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	smoke.color_ramp = fade
	parent.add_child(smoke)
	smoke.emitting = true

static func muzzle_flash(parent: Node, pos: Vector3):
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 6.0
	light.omni_range = 6.0
	parent.add_child(light)
	light.global_position = pos
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.08)
	tween.tween_callback(light.queue_free)
