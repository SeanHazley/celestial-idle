extends Control
# Builds the whole UI in code and refreshes it every frame from Game state.
# Layout: slim tabbed control panel on the left, big space view on the right
# (toggleable between the star system and the constellation skill tree).

const PANEL_WIDTH := 420.0

# "Midnight Brass" Atlas palette (identity concept C·1):
# midnight ink ground, bone text, engraver's brass accent, slate hairlines.
const INK := Color(0.063, 0.078, 0.094)      # #101418
const PANEL_BG := Color(0.082, 0.102, 0.122) # #151A1F
const BONE := Color(0.914, 0.886, 0.816)     # #E9E2D0
const BRASS := Color(0.788, 0.635, 0.153)    # #C9A227
const DIM := Color(0.486, 0.51, 0.541)       # #7C828A
const HAIR := Color(0.224, 0.255, 0.29)      # #39414A

var mass_label: Label
var rate_label: Label
var light_label: Label
var stardust_label: Label
var novae_label: Label
var singularity_label: Label
var offline_label: Label
var gen_buttons := {}
var amount_buttons := {}
var wonders_section: Label
var wonder_buttons := {}
var event_label: Label
var event_msg := ""
var event_msg_time := 0.0
var goal_label: Label
var num_font: FontVariation
var ignite_btns: Array = []
var star_label: Label
var star_section: Label
var feed_btn: Button
var wind_btn: Button
var nova_btn: Button
var era_label: Label
var collapse_btn: Button
var constant_buttons := {}
var wipe_btn: Button
var wipe_armed := 0.0
var prestige_section: Label
var constants_section: Label
var cosmos_locked_label: Label
var shop_buttons: Array = []
var shop_tab: Control
var shop_tab_lock_applied := false
var shop_tab_was_unlocked := false
var save_msg: Label
var save_msg_time := 0.0
var feats_label: Label
var chronicle_label: Label
var _chronicle_size := -1
var feat_cards := {}
var feat_locked_style: StyleBoxFlat
var feat_unlocked_style: StyleBoxFlat
var feat_popup_queue: Array = []
var feat_popup: Control
var feat_popup_t := 0.0
var intro_overlay: Control
var volume_label: Label
var music_label: Label
var fs_check: Button
var orbit_speed_label: Label
var music_slider: HSlider
var sfx_slider: HSlider
var speed_slider: HSlider
var tabs: TabContainer
var orbit_view: Node2D
var constellation_view: Node2D
var comet_hint: Label
var system_btn: Button
var const_btn: Button
var symbol_font: Font
var ui_font: Font


