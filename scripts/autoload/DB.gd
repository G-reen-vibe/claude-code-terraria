extends Node
## Static database of tiles, items and crafting recipes.

const TILE_SIZE := 16

enum T {
	AIR, DIRT, GRASS, STONE, WOOD, TREE, LEAVES, SAND,
	COPPER_ORE, IRON_ORE, SILVER_ORE, GOLD_ORE, DEMONITE_ORE,
	EBONSTONE, CORRUPT_GRASS, TORCH, WORKBENCH, FURNACE, ANVIL,
	DEMON_ALTAR, SHADOW_ORB, LIFE_CRYSTAL, BEDROCK,
}

# tile defs: solid, hp (mining durability), tool ("pickaxe"/"axe"/"none"),
# power (min pickaxe power needed), drop (item id, "" = nothing),
# base (base colour), spots (speckle colour), furniture (needs floor below)
var tiles := {
	T.AIR: {"name": "Air", "solid": false, "hp": 0, "tool": "none", "power": 0, "drop": ""},
	T.DIRT: {"name": "Dirt", "solid": true, "hp": 50, "tool": "pickaxe", "power": 0, "drop": "dirt",
		"base": Color("8b5a2b"), "spots": Color("6e451f")},
	T.GRASS: {"name": "Grass", "solid": true, "hp": 50, "tool": "pickaxe", "power": 0, "drop": "dirt",
		"base": Color("8b5a2b"), "spots": Color("3faa38"), "cap": Color("2f8f2a")},
	T.STONE: {"name": "Stone", "solid": true, "hp": 100, "tool": "pickaxe", "power": 0, "drop": "stone",
		"base": Color("808080"), "spots": Color("666666")},
	T.WOOD: {"name": "Wood", "solid": true, "hp": 50, "tool": "pickaxe", "power": 0, "drop": "wood",
		"base": Color("a3763f"), "spots": Color("8a6134")},
	T.TREE: {"name": "Tree", "solid": false, "hp": 80, "tool": "axe", "power": 0, "drop": "wood",
		"base": Color("6b4423"), "spots": Color("55351b")},
	T.LEAVES: {"name": "Leaves", "solid": false, "hp": 5, "tool": "axe", "power": 0, "drop": "",
		"base": Color("2e7d2a"), "spots": Color("246820")},
	T.SAND: {"name": "Sand", "solid": true, "hp": 50, "tool": "pickaxe", "power": 0, "drop": "sand",
		"base": Color("d9c27a"), "spots": Color("c2ab63")},
	T.COPPER_ORE: {"name": "Copper Ore", "solid": true, "hp": 120, "tool": "pickaxe", "power": 0, "drop": "copper_ore",
		"base": Color("808080"), "spots": Color("c87533")},
	T.IRON_ORE: {"name": "Iron Ore", "solid": true, "hp": 130, "tool": "pickaxe", "power": 0, "drop": "iron_ore",
		"base": Color("808080"), "spots": Color("b0a494")},
	T.SILVER_ORE: {"name": "Silver Ore", "solid": true, "hp": 140, "tool": "pickaxe", "power": 0, "drop": "silver_ore",
		"base": Color("808080"), "spots": Color("d8e0e8")},
	T.GOLD_ORE: {"name": "Gold Ore", "solid": true, "hp": 150, "tool": "pickaxe", "power": 0, "drop": "gold_ore",
		"base": Color("808080"), "spots": Color("e8c93f")},
	T.DEMONITE_ORE: {"name": "Demonite Ore", "solid": true, "hp": 160, "tool": "pickaxe", "power": 55, "drop": "demonite_ore",
		"base": Color("4a4a5e"), "spots": Color("6a5acd")},
	T.EBONSTONE: {"name": "Ebonstone", "solid": true, "hp": 300, "tool": "pickaxe", "power": 65, "drop": "ebonstone",
		"base": Color("53496b"), "spots": Color("3d3550")},
	T.CORRUPT_GRASS: {"name": "Corrupt Grass", "solid": true, "hp": 50, "tool": "pickaxe", "power": 0, "drop": "dirt",
		"base": Color("8b5a2b"), "spots": Color("8a68b5"), "cap": Color("7d3fbf")},
	T.TORCH: {"name": "Torch", "solid": false, "hp": 5, "tool": "none", "power": 0, "drop": "torch",
		"base": Color(0, 0, 0, 0), "spots": Color(0, 0, 0, 0)},
	T.WORKBENCH: {"name": "Work Bench", "solid": false, "hp": 30, "tool": "pickaxe", "power": 0, "drop": "workbench",
		"base": Color(0, 0, 0, 0), "furniture": true},
	T.FURNACE: {"name": "Furnace", "solid": false, "hp": 30, "tool": "pickaxe", "power": 0, "drop": "furnace",
		"base": Color(0, 0, 0, 0), "furniture": true},
	T.ANVIL: {"name": "Anvil", "solid": false, "hp": 30, "tool": "pickaxe", "power": 0, "drop": "anvil",
		"base": Color(0, 0, 0, 0), "furniture": true},
	T.DEMON_ALTAR: {"name": "Demon Altar", "solid": false, "hp": 900, "tool": "pickaxe", "power": 200, "drop": "",
		"base": Color(0, 0, 0, 0), "furniture": true},
	T.SHADOW_ORB: {"name": "Shadow Orb", "solid": false, "hp": 60, "tool": "pickaxe", "power": 0, "drop": "",
		"base": Color(0, 0, 0, 0)},
	T.LIFE_CRYSTAL: {"name": "Life Crystal", "solid": false, "hp": 40, "tool": "pickaxe", "power": 0, "drop": "life_crystal",
		"base": Color(0, 0, 0, 0)},
	T.BEDROCK: {"name": "Bedrock", "solid": true, "hp": 0, "tool": "none", "power": 9999, "drop": "",
		"base": Color("3a3a3a"), "spots": Color("2a2a2a")},
}

