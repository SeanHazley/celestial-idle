extends Node2D
# The constellation skill tree, drawn as a star chart. Nodes are bought in
# order with Stardust by clicking the next glowing star; owned nodes are
# connected by lines, completing the constellation's shape.

const NODE_RADIUS := 8.0
const CLICK_RADIUS := 22.0
const SHAPE_SCALE := 1.45
const DRAG_THRESHOLD := 6.0
const ZOOM_MIN := 0.45
const ZOOM_MAX := 2.5
const ZOOM_STEP := 1.12
const OFFSETS := {
	"forge": Vector2(-330, -150),
	"crown": Vector2(0, -165),
	"phoenix": Vector2(330, -150),
	"serpent": Vector2(-390, 130),
	"anvil": Vector2(-130, 130),
	"herald": Vector2(130, 130),
	"void": Vector2(390, 130),
}

var t := 0.0
var star_pts: Array = []
var pan := Vector2.ZERO
var zoom := 1.0
var dragging := false
var did_drag := false
var drag_start := Vector2.ZERO
var pan_start := Vector2.ZERO


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 54321
	for i in 170:
		star_pts.append({
			"pos": Vector2(rng.randf_range(-1000, 1000), rng.randf_range(-700, 700)),
			"size": rng.randf_range(0.4, 1.5),
			"alpha": rng.randf_range(0.1, 0.45),
		})


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	queue_redraw()


func node_pos(c: Dictionary, i: int) -> Vector2:
	return OFFSETS[c["id"]] + c["nodes"][i] * SHAPE_SCALE


func _view_half() -> Vector2:
	return (get_parent() as Control).size / 2.0


func _in_view(p: Vector2) -> bool:
	var half := _view_half()
	return absf(p.x) <= half.x and absf(p.y) <= half.y


func _content_at(p: Vector2) -> Vector2:
	return (p - pan) / zoom


func _input(event: InputEvent) -> void:
	# _input (not _unhandled_input) so no Control can swallow the click.
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var p := get_local_mouse_position()
		if not _in_view(p):
			return
		var factor := ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
		var new_zoom := clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
		if not is_equal_approx(new_zoom, zoom):
			# Keep the chart point under the cursor stationary.
			pan = p - _content_at(p) * new_zoom
			zoom = new_zoom
			queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p := get_local_mouse_position()
		if event.pressed:
			if not _in_view(p):
				return
			dragging = true
			did_drag = false
			drag_start = p
			pan_start = pan
		else:
			if not dragging:
				return
			var was_drag := did_drag
			var inside := _in_view(p)
			var bought_node := false
			if not did_drag and inside:
				# A click without meaningful movement still buys the next node.
				var content_p := _content_at(p)
				for c in Game.CONSTELLATIONS:
					var next := Game.next_constellation_node(c["id"])
					if next >= 0 and content_p.distance_to(node_pos(c, next)) < CLICK_RADIUS:
						if Game.buy_constellation_node(c["id"]):
							Sfx.play("upgrade")
						bought_node = true
						break
			dragging = false
			did_drag = false
			if was_drag or bought_node:
				get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and dragging:
		var p := get_local_mouse_position()
		var delta := p - drag_start
		if not did_drag and delta.length() >= DRAG_THRESHOLD:
			did_drag = true
		if did_drag:
			pan = pan_start + delta
			queue_redraw()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_set_transform(pan, 0.0, Vector2(zoom, zoom))

	for s in star_pts:
		draw_circle(s["pos"], s["size"], Color(1, 1, 1, s["alpha"]))

	draw_string(font, Vector2(-250, -262), "CONSTELLATIONS", HORIZONTAL_ALIGNMENT_CENTER, 500, 22, Color(0.788, 0.635, 0.153))
	draw_string(font, Vector2(-320, -238), "Stardust: %d — drag to pan · scroll to zoom · click the next glowing star to buy" % Game.stardust, HORIZONTAL_ALIGNMENT_CENTER, 640, 14, Color(0.7, 0.7, 0.85))

	for c in Game.CONSTELLATIONS:
		var col: Color = c["color"]
		var owned: Array = Game.constellations_owned[c["id"]]
		var next := Game.next_constellation_node(c["id"])
		var complete := next < 0

		# Lines between consecutively owned nodes.
		for i in range(1, owned.size()):
			if owned[i - 1] and owned[i]:
				var a := node_pos(c, i - 1)
				var b := node_pos(c, i)
				draw_line(a, b, Color(col.r, col.g, col.b, 0.7), 2.0, true)
				draw_line(a, b, Color(col.r, col.g, col.b, 0.15), 6.0, true)

		# Nodes.
		var bottom := -INF
		for i in owned.size():
			var p := node_pos(c, i)
			bottom = max(bottom, p.y)
			if owned[i]:
				draw_circle(p, NODE_RADIUS * 1.9, Color(col.r, col.g, col.b, 0.2))
				draw_circle(p, NODE_RADIUS, col.lerp(Color.WHITE, 0.5))
			elif i == next:
				var pulse := 0.6 + 0.4 * sin(t * 3.0)
				draw_arc(p, NODE_RADIUS + 4.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, pulse), 2.0, true)
				draw_circle(p, NODE_RADIUS * 0.6, Color(col.r, col.g, col.b, 0.5 + 0.3 * pulse))
				var cost := Game.next_node_cost(c["id"])
				var afford := Game.stardust >= cost
				var cost_col := Color(0.6, 1.0, 0.6) if afford else Color(1.0, 0.5, 0.5)
				draw_string(font, p + Vector2(-40, -16), "%d SD" % cost, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, cost_col)
			else:
				draw_circle(p, NODE_RADIUS * 0.45, Color(0.5, 0.5, 0.6, 0.5))

		# Labels under each constellation.
		var base: Vector2 = OFFSETS[c["id"]] + Vector2(0, bottom - OFFSETS[c["id"]].y + 34.0)
		var name_col := col if not complete else col.lerp(Color.WHITE, 0.4)
		var label: String = c["name"] + ("  ✦ COMPLETE" if complete else "  (%d/%d)" % [Game.nodes_owned_count(c["id"]), owned.size()])
		draw_string(font, base + Vector2(-150, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 300, 16, name_col)
		draw_string(font, base + Vector2(-150, 18), c["node_desc"], HORIZONTAL_ALIGNMENT_CENTER, 300, 12, Color(0.65, 0.65, 0.75))
		var set_col := Color(0.6, 1.0, 0.7) if complete else Color(0.5, 0.5, 0.6)
		draw_string(font, base + Vector2(-150, 34), c["set_desc"], HORIZONTAL_ALIGNMENT_CENTER, 300, 12, set_col)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
