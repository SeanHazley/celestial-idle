extends Node2D
# Live orbital visualization. Each structure type has its own visual
# language so nothing gets mistaken for anything else:
#   Dust Cloud     - diffuse hazy annulus hugging the star
#   Asteroid Field - scattered belt of jittering rocks
#   Planet         - discrete bodies on tidy orbits (the only "dots")
#   Gas Giant      - large banded bodies with Saturn-style rings
#   Nebula         - wispy translucent clouds in the background sky
#   Star Cluster   - twinkling clumps of stars near the sky's edges
# Count maps to density/brightness for haze/belt/nebula/cluster, and to
# discrete bodies (capped) for planets and giants. Hovering anything shows
# a label. Also hosts the comet gravity-slingshot event.

signal comet_captured
signal comet_harvested(gold: bool)
signal comet_crashed(gold: bool)

const COMET_CLICK_RADIUS := 110.0
const COMET_SLOW_RADIUS := 160.0  # cursor proximity that drags the comet slower
const COMET_CRASH_RADIUS := 34.0

const MAX_PLANETS_DRAWN := 8
const MAX_GIANTS_DRAWN := 5

var t := 0.0
var flash := 0.0
var hole_flash := false
var star_pts: Array = []
var comet_state := "none"  # none | flying | orbiting
var comet_pos := Vector2.ZERO
var comet_vel := Vector2.ZERO
var comet_timer := 20.0
var orbit_angle := 0.0
var orbit_radius := 0.0
var orbit_decay := 0.0
var companion_id := "none"
var companion_t := 0.0
var _rng := RandomNumberGenerator.new()

var _palette_era := -1
var dust_tint := Color(0.78, 0.7, 0.6)
var rock_tint := Color(0.55, 0.55, 0.62)
var comet_tint := Color(0.6, 0.85, 1.0)
var comet_gold := false
var dust_pool: Array = []
var rock_pool: Array = []
var planet_params: Array = []
var giant_params: Array = []
var nebula_spots: Array = []
var cluster_spots: Array = []
var galaxy_spots: Array = []
var filament_pts: Array = []
var galaxy_tint := Color(0.72, 0.8, 1.0)
var filament_tint := Color(0.8, 0.7, 0.95)
var petal_pool: Array = []
var snow_pool: Array = []
var firefly_pool: Array = []

var dust: CPUParticles2D
var corona: CPUParticles2D
var burst: CPUParticles2D
var nova_burst: CPUParticles2D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	# Generated wide enough to fill a fullscreen 4K-ish viewport, since the
	# window now reveals more sky rather than magnifying it.
	for i in 420:
		star_pts.append({
			"pos": Vector2(rng.randf_range(-1900, 1900), rng.randf_range(-1100, 1100)),
			"size": rng.randf_range(0.4, 1.6),
			"alpha": rng.randf_range(0.12, 0.55),
		})

	# Dust haze speckles (annulus 60-110).
	for i in 200:
		dust_pool.append({
			"angle": rng.randf_range(0.0, TAU),
			"radius": rng.randf_range(60.0, 110.0),
			"size": rng.randf_range(0.8, 2.2),
			"alpha": rng.randf_range(0.12, 0.35),
			"speed": rng.randf_range(0.05, 0.16),
		})

	# Asteroid belt rocks (annulus 148-178), jittery speeds.
	for i in 250:
		rock_pool.append({
			"angle": rng.randf_range(0.0, TAU),
			"radius": rng.randf_range(148.0, 178.0),
			"size": rng.randf_range(0.8, 2.4),
			"alpha": rng.randf_range(0.45, 0.85),
			"speed": rng.randf_range(0.16, 0.30),
		})

	# Planets: scattered phases, radii, speeds. Colors are assigned per
	# prestige era by _reroll_palette().
	for i in MAX_PLANETS_DRAWN:
		planet_params.append({
			"radius": 205.0 + i * 9.0 + rng.randf_range(-4.0, 4.0),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.22, 0.42) * (1.0 if rng.randf() < 0.85 else -1.0),
			"size": rng.randf_range(4.5, 7.0),
			"color": Color.WHITE,
		})

	# Gas giants: outer orbits, big, ringed.
	for i in MAX_GIANTS_DRAWN:
		giant_params.append({
			"radius": 300.0 + i * 14.0 + rng.randf_range(-5.0, 5.0),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.10, 0.18),
			"size": rng.randf_range(9.0, 12.0),
			"color": Color(0.85, 0.6, 0.35).lerp(Color(0.8, 0.7, 0.5), rng.randf()),
			"ring_rot": rng.randf_range(-0.5, 0.5),
		})

	# Nebula wisp locations (background sky), each with sub-blob offsets.
	for spot in [Vector2(-380, 150), Vector2(-250, -300), Vector2(150, -330),
			Vector2(-460, 20), Vector2(300, 330), Vector2(-150, 330)]:
		var blobs: Array = []
		for j in 4:
			blobs.append(Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-30.0, 30.0)))
		nebula_spots.append({"pos": spot, "blobs": blobs, "phase": rng.randf_range(0.0, TAU)})

	# Star cluster clumps near the sky's edges.
	for spot in [Vector2(500, -80), Vector2(-520, -120), Vector2(520, 180), Vector2(-480, 280)]:
		var pts: Array = []
		for j in 60:
			# Rough gaussian scatter around the clump center.
			var off := Vector2(
				(rng.randf() + rng.randf() + rng.randf() - 1.5) * 38.0,
				(rng.randf() + rng.randf() + rng.randf() - 1.5) * 30.0)
			pts.append({"off": off, "size": rng.randf_range(0.6, 1.8), "phase": rng.randf_range(0.0, TAU)})
		cluster_spots.append({"pos": spot, "pts": pts})

	# Distant galaxies: tight spiral swirls in the far background.
	for spot in [Vector2(-560, -310), Vector2(580, -330), Vector2(-590, 340)]:
		galaxy_spots.append({"pos": spot, "phase": rng.randf_range(0.0, TAU)})

	# The cosmic web: a loop of far perimeter anchor points.
	for a in [Vector2(-700, -380), Vector2(-250, -430), Vector2(300, -420), Vector2(700, -350),
			Vector2(720, 120), Vector2(400, 420), Vector2(-350, 430), Vector2(-720, 150)]:
		filament_pts.append(a + Vector2(rng.randf_range(-30, 30), rng.randf_range(-25, 25)))

	# Cosmetic sky-effect pools.
	for i in 40:
		petal_pool.append({"angle": rng.randf_range(0.0, TAU), "speed": rng.randf_range(14.0, 34.0),
			"size": rng.randf_range(2.2, 4.2), "spin": rng.randf_range(0.5, 2.0)})
	for i in 150:
		snow_pool.append({"x": rng.randf_range(-1900.0, 1900.0), "y0": rng.randf_range(0.0, 2200.0),
			"speed": rng.randf_range(18.0, 48.0), "size": rng.randf_range(1.0, 2.4),
			"sway": rng.randf_range(0.0, TAU)})
	for i in 40:
		firefly_pool.append({"base": Vector2(rng.randf_range(-1700.0, 1700.0), rng.randf_range(-1000.0, 1000.0)),
			"phase": rng.randf_range(0.0, TAU)})

	_setup_particles()
	_reroll_palette()
	companion_id = Game.cosmetics["companion"]
	companion_t = _companion_start_time(companion_id)


