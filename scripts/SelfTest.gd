extends Node
## Headless integration test suite. Run with:
##   godot --headless --path . -- --selftest --seed=12345
## Exercises world gen, mining, building, crafting, combat, both bosses and
## save/load, then quits with exit code 0 (pass) or 1 (fail).

var main: Node2D
var world: Node2D
var player: Node2D
var failures: Array[String] = []
var checks := 0

func run(m: Node2D) -> void:
	main = m
	world = m.world
	player = m.player
	_run_all.call_deferred()

func ok(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  PASS: ", label)
	else:
		failures.append(label)
		printerr("  FAIL: ", label)

func frames(n: int) -> void:
	for i in n:
		await main.get_tree().physics_frame

func _run_all() -> void:
	print("=== SELFTEST START ===")
	await _test_worldgen()
	await _test_mining()
	await _test_building()
	await _test_crafting()
	await _test_orb()
	await _test_enemies()
	await _test_spawner()
	await _test_eoc()
	await _test_eow()
	await _test_save_load()
	await _test_determinism()
	print("=== SELFTEST DONE: %d checks, %d failures ===" % [checks, failures.size()])
	if failures.is_empty():
		print("ALL TESTS PASSED")
		main.get_tree().quit(0)
	else:
		for f in failures:
			printerr("FAILED: ", f)
		main.get_tree().quit(1)

func _find_tile(id: int) -> Vector2i:
	for y in world.H:
		for x in world.W:
			if world.get_tile(x, y) == id:
				return Vector2i(x, y)
	return Vector2i(-1, -1)

func _test_worldgen() -> void:
	print("-- worldgen --")
	ok(world.W == WorldGen.W and world.H == WorldGen.H, "world dimensions")
	var spawn: Vector2i = world.spawn_tile
	ok(world.is_solid(spawn.x, spawn.y + 3), "solid ground below spawn")
	ok(world.get_tile(spawn.x, spawn.y) == DB.T.AIR, "spawn tile is air")
	for pair in [[DB.T.COPPER_ORE, 200], [DB.T.IRON_ORE, 150], [DB.T.SILVER_ORE, 100],
			[DB.T.GOLD_ORE, 60], [DB.T.DEMONITE_ORE, 30], [DB.T.EBONSTONE, 800]]:
		var c: int = world.count_tiles(pair[0])
		ok(c >= pair[1], "%s count %d >= %d" % [DB.tile(pair[0])["name"], c, pair[1]])
	ok(world.count_tiles(DB.T.SHADOW_ORB) == 3, "exactly 3 shadow orbs")
	ok(world.count_tiles(DB.T.DEMON_ALTAR) >= 3, "demon altars present")
	ok(world.meta["tree_count"] > 15, "trees generated (%d)" % world.meta["tree_count"])
	ok(world.meta["crystal_count"] >= 20, "life crystals generated (%d)" % world.meta["crystal_count"])
	var air_under := 0
	var total_under := 0
	for y in range(200, 350):
		for x in range(100, world.W - 100, 3):
			total_under += 1
			if world.get_tile(x, y) == DB.T.AIR:
				air_under += 1
	var ratio := float(air_under) / total_under
	ok(ratio > 0.05 and ratio < 0.5, "cave air ratio sane (%.2f)" % ratio)
	await frames(1)

func _drops_of(id: String) -> int:
	var n := 0
	for d in main.get_tree().get_nodes_in_group("drops"):
		if is_instance_valid(d) and d.item_id == id:
			n += d.count
	return n

func _test_mining() -> void:
	print("-- mining --")
	var s: Vector2i = world.spawn_tile
	var target := Vector2i(s.x, s.y + 3)
	var tile0: int = world.get_tile(target.x, target.y)
	ok(tile0 == DB.T.GRASS or tile0 == DB.T.DIRT, "target is grass/dirt")
	var pick: Dictionary = DB.item("copper_pickaxe")
	var broke := false
	for i in 20:
		if world.damage_tile(target.x, target.y, pick):
			broke = true
			break
	ok(broke, "copper pickaxe breaks dirt")
	ok(world.get_tile(target.x, target.y) == DB.T.AIR, "mined tile is air")
	await frames(2)
	ok(_drops_of("dirt") >= 1, "dirt drop spawned")
	# gating: copper pickaxe cannot mine ebonstone
	var eb := _find_tile(DB.T.EBONSTONE)
	ok(eb.x >= 0, "found ebonstone")
	var res: bool = world.damage_tile(eb.x, eb.y, pick)
	ok(res == false and world.get_tile(eb.x, eb.y) == DB.T.EBONSTONE, "ebonstone resists copper pickaxe")
	var nightmare: Dictionary = DB.item("nightmare_pickaxe")
	for i in 20:
		if world.damage_tile(eb.x, eb.y, nightmare):
			break
	ok(world.get_tile(eb.x, eb.y) == DB.T.AIR, "nightmare pickaxe breaks ebonstone")
	# tree felling
	var tr := _find_tile(DB.T.TREE)
	ok(tr.x >= 0, "found a tree")
	# find its base
	var base := tr
	while world.get_tile(base.x, base.y + 1) == DB.T.TREE:
		base.y += 1
	var axe: Dictionary = DB.item("copper_axe")
	for i in 20:
		if world.damage_tile(base.x, base.y, axe):
			break
	ok(world.get_tile(base.x, base.y) == DB.T.AIR, "tree base chopped")
	ok(world.get_tile(tr.x, tr.y) == DB.T.AIR, "whole trunk felled")
	await frames(2)
	ok(_drops_of("wood") >= 6, "wood dropped from tree")

func _test_building() -> void:
	print("-- building --")
	var s: Vector2i = world.spawn_tile
	var spot := Vector2i(s.x + 3, s.y + 2)
	world.set_tile(spot.x, spot.y, DB.T.AIR)
	var placed: bool = world.place_tile(spot.x, spot.y, DB.item("dirt"), [])
	ok(placed and world.get_tile(spot.x, spot.y) == DB.T.DIRT, "placed dirt block")
	var mid_air := Vector2i(s.x, s.y - 15)
	ok(not world.place_tile(mid_air.x, mid_air.y, DB.item("dirt"), []), "cannot place in mid-air")
	# furniture requires floor
	var fspot := Vector2i(s.x - 3, s.y + 2)
	world.set_tile(fspot.x, fspot.y, DB.T.AIR)
	if not world.is_solid(fspot.x, fspot.y + 1):
		world.set_tile(fspot.x, fspot.y + 1, DB.T.DIRT)
	ok(world.place_tile(fspot.x, fspot.y, DB.item("workbench"), []), "placed workbench on floor")
	world.set_tile(fspot.x, fspot.y, DB.T.AIR)

func _test_crafting() -> void:
	print("-- crafting --")
	var give_and_count := func(id: String, n: int):
		player.give(id, n)
	give_and_count.call("wood", 200)
	var r_workbench: Dictionary = _recipe("workbench")
	ok(player.craft(r_workbench), "crafted workbench (no station)")
	ok(player.count_item("workbench") >= 1, "workbench in inventory")
	# place stations around the player
	var s: Vector2i = player.tile_pos()
	world.set_tile(s.x + 2, s.y, DB.T.WORKBENCH)
	player.give("gel", 10)
	ok(player.craft(_recipe("torch")), "crafted torches")
	player.give("stone", 40)
	ok(player.craft(_recipe("furnace")), "crafted furnace at workbench")
	world.set_tile(s.x + 3, s.y, DB.T.FURNACE)
	player.give("copper_ore", 3)
	ok(player.craft(_recipe("copper_bar")), "smelted copper bar at furnace")
	player.give("iron_bar", 5)
	ok(player.craft(_recipe("anvil")), "crafted anvil")
	world.set_tile(s.x + 4, s.y, DB.T.ANVIL)
	player.give("iron_bar", 8)
	ok(player.craft(_recipe("iron_sword")), "forged iron sword at anvil")
	# altar recipes need a demon altar
	var r_eye: Dictionary = _recipe("suspicious_eye")
	player.give("lens", 6)
	ok(not player.craft(r_eye), "suspicious eye needs demon altar")
	world.set_tile(s.x - 2, s.y, DB.T.DEMON_ALTAR)
	ok(player.craft(r_eye), "crafted suspicious eye at altar")
	player.give("rotten_chunk", 15)
	ok(player.craft(_recipe("worm_food")), "crafted worm food at altar")
	world.set_tile(s.x - 2, s.y, DB.T.AIR)

func _recipe(result: String) -> Dictionary:
	for r in DB.recipes:
		if r["result"] == result:
			return r
	return {}

func _test_orb() -> void:
	print("-- shadow orbs --")
	var s: Vector2i = player.tile_pos()
	world.set_tile(s.x + 5, s.y, DB.T.SHADOW_ORB)
	var pick: Dictionary = DB.item("copper_pickaxe")
	for i in 10:
		if world.damage_tile(s.x + 5, s.y, pick):
			break
	ok(world.get_tile(s.x + 5, s.y) == DB.T.AIR, "shadow orb smashed")
	ok(GameState.orbs_broken == 1, "orb counter incremented")
	await frames(2)
	ok(_drops_of("musket") >= 1, "first orb dropped a musket")

func _test_enemies() -> void:
	print("-- enemies --")
	var slime: Node2D = main.SLIME.instantiate()
	slime.setup_variant(false)
	slime.position = player.position + Vector2(120, -20)
	main.entities.add_child(slime)
	await frames(30)
	ok(is_instance_valid(slime), "slime alive after 30 frames")
	var gel0 := _drops_of("gel")
	slime.take_damage(999, Vector2.ZERO)
	await frames(2)
	ok(not is_instance_valid(slime) or slime.is_queued_for_deletion(), "slime died")
	ok(_drops_of("gel") > gel0, "slime dropped gel")
	var zombie: Node2D = main.ZOMBIE.instantiate()
	zombie.position = player.position + Vector2(150, -20)
	main.entities.add_child(zombie)
	var flyer: Node2D = main.FLYER.instantiate()
	flyer.setup_variant("eater_of_souls")
	flyer.position = player.position + Vector2(-150, -80)
	main.entities.add_child(flyer)
	await frames(20)
	ok(is_instance_valid(zombie), "zombie simulates")
	ok(is_instance_valid(flyer), "eater of souls simulates")
	zombie.take_damage(999, Vector2.ZERO)
	flyer.take_damage(999, Vector2.ZERO)
	await frames(2)

func _test_spawner() -> void:
	print("-- spawner --")
	var count_spawned := func() -> int:
		var n := 0
		for e in main.get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e):
				n += 1
		return n
	# night on the surface: zombies / demon eyes
	GameState.time_of_day = GameState.DAY_LENGTH + 10.0
	for i in 40:
		main._try_spawn_enemy()
	await frames(5)
	ok(count_spawned.call() > 0, "night surface spawns happen")
	for e in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.queue_free()
	await frames(2)
	# corruption: eaters of souls
	var old_pos: Vector2 = player.position
	player.position = Vector2(world.corruption_center * 16.0,
		(world.find_surface_y(world.corruption_center) - 4) * 16.0)
	for i in 40:
		main._try_spawn_enemy()
	await frames(3)
	var eos := 0
	for e in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and "variant" in e and e.variant == "eater_of_souls":
			eos += 1
	ok(eos > 0, "corruption spawns eaters of souls")
	for e in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.queue_free()
	player.position = old_pos
	GameState.time_of_day = 60.0
	await frames(2)