func _ready() -> void:
	theme = _build_theme()

	# The background and view containers must not swallow mouse clicks —
	# the comet and constellation nodes rely on _unhandled_input.
	var bg := ColorRect.new()
	bg.color = INK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- left control panel ---
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	margin.add_child(col)

	# Packed header so the Forge/tabs keep most of the column on tall panes.
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	header.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(header)

	# Always-visible header. No title — the mass counter is the centerpiece.
	var mass_eyebrow := Label.new()
	mass_eyebrow.text = "M A S S"
	mass_eyebrow.add_theme_font_size_override("font_size", 11)
	mass_eyebrow.add_theme_color_override("font_color", DIM)
	mass_eyebrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(mass_eyebrow)

	var mass_row := HBoxContainer.new()
	mass_row.add_theme_constant_override("separation", 10)
	mass_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mass_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(mass_row)

	# Clip + reserved boxes so proportional digits cannot shove neighbors
	# left and right as the counters tick.
	mass_label = Label.new()
	mass_label.add_theme_font_size_override("font_size", 36)
	mass_label.add_theme_color_override("font_color", BONE)
	mass_label.add_theme_font_override("font", num_font)
	_lock_stat(mass_label, Vector2(168, 40), false)
	mass_row.add_child(mass_label)

	rate_label = Label.new()
	rate_label.add_theme_color_override("font_color", DIM)
	rate_label.add_theme_font_override("font", num_font)
	rate_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_lock_stat(rate_label, Vector2(92, 40), false)
	mass_row.add_child(rate_label)

	light_label = Label.new()
	light_label.add_theme_color_override("font_color", BRASS)
	light_label.add_theme_font_override("font", num_font)
	light_label.visible = false
	_lock_stat(light_label, Vector2(0, 0), true)
	header.add_child(light_label)

	# Equal fixed columns: stardust growing used to slide Novae sideways.
	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 8)
	stats_grid.add_theme_constant_override("v_separation", 0)
	stats_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(stats_grid)

	stardust_label = Label.new()
	stardust_label.add_theme_color_override("font_color", DIM)
	stardust_label.add_theme_font_override("font", num_font)
	stardust_label.add_theme_font_size_override("font_size", 18)
	_lock_stat(stardust_label, Vector2(0, 0), true)
	stats_grid.add_child(stardust_label)

	novae_label = Label.new()
	novae_label.add_theme_color_override("font_color", DIM)
	novae_label.add_theme_font_override("font", num_font)
	novae_label.add_theme_font_size_override("font_size", 18)
	_lock_stat(novae_label, Vector2(0, 0), true)
	stats_grid.add_child(novae_label)

	singularity_label = Label.new()
	singularity_label.add_theme_color_override("font_color", DIM)
	singularity_label.add_theme_font_override("font", num_font)
	singularity_label.add_theme_font_size_override("font_size", 18)
	_lock_stat(singularity_label, Vector2(0, 0), true)
	stats_grid.add_child(singularity_label)

	goal_label = Label.new()
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_label.add_theme_font_size_override("font_size", 16)
	goal_label.add_theme_color_override("font_color", DIM)
	_glyphs(goal_label)
	goal_label.custom_minimum_size = Vector2(0, 40)
	goal_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	goal_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	goal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_label.clip_text = true
	header.add_child(goal_label)

	# Hover explanations for every header stat.
	_tip(mass_label, "MASS\nMatter your gravity draws in on its own,\nand everything your structures produce.\nSpend it on structures, igniting stars,\nand feeding your star toward a supernova.")
	_tip(light_label, "LIGHT\nRadiated by your star — it scales with star mass\nand with the kind of star you chose.\nSpend it on Solar Wind.")
	_tip(stardust_label, "STARDUST\nPrestige currency from supernovae.\nEach point permanently grants +50% production.\nSpend it on constellations (button top-right).\nConsumed if you collapse into a black hole.")
	_tip(novae_label, "SUPERNOVAE\nHow many stars you have detonated, ever.\nEach one earned the Stardust you carry forward.")
	_tip(singularity_label, "SINGULARITY\nEarned by collapsing into a black hole\n(Cosmos tab, once you have enough era stardust).\nSpend it on Fundamental Constants —\npermanent changes to the laws of physics.\nYour first collapse also unlocks the Quasar.")

	offline_label = Label.new()
	offline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	offline_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	offline_label.text = ""
	offline_label.visible = false
	offline_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(offline_label)

	event_label = Label.new()
	event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_label.add_theme_color_override("font_color", BONE)
	event_label.add_theme_font_size_override("font_size", 15)
	_glyphs(event_label)
	event_label.visible = false
	event_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	event_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	event_label.clip_text = true
	header.add_child(event_label)

	# Tabbed sections.
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(tabs)

	_build_forge_tab()
	_build_star_tab()
	_build_cosmos_tab()
	_build_feats_tab()
	_build_shop_tab()
	_build_options_tab()
	# Every button clips its text (uniform panel width) and gets a tactile
	# tick on press-down; action-specific sounds layer on top of it.
	_prep_buttons(tabs)
	tabs.tab_changed.connect(func(_idx: int): Sfx.play("tick", -10.0))

	# Apply persisted options. The window mode is asserted explicitly (not
	# assumed) so a stale state can never leave the player stuck in a
	# borderless, unresizable window.
	Game.apply_audio_volume()
	get_window().unresizable = false
	_set_fullscreen(Game.fullscreen)

	# --- right space view ---
	var view_holder := Control.new()
	view_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_holder.clip_contents = true
	view_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(view_holder)

	orbit_view = preload("res://scripts/orbit_view.gd").new()
	view_holder.add_child(orbit_view)

	constellation_view = preload("res://scripts/constellation_view.gd").new()
	constellation_view.visible = false
	view_holder.add_child(constellation_view)

	view_holder.resized.connect(func():
		orbit_view.position = (view_holder.size * 0.5).round()
		constellation_view.position = orbit_view.position)

	# Crisp GUI label over the comet — canvas draw_string was 13px and
	# pulsed, which made it hard to read while the comet moved.
	comet_hint = Label.new()
	comet_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	comet_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	comet_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	comet_hint.custom_minimum_size = Vector2(420, 0)
	comet_hint.add_theme_font_size_override("font_size", 22)
	comet_hint.add_theme_color_override("font_color", Color(0.88, 0.97, 1.0))
	comet_hint.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	comet_hint.add_theme_constant_override("outline_size", 8)
	var hint_pad := StyleBoxEmpty.new()
	hint_pad.content_margin_left = 12
	hint_pad.content_margin_right = 12
	hint_pad.content_margin_top = 6
	hint_pad.content_margin_bottom = 6
	comet_hint.add_theme_stylebox_override("normal", hint_pad)
	comet_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comet_hint.visible = false
	_glyphs(comet_hint)
	view_holder.add_child(comet_hint)

	# View switcher overlaid on the space view.
	var switcher := HBoxContainer.new()
	switcher.add_theme_constant_override("separation", 6)
	switcher.set_anchors_preset(Control.PRESET_CENTER_TOP)
	switcher.position.y = 10
	view_holder.add_child(switcher)

	system_btn = Button.new()
	system_btn.text = "Star System"
	system_btn.pressed.connect(_show_view.bind(true))
	switcher.add_child(system_btn)

	const_btn = Button.new()
	const_btn.text = "Constellations"
	const_btn.pressed.connect(_show_view.bind(false))
	switcher.add_child(const_btn)

	orbit_view.comet_captured.connect(func():
		Game.comet_capture()
		event_msg = "Comet captured! Click it for instant mass — or let it spiral into the star."
		event_msg_time = 6.0
		Sfx.play("comet"))

	orbit_view.comet_harvested.connect(func(gold: bool):
		event_msg = Game.comet_harvest(gold)
		event_msg_time = 5.0
		Sfx.play("comet", -2.0 if gold else -6.0))

	orbit_view.comet_crashed.connect(func(gold: bool):
		event_msg = Game.comet_crash(gold)
		event_msg_time = 6.0
		Sfx.play("comet" if gold else "feed", -2.0))

	Game.achievement_unlocked.connect(func(achievement_name: String, icon: String):
		feat_popup_queue.append([achievement_name, icon, "✦   FEAT UNLOCKED   ✦"])
		Sfx.play("comet", -4.0))

	Game.wonder_revealed.connect(func(wonder_name: String):
		feat_popup_queue.append([wonder_name, "❦", "✦   WONDER REVEALED   ✦"])
		Sfx.play("upgrade", -2.0))

	# The boot splash is its own scene before this one; by the time the
	# game appears, the intro or offline report (if any) greets first.
	if not Game.tutorial_seen:
		_show_intro()
	elif Game.offline_seconds >= 30.0:
		_show_offline_dialog()
	get_viewport().gui_release_focus()


func _show_offline_dialog() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.03, 0.05, 0.58)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(470, 0)
	center.add_child(box)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 26)
	box.add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)

	v.add_child(_section("WHILE YOU WERE AWAY"))

	var dur := Label.new()
	dur.text = "The heavens turned for %s." % Game.fmt_duration(Game.offline_seconds)
	dur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dur.add_theme_font_size_override("font_size", 17)
	v.add_child(dur)

	var mass_row := Label.new()
	mass_row.text = "+%s mass" % Game.fmt(Game.offline_mass)
	mass_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mass_row.add_theme_font_size_override("font_size", 26)
	v.add_child(mass_row)

	if Game.offline_light > 0.0:
		var light_row := Label.new()
		light_row.text = "+%s light" % Game.fmt(Game.offline_light)
		light_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		light_row.add_theme_color_override("font_color", BRASS)
		v.add_child(light_row)

	var note := Label.new()
	note.text = "Recorded at %d%% efficiency, to a maximum of eight hours." % int(Game.offline_efficiency() * 100.0)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", DIM)
	v.add_child(note)

	var btn := Button.new()
	btn.text = "Return to the Forge"
	btn.custom_minimum_size = Vector2(0, 46)
	btn.pressed.connect(func():
		Sfx.play("click", -10.0)
		overlay.queue_free())
	v.add_child(btn)


