extends Enemy
## Flying swooper used for Demon Eyes, Servants of Cthulhu and Eaters of Souls.

@export var variant := "demon_eye"

var _charge_cd := 0.0
var _charging := false

func setup_variant(v: String) -> void:
	variant = v

func _ready() -> void:
	super()
	match variant:
		"demon_eye":
			hp = 60
			contact_damage = 18
			half = Vector2(7, 7)
			drops = [{"id": "lens", "chance": 0.4}]
		"servant":
			hp = 8
			contact_damage = 12
			half = Vector2(5, 5)
			drops = []
			despawn_range = 2500.0
		"eater_of_souls":
			hp = 40
			contact_damage = 22
			half = Vector2(10, 7)
			drops = [{"id": "rotten_chunk", "count_min": 1, "count_max": 2, "chance": 0.6}]
	max_hp = hp
	$Sprite.texture = TexGen.sprite(variant if variant != "eater_of_souls" else "eater_of_souls")

func _physics_process(delta: float) -> void:
	var d := dir_to_player()
	var speed := 130.0 if variant == "demon_eye" else (170.0 if variant == "eater_of_souls" else 150.0)
	_charge_cd -= delta
	if _charging:
		# keep momentum, small correction
		vel = vel.lerp(d * speed * 1.9, 0.6 * delta)
		if _charge_cd <= 0.0:
			_charging = false
			_charge_cd = randf_range(1.4, 2.6)
	else:
		# hover offset above player, then charge
		var target := Vector2.ZERO
		if player != null and is_instance_valid(player):
			target = player.position + Vector2(signf(position.x - player.position.x) * 90.0, -70.0)
		vel = vel.lerp((target - position).normalized() * speed, 2.2 * delta)
		if _charge_cd <= 0.0 and position.distance_to(player.position if player else position) < 260.0:
			_charging = true
			_charge_cd = 0.8
			vel = d * speed * 1.9
	position += vel * delta
	rotation = 0.0
	$Sprite.flip_h = d.x < 0
	touch_player()
	maybe_despawn()
