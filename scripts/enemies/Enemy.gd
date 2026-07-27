extends Node2D
class_name Enemy
## Base class for all enemies. Handles hp, knockback, contact damage, drops.

var hp := 10
var max_hp := 10
var contact_damage := 5
var kb_resist := 0.0  # 0 = full knockback, 1 = immune
var half := Vector2(8, 8)
var vel := Vector2.ZERO
var world: Node2D
var player: Node2D
var despawn_range := 1500.0
var is_boss := false
var drops := []  # [{id, count_min, count_max, chance}]

func _ready() -> void:
	add_to_group("enemies")
	world = get_tree().get_first_node_in_group("world")
	player = get_tree().get_first_node_in_group("player")
	max_hp = hp

func hit_rect() -> Rect2:
	return Rect2(position - half, half * 2.0)

func take_damage(dmg: int, kb: Vector2) -> void:
	hp -= dmg
	SFX.play("hit", -4.0)
	modulate = Color(1.6, 0.9, 0.9)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color.WHITE, 0.15)
	vel += kb * (1.0 - kb_resist)
	if hp <= 0:
		die()

func die() -> void:
	for d in drops:
		if randf() < d.get("chance", 1.0):
			world.spawn_drop(d["id"], randi_range(d.get("count_min", 1), d.get("count_max", 1)), position)
	queue_free()

func touch_player() -> void:
	if player != null and is_instance_valid(player) and player.alive:
		if hit_rect().intersects(player.hit_rect()):
			player.hurt(contact_damage, position.x)

func maybe_despawn() -> void:
	if is_boss:
		return
	if player == null or not is_instance_valid(player):
		return
	if position.distance_to(player.position) > despawn_range:
		queue_free()

func dir_to_player() -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	return (player.position - position).normalized()