# Every prestige is a new stellar generation with its own palette. Seeded
# from prestige counts, so colors are stable within an era and across
# save/load, and re-roll on every supernova or black hole.
func _reroll_palette() -> void:
	_palette_era = Game.total_supernovae * 31 + Game.total_collapses * 1009
	var rng := RandomNumberGenerator.new()
	rng.seed = 987654321 + _palette_era

	# Planets: any hue is fair game for exoplanets, but moderate saturation
	# keeps them looking like worlds instead of neon marbles.
	for p in planet_params:
		p["color"] = Color.from_hsv(rng.randf(), rng.randf_range(0.25, 0.55), rng.randf_range(0.65, 0.9))

	# Gas giants: mostly Jupiter/Saturn tans and oranges, sometimes an
	# ice giant blue like Neptune.
	for g in giant_params:
		var hue := rng.randf_range(0.04, 0.13) if rng.randf() < 0.7 else rng.randf_range(0.52, 0.63)
		g["color"] = Color.from_hsv(hue, rng.randf_range(0.3, 0.6), rng.randf_range(0.7, 0.95))

	# Nebulae: emission-nebula palette (H-alpha pink, magenta, violet,
	# blue, OIII teal, gold), shuffled so neighbors never match.
	var neb_hues := [0.95, 0.85, 0.72, 0.58, 0.47, 0.09]
	for i in range(neb_hues.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: float = neb_hues[i]
		neb_hues[i] = neb_hues[j]
		neb_hues[j] = tmp
	for i in nebula_spots.size():
		var hue: float = fposmod(neb_hues[i % neb_hues.size()] + rng.randf_range(-0.02, 0.02), 1.0)
		nebula_spots[i]["color"] = Color.from_hsv(hue, rng.randf_range(0.4, 0.6), rng.randf_range(0.75, 0.95))

	# Background stars: a realistic population mix — mostly white, some
	# blue-white giants, yellow suns, and orange-red dwarfs.
	for s in star_pts:
		var roll := rng.randf()
		if roll < 0.15:
			s["color"] = Color(0.75, 0.82, 1.0)
		elif roll < 0.30:
			s["color"] = Color(1.0, 0.9, 0.7)
		elif roll < 0.40:
			s["color"] = Color(1.0, 0.72, 0.58)
		else:
			s["color"] = Color(1, 1, 1)

	# Dust: warm interstellar grains — amber, brown, or reddish per era.
	dust_tint = Color.from_hsv(rng.randf_range(0.04, 0.11), rng.randf_range(0.15, 0.38), rng.randf_range(0.65, 0.8))

	# Asteroids: rocky-brown (S-type) or icy-gray (C-type) population.
	if rng.randf() < 0.7:
		rock_tint = Color.from_hsv(rng.randf_range(0.05, 0.1), rng.randf_range(0.08, 0.22), rng.randf_range(0.5, 0.66))
	else:
		rock_tint = Color.from_hsv(rng.randf_range(0.55, 0.62), rng.randf_range(0.05, 0.14), rng.randf_range(0.55, 0.7))

	# Galaxies and the cosmic web get their own era tints.
	galaxy_tint = Color.from_hsv(rng.randf_range(0.55, 0.68), rng.randf_range(0.12, 0.3), rng.randf_range(0.85, 1.0))
	filament_tint = Color.from_hsv(rng.randf_range(0.65, 0.85), rng.randf_range(0.2, 0.4), rng.randf_range(0.7, 0.9))

	# Clusters: young blue, old golden, or mixed white populations.
	for spot in cluster_spots:
		var croll := rng.randf()
		if croll < 0.4:
			spot["tint"] = Color(0.72, 0.82, 1.0)
		elif croll < 0.75:
			spot["tint"] = Color(1.0, 0.87, 0.6)
		else:
			spot["tint"] = Color(0.95, 0.93, 0.88)


func _setup_particles() -> void:
	# Ambient dust spiraling inward toward the accretion core.
	dust = CPUParticles2D.new()
	dust.amount = 70
	dust.lifetime = 5.0
	dust.preprocess = 5.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	dust.emission_sphere_radius = 340.0
	dust.gravity = Vector2.ZERO
	dust.radial_accel_min = -70.0
	dust.radial_accel_max = -100.0
	dust.tangential_accel_min = 15.0
	dust.tangential_accel_max = 30.0
	dust.scale_amount_min = 0.7
	dust.scale_amount_max = 1.8
	dust.color = Color(0.8, 0.75, 0.68, 0.3)
	add_child(dust)

	# Star corona: embers drifting off the surface once ignited.
	corona = CPUParticles2D.new()
	corona.amount = 45
	corona.lifetime = 1.3
	corona.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	corona.emission_sphere_radius = 34.0
	corona.gravity = Vector2.ZERO
	corona.spread = 180.0
	corona.initial_velocity_min = 40.0
	corona.initial_velocity_max = 100.0
	corona.scale_amount_min = 1.0
	corona.scale_amount_max = 2.5
	corona.color_ramp = _ramp(Color(1.0, 0.85, 0.4, 0.6), Color(1.0, 0.5, 0.2, 0.0))
	corona.emitting = false
	add_child(corona)

	# Shared one-shot puff for clicks and purchases.
	burst = CPUParticles2D.new()
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = 24
	burst.lifetime = 0.5
	burst.emitting = false
	burst.gravity = Vector2.ZERO
	burst.spread = 180.0
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 170.0
	burst.scale_amount_min = 1.0
	burst.scale_amount_max = 2.2
	add_child(burst)

	# Big supernova shockwave debris.
	nova_burst = CPUParticles2D.new()
	nova_burst.one_shot = true
	nova_burst.explosiveness = 1.0
	nova_burst.amount = 250
	nova_burst.lifetime = 1.7
	nova_burst.emitting = false
	nova_burst.gravity = Vector2.ZERO
	nova_burst.spread = 180.0
	nova_burst.initial_velocity_min = 200.0
	nova_burst.initial_velocity_max = 750.0
	nova_burst.scale_amount_min = 1.5
	nova_burst.scale_amount_max = 4.0
	nova_burst.color_ramp = _ramp(Color(1.0, 1.0, 0.95, 1.0), Color(1.0, 0.45, 0.15, 0.0))
	add_child(nova_burst)


func constellation_view_offset(cid: String) -> Vector2:
	# Push the shapes toward the sky's edges, away from the orbit rings.
	match cid:
		"forge": return Vector2(-430, -240)
		"phoenix": return Vector2(430, -250)
		"crown": return Vector2(430, 260)
		"serpent": return Vector2(-430, 260)
		"herald": return Vector2(-500, 20)
		"anvil": return Vector2(500, 10)
		"void": return Vector2(0, -330)
	return Vector2.ZERO


func _ramp(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	return g


func _process(delta: float) -> void:
	# Everything ambient is driven by t, so scaling it scales the whole
	# sky's motion. Comet flight stays on real time — it's gameplay.
	t += delta * Game.orbit_speed
	var selected_companion: String = Game.cosmetics["companion"]
	if selected_companion != companion_id:
		companion_id = selected_companion
		companion_t = _companion_start_time(companion_id)
	elif companion_id != "none":
		companion_t += delta * Game.orbit_speed
	flash = max(0.0, flash - delta * 0.7)
	if flash <= 0.0:
		hole_flash = false
	if _palette_era != Game.total_supernovae * 31 + Game.total_collapses * 1009:
		_reroll_palette()
	corona.emitting = Game.star_ignited or Game.horizon_era
	corona.emission_sphere_radius = maxf(34.0, _star_edge() * 0.9)
	if Game.horizon_era:
		corona.color = Color(0.72, 0.42, 1.0)
		dust.color = Color(0.55, 0.35, 0.85, 0.35)
	else:
		dust.color = Color(0.8, 0.75, 0.68, 0.3)
		if Game.star_ignited:
			corona.color = Game.star_type_data()["color"]
	# More production = denser infalling dust. Only touch amount when it
	# changes — the setter reallocates and restarts the particle system.
	var want := clampi(40 + int(sqrt(Game.mass_rate()) * 6.0), 40, 200)
	if dust.amount != want:
		dust.amount = want
	_update_comet(delta)
	queue_redraw()


# --- comet slingshot ---

func _update_comet(delta: float) -> void:
	match comet_state:
		"none":
			comet_timer -= delta
			if comet_timer <= 0.0:
				comet_state = "flying"
				comet_pos = Vector2(-880.0, _rng.randf_range(-280.0, 280.0))
				comet_vel = Vector2(_rng.randf_range(145.0, 230.0), _rng.randf_range(-42.0, 42.0))
				# Rarely golden (drops Stardust); otherwise mostly ion-tail
				# blue, sometimes diatomic-carbon green.
				comet_gold = Game.total_supernovae >= Game.GOLD_COMET_MIN_NOVAE \
					and _rng.randf() < 0.10
				if comet_gold:
					comet_tint = Color(1.0, 0.84, 0.35)
				else:
					comet_tint = Color(0.6, 0.85, 1.0) if _rng.randf() < 0.7 else Color(0.55, 1.0, 0.7)
		"flying":
			# Your gravity tugs at it: the comet crawls while the cursor is close.
			var drag := 1.0
			if get_local_mouse_position().distance_to(comet_pos) < COMET_SLOW_RADIUS:
				drag = 0.35
			comet_pos += comet_vel * drag * delta
			if comet_pos.x > 900.0 or absf(comet_pos.y) > 700.0:
				_reset_comet()
		"orbiting":
			orbit_radius -= orbit_decay * delta
			orbit_angle += (330.0 / max(orbit_radius, 40.0)) * delta
			comet_pos = Vector2.from_angle(orbit_angle) * orbit_radius
			if orbit_radius <= COMET_CRASH_RADIUS:
				var was_gold := comet_gold
				_reset_comet()
				ignite_burst()
				flash = max(flash, 0.3)
				comet_crashed.emit(was_gold)


func _reset_comet() -> void:
	comet_state = "none"
	comet_timer = _rng.randf_range(45.0, 90.0) * Game.comet_freq_mult()


func _input(event: InputEvent) -> void:
	# _input (not _unhandled_input) so no Control can swallow the click.
	if not visible or comet_state == "none":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Only when the comet is inside the visible view (not clipped behind
		# the side panel), so panel clicks can't secretly catch it.
		var half: Vector2 = (get_parent() as Control).size / 2.0
		if absf(comet_pos.x) > half.x or absf(comet_pos.y) > half.y:
			return
		if get_local_mouse_position().distance_to(comet_pos) >= COMET_CLICK_RADIUS:
			return
		get_viewport().set_input_as_handled()
		if comet_state == "flying":
			# Gravity slingshot: captured into a decaying orbit.
			comet_state = "orbiting"
			orbit_radius = clampf(comet_pos.length(), 160.0, 380.0)
			orbit_angle = comet_pos.angle()
			orbit_decay = orbit_radius / 18.0
			comet_pos = Vector2.from_angle(orbit_angle) * orbit_radius
			comet_captured.emit()
		elif comet_state == "orbiting":
			var was_gold := comet_gold
			_reset_comet()
			buy_burst(comet_tint)
			comet_harvested.emit(was_gold)


# --- event visuals ---

func buy_burst(c: Color) -> void:
	burst.amount = 28
	burst.color = Color(c.r, c.g, c.b, 0.9)
	burst.initial_velocity_max = 200.0
	burst.restart()


func ignite_burst() -> void:
	burst.amount = 60
	burst.color = Color(0.75, 0.45, 1.0, 1.0) if Game.horizon_era else Color(1.0, 0.85, 0.4, 1.0)
	burst.initial_velocity_max = 320.0
	burst.restart()


func collapse_burst() -> void:
	# A sad gray puff: the star quietly gives up.
	burst.amount = 50
	burst.color = Color(0.45, 0.42, 0.4, 0.9)
	burst.initial_velocity_max = 150.0
	burst.restart()


func trigger_supernova_flash() -> void:
	flash = 1.0
	match Game.cosmetics["nova"]:
		"fireworks":
			nova_burst.color = Color.from_hsv(randf(), 0.7, 1.0)
			burst.amount = 50
			burst.color = Color.from_hsv(randf(), 0.7, 1.0)
			burst.initial_velocity_max = 420.0
			burst.restart()
		"petals":
			nova_burst.color = Color(1.0, 0.68, 0.8)
		_:
			nova_burst.color = Color.WHITE
	nova_burst.restart()


func trigger_black_hole() -> void:
	flash = 1.0
	hole_flash = true
	nova_burst.color = Color(0.35, 0.12, 0.55)
	nova_burst.restart()
	burst.amount = 70
	burst.color = Color(0.55, 0.3, 1.0, 0.95)
	burst.initial_velocity_max = 90.0
	burst.restart()


# --- body position helpers (shared by draw and hover) ---

func planet_position(p: Dictionary) -> Vector2:
	return Vector2.from_angle(p["phase"] + t * p["speed"]) * p["radius"]


func giant_position(p: Dictionary) -> Vector2:
	return Vector2.from_angle(p["phase"] + t * p["speed"]) * p["radius"]


func nebula_alpha(count: int) -> float:
	return clampf(0.045 + 0.005 * count, 0.045, 0.11)


func nebula_radius(count: int) -> float:
	return clampf(70.0 + 14.0 * sqrt(count), 70.0, 160.0)


# --- drawing ---

func _draw() -> void:
	var counts: Dictionary = Game.counts

	for s in star_pts:
		var sc: Color = s.get("color", Color.WHITE)
		draw_circle(s["pos"], s["size"], Color(sc.r, sc.g, sc.b, s["alpha"]))

	# Cosmetic sky effects.
	var skyfx: String = Game.cosmetics["sky"]
	if skyfx == "petals":
		for p in petal_pool:
			var r: float = 400.0 - fposmod(t * p["speed"], 340.0)
			var a: float = p["angle"] + t * 0.14
			var pos := Vector2.from_angle(a) * r
			draw_set_transform(pos, a + t * p["spin"], Vector2(1.0, 0.55))
			draw_circle(Vector2.ZERO, p["size"], Color(1.0, 0.72, 0.8, 0.5))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif skyfx == "snow":
		for p in snow_pool:
			var y: float = fposmod(p["y0"] + t * p["speed"], 2200.0) - 1100.0
			var x: float = p["x"] + sin(t * 0.8 + p["sway"]) * 14.0
			draw_circle(Vector2(x, y), p["size"], Color(0.95, 0.97, 1.0, 0.45))
	elif skyfx == "fireflies":
		for p in firefly_pool:
			var blink := 0.5 + 0.5 * sin(t * 2.2 + p["phase"] * 7.0)
			var pos: Vector2 = p["base"] + Vector2(sin(t * 0.4 + p["phase"]) * 42.0, cos(t * 0.33 + p["phase"] * 2.0) * 30.0)
			draw_circle(pos, 1.8, Color(0.85, 1.0, 0.5, 0.55 * blink))
	elif skyfx == "aurora":
		for band in 3:
			var pts := PackedVector2Array()
			for i in 69:
				var x := -1700.0 + i * 50.0
				var y := -320.0 - band * 36.0 + sin(x * 0.004 + t * 0.3 + band) * 42.0
				pts.append(Vector2(x, y))
			var hue := fposmod(0.35 + band * 0.1 + t * 0.01, 1.0)
			draw_polyline(pts, Color.from_hsv(hue, 0.6, 0.9, 0.10), 22.0, true)

	# The cosmic web: faint filaments strung between far anchor points.
	var fil_count: int = counts["filament"]
	if fil_count > 0:
		var links := clampi(2 + fil_count, 2, filament_pts.size())
		var fa := clampf(0.05 + 0.006 * fil_count, 0.05, 0.14)
		for i in links:
			var a: Vector2 = filament_pts[i]
			var b: Vector2 = filament_pts[(i + 1) % filament_pts.size()]
			draw_line(a, b, Color(filament_tint.r, filament_tint.g, filament_tint.b, fa), 1.2, true)
			draw_circle(a, 2.0, Color(filament_tint.r, filament_tint.g, filament_tint.b, fa * 3.0))

	# Distant galaxies: rotating spiral swirls of dots.
	var gal_count: int = counts["galaxy"]
	if gal_count > 0:
		var spots_used := clampi(1 + gal_count / 6, 1, galaxy_spots.size())
		for gi in spots_used:
			var spot: Dictionary = galaxy_spots[gi]
			var rot: float = t * 0.05 + spot["phase"]
			for i in 42:
				var frac := float(i) / 42.0
				var ang: float = rot + frac * TAU * 2.2 + (TAU / 2.0 if i % 2 == 0 else 0.0)
				var rr := 4.0 + 30.0 * frac
				var ga := 0.4 * (1.0 - frac * 0.7)
				draw_circle(spot["pos"] + Vector2.from_angle(ang) * rr, 1.1, Color(galaxy_tint.r, galaxy_tint.g, galaxy_tint.b, ga))
			draw_circle(spot["pos"], 2.5, Color(galaxy_tint.r, galaxy_tint.g, galaxy_tint.b, 0.7))

	# Nebulae: wispy background clouds, drifting slowly.
	var neb_count: int = counts["nebula"]
	if neb_count > 0:
		var spots_used := clampi(1 + neb_count / 4, 1, nebula_spots.size())
		var a := nebula_alpha(neb_count)
		var r := nebula_radius(neb_count)
		for i in spots_used:
			var spot: Dictionary = nebula_spots[i]
			var nc: Color = spot["color"]
			var drift := Vector2(sin(t * 0.05 + spot["phase"]), cos(t * 0.04 + spot["phase"])) * 8.0
			for b in spot["blobs"]:
				draw_circle(spot["pos"] + drift + b * (r / 70.0), r * 0.55, Color(nc.r, nc.g, nc.b, a))
			var core := nc.darkened(0.25)
			draw_circle(spot["pos"] + drift, r * 0.8, Color(core.r, core.g, core.b, a * 0.7))

	# Star clusters: twinkling clumps near the edges.
	var clu_count: int = counts["cluster"]
	if clu_count > 0:
		var spots_used := clampi(1 + clu_count / 5, 1, cluster_spots.size())
		var shown := clampi(6 + clu_count * 2, 6, 60)
		for i in spots_used:
			var spot: Dictionary = cluster_spots[i]
			var ct: Color = spot.get("tint", Color(0.95, 0.9, 0.75))
			for j in shown:
				var p: Dictionary = spot["pts"][j]
				var twinkle := 0.35 + 0.3 * sin(t * 2.0 + p["phase"])
				draw_circle(spot["pos"] + p["off"], p["size"], Color(ct.r, ct.g, ct.b, twinkle))

	# Constellations you have completed shine faintly in this sky too.
	for c in Game.CONSTELLATIONS:
		if not Game.constellation_complete(c["id"]):
			continue
		var col: Color = c["color"]
		var offset: Vector2 = constellation_view_offset(c["id"])
		var prev := Vector2.INF
		for node in c["nodes"]:
			var p: Vector2 = offset + node * 1.4
			if prev != Vector2.INF:
				draw_line(prev, p, Color(col.r, col.g, col.b, 0.18), 1.5, true)
			draw_circle(p, 2.5, Color(col.r, col.g, col.b, 0.5))
			prev = p

	# Dust haze: diffuse annulus, denser with count. No orbit guide.
	var dust_count: int = counts["dust"]
	if dust_count > 0:
		var shown := clampi(20 + dust_count * 6, 20, dust_pool.size())
		for i in shown:
			var d: Dictionary = dust_pool[i]
			var p: Vector2 = Vector2.from_angle(d["angle"] + t * d["speed"]) * float(d["radius"])
			draw_circle(p, d["size"], Color(dust_tint.r, dust_tint.g, dust_tint.b, d["alpha"]))

	# Asteroid belt: scattered rocks, jittery speeds. No orbit guide.
	var rock_count: int = counts["asteroid"]
	if rock_count > 0:
		var shown := clampi(15 + rock_count * 5, 15, rock_pool.size())
		for i in shown:
			var r: Dictionary = rock_pool[i]
			var p: Vector2 = Vector2.from_angle(r["angle"] + t * r["speed"]) * float(r["radius"])
			draw_circle(p, r["size"], Color(rock_tint.r, rock_tint.g, rock_tint.b, r["alpha"]))

	# Planets: the only clean "body on an orbit" treatment. Faint guides.
	var planet_count: int = mini(counts["planet"], MAX_PLANETS_DRAWN)
	for i in planet_count:
		var pp: Dictionary = planet_params[i]
		draw_arc(Vector2.ZERO, pp["radius"], 0.0, TAU, 64, Color(1, 1, 1, 0.05), 1.0, true)
		var pos := planet_position(pp)
		var pc: Color = pp["color"]
		draw_circle(pos, pp["size"], pc)
		draw_circle(pos, pp["size"] * 1.6, Color(pc.r, pc.g, pc.b, 0.15))

	# Gas giants: big banded bodies with Saturn-style rings.
	var giant_count: int = mini(counts["giant"], MAX_GIANTS_DRAWN)
	for i in giant_count:
		var gp: Dictionary = giant_params[i]
		draw_arc(Vector2.ZERO, gp["radius"], 0.0, TAU, 80, Color(1, 1, 1, 0.05), 1.0, true)
		var pos := giant_position(gp)
		var gc: Color = gp["color"]
		draw_circle(pos, gp["size"], gc)
		draw_circle(pos, gp["size"] * 0.72, gc.darkened(0.18))
		draw_circle(pos, gp["size"] * 0.4, gc.lightened(0.12))
		# Squash the transform to draw an elliptical ring.
		draw_set_transform(pos, gp["ring_rot"], Vector2(1.0, 0.32))
		draw_arc(Vector2.ZERO, gp["size"] * 1.9, 0.0, TAU, 48, Color(gc.r, gc.g, gc.b, 0.55), 1.6, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Wonders: living worlds on a special orbit, and a golden Dyson arc.
	var gardens: int = mini(Game.wonders["garden"], 4)
	for i in gardens:
		var ang := t * 0.15 + TAU * float(i) / 4.0
		var pos := Vector2.from_angle(ang) * 245.0
		var ocean := Color(0.16, 0.42, 0.72)
		var land := Color(0.32, 0.62, 0.34)
		var r := 8.0
		# A blue marble: ocean first, then continents drifting across it as
		# the world turns, an ice cap, and a soft atmosphere.
		draw_circle(pos, r, ocean)
		var spin := t * 0.35 + float(i) * 1.7
		# Continents are ellipses squashed toward the limb, so they read as
		# curving around a sphere rather than sitting flat on a disc.
		for c in 3:
			var phase := spin + float(c) * 2.1
			var x := sin(phase) * r * 0.62
			var depth := cos(phase)
			if depth <= 0.0:
				continue  # on the far side of the world
			var y := (-0.25 + float(c) * 0.34) * r
			var w := (0.30 + 0.10 * float(c % 2)) * r * depth
			var h := (0.30 + 0.12 * float((c + 1) % 2)) * r
			draw_set_transform(pos + Vector2(x, y), 0.0, Vector2(w, h))
			draw_circle(Vector2.ZERO, 1.0, land)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Polar cap and a glint of a sun on the ocean.
		draw_set_transform(pos + Vector2(0, -r * 0.86), 0.0, Vector2(r * 0.26, r * 0.1))
		draw_circle(Vector2.ZERO, 1.0, Color(0.92, 0.96, 1.0, 0.8))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_circle(pos + Vector2(-r * 0.32, -r * 0.3), r * 0.16, Color(1, 1, 1, 0.3))
		# Atmosphere: a breathing halo of life.
		var shimmer := 0.35 + 0.25 * sin(t * 3.0 + i)
		draw_circle(pos, r * 1.5, Color(0.45, 0.75, 1.0, 0.13))
		draw_arc(pos, r * 1.32, 0.0, TAU, 28, Color(0.6, 1.0, 0.8, shimmer * 0.45), 1.0, true)
	# Comet.
	if comet_state != "none":
		var dir := comet_vel.normalized()
		if comet_state == "orbiting":
			dir = Vector2.from_angle(orbit_angle + PI / 2.0)
			draw_arc(Vector2.ZERO, orbit_radius, 0.0, TAU, 64, Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.12), 1.0, true)
		var skin: String = Game.cosmetics["comet"]
		var perp := Vector2(-dir.y, dir.x)
		# The swimmer draws its own tail; every other skin gets dust.
		if skin != "swimmer":
			for i in range(1, 14):
				var trail := comet_pos - dir * (i * 9.0)
				if skin == "ribbon":
					trail += perp * sin(t * 6.0 + i * 0.7) * 6.0
				draw_circle(trail, 4.5 * (1.0 - i / 14.0), Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.5 * (1.0 - i / 14.0)))
		match skin:
			"swimmer":
				# A whipping flagellum: the wave grows toward the tip.
				var pts := PackedVector2Array()
				for i in 18:
					var f := float(i) / 17.0
					var wave := sin(t * 13.0 - f * 7.5) * (0.8 + f * 7.0)
					pts.append(comet_pos - dir * (5.0 + f * 34.0) + perp * wave)
				draw_polyline(pts, Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.85), 1.8, true)
				# Midpiece, then the head over it.
				draw_set_transform(comet_pos - dir * 5.0, dir.angle(), Vector2(1.0, 0.55))
				draw_circle(Vector2.ZERO, 3.6, Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.9))
				draw_set_transform(comet_pos, dir.angle(), Vector2(1.35, 0.9))
				draw_circle(Vector2.ZERO, 6.2, comet_tint.lerp(Color.WHITE, 0.55))
				draw_circle(Vector2(1.6, -1.4), 2.0, Color(1, 1, 1, 0.4))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"koi":
				draw_set_transform(comet_pos, dir.angle(), Vector2(1.4, 0.75))
				draw_circle(Vector2.ZERO, 7.0, Color(1.0, 0.62, 0.38) if not comet_gold else comet_tint)
				draw_circle(Vector2(2.0, -1.5), 1.4, Color(0.15, 0.1, 0.1))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var tailbase := comet_pos - dir * 9.0
				draw_colored_polygon(PackedVector2Array([
					tailbase, tailbase - dir * 8.0 + perp * 6.0, tailbase - dir * 8.0 - perp * 6.0,
				]), Color(1.0, 0.62, 0.38, 0.8) if not comet_gold else Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.8))
			"paper":
				draw_colored_polygon(PackedVector2Array([
					comet_pos + dir * 11.0, comet_pos - dir * 6.0 + perp * 7.0, comet_pos - dir * 6.0 - perp * 7.0,
				]), Color(0.95, 0.95, 0.98))
				draw_line(comet_pos + dir * 11.0, comet_pos - dir * 6.0, Color(0.6, 0.6, 0.7), 1.0, true)
			"lantern":
				var bob := sin(t * 3.0) * 2.0
				var lp := comet_pos + Vector2(0, bob)
				draw_circle(lp, 13.0, Color(1.0, 0.6, 0.25, 0.25))
				draw_rect(Rect2(lp + Vector2(-5, -7), Vector2(10, 14)), Color(1.0, 0.55, 0.28))
				draw_rect(Rect2(lp + Vector2(-3.5, -9), Vector2(7, 2)), Color(0.35, 0.22, 0.15))
				draw_rect(Rect2(lp + Vector2(-3.5, 7), Vector2(7, 2)), Color(0.35, 0.22, 0.15))
			_:
				draw_circle(comet_pos, 7.0, comet_tint.lerp(Color.WHITE, 0.75))
				draw_circle(comet_pos, 12.0, Color(comet_tint.r, comet_tint.g, comet_tint.b, 0.25))
		# Prompt copy lives on a GUI Label in main.gd so it stays sharp.

	# Central body: a black hole while the horizon is open, otherwise a
	# star or protostar. Lifetime collapses leave a faint photon-ring scar.
	if Game.horizon_era:
		_draw_black_hole()
	elif Game.star_ignited:
		var tint: Color = Game.star_type_data()["color"]
		var s: float = clamp(22.0 + sqrt(Game.star_mass) * 0.12, 22.0, 72.0)
		var pulse := 1.0 + 0.04 * sin(t * 2.0)
		var corona_style: String = Game.cosmetics["corona"]
		if corona_style == "candle":
			pulse = 1.0 + 0.10 * sin(t * 13.0) + 0.05 * sin(t * 29.0)
		match corona_style:
			"petal":
				for i in 8:
					var pa := TAU * float(i) / 8.0 + t * 0.1
					draw_set_transform(Vector2.from_angle(pa) * s * 1.25, pa, Vector2(1.0, 0.42))
					draw_circle(Vector2.ZERO, s * 0.75 * pulse, Color(tint.r, tint.g, tint.b, 0.22))
					draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"prism":
				draw_circle(Vector2.ZERO, s * 1.5 * pulse, Color(tint.r, tint.g, tint.b, 0.15))
				for i in 6:
					var a0 := TAU * float(i) / 6.0 + t * 0.25
					draw_arc(Vector2.ZERO, s * 2.0 * pulse, a0, a0 + TAU / 6.0, 16,
						Color.from_hsv(float(i) / 6.0, 0.55, 1.0, 0.4), 2.0, true)
			"engraved":
				draw_circle(Vector2.ZERO, s * 1.35 * pulse, Color(tint.r, tint.g, tint.b, 0.14))
				for i in 24:
					var la := TAU * float(i) / 24.0
					var d2 := Vector2.from_angle(la)
					draw_line(d2 * s * 1.3, d2 * s * (1.75 + 0.28 * sin(t * 1.5 + i)), Color(tint.r, tint.g, tint.b, 0.3), 1.0, true)
			"candle":
				draw_circle(Vector2.ZERO, s * 1.7 * pulse, Color(1.0, 0.6, 0.25, 0.14))
				for i in 5:
					var ey := fposmod(t * 26.0 + float(i) * 37.0, 90.0)
					var ex := sin(t * 2.0 + i * 2.1) * 12.0
					draw_circle(Vector2(ex, -s - ey), 1.8, Color(1.0, 0.65, 0.3, 0.6 * (1.0 - ey / 90.0)))
			"eye":
				draw_circle(Vector2.ZERO, s * 1.6 * pulse, Color(tint.r, tint.g, tint.b, 0.14))
			_:
				draw_circle(Vector2.ZERO, s * 1.7 * pulse, Color(tint.r, tint.g, tint.b, 0.12))
				draw_circle(Vector2.ZERO, s * 1.3 * pulse, Color(tint.r, tint.g, tint.b, 0.28))
		draw_circle(Vector2.ZERO, s, tint.lerp(Color.WHITE, 0.45))
		if corona_style == "eye":
			var blink_ph := fposmod(t, 6.0)
			var lid := 1.0 if blink_ph > 0.22 else absf(sin(blink_ph / 0.22 * PI))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, maxf(lid, 0.05)))
			draw_circle(Vector2.ZERO, s * 0.45, tint.darkened(0.65))
			draw_circle(Vector2(s * 0.12, -s * 0.12), s * 0.12, Color(1, 1, 1, 0.8))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if Game.total_collapses > 0:
			draw_arc(Vector2.ZERO, s + 6.0, t * 0.4, t * 0.4 + TAU * 0.85, 48, Color(0.55, 0.3, 0.95, 0.28), 1.6, true)
		_draw_hat(s)
	else:
		var s: float = clamp(8.0 + sqrt(max(Game.mass, 0.0)) * 0.06, 8.0, 26.0)
		draw_circle(Vector2.ZERO, s * 1.4, Color(0.5, 0.42, 0.35, 0.25))
		draw_circle(Vector2.ZERO, s, Color(0.52, 0.46, 0.4))
		if Game.total_collapses > 0:
			draw_arc(Vector2.ZERO, s + 8.0, t * 0.5, t * 0.5 + TAU * 0.7, 48, Color(0.55, 0.3, 0.95, 0.22), 1.5, true)
		_draw_hat(s)

	# Dyson swarm: drawn after the star so it silhouettes against it, and
	# hugging just outside the star's current visual radius — visible from
	# the very first swarm, widening as more are built.
	var dysons: int = Game.wonders["dyson"]
	if dysons > 0:
		var star_r := _star_edge()
		var swarm_r := star_r + 16.0 + 5.0 * dysons
		var segs := clampi(6 + dysons * 4, 6, 30)
		for i in segs:
			var ang := -t * 0.4 + TAU * float(i) / float(segs)
			var pos := Vector2.from_angle(ang) * swarm_r
			draw_circle(pos, 2.2, Color(1.0, 0.8, 0.3, 0.9))
			draw_circle(pos, 4.0, Color(1.0, 0.8, 0.3, 0.2))

	# Other wonders as small orbiting machines, each in its signature color.
	var star_edge := _star_edge()
	var bellows_n := _swarm_count(Game.wonders["bellows"])
	var bellows_r := _bellows_radius()
	for i in bellows_n:
		var pos := Vector2.from_angle(t * 0.55 + TAU * float(i) / float(bellows_n)) * bellows_r
		draw_circle(pos, 3.2, Color(1.0, 0.55, 0.25))
		draw_circle(pos, 5.5, Color(1.0, 0.55, 0.25, 0.2))
	var maxwell_n: int = mini(Game.wonders["maxwell"], 4)
	for i in maxwell_n:
		var pos := Vector2.from_angle(-t * 0.3 + TAU * float(i) / 4.0 + 0.4) * 132.0
		draw_circle(pos, 2.8, Color(0.5, 0.9, 1.0))
		draw_arc(pos, 5.5, 0.0, TAU, 12, Color(0.5, 0.9, 1.0, 0.35), 1.0, true)
	var siphon_n: int = mini(Game.wonders["siphon"], 4)
	for i in siphon_n:
		var ang := t * 0.18 + TAU * float(i) / 4.0
		var pos := Vector2.from_angle(ang) * 385.0
		draw_circle(pos, 3.0, Color(0.6, 0.4, 0.85))
		draw_arc(Vector2.ZERO, 385.0, ang - 0.25, ang, 12, Color(0.6, 0.4, 0.85, 0.3), 1.5, true)
	var lens_n := _swarm_count(Game.wonders["lens"])
	var lens_r := _lens_radius()
	for i in lens_n:
		var pos := Vector2.from_angle(t * 0.42 + TAU * float(i) / float(lens_n) + 0.9) * lens_r
		draw_circle(pos, 2.6, Color(0.6, 0.8, 1.0))
		draw_line(pos + Vector2(-5, 0), pos + Vector2(5, 0), Color(0.6, 0.8, 1.0, 0.4), 1.0, true)
		draw_line(pos + Vector2(0, -5), pos + Vector2(0, 5), Color(0.6, 0.8, 1.0, 0.4), 1.0, true)
	var orrery_n: int = mini(Game.wonders["orrery"], 4)
	for i in orrery_n:
		var pos := Vector2.from_angle(-t * 0.22 + TAU * float(i) / 4.0 + 1.7) * 104.0
		draw_circle(pos, 2.4, Color(0.4, 0.75, 0.7))
		draw_circle(pos + Vector2.from_angle(t * 3.0 + i) * 6.0, 1.1, Color(0.4, 0.75, 0.7, 0.7))
	var cap_n: int = mini(Game.wonders["capacitor"], 4)
	for i in cap_n:
		var flick := 0.5 + 0.5 * sin(t * 8.0 + float(i) * 2.3)
		var pos := Vector2.from_angle(t * 0.7 + TAU * float(i) / 4.0) * (star_edge + 44.0)
		draw_circle(pos, 2.6, Color(1.0, 0.7, 0.2, 0.4 + 0.5 * flick))
	var cage_n: int = mini(Game.wonders["cage"], 4)
	for i in cage_n:
		var a0 := t * 0.25 + TAU * float(i) / float(maxi(cage_n, 1))
		draw_arc(Vector2.ZERO, star_edge + 9.0 + 2.5 * i, a0, a0 + 1.1, 14, Color(0.85, 0.4, 0.35, 0.5), 2.0, true)
	var beacon_n: int = mini(Game.wonders["beacon"], 4)
	for i in beacon_n:
		var pos := Vector2.from_angle(-t * 0.5 + TAU * float(i) / 4.0 + 2.2) * 205.0
		var pulse := 0.5 + 0.5 * sin(t * 4.0 + float(i))
		draw_circle(pos, 2.8, Color(1.0, 0.45, 0.65))
		draw_circle(pos, 6.0 + 4.0 * pulse, Color(1.0, 0.45, 0.65, 0.22 * (1.0 - pulse)))
	var scaffold_n: int = mini(Game.wonders["scaffold"], 4)
	for i in scaffold_n:
		var pos := Vector2.from_angle(t * 0.12 + TAU * float(i) / 4.0 + 0.6) * 285.0
		var sc := Color(0.7, 1.0, 0.75)
		draw_line(pos + Vector2(-5, -5), pos + Vector2(5, 5), sc, 1.8, true)
		draw_line(pos + Vector2(5, -5), pos + Vector2(-5, 5), sc, 1.8, true)
		draw_circle(pos, 1.6, sc)

	_draw_companion()

	if flash > 0.0:
		var radius := 1400.0 * (1.0 - flash)
		if hole_flash:
			draw_circle(Vector2.ZERO, radius, Color(0.02, 0.0, 0.06, flash * 0.92))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, Color(0.55, 0.28, 1.0, flash * 0.75), 10.0, true)
		else:
			draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, flash * 0.85))

	_draw_hover_label()


