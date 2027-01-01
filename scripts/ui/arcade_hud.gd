class_name ArcadeHUD
extends CanvasLayer

## Arcade Punch-Out!! HUD showing Opponent 4-axis physiology gauges, Player status,
## live hovered anatomical target badge, and floating physiological callouts.

var opp_hp_bar: ProgressBar
var opp_breath_bar: ProgressBar
var opp_balance_bar: ProgressBar
var opp_stun_bar: ProgressBar
var opp_guard_bar: ProgressBar

var player_hp_bar: ProgressBar
var player_stamina_bar: ProgressBar

var target_badge: Label
var status_banner: Label
var combo_label: Label
var debug_hint: Label
var overlay_panel: PanelContainer
var overlay_label: Label
var opp_body_diagram: BodyDamageDiagram
var player_body_diagram: BodyDamageDiagram

var _callouts: Array[Dictionary] = []
var _callout_layer: Control

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-Left: Opponent Physiological Dashboard
	var opp_box := VBoxContainer.new()
	opp_box.position = Vector2(24, 18)
	opp_box.size = Vector2(360, 170)
	opp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(opp_box)

	var opp_title := Label.new()
	opp_title.text = "SAKURA 櫻 — 紅蓮雙馬尾 (Lv.1)"
	opp_title.add_theme_font_size_override("font_size", 20)
	opp_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.90))
	opp_box.add_child(opp_title)

	opp_hp_bar = _make_gauge(opp_box, "HP 意識", Color(0.95, 0.22, 0.36), 100.0)
	opp_breath_bar = _make_gauge(opp_box, "呼吸 (上腹弱點)", Color(1.0, 0.65, 0.15), 100.0)
	opp_balance_bar = _make_gauge(opp_box, "下盤平衡 (下腹弱點)", Color(0.98, 0.86, 0.22), 100.0)
	opp_stun_bar = _make_gauge(opp_box, "腦震盪暈眩 (下巴)", Color(0.92, 0.32, 0.95), 0.0)
	opp_guard_bar = _make_gauge(opp_box, "護架耐久 (雙臂)", Color(0.32, 0.68, 1.0), 100.0)

	# Top-Right: Player Status
	var pl_box := VBoxContainer.new()
	pl_box.position = Vector2(930, 18)
	pl_box.size = Vector2(326, 90)
	pl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pl_box)

	var pl_title := Label.new()
	pl_title.text = "CHALLENGER 挑戰者"
	pl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pl_title.add_theme_font_size_override("font_size", 20)
	pl_title.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0))
	pl_box.add_child(pl_title)

	player_hp_bar = _make_gauge(pl_box, "HP", Color(0.24, 0.82, 0.48), 100.0)
	player_stamina_bar = _make_gauge(pl_box, "STAMINA 體力", Color(0.28, 0.72, 1.0), 100.0)

	# Bottom-Left (Sakura) & Bottom-Right (Challenger) Female Human Body Subsystem Damage Diagrams
	opp_body_diagram = BodyDamageDiagram.new()
	opp_body_diagram.position = Vector2(18, 452)
	opp_body_diagram.title_text = "SAKURA 櫻 · 部位損傷"
	opp_body_diagram.accent_color = Color(1.0, 0.48, 0.66)
	opp_body_diagram.hair_style = "twintails"
	root.add_child(opp_body_diagram)

	player_body_diagram = BodyDamageDiagram.new()
	player_body_diagram.position = Vector2(1038, 452)
	player_body_diagram.title_text = "CHALLENGER · 部位損傷"
	player_body_diagram.accent_color = Color(0.42, 0.78, 1.0)
	player_body_diagram.hair_style = "ponytail"
	root.add_child(player_body_diagram)

	# Top-Center: Live Hovered Anatomical Target Badge + Combo Counter
	target_badge = Label.new()
	target_badge.position = Vector2(440, 20)
	target_badge.size = Vector2(400, 34)
	target_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_badge.add_theme_font_size_override("font_size", 22)
	target_badge.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	root.add_child(target_badge)

	combo_label = Label.new()
	combo_label.position = Vector2(440, 56)
	combo_label.size = Vector2(400, 30)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_label.add_theme_font_size_override("font_size", 18)
	combo_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.25))
	root.add_child(combo_label)

	status_banner = Label.new()
	status_banner.position = Vector2(340, 92)
	status_banner.size = Vector2(600, 32)
	status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_banner.add_theme_font_size_override("font_size", 17)
	status_banner.add_theme_color_override("font_color", Color(1.0, 0.55, 0.65))
	root.add_child(status_banner)

	# Bottom Controls Bar
	debug_hint = Label.new()
	debug_hint.position = Vector2(20, 686)
	debug_hint.size = Vector2(1240, 28)
	debug_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	debug_hint.add_theme_font_size_override("font_size", 15)
	debug_hint.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0, 0.85))
	debug_hint.text = "[左鍵] 輕拳點打   [長按左鍵 / 右鍵] 蓄力重拳   [A/D/S] 閃避   [Space] 格擋   [H] 解剖Hitbox透視   [R] 重開"
	root.add_child(debug_hint)

	# Floating Callouts Layer
	_callout_layer = Control.new()
	_callout_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_callout_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_callout_layer)

	# KO / Victory Overlay
	overlay_panel = PanelContainer.new()
	overlay_panel.position = Vector2(360, 270)
	overlay_panel.size = Vector2(560, 150)
	overlay_panel.visible = false
	root.add_child(overlay_panel)

	overlay_label = Label.new()
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 28)
	overlay_panel.add_child(overlay_label)

