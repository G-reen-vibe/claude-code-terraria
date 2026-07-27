extends Control
## All in-game UI: hearts, hotbar, inventory + crafting panel, armor slots,
## boss health bar, message feed, death/victory overlays. Built in code.

var player: Node2D
var world: Node2D

var hearts_box: HBoxContainer
var hotbar_box: HBoxContainer
var hotbar_slots: Array = []
var item_name_label: Label
var inv_panel: PanelContainer
var inv_slots: Array = []
var armor_slots := {}
var craft_list: VBoxContainer
var cursor_icon: TextureRect
var cursor_label: Label
var cursor_stack = null  # {id, count} or null
var boss_box: VBoxContainer
var boss_label: Label
var boss_bar: ProgressBar
var msg_box: VBoxContainer
var time_label: Label
var death_label: Label
var victory_panel: PanelContainer
var _heart_tex: Texture2D
var _victory_shown := false

const SLOT_SIZE := Vector2(38, 38)

func bind(p: Node2D, w: Node2D) -> void:
	player = p
	world = w
	player.hp_changed.connect(_on_hp_changed)
	player.inventory_changed.connect(_refresh_all)
	GameState.message.connect(_on_message)
	_on_hp_changed(player.hp, player.max_hp)
	_refresh_all()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_tex = _make_heart()
	_build_hearts()
	_build_hotbar()
	_build_inventory()
	_build_boss_bar()
	_build_messages()
	_build_overlays()
	_build_cursor()

func _make_heart() -> Texture2D:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 14:
			var lx := minf(Vector2(x - 4, y - 4.5).length(), Vector2(x - 9, y - 4.5).length())
			var in_top := lx < 3.6
			var in_v := y >= 5 and absf(x - 6.5) < (12.5 - y) * 0.75
			if in_top or in_v:
				img.set_pixel(x, y, Color("d43f5e"))
	return ImageTexture.create_from_image(img)

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.16, 0.85)
	sb.border_color = Color(0.45, 0.42, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(8)
	return sb

## ----- hearts / time -----

func _build_hearts() -> void:
	hearts_box = HBoxContainer.new()
	hearts_box.position = Vector2(12, 10)
	hearts_box.add_theme_constant_override("separation", 2)
	add_child(hearts_box)
	time_label = Label.new()
	time_label.position = Vector2(12, 30)
	time_label.add_theme_font_size_override("font_size", 13)
	add_child(time_label)

func _on_hp_changed(hp: int, max_hp: int) -> void:
	for c in hearts_box.get_children():
		c.queue_free()
	var total := int(ceil(max_hp / 20.0))
	for i in total:
		var tr := TextureRect.new()
		tr.texture = _heart_tex
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.stretch_mode = TextureRect.STRETCH_KEEP
		var filled: float = clampf((hp - i * 20) / 20.0, 0.0, 1.0)
		tr.modulate = Color(1, 1, 1, 0.25 + 0.75 * filled)
		hearts_box.add_child(tr)

## ----- hotbar -----

func _build_hotbar() -> void:
	hotbar_box = HBoxContainer.new()
	hotbar_box.add_theme_constant_override("separation", 3)
	hotbar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hotbar_box.position = Vector2(-((SLOT_SIZE.x + 3) * 10) / 2.0, 8)
	hotbar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hotbar_box)
	for i in 10:
		var s := _make_slot(i)
		hotbar_box.add_child(s)
		hotbar_slots.append(s)
	item_name_label = Label.new()
	item_name_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	item_name_label.position = Vector2(-100, 50)
	item_name_label.custom_minimum_size = Vector2(200, 16)
	item_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_name_label.add_theme_font_size_override("font_size", 13)
	add_child(item_name_label)

func _make_slot(index: int, armor_kind := "") -> Panel:
	var s := Panel.new()
	s.custom_minimum_size = SLOT_SIZE
	s.add_theme_stylebox_override("panel", _panel_style())
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 4
	icon.offset_top = 4
	icon.offset_right = -4
	icon.offset_bottom = -4
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(icon)
	var count := Label.new()
	count.name = "Count"
	count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count.position = Vector2(-18, -18)
	count.add_theme_font_size_override("font_size", 11)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(count)
	s.set_meta("index", index)
	s.set_meta("armor", armor_kind)
	s.gui_input.connect(_on_slot_input.bind(s))
	return s

## ----- inventory & crafting panel -----