func _draw_black_hole() -> void:
	var s := _star_edge()
	var ignited := Game.star_ignited
	var disk_a := 1.0 if ignited else 0.72
	var pulse := 1.0 + 0.035 * sin(t * 2.2)
	# Polar jets — brighter once an accretion disk has been ignited.
	if ignited:
		var jh := s * 4.2
		var jw := s * 0.22
		var ja := 0.28 + 0.12 * sin(t * 5.5)
		var jcol := Color(0.65, 0.4, 1.0, ja)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, -s * 0.4), Vector2(-jw, -jh), Vector2(jw, -jh),
		]), jcol)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, s * 0.4), Vector2(-jw, jh), Vector2(jw, jh),
		]), jcol)
		draw_line(Vector2(0, -s * 0.3), Vector2(0, -jh), Color(0.9, 0.75, 1.0, 0.35), 1.5, true)
		draw_line(Vector2(0, s * 0.3), Vector2(0, jh), Color(0.9, 0.75, 1.0, 0.35), 1.5, true)
	# Halo of bent light.
	draw_circle(Vector2.ZERO, s * 2.6 * pulse, Color(0.45, 0.2, 0.85, 0.08 * disk_a))
	draw_circle(Vector2.ZERO, s * 2.0 * pulse, Color(1.0, 0.5, 0.22, 0.10 * disk_a))
	# Flattened accretion disk.
	draw_set_transform(Vector2.ZERO, 0.18, Vector2(1.0, 0.30))
	draw_circle(Vector2.ZERO, s * 2.2, Color(0.28, 0.08, 0.5, 0.40 * disk_a))
	draw_circle(Vector2.ZERO, s * 1.9, Color(1.0, 0.55, 0.2, 0.55 * disk_a))
	draw_circle(Vector2.ZERO, s * 1.5, Color(1.0, 0.82, 0.5, 0.42 * disk_a))
	draw_circle(Vector2.ZERO, s * 1.12, Color(0.04, 0.01, 0.07, 0.9))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Photon ring.
	draw_arc(Vector2.ZERO, s * 1.05, 0.0, TAU, 64, Color(1.0, 0.84, 0.5, 0.95), 2.4, true)
	# Event horizon.
	draw_circle(Vector2.ZERO, s * 0.92, Color(0.03, 0.01, 0.05, 1.0))
	draw_circle(Vector2.ZERO, s * 0.78, Color(0, 0, 0, 1.0))
	# Hot spots racing the disk.
	for i in 3:
		var ang := t * (0.9 + float(i) * 0.17) + float(i) * 2.2
		var rp := Vector2(cos(ang) * s * 1.75, sin(ang) * s * 1.75 * 0.30).rotated(0.18)
		draw_circle(rp, 2.4 + 0.8 * float(i), Color(1.0, 0.9, 0.65, 0.75 * disk_a))
	_draw_hat(s * 0.85)


