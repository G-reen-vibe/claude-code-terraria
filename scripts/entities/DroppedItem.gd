extends Node2D
## An item lying in the world; falls with gravity, attracted to the player.

var item_id := ""
var count := 1
var vel := Vector2.ZERO
var pickup_delay := 0.4
var lifetime := 300.0
var world: Node2D

@onready var sprite: Sprite2D = $Sprite

func setup(id: String, n: int) -> void:
	item_id = id
	count = n
	vel = Vector2(randf_range(-40, 40), randf_range(-120, -60))

func _ready() -> void:
	add_to_group("drops")
	sprite.texture = TexGen.icon(item_id)
	world = get_tree().get_first_node_in_group("world")

func attract(target: Vector2) -> void:
	vel = vel.lerp((target - position).normalized() * 220.0, 0.4)

func _physics_process(delta: float) -> void:
	pickup_delay = maxf(0.0, pickup_delay - delta)
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	vel.y = minf(vel.y + 700.0 * delta, 400.0)
	vel.x = move_toward(vel.x, 0.0, 150.0 * delta)
	if world != null:
		var res := TilePhysics.move_body(world, position, Vector2(4, 4), vel, delta)
		position = res["pos"]
		vel = res["vel"]
	rotation = 0.0