func _show_intro() -> void:
	if intro_overlay != null and is_instance_valid(intro_overlay):
		intro_overlay.queue_free()
		intro_overlay = null

	var pages: Array = [
		{
			"title": "YOU ARE GRAVITY",
			"body": "The universe is young, cold, and scattered — and you are the pull between particles.\n\nMass gathers on its own. You accrete it automatically, even when you do nothing.\n\nSpend that mass in the Forge on larger objects — dust clouds, asteroids, planets. Each one you buy pulls in more than the last.\n\nThat is how a universe begins.",
		},
		{
			"title": "IGNITE A STAR",
			"body": "When you have gathered enough mass, open the Star tab and ignite. Feed the star from what you accrete — it grows as you do.\n\nA well-fed star eventually dies in a supernova, scattering Stardust that makes every future generation stronger. Choose its nature in the Star tab — each kind shines and pays on different terms.",
		},
		{
			"title": "DRAW THE SKY",
			"body": "Stardust is spent on constellations. Open the chart with the Constellations button at the top of the sky.\n\nBuy stars in order, drawing each figure line by line. Every star you place is a lasting bonus; finish the figure and it grants a set bonus as well.\n\nThis is how a universe remembers what it has learned.",
		},
	]
	var page := [0]

	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.03, 0.05, 0.58)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_overlay = overlay
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	center.add_child(box)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	box.add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var h := Label.new()
	h.add_theme_font_size_override("font_size", 30)
	h.add_theme_color_override("font_color", BRASS)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyphs(h)
	v.add_child(h)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", Color(0.82, 0.84, 0.92))
	_glyphs(body)
	body.custom_minimum_size = Vector2(0, 0)
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(body)

	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 16)
	v.add_child(nav)

	var prev_btn := Button.new()
	prev_btn.text = "←"
	_symbols(prev_btn)
	prev_btn.add_theme_font_size_override("font_size", 20)
	prev_btn.custom_minimum_size = Vector2(48, 40)
	prev_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	nav.add_child(prev_btn)

	var page_label := Label.new()
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	page_label.custom_minimum_size = Vector2(64, 0)
	page_label.add_theme_color_override("font_color", DIM)
	_glyphs(page_label)
	nav.add_child(page_label)

	var next_btn := Button.new()
	next_btn.text = "→"
	_symbols(next_btn)
	next_btn.add_theme_font_size_override("font_size", 20)
	next_btn.custom_minimum_size = Vector2(48, 40)
	next_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	nav.add_child(next_btn)

	var begin := Button.new()
	begin.text = "Begin"
	begin.custom_minimum_size = Vector2(0, 48)
	begin.pressed.connect(func():
		Game.tutorial_seen = true
		Game.save_game()
		Sfx.play("ignite")
		overlay.queue_free()
		intro_overlay = null)
	v.add_child(begin)

	var apply := func():
		var p: Dictionary = pages[page[0]]
		h.text = p["title"]
		body.text = p["body"]
		page_label.text = "%d / %d" % [page[0] + 1, pages.size()]
		prev_btn.disabled = page[0] == 0
		next_btn.disabled = page[0] >= pages.size() - 1
		begin.visible = page[0] >= pages.size() - 1

	prev_btn.pressed.connect(func():
		if page[0] > 0:
			page[0] -= 1
			Sfx.play("tick", -10.0)
			apply.call())
	next_btn.pressed.connect(func():
		if page[0] < pages.size() - 1:
			page[0] += 1
			Sfx.play("tick", -10.0)
			apply.call())
	apply.call()


func _show_view(system: bool) -> void:
	orbit_view.visible = system
	constellation_view.visible = not system
	Sfx.play("click", -14.0)


func _set_fullscreen(on: bool) -> void:
	Game.fullscreen = on
	if on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		# Restore a real, draggable window frame.
		get_window().unresizable = false
		get_window().borderless = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	# Escape always returns to the star system — a guaranteed way out.
	if event.keycode == KEY_ESCAPE and not orbit_view.visible:
		_show_view(true)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F11:
		_set_fullscreen(not Game.fullscreen)
		get_viewport().set_input_as_handled()


# --- tab builders ---

func _tab_column(tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	return v


func _build_forge_tab() -> void:
	var v := _tab_column("Forge")

	v.add_child(_section("STRUCTURES"))

	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 5)
	v.add_child(amount_row)
	for opt in [[1, "x1"], [5, "x5"], [10, "x10"], [-1, "MAX"]]:
		var amt: int = opt[0]
		var btn := Button.new()
		btn.text = opt[1]
		# Compact, so the row reads as a small segmented control rather
		# than four full-width buttons.
		btn.custom_minimum_size = Vector2(58, 28)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		btn.pressed.connect(func():
			Game.buy_amount = amt
			Sfx.play("click", -14.0))
		amount_row.add_child(btn)
		amount_buttons[amt] = btn

	for g in Game.GENERATORS:
		var gen: Dictionary = g
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 44)
		btn.pressed.connect(func():
			if Game.buy_generator(gen["id"]):
				Sfx.play("buy")
				orbit_view.buy_burst(gen["color"]))
		v.add_child(btn)
		gen_buttons[g["id"]] = btn

	wonders_section = _section("WONDERS")
	v.add_child(wonders_section)
	for w in Game.WONDERS:
		var wd: Dictionary = w
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 52)
		btn.add_theme_color_override("font_color", wd["color"])
		btn.pressed.connect(func():
			if Game.buy_wonder(wd["id"]):
				Sfx.play("upgrade")
				orbit_view.buy_burst(wd["color"]))
		v.add_child(btn)
		wonder_buttons[w["id"]] = btn


func _build_star_tab() -> void:
	var v := _tab_column("Star")

	star_section = _section("IGNITE A STAR")
	v.add_child(star_section)

	for t in Game.STAR_TYPES:
		var st: Dictionary = t
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 58)
		btn.pressed.connect(func():
			if Game.ignite_star(st["id"]):
				Sfx.play("ignite")
				orbit_view.ignite_burst())
		v.add_child(btn)
		ignite_btns.append([st["id"], btn])

	star_label = Label.new()
	star_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_glyphs(star_label)
	v.add_child(star_label)

	feed_btn = Button.new()
	feed_btn.custom_minimum_size = Vector2(0, 44)
	feed_btn.pressed.connect(func():
		if Game.feed_star():
			Sfx.play("feed"))
	v.add_child(feed_btn)

	wind_btn = Button.new()
	wind_btn.custom_minimum_size = Vector2(0, 44)
	wind_btn.pressed.connect(func():
		if Game.buy_solar_wind():
			Sfx.play("upgrade"))
	v.add_child(wind_btn)

	nova_btn = Button.new()
	nova_btn.custom_minimum_size = Vector2(0, 56)
	nova_btn.pressed.connect(_on_supernova)
	v.add_child(nova_btn)



func _build_cosmos_tab() -> void:
	var v := _tab_column("Cosmos")

	cosmos_locked_label = Label.new()
	cosmos_locked_label.text = "✦   A great collapse awaits beyond your first supernova.   ✦"
	cosmos_locked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cosmos_locked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cosmos_locked_label.add_theme_color_override("font_color", DIM)
	_glyphs(cosmos_locked_label)
	v.add_child(cosmos_locked_label)

	prestige_section = _section("BLACK HOLE")
	v.add_child(prestige_section)

	era_label = Label.new()
	era_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	era_label.add_theme_color_override("font_color", Color(0.75, 0.65, 1.0))
	_glyphs(era_label)
	v.add_child(era_label)

	collapse_btn = Button.new()
	collapse_btn.custom_minimum_size = Vector2(0, 56)
	collapse_btn.add_theme_color_override("font_color", Color(0.75, 0.55, 1.0))
	collapse_btn.pressed.connect(func():
		if Game.collapse_black_hole():
			Sfx.play("blackhole", -2.0)
			orbit_view.trigger_black_hole()
			if not orbit_view.visible:
				_show_view(true)
			event_msg = "You are the hole. Mass production x2 until your next supernova — and +10% mass forever."
			event_msg_time = 8.0
			offline_label.text = "")
	v.add_child(collapse_btn)

	constants_section = _section("FUNDAMENTAL CONSTANTS")
	v.add_child(constants_section)
	for k in Game.CONSTANTS:
		var kd: Dictionary = k
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 48)
		btn.pressed.connect(func():
			if Game.buy_constant(kd["id"]):
				Sfx.play("upgrade"))
		v.add_child(btn)
		constant_buttons[k["id"]] = btn

	v.add_child(_section("CHRONICLE OF SUNS"))
	chronicle_label = Label.new()
	chronicle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chronicle_label.add_theme_font_size_override("font_size", 13)
	_glyphs(chronicle_label)
	v.add_child(chronicle_label)