func _draw_hat(s: float) -> void:
	var hat: String = Game.cosmetics["hat"]
	if hat == "none":
		return
	var bob := sin(t * 1.6) * 1.5
	var topy := -s - bob
	var w := maxf(s * 0.85, 13.0)
	match hat:
		"tophat":
			# Near-black felt on a black sky needs a rim light to read.
			var ink := Color(0.13, 0.13, 0.17)
			var rim := Color(0.34, 0.33, 0.30, 0.75)
			var brim := Rect2(Vector2(-w * 0.85, topy - 4.0), Vector2(w * 1.7, 4.0))
			var crown := Rect2(Vector2(-w * 0.5, topy - 4.0 - w * 0.95), Vector2(w, w * 0.95))
			draw_rect(brim, ink)
			draw_rect(crown, ink)
			draw_rect(Rect2(Vector2(-w * 0.5, topy - 4.0 - w * 0.3), Vector2(w, w * 0.22)), Color(0.788, 0.635, 0.153))
			draw_rect(crown, rim, false, 0.8)
			draw_rect(brim, rim, false, 0.8)
			# A faint sheen down the left of the crown.
			draw_line(Vector2(-w * 0.38, topy - 5.5), Vector2(-w * 0.38, topy - 4.0 - w * 0.85),
				Color(0.6, 0.58, 0.55, 0.18), 1.0, true)
		"wizard":
			var robe := Color(0.28, 0.22, 0.55)
			draw_set_transform(Vector2(0, topy), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, w * 0.9, robe.darkened(0.15))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.6, topy), Vector2(w * 0.6, topy), Vector2(w * 0.22, topy - w * 1.5),
			]), robe)
			draw_circle(Vector2(-w * 0.12, topy - w * 0.55), 1.6, Color(1, 1, 0.85, 0.9))
			draw_circle(Vector2(w * 0.2, topy - w * 0.95), 1.3, Color(1, 1, 0.85, 0.9))
		"party":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.5, topy), Vector2(w * 0.5, topy), Vector2(0, topy - w * 1.2),
			]), Color(1.0, 0.45, 0.6))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.25, topy - w * 0.6), Vector2(w * 0.25, topy - w * 0.6), Vector2(0, topy - w * 1.2),
			]), Color(1.0, 0.75, 0.4))
			draw_circle(Vector2(0, topy - w * 1.25), 3.5, Color(1.0, 0.92, 0.5))
		"crown":
			var brass := Color(0.85, 0.68, 0.2)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-w * 0.6, topy), Vector2(-w * 0.6, topy - w * 0.5),
				Vector2(-w * 0.3, topy - w * 0.22), Vector2(0, topy - w * 0.58),
				Vector2(w * 0.3, topy - w * 0.22), Vector2(w * 0.6, topy - w * 0.5),
				Vector2(w * 0.6, topy),
			]), brass)
			draw_circle(Vector2(0, topy - w * 0.5), 2.2, Color(0.85, 0.25, 0.3))
			draw_circle(Vector2(-w * 0.55, topy - w * 0.42), 1.7, Color(0.3, 0.5, 0.9))
			draw_circle(Vector2(w * 0.55, topy - w * 0.42), 1.7, Color(0.3, 0.5, 0.9))
		"beanie":
			draw_set_transform(Vector2(0, topy), 0.0, Vector2(1.0, 0.62))
			draw_circle(Vector2.ZERO, w * 0.72, Color(0.72, 0.28, 0.32))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_rect(Rect2(Vector2(-w * 0.72, topy - 3.0), Vector2(w * 1.44, 5.0)), Color(0.55, 0.2, 0.24))
			draw_circle(Vector2(0, topy - w * 0.5), 3.8, Color(0.95, 0.92, 0.85))
		"sprout":
			var stem := Vector2(0, topy - 9.0)
			draw_line(Vector2(0, topy + 2.0), stem, Color(0.35, 0.65, 0.3), 2.0, true)
			for side in [-1.0, 1.0]:
				draw_set_transform(stem + Vector2(side * 4.0, -1.0), side * 0.7, Vector2(1.0, 0.5))
				draw_circle(Vector2.ZERO, 4.5, Color(0.45, 0.8, 0.4))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"halo":
			draw_set_transform(Vector2(0, topy - 11.0), 0.0, Vector2(1.0, 0.32))
			draw_arc(Vector2.ZERO, w * 0.65, 0.0, TAU, 32, Color(1.0, 0.9, 0.5, 0.9), 3.0, true)
			draw_arc(Vector2.ZERO, w * 0.65, 0.0, TAU, 32, Color(1.0, 0.95, 0.7, 0.3), 7.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_companion() -> void:
	match companion_id:
		"whale":
			# Crosses the deep background once every couple of minutes. The
			# companion clock resets to the middle of the pass when equipped.
			var ph := fposmod(companion_t, 140.0)
			if ph < 45.0:
				var wx := -900.0 + ph / 45.0 * 1800.0
				var wy := 265.0 + sin(ph * 0.5) * 18.0
				var wpos := Vector2(wx, wy)
				var body := Color(0.45, 0.55, 0.75, 0.85)
				draw_set_transform(wpos, sin(ph * 0.5) * 0.06, Vector2(1.7, 0.9))
				draw_circle(Vector2.ZERO, 15.0, body)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var flap := sin(t * 2.5) * 6.0
				draw_colored_polygon(PackedVector2Array([
					wpos + Vector2(-24, 0), wpos + Vector2(-36, -8 + flap), wpos + Vector2(-36, 8 + flap),
				]), body)
				draw_circle(wpos + Vector2(14, -4), 1.6, Color(0.1, 0.12, 0.2))
				draw_circle(wpos + Vector2(0, 8), 9.0, Color(0.75, 0.8, 0.9, 0.35))
		"butterfly":
			# A wandering flight path of its own — two slow sines crossed
			# with two faster ones, so it never quite repeats a loop.
			var fly := func(u: float) -> Vector2:
				return Vector2(sin(u * 0.11) * 430.0 + sin(u * 0.31) * 65.0,
					cos(u * 0.17) * 265.0 + cos(u * 0.39) * 48.0)
			var pos: Vector2 = fly.call(t)
			var heading: float = (pos - fly.call(t - 0.12)).angle()
			# Wings squash along the body axis as they beat.
			var flap := 0.26 + 0.74 * absf(sin(t * 5.0))
			var fire := Color(0.96, 0.52, 0.09)
			var ember := Color(0.78, 0.33, 0.05)
			var ink := Color(0.09, 0.07, 0.06)
			draw_set_transform(pos, heading, Vector2(1.0, flap))
			for side in [-1.0, 1.0]:
				var s: float = side
				var hind := PackedVector2Array([
					Vector2(-2, s * 2), Vector2(4, s * 9), Vector2(-3, s * 16), Vector2(-10, s * 7),
				])
				var fore := PackedVector2Array([
					Vector2(5, 0), Vector2(12, s * 5), Vector2(8, s * 16), Vector2(-1, s * 9),
				])
				draw_colored_polygon(hind, ember)
				draw_colored_polygon(fore, fire)
				# Black margins and veins.
				draw_polyline(PackedVector2Array([
					Vector2(-2, s * 2), Vector2(4, s * 9), Vector2(-3, s * 16), Vector2(-10, s * 7), Vector2(-2, s * 2),
				]), ink, 1.4, true)
				draw_polyline(PackedVector2Array([
					Vector2(5, 0), Vector2(12, s * 5), Vector2(8, s * 16), Vector2(-1, s * 9), Vector2(5, 0),
				]), ink, 1.4, true)
				draw_line(Vector2(2, s * 3), Vector2(9, s * 13), ink, 0.9, true)
				draw_line(Vector2(2, s * 3), Vector2(11, s * 6), ink, 0.9, true)
				draw_line(Vector2(-4, s * 5), Vector2(-3, s * 14), ink, 0.9, true)
				# The white spots along the wing margins.
				draw_circle(Vector2(9.5, s * 13.5), 0.95, Color(1, 1, 1, 0.9))
				draw_circle(Vector2(11.4, s * 8.0), 0.85, Color(1, 1, 1, 0.85))
				draw_circle(Vector2(-4.5, s * 14.5), 0.85, Color(1, 1, 1, 0.8))
			# Body and antennae ride level, unaffected by the wingbeat.
			draw_set_transform(pos, heading, Vector2.ONE)
			draw_set_transform(pos, heading, Vector2(1.0, 0.55))
			draw_circle(Vector2(1, 0), 4.6, ink)
			draw_set_transform(pos, heading, Vector2.ONE)
			draw_line(Vector2(5, -0.6), Vector2(11, -3.4), ink, 0.9, true)
			draw_line(Vector2(5, 0.6), Vector2(11, 3.4), ink, 0.9, true)
			draw_circle(Vector2(11, -3.4), 0.8, ink)
			draw_circle(Vector2(11, 3.4), 0.8, ink)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"astronomer":
			var half: Vector2 = (get_parent() as Control).size / 2.0
			var apos := Vector2(half.x - 90.0, half.y - 62.0)
			draw_colored_polygon(PackedVector2Array([
				apos + Vector2(-8, 14), apos + Vector2(8, 14), apos + Vector2(0, -8),
			]), Color(0.35, 0.38, 0.5))
			draw_circle(apos + Vector2(0, -10), 5.0, Color(0.42, 0.45, 0.58))
			var aim := Vector2(0.5, -0.86)
			if comet_state != "none":
				aim = (comet_pos - apos).normalized()
			draw_line(apos + Vector2(0, -10), apos + Vector2(0, -10) + aim * 20.0, Color(0.7, 0.6, 0.4), 2.5, true)
		"tiyanki":
			# A grazing leviathan: a bioluminescent kite of a body with a
			# curtain of trailing tentacles. Crosses the sky every ~3 min and
			# starts in view when equipped.
			var ph := fposmod(companion_t, 190.0)
			if ph < 105.0:
				var f := ph / 105.0
				var pos := Vector2(-1050.0 + f * 2100.0, -215.0 + sin(f * 3.4) * 85.0)
				var bank := cos(f * 3.4) * 0.16
				var hide := Color(0.14, 0.16, 0.2)
				var glow := Color(0.42, 0.85, 1.0)
				draw_set_transform(pos, bank, Vector2.ONE)
				# Tentacles hang behind the body, drifting out of phase.
				for k in 6:
					var off := (float(k) - 2.5) * 5.5
					var pts := PackedVector2Array()
					for i in 14:
						var g := float(i) / 13.0
						pts.append(Vector2(-16.0 - g * 78.0,
							off + sin(t * 1.5 + g * 3.2 + float(k) * 0.7) * (2.0 + g * 9.0)))
					draw_polyline(pts, hide, 3.4, true)
					for i in 3:
						var g2 := 0.35 + float(i) * 0.28
						draw_circle(Vector2(-16.0 - g2 * 78.0,
							off + sin(t * 1.5 + g2 * 3.2 + float(k) * 0.7) * (2.0 + g2 * 9.0)),
							1.3, Color(glow.r, glow.g, glow.b, 0.75))
				# The body: a swept kite, lit along its leading edges.
				draw_colored_polygon(PackedVector2Array([
					Vector2(26, 0), Vector2(-4, -25), Vector2(-18, 0), Vector2(-4, 25),
				]), hide)
				draw_line(Vector2(26, 0), Vector2(-4, -25), glow, 2.4, true)
				draw_line(Vector2(26, 0), Vector2(-4, 25), glow, 2.4, true)
				draw_line(Vector2(-4, -25), Vector2(-18, 0), Color(glow.r, glow.g, glow.b, 0.35), 1.4, true)
				draw_line(Vector2(-4, 25), Vector2(-18, 0), Color(glow.r, glow.g, glow.b, 0.35), 1.4, true)
				for k in 5:
					var s := float(k) / 4.0
					var pulse := 0.5 + 0.5 * sin(t * 2.0 + float(k))
					draw_circle(Vector2(14.0 - s * 20.0, -20.0 + s * 6.0), 1.4, Color(glow.r, glow.g, glow.b, 0.5 + 0.4 * pulse))
					draw_circle(Vector2(14.0 - s * 20.0, 20.0 - s * 6.0), 1.4, Color(glow.r, glow.g, glow.b, 0.5 + 0.4 * pulse))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"astronaut":
			# A slow drifting figure on a wide, lazy tour of the system,
			# tumbling gently as they go — tether trailing behind.
			var orbit_r := 330.0 + sin(t * 0.07) * 90.0
			var ang := t * 0.085
			var pos := Vector2.from_angle(ang) * orbit_r + Vector2(0, sin(t * 0.23) * 40.0)
			var tumble := sin(t * 0.35) * 0.6 + t * 0.05
			var suit := Color(0.92, 0.93, 0.96)
			var shade := Color(0.62, 0.65, 0.72)
			# Tether, drifting behind their path.
			var back := Vector2.from_angle(ang - 0.16) * orbit_r
			draw_line(pos, back, Color(0.8, 0.82, 0.88, 0.3), 1.0, true)
			draw_set_transform(pos, tumble, Vector2.ONE)
			# Backpack, limbs, then body and helmet on top.
			draw_rect(Rect2(Vector2(-3.0, -8.0), Vector2(6.0, 7.0)), shade)
			for arm in [[-1.0, -3.0], [1.0, -3.0]]:
				draw_line(Vector2(arm[0] * 3.5, arm[1]), Vector2(arm[0] * 8.5, arm[1] - 3.0), suit, 2.4, true)
			for leg in [-1.0, 1.0]:
				draw_line(Vector2(leg * 2.0, 4.0), Vector2(leg * 4.0, 10.0), suit, 2.6, true)
			draw_rect(Rect2(Vector2(-4.0, -4.0), Vector2(8.0, 9.0)), suit)
			draw_circle(Vector2(0, -7.0), 5.2, suit)
			# Visor, with a glint of the star they are orbiting.
			draw_circle(Vector2(0.6, -7.4), 3.4, Color(0.16, 0.2, 0.3))
			draw_circle(Vector2(1.8, -8.6), 1.1, Color(1.0, 0.95, 0.8, 0.75))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"cat":
			var cpos := Vector2.from_angle(-1.9) * 209.0
			var fur := Color(0.35, 0.32, 0.38)
			draw_circle(cpos, 7.0, fur)
			draw_circle(cpos + Vector2(7, -3), 5.0, fur)
			for side in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([
					cpos + Vector2(7 + side * 3.5, -7), cpos + Vector2(7 + side * 1.0, -10.5), cpos + Vector2(7 + side * 5.0, -9.5),
				]), fur)
			draw_arc(cpos + Vector2(-6, 2), 6.0, 0.3, PI * 0.9 + sin(t * 0.8) * 0.2, 12, fur, 2.0, true)
			if fposmod(t, 7.0) < 2.0:
				var font := ThemeDB.fallback_font
				draw_string(font, cpos + Vector2(10, -14), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.7, 0.8, 0.6))