func _test_eoc() -> void:
	print("-- eye of cthulhu --")
	player.hp = player.max_hp
	var b: Node2D = main.EOC.instantiate()
	b.position = player.position + Vector2(0, -300)
	main.entities.add_child(b)
	await frames(5)
	ok(main._boss_active(), "boss registered")
	ok(b.boss_hp() == 2800, "EoC full hp")
	var p0: Vector2 = b.position
	await frames(40)
	ok(b.position.distance_to(p0) > 5.0, "EoC moves")
	b.take_damage(1500, Vector2.ZERO)
	await frames(5)
	ok(b.phase2, "EoC entered phase 2 below half hp")
	b.take_damage(99999, Vector2.ZERO)
	await frames(2)
	ok(GameState.eoc_defeated, "EoC defeated flag set")
	ok(_drops_of("demonite_ore") >= 30, "EoC dropped demonite")

func _test_eow() -> void:
	print("-- eater of worlds --")
	player.hp = player.max_hp
	player.position = main.spawn_pos
	var b: Node2D = main.EOW.instantiate()
	main.entities.add_child(b)
	await frames(10)
	ok(b.segment_count() == b.TOTAL_SEGMENTS, "EoW has all segments")
	ok(b.boss_hp() > 0, "EoW hp positive")
	# kill a middle segment -> worm splits in two
	var mid: WormSegment = b.worms[0][15]
	mid.take_damage(99999, Vector2.ZERO)
	await frames(2)
	ok(b.worms.size() == 2, "EoW split into two worms (got %d)" % b.worms.size())
	var heads := 0
	for worm in b.worms:
		if worm[0].kind == WormSegment.Kind.HEAD:
			heads += 1
	ok(heads == 2, "both parts have heads")
	await frames(20)
	# kill everything
	var guard := 0
	while b.segment_count() > 0 and guard < 300:
		guard += 1
		var seg: WormSegment = b.worms[0][0]
		seg.take_damage(99999, Vector2.ZERO)
	await frames(2)
	ok(GameState.eow_defeated, "Eater of Worlds defeated!")
	ok(_drops_of("shadow_scale") >= 10, "shadow scales dropped")
	# post-boss crafting
	player.give("demonite_bar", 40)
	player.give("shadow_scale", 30)
	var s: Vector2i = player.tile_pos()
	world.set_tile(s.x + 2, s.y, DB.T.ANVIL)
	ok(player.craft(_recipe("nightmare_pickaxe")), "crafted nightmare pickaxe")
	ok(player.craft(_recipe("shadow_helmet")), "crafted shadow helmet")

func _test_save_load() -> void:
	print("-- save/load --")
	var h0: int = hash(world.grid)
	ok(GameState.save_game(world, player), "game saved")
	var data: Dictionary = GameState.load_game()
	ok(not data.is_empty(), "save loaded")
	ok(hash(data["grid"]) == h0, "grid round-trips through RLE")
	ok(data["player"]["max_hp"] == player.max_hp, "player data round-trips")

func _test_determinism() -> void:
	print("-- determinism --")
	var g1: Dictionary = WorldGen.generate(4242)
	var g2: Dictionary = WorldGen.generate(4242)
	ok(hash(g1["grid"]) == hash(g2["grid"]), "same seed -> same world")
	var g3: Dictionary = WorldGen.generate(4243)
	ok(hash(g1["grid"]) != hash(g3["grid"]), "different seed -> different world")
	await frames(1)
