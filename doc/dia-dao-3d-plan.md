# Địa Đạo: Iron Earth — 3D Technical Plan

> **Single source of truth for the MVP.** Supersedes `dia-dao-technical-plan.md` (2D pixel-art plan),
> whose game rules (stats, soil, rooms, weapons, enemies, 15-day MVP) still apply unless changed here.
> Game design source: *Địa Đạo Iron Earth — Game Design Document.docx* (English), except the 2D/pixel-art parts.

## 1. Why 3D

The goal is **"cảm giác chân thật"** — the player should feel physically present in the tunnels:
dark, cramped, enemy footsteps overhead, then surfacing into real-looking rice fields and jungle at night.
Inspired by the feel of realistic military shooters; **not** copying any specific game's look, UI or characters.

Realism budget, in order of value per effort: **lighting & darkness → sound → camera closeness → models/textures.**

## 2. Decisions

| Topic | Decision | Why |
|---|---|---|
| Engine | Godot 4.7, GDScript, **Mobile** renderer | Already installed and used; Mobile renderer is the realistic ceiling for mid-range Android |
| Orientation | **Landscape** 1280×720 base, `expand` | Shooter-style touch controls need landscape |
| Game modes | **Day = Command mode**, **Night = Play mode** | Day: manage squad top-down; night: become one fighter for immersion |
| World | 3D grid, cell = **2 m** cube, 32×32 cells × **6 depth layers** | Reuses grid logic, cheap on mobile, easy tap-to-cell in command mode |
| Underground pathfinding | `AStar3D` over dug cells (`WorldGrid.astar`) | No navmesh rebakes when digging |
| Surface movement (night) | `CharacterBody3D` + `NavigationRegion3D` for enemies | Free 3D movement where it matters |
| Command view | Tilted perspective camera + **layer cutaway** (hide layers above the viewed one) | See tunnels through the earth |
| Play view | Third-person over-the-shoulder, virtual joystick + look drag + fire/crouch buttons | "Being there" |
| Save | JSON via `FileAccess` (seed + changed cells + squad + stats), temp-file + rename | Unchanged from 2D plan |
| Targets | **30 FPS** mid-range Android, **APK < 150 MB** | Realistic 3D can't meet the 2D plan's 60 FPS / 50 MB |

## 3. Coordinates

- Cell `Vector3i(x, y, z)`: x/z horizontal, **y = depth layer, 0 = surface layer, grows downward**.
- World centre of a cell: `((x+0.5)·2, −(y+0.5)·2, (z+0.5)·2)` → the ground surface is world `y = 0`.
- Digging a layer-0 cell makes a tunnel **entrance**.
- Rooms: 3×3 footprint on x/z within one layer.

## 4. Structure (what exists so far)

