extends Enemy
## Hopping slime. Green on the surface, blue underground (a bit tougher).

var blue := false
var hop_timer := 1.0

func setup_variant(is_blue: bool) -> void:
	blue = is_blue

func _ready() -> void:
	super()
	if blue:
		hp = 25
		max_hp = 25
		contact_damage = 7
	else:
		hp = 14
		max_hp = 14
		contact_damage = 6
	half = Vector2(9, 6)
	drops = [{"id": "gel", "count_min": 1, "count_max": 2, "chance": 1.0}]
	$Sprite.texture = TexGen.sprite("slime_blue" if blue else "slime_green")

func _physics_process(delta: float) -> void:
	vel.y = minf(vel.y + 900.0 * delta, 500.0)
	var res := TilePhysics.move_body(world, position, half, vel, delta)
	position = res["pos"]
	vel = res["vel"]
	if res["on_floor"]:
		vel.x = move_toward(vel.x, 0.0, 600.0 * delta)
		hop_timer -= delta
		if hop_timer <= 0.0:
			hop_timer = randf_range(1.0, 2.2)
			var d := dir_to_player()
			vel.y = randf_range(-300.0, -220.0)
			vel.x = signf(d.x) * randf_range(70.0, 110.0)
	$Sprite.scale.y = 1.0 - clampf(absf(vel.y) / 800.0, 0.0, 0.3)
	touch_player()
	maybe_despawn()
