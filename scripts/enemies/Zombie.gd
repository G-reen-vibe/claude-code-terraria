extends Enemy
## Night-time walker; shambles toward the player, hops over obstacles.
## Flees (and eventually despawns) at dawn.

var jump_cd := 0.0

func _ready() -> void:
	super()
	hp = 45
	max_hp = 45
	contact_damage = 12
	half = Vector2(6, 13)
	drops = [
		{"id": "lesser_healing_potion", "chance": 0.08},
		{"id": "gel", "chance": 0.2},
	]
	$Sprite.texture = TexGen.sprite("zombie")

func _physics_process(delta: float) -> void:
	jump_cd = maxf(0.0, jump_cd - delta)
	var d := dir_to_player()
	var run_dir := signf(d.x)
	if not GameState.is_night():
		run_dir = -run_dir  # flee in daylight
	vel.x = move_toward(vel.x, run_dir * 55.0, 400.0 * delta)
	vel.y = minf(vel.y + 900.0 * delta, 500.0)
	var res := TilePhysics.move_body(world, position, half, vel, delta)
	position = res["pos"]
	vel = res["vel"]
	if res["hit_wall"] and res["on_floor"] and jump_cd <= 0.0:
		vel.y = -310.0
		jump_cd = 0.8
	$Sprite.flip_h = run_dir < 0
	touch_player()
	if not GameState.is_night():
		despawn_range = 600.0
	maybe_despawn()
