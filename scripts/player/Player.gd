extends Node2D
## The player: movement (custom tile physics), inventory, mining, building,
## combat, consumables and boss summoning.

signal died
signal hp_changed(hp: int, max_hp: int)
signal inventory_changed
signal summon_requested(item_id: String)

const HALF := Vector2(6, 13)
const RUN_SPEED := 150.0
const RUN_ACCEL := 900.0
const JUMP_VEL := -330.0
const GRAVITY := 950.0
const MAX_FALL := 520.0
const REACH := 6.5 * 16.0
const INV_SIZE := 50

var world: Node2D
var entities: Node2D
var projectile_scene: PackedScene = preload("res://scenes/entities/Projectile.tscn")

var vel := Vector2.ZERO
var on_floor := false
var facing := 1
var hp := 100
var max_hp := 100
var alive := true
var iframes := 0.0
var potion_cd := 0.0

var inventory: Array = []
var armor := {"head": null, "chest": null, "legs": null}
var selected_slot := 0

var _use_cd := 0.0
var _swing_t := 0.0
var _swing_hits := {}

@onready var sprite: Sprite2D = $Sprite
@onready var held: Sprite2D = $HeldItem

func _ready() -> void:
	add_to_group("player")
	sprite.texture = TexGen.sprite("player")
	inventory.resize(INV_SIZE)
	give("copper_pickaxe", 1)
	give("copper_axe", 1)
	give("copper_sword", 1)
	_update_held()

## ----- inventory -----

func give(id: String, count: int) -> int:
	var it := DB.item(id)
	if it.is_empty():
		return count
	var max_stack: int = it["max_stack"]
	for i in INV_SIZE:
		var s = inventory[i]
		if s != null and s["id"] == id and s["count"] < max_stack:
			var take: int = mini(count, max_stack - s["count"])
			s["count"] += take
			count -= take
			if count == 0:
				break
	if count > 0:
		for i in INV_SIZE:
			if inventory[i] == null:
				var take2: int = mini(count, max_stack)
				inventory[i] = {"id": id, "count": take2}
				count -= take2
				if count == 0:
					break
	inventory_changed.emit()
	return count

func count_item(id: String) -> int:
	var c := 0
	for s in inventory:
		if s != null and s["id"] == id:
			c += s["count"]
	return c

func inv_counts() -> Dictionary:
	var d := {}
	for s in inventory:
		if s != null:
			d[s["id"]] = d.get(s["id"], 0) + s["count"]
	return d

func consume(id: String, count: int) -> bool:
	if count_item(id) < count:
		return false
	for i in INV_SIZE:
		var s = inventory[i]
		if s != null and s["id"] == id:
			var take: int = mini(count, s["count"])
			s["count"] -= take
			count -= take
			if s["count"] <= 0:
				inventory[i] = null
			if count == 0:
				break
	inventory_changed.emit()
	return true

func consume_selected(n := 1) -> void:
	var s = inventory[selected_slot]
	if s != null:
		s["count"] -= n
		if s["count"] <= 0:
			inventory[selected_slot] = null
		inventory_changed.emit()
		_update_held()

func current_item() -> Dictionary:
	var s = inventory[selected_slot]
	if s == null:
		return {}
	return DB.item(s["id"])

func defense() -> int:
	var d := 0
	for slot in armor:
		if armor[slot] != null:
			d += DB.item(armor[slot])["defense"]
	return d

func craft(recipe: Dictionary) -> bool:
	var stations: Dictionary = world.stations_near(tile_pos())
	if not GameState.recipe_craftable(recipe, inv_counts(), stations):
		return false
	for ing in recipe["needs"]:
		consume(ing, recipe["needs"][ing])
	give(recipe["result"], recipe["count"])
	SFX.play("place")
	return true

## ----- per-frame -----

func _physics_process(delta: float) -> void:
	if not alive:
		return
	iframes = maxf(0.0, iframes - delta)
	potion_cd = maxf(0.0, potion_cd - delta)
	_use_cd = maxf(0.0, _use_cd - delta)
	_movement(delta)
	_aim_and_use(delta)
	_pickup_drops()
	_animate(delta)