```
project.godot
src/autoload/constants.gd        # class_name Constants (not autoload); grid + game data
src/autoload/event_bus.gd        # autoload EventBus (cell_dug carries ORIGINAL soil)
src/world/grid/world_grid.gd     # WorldGrid: cells, generate(seed), dig, rooms, AStar3D
src/world/grid/world_renderer.gd # WorldRenderer: noise-displaced chunk meshes + trimesh collision, cutaway
src/input/command_camera.gd      # CommandCamera: pan / pinch (wheel on desktop)
src/input/touch_input.gd         # TouchInput: tap / long-press → cell on viewed layer
src/world/game_world.gd          # wires everything, starting base, layer ▲/▼ buttons
src/autoload/game_manager.gd     # autoload GameManager: resources, can_afford/spend/add, dig yields
src/world/rooms/room_manager.gd  # RoomManager: placement ghost, place(), room visuals, cutaway visibility
src/ui/menus/build_menu.gd       # BuildMenu: room buttons with costs
src/survival/day_night_cycle.gd  # DayNightCycle: time, hour/day signals, sun/moon/sky lighting
src/survival/survival_manager.gd # SurvivalManager: 6 stats, daily/hourly rules, forage loot
src/ui/hud/hud.gd                # SurvivalHud: day/clock + stat bars
src/input/play_controller.gd     # PlayController: TPS camera rig, joystick/look input, noise, exposure, lamp
src/ui/hud/joystick_visual.gd    # draws the virtual joystick
src/world/surface_scenery.gd     # ground, rice paddy, tree line, world walls (placeholder meshes)
src/world/loot_manager.gd        # daily loot spots + pickup
src/world/game_audio.gd          # GameAudio: ambience + Surface bus low-pass underground
src/characters/humanoid.gd       # Humanoid: MakeHuman GLB + Mixamo mocap clips + props (rifle/hoe/nón lá) + footstep/dig sounds
assets/shaders/foliage.gdshader  # alpha-cut cards with wind sway
assets/audio/sfx/*.wav           # synthesized by tools/gen_sfx.py (replace with recordings anytime)
src/enemies/enemy.gd             # Enemy: patrol/investigate/attack AI, senses, shooting, dog sniffing
src/enemies/enemy_spawner.gd     # EnemySpawner: daily escalation, alerts, raids (bombs + reinforcements)
src/combat/combat_manager.gd     # CombatManager: player weapons, ambush window, explosions, player damage
src/combat/trap_manager.gd       # TrapManager: punji/tripwire placement and triggering
src/combat/effects.gd            # explosion + muzzle flash (light + glow placeholder)
src/main.gd + scenes/main.tscn   # entry: main menu ↔ game world (restart / back to menu)
src/ui/menus/main_menu.gd        # MainMenu: title, buttons, memorial panel
src/ui/menus/game_over_screen.gd # GameOverScreen: win/lose overlay (runs while paused)
src/ui/menus/pause_menu.gd       # PauseMenu: Chơi tiếp / Lưu và về menu
src/autoload/save_manager.gd     # autoload SaveManager: JSON slot IO (GameWorld builds/applies the data)
scenes/characters/enemy.tscn     # capsule + rifle placeholder, collision layer 4
src/characters/character_data.gd # CharacterStats (Resource)
src/characters/character.gd      # GameCharacter: path following + dig timer
src/characters/squad_manager.gd  # SquadManager: starting squad, command_cell(), cutaway visibility
scenes/characters/character.tscn # capsule placeholder + Label3D name
tests/test_squad.*               # squad command tests (movement simulated manually)
tests/test_rooms.*               # resources + room placement tests
tests/test_survival.*            # day/night + stats + forage + death tests
tests/test_play.*                # Play mode with real physics: walls, climb out, noise, loot, exit
tests/test_combat.*              # weapons, ambush window, hearing, traps, dog, raid bombs, player death, forage danger
tests/test_game_flow.*           # menu → game → win → restart → lose → menu, leader, memorial, pause → save → continue (own test files)
tests/test_save.*                # full save → load round-trip, auto-save, corrupt/version, game-over delete (own test file)
scenes/game/game_world.tscn      # + WorldEnvironment (sky, fog, ACES) + sun with shadows
tests/test_world_grid.*          # unit tests (headless)
tests/visual_check.*             # screenshot scene: dug tunnel + cutaway layer
assets/models/, assets/textures/ # Phase 9
```

Remaining folders from the 2D structure are reused as-is (`characters/`, `enemies/`, `combat/`, `survival/`, `ui/`, `data/`); `assets/sprites/` keeps only UI icons.

## 5. Phases

