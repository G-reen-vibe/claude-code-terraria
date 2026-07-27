extends Node
## Generates all textures (tile atlas, item icons, entity sprites) procedurally
## so the game needs no imported art assets.

const TS := DB.TILE_SIZE
const VARIANTS := 3

var atlas_image: Image
var atlas_texture: ImageTexture
var _icon_cache := {}
var _sprite_cache := {}

func _ready() -> void:
	_build_atlas()

func _rng_for(a: int, b: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(a, b))
	return r

func _build_atlas() -> void:
	var count := DB.tiles.size()
	atlas_image = Image.create(VARIANTS * TS, count * TS, false, Image.FORMAT_RGBA8)
	for id in DB.tiles:
		for v in VARIANTS:
			_draw_tile_cell(id, v)
	atlas_texture = ImageTexture.create_from_image(atlas_image)

func _draw_tile_cell(id: int, variant: int) -> void:
	var ox := variant * TS
	var oy := id * TS
	var d: Dictionary = DB.tile(id)
	match id:
		DB.T.AIR:
			return
		DB.T.TORCH:
			_cell_torch(ox, oy)
		DB.T.WORKBENCH:
			_cell_workbench(ox, oy)
		DB.T.FURNACE:
			_cell_furnace(ox, oy)
		DB.T.ANVIL:
			_cell_anvil(ox, oy)
		DB.T.DEMON_ALTAR:
			_cell_altar(ox, oy)
		DB.T.SHADOW_ORB:
			_cell_orb(ox, oy)
		DB.T.LIFE_CRYSTAL:
			_cell_crystal(ox, oy)
		_:
			_cell_speckled(ox, oy, d, variant, id)

func _cell_speckled(ox: int, oy: int, d: Dictionary, variant: int, id: int) -> void:
	var rng := _rng_for(id, variant)
	var base: Color = d.get("base", Color.MAGENTA)
	var spots: Color = d.get("spots", base.darkened(0.2))
	for y in TS:
		for x in TS:
			var c := base
			if rng.randf() < 0.28:
				c = spots
			c = c.darkened(rng.randf() * 0.08)
			atlas_image.set_pixel(ox + x, oy + y, c)
	# grass-style tiles get a coloured cap on top
	if d.has("cap"):
		var cap: Color = d["cap"]
		for x in TS:
			var h := 3 + (rng.randi() % 2)
			for y in h:
				atlas_image.set_pixel(ox + x, oy + y, cap.darkened(rng.randf() * 0.1))
	# subtle border shading
	for x in TS:
		atlas_image.set_pixel(ox + x, oy, atlas_image.get_pixel(ox + x, oy).lightened(0.08))
		atlas_image.set_pixel(ox + x, oy + TS - 1, atlas_image.get_pixel(ox + x, oy + TS - 1).darkened(0.15))

func _rect(ox: int, oy: int, r: Rect2i, c: Color) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if x >= 0 and y >= 0 and x < TS and y < TS:
				atlas_image.set_pixel(ox + x, oy + y, c)

func _cell_torch(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(7, 6, 2, 9), Color("8a6134"))
	_rect(ox, oy, Rect2i(6, 3, 4, 4), Color("ff9a2a"))
	_rect(ox, oy, Rect2i(7, 2, 2, 2), Color("ffe08a"))

func _cell_workbench(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(1, 8, 14, 3), Color("a3763f"))
	_rect(ox, oy, Rect2i(2, 11, 2, 5), Color("8a6134"))
	_rect(ox, oy, Rect2i(12, 11, 2, 5), Color("8a6134"))

func _cell_furnace(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(1, 4, 14, 12), Color("6e6e6e"))
	_rect(ox, oy, Rect2i(4, 9, 8, 6), Color("2e2e2e"))
	_rect(ox, oy, Rect2i(5, 11, 6, 4), Color("ff6a1a"))
	_rect(ox, oy, Rect2i(6, 1, 4, 3), Color("555555"))

func _cell_anvil(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(2, 6, 12, 4), Color("9aa0a8"))
	_rect(ox, oy, Rect2i(5, 10, 6, 3), Color("70767e"))
	_rect(ox, oy, Rect2i(3, 13, 10, 3), Color("9aa0a8"))

