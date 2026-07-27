extends Node
## Global game state: progression flags, day/night clock, messages, input map,
## crafting helpers and save/load.

signal message(text: String, color: Color)
signal orb_smashed(count: int)

const DAY_LENGTH := 420.0
const NIGHT_LENGTH := 180.0
const CYCLE := DAY_LENGTH + NIGHT_LENGTH
const SAVE_PATH := "user://save.dat"

var world_seed := 0
var time_of_day := 60.0  # seconds into the cycle; starts in the morning
var day_count := 1
var orbs_broken := 0
var eoc_defeated := false
var eow_defeated := false

func _ready() -> void:
	_setup_input()

func is_night() -> bool:
	return time_of_day >= DAY_LENGTH

func advance_time(delta: float) -> void:
	var was_night := is_night()
	time_of_day += delta
	if time_of_day >= CYCLE:
		time_of_day -= CYCLE
		day_count += 1
	if is_night() and not was_night:
		say("The night is coming...", Color("9ab0ff"))
	elif was_night and not is_night() and time_of_day < DAY_LENGTH:
		say("Day %d has dawned." % day_count, Color("ffe08a"))

func say(text: String, color := Color.WHITE) -> void:
	message.emit(text, color)
	print("[MSG] ", text)

func break_orb() -> void:
	orbs_broken += 1
	if orbs_broken == 1:
		say("A strange chill runs down your spine...", Color("c9a0ff"))
	elif orbs_broken % 3 == 0:
		say("Screams echo around you...", Color("d43f5e"))
	else:
		say("You feel vibrations from deep below...", Color("c9a0ff"))
	orb_smashed.emit(orbs_broken)

func reset() -> void:
	time_of_day = 60.0
	day_count = 1
	orbs_broken = 0
	eoc_defeated = false
	eow_defeated = false

## ----- input map (set up in code so no editor config is needed) -----

func _setup_input() -> void:
	_action_key("move_left", [KEY_A, KEY_LEFT])
	_action_key("move_right", [KEY_D, KEY_RIGHT])
	_action_key("jump", [KEY_SPACE, KEY_W, KEY_UP])
	_action_key("inventory", [KEY_E, KEY_ESCAPE])
	_action_key("quick_heal", [KEY_H])
	for i in 10:
		_action_key("hotbar_%d" % i, [KEY_1 + i if i < 9 else KEY_0])
	_action_mouse("use_item", MOUSE_BUTTON_LEFT)
	_action_mouse("interact", MOUSE_BUTTON_RIGHT)

func _action_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _action_mouse(action: String, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

## ----- crafting -----

func recipe_craftable(recipe: Dictionary, inv_counts: Dictionary, stations: Dictionary) -> bool:
	var st: String = recipe["station"]
	if st != "" and not stations.get(st, false):
		return false
	for ing in recipe["needs"]:
		if inv_counts.get(ing, 0) < recipe["needs"][ing]:
			return false
	return true

## ----- save / load -----

func save_game(world, player) -> bool:
	var data := {
		"version": 1,
		"seed": world_seed,
		"time_of_day": time_of_day,
		"day_count": day_count,
		"orbs_broken": orbs_broken,
		"eoc_defeated": eoc_defeated,
		"eow_defeated": eow_defeated,
		"grid_rle": _rle_encode(world.grid),
		"world_w": world.W,
		"world_h": world.H,
		"surface": world.surface,
		"spawn": [world.spawn_tile.x, world.spawn_tile.y],
		"corr": [world.corruption_center, world.corruption_half],
		"player": player.save_data(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(data)
	f.close()
	say("Game saved.", Color("9aff9a"))
	return true

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data = f.get_var()
	f.close()
	if not (data is Dictionary) or data.get("version", 0) != 1:
		return {}
	data["grid"] = _rle_decode(data["grid_rle"], data["world_w"] * data["world_h"])
	world_seed = data["seed"]
	time_of_day = data["time_of_day"]
	day_count = data["day_count"]
	orbs_broken = data["orbs_broken"]
	eoc_defeated = data["eoc_defeated"]
	eow_defeated = data["eow_defeated"]
	return data

func _rle_encode(grid: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	if grid.is_empty():
		return out
	var cur := grid[0]
	var run := 1
	for i in range(1, grid.size()):
		if grid[i] == cur and run < 1 << 30:
			run += 1
		else:
			out.append(cur)
			out.append(run)
			cur = grid[i]
			run = 1
	out.append(cur)
	out.append(run)
	return out

func _rle_decode(rle: PackedInt32Array, total: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(total)
	var idx := 0
	for i in range(0, rle.size(), 2):
		var val := rle[i]
		var run := rle[i + 1]
		for j in run:
			if idx < total:
				out[idx] = val
				idx += 1
	return out