func _make_gauge(parent: VBoxContainer, label_text: String, fill_col: Color, initial: float) -> ProgressBar:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(148, 20)
	lbl.add_theme_font_size_override("font_size", 13)
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = initial
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(140, 16)
	var style := StyleBoxFlat.new()
	style.bg_color = fill_col
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("fill", style)
	row.add_child(bar)
	return bar

func update_gauges(phys: PhysiologyState, player: PlayerForeground, combo: int) -> void:
	opp_hp_bar.value = phys.hp
	opp_breath_bar.value = phys.breath
	opp_balance_bar.value = phys.balance
	opp_stun_bar.value = phys.stun
	opp_guard_bar.value = phys.guard_integrity

	player_hp_bar.value = player.hp
	player_stamina_bar.value = player.stamina

	if opp_body_diagram != null:
		opp_body_diagram.set_data(phys.subsystem_damage, phys.subsystem_flash)
	if player_body_diagram != null:
		player_body_diagram.set_data(player.subsystem_damage, player.subsystem_flash)

	combo_label.text = ("%d HIT COMBO!" % combo) if combo >= 2 else ""

	var tags: PackedStringArray = PackedStringArray()
	if phys.liver_pain_pending:
		tags.append("肝臟延遲痛倒數中...")
	if phys.winded_timer > 0.0:
		tags.append("岔氣虛弱")
	if phys.stagger_timer > 0.0:
		tags.append("下盤失衡")
	if phys.dizzy_timer > 0.0:
		tags.append("腦震盪暈眩")
	if phys.guard_broken_timer > 0.0:
		tags.append("破防")
	if phys.right_power_debuff_timer > 0.0:
		tags.append("右拳無力")
	if phys.vision_blur_timer > 0.0:
		tags.append("淚目視線模糊")
	status_banner.text = " | ".join(tags)

func set_hovered_target(zone_name: String, is_guard: bool) -> void:
	if zone_name.is_empty():
		target_badge.text = ""
	else:
		target_badge.text = ("🛡 %s (防禦中)" % zone_name) if is_guard else ("🎯 %s" % zone_name)

func show_overlay(title: String) -> void:
	overlay_label.text = "%s\n\n按 [R] 重新對戰" % title
	overlay_panel.visible = true

func hide_overlay() -> void:
	overlay_panel.visible = false

func spawn_callout(text: String, _pos: Vector2, color: Color, big: bool = false) -> void:
	for c in _callouts:
		var prev_lbl: Label = c["node"]
		prev_lbl.position.y -= 32.0
	var lbl := Label.new()
	lbl.text = text
	lbl.position = Vector2(886.0, 265.0)
	lbl.size = Vector2(370.0, 34.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 22 if big else 17)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.10))
	lbl.add_theme_constant_override("outline_size", 5)
	_callout_layer.add_child(lbl)
	_callouts.append({
		"node": lbl,
		"life": 1.45 if big else 1.00,
		"max_life": 1.45 if big else 1.00,
		"vel_y": -18.0,
	})

func _process(delta: float) -> void:
	for i in range(_callouts.size() - 1, -1, -1):
		var c := _callouts[i]
		c["life"] -= delta
		var lbl: Label = c["node"]
		lbl.position.y += float(c["vel_y"]) * delta
		lbl.modulate.a = clampf(float(c["life"]) / float(c["max_life"]), 0.0, 1.0)
		if float(c["life"]) <= 0.0:
			lbl.queue_free()
			_callouts.remove_at(i)
