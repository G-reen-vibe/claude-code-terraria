extends Node2D
## The Eater of Worlds: a giant burrowing worm made of segments. Killing a
## middle segment splits it into two independent worms, exactly like Terraria.
## Destroy every segment to win.

const SEGMENT_SCENE := preload("res://scenes/enemies/WormSegment.tscn")
const TOTAL_SEGMENTS := 36
const SPACING := 13.0
const GROUND_SPEED := 260.0
const TURN_RATE := 3.2

var boss_name := "Eater of Worlds"
var worms: Array = []  # Array of Arrays of WormSegment
var world: Node2D
var player: Node2D
var total_max_hp := 1
var _despawn_t := 0.0

func _ready() -> void:
	add_to_group("bosses")
	world = get_tree().get_first_node_in_group("world")
	player = get_tree().get_first_node_in_group("player")
	_spawn_worm()
	GameState.say("Eater of Worlds has awoken!", Color("d43f5e"))
	SFX.play("roar")

func _spawn_worm() -> void:
	var origin: Vector2 = player.position + Vector2(randf_range(-60, 60), 320.0)
	var worm: Array = []
	var mx := 0
	for i in TOTAL_SEGMENTS:
		var seg: WormSegment = SEGMENT_SCENE.instantiate()
		seg.controller = self
		if i == 0:
			seg.kind = WormSegment.Kind.HEAD
			seg.hp = 65
		elif i == TOTAL_SEGMENTS - 1:
			seg.kind = WormSegment.Kind.TAIL
			seg.hp = 220
		else:
			seg.kind = WormSegment.Kind.BODY
			seg.hp = 150
		mx += seg.hp
		seg.position = origin + Vector2(0, i * SPACING)
		add_child(seg)
		worm.append(seg)
	worms.append(worm)
	total_max_hp = mx

func boss_hp() -> int:
	var t := 0
	for worm in worms:
		for seg in worm:
			if is_instance_valid(seg):
				t += maxi(seg.hp, 0)
	return t

func boss_max_hp() -> int:
	return total_max_hp

func segment_count() -> int:
	var n := 0
	for worm in worms:
		n += worm.size()
	return n

func _physics_process(delta: float) -> void:
	if worms.is_empty():
		return
	var player_ok: bool = player != null and is_instance_valid(player) and player.alive
	if not player_ok:
		_despawn_t += delta
		if _despawn_t > 4.0:
			for worm in worms:
				for seg in worm:
					if is_instance_valid(seg):
						seg.queue_free()
			worms.clear()
			queue_free()
			return
	for worm in worms:
		_move_worm(worm, delta, player_ok)

func _move_worm(worm: Array, delta: float, player_ok: bool) -> void:
	if worm.is_empty():
		return
	var head: WormSegment = worm[0]
	var t: Vector2i = world.tile_at_world(head.position)
	var in_ground: bool = world.is_solid(t.x, t.y)
	var target: Vector2
	if player_ok:
		target = player.position
	else:
		target = head.position + Vector2(0, 1000)  # burrow away
	var desired := (target - head.position).normalized()
	if in_ground:
		var cur := head.vel.normalized() if head.vel.length() > 1.0 else desired
		var ang := cur.angle()
		var want := desired.angle()
		ang = rotate_toward(ang, want, TURN_RATE * delta)
		head.vel = Vector2.from_angle(ang) * GROUND_SPEED
	else:
		# airborne: gravity arc, slight steering
		head.vel.y += 380.0 * delta
		head.vel.x = move_toward(head.vel.x, desired.x * GROUND_SPEED, 80.0 * delta)
		head.vel = head.vel.limit_length(430.0)
	head.position += head.vel * delta
	head.rotation = head.vel.angle()
	# keep the worm inside the world
	head.position.x = clampf(head.position.x, 16.0, world.W * 16.0 - 16.0)
	head.position.y = clampf(head.position.y, 16.0, world.H * 16.0 - 16.0)
	# followers
	for i in range(1, worm.size()):
		var seg: WormSegment = worm[i]
		var prev: WormSegment = worm[i - 1]
		var d: Vector2 = seg.position - prev.position
		if d.length() < 0.01:
			d = Vector2.DOWN
		seg.position = prev.position + d.normalized() * SPACING
		seg.rotation = (-d).angle()
	# contact damage
	if player_ok:
		var prect: Rect2 = player.hit_rect()
		for seg in worm:
			if seg.hit_rect().intersects(prect):
				player.hurt(seg.contact_damage(), seg.position.x)
				break

func segment_died(seg: WormSegment) -> void:
	for wi in worms.size():
		var worm: Array = worms[wi]
		var idx := worm.find(seg)
		if idx < 0:
			continue
		# per-segment drops
		if randf() < 0.5:
			world.spawn_drop("demonite_ore", randi_range(1, 3), seg.position)
		if randf() < 0.2:
			world.spawn_drop("shadow_scale", 1, seg.position)
		worm.remove_at(idx)
		seg.queue_free()
		var front := worm.slice(0, idx)
		var back := worm.slice(idx)
		worms.remove_at(wi)
		for part in [front, back]:
			if part.size() >= 2:
				var h: WormSegment = part[0]
				if h.kind != WormSegment.Kind.HEAD:
					h.set_kind(WormSegment.Kind.HEAD)
					h.hp = mini(h.hp, 65)
					h.vel = Vector2.ZERO
				var tl: WormSegment = part[part.size() - 1]
				if tl.kind != WormSegment.Kind.TAIL:
					tl.set_kind(WormSegment.Kind.TAIL)
				worms.append(part)
			else:
				# 1-segment leftovers die outright
				for s in part:
					if randf() < 0.5:
						world.spawn_drop("demonite_ore", 1, s.position)
					s.queue_free()
		break
	if segment_count() == 0:
		_defeated()

func _defeated() -> void:
	GameState.eow_defeated = true
	GameState.say("The Eater of Worlds has been defeated!", Color("9aff9a"))
	GameState.say("You have conquered the Corruption. Craft Shadow armor at an anvil!", Color("c9a0ff"))
	SFX.play("explode")
	var pos: Vector2 = player.position if player != null and is_instance_valid(player) else Vector2.ZERO
	world.spawn_drop("demonite_ore", 20, pos + Vector2(0, -20))
	world.spawn_drop("shadow_scale", 10, pos + Vector2(10, -20))
	queue_free()
