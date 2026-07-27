class_name WorldGen
## Procedural world generation: surface terrain, caves, ores, trees,
## the Corruption biome with chasms / shadow orbs / demon altars, life crystals.

const W := 1200
const H := 400
const SURFACE_BASE := 120

static func generate(seed_val: int) -> Dictionary:
	var t := DB.T
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var grid := PackedInt32Array()
	grid.resize(W * H)

	var surf_noise := FastNoiseLite.new()
	surf_noise.seed = seed_val
	surf_noise.frequency = 0.006
	surf_noise.fractal_octaves = 3

	var dirt_noise := FastNoiseLite.new()
	dirt_noise.seed = seed_val + 1
	dirt_noise.frequency = 0.02

	var cave_noise := FastNoiseLite.new()
	cave_noise.seed = seed_val + 2
	cave_noise.frequency = 0.035
	cave_noise.fractal_octaves = 2

	var worm_noise := FastNoiseLite.new()
	worm_noise.seed = seed_val + 3
	worm_noise.frequency = 0.02

	# --- surface heights ---
	var surface := PackedInt32Array()
	surface.resize(W)
	for x in W:
		surface[x] = SURFACE_BASE + int(surf_noise.get_noise_1d(x) * 28.0)
	# flat spawn platform in the middle
	var spawn_x := W / 2
	var spawn_surf := surface[spawn_x]
	for x in range(spawn_x - 6, spawn_x + 7):
		surface[x] = spawn_surf

	# --- base strata ---
	for x in W:
		var s := surface[x]
		var dirt_depth := 14 + int(dirt_noise.get_noise_1d(x * 2.0) * 6.0)
		for y in range(s, H):
			var id: int
			if y >= H - 3:
				id = t.BEDROCK
			elif y < s + dirt_depth:
				id = t.GRASS if y == s else t.DIRT
			else:
				id = t.STONE
			grid[x + y * W] = id

	# --- sand patches near world edges ---
	for side in [rng.randi_range(40, 90), W - rng.randi_range(80, 130)]:
		var width := rng.randi_range(30, 55)
		for x in range(max(1, side - width / 2), min(W - 1, side + width / 2)):
			var s := surface[x]
			for y in range(s, s + rng.randi_range(4, 9)):
				grid[x + y * W] = t.SAND

	# --- caves (cheese + spaghetti) ---
	for x in W:
		var s := surface[x]
		for y in range(s + 5, H - 3):
			var idx := x + y * W
			if grid[idx] == t.BEDROCK:
				continue
			var deep := float(y - s) / float(H - s)
			var n := cave_noise.get_noise_2d(x, y * 1.3)
			if n > 0.42 - deep * 0.12:
				grid[idx] = t.AIR
			elif absf(worm_noise.get_noise_2d(x * 1.4, y * 1.4)) < 0.035 and y > s + 12:
				grid[idx] = t.AIR

	# protect spawn column
	for x in range(spawn_x - 6, spawn_x + 7):
		var s := surface[x]
		for y in range(s, s + 6):
			if grid[x + y * W] == t.AIR:
				grid[x + y * W] = t.DIRT if y < s + 4 else t.STONE
		grid[x + s * W] = t.GRASS

	# --- ore veins ---
	var ore_specs := [
		[t.COPPER_ORE, 260, 0.02, 0.45],
		[t.IRON_ORE, 200, 0.15, 0.65],
		[t.SILVER_ORE, 150, 0.35, 0.85],
		[t.GOLD_ORE, 110, 0.55, 0.98],
	]
	for spec in ore_specs:
		for i in int(spec[1]):
			var ox := rng.randi_range(5, W - 5)
			var s := surface[ox]
			var ymin := s + int((H - s) * float(spec[2]))
			var ymax := s + int((H - s) * float(spec[3]))
			if ymax <= ymin:
				continue
			var oyy := rng.randi_range(ymin, mini(ymax, H - 5))
			_ore_blob(grid, rng, ox, oyy, int(spec[0]), rng.randi_range(6, 16))

	# --- corruption biome ---
	var corr_center: int
	if rng.randf() < 0.5:
		corr_center = rng.randi_range(200, 320)
	else:
		corr_center = W - rng.randi_range(200, 320)
	var corr_half := 90
	var orbs: Array[Vector2i] = []
	var altars: Array[Vector2i] = []
	for x in range(corr_center - corr_half, corr_center + corr_half):
		if x < 1 or x >= W - 1:
			continue
		var s := surface[x]
		for y in range(s, min(s + 110, H - 3)):
			var idx := x + y * W
			match grid[idx]:
				t.GRASS:
					grid[idx] = t.CORRUPT_GRASS
				t.STONE:
					grid[idx] = t.EBONSTONE
				t.SAND:
					grid[idx] = t.EBONSTONE
	# chasms
	for ci in 3:
		var cx := corr_center + (ci - 1) * rng.randi_range(30, 45)
		cx = clampi(cx, 20, W - 20)
		var s := surface[cx]
		var depth := rng.randi_range(65, 85)
		var wobble := rng.randf_range(0.0, TAU)
		for y in range(s - 1, s + depth):
			if y >= H - 5:
				break
			var off := int(sin(y * 0.15 + wobble) * 3.0)
			for dx in range(-2, 3):
				var x := cx + off + dx
				if x > 1 and x < W - 1:
					grid[x + y * W] = t.AIR
			# ebonstone lining
			for dx2: int in [-4, -3, 3, 4]:
				var x2: int = cx + off + dx2
				if x2 > 1 and x2 < W - 1 and y > s + 2:
					var idx2: int = x2 + y * W
					if grid[idx2] != t.AIR:
						grid[idx2] = t.EBONSTONE
		# orb chamber at the bottom
		var by := mini(s + depth + 3, H - 8)
		var bx := cx + int(sin((s + depth) * 0.15 + wobble) * 3.0)
		for y in range(by - 4, by + 3):
			for x in range(bx - 6, bx + 7):
				if x > 1 and x < W - 1 and y < H - 3:
					grid[x + y * W] = t.EBONSTONE if (y == by + 2 or x == bx - 6 or x == bx + 6 or y == by - 4) else t.AIR
		grid[bx + (by + 1) * W] = t.SHADOW_ORB
		orbs.append(Vector2i(bx, by + 1))
		if bx - 3 > 1:
			grid[(bx - 3) + (by + 1) * W] = t.DEMON_ALTAR
			altars.append(Vector2i(bx - 3, by + 1))
		# demonite around the chamber
		for i in 4:
			_ore_blob(grid, rng, bx + rng.randi_range(-9, 9), by + rng.randi_range(-8, 6), t.DEMONITE_ORE, rng.randi_range(5, 10))

	# a few extra surface demon altars in the corruption
	var alt_x := corr_center + rng.randi_range(-40, 40)
	alt_x = clampi(alt_x, 5, W - 5)
	var alt_y := surface[alt_x] - 1
	if grid[alt_x + (alt_y + 1) * W] != t.AIR and grid[alt_x + alt_y * W] == t.AIR:
		grid[alt_x + alt_y * W] = t.DEMON_ALTAR
		altars.append(Vector2i(alt_x, alt_y))

	# --- trees on grass ---
	var tree_count := 0
	var x_t := 8
	while x_t < W - 8:
		var s := surface[x_t]
		if grid[x_t + s * W] == t.GRASS and rng.randf() < 0.30 and absi(x_t - spawn_x) > 4:
			var height := rng.randi_range(5, 10)
			var ok := true
			for y in range(s - height - 3, s):
				if y < 1 or grid[x_t + y * W] != t.AIR:
					ok = false
					break
			if ok:
				for y in range(s - height, s):
					grid[x_t + y * W] = t.TREE
				var ty := s - height
				for dy in range(-2, 1):
					for dx in range(-2, 3):
						var lx := x_t + dx
						var ly := ty + dy
						if lx > 0 and lx < W and ly > 0 and absi(dx) + absi(dy) < 4:
							if grid[lx + ly * W] == t.AIR:
								grid[lx + ly * W] = t.LEAVES
				tree_count += 1
				x_t += rng.randi_range(3, 7)
				continue
		x_t += 1

	# --- life crystals in caves ---
	var crystals := 0
	var attempts := 0
	while crystals < 28 and attempts < 6000:
		attempts += 1
		var x := rng.randi_range(5, W - 5)
		var s := surface[x]
		var y := rng.randi_range(s + 25, H - 6)
		var idx := x + y * W
		if grid[idx] == t.AIR and DB.is_solid(grid[x + (y + 1) * W]):
			grid[idx] = t.LIFE_CRYSTAL
			crystals += 1

	return {
		"grid": grid, "w": W, "h": H,
		"surface": surface,
		"spawn": Vector2i(spawn_x, spawn_surf - 3),
		"corruption_center": corr_center,
		"corruption_half": corr_half + 30,
		"orbs": orbs,
		"altars": altars,
		"tree_count": tree_count,
		"crystal_count": crystals,
	}

static func _ore_blob(grid: PackedInt32Array, rng: RandomNumberGenerator, x: int, y: int, ore: int, size: int) -> void:
	var t := DB.T
	var cx := float(x)
	var cy := float(y)
	for i in size:
		var ix := int(cx)
		var iy := int(cy)
		for dy in range(0, 2):
			for dx in range(0, 2):
				var px := ix + dx
				var py := iy + dy
				if px > 1 and px < W - 2 and py > 1 and py < H - 4:
					var idx := px + py * W
					if grid[idx] == t.STONE or grid[idx] == t.DIRT or grid[idx] == t.EBONSTONE:
						grid[idx] = ore
		cx += rng.randf_range(-1.5, 1.5)
		cy += rng.randf_range(-1.2, 1.2)
