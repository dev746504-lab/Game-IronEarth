class_name CombatManager
extends Node

# The player's weapons in Play mode, the ambush window, grenades/explosions, and damage to the player.
# GDD combat flow: shoot from concealment → 2× damage and 5 s before enemies return fire → retreat underground.

const BURST_GAP: float = 2.0  # loud shots closer together than this count once for exposure (an AK burst)
const ALERT_RADIUS: float = 45.0      # enemies this close react to a gunshot/explosion
const SHOT_EXPOSURE: float = 15.0     # GDD: SKS "increases exposure by 15%"
const GRENADE_EXPOSURE: float = 20.0
const GRENADE_FUSE: float = 1.0
const MELEE_FACING_DOT: float = 0.3

var play: PlayController
var spawner: EnemySpawner
var survival: SurvivalManager
var weapon_index: int = 1  # the rifle
var gun: int = Constants.WeaponType.SKS  # which rifle is carried (GameManager settings)
var trigger_held: bool = false  # fire button down: automatic weapons keep firing
var _shot_cooldown: float = 0.0
var _last_loud: float = -100.0
var ambush_remaining: float = 0.0
var ambush_active: bool:
	get: return ambush_remaining > 0.0

func _process(delta: float):
	_shot_cooldown -= delta
	if trigger_held and _shot_cooldown <= 0.0 and Constants.WEAPON_DATA[current_weapon()].get("auto", false):
		fire()
	if ambush_remaining > 0.0:
		ambush_remaining -= delta
		if ambush_remaining <= 0.0:
			EventBus.ambush_ended.emit()

# Spear, the carried rifle, grenades
func weapon_order() -> Array[int]:
	return [Constants.WeaponType.SPEAR, gun, Constants.WeaponType.GRENADE]

func current_weapon() -> int:
	return weapon_order()[weapon_index]

func cycle_weapon():
	weapon_index = (weapon_index + 1) % weapon_order().size()

func is_gun(w: int) -> bool:
	return w in Constants.GUNS

func weapon_label() -> String:
	var w := current_weapon()
	var weapon_name: String = Constants.WEAPON_DATA[w]["name"]
	match w:
		Constants.WeaponType.SKS, Constants.WeaponType.AK, Constants.WeaponType.MOSIN:
			return "%s (%d)" % [weapon_name, int(survival.stats[Constants.Stat.AMMO])]
		Constants.WeaponType.GRENADE: return "%s (%d)" % [weapon_name, GameManager.resources.get("grenade", 0)]
	return weapon_name

# Returns a status message when the shot can't happen, otherwise "".
func fire() -> String:
	var c := play.character
	if c == null: return ""
	var w := current_weapon()
	var data: Dictionary = Constants.WEAPON_DATA[w]
	if _shot_cooldown > 0.0: return ""  # still working the bolt / between rounds
	_shot_cooldown = data.get("interval", 0.3)
	if is_gun(w):
		if survival.stats[Constants.Stat.AMMO] < 1.0: return "Hết đạn"
		survival.modify(Constants.Stat.AMMO, -1.0)
	elif w == Constants.WeaponType.GRENADE:
		if GameManager.resources.get("grenade", 0) < 1: return "Hết lựu đạn"
		GameManager.add("grenade", -1)

	var concealed := not spawner.any_attacking()
	var loud: bool = data["noise"] > 0
	if concealed and loud and not ambush_active:
		ambush_remaining = Constants.AMBUSH_WINDOW_SECONDS
		EventBus.ambush_started.emit()
	var mult := 0.8 + 0.1 * c.stats.combat_skill  # GDD: combat skill = damage multiplier
	if ambush_active or (concealed and not loud):  # ambush shots and silent kills
		mult *= Constants.AMBUSH_DAMAGE_MULTIPLIER

	match w:
		Constants.WeaponType.SPEAR: _melee(c, data, mult)
		Constants.WeaponType.GRENADE: _throw(c, data, mult)
		_: _shoot(c, data, mult)
	if loud:
		var now := Time.get_ticks_msec() / 1000.0
		if w == Constants.WeaponType.GRENADE or now - _last_loud > BURST_GAP:
			survival.modify(Constants.Stat.EXPOSURE, GRENADE_EXPOSURE if w == Constants.WeaponType.GRENADE else SHOT_EXPOSURE)
		_last_loud = now
		spawner.alert_all(c.global_position, ALERT_RADIUS)
	return ""