func _cell_altar(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(1, 9, 14, 7), Color("4a3d5c"))
	_rect(ox, oy, Rect2i(4, 4, 8, 5), Color("6a4a8a"))
	_rect(ox, oy, Rect2i(6, 1, 4, 4), Color("a06ad4"))
	_rect(ox, oy, Rect2i(7, 2, 2, 2), Color("e0c0ff"))

func _cell_orb(ox: int, oy: int) -> void:
	for y in TS:
		for x in TS:
			var dx := x - 7.5
			var dy := y - 7.5
			var r := sqrt(dx * dx + dy * dy)
			if r < 6.5:
				var c := Color("5a2d8a") if r > 4.0 else Color("8a5ad4")
				if r < 2.0:
					c = Color("c9a0ff")
				atlas_image.set_pixel(ox + x, oy + y, c)

func _cell_crystal(ox: int, oy: int) -> void:
	_rect(ox, oy, Rect2i(5, 3, 6, 10), Color("d43f5e"))
	_rect(ox, oy, Rect2i(6, 4, 2, 4), Color("ff9ab0"))
	_rect(ox, oy, Rect2i(4, 13, 8, 2), Color("b0b6be"))

## ----- item icons -----

func icon(item_id: String) -> Texture2D:
	if _icon_cache.has(item_id):
		return _icon_cache[item_id]
	var it: Dictionary = DB.item(item_id)
	var img: Image
	if it.is_empty():
		img = Image.create(TS, TS, false, Image.FORMAT_RGBA8)
		img.fill(Color.MAGENTA)
	elif it["kind"] == DB.K.BLOCK:
		img = atlas_image.get_region(Rect2i(0, int(it["tile"]) * TS, TS, TS))
	else:
		img = _draw_item_icon(item_id, it)
	var tex := ImageTexture.create_from_image(img)
	_icon_cache[item_id] = tex
	return tex

const TIER_COLORS := {
	"wood": Color("a3763f"), "wooden": Color("a3763f"),
	"copper": Color("c87533"), "iron": Color("b0a494"),
	"silver": Color("d8e0e8"), "gold": Color("e8c93f"),
	"demonite": Color("6a5acd"), "nightmare": Color("6a5acd"),
	"shadow": Color("55416b"), "lights": Color("8a5ad4"),
}

func _tier_color(id: String) -> Color:
	for k in TIER_COLORS:
		if id.begins_with(k):
			return TIER_COLORS[k]
	return Color("b0b0b0")

func _ir(img: Image, r: Rect2i, c: Color) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, c)