func _movement(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	if dir != 0.0:
		vel.x = move_toward(vel.x, dir * RUN_SPEED, RUN_ACCEL * delta)
		facing = 1 if dir > 0 else -1
	else:
		vel.x = move_toward(vel.x, 0.0, RUN_ACCEL * delta * 1.2)
	vel.y = minf(vel.y + GRAVITY * delta, MAX_FALL)
	if Input.is_action_pressed("jump") and on_floor:
		vel.y = JUMP_VEL
	var res := TilePhysics.move_body(world, position, HALF, vel, delta)
	position = res["pos"]
	vel = res["vel"]
	on_floor = res["on_floor"]

func _aim_and_use(delta: float) -> void:
	for i in 10:
		if Input.is_action_just_pressed("hotbar_%d" % i):
			selected_slot = i
			_update_held()
	if Input.is_action_just_pressed("quick_heal"):
		_drink_potion()
	if _swing_t > 0.0:
		_swing_t -= delta
		_do_swing_damage()
		held.rotation = lerpf(-1.9, 0.9, 1.0 - _swing_t / 0.2) * facing
	else:
		held.rotation = 0.0
	# don't swing/mine through UI elements (inventory, craft buttons, ...)
	var over_ui := get_viewport().gui_get_hovered_control() != null
	if Input.is_action_pressed("use_item") and _use_cd <= 0.0 and not over_ui:
		_use_current()

func _use_current() -> void:
	var it := current_item()
	var mouse := get_global_mouse_position()
	if mouse.x != position.x:
		facing = 1 if mouse.x > position.x else -1
	if it.is_empty():
		return
	var use_time: float = it["use_time"]
	match it["kind"]:
		DB.K.TOOL:
			var t := _cursor_tile(mouse)
			if t.x >= 0 and world.get_tile(t.x, t.y) != DB.T.AIR:
				_use_cd = use_time
				_start_swing(it)
				world.damage_tile(t.x, t.y, it)
		DB.K.BLOCK:
			var t2 := _cursor_tile(mouse)
			if t2.x >= 0:
				var bodies := get_tree().get_nodes_in_group("enemies") + [self]
				if world.place_tile(t2.x, t2.y, it, bodies):
					_use_cd = 0.12
					consume_selected()
		DB.K.WEAPON:
			_use_cd = use_time
			_start_swing(it)
			SFX.play("swing", -6.0)
		DB.K.RANGED:
			var ammo: String = it.get("ammo", "")
			if ammo != "" and count_item(ammo) > 0:
				_use_cd = use_time
				consume(ammo, 1)
				_fire(it, DB.item(ammo), mouse)
		DB.K.CONSUMABLE:
			_use_cd = 0.3
			_consume_item(it)
		DB.K.SUMMON:
			_use_cd = 0.5
			summon_requested.emit(it["id"])

func _cursor_tile(mouse: Vector2) -> Vector2i:
	if position.distance_to(mouse) > REACH:
		return Vector2i(-1, -1)
	return world.tile_at_world(mouse)

func _start_swing(it: Dictionary) -> void:
	_swing_t = 0.2
	_swing_hits = {}
	_current_swing_damage = it["damage"]

var _current_swing_damage := 0

func attack_rect() -> Rect2:
	var w := 36.0
	var h := 34.0
	var x := position.x if facing > 0 else position.x - w
	return Rect2(x, position.y - h / 2.0, w, h)

func _do_swing_damage() -> void:
	if _current_swing_damage <= 0:
		return
	var r := attack_rect()
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or _swing_hits.has(e.get_instance_id()):
			continue
		if r.intersects(e.hit_rect()):
			_swing_hits[e.get_instance_id()] = true
			e.take_damage(_current_swing_damage, Vector2(facing, -0.4).normalized() * 160.0)

func _fire(weapon: Dictionary, ammo: Dictionary, target: Vector2) -> void:
	SFX.play("shoot", -4.0)
	var p := projectile_scene.instantiate()
	var dir := (target - position).normalized()
	var is_bullet: bool = weapon["id"] == "musket"
	p.setup(world, position + dir * 10.0, dir * (900.0 if is_bullet else 420.0),
		weapon["damage"] + ammo["damage"], is_bullet)
	entities.add_child(p)

func _consume_item(it: Dictionary) -> void:
	match it["id"]:
		"life_crystal":
			if max_hp < 400:
				max_hp += 20
				hp = mini(hp + 20, max_hp)
				consume_selected()
				SFX.play("potion")
				GameState.say("Max life increased to %d!" % max_hp, Color("ff9ab0"))
				hp_changed.emit(hp, max_hp)
		"lesser_healing_potion":
			_drink_potion()

func _drink_potion() -> void:
	if potion_cd > 0.0 or hp >= max_hp:
		return
	if consume("lesser_healing_potion", 1):
		hp = mini(hp + 50, max_hp)
		potion_cd = 10.0
		SFX.play("potion")
		hp_changed.emit(hp, max_hp)

## ----- damage -----

func hit_rect() -> Rect2:
	return Rect2(position - HALF, HALF * 2.0)

func hurt(dmg: int, from_x: float) -> void:
	if iframes > 0.0 or not alive:
		return
	var taken: int = maxi(1, dmg - int(defense() / 2.0))
	hp -= taken
	iframes = 0.67
	SFX.play("hurt")
	var kb_dir: float = signf(position.x - from_x)
	if kb_dir == 0.0:
		kb_dir = -facing
	vel = Vector2(kb_dir * 170.0, -190.0)
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_die()

func _die() -> void:
	alive = false
	visible = false
	GameState.say("You were slain...", Color("ff6a6a"))
	SFX.play("explode")
	died.emit()

func respawn(at: Vector2) -> void:
	position = at
	vel = Vector2.ZERO
	hp = max_hp
	alive = true
	visible = true
	iframes = 2.0
	hp_changed.emit(hp, max_hp)

## ----- misc -----

func tile_pos() -> Vector2i:
	return world.tile_at_world(position)

func _pickup_drops() -> void:
	for d in get_tree().get_nodes_in_group("drops"):
		if not is_instance_valid(d) or d.pickup_delay > 0.0:
			continue
		var dist: float = position.distance_to(d.position)
		if dist < 44.0:
			d.attract(position)
		if dist < 14.0:
			var left: int = give(d.item_id, d.count)
			if left == 0:
				SFX.play("pickup", -6.0)
				d.queue_free()
			else:
				d.count = left

func _animate(delta: float) -> void:
	sprite.flip_h = facing < 0
	held.position.x = 8.0 * facing
	held.flip_h = facing < 0
	if absf(vel.x) > 10.0 and on_floor:
		sprite.rotation = sin(Time.get_ticks_msec() * 0.02) * 0.06
	else:
		sprite.rotation = 0.0
	modulate.a = 0.5 if iframes > 0.0 else 1.0

func _update_held() -> void:
	var s = inventory[selected_slot]
	if s == null:
		held.texture = null
	else:
		held.texture = TexGen.icon(s["id"])
	inventory_changed.emit()

func select_slot(i: int) -> void:
	selected_slot = clampi(i, 0, 9)
	_update_held()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select_slot((selected_slot + 9) % 10)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select_slot((selected_slot + 1) % 10)

## ----- save -----

func save_data() -> Dictionary:
	return {
		"pos": [position.x, position.y],
		"hp": hp, "max_hp": max_hp,
		"inventory": inventory.duplicate(true),
		"armor": armor.duplicate(true),
		"selected": selected_slot,
	}

func load_data(d: Dictionary) -> void:
	position = Vector2(d["pos"][0], d["pos"][1])
	hp = d["hp"]
	max_hp = d["max_hp"]
	inventory = d["inventory"]
	inventory.resize(INV_SIZE)
	armor = d["armor"]
	selected_slot = d["selected"]
	_update_held()
	hp_changed.emit(hp, max_hp)
