extends Control
# Standalone boot scene — the first thing shown on launch, by itself.
# The "progress bar" is an accretion: dust spirals inward, a brass orbit
# arc sweeps around, and the protostar at the center grows until it
# ignites at 100% — then the scene dissolves and the game loads.
# Click anywhere to skip.

const DUR := 3.4
const FADE_OUT := 0.6
const BRASS := Color(0.788, 0.635, 0.153)
const BONE := Color(0.914, 0.886, 0.816)
const HAIR := Color(0.224, 0.255, 0.29)
const INK := Color(0.063, 0.078, 0.094)

const CAPTIONS := [
	"Charting the heavens...",
	"Kindling the first spark...",
	"Binding gravity to your will...",
]

var t := 0.0
var title: Label
var caption: Label
var _ignited := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = INK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)

	title = Label.new()
	title.text = "Celestial Idle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", BRASS)
	v.add_child(title)

	var hole := Control.new()
	hole.custom_minimum_size = Vector2(0, 220)
	hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hole)

	caption = Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", Color(0.486, 0.51, 0.541))
	v.add_child(caption)


func _process(delta: float) -> void:
	t += delta
	if t >= DUR + FADE_OUT:
		set_process(false)
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	modulate.a = 1.0 - clamp((t - DUR) / FADE_OUT, 0.0, 1.0)
	caption.text = CAPTIONS[clampi(int(t / (DUR / 3.0)), 0, CAPTIONS.size() - 1)]
	if t >= DUR and not _ignited:
		_ignited = true
		Sfx.play("ignite", -12.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		t = max(t, DUR)


func _draw() -> void:
	var c := size / 2.0 + Vector2(0, 16)
	var p: float = clamp(t / DUR, 0.0, 1.0)

	# Atlas plate rings.
	draw_arc(c, 66.0, 0.0, TAU, 96, Color(HAIR.r, HAIR.g, HAIR.b, 0.8), 1.0, true)
	draw_arc(c, 60.0, 0.0, TAU, 96, Color(HAIR.r, HAIR.g, HAIR.b, 0.4), 1.0, true)

	# Dust falling inward toward the forming star.
	for i in 14:
		var a := t * 1.1 + float(i) * TAU / 14.0
		var r := 66.0 - fposmod(t * 20.0 + float(i) * 17.0, 46.0)
		draw_circle(c + Vector2.from_angle(a) * r, 1.5, Color(BONE.r, BONE.g, BONE.b, 0.25))

	# Progress: a brass arc swept by a spark.
	var ang0 := -PI / 2.0
	draw_arc(c, 46.0, ang0, ang0 + TAU * p + 0.001, 80, BRASS, 2.0, true)
	draw_circle(c + Vector2.from_angle(ang0 + TAU * p) * 46.0, 3.0, BRASS)

	# The protostar grows and warms until it ignites.
	var pulse := 1.0 + 0.06 * sin(t * 5.0)
	var core_r := (3.0 + 11.0 * p) * pulse
	var warm := Color(0.52, 0.46, 0.4).lerp(Color(1.0, 0.9, 0.6), p)
	draw_circle(c, core_r * 1.9, Color(warm.r, warm.g, warm.b, 0.14))
	draw_circle(c, core_r, warm)
