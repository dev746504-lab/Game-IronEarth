class_name CombatManager
extends Node

# The player's weapons in Play mode, the ambush window, grenades/explosions, and damage to the player.
# GDD combat flow: shoot from concealment → 2× damage and 5 s before enemies return fire → retreat underground.

const WEAPON_ORDER: Array[int] = [Constants.WeaponType.SPEAR, Constants.WeaponType.SKS, Constants.WeaponType.GRENADE]
const ALERT_RADIUS: float = 45.0      # enemies this close react to a gunshot/explosion
const SHOT_EXPOSURE: float = 15.0     # GDD: SKS "increases exposure by 15%"
const GRENADE_EXPOSURE: float = 20.0
const GRENADE_FUSE: float = 1.0
const MELEE_FACING_DOT: float = 0.3

var play: PlayController
var spawner: EnemySpawner
var survival: SurvivalManager
var weapon_index: int = 1  # SKS
var ambush_remaining: float = 0.0
var ambush_active: bool:
	get: return ambush_remaining > 0.0

func _process(delta: float):
	if ambush_remaining > 0.0:
		ambush_remaining -= delta
		if ambush_remaining <= 0.0:
			EventBus.ambush_ended.emit()

func current_weapon() -> int:
	return WEAPON_ORDER[weapon_index]

func cycle_weapon():
	weapon_index = (weapon_index + 1) % WEAPON_ORDER.size()

func weapon_label() -> String:
	var w := current_weapon()
	var weapon_name: String = Constants.WEAPON_DATA[w]["name"]
	match w:
		Constants.WeaponType.SKS: return "%s (%d)" % [weapon_name, int(survival.stats[Constants.Stat.AMMO])]
		Constants.WeaponType.GRENADE: return "%s (%d)" % [weapon_name, GameManager.resources.get("grenade", 0)]
	return weapon_name

# Returns a status message when the shot can't happen, otherwise "".
func fire() -> String:
	var c := play.character
	if c == null: return ""
	var w := current_weapon()
	var data: Dictionary = Constants.WEAPON_DATA[w]
	if w == Constants.WeaponType.SKS:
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
		Constants.WeaponType.SKS: _shoot(c, data, mult)
		Constants.WeaponType.GRENADE: _throw(c, data, mult)
	if loud:
		survival.modify(Constants.Stat.EXPOSURE, SHOT_EXPOSURE if w == Constants.WeaponType.SKS else GRENADE_EXPOSURE)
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
	Effects.muzzle_flash(c.get_parent(), c.global_position + Vector3(0, 1.3, 0))
	Effects.sound(c.get_parent(), c.global_position + Vector3(0, 1.3, 0), Effects.GUNSHOT)
	var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1], 1 | 4, [c.get_rid()])
	var hit := c.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is Enemy:
		hit["collider"].take_damage(data["damage"] * mult)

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
			e.take_damage(damage * (1.0 - 0.5 * d / radius))
	var player := spawner.get_player()
	if player and player.global_position.distance_to(pos) < radius:
		damage_player(damage * 0.5, "Lựu đạn")

func damage_player(amount: float, cause: String = "Trúng đạn"):
	var c := play.character
	if c == null: return
	c.take_damage(amount, cause)
	EventBus.player_damaged.emit(amount)