func _build_feats_tab() -> void:
	var v := _tab_column("Feats")

	feats_label = Label.new()
	feats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feats_label.add_theme_font_size_override("font_size", 13)
	feats_label.add_theme_color_override("font_color", DIM)
	v.add_child(feats_label)

	feat_locked_style = StyleBoxFlat.new()
	feat_locked_style.bg_color = Color(0.055, 0.068, 0.08)
	feat_locked_style.border_color = Color(0.16, 0.18, 0.21)
	feat_locked_style.set_border_width_all(1)
	feat_locked_style.set_corner_radius_all(2)
	feat_locked_style.set_content_margin_all(7)
	feat_unlocked_style = feat_locked_style.duplicate()
	feat_unlocked_style.border_color = BRASS
	feat_unlocked_style.bg_color = Color(0.095, 0.09, 0.06)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for a in Game.ACHIEVEMENTS:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.focus_mode = Control.FOCUS_NONE
		card.clip_contents = true
		card.custom_minimum_size = Vector2(0, 40)
		card.tooltip_text = "%s\n%s" % [a["name"], a["desc"]]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.add_child(hb)
		var ic := Label.new()
		ic.text = a["icon"]
		_symbols(ic)
		ic.add_theme_font_size_override("font_size", 16)
		ic.custom_minimum_size = Vector2(22, 22)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ic.clip_text = true
		hb.add_child(ic)
		var nm := Label.new()
		nm.text = a["name"]
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.max_lines_visible = 2
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nm.add_theme_font_size_override("font_size", 12)
		hb.add_child(nm)
		grid.add_child(card)
		feat_cards[a["id"]] = {"card": card, "icon": ic, "name": nm, "state": false, "init": false}

func _build_shop_tab() -> void:
	var v := _tab_column("Shop")
	shop_tab = v.get_parent()

	var note := Label.new()
	note.text = "Cosmetics — purely visual, never power. Everything is free to try while the game is in development."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", DIM)
	v.add_child(note)

	for group in Game.COSMETICS:
		var cat: String = group["cat"]
		v.add_child(_section(group["name"]))
		for item in group["items"]:
			var iid: String = item[0]
			var iname: String = item[1]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 34)
			btn.pressed.connect(func():
				Game.cosmetics[cat] = iid
				Sfx.play("upgrade", -8.0))
			v.add_child(btn)
			shop_buttons.append([cat, iid, iname, btn])

	var reset_btn := Button.new()
	reset_btn.custom_minimum_size = Vector2(0, 36)
	reset_btn.text = "Reset All Cosmetics to Default"
	reset_btn.pressed.connect(func():
		Game.reset_cosmetics()
		Sfx.play("click", -10.0))
	v.add_child(reset_btn)
	_apply_shop_lock()


func _build_options_tab() -> void:
	var v := _tab_column("Options")

	v.add_child(_section("AUDIO"))
	music_label = Label.new()
	v.add_child(music_label)
	music_slider = HSlider.new()
	music_slider.min_value = 0
	music_slider.max_value = 100
	music_slider.step = 1
	music_slider.value = Game.music_volume * 100.0
	music_slider.custom_minimum_size = Vector2(0, 24)
	music_slider.value_changed.connect(func(val: float):
		Game.music_volume = val / 100.0
		Music.apply_volume())
	v.add_child(music_slider)

	volume_label = Label.new()
	v.add_child(volume_label)
	sfx_slider = HSlider.new()
	var volume_slider := sfx_slider
	volume_slider.min_value = 0
	volume_slider.max_value = 100
	volume_slider.step = 1
	volume_slider.value = Game.sfx_volume * 100.0
	volume_slider.custom_minimum_size = Vector2(0, 24)
	volume_slider.value_changed.connect(func(val: float):
		Game.sfx_volume = val / 100.0
		Game.apply_audio_volume()
		Sfx.play("click", -12.0))
	v.add_child(volume_slider)

	v.add_child(_section("DISPLAY"))
	orbit_speed_label = Label.new()
	v.add_child(orbit_speed_label)
	speed_slider = HSlider.new()
	speed_slider.min_value = 0
	speed_slider.max_value = 200
	speed_slider.step = 5
	speed_slider.value = Game.orbit_speed * 100.0
	speed_slider.custom_minimum_size = Vector2(0, 24)
	speed_slider.value_changed.connect(func(val: float):
		Game.orbit_speed = val / 100.0)
	v.add_child(speed_slider)

	fs_check = Button.new()
	fs_check.toggle_mode = true
	fs_check.text = "Fullscreen"
	fs_check.alignment = HORIZONTAL_ALIGNMENT_CENTER
	fs_check.custom_minimum_size = Vector2(0, 36)
	fs_check.button_pressed = Game.fullscreen
	fs_check.toggled.connect(func(on: bool): _set_fullscreen(on))
	v.add_child(fs_check)

	var defaults_btn := Button.new()
	defaults_btn.custom_minimum_size = Vector2(0, 36)
	defaults_btn.text = "Reset Settings to Default"
	defaults_btn.pressed.connect(func():
		Game.reset_settings()
		# Push the restored values back into the controls.
		music_slider.set_value_no_signal(Game.music_volume * 100.0)
		sfx_slider.set_value_no_signal(Game.sfx_volume * 100.0)
		speed_slider.set_value_no_signal(Game.orbit_speed * 100.0)
		Game.apply_audio_volume()
		Music.apply_volume()
		_set_fullscreen(false)
		Sfx.play("click", -10.0)
		_save_notice("Audio and display settings restored to default."))
	v.add_child(defaults_btn)

	v.add_child(_section("SAVE"))
	var export_btn := Button.new()
	export_btn.custom_minimum_size = Vector2(0, 36)
	export_btn.text = "Export Save to Clipboard"
	export_btn.pressed.connect(func():
		DisplayServer.clipboard_set(Game.export_code())
		Sfx.play("click", -10.0)
		_save_notice("Save code copied to clipboard."))
	v.add_child(export_btn)

	var import_btn := Button.new()
	import_btn.custom_minimum_size = Vector2(0, 36)
	import_btn.text = "Import Save from Clipboard"
	import_btn.pressed.connect(func():
		if Game.import_code(DisplayServer.clipboard_get()):
			Sfx.play("upgrade")
			offline_label.text = ""
			_save_notice("Save imported!")
		else:
			Sfx.play("collapse", -12.0)
			_save_notice("Clipboard does not contain a valid save code."))
	v.add_child(import_btn)

	save_msg = Label.new()
	save_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_msg.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	v.add_child(save_msg)

	v.add_child(_section("DANGER"))
	wipe_btn = Button.new()
	wipe_btn.custom_minimum_size = Vector2(0, 36)
	wipe_btn.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
	wipe_btn.pressed.connect(func():
		if wipe_armed > 0.0:
			Game.wipe_save()
			wipe_armed = 0.0
			Sfx.play("collapse", -3.0)
			tabs.current_tab = 0
			_show_intro()
		else:
			wipe_armed = 3.0)
	v.add_child(wipe_btn)


