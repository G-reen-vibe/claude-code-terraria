extends Node2D
class_name WormSegment
## One segment of the Eater of Worlds. Damage is routed through the controller
## so the worm can split when a middle segment dies.

enum Kind { HEAD, BODY, TAIL }

var kind := Kind.BODY
var hp := 150
var controller: Node2D
var vel := Vector2.ZERO  # only used by head segments
var half := Vector2(8, 8)

@onready var sprite: Sprite2D = $Sprite

func _ready() -> void:
	add_to_group("enemies")
	_apply_kind()

func set_kind(k: int) -> void:
	kind = k
	match k:
		Kind.HEAD:
			hp = mini(hp, 65)
		Kind.TAIL:
			hp = mini(hp, 220)
	if is_inside_tree():
		_apply_kind()

func _apply_kind() -> void:
	match kind:
		Kind.HEAD:
			sprite.texture = TexGen.sprite("eow_head")
		Kind.TAIL:
			sprite.texture = TexGen.sprite("eow_tail")
		_:
			sprite.texture = TexGen.sprite("eow_body")

func contact_damage() -> int:
	match kind:
		Kind.HEAD:
			return 22
		Kind.TAIL:
			return 11
		_:
			return 13

func hit_rect() -> Rect2:
	return Rect2(position - half, half * 2.0)

func take_damage(dmg: int, _kb: Vector2) -> void:
	hp -= dmg
	SFX.play("hit", -4.0)
	modulate = Color(1.6, 0.9, 0.9)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color.WHITE, 0.15)
	if hp <= 0 and controller != null:
		controller.segment_died(self)