func _draw_item_icon(id: String, it: Dictionary) -> Image:
	var img := Image.create(TS, TS, false, Image.FORMAT_RGBA8)
	var c := _tier_color(id)
	if id.ends_with("_pickaxe"):
		_ir(img, Rect2i(2, 2, 12, 3), c)
		_ir(img, Rect2i(2, 2, 2, 5), c.darkened(0.2))
		_ir(img, Rect2i(12, 2, 2, 5), c.darkened(0.2))
		_ir(img, Rect2i(7, 4, 2, 11), Color("8a6134"))
	elif id.ends_with("_axe"):
		_ir(img, Rect2i(3, 2, 7, 6), c)
		_ir(img, Rect2i(7, 4, 2, 11), Color("8a6134"))
	elif id.ends_with("sword") or id == "lights_bane":
		_ir(img, Rect2i(7, 1, 2, 10), c)
		_ir(img, Rect2i(5, 10, 6, 2), Color("8a6134"))
		_ir(img, Rect2i(7, 12, 2, 3), Color("8a6134"))
	elif id.ends_with("_bar"):
		_ir(img, Rect2i(2, 8, 12, 5), c)
		_ir(img, Rect2i(3, 6, 10, 2), c.lightened(0.2))
	elif id == "wooden_bow":
		_ir(img, Rect2i(4, 1, 2, 14), Color("8a6134"))
		_ir(img, Rect2i(6, 2, 1, 12), Color("d0d0d0"))
	elif id == "musket":
		_ir(img, Rect2i(1, 6, 13, 2), Color("707880"))
		_ir(img, Rect2i(2, 8, 5, 4), Color("8a6134"))
	elif id == "arrow":
		_ir(img, Rect2i(7, 2, 2, 10), Color("8a6134"))
		_ir(img, Rect2i(6, 1, 4, 3), Color("b0b6be"))
	elif id == "musket_ball":
		_ir(img, Rect2i(6, 6, 4, 4), Color("c0c6ce"))
	elif id == "gel":
		_ir(img, Rect2i(4, 6, 8, 7), Color(0.3, 0.5, 1.0, 0.8))
	elif id == "lens":
		_ir(img, Rect2i(5, 4, 6, 9), Color("e8e8f0"))
		_ir(img, Rect2i(7, 7, 2, 3), Color("d43f3f"))
	elif id == "rotten_chunk":
		_ir(img, Rect2i(4, 5, 8, 7), Color("7a8a4a"))
		_ir(img, Rect2i(6, 7, 2, 2), Color("5a683a"))
	elif id == "shadow_scale":
		_ir(img, Rect2i(5, 3, 6, 10), Color("55416b"))
		_ir(img, Rect2i(6, 4, 2, 6), Color("7d5aa0"))
	elif id == "life_crystal":
		_ir(img, Rect2i(5, 3, 6, 10), Color("d43f5e"))
		_ir(img, Rect2i(6, 4, 2, 4), Color("ff9ab0"))
	elif id == "lesser_healing_potion":
		_ir(img, Rect2i(5, 5, 6, 9), Color("e05a7a"))
		_ir(img, Rect2i(6, 2, 4, 3), Color("b0b6be"))
	elif id == "suspicious_eye":
		_ir(img, Rect2i(3, 4, 10, 8), Color("e8e8f0"))
		_ir(img, Rect2i(6, 6, 4, 4), Color("d43f3f"))
	elif id == "worm_food":
		_ir(img, Rect2i(3, 5, 10, 7), Color("8a68b5"))
		_ir(img, Rect2i(5, 7, 2, 2), Color("5a2d8a"))
		_ir(img, Rect2i(9, 8, 2, 2), Color("5a2d8a"))
	elif id.ends_with("_helmet"):
		_ir(img, Rect2i(3, 4, 10, 7), c)
		_ir(img, Rect2i(5, 8, 6, 3), Color(0, 0, 0, 0))
	elif id.ends_with("_chestplate"):
		_ir(img, Rect2i(3, 3, 10, 10), c)
		_ir(img, Rect2i(1, 4, 2, 5), c.darkened(0.2))
		_ir(img, Rect2i(13, 4, 2, 5), c.darkened(0.2))
	elif id.ends_with("_greaves"):
		_ir(img, Rect2i(4, 3, 8, 4), c)
		_ir(img, Rect2i(4, 7, 3, 7), c.darkened(0.15))
		_ir(img, Rect2i(9, 7, 3, 7), c.darkened(0.15))
	else:
		_ir(img, Rect2i(4, 4, 8, 8), c)
	return img

## ----- entity sprites -----

func sprite(key: String) -> Texture2D:
	if _sprite_cache.has(key):
		return _sprite_cache[key]
	var img: Image
	match key:
		"player":
			img = _sprite_player()
		"slime_green":
			img = _sprite_slime(Color(0.35, 0.85, 0.3, 0.75))
		"slime_blue":
			img = _sprite_slime(Color(0.3, 0.5, 1.0, 0.75))
		"zombie":
			img = _sprite_zombie()
		"demon_eye":
			img = _sprite_eye(14, Color("e8e8f0"), Color("d43f3f"))
		"servant":
			img = _sprite_eye(10, Color("d0c0c0"), Color("8a2d2d"))
		"eater_of_souls":
			img = _sprite_eater()
		"eoc":
			img = _sprite_eoc()
		"eow_head":
			img = _sprite_worm(Color("4a3d5c"), true)
		"eow_body":
			img = _sprite_worm(Color("5c4d70"), false)
		"eow_tail":
			img = _sprite_worm(Color("3d3350"), false)
		"bullet":
			img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
			img.fill(Color("ffe08a"))
		"arrow_p":
			img = Image.create(10, 3, false, Image.FORMAT_RGBA8)
			img.fill(Color("8a6134"))
			for y in 3:
				img.set_pixel(9, y, Color("b0b6be"))
		"sun":
			img = _sprite_disc(24, Color("ffe08a"))
		"moon":
			img = _sprite_disc(20, Color("d8d8e8"))
		_:
			img = Image.create(8, 8, false, Image.FORMAT_RGBA8)
			img.fill(Color.MAGENTA)
	var tex := ImageTexture.create_from_image(img)
	_sprite_cache[key] = tex
	return tex