func _companion_start_time(id: String) -> float:
	match id:
		"whale":
			# ph=22.5 places the whale at the center of its -900..900 pass.
			return 22.5
		"tiyanki":
			# ph=52.5 places the Stellar Whale at the center of its -1050..1050 pass.
			return 52.5
	return 0.0


# --- hover identification ---

func _hover_target() -> Dictionary:
	var m := get_local_mouse_position()
	if m.length() < _star_edge() + 10.0:
		if Game.horizon_era:
			return {"text": "Black Hole  —  x2 mass until supernova"}
	var counts: Dictionary = Game.counts
	# Wonders first — they are small and sit among the orbit rings.
	for wid in ["garden", "bellows", "maxwell", "siphon", "lens", "orrery",
			"capacitor", "beacon", "scaffold"]:
		for p in _wonder_positions(wid):
			if m.distance_to(p) < 14.0:
				return _wonder_info(wid)
	var edge := _star_edge()
	if Game.wonders["dyson"] > 0:
		var swarm_r: float = edge + 16.0 + 5.0 * float(Game.wonders["dyson"])
		if absf(m.length() - swarm_r) < 9.0:
			return _wonder_info("dyson")
	for i in mini(Game.wonders["cage"], 4):
		if absf(m.length() - (edge + 9.0 + 2.5 * i)) < 6.0:
			return _wonder_info("cage")
	# Discrete bodies first (most specific).
	for i in mini(counts["giant"], MAX_GIANTS_DRAWN):
		if m.distance_to(giant_position(giant_params[i])) < 20.0:
			return _gen_info("giant")
	for i in mini(counts["planet"], MAX_PLANETS_DRAWN):
		if m.distance_to(planet_position(planet_params[i])) < 14.0:
			return _gen_info("planet")
	var d := m.length()
	if counts["asteroid"] > 0 and d > 143.0 and d < 183.0:
		return _gen_info("asteroid")
	if counts["dust"] > 0 and d > 55.0 and d < 115.0:
		return _gen_info("dust")
	if counts["nebula"] > 0:
		var spots_used := clampi(1 + counts["nebula"] / 4, 1, nebula_spots.size())
		for i in spots_used:
			if m.distance_to(nebula_spots[i]["pos"]) < nebula_radius(counts["nebula"]):
				return _gen_info("nebula")
	if counts["cluster"] > 0:
		var spots_used := clampi(1 + counts["cluster"] / 5, 1, cluster_spots.size())
		for i in spots_used:
			if m.distance_to(cluster_spots[i]["pos"]) < 60.0:
				return _gen_info("cluster")
	if counts["galaxy"] > 0:
		var spots_used := clampi(1 + counts["galaxy"] / 6, 1, galaxy_spots.size())
		for i in spots_used:
			if m.distance_to(galaxy_spots[i]["pos"]) < 45.0:
				return _gen_info("galaxy")
	if counts["filament"] > 0:
		for p in filament_pts:
			if m.distance_to(p) < 40.0:
				return _gen_info("filament")
	return {}