# item kinds
enum K { BLOCK, TOOL, WEAPON, RANGED, AMMO, MATERIAL, CONSUMABLE, SUMMON, ARMOR }

# item defs
var items := {}

# recipes: {result, count, station ("", "workbench", "furnace", "anvil", "demon_altar"), needs {item: n}}
var recipes: Array = []

func _ready() -> void:
	_build_items()
	_build_recipes()

func _item(id: String, name: String, kind: int, extra := {}) -> void:
	var d := {"id": id, "name": name, "kind": kind, "max_stack": 999,
		"damage": 0, "power": 0, "axe_power": 0, "use_time": 0.3,
		"defense": 0, "slot": "", "heal": 0, "tile": -1, "desc": ""}
	for k in extra:
		d[k] = extra[k]
	items[id] = d

func _build_items() -> void:
	# blocks
	_item("dirt", "Dirt Block", K.BLOCK, {"tile": T.DIRT})
	_item("stone", "Stone Block", K.BLOCK, {"tile": T.STONE})
	_item("wood", "Wood", K.BLOCK, {"tile": T.WOOD})
	_item("sand", "Sand Block", K.BLOCK, {"tile": T.SAND})
	_item("ebonstone", "Ebonstone Block", K.BLOCK, {"tile": T.EBONSTONE})
	_item("torch", "Torch", K.BLOCK, {"tile": T.TORCH})
	_item("workbench", "Work Bench", K.BLOCK, {"tile": T.WORKBENCH, "desc": "Basic crafting station"})
	_item("furnace", "Furnace", K.BLOCK, {"tile": T.FURNACE, "desc": "Smelts ore into bars"})
	_item("anvil", "Iron Anvil", K.BLOCK, {"tile": T.ANVIL, "desc": "Used to craft metal gear"})
	_item("copper_ore", "Copper Ore", K.BLOCK, {"tile": T.COPPER_ORE})
	_item("iron_ore", "Iron Ore", K.BLOCK, {"tile": T.IRON_ORE})
	_item("silver_ore", "Silver Ore", K.BLOCK, {"tile": T.SILVER_ORE})
	_item("gold_ore", "Gold Ore", K.BLOCK, {"tile": T.GOLD_ORE})
	_item("demonite_ore", "Demonite Ore", K.BLOCK, {"tile": T.DEMONITE_ORE})
	# materials
	_item("gel", "Gel", K.MATERIAL)
	_item("lens", "Lens", K.MATERIAL)
	_item("rotten_chunk", "Rotten Chunk", K.MATERIAL)
	_item("shadow_scale", "Shadow Scale", K.MATERIAL)
	_item("copper_bar", "Copper Bar", K.MATERIAL)
	_item("iron_bar", "Iron Bar", K.MATERIAL)
	_item("silver_bar", "Silver Bar", K.MATERIAL)
	_item("gold_bar", "Gold Bar", K.MATERIAL)
	_item("demonite_bar", "Demonite Bar", K.MATERIAL)
	# consumables / summons
	_item("life_crystal", "Life Crystal", K.CONSUMABLE, {"desc": "Permanently +20 max life", "max_stack": 99})
	_item("lesser_healing_potion", "Lesser Healing Potion", K.CONSUMABLE, {"heal": 50, "max_stack": 99})
	_item("suspicious_eye", "Suspicious Looking Eye", K.SUMMON,
		{"desc": "Summons the Eye of Cthulhu at night", "max_stack": 20})
	_item("worm_food", "Worm Food", K.SUMMON,
		{"desc": "Summons the Eater of Worlds in the Corruption", "max_stack": 20})
	# tools: [power/axe, use_time]
	_item("copper_pickaxe", "Copper Pickaxe", K.TOOL, {"power": 35, "damage": 4, "use_time": 0.23})
	_item("iron_pickaxe", "Iron Pickaxe", K.TOOL, {"power": 40, "damage": 5, "use_time": 0.21})
	_item("silver_pickaxe", "Silver Pickaxe", K.TOOL, {"power": 45, "damage": 6, "use_time": 0.19})
	_item("gold_pickaxe", "Gold Pickaxe", K.TOOL, {"power": 55, "damage": 6, "use_time": 0.17})
	_item("nightmare_pickaxe", "Nightmare Pickaxe", K.TOOL, {"power": 65, "damage": 9, "use_time": 0.14})
	_item("copper_axe", "Copper Axe", K.TOOL, {"axe_power": 35, "damage": 3, "use_time": 0.25})
	_item("iron_axe", "Iron Axe", K.TOOL, {"axe_power": 45, "damage": 4, "use_time": 0.23})
	_item("gold_axe", "Gold Axe", K.TOOL, {"axe_power": 55, "damage": 6, "use_time": 0.2})
	# weapons
	_item("wooden_sword", "Wooden Sword", K.WEAPON, {"damage": 7, "use_time": 0.32})
	_item("copper_sword", "Copper Shortsword", K.WEAPON, {"damage": 8, "use_time": 0.28})
	_item("iron_sword", "Iron Broadsword", K.WEAPON, {"damage": 12, "use_time": 0.28})
	_item("silver_sword", "Silver Broadsword", K.WEAPON, {"damage": 15, "use_time": 0.26})
	_item("gold_sword", "Gold Broadsword", K.WEAPON, {"damage": 18, "use_time": 0.25})
	_item("lights_bane", "Light's Bane", K.WEAPON, {"damage": 24, "use_time": 0.22})
	_item("wooden_bow", "Wooden Bow", K.RANGED, {"damage": 6, "use_time": 0.4, "ammo": "arrow"})
	_item("musket", "Musket", K.RANGED, {"damage": 25, "use_time": 0.55, "ammo": "musket_ball"})
	_item("arrow", "Wooden Arrow", K.AMMO, {"damage": 4})
	_item("musket_ball", "Musket Ball", K.AMMO, {"damage": 6})
	# armor (head/chest/legs), defense
	for tier in [["wood", "Wooden", 1, 1, 1], ["copper", "Copper", 1, 2, 1],
			["iron", "Iron", 2, 3, 2], ["silver", "Silver", 3, 4, 3],
			["gold", "Gold", 4, 5, 4], ["shadow", "Shadow", 6, 7, 6]]:
		_item(tier[0] + "_helmet", tier[1] + " Helmet", K.ARMOR, {"defense": tier[2], "slot": "head", "max_stack": 1})
		_item(tier[0] + "_chestplate", tier[1] + " Chainmail", K.ARMOR, {"defense": tier[3], "slot": "chest", "max_stack": 1})
		_item(tier[0] + "_greaves", tier[1] + " Greaves", K.ARMOR, {"defense": tier[4], "slot": "legs", "max_stack": 1})

