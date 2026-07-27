extends Node2D
## Game orchestration: world creation, day/night sky, enemy spawner,
## boss summoning, respawn, save/load hotkeys and the headless self-test.

const SLIME := preload("res://scenes/enemies/Slime.tscn")
const ZOMBIE := preload("res://scenes/enemies/Zombie.tscn")
const FLYER := preload("res://scenes/enemies/Flyer.tscn")
const EOC := preload("res://scenes/enemies/EyeOfCthulhu.tscn")
const EOW := preload("res://scenes/enemies/EaterOfWorlds.tscn")

@onready var world: Node2D = $World
@onready var entities: Node2D = $Entities
@onready var player: Node2D = $Player
@onready var hud: Control = $UI/HUD
@onready var sky_layer: CanvasLayer = $Sky

var spawn_pos := Vector2.ZERO
var respawn_t := 0.0
var spawn_cd := 0.0
var eow_pending_t := -1.0
var spawner_enabled := true

var sky_rect: ColorRect
var sun: TextureRect
var moon: TextureRect
var tint: CanvasModulate

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_val := 0
	var selftest := false
	var do_load := false
	for a in args:
		if a.begins_with("--seed="):
			seed_val = int(a.split("=")[1])
		elif a == "--selftest":
			selftest = true
		elif a == "--load":
			do_load = true
	if seed_val == 0:
		seed_val = randi() % 1000000 + 1
	GameState.reset()
	GameState.world_seed = seed_val
	GameState.say("Generating world (seed %d)..." % seed_val)

	var gen := WorldGen.generate(seed_val)
	world.setup(gen)
	spawn_pos = world.world_pos(gen["spawn"]) - Vector2(0, 6)
	player.world = world
	player.entities = entities
	player.position = spawn_pos
	var cam: Camera2D = player.get_node("Camera")
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = world.W * 16
	cam.limit_bottom = world.H * 16

	hud.bind(player, world)
	player.died.connect(_on_player_died)
	player.summon_requested.connect(_on_summon)
	world.orb_broken.connect(_on_orb_broken)

	_build_sky()
	GameState.say("Welcome! Chop trees, mine, craft, and smash Shadow Orbs in the Corruption.", Color("ffe08a"))

	if do_load:
		_load_game()
	if selftest:
		spawner_enabled = false
		var st: Node = load("res://scripts/SelfTest.gd").new()
		add_child(st)
		st.run(self)

func _process(delta: float) -> void:
	GameState.advance_time(delta)
	_update_sky()
	if respawn_t > 0.0:
		respawn_t -= delta
		hud.show_death(respawn_t)
		if respawn_t <= 0.0:
			player.respawn(spawn_pos)
			hud.hide_death()
	if eow_pending_t > 0.0:
		eow_pending_t -= delta
		if eow_pending_t <= 0.0:
			eow_pending_t = -1.0
			_spawn_eow()
	if spawner_enabled:
		spawn_cd -= delta
		if spawn_cd <= 0.0:
			spawn_cd = 1.6
			_try_spawn_enemy()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F5:
				GameState.save_game(world, player)
			KEY_F9:
				_load_game()

## ----- sky / day-night -----

func _build_sky() -> void:
	sky_rect = ColorRect.new()
	sky_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(sky_rect)
	sun = TextureRect.new()
	sun.texture = TexGen.sprite("sun")
	sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(sun)
	moon = TextureRect.new()
	moon.texture = TexGen.sprite("moon")
	moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(moon)
	tint = CanvasModulate.new()
	add_child(tint)

func _update_sky() -> void:
	var vp := get_viewport().get_visible_rect().size
	var day_col := Color(0.36, 0.62, 0.93)
	var dusk_col := Color(0.85, 0.5, 0.35)
	var night_col := Color(0.04, 0.05, 0.12)
	var t := GameState.time_of_day
	var col: Color
	var tint_col: Color
	if not GameState.is_night():
		var frac := t / GameState.DAY_LENGTH
		sun.visible = true
		moon.visible = false
		sun.position = Vector2(frac * (vp.x - 40.0),
			90.0 - sin(frac * PI) * 70.0)
		if frac > 0.92:
			col = day_col.lerp(dusk_col, (frac - 0.92) / 0.08)
		elif frac < 0.06:
			col = dusk_col.lerp(day_col, frac / 0.06)
		else:
			col = day_col
		tint_col = Color.WHITE
	else:
		var frac := (t - GameState.DAY_LENGTH) / GameState.NIGHT_LENGTH
		sun.visible = false
		moon.visible = true
		moon.position = Vector2(frac * (vp.x - 40.0),
			90.0 - sin(frac * PI) * 70.0)
		col = dusk_col.lerp(night_col, clampf(frac * 5.0, 0.0, 1.0))
		if frac > 0.9:
			col = night_col.lerp(dusk_col, (frac - 0.9) / 0.1)
		tint_col = Color(0.5, 0.5, 0.66)
	sky_rect.color = col
	tint.color = tint.color.lerp(tint_col, 0.05)

