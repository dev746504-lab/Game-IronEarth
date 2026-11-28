extends Node

# Grid events
signal tile_dug(position: Vector2i, soil_type: int)  # soil_type = ORIGINAL soil, before it became TUNNEL
signal tile_reinforced(position: Vector2i)
signal room_built(position: Vector2i, room_type: int)

# Character events
signal character_selected(character: Node2D)
signal character_died(character: Node2D)
signal character_task_completed(character: Node2D, task: String)

# Combat events
signal ambush_started()
signal ambush_ended()
signal enemy_killed(enemy: Node2D)
signal trap_triggered(trap: Node2D, enemy: Node2D)

# Survival events
signal stat_changed(stat: int, old_value: float, new_value: float)
signal stat_critical(stat: int)  # below 20%
signal day_changed(day: int)
signal phase_changed(is_night: bool)
signal exposure_raid_triggered()

# UI events
signal action_mode_changed(mode: String)  # "dig", "build", "fight", "none"
signal build_menu_opened()
signal build_menu_closed()

# Game state
signal game_started()
signal game_over(won: bool)
signal game_paused()
signal game_resumed()