func _recipe(result: String, count: int, station: String, needs: Dictionary) -> void:
	recipes.append({"result": result, "count": count, "station": station, "needs": needs})

func _build_recipes() -> void:
	_recipe("workbench", 1, "", {"wood": 10})
	_recipe("torch", 3, "", {"wood": 1, "gel": 1})
	_recipe("wooden_sword", 1, "workbench", {"wood": 7})
	_recipe("wooden_bow", 1, "workbench", {"wood": 10})
	_recipe("arrow", 5, "workbench", {"wood": 1, "stone": 1})
	_recipe("furnace", 1, "workbench", {"stone": 20, "wood": 4, "torch": 3})
	_recipe("lesser_healing_potion", 1, "workbench", {"gel": 5})
	_recipe("wood_helmet", 1, "workbench", {"wood": 20})
	_recipe("wood_chestplate", 1, "workbench", {"wood": 30})
	_recipe("wood_greaves", 1, "workbench", {"wood": 25})
	for m in ["copper", "iron", "silver", "gold", "demonite"]:
		_recipe(m + "_bar", 1, "furnace", {m + "_ore": 3})
	_recipe("anvil", 1, "workbench", {"iron_bar": 5})
	for m in ["copper", "iron", "silver", "gold"]:
		_recipe(m + "_pickaxe", 1, "anvil", {m + "_bar": 10, "wood": 4})
		_recipe(m + "_sword", 1, "anvil", {m + "_bar": 8})
		_recipe(m + "_helmet", 1, "anvil", {m + "_bar": 8})
		_recipe(m + "_chestplate", 1, "anvil", {m + "_bar": 12})
		_recipe(m + "_greaves", 1, "anvil", {m + "_bar": 10})
	_recipe("copper_axe", 1, "anvil", {"copper_bar": 8, "wood": 3})
	_recipe("iron_axe", 1, "anvil", {"iron_bar": 8, "wood": 3})
	_recipe("gold_axe", 1, "anvil", {"gold_bar": 8, "wood": 3})
	_recipe("musket_ball", 50, "anvil", {"iron_bar": 1})
	_recipe("lights_bane", 1, "anvil", {"demonite_bar": 10})
	_recipe("nightmare_pickaxe", 1, "anvil", {"demonite_bar": 12, "shadow_scale": 6})
	_recipe("shadow_helmet", 1, "anvil", {"demonite_bar": 10, "shadow_scale": 5})
	_recipe("shadow_chestplate", 1, "anvil", {"demonite_bar": 15, "shadow_scale": 7})
	_recipe("shadow_greaves", 1, "anvil", {"demonite_bar": 12, "shadow_scale": 6})
	_recipe("suspicious_eye", 1, "demon_altar", {"lens": 6})
	_recipe("worm_food", 1, "demon_altar", {"rotten_chunk": 15})

func tile(id: int) -> Dictionary:
	return tiles.get(id, tiles[T.AIR])

func item(id: String) -> Dictionary:
	return items.get(id, {})

func is_solid(id: int) -> bool:
	return tile(id)["solid"]
