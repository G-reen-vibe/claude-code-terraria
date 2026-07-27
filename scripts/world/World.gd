extends Node2D
## Owns the tile grid and the TileMapLayer visuals; handles mining, placing,
## tree felling, shadow orbs and item drops.

signal orb_broken(pos: Vector2i)

const TS := 16

var W := 0
var H := 0
var grid := PackedInt32Array()
var surface := PackedInt32Array()
var spawn_tile := Vector2i.ZERO
var corruption_center := 0
var corruption_half := 0
var meta := {}

var damage_map := {}  # tile index -> accumulated damage
var _source_id := 0

@onready var tiles: TileMapLayer = $Tiles

var drop_scene: PackedScene = preload("res://scenes/entities/DroppedItem.tscn")

func _ready() -> void:
	add_to_group("world")

func setup(gen: Dictionary) -> void:
	meta = gen
	grid = gen["grid"]
	W = gen["w"]
	H = gen["h"]
	surface = gen["surface"]
	spawn_tile = gen["spawn"]
	corruption_center = gen["corruption_center"]
	corruption_half = gen["corruption_half"]
	_build_tileset()
	_fill_cells()

func _build_tileset() -> void:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TS, TS)
	var src := TileSetAtlasSource.new()
	src.texture = TexGen.atlas_texture
	src.texture_region_size = Vector2i(TS, TS)
	for id in DB.tiles:
		if id == DB.T.AIR:
			continue
		for v in TexGen.VARIANTS:
			src.create_tile(Vector2i(v, id))
	_source_id = ts.add_source(src)
	tiles.tile_set = ts

func _fill_cells() -> void:
	tiles.clear()
	damage_map.clear()
	for y in H:
		var row := y * W
		for x in W:
			var id := grid[x + row]
			if id != DB.T.AIR:
				tiles.set_cell(Vector2i(x, y), _source_id, _atlas_for(x, y, id))

func _atlas_for(x: int, y: int, id: int) -> Vector2i:
	return Vector2i(absi(hash(Vector2i(x, y))) % TexGen.VARIANTS, id)

## ----- queries -----

func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H

