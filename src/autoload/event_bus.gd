extends Node

# Grid events
signal cell_dug(position: Vector3i, soil_type: int)  # soil_type = ORIGINAL soil, before it became TUNNEL
signal cell_reinforced(position: Vector3i)
signal room_built(position: Vector3i, room_type: int)
# NOTE: tile_dug carries the ORIGINAL soil type (before it became TUNNEL)

# Character events
signal character_selected(character: Node3D)
signal character_died(character: Node3D)
signal character_task_completed(character: Node3D, task: String)

# Combat events
signal ambush_started()
signal ambush_ended()
signal enemy_killed(enemy: Node3D)
signal trap_triggered(trap: Node3D, enemy: Node3D)
signal player_damaged(amount: float)
signal entrance_detected(cell: Vector3i)  # a scout dog sniffed out a tunnel entrance
signal sweep_started(from_side: String)    # trận càn: a line of soldiers combs the whole area
signal sweep_ended()
signal bombing_started()  # Vịnh Mốc: the daily bombing run
signal camp_progress(camp: int, fraction: float)  # capturing an enemy stronghold (0–1)
signal camp_captured(camp: int)                   # that side is ours now
signal hunt_started(target: Vector3, reason: String)  # đi lùng: a squad searches around a spot
signal sniper_aiming(sniper: Node3D)  # a sniper has the player in its sights
signal weather_changed(raining: bool)
signal moonless_night()  # a night without the moon: soldiers see worse
signal tank_arrived()  # a tank has rolled in
signal airdrop_started()  # paratroopers coming down
signal forager_hit(character: Node3D)     # a forager ran into a patrol near the entrance

# Survival events
signal stat_changed(stat: int, old_value: float, new_value: float)
signal stat_critical(stat: int)  # below 20%
signal day_changed(day: int)
signal hour_changed(hour: int)  # hours since dawn, 1–23
signal phase_changed(is_night: bool)
signal exposure_raid_triggered()

# UI events
signal action_mode_changed(mode: String)  # "dig", "build", "fight", "none"
signal view_mode_changed(is_command: bool)  # command (top-down) ↔ first-person/third-person
signal build_menu_opened()
signal build_menu_closed()

# Game state
signal game_started()
signal game_over(won: bool)
signal air_openings_short(have: int, needed: int)  # tunnels outgrew their air openings: air starts draining
signal game_paused()
signal game_resumed()