func _aim_ray(range_m: float) -> Array[Vector3]:
	var cam := play.camera
	var centre := cam.get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(centre)
	return [from, from + cam.project_ray_normal(centre) * range_m]

func _shoot(c: GameCharacter, data: Dictionary, mult: float):
	c.body_mesh.aim_for(2.0)  # rifle up to the shoulder; lowered 2 s after the last shot
	c.body_mesh.play_action("rifle_fire")
	var ray := _aim_ray(data["range"])
	var spread: float = data.get("spread", 0.0) * (0.35 if play.scoped else 1.0)
	if spread > 0.0:  # random error inside a cone around the aim
		var basis := play.camera.global_basis
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var dir := (ray[1] - ray[0]).normalized()
		dir = (dir + basis.x * cos(a) * r + basis.y * sin(a) * r).normalized()
		ray[1] = ray[0] + dir * data["range"]
	Effects.muzzle_flash(c.get_parent(), c.global_position + Vector3(0, 1.3, 0))
	var shot := Effects.GUNSHOT_AK if gun == Constants.WeaponType.AK else (Effects.GUNSHOT_MOSIN if gun == Constants.WeaponType.MOSIN else Effects.GUNSHOT)
	Effects.sound(c.get_parent(), c.global_position + Vector3(0, 1.3, 0), shot)
	var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1], 1 | 4, [c.get_rid()])
	var hit := c.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is Enemy:
		hit["collider"].take_damage(data["damage"] * mult)
	play.kick(data.get("recoil", 0.02))

func _melee(c: GameCharacter, data: Dictionary, mult: float):
	c.body_mesh.play_action("stab")
	var forward := -play.camera.global_transform.basis.z
	forward = Vector3(forward.x, 0, forward.z).normalized()
	var best: Enemy = null
	for e in spawner.enemies:
		var to := e.global_position - c.global_position
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() < data["range"] and forward.dot(flat.normalized()) > MELEE_FACING_DOT:
			if best == null or flat.length() < (best.global_position - c.global_position).length():
				best = e
	if best:
		best.take_damage(data["damage"] * mult)

func _throw(c: GameCharacter, data: Dictionary, mult: float):
	c.body_mesh.play_action("grenade_throw")
	var ray := _aim_ray(data["range"])
	var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1], 1, [c.get_rid()])
	var hit := c.get_world_3d().direct_space_state.intersect_ray(query)
	var target: Vector3 = hit["position"] if not hit.is_empty() else Vector3(ray[1].x, 0.0, ray[1].z)
	await get_tree().create_timer(GRENADE_FUSE).timeout
	explode(target, data["damage"] * mult, data["aoe"])

# Damage falls off to half at the edge. Hurts the player too if they're inside the blast.
func explode(pos: Vector3, damage: float, radius: float):
	Effects.explosion(spawner, pos)
	for e: Enemy in spawner.enemies.duplicate():
		var d := e.global_position.distance_to(pos)
		if d < radius:
			e.take_damage(damage * (1.0 - 0.5 * d / radius), true)  # blasts go through armour
	var player := spawner.get_player()
	if player and player.global_position.distance_to(pos) < radius:
		damage_player(damage * 0.5, "Lựu đạn")

func damage_player(amount: float, cause: String = "Trúng đạn"):
	var c := play.character
	if c == null: return
	c.take_damage(amount, cause)
	EventBus.player_damaged.emit(amount)