func get_tile(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return DB.T.BEDROCK
	return grid[x + y * W]

func is_solid(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return true
	return DB.is_solid(grid[x + y * W])

func set_tile(x: int, y: int, id: int) -> void:
	if not in_bounds(x, y):
		return
	grid[x + y * W] = id
	if id == DB.T.AIR:
		tiles.erase_cell(Vector2i(x, y))
	else:
		tiles.set_cell(Vector2i(x, y), _source_id, _atlas_for(x, y, id))

func find_surface_y(x: int) -> int:
	x = clampi(x, 0, W - 1)
	for y in H:
		if DB.is_solid(get_tile(x, y)):
			return y
	return H - 4

func tile_at_world(p: Vector2) -> Vector2i:
	return Vector2i(int(floorf(p.x / TS)), int(floorf(p.y / TS)))

func world_pos(t: Vector2i) -> Vector2:
	return Vector2(t.x * TS + TS / 2.0, t.y * TS + TS / 2.0)

func in_corruption(x: int) -> bool:
	return absi(x - corruption_center) <= corruption_half

## ----- mining -----

## Applies tool damage to a tile. Returns true if the tile broke.
func damage_tile(tx: int, ty: int, item: Dictionary) -> bool:
	var id := get_tile(tx, ty)
	if id == DB.T.AIR or id == DB.T.BEDROCK:
		return false
	var td := DB.tile(id)
	var tool_kind: String = td["tool"]
	var dmg := 0.0
	if tool_kind == "pickaxe":
		if item.get("power", 0) <= 0:
			return false
		if item["power"] < td["power"]:
			GameState.say("Your pickaxe is not strong enough!", Color("ff9a6a"))
			return false
		dmg = float(item["power"])
	elif tool_kind == "axe":
		if item.get("axe_power", 0) <= 0:
			return false
		dmg = float(item["axe_power"])
	elif tool_kind == "none":
		# torches, orbs etc: anything that digs or chops works
		dmg = float(maxi(item.get("power", 0), item.get("axe_power", 0)))
		if dmg <= 0.0 and id != DB.T.TORCH:
			return false
		dmg = maxf(dmg, 10.0)
	var idx := tx + ty * W
	damage_map[idx] = damage_map.get(idx, 0.0) + dmg
	SFX.play("dig" if tool_kind != "axe" else "chop", -8.0)
	if damage_map[idx] >= float(td["hp"]):
		damage_map.erase(idx)
		_break_tile(tx, ty, id)
		return true
	return false

func _break_tile(tx: int, ty: int, id: int) -> void:
	match id:
		DB.T.TREE:
			_fell_tree(tx, ty)
			return
		DB.T.SHADOW_ORB:
			set_tile(tx, ty, DB.T.AIR)
			_orb_loot(tx, ty)
			return
	set_tile(tx, ty, DB.T.AIR)
	var drop: String = DB.tile(id)["drop"]
	if drop != "":
		spawn_drop(drop, 1, world_pos(Vector2i(tx, ty)))
	# grass above dies into dirt visual consistency: nothing needed
	# leaves attached to nothing decay when trunk broken (handled in fell)

func _fell_tree(tx: int, ty: int) -> void:
	# find the base of contiguous trunk downward, then chop everything above ty
	var y := ty
	var wood := 0
	while y >= 0 and get_tile(tx, y) == DB.T.TREE:
		set_tile(tx, y, DB.T.AIR)
		wood += 2
		y -= 1
	var top := y  # first non-trunk above
	# clear leaves blob around the top
	for dy in range(-3, 2):
		for dx in range(-3, 4):
			var lx := tx + dx
			var ly := top + dy
			if get_tile(lx, ly) == DB.T.LEAVES:
				set_tile(lx, ly, DB.T.AIR)
	# also anything below that was part of trunk
	var y2 := ty + 1
	while get_tile(tx, y2) == DB.T.TREE:
		set_tile(tx, y2, DB.T.AIR)
		wood += 2
		y2 += 1
	SFX.play("chop")
	spawn_drop("wood", wood, world_pos(Vector2i(tx, ty)))

func _orb_loot(tx: int, ty: int) -> void:
	SFX.play("explode")
	var pos := world_pos(Vector2i(tx, ty))
	var n := GameState.orbs_broken  # count before this orb
	match n:
		0:
			spawn_drop("musket", 1, pos)
			spawn_drop("musket_ball", 100, pos)
		1:
			spawn_drop("lesser_healing_potion", 5, pos)
			spawn_drop("demonite_ore", 15, pos)
		_:
			spawn_drop("gold_ore", 12, pos)
			spawn_drop("lesser_healing_potion", 3, pos)
	GameState.break_orb()
	orb_broken.emit(Vector2i(tx, ty))

## ----- placing -----

func can_place(tx: int, ty: int, item: Dictionary, bodies: Array) -> bool:
	if get_tile(tx, ty) != DB.T.AIR:
		return false
	var tile_id: int = item.get("tile", -1)
	if tile_id < 0:
		return false
	var td := DB.tile(tile_id)
	if td.get("furniture", false):
		return DB.is_solid(get_tile(tx, ty + 1))
	# need any non-air neighbour
	var support := false
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if get_tile(tx + off.x, ty + off.y) != DB.T.AIR:
			support = true
			break
	if not support:
		return false
	# solid blocks may not overlap entities
	if td["solid"]:
		var rect := Rect2(tx * TS, ty * TS, TS, TS)
		for b in bodies:
			if is_instance_valid(b) and rect.intersects(b.hit_rect()):
				return false
	return true

func place_tile(tx: int, ty: int, item: Dictionary, bodies: Array) -> bool:
	if not can_place(tx, ty, item, bodies):
		return false
	set_tile(tx, ty, int(item["tile"]))
	SFX.play("place", -6.0)
	return true

## ----- stations & drops -----

func stations_near(center: Vector2i, radius := 6) -> Dictionary:
	var found := {}
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			match get_tile(x, y):
				DB.T.WORKBENCH:
					found["workbench"] = true
				DB.T.FURNACE:
					found["furnace"] = true
				DB.T.ANVIL:
					found["anvil"] = true
				DB.T.DEMON_ALTAR:
					found["demon_altar"] = true
	return found

func spawn_drop(item_id: String, count: int, pos: Vector2) -> Node:
	var d := drop_scene.instantiate()
	d.setup(item_id, count)
	d.position = pos + Vector2(randf_range(-3, 3), randf_range(-3, 0))
	get_parent().get_node("Entities").add_child(d)
	return d

func count_tiles(id: int) -> int:
	var c := 0
	for v in grid:
		if v == id:
			c += 1
	return c