| # | Phase | Deliverable / test |
|---|---|---|
| 1 ✅ | **Foundation** | 3D grid, layered cutaway render, command camera, tap → cell (debug: tap digs), lighting/env |
| 2 ✅ | **Squad + digging (command)** | New game carves an entrance + 3×3 chamber on layer 1. 3 characters (capsules + name labels). Tap undug cell → idle character with the shortest AStar3D path walks beside it and digs (timer = soil time × 2/(1+dig_speed)); tap dug cell → nearest idle walks there. A cell can't be assigned twice. Characters above the cutaway layer are hidden |
| 2.5 ✅ | **Realism pass v1** (pulled forward from Phase 9) | Poly Haven CC0 PBR soil textures, world-space triplanar (cells blend into one mass); soil generated in noise veins instead of per-cell random; HDRI sky, AgX tonemap, glow, warm low sun. Still to do for realism: smooth/rough tunnel geometry instead of cubes, vegetation, character models |
| 3 ✅ | **Rooms + resources** | `GameManager` autoload inventory (start: 80 wood, 20 clay, 10 cloth…; digging clay +2 clay); resource bar; "Xây phòng" menu with costs (disabled if unaffordable); placement: tap → green/red ghost centred on the tap → "Xây ở đây" / "Hủy". Rooms only underground (layer ≥ 1), on fully dug 3×3, no overlap. Placeholder block + amber name per room. Long-press context menu (reinforce/trap) deferred to the phases that add those |
| 4 ✅ | **Day/night + survival** | 2-min days (06:00–18:00 day, then night), hourly ticks; sun arc → moonlight, sky/ambient/fog follow daylight. 6 stats in `SurvivalManager`: daily food −10/water −15 per living character, morale −5 (+5 with sleeping quarters), exposure −5 (+10 smoke without a kitchen); hourly air +10 if entrances ≥ ⌈tunnel cells/10⌉ else −5; damage at 0 food/water and air < 20; storage +50 food cap. Night "Đi kiếm ăn": nearest idle character walks to an entrance, is away 8 s, returns with food/water/wood/bamboo, exposure +16−2×stealth. Exposure 100 → raid signal, reset 40. HUD: day/clock + coloured stat bars; status toasts (critical stat, death, raid, impossible command). Death = hidden + excluded (memorial in Phase 7); all dead → game_over(false); day 16 → game_over(true). Dusk → Play-mode prompt moves to Phase 5 |
| 5 ✅ | **Play mode (night)** | "Vào vai" (day or night — daylight is riskier: exposure ×3, enemies see 32 m vs 12 m; picks the stealthiest idle character) → third-person SpringArm camera (surface: 2.6 m arm, 0.75 m shoulder offset, pivot 1.5 m; underground it blends to 1.7 m arm, 0.25 m offset, pivot 1.2 m so the arm fits under the 2 m ceiling; while climbing a shaft or mantling it swings up the shaft (pitch −1.15, 2.2 m arm, no offset) and looks down it; nón lá hidden below ground; body hidden when the arm is pulled < 0.9 m → first-person in tight spots). Left half = virtual joystick, right half = drag to look; WASD/Space for desktop. Soil GridMaps have collision; gravity; "Leo" (hold) climbs shafts and out of entrances; when the chest passes the top lip it mantles automatically (haul up against the wall, knee over, stand; rifle slung meanwhile; Mixamo `climb_top.fbx` at 1.5× ≈ 2.9 s: its hips travel is extracted as root motion and the node follows that path, starting hung 1.56 m below the lip; without the file, the climb + crouch clips, 0.7 s) onto the neighbouring floor/ground — towards the stick, else the camera direction; avoids stepping into another hole. "Đào" (hold; F on desktop) digs the neighbour cell ahead in the camera direction (4-way, player's layer; on the surface the ground cell ahead → new entrance), or the cell below when the camera looks steeply down (pitch < −0.75), or the cell overhead when it looks up (pitch > 0.3; from layer 1 that opens a new entrance) — same timer/yield as command digging, dig motion, noise 30; "Ngồi" (slower, quieter; underground it becomes a hands-and-knees crawl: Mixamo `crawl.fbx`, 0.9 m/s; camera pivot drops to 0.5 m, arm 1.5 m, view tilted 0.22 rad further down, camera 0.5 m to the right (sideways offset now ray-checked against walls everywhere) so the prone body sits left of centre; pose held when still, after the blend into it), "Đèn" oil lamp with shadows; underground the sky/ambient light fades out so only lamps light tunnels. Noise 0–100 (walk 35, crouch 12, climb 20, +25 lamp on surface); on the surface noise raises exposure (×3 in daylight). Surface: ground to the horizon, flooded rice paddy east, tree line, invisible walls. 6 loot spots per day (rice/water/scrap) with labels within 8 m; "Nhặt" within 1.8 m. "Đổi người", "Về chỉ huy" (only from inside a dug cell). Dusk/dawn status prompts |
| 5b ✅ | **Play HUD icons** | Buttons are icon-only (`assets/ui/icons/*.svg`, white line icons drawn for the game; label kept as tooltip). Thumb cluster bottom-right: Bắn (160 px) with the weapon button above it (icon per weapon + ammo count), Ngồi / Leo next to it, Đào / Nhặt further left; small 80 px grid top-right: Đổi người, Về chỉ huy, Bẫy chông, Đèn, Bẫy lựu đạn |
| 5c ✅ | **Living surface** | `SurfaceCover` (seeded, built by SurfaceScenery): short wild grass carpet over the play area (0.6 m spacing, drawn to 40 m, skipped on low-spec), 35 cogon-grass patches (1.5 m) and 90 bushes = hiding places — crouched inside one, enemy sight ×0.35 (on top of ×0.6 crouch); solid cover with collision that stops bullets and sight: 28 boulders, 12 fallen logs, 9 bomb craters (raised earth rim), 6 sandbag U-emplacements (~0.95 m), 4 ruined mud huts (broken walls, door gap, corner posts, slumped thatch roof), 8 haystacks by the paddy, 30 lone trees. Enemy sight line aims at 0.7 m on a crouched player (1.2 m standing), so waist-high cover hides you. Nothing on enemy entry strips; loot and patrol points avoid cover; enemies stuck on cover for 1.5 s pick a new waypoint. Digging a surface cell clears its plants and solid cover on/next to it (entrances stay climbable). MultiMesh per 16 m tile. Original Củ Chi countryside — genre-inspired, no assets/layouts from other games |
| 5d ✅ | **Mini map** | Play mode, top-left under the pause button (`src/ui/hud/mini_map.gd`, drawn in `_draw`): 150 px, north up, 60 m around the player — squad green dots, enemies red, player green arrow (camera facing), tunnels (any depth) and entrances; legend under it. Tap → full-screen map of the whole area (clearing, paddy, tunnels, entrances, everyone, 3 enemy strongholds = where patrols enter: west / north / south tree line) with a full legend; tap again to close. Tunnel columns cached, refreshed on cell_dug |
| 5e ✅ | **Committed character + squad mates** | "Vào vai" the first time (or after the played character falls) opens a picker (name, HP, stealth, combat, dig; fallen / foraging greyed out). The choice is locked until that character dies: "Vào vai" re-enters as them, "Đổi người" is gone; the lock is saved. Squad mates (`src/characters/squad_ai.gd`) each do their own job while the player is out, by best skill (`SquadAI.role_of`, shown in the picker and in the "Vào vai" status): **guard** (combat — Ba Mười) climbs the entrance nearest to them, takes the hiding spot (tall grass / bush) closest to it within 12 m, crouches, watches the nearest enemy, fires at anyone within 25 m or at anyone in sight once a fight is on, falls back below under 35% HP; **scout** (stealth — Hai Lúa) creeps between random hiding spots within 35 m of the entrance, waits 4–8 s at each, never opens fire, shoots back and slips underground when an enemy targets them, rests 20 s, goes out again; **worker** (digging — Chị Tư) stays below and keeps doing commands. Mates busy with a command are left alone. They no longer follow the player. Shots: shared ammo, every ~2 s, hit 50% × (0.8 + 0.1·combat), SKS damage × the same, alerts enemies, no extra exposure. Enemies pick the nearest guerrilla they can see — player or mate — and shoot them (mates can fall). Play ends → mates up top walk to the nearest entrance, climb down, and are free for orders |
| 5f ✅ | **Air fix** | Suffocation (air < 20%: 5 HP per in-game hour) now hurts only characters underground — not those on the surface or out foraging (it used to kill a squad standing in the open). The first hour the tunnels outgrow their openings (1 per 10 underground cells) a status warns: "Hầm thiếu lỗ thông hơi (have/needed cửa)…" (EventBus.air_openings_short) |
| 5g ✅ | **Fairer spotting** | Enemies need a moment to recognise someone in sight: 0.6 s face to face up to 3.0 s at the edge of their sight range (instant within 3 m); meanwhile they only walk over to look (INVESTIGATE), and the spot meter drains at half speed when you break line of sight. Once sure, they raise the rifle for 0.8 s before the first shot. Someone still in an entrance shaft (y < −0.3, head out) is seen at ×0.35 range |
| 5h ✅ | **Map-edge fix** | Earth faces come from solid cells, so a dug cell on the grid's side edge (or on the deepest layer) had no wall / floor beyond it and the player fell out of the world. WorldRenderer now adds the inward face of the imaginary cell past the edge (walls + collision). Safety net: a played character below the world returns to the last dug cell they stood in |
| 5i ✅ | **Smooth movement + scope** | Clip ground speeds measured from the Mixamo clips (planted foot speed): walk 1.46, rifle_walk 1.01, rifle_run 2.39, crouch_walk 0.52, crawl 0.44 m/s; playback = real speed / clip speed, clamped 0.5–2.4 (was 0.6–1.6 with guessed speeds → feet slid); rifle walk→run above 1.7 m/s, back below 1.4. Played character accelerates at 14 m/s², turns with exponential smoothing (~0.2 s), floor snap 0.35 m on bumpy floors; crouch speed 1.2. Scope ("Ngắm" button above the weapon, right mouse on desktop; SKS only — pressing it switches to the SKS): camera blends into the eye (1.55 m, 1.0 crouched) and zooms to FOV 22 in ~0.2 s, look sensitivity scales with zoom, body hidden, walk ×0.45, body faces the aim, rifle_aim pose; ScopeOverlay draws the black surround, lens-edge shadow, cross hairs with posts, range marks, red dot. Climbing / mantling / crawling or switching weapon drops the scope |
| 5j ✅ | **Giao việc** | "Giao việc" button in the command row and as an icon in the Play HUD (top right) opens a dialog: per mate, Canh gác / Trinh sát / Hậu cần toggles, ★ on the job their best skill suits. `SquadAI.roles` overrides `role_of`; a change applies at once (new spot; a worker heads home, others come out again). Saved with the game ("roles") |
| 5k ✅ | **Allied cells** | Two allied guerrilla cells in tunnels of their own (`SquadManager.ALLY_CELLS`, `GameWorld.ALLY_BASES`): Tổ Tây (entrance at cell 6,9) — Sáu Đởm (combat 4 → guard), Út Hoa (stealth 5 → scout); Tổ Nam (24,26) — Bảy Rạng (dig 4 → worker), Năm Lan (combat 4 → guard). Each base: an entrance over a 3×2 layer-1 chamber, carved at new game (and silently for older saves). A second SquadManager (`allies`, `is_player_squad = false`): no leader, their loss doesn't end the game, not commanded, not in the picker / Giao việc, no drain on the squad's food, water or ammo (own supplies). SquadAI runs them by role around their own entrance while the player is out; enemies target them; their deaths go on the memorial (morale −20). Mini map: green dots too; the big map labels "Hầm ta", "Tổ Tây", "Tổ Nam". Saved ("allies": hp, alive, cause, cell). New MakeHuman models: sau_dom, ut_hoa, bay_rang, nam_lan (`tools/blender/build_characters.py`, ~7.7–8.4k tris) |
| 6 ✅ | **Enemies + combat** | Escalation (latest phase whose start ≤ day): day 1 infantry 2–3, day 5 + scout dogs 3–5, day 8 + flamethrowers 4–7; they enter from the tree line. Enemy AI: PATROL → INVESTIGATE (heard: radius = noise × 0.3 m, ×0.7 at night; or a gunshot within 45 m) → ATTACK (seen: 32 m day / 12 m night, ×2 with lamp, ×0.6 crouched, 140° FOV, line-of-sight ray); shots every 1.6 s, hit chance 50% × crouch 0.6 × night 0.75 × (1 − 0.05·stealth). Straight-line steering that turns away from entrance holes (no navmesh: flat open surface). Scout dog sniffs entrances within 5 cells → exposure +10 once per entrance per day. Player weapons: spear (2.2 m, silent), SKS (crosshair ray, 45 m, 1 ammo, exposure +15), grenade (lands at crosshair ground point, 1 s fuse, 4 m blast, exposure +20, hurts the player too); damage × (0.8 + 0.1·combat). Ambush: first loud shot while no enemy is attacking → 5 s window, 2× damage, enemies hold fire; silent spear kills on unaware enemies also 2×. Traps (surface only, not on entrances): punji 10 bamboo → 30 + bleeding 5/s for 4 s; tripwire 1 grenade + 5 wire → 80 blast 3.5 m. Raid at exposure 100: 4 infantry near the entrances + 6 bombs over the tunnel area: 40 damage within 3 m on layers 0–1, layer 2+ safe, 60 to a player caught on the surface. Foragers returning with a patrol within 15 m of the entrance take 20 damage. Kill → morale +15 |
| 6b ✅ | **More enemies, sweeps and hunts** | Daily patrols doubled: day 1 4–6, day 5+ 6–9 (+dogs), day 8+ 8–12 (+flamethrowers); at most 18 enemies alive (`EnemySpawner.MAX_ENEMIES`). **Trận càn** (sweep) on days 2, 5, 8, 11, 14, 10 s after dawn: 8–12 (+day/3) soldiers enter in a line from the west, north or south, each walking its lane across the whole area in 10 m steps and detouring into the nearest hiding spot (≤ 7 m) at each step, then walking off the far side; status on start / end. **Đi lùng** (hunt): 3–4 soldiers (dogs from day 5) from the nearest edge to a spot — where an enemy was killed, the player (or an entrance) when exposure passes 60, or an entrance a dog sniffed out — then through the hiding spots and entrances within 15 m, then back to patrolling; 40 s cooldown. Sweepers and hunters search: sight ×1.25 and a crouched guerrilla in cover is seen at ×0.6 instead of ×0.35. Enemies on orders skip a route point blocked by a hole or cover instead of dropping their orders. Squad mates steer around entrance holes on the ground |
| 6c ✅ | **Settings + more guns** | "Cài đặt" in the main menu and the pause menu (`src/ui/menus/settings_menu.gd`, saved by GameManager in `user://settings.cfg`; tests use `use_test_settings()`): **quality** Tự động / Thấp / Trung bình / Cao — low = the low-spec path, medium = shadows + 0.8 render scale, no short-grass carpet, high = everything at full resolution; shadows / render scale apply at once, grass on the next load; auto = low on a software renderer, else high. **Character**: "Chọn khi vào vai" or a squad member, committed from the start of a new game (in a running game only while nobody is committed). **Gun carried**: SKS (semi-auto 0.35 s, 40 dmg, 45 m, scope 22° FOV), AK-47 (automatic while the fire button is held, 0.11 s, 30 dmg, 40 m, spread 0.035 rad, iron-sight zoom 45° without the lens overlay), Mosin-Nagant sniper (1.5 s bolt, 100 dmg, 90 m, no spread, PU scope 9° FOV). Weapon cycle = spear / carried gun / grenade. Spread ×0.35 when aiming. Shots closer than 2 s apart count once for exposure (a burst). Rifle props per gun on the back and in the hands (AK: curved magazine, gas tube; Mosin: long stock, bolt, scope); HUD icons ak / mosin |
| 6d ✅ | **Strongholds: taking ground** | Rule: an enemy stronghold the guerrillas take makes that side ours. `src/enemies/enemy_camps.gd`: Cứ điểm Tây (−24, 32), Bắc (32, −24), Nam (32, 88) — sandbag ring with a gate towards the clearing, tent, flag; garrison 4 (5 from day 5, 6 from day 8) patrolling within 9 m, topped up each morning (daily patrols are replaced, garrisons stay). Capture: no living enemy within 15 m and one of the squad on the ground within 6 m of the flag for 8 s (progress drains at half speed otherwise; status shows %). Taken: patrols, sweeps and hunts no longer come from that side (`EnemySpawner._open_sides`), stores +20 ammo, +15 food, +1 grenade, morale +20, our red flag with the gold star; the map shades a 25 m zone green ("Đã chiếm"). All three taken → early win (the area is liberated); surviving to day 16 still wins. Saved ("camps"). Ground cover keeps 10 m clear around the camps. Enemy cap 26 (garrisons included); soldiers aren't drawn beyond 90 m |
| 6e ✅ | **Battle zones (đặc khu)** | "Chơi mới" opens a zone picker (`src/world/zones.gd`, `GameManager.zone_id`, saved as "zone"; "Tiếp tục" reads it before the world is built). **Củ Chi** — red earth, paddy, broadleaf trees; balanced. **Rừng Sác** (Cần Giờ) — mud ground, brackish swamp with 45 mangroves on stilt roots standing in it, mangrove ring, thick greenish fog; laterite/rock → clay (easy digging), enemy sight ×0.8, sweeps every 2 days. **Vịnh Mốc** (Vĩnh Linh) — sandy ground, a beach and the sea to the east (not walkable: patrols, loot stay ashore), casuarina trees; soft → laterite, clay → rock (slow digging), a bombing run every noon (8 bombs on the tunnels: dig deep), patrols ×0.7. **Bến Tre** — greener grass, a canal with coconut palms on both banks before the paddies, coconut ring; laterite → soft, rock → root, patrols ×1.2. Per zone: ground (outer slabs and the grid's surface cap), water, tree kit (`SurfaceScenery.tree_parts`, also SurfaceCover's lone trees), grass tint, fog, soil remap, patrol ×, sweep interval, sight ×, daily bombing; the map names and colours the water |
| 6f ✅ | **Supplies on the ground** | `LootManager`: 12 spots a day (was 6), about a third of them 11–22 m outside enemy strongholds still standing (mostly ammo / grenades / first aid: rich and dangerous); a killed soldier leaves an ammo crate 40% of the time. Nine kinds with their own props: Bao gạo (food +12–22), Lu nước (water +18–28), Phế liệu (metal, wire), Hòm đạn (ammo +8–15), Túi cứu thương (+35 HP to whoever picks it up), Hòm lựu đạn (+1–2), Bó tre (bamboo, wood), Bom lép (gunpowder +3–5, metal; exposure +6 instead of +3), Dù rơi (cloth, wire). Names show within 8 m. Mini map and big map show supplies as yellow squares; the big map legend wraps |
| 6g ✅ | **Polish pass: performance, look, HUD, map, menu, tactics, motion** | Performance: enemy perception (raycasts per target) every ~0.1 s (jittered, first look at once) instead of every tick; the mini map redraws at 10 Hz; the weapon icon reloads only on change; soldiers farther than 90 m from the camera stop animating; file logging off. Look: colour grading contrast 1.12, saturation 1.08, stronger sun scatter in the fog. HUD: the status line moved to the top centre (wraps at 560 px) so it no longer runs under the action buttons; the debug fps line sits small and dim at the bottom-left, under the UI layer (the big map covers it). Map: the player's view cone (camera FOV) on both maps; strongholds on the small map too. Main menu: an in-game frame (two guerrillas against the evening sun, `assets/ui/menu_bg.jpg`, rendered with `visual_check … --nohud`) under a dark left gradient, menu in a left column that fits 720 px. Tactics: a soldier who makes contact radios those within 30 m (they come to look); in a firefight soldiers sidestep left/right every 1.2–2.5 s at 0.6× speed, turning back at holes or when stuck instead of dropping the fight. Motion: muzzle climb on each shot (SKS 0.025, AK 0.015, Mosin 0.06 rad, eases back), bodies lean into turns (up to 0.14 rad) |
| 7 ✅ | **Permadeath + win/lose + menu** | `main.tscn` is the entry scene: menu (Chơi mới / Tiếp tục — disabled until Phase 8 / Tưởng niệm) on a darkened laterite texture. Deaths record a cause (đói, khát, ngạt thở, trúng đạn, bom, lửa, lựu đạn). Leader (Ba Mười) death: morale −30 instead of −20, highest remaining combat skill takes over. End screen (win at day 16 = survived 15 days / lose when all are dead) pauses the game, lists survivors and this run's fallen, "Chơi lại" / "Về menu". Memorial wall: `user://memorial.json` (temp file + rename), newest first, kept across playthroughs; only games started from the menu record (tests/scenes run alone don't). Per-character inventory drop deferred: there is no per-character inventory |
| 8 ✅ | **Save/load** | `SaveManager` autoload: one JSON slot `user://save.json`, version-checked, temp file + rename, corrupt/other-version → treated as no save. Saved: seed (undug soil regenerates), dug cells (entrance/reinforcement), rooms, surface traps, 6 stats, resources, squad (hp, stamina, alive, leader, death cause, cell — someone outside goes back to an entrance), day + time, this run's fallen, sniffed entrances, weapon. Loading reopens cells silently (no yields/signals) before rendering; patrols and loot respawn fresh. Auto-save every morning; ‖ button → pause menu (Chơi tiếp / Lưu và về menu); app backgrounded / Android back → save + pause (GDD auto-pause). "Tiếp tục" on the menu when a save exists; "Chơi mới" replaces it; game over deletes it. Only games started from the menu save (tests/scenes alone never write) |
| 9 ✅ | **Realism art pass** | Earth is meshed, not GridMap boxes: only exposed faces (tunnel walls/floors/ceilings, map edge, layer caps), each a 3×3 grid displaced by world-space noise (±0.22 m sideways, ±0.06 m vertically; shared vertices move together → watertight; ground edge pinned flat to meet the outer slabs); 8×8-cell chunks per layer, rebuilt around each dug cell; trimesh collision from the same meshes. People: real human models + motion capture. `tools/blender/build_characters.py` builds 5 CC0 MakeHuman figures in Blender/MPFB with the Mixamo-compatible rig (`assets/characters/*.glb`: ba_muoi, chi_tu, hai_lua; soldier_a/b with fatigues, boots, M1 helmet; decimated to ~7–8k tris guerrillas, ~19k soldiers; textures ≤1024 WebP). 18 Mixamo clips (`assets/animations/mixamo/*.fbx`, list in `doc/mixamo-download-list.md`) play directly on them — bone names match, only the track path is remapped to `Human_rig/Skeleton3D` (the ladder clip's hips, baked ~1 m to the side, are re-centred over the feet); the library is built once and cached. `Humanoid` picks the clip from real movement (idle/walk, rifle idle/walk/run, crouch, crawl, aim, dig, climb) with 0.2 s blends and plays one-shots (rifle_fire, stab, grenade_throw, hit, death; corpses stay 4 s). Props on bones: nón lá, slung SKS (back), two-handed rifle / cuốc placed between the hands each frame; guerrillas are armed in Play mode, soldiers always. Close-up check: `tests/people_check.tscn`. Foliage: rice and tree canopies are crossed alpha cards with textures painted at startup + wind-sway shader. Audio: synthesized WAVs (`tools/gen_sfx.py`): footsteps per foot plant, dig per hoe stroke (clink in rock/laterite), gunshots, explosions; 3D positional; crickets at night, wind by day; a "Surface" bus low-passes surface sounds as the player goes underground. Explosions get smoke particles. Measured on desktop: world build 0.6 s, dig rebuild ~10 ms, first view of a layer ~40 ms |
| 10 ◐ | **Perf + release** | Done: (procedural humanoids were 1 draw each; the MakeHuman models are several skinned surfaces each and raise play scenes to ~240–270k tris — check on a phone); earth draws only the cutaway layer + 2 below (Play: player's layer ±1); cutaway caps below ground don't cast shadows; sun/moon 2 shadow splits; oil lamp dual-paraboloid shadow; rice in 8 m MultiMesh tiles with a 45 m visibility range; mobile overrides (2048 shadow maps, hard shadow filter, 0.8 3D render scale, no MSAA); soil textures VRAM-compressed with mipmaps (normal maps flagged); ETC2/ASTC; debug-build overlay (fps · draws · tris). Desktop: play 113–121 fps, ~120–180 draw calls, ~155k primitives (was ~330k). Android debug APK builds: arm64-v8a, 47 MB, signed with the debug key, target SDK 36. Not done: measuring on a real phone, a release keystore, Play Console upload |

## 6. Building the Android APK

Toolchain on this Mac (installed in Phase 10): JDK 17 `/opt/homebrew/opt/openjdk@17`, Android SDK `/opt/homebrew/share/android-commandlinetools` (platform-tools, build-tools 35.0.0), Godot export templates 4.7.2 (Android only), debug keystore `~/.android/debug.keystore`. Godot's editor settings point at these.

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17
godot --headless --path . --import
godot --headless --path . --export-debug "Android" build/dia-dao.apk   # preset in export_presets.cfg
adb install -r build/dia-dao.apk                                        # with a phone connected (USB debugging on)
```

Release builds need your own release keystore (never commit it) set in the export preset, then `--export-release`.

### iOS

Preset "iOS" exports an Xcode project only (`application/export_project_only`). Its team ID is a placeholder: pass your real one to `xcodebuild` (`DEVELOPMENT_TEAM=…`), never commit it.

- **Simulator (Apple Silicon, iOS 27):** the official 4.7.2 template's simulator lib is x86_64-only and iOS 27 simulators no longer run x86_64. Fixed locally by compiling `scons platform=ios target=template_debug ios_simulator=yes arch=arm64` from the 4.7.2 source and `lipo`-ing it into `ios.zip` (`libgodot` + `libgodot_camera` debug simulator libs; original kept as `ios.zip.orig`). Simulator builds have no Metal/Vulkan → the game falls back to OpenGL ES 3 (Compatibility), so visuals differ from devices.
  ```bash
  godot --headless --path . --export-debug "iOS" build/ios/DiaDao.ipa
  cd build/ios && xcodebuild -project DiaDao.xcodeproj -scheme DiaDao -sdk iphonesimulator \
    -destination "id=<simulator udid>" -derivedDataPath ../ios_derived CODE_SIGNING_ALLOWED=NO build
  xcrun simctl install <udid> ../ios_derived/Build/Products/Debug-iphonesimulator/DiaDao.app
  xcrun simctl launch <udid> com.diadao.ironearth
  ```
  The simulator's OpenGL is a **software renderer**: the game auto-enables low-spec mode (no shadows/glow/HDR sky/foliage, 35% 3D resolution, albedo-only soil), loads in ~1.5 min and runs ~1 fps — enough to see screens, not to play. Metal on the simulator was tried and fails (no texture cube arrays). Debug builds: launch with `SIMCTL_CHILD_DIADAO_AUTOSTART=1` to skip the menu; `PERF` lines (fps/draws/tris/process ms) go to the device log (`xcrun simctl spawn <udid> log show --info --predicate 'subsystem == "com.diadao.ironearth"'`).
  In Xcode 27 the simulator window is **DeviceHub.app** (`/Applications/Xcode.app/Contents/Applications/`).
- **Device:** needs an Apple ID signed in to Xcode (Settings → Accounts) and Developer Mode on the iPhone; build with `-destination "id=<device id>" -allowProvisioningUpdates DEVELOPMENT_TEAM=<team> CODE_SIGN_STYLE=Automatic`.

## 7. Running checks

```bash
godot --headless --path . --import                                            # once, after adding files
godot --headless --path . --quit-after 600 res://tests/test_world_grid.tscn   # prints PASS
godot --headless --path . --quit-after 600 res://tests/test_squad.tscn        # prints PASS
godot --headless --path . --quit-after 600 res://tests/test_rooms.tscn        # prints PASS
godot --headless --path . --quit-after 600 res://tests/test_survival.tscn     # prints PASS
godot --headless --path . --quit-after 3000 res://tests/test_play.tscn        # prints PASS (real physics, ~10 s)
godot --headless --path . --quit-after 6000 res://tests/test_combat.tscn      # prints PASS (real physics, ~20 s)
godot --headless --path . --quit-after 1200 res://tests/test_game_flow.tscn   # prints PASS
godot --headless --path . --quit-after 1200 res://tests/test_save.tscn        # prints PASS
godot --path . res://tests/render_probe.tscn                                 # draw calls / primitives / fps for 4 views
godot --path . --write-movie /tmp/f.png --fixed-fps 30 --quit-after 8 res://tests/visual_check.tscn -- 2   # screenshot of layer 2 (args: <layer> [rooms|play-under|play-surface|play-combat|gameover|pause|-] [time 0–1]; in zsh expand a variable holding them with ${=var})
```

## 8. Gotchas

1. Don't name classes after built-ins (`TileData`, `Resource`…). `Constants` uses `class_name`, not autoload.
2. GridMap y grows **up**; our layers grow **down** → map y = `-layer - 1`.
3. `==` binds tighter than `as` in GDScript: `a == (b as T)`.
4. A script parse error stops `quit()` from running → always pass `--quit-after` to headless test runs.
5. In tests, drive Play-mode movement through the joystick (`play._joy_vector` with `play._yaw = 0`): PlayController overwrites `character.move_dir` every frame.
6. Physics-frame awaits don't guarantee a `_process` ran (frames can batch): wait `process_frame` before checking values computed in `_process` (e.g. noise). Give test enemies a waypoint pointing away from the player, or patrol turns them towards it.
7. Controls created in code under a CanvasLayer need `set_anchors_and_offsets_preset(PRESET_FULL_RECT)` (anchors alone leave them 0×0).
8. A game_over raised inside a character_died handler fires before other listeners of the same death have run: defer end-of-game UI.
9. Earth faces must all use the same subdivision and world-position displacement, or neighbouring faces crack.
10. Textures loaded at runtime aren't auto-detected as 3D: set their `.import` to VRAM compressed + mipmaps (normal maps flagged) or they ship uncompressed.
11. Realistic assets are the bottleneck, not code: budget for buying/collecting assets in Phase 9.