func _build_inventory() -> void:
	inv_panel = PanelContainer.new()
	inv_panel.add_theme_stylebox_override("panel", _panel_style())
	inv_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	inv_panel.position = Vector2(-330, 60)
	inv_panel.visible = false
	add_child(inv_panel)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	inv_panel.add_child(hbox)

	var left := VBoxContainer.new()
	hbox.add_child(left)
	var inv_title := Label.new()
	inv_title.text = "Inventory"
	left.add_child(inv_title)
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	left.add_child(grid)
	for i in range(10, player_inv_size()):
		var s := _make_slot(i)
		grid.add_child(s)
		inv_slots.append(s)
	var armor_title := Label.new()
	armor_title.text = "Armor  (right-click armor to equip)"
	left.add_child(armor_title)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 3)
	left.add_child(arow)
	for kind in ["head", "chest", "legs"]:
		var s := _make_slot(-1, kind)
		arow.add_child(s)
		armor_slots[kind] = s
		var lbl := Label.new()
		lbl.text = kind.capitalize()
		lbl.add_theme_font_size_override("font_size", 11)
		arow.add_child(lbl)

	var right := VBoxContainer.new()
	hbox.add_child(right)
	var craft_title := Label.new()
	craft_title.text = "Crafting"
	right.add_child(craft_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(250, 240)
	right.add_child(scroll)
	craft_list = VBoxContainer.new()
	craft_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(craft_list)

func player_inv_size() -> int:
	return 50

func _build_cursor() -> void:
	cursor_icon = TextureRect.new()
	cursor_icon.stretch_mode = TextureRect.STRETCH_KEEP
	cursor_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cursor_icon.scale = Vector2(1.6, 1.6)
	cursor_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_icon.z_index = 100
	add_child(cursor_icon)
	cursor_label = Label.new()
	cursor_label.add_theme_font_size_override("font_size", 11)
	cursor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_label.z_index = 100
	add_child(cursor_label)

## ----- boss bar / messages / overlays -----

func _build_boss_bar() -> void:
	boss_box = VBoxContainer.new()
	boss_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	boss_box.position = Vector2(-200, -70)
	boss_box.visible = false
	add_child(boss_box)
	boss_label = Label.new()
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_box.add_child(boss_label)
	boss_bar = ProgressBar.new()
	boss_bar.custom_minimum_size = Vector2(400, 18)
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("d43f5e")
	boss_bar.add_theme_stylebox_override("fill", fill)
	boss_box.add_child(boss_bar)

func _build_messages() -> void:
	msg_box = VBoxContainer.new()
	msg_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	msg_box.position = Vector2(12, -160)
	msg_box.custom_minimum_size = Vector2(400, 150)
	msg_box.alignment = BoxContainer.ALIGNMENT_END
	add_child(msg_box)

func _on_message(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.modulate = color
	l.add_theme_font_size_override("font_size", 14)
	msg_box.add_child(l)
	if msg_box.get_child_count() > 6:
		msg_box.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)

func _build_overlays() -> void:
	death_label = Label.new()
	death_label.set_anchors_preset(Control.PRESET_CENTER)
	death_label.position = Vector2(-150, -40)
	death_label.custom_minimum_size = Vector2(300, 40)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.add_theme_font_size_override("font_size", 26)
	death_label.modulate = Color("ff6a6a")
	death_label.visible = false
	add_child(death_label)

	victory_panel = PanelContainer.new()
	victory_panel.add_theme_stylebox_override("panel", _panel_style())
	victory_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	victory_panel.position = Vector2(-260, 90)
	victory_panel.visible = false
	add_child(victory_panel)
	var v := VBoxContainer.new()
	victory_panel.add_child(v)
	var t1 := Label.new()
	t1.text = "THE EATER OF WORLDS HAS FALLEN"
	t1.add_theme_font_size_override("font_size", 24)
	t1.modulate = Color("c9a0ff")
	v.add_child(t1)
	var t2 := Label.new()
	t2.text = "You have beaten the demo's final boss. Forge Shadow armor\nand the Nightmare Pickaxe from its remains!"
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)

func show_death(seconds: float) -> void:
	death_label.visible = true
	death_label.text = "You were slain...\nRespawning in %d" % int(ceil(seconds))

func hide_death() -> void:
	death_label.visible = false

## ----- per-frame -----

func _process(_dt: float) -> void:
	if player == null:
		return
	# hotbar highlight + name
	for i in 10:
		var sel: bool = i == player.selected_slot
		hotbar_slots[i].modulate = Color(1.3, 1.3, 0.9) if sel else Color(1, 1, 1)
	var it: Dictionary = player.current_item()
	item_name_label.text = it.get("name", "")
	# clock
	var tod: float = GameState.time_of_day
	var label := "Day" if not GameState.is_night() else "Night"
	time_label.text = "%s %d  |  Depth %d" % [label, GameState.day_count,
		maxi(0, player.tile_pos().y - WorldGen.SURFACE_BASE)]
	# cursor stack follows mouse
	var mp := get_viewport().get_mouse_position()
	cursor_icon.position = mp + Vector2(8, 8)
	cursor_label.position = mp + Vector2(14, 30)
	if cursor_stack != null:
		cursor_icon.texture = TexGen.icon(cursor_stack["id"])
		cursor_label.text = str(cursor_stack["count"]) if cursor_stack["count"] > 1 else ""
	else:
		cursor_icon.texture = null
		cursor_label.text = ""
	# boss bar
	_update_boss_bar()
	if GameState.eow_defeated and not _victory_shown:
		_victory_shown = true
		victory_panel.visible = true
		var tw := victory_panel.create_tween()
		tw.tween_interval(12.0)
		tw.tween_callback(func(): victory_panel.visible = false)

