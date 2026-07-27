extends Enemy
## Eye of Cthulhu. Phase 1: hovers and spawns Servants, occasional charges.
## Phase 2 (below half health): faster, relentless charging.

const FLYER := preload("res://scenes/enemies/Flyer.tscn")

var boss_name := "Eye of Cthulhu"
var state := "hover"
var state_t := 3.0
var charges_left := 0
var servant_cd := 4.0
var phase2 := false

func _ready() -> void:
	super()
	is_boss = true
	hp = 2800
	max_hp = 2800
	contact_damage = 15
	half = Vector2(26, 26)
	kb_resist = 1.0
	despawn_range = 1e9
	add_to_group("bosses")
	$Sprite.texture = TexGen.sprite("eoc")
	SFX.play("roar")

func boss_hp() -> int:
	return maxi(hp, 0)

func boss_max_hp() -> int:
	return max_hp

func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.alive:
		# player died: drift up and leave
		position.y -= 200.0 * delta
		state_t -= delta
		if state_t < -3.0:
			queue_free()
		return
	if not phase2 and hp < max_hp / 2:
		phase2 = true
		contact_damage = 23
		GameState.say("The Eye of Cthulhu is enraged!", Color("ff6a6a"))
		SFX.play("roar")
	state_t -= delta
	servant_cd -= delta
	match state:
		"hover":
			var target: Vector2 = player.position + Vector2(0, -140.0)
			vel = vel.lerp((target - position) * 2.2, 2.0 * delta)
			vel = vel.limit_length(320.0 if phase2 else 240.0)
			if not phase2 and servant_cd <= 0.0 and get_tree().get_nodes_in_group("servants").size() < 3:
				servant_cd = 4.0
				_spawn_servant()
			if state_t <= 0.0:
				state = "aim"
				state_t = 0.5
				charges_left = 4 if phase2 else 3
		"aim":
			vel = vel.lerp(Vector2.ZERO, 4.0 * delta)
			if state_t <= 0.0:
				state = "charge"
				state_t = 0.9
				vel = dir_to_player() * (520.0 if phase2 else 420.0)
				SFX.play("swing")
		"charge":
			if state_t <= 0.0:
				charges_left -= 1
				if charges_left <= 0:
					state = "hover"
					state_t = randf_range(3.0, 4.5) if not phase2 else randf_range(1.5, 2.5)
				else:
					state = "aim"
					state_t = 0.4 if phase2 else 0.6
	position += vel * delta
	rotation = lerp_angle(rotation, (dir_to_player()).angle() if state == "charge" else 0.0, 5.0 * delta)
	$Sprite.flip_h = dir_to_player().x < 0
	touch_player()

func _spawn_servant() -> void:
	var s := FLYER.instantiate()
	s.setup_variant("servant")
	s.position = position + Vector2(randf_range(-30, 30), randf_range(-30, 30))
	s.add_to_group("servants")
	get_parent().add_child(s)

func die() -> void:
	GameState.eoc_defeated = true
	GameState.say("The Eye of Cthulhu has been defeated!", Color("9aff9a"))
	SFX.play("explode")
	world.spawn_drop("demonite_ore", randi_range(30, 60), position)
	world.spawn_drop("lesser_healing_potion", 5, position)
	queue_free()