func _make_feat_popup(achievement_name: String, icon: String, heading := "✦   FEAT UNLOCKED   ✦", sub := "+0.5% production, forever.") -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = feat_unlocked_style.duplicate()
	style.set_content_margin_all(22)
	box.add_theme_stylebox_override("panel", style)
	center.add_child(box)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)

	var head := Label.new()
	head.text = heading
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 13)
	head.add_theme_color_override("font_color", BRASS)
	_glyphs(head)
	v.add_child(head)

	var ic := Label.new()
	ic.text = icon
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_symbols(ic)
	ic.add_theme_font_size_override("font_size", 42)
	ic.add_theme_color_override("font_color", BRASS)
	v.add_child(ic)

	var nm := Label.new()
	nm.text = achievement_name
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 20)
	v.add_child(nm)

	var bonus := Label.new()
	bonus.text = sub
	bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bonus.add_theme_font_size_override("font_size", 12)
	bonus.add_theme_color_override("font_color", DIM)
	v.add_child(bonus)

	return center


func _save_notice(text: String) -> void:
	save_msg.text = text
	save_msg_time = 4.0


func _prep_buttons(node: Node) -> void:
	for child in node.get_children():
		if child is Button and not child is CheckBox:
			child.clip_text = true
			child.focus_mode = Control.FOCUS_CLICK
			_glyphs(child)
		if child is BaseButton:
			child.button_down.connect(func(): Sfx.play("tick", -14.0))
		_prep_buttons(child)


func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


func _tip(label: Label, text: String) -> void:
	# Labels ignore the mouse by default; STOP lets tooltips trigger.
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.tooltip_text = text


func _apply_shop_lock() -> void:
	if shop_tab == null:
		return
	var unlocked: bool = Game.shop_unlocked()
	var idx := shop_tab.get_index()
	if not unlocked and tabs.current_tab == idx:
		tabs.current_tab = 0
	if shop_tab_lock_applied and unlocked == shop_tab_was_unlocked:
		return
	shop_tab_lock_applied = true
	shop_tab_was_unlocked = unlocked
	if unlocked:
		tabs.set_tab_title(idx, "Shop")
		tabs.set_tab_disabled(idx, false)
		tabs.set_tab_tooltip(idx, "")
	else:
		tabs.set_tab_title(idx, "???")
		tabs.set_tab_disabled(idx, true)
		tabs.set_tab_tooltip(idx, "Complete 3 constellations to unlock")


func _rate_tooltip() -> String:
	var base := 0.0
	for g in Game.GENERATORS:
		base += g["rate"] * Game.counts[g["id"]] * Game.milestone_mult(g["id"])
	return "MASS PER SECOND — the full breakdown:\n\nStructures base:  %s/s\nx %.2f   Stardust\nx %.2f   Solar Wind\nx %.2f   Constellations\nx %.2f   Gravitational Constant\nx %.2f   Solar Surge\nx %.2f   Feats\nx %.2f   Life-Bearing Worlds\nx %.2f   Alloy Scaffolds\n+ %s/s   Gravitational accretion\n\nx %.2f   Black holes (permanent)\nx %.2f   Horizon era" % [
		Game.fmt(base), Game.prestige_mult(), Game.upgrade_mult(),
		Game.const_mass_mult(),
		pow(2.0, Game.constants["gravity"]), Game.surge_mult(), Game.achievement_mult(),
		Game.garden_mult(), pow(1.3, Game.wonders["scaffold"]),
		Game.fmt(Game.accretion_rate()),
		Game.collapse_perm_mult(), Game.horizon_era_mult(),
	]


func _lock_stat(l: Label, min_size: Vector2, expand: bool) -> void:
	# Freeze the control box so ticking digits cannot reflow the header.
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = min_size
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_SHRINK_BEGIN


func _set_label(l: Label, s: String) -> void:
	if l.text != s:
		l.text = s


func _update_comet_hint() -> void:
	if comet_hint == null or orbit_view == null:
		return
	if not orbit_view.visible or orbit_view.comet_state == "none":
		comet_hint.visible = false
		return
	var gold: bool = orbit_view.comet_gold
	var txt: String
	if orbit_view.comet_state == "flying":
		txt = "a GOLDEN comet — capture it!" if gold else "click to capture!"
	else:
		txt = "click to harvest +1 stardust now — or let it fall for +2" if gold else "click to harvest mass — or let it fall"
	_set_label(comet_hint, txt)
	comet_hint.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45) if gold else Color(0.88, 0.97, 1.0))
	comet_hint.reset_size()
	var p: Vector2 = orbit_view.position + orbit_view.comet_pos
	var hint_size := comet_hint.size
	var y := p.y - hint_size.y - 18.0
	if y < 8.0:
		y = p.y + 16.0
	comet_hint.position = Vector2(round(p.x - hint_size.x * 0.5), round(y))
	comet_hint.visible = true


func _glyphs(ctrl: Control) -> void:
	# Mixed Latin + dingbat strings need the bundled stack, not Georgia.
	if ui_font != null:
		ctrl.add_theme_font_override("font", ui_font)


func _symbols(ctrl: Control) -> void:
	if symbol_font != null:
		ctrl.add_theme_font_override("font", symbol_font)


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = "✦   %s   ✦" % text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", BRASS)
	_glyphs(l)
	return l


func _on_supernova() -> void:
	if Game.supernova_gain() >= 1:
		Game.supernova()
		Sfx.play("nova", -3.0)
		orbit_view.trigger_supernova_flash()
		offline_label.text = ""


# --- theme ---

func _ot_tag(s: String) -> int:
	# OpenType feature tags are four ASCII bytes packed into an int.
	return (s.unicode_at(0) << 24) | (s.unicode_at(1) << 16) | (s.unicode_at(2) << 8) | s.unicode_at(3)


func _load_font_file(path: String) -> Font:
	var loaded: Variant = load(path)
	if loaded is Font:
		return loaded
	var ff := FontFile.new()
	if ff.load_dynamic_font(path) == OK:
		return ff
	push_warning("Could not load font: " + path)
	return null


