class_name CharacterStats
extends Resource

@export var id: String
@export var display_name: String
@export var hp: float = 100.0
@export var max_hp: float = 100.0
@export var stamina: float = 100.0
@export var max_stamina: float = 100.0
@export_range(1, 5) var dig_speed: int = 1
@export_range(1, 5) var combat_skill: int = 1
@export_range(1, 5) var stealth: int = 1
@export var equipped_weapon: int = Constants.WeaponType.SPEAR