func _swarm_count(owned: int) -> int:
	if owned <= 0:
		return 0
	return clampi(6 + owned * 4, 6, 30)


func _bellows_radius() -> float:
	return _star_edge() + 28.0 + 4.0 * float(Game.wonders["bellows"])


func _lens_radius() -> float:
	return 150.0 + 8.0 * float(Game.wonders["lens"])


func _star_edge() -> float:
	if Game.horizon_era:
		if Game.star_ignited:
			return clamp(26.0 + sqrt(Game.star_mass) * 0.12, 26.0, 78.0)
		return clamp(20.0 + sqrt(max(Game.mass, 0.0)) * 0.05, 20.0, 42.0)
	if Game.star_ignited:
		return clamp(22.0 + sqrt(Game.star_mass) * 0.12, 22.0, 72.0)
	return clamp(8.0 + sqrt(max(Game.mass, 0.0)) * 0.06, 8.0, 26.0)


# Where each wonder's markers sit right now, so hovering can find them.
func _wonder_positions(id: String) -> Array:
	var n: int
	if id == "bellows" or id == "lens":
		n = _swarm_count(Game.wonders[id])
	else:
		n = mini(Game.wonders[id], 4)
	var out: Array = []
	var edge := _star_edge()
	for i in n:
		var frac := TAU * float(i) / float(maxi(n, 1))
		match id:
			"garden": out.append(Vector2.from_angle(t * 0.15 + TAU * float(i) / 4.0) * 245.0)
			"bellows": out.append(Vector2.from_angle(t * 0.55 + frac) * _bellows_radius())
			"maxwell": out.append(Vector2.from_angle(-t * 0.3 + TAU * float(i) / 4.0 + 0.4) * 132.0)
			"siphon": out.append(Vector2.from_angle(t * 0.18 + TAU * float(i) / 4.0) * 385.0)
			"lens": out.append(Vector2.from_angle(t * 0.42 + frac + 0.9) * _lens_radius())
			"orrery": out.append(Vector2.from_angle(-t * 0.22 + TAU * float(i) / 4.0 + 1.7) * 104.0)
			"capacitor": out.append(Vector2.from_angle(t * 0.7 + TAU * float(i) / 4.0) * (edge + 44.0))
			"beacon": out.append(Vector2.from_angle(-t * 0.5 + TAU * float(i) / 4.0 + 2.2) * 205.0)
			"scaffold": out.append(Vector2.from_angle(t * 0.12 + TAU * float(i) / 4.0 + 0.6) * 285.0)
	return out


func _wonder_info(id: String) -> Dictionary:
	for w in Game.WONDERS:
		if w["id"] == id:
			return {"text": "%s  x%d  —  %s" % [w["name"], Game.wonders[id], w["desc"]]}
	return {}


func _gen_info(id: String) -> Dictionary:
	for g in Game.GENERATORS:
		if g["id"] == id:
			var rate: float = g["rate"] * Game.counts[id] * Game.milestone_mult(id)
			return {"text": "%s  x%d  —  +%s/s base" % [g["name"], Game.counts[id], Game.fmt(rate)]}
	return {}


func _draw_hover_label() -> void:
	var info := _hover_target()
	if info.is_empty():
		return
	var m := get_local_mouse_position()
	var font := ThemeDB.fallback_font
	var text: String = info["text"]
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_rect(Rect2(m + Vector2(14, -24), Vector2(w + 12, 20)), Color(0.0, 0.0, 0.05, 0.75))
	draw_string(font, m + Vector2(20, -9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.9, 1.0))