func _build_theme() -> Theme:
	var th := Theme.new()

	# Body face: Georgia on desktop (installed). Web WASM has no system
	# font linking, so the bundled Noto Serif is the actual text face there.
	# Dingbats (feat icons, ✦) never live in Georgia — Windows used to
	# sneak them in via Segoe UI Symbol. We ship Noto Sans Symbols instead.
	symbol_font = _load_font_file("res://fonts/NotoSansSymbols2-Regular.ttf")
	var symbols_extra := _load_font_file("res://fonts/NotoSansSymbols-Regular.ttf")
	var noto_math := _load_font_file("res://fonts/NotoSansMath-Regular.ttf")
	var noto_serif := _load_font_file("res://fonts/NotoSerif-Regular.ttf")
	var icon_fb: Array[Font] = []
	if symbols_extra != null:
		icon_fb.append(symbols_extra)
	if noto_math != null:
		icon_fb.append(noto_math)
	if symbol_font != null and not icon_fb.is_empty():
		symbol_font.fallbacks = icon_fb

	# Always prefer the bundled serif as the UI face. SystemFont (Georgia)
	# looks right on Windows but its fallbacks do not fire on the web
	# export, which is how dingbats became hex boxes. Noto Serif + Noto
	# Sans Symbols is a real FontFile stack that works in WASM.
	var primary: Font = noto_serif
	if primary == null:
		var serif := SystemFont.new()
		serif.font_names = PackedStringArray([
			"Georgia", "Times New Roman", "Times", "Liberation Serif", "Noto Serif", "serif"
		])
		primary = serif

	var fb: Array[Font] = []
	if symbol_font != null:
		fb.append(symbol_font)
	if symbols_extra != null:
		fb.append(symbols_extra)
	if noto_math != null:
		fb.append(noto_math)
	if not fb.is_empty():
		primary.fallbacks = fb
	ui_font = primary
	th.default_font = primary
	th.default_font_size = 15
	th.set_font("font", "Label", primary)
	th.set_font("font", "Button", primary)
	th.set_font("font", "CheckBox", primary)
	th.set_font("font", "TooltipLabel", primary)
	th.set_font("font", "TabContainer", primary)
	th.set_font("font", "TabBar", primary)
	ThemeDB.fallback_font = primary

	# Lining tabular figures so 1 and 8 occupy the same slot. Noto Serif
	# is the face on every platform; Georgia's old-style figures still
	# jittered even with these tags requested through FontVariation.
	# Keep symbol/math fonts off this face — their metrics inflate the
	# line box and make the header counters bounce.
	num_font = FontVariation.new()
	num_font.base_font = primary
	num_font.opentype_features = {
		_ot_tag("tnum"): 1,
		_ot_tag("lnum"): 1,
	}

	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.075, 0.093, 0.112)
	btn.border_color = HAIR
	btn.set_border_width_all(1)
	btn.set_corner_radius_all(2)
	btn.set_content_margin_all(8)
	th.set_stylebox("normal", "Button", btn)

	var btn_h: StyleBoxFlat = btn.duplicate()
	btn_h.bg_color = Color(0.09, 0.11, 0.132)
	btn_h.border_color = BRASS
	th.set_stylebox("hover", "Button", btn_h)

	var btn_p: StyleBoxFlat = btn.duplicate()
	btn_p.bg_color = Color(0.12, 0.145, 0.17)
	btn_p.border_color = BRASS
	th.set_stylebox("pressed", "Button", btn_p)

	var btn_d: StyleBoxFlat = btn.duplicate()
	btn_d.bg_color = Color(0.055, 0.068, 0.08)
	btn_d.border_color = Color(0.14, 0.16, 0.19)
	th.set_stylebox("disabled", "Button", btn_d)

	th.set_color("font_color", "Button", BONE)
	th.set_color("font_hover_color", "Button", Color(0.98, 0.95, 0.88))
	th.set_color("font_pressed_color", "Button", BRASS)
	th.set_color("font_disabled_color", "Button", Color(0.35, 0.37, 0.41))
	th.set_color("font_focus_color", "Button", Color(0.98, 0.95, 0.88))
	th.set_color("font_color", "Label", BONE)
	# Web focuses whatever you click. Godot's default focus box is a gold
	# plate with expand margins that paints over neighboring cards.
	th.set_stylebox("focus", "Button", btn_h)
	var focus_empty := StyleBoxEmpty.new()
	th.set_stylebox("focus", "PanelContainer", focus_empty)
	th.set_stylebox("focus", "Panel", focus_empty)
	th.set_stylebox("focus", "HSlider", focus_empty)
	th.set_stylebox("focus", "VSlider", focus_empty)
	th.set_stylebox("focus", "LineEdit", focus_empty)
	th.set_stylebox("focus", "TextEdit", focus_empty)
	th.set_stylebox("focus", "CheckBox", focus_empty)
	th.set_stylebox("focus", "CheckButton", focus_empty)
	th.set_stylebox("focus", "LinkButton", focus_empty)
	th.set_stylebox("focus", "OptionButton", btn_h)
	th.set_stylebox("focus", "ScrollContainer", focus_empty)

	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	panel.border_color = HAIR
	panel.border_width_right = 1
	th.set_stylebox("panel", "PanelContainer", panel)

	var tab_panel := StyleBoxFlat.new()
	tab_panel.bg_color = INK
	tab_panel.border_color = HAIR
	tab_panel.set_border_width_all(1)
	tab_panel.set_content_margin_all(8)
	th.set_stylebox("panel", "TabContainer", tab_panel)

	# Tabs: quiet small labels; the selected one earns a brass underline.
	var tab_sel := StyleBoxFlat.new()
	tab_sel.bg_color = INK
	tab_sel.border_color = BRASS
	tab_sel.border_width_bottom = 2
	tab_sel.set_content_margin_all(6)
	th.set_stylebox("tab_selected", "TabContainer", tab_sel)

	var tab_un: StyleBoxFlat = tab_sel.duplicate()
	tab_un.border_color = Color(0, 0, 0, 0)
	th.set_stylebox("tab_unselected", "TabContainer", tab_un)
	th.set_stylebox("tab_focus", "TabContainer", tab_sel)
	th.set_color("font_selected_color", "TabContainer", BONE)
	th.set_color("font_unselected_color", "TabContainer", DIM)
	th.set_color("font_disabled_color", "TabContainer", Color(0.35, 0.37, 0.41))
	# Near the body size; just small enough that seven tabs fit in one row.
	th.set_font_size("font_size", "TabContainer", 14)
	# Godot 4 web draws tabs through TabBar; keep both in sync.
	th.set_stylebox("tab_selected", "TabBar", tab_sel)
	th.set_stylebox("tab_unselected", "TabBar", tab_un)
	th.set_stylebox("tab_hovered", "TabBar", tab_sel)
	th.set_stylebox("tab_focus", "TabBar", tab_sel)
	th.set_stylebox("tab_disabled", "TabBar", tab_un)
	th.set_color("font_selected_color", "TabBar", BONE)
	th.set_color("font_unselected_color", "TabBar", DIM)
	th.set_color("font_hovered_color", "TabBar", BONE)
	th.set_color("font_disabled_color", "TabBar", Color(0.35, 0.37, 0.41))
	th.set_font_size("font_size", "TabBar", 14)

	var tip := StyleBoxFlat.new()
	tip.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, 0.98)
	tip.border_color = HAIR
	tip.set_border_width_all(1)
	tip.set_corner_radius_all(2)
	tip.set_content_margin_all(10)
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_color("font_color", "TooltipLabel", Color(0.73, 0.7, 0.63))

	return th


