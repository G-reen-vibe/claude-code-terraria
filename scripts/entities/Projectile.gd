extends Node2D
## Player projectile (arrow or bullet). Straight bullets, arcing arrows.

var vel := Vector2.ZERO
var damage := 5
var is_bullet := false
var world: Node2D
var life := 3.0

@onready var sprite: Sprite2D = $Sprite

func setup(w: Node2D, pos: Vector2, v: Vector2, dmg: int, bullet: bool) -> void:
	world = w
	position = pos
	vel = v
	damage = dmg
	is_bullet = bullet

func _ready() -> void:
	sprite.texture = TexGen.sprite("bullet" if is_bullet else "arrow_p")

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if not is_bullet:
		vel.y += 500.0 * delta
	position += vel * delta
	rotation = vel.angle()
	var t: Vector2i = world.tile_at_world(position)
	if world.is_solid(t.x, t.y):
		queue_free()
		return
	var r := Rect2(position - Vector2(3, 3), Vector2(6, 6))
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and r.intersects(e.hit_rect()):
			e.take_damage(damage, vel.normalized() * 120.0)
			queue_free()
			return