## ----- enemy spawning -----

func _count_enemies() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and not e.is_boss and not e.is_in_group("servants"):
			n += 1
	return n

func _boss_active() -> bool:
	return not get_tree().get_nodes_in_group("bosses").is_empty()

func _try_spawn_enemy() -> void:
	if player == null or not player.alive:
		return
	var cap := 8 if GameState.is_night() else 5
	if _boss_active():
		cap = 3
	if _count_enemies() >= cap:
		return
	var ptile: Vector2i = player.tile_pos()
	var side := 1 if randf() < 0.5 else -1
	var px: int = ptile.x + side * randi_range(26, 44)
	if px < 3 or px >= world.W - 3:
		return
	var surf_y: int = world.find_surface_y(px)
	var deep: bool = ptile.y > world.find_surface_y(ptile.x) + 15
	var node: Node2D = null
	if deep:
		# underground: blue slime in a nearby pocket
		var py := _find_air_pocket(px, ptile.y)
		if py < 0:
			return
		node = SLIME.instantiate()
		node.setup_variant(true)
		node.position = Vector2(px * 16 + 8, py * 16 + 8)
	elif world.in_corruption(px):
		node = FLYER.instantiate()
		node.setup_variant("eater_of_souls")
		node.position = Vector2(px * 16 + 8, (surf_y - randi_range(6, 14)) * 16.0)
	elif GameState.is_night():
		if randf() < 0.6:
			node = ZOMBIE.instantiate()
			node.position = Vector2(px * 16 + 8, surf_y * 16 - 14)
		else:
			node = FLYER.instantiate()
			node.setup_variant("demon_eye")
			node.position = Vector2(px * 16 + 8, (surf_y - randi_range(5, 12)) * 16.0)
	else:
		node = SLIME.instantiate()
		node.setup_variant(false)
		node.position = Vector2(px * 16 + 8, surf_y * 16 - 8)
	entities.add_child(node)

func _find_air_pocket(px: int, near_y: int) -> int:
	for dy in range(-8, 12):
		var y := near_y + dy
		if y < 2 or y >= world.H - 3:
			continue
		if world.get_tile(px, y) == DB.T.AIR and world.is_solid(px, y + 1):
			return y
	return -1

## ----- bosses -----

func _on_summon(item_id: String) -> void:
	if _boss_active():
		GameState.say("A boss is already here!", Color("ff9a6a"))
		return
	match item_id:
		"suspicious_eye":
			if not GameState.is_night():
				GameState.say("The Suspicious Looking Eye only works at night...", Color("ff9a6a"))
				return
			player.consume_selected()
			var b := EOC.instantiate()
			b.position = player.position + Vector2(randf_range(-300, 300), -350.0)
			entities.add_child(b)
		"worm_food":
			if not world.in_corruption(player.tile_pos().x):
				GameState.say("Worm Food can only be used in the Corruption...", Color("ff9a6a"))
				return
			player.consume_selected()
			_spawn_eow()

func _spawn_eow() -> void:
	if _boss_active():
		return
	var b := EOW.instantiate()
	entities.add_child(b)

func _on_orb_broken(_pos: Vector2i) -> void:
	if GameState.orbs_broken % 3 == 0 and not GameState.eow_defeated:
		eow_pending_t = 2.5

## ----- death / save -----

func _on_player_died() -> void:
	respawn_t = 6.0

func _load_game() -> void:
	var data: Dictionary = GameState.load_game()
	if data.is_empty():
		GameState.say("No save file found.", Color("ff9a6a"))
		return
	for e in entities.get_children():
		e.queue_free()
	var surface := PackedInt32Array(data["surface"])
	var gen := {
		"grid": data["grid"], "w": data["world_w"], "h": data["world_h"],
		"surface": surface,
		"spawn": Vector2i(data["spawn"][0], data["spawn"][1]),
		"corruption_center": data["corr"][0],
		"corruption_half": data["corr"][1],
	}
	world.setup(gen)
	spawn_pos = world.world_pos(gen["spawn"]) - Vector2(0, 6)
	player.load_data(data["player"])
	GameState.say("Game loaded.", Color("9aff9a"))