func _update_boss_bar() -> void:
	var bosses := get_tree().get_nodes_in_group("bosses")
	var best: Node = null
	for b in bosses:
		if is_instance_valid(b):
			best = b
			break
	if best == null:
		boss_box.visible = false
		return
	boss_box.visible = true
	boss_label.text = best.boss_name
	boss_bar.max_value = best.boss_max_hp()
	boss_bar.value = best.boss_hp()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle_inventory()

func toggle_inventory() -> void:
	inv_panel.visible = not inv_panel.visible
	if inv_panel.visible:
		_refresh_all()
	elif cursor_stack != null:
		# drop cursor stack back into inventory
		player.give(cursor_stack["id"], cursor_stack["count"])
		cursor_stack = null

## ----- slot logic -----

func _refresh_all() -> void:
	if player == null:
		return
	for i in 10:
		_refresh_slot(hotbar_slots[i])
	for s in inv_slots:
		_refresh_slot(s)
	for kind in armor_slots:
		_refresh_slot(armor_slots[kind])
	_rebuild_crafting()

func _refresh_slot(s: Panel) -> void:
	var icon: TextureRect = s.get_node("Icon")
	var count: Label = s.get_node("Count")
	var stack = _slot_stack(s)
	if stack == null:
		icon.texture = null
		count.text = ""
	else:
		icon.texture = TexGen.icon(stack["id"])
		count.text = str(stack["count"]) if stack["count"] > 1 else ""

func _slot_stack(s: Panel):
	var armor_kind: String = s.get_meta("armor")
	if armor_kind != "":
		var id = player.armor[armor_kind]
		return null if id == null else {"id": id, "count": 1}
	return player.inventory[s.get_meta("index")]

func _on_slot_input(event: InputEvent, s: Panel) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var armor_kind: String = s.get_meta("armor")
	if event.button_index == MOUSE_BUTTON_LEFT:
		if armor_kind != "":
			_click_armor(armor_kind)
		else:
			_click_slot(s.get_meta("index"))
	elif event.button_index == MOUSE_BUTTON_RIGHT and armor_kind == "":
		_equip_from(s.get_meta("index"))
	get_viewport().set_input_as_handled()
	_refresh_all()

func _click_slot(i: int) -> void:
	var stack = player.inventory[i]
	if cursor_stack == null:
		player.inventory[i] = null
		cursor_stack = stack
	elif stack != null and stack["id"] == cursor_stack["id"]:
		var max_stack: int = DB.item(stack["id"])["max_stack"]
		var take: int = mini(cursor_stack["count"], max_stack - stack["count"])
		stack["count"] += take
		cursor_stack["count"] -= take
		if cursor_stack["count"] <= 0:
			cursor_stack = null
	else:
		player.inventory[i] = cursor_stack
		cursor_stack = stack
	player.inventory_changed.emit()

func _click_armor(kind: String) -> void:
	var cur = player.armor[kind]
	if cursor_stack == null:
		player.armor[kind] = null
		cursor_stack = null if cur == null else {"id": cur, "count": 1}
	else:
		var it := DB.item(cursor_stack["id"])
		if it.get("slot", "") == kind and cursor_stack["count"] == 1:
			player.armor[kind] = cursor_stack["id"]
			cursor_stack = null if cur == null else {"id": cur, "count": 1}
	player.inventory_changed.emit()

func _equip_from(i: int) -> void:
	var stack = player.inventory[i]
	if stack == null:
		return
	var it := DB.item(stack["id"])
	var slot: String = it.get("slot", "")
	if slot == "":
		return
	var cur = player.armor[slot]
	player.armor[slot] = stack["id"]
	stack["count"] -= 1
	if stack["count"] <= 0:
		player.inventory[i] = null
	if cur != null:
		player.give(cur, 1)
	player.inventory_changed.emit()

## ----- crafting -----

func _rebuild_crafting() -> void:
	if craft_list == null or not inv_panel.visible:
		return
	for c in craft_list.get_children():
		c.queue_free()
	var counts: Dictionary = player.inv_counts()
	var stations: Dictionary = world.stations_near(player.tile_pos())
	for recipe in DB.recipes:
		var craftable: bool = GameState.recipe_craftable(recipe, counts, stations)
		var has_some := false
		for ing in recipe["needs"]:
			if counts.get(ing, 0) > 0:
				has_some = true
				break
		if not craftable and not has_some:
			continue
		var btn := Button.new()
		btn.icon = TexGen.icon(recipe["result"])
		var needs_txt := ""
		for ing in recipe["needs"]:
			needs_txt += "%s x%d  " % [DB.item(ing)["name"], recipe["needs"][ing]]
		var st: String = recipe["station"]
		var st_txt := "" if st == "" else "  [%s]" % st.replace("_", " ")
		btn.text = "%s x%d  <-  %s%s" % [DB.item(recipe["result"])["name"], recipe["count"], needs_txt, st_txt]
		btn.disabled = not craftable
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(_on_craft.bind(recipe))
		craft_list.add_child(btn)

func _on_craft(recipe: Dictionary) -> void:
	if player.craft(recipe):
		_refresh_all()