# --- per-frame refresh ---

func _process(_delta: float) -> void:
	var ignited := Game.star_ignited

	# Feat unlock ceremonies play one at a time from a queue.
	if feat_popup != null:
		feat_popup_t += _delta
		var a := 1.0
		if feat_popup_t < 0.3:
			a = feat_popup_t / 0.3
		elif feat_popup_t > 3.0:
			a = 1.0 - (feat_popup_t - 3.0) / 0.5
		feat_popup.modulate.a = clampf(a, 0.0, 1.0)
		if feat_popup_t >= 3.5:
			feat_popup.queue_free()
			feat_popup = null
	elif not feat_popup_queue.is_empty():
		var item: Array = feat_popup_queue.pop_front()
		var heading: String = item[2] if item.size() > 2 else "✦   FEAT UNLOCKED   ✦"
		var sub := "+0.5% production, forever."
		if heading.contains("ELEMENT"):
			sub = "A new shell is yours to burn."
		elif heading.contains("WONDER"):
			sub = "You have learned how to build it."
		feat_popup = _make_feat_popup(item[0], item[1], heading, sub)
		feat_popup.modulate.a = 0.0
		feat_popup_t = 0.0

	event_msg_time = max(0.0, event_msg_time - _delta)
	var event_text := ""
	if event_msg_time > 0.0:
		event_text = event_msg
	elif Game.surge_time > 0.0:
		event_text = "☄ Solar Surge: x2 production — %ds" % int(ceil(Game.surge_time))
	_set_label(event_label, event_text)
	event_label.visible = event_text != ""
	_update_comet_hint()

	wipe_armed = max(0.0, wipe_armed - _delta)
	wipe_btn.text = "ARE YOU SURE? Click again to erase everything" if wipe_armed > 0.0 else "Reset Save  (erases ALL progress)"
	volume_label.text = "SFX Volume: %d%%" % int(Game.sfx_volume * 100.0)
	music_label.text = "Music Volume: %d%%" % int(Game.music_volume * 100.0)
	var spd := int(Game.orbit_speed * 100.0)
	orbit_speed_label.text = "Orbital Speed: %s" % ("paused" if spd == 0 else "%d%%" % spd)
	# Mirror the real window state so the checkbox can never lie.
	var mode := DisplayServer.window_get_mode()
	var is_fs: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	fs_check.set_pressed_no_signal(is_fs)
	Game.fullscreen = is_fs

	_set_label(mass_label, Game.fmt(Game.mass, true))
	_set_label(rate_label, "+%s/s" % Game.fmt(Game.mass_rate(), true))
	_set_label(light_label, "Light: %s  (+%s/s)" % [Game.fmt(Game.light, true), Game.fmt(Game.light_rate(), true)] if ignited else "")
	light_label.visible = ignited
	offline_label.visible = offline_label.text != ""
	_set_label(stardust_label, "Stardust: %d (+%d%%)" % [Game.stardust, int(Game.stardust * 50)])
	_set_label(novae_label, "Novae: %d" % Game.total_supernovae)
	_set_label(singularity_label, "Singularity: %d" % Game.singularity)
	_set_label(goal_label, "❧  %s" % Game.objective())
	rate_label.tooltip_text = _rate_tooltip()


	for amt in amount_buttons:
		amount_buttons[amt].disabled = Game.buy_amount == amt

	for g in Game.GENERATORS:
		var btn: Button = gen_buttons[g["id"]]
		var info := Game.bulk_info(g["id"])
		var buy_n: int = info[0]
		var total: float = info[1]
		var n: int = Game.counts[g["id"]]
		var next_milestone := (int(n / Game.milestone_step()) + 1) * Game.milestone_step()
		btn.text = "%s  x%d  —  buy %d for %s  (+%s/s)\nx%d output — next x2 at %d owned" % [
			g["name"], n, buy_n, Game.fmt(total),
			Game.fmt(g["rate"] * Game.milestone_mult(g["id"])),
			int(Game.milestone_mult(g["id"])), next_milestone
		]
		btn.disabled = Game.mass < total

	# The roster stays visible while a star is lit, so you can compare what
	# you chose against what else you have earned.
	if Game.horizon_era:
		star_section.text = "✦   THE HORIZON   ✦"
	else:
		star_section.text = "✦   YOUR STAR   ✦" if ignited else "✦   IGNITE A STAR   ✦"
	for entry in ignite_btns:
		var sid: String = entry[0]
		var btn: Button = entry[1]
		var sd: Dictionary = Game.star_type_by_id(sid)
		var unlocked: bool = Game.star_unlocked(sid)
		btn.visible = true
		if ignited and sid == Game.star_type:
			var lit := "◆  ACCRETING: %s" if Game.horizon_era else "◆  LIT NOW: %s"
			btn.text = (lit % sd["name"]) + "\n%s" % sd["desc"]
			btn.add_theme_color_override("font_color", sd["color"])
			btn.disabled = true
		elif not unlocked:
			btn.text = "%s — locked\n%s" % [sd["name"], Game.star_unlock_text(sid)]
			btn.add_theme_color_override("font_color", DIM)
			btn.disabled = true
		elif ignited:
			# Dimmed reference: earned, but not this life.
			btn.text = "%s\n%s" % [sd["name"], sd["desc"]]
			btn.add_theme_color_override("font_color", Color(0.55, 0.55, 0.58))
			btn.disabled = true
		else:
			btn.text = "Ignite %s  —  %s mass\n%s" % [
				sd["name"], Game.fmt(Game.IGNITE_COST), sd["desc"]
			]
			btn.add_theme_color_override("font_color", sd["color"])
			btn.disabled = not Game.can_ignite()

	star_label.visible = ignited or Game.horizon_era
	if Game.horizon_era:
		star_label.add_theme_color_override("font_color", Color(0.75, 0.55, 1.0))
		if ignited:
			star_label.text = "%s accretion disk around the hole\nHorizon: x2 mass production until supernova" % Game.star_type_data()["name"]
		else:
			star_label.text = "Black Hole — the horizon is open\nx2 mass production until your next supernova"
	elif ignited:
		var st: Dictionary = Game.star_type_data()
		star_label.add_theme_color_override("font_color", st["color"])
		star_label.text = st["name"]

	feed_btn.visible = ignited
	feed_btn.text = "Feed Star  (transfer %s mass)" % Game.fmt(Game.mass * 0.5)
	feed_btn.disabled = Game.mass < 1.0

	wind_btn.visible = ignited
	wind_btn.text = "Solar Wind %d  (+25%% production)  —  %s light" % [
		Game.solar_wind, Game.fmt(Game.solar_wind_cost())
	]
	wind_btn.disabled = Game.light < Game.solar_wind_cost()

	nova_btn.visible = ignited
	var gain := Game.supernova_gain()
	if gain >= 1:
		nova_btn.text = "SUPERNOVA!  +%d Stardust" % gain
		nova_btn.disabled = false
	else:
		nova_btn.text = "Supernova at %s star mass  (%s)" % [
			Game.fmt(Game.SUPERNOVA_MASS), Game.fmt(Game.star_mass)
		]
		nova_btn.disabled = true

	# The whole ladder is visible from the very first minute — locked rows
	# name their price but not their prize, so there is always something
	# ahead to want. Even the category keeps its name secret until the
	# first one is earned.
	var any_wonder := false
	for w in Game.WONDERS:
		if Game.wonder_unlocked(w["id"]):
			any_wonder = true
			break
	wonders_section.text = "✦   WONDERS   ✦" if any_wonder else "✦   ? ? ?   ✦"

	for w in Game.WONDERS:
		var btn: Button = wonder_buttons[w["id"]]
		var unlocked: bool = Game.wonder_unlocked(w["id"])
		if unlocked:
			btn.text = "%s  x%d  —  %s mass\n%s" % [
				w["name"], Game.wonders[w["id"]],
				Game.fmt(Game.wonder_mass_cost(w["id"])), w["desc"]
			]
			btn.add_theme_color_override("font_color", w["color"])
			btn.disabled = not Game.can_buy_wonder(w["id"])
		else:
			btn.text = "? ? ?\nrevealed by your %s supernova" % _ordinal(int(w["unlock"]))
			btn.add_theme_color_override("font_color", DIM)
			btn.disabled = true

	save_msg_time = max(0.0, save_msg_time - _delta)
	if save_msg_time <= 0.0:
		save_msg.text = ""

	# Black hole prestige widgets appear once prestige is in reach; the
	# Cosmos tab itself stays visible for its save tools.
	var cosmos_unlocked := Game.total_supernovae > 0 or Game.singularity > 0
	cosmos_locked_label.visible = not cosmos_unlocked
	prestige_section.visible = cosmos_unlocked
	era_label.visible = cosmos_unlocked
	collapse_btn.visible = cosmos_unlocked
	constants_section.visible = cosmos_unlocked
	for k in Game.CONSTANTS:
		constant_buttons[k["id"]].visible = cosmos_unlocked

	var perm_pct := int(Game.COLLAPSE_PERM_BONUS * 100.0 * Game.total_collapses)
	var era_text := "A black hole consumes everything — stardust, constellations, your star — and grants Singularity to bend the laws of physics.\nEach collapse permanently grants +10%% mass production (now +%d%%)." % perm_pct
	if Game.horizon_era:
		era_text += "\n\nTHE HORIZON IS OPEN — x2 mass production until your next supernova."
	era_text += "\nThe next collapse asks for 1.5× as much era stardust.\n\nEra stardust earned: %s / %s" % [
		Game.fmt(Game.era_stardust), Game.fmt(Game.black_hole_req())
	]
	era_label.text = era_text
	var bh_gain := Game.black_hole_gain()
	if bh_gain >= 1:
		collapse_btn.text = "COLLAPSE INTO BLACK HOLE\n+%d Singularity" % bh_gain
		collapse_btn.disabled = false
	else:
		collapse_btn.text = "Collapse at %s era stardust" % Game.fmt(Game.black_hole_req())
		collapse_btn.disabled = true

	for k in Game.CONSTANTS:
		var btn: Button = constant_buttons[k["id"]]
		var lvl: int = Game.constants[k["id"]]
		if Game.constant_maxed(k["id"]):
			btn.text = "%s  Lv %d  (MAX)\n%s" % [k["name"], lvl, k["desc"]]
			btn.disabled = true
		else:
			btn.text = "%s  Lv %d  —  %d Singularity\n%s" % [
				k["name"], lvl, Game.constant_cost(k["id"]), k["desc"]
			]
			btn.disabled = Game.singularity < Game.constant_cost(k["id"])

	# Chronicle only rebuilds when a new entry lands.
	if _chronicle_size != Game.chronicle.size():
		_chronicle_size = Game.chronicle.size()
		if Game.chronicle.is_empty():
			chronicle_label.text = "No suns have died yet. The pages wait."
			chronicle_label.add_theme_color_override("font_color", DIM)
		else:
			chronicle_label.add_theme_color_override("font_color", BONE)
			var lines: Array = []
			var start: int = max(0, Game.chronicle.size() - 14)
			for i in range(Game.chronicle.size() - 1, start - 1, -1):
				var e: Dictionary = Game.chronicle[i]
				if e["kind"] == "nova":
					lines.append("✶  Sun %d — %s, %s star mass  →  +%d stardust" % [
						int(e["num"]), e["star"], Game.fmt(float(e["smass"])), int(e["gain"])
					])
				else:
					lines.append("◉  ERA %d COLLAPSED — %s stardust surrendered  →  +%d singularity" % [
						int(e["num"]), Game.fmt(float(e["sd"])), int(e["gain"])
					])
			if Game.chronicle.size() > 14:
				lines.append("…and %d earlier entries, lost to legend." % (Game.chronicle.size() - 14))
			chronicle_label.text = "\n".join(lines)

	_apply_shop_lock()

	for entry in shop_buttons:
		var equipped: bool = Game.cosmetics[entry[0]] == entry[1]
		var btn2: Button = entry[3]
		btn2.text = ("✦  %s  — equipped" % entry[2]) if equipped else entry[2]
		btn2.disabled = equipped

	feats_label.text = "Unlocked: %d / %d   (+%.1f%% production)" % [
		Game.achievements_count(), Game.ACHIEVEMENTS.size(),
		(Game.achievement_mult() - 1.0) * 100.0
	]
	for a in Game.ACHIEVEMENTS:
		var fc: Dictionary = feat_cards[a["id"]]
		var unlocked: bool = Game.achievements[a["id"]]
		if fc["state"] != unlocked or not fc["init"]:
			fc["state"] = unlocked
			fc["init"] = true
			fc["card"].add_theme_stylebox_override("panel", feat_unlocked_style if unlocked else feat_locked_style)
			fc["icon"].add_theme_color_override("font_color", BRASS if unlocked else Color(0.3, 0.32, 0.36))
			fc["name"].add_theme_color_override("font_color", BONE if unlocked else DIM)

	# The view switcher is always present — hiding it once stranded the
	# player in the constellation map with no way back to the system.
	system_btn.disabled = orbit_view.visible
	const_btn.disabled = constellation_view.visible