func _sprite_disc(size: int, c: Color) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var h := size / 2.0 - 0.5
	for y in size:
		for x in size:
			if Vector2(x - h, y - h).length() < h:
				img.set_pixel(x, y, c)
	return img

func _sprite_player() -> Image:
	var img := Image.create(12, 26, false, Image.FORMAT_RGBA8)
	_ir(img, Rect2i(2, 0, 8, 7), Color("e8b08a"))   # head
	_ir(img, Rect2i(2, 0, 8, 3), Color("6b4423"))   # hair
	_ir(img, Rect2i(6, 3, 2, 2), Color("3a5ad4"))   # eye
	_ir(img, Rect2i(1, 7, 10, 10), Color("3a5ad4")) # shirt
	_ir(img, Rect2i(2, 17, 3, 9), Color("4a6a3a"))  # legs
	_ir(img, Rect2i(7, 17, 3, 9), Color("4a6a3a"))
	return img

func _sprite_slime(c: Color) -> Image:
	var img := Image.create(20, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 20:
			var dx := (x - 9.5) / 10.0
			var dy := (y - 9.0) / 8.0
			if dx * dx + dy * dy < 1.0 and y > 1:
				img.set_pixel(x, y, c)
	_ir(img, Rect2i(6, 6, 2, 2), Color(0, 0, 0, 0.6))
	_ir(img, Rect2i(12, 6, 2, 2), Color(0, 0, 0, 0.6))
	return img

func _sprite_zombie() -> Image:
	var img := Image.create(12, 26, false, Image.FORMAT_RGBA8)
	_ir(img, Rect2i(2, 0, 8, 7), Color("7a9a5a"))
	_ir(img, Rect2i(6, 3, 2, 2), Color("d43f3f"))
	_ir(img, Rect2i(1, 7, 10, 10), Color("5a6a8a"))
	_ir(img, Rect2i(2, 17, 3, 9), Color("3a4a5a"))
	_ir(img, Rect2i(7, 17, 3, 9), Color("3a4a5a"))
	return img

func _sprite_eye(size: int, white: Color, iris: Color) -> Image:
	var img := _sprite_disc(size, white)
	var c := size / 2
	var r := size / 5
	for y in range(c - r, c + r):
		for x in range(size - 2 * r, size):
			if Vector2(x - (size - r), y - c).length() < r:
				img.set_pixel(x, y, iris)
	return img

func _sprite_eater() -> Image:
	var img := Image.create(22, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 22:
			var dx := (x - 11.0) / 11.0
			var dy := (y - 8.0) / 7.0
			if dx * dx + dy * dy < 1.0:
				img.set_pixel(x, y, Color("6a5a8a"))
	_ir(img, Rect2i(16, 5, 5, 6), Color("3d3350"))  # maw
	_ir(img, Rect2i(2, 2, 4, 3), Color("8a7ab0"))   # wing hint
	_ir(img, Rect2i(2, 11, 4, 3), Color("8a7ab0"))
	return img

func _sprite_eoc() -> Image:
	var img := _sprite_disc(56, Color("d8ccc0"))
	for y in range(18, 38):
		for x in range(34, 56):
			if Vector2(x - 46, y - 28).length() < 10:
				img.set_pixel(x, y, Color("c22f2f"))
	for y in range(24, 33):
		for x in range(42, 51):
			if Vector2(x - 46.5, y - 28).length() < 4:
				img.set_pixel(x, y, Color("111111"))
	# veins
	var rng := _rng_for(999, 1)
	for i in 12:
		var px := rng.randi_range(4, 30)
		var py := rng.randi_range(8, 48)
		_ir(img, Rect2i(px, py, 3, 1), Color("b05a5a"))
	return img

func _sprite_worm(c: Color, head: bool) -> Image:
	var img := _sprite_disc(18, c)
	if head:
		_ir(img, Rect2i(12, 4, 5, 3), Color("d43f3f"))
		_ir(img, Rect2i(12, 11, 5, 3), Color("d43f3f"))
		_ir(img, Rect2i(13, 7, 5, 4), Color("2a2235"))
	else:
		_ir(img, Rect2i(7, 7, 4, 4), c.lightened(0.15))
	return img
