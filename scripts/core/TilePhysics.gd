class_name TilePhysics
## Simple AABB-vs-tile-grid physics used by the player, enemies and items.
## Bodies are axis-aligned boxes; movement resolves X then Y against solid tiles.

const TS := 16.0
const EPS := 0.01

## Moves a box of half-extents `half` at `pos` (centre) by vel*delta through
## `world`. Returns {pos, vel, on_floor, hit_wall, hit_ceiling}.
static func move_body(world, pos: Vector2, half: Vector2, vel: Vector2, delta: float) -> Dictionary:
	var on_floor := false
	var hit_wall := false
	var hit_ceiling := false

	# X axis
	var dx := vel.x * delta
	if dx != 0.0:
		var nx := pos.x + dx
		if _overlaps_solid(world, Vector2(nx, pos.y), half):
			if dx > 0.0:
				var tile_edge := floorf((nx + half.x) / TS) * TS
				nx = tile_edge - half.x - EPS
			else:
				var tile_edge := floorf((nx - half.x) / TS + 1.0) * TS
				nx = tile_edge + half.x + EPS
			if _overlaps_solid(world, Vector2(nx, pos.y), half):
				nx = pos.x
			vel.x = 0.0
			hit_wall = true
		pos.x = nx

	# Y axis
	var dy := vel.y * delta
	if dy != 0.0:
		var ny := pos.y + dy
		if _overlaps_solid(world, Vector2(pos.x, ny), half):
			if dy > 0.0:
				var tile_edge := floorf((ny + half.y) / TS) * TS
				ny = tile_edge - half.y - EPS
				on_floor = true
			else:
				var tile_edge := floorf((ny - half.y) / TS + 1.0) * TS
				ny = tile_edge + half.y + EPS
				hit_ceiling = true
			if _overlaps_solid(world, Vector2(pos.x, ny), half):
				ny = pos.y
			vel.y = 0.0
		pos.y = ny
	elif _overlaps_solid(world, Vector2(pos.x, pos.y + 1.0), half):
		on_floor = true

	return {"pos": pos, "vel": vel, "on_floor": on_floor, "hit_wall": hit_wall, "hit_ceiling": hit_ceiling}

static func _overlaps_solid(world, pos: Vector2, half: Vector2) -> bool:
	var x0 := int(floorf((pos.x - half.x) / TS))
	var x1 := int(floorf((pos.x + half.x) / TS))
	var y0 := int(floorf((pos.y - half.y) / TS))
	var y1 := int(floorf((pos.y + half.y) / TS))
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if world.is_solid(tx, ty):
				return true
	return false

static func grounded(world, pos: Vector2, half: Vector2) -> bool:
	return _overlaps_solid(world, Vector2(pos.x, pos.y + 1.0), half)
