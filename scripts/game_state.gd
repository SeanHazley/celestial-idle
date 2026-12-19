extends Node
# Autoloaded as "Game". Holds all game state and runs the simulation.

signal achievement_unlocked(achievement_name: String, icon: String)
signal wonder_revealed(wonder_name: String)

const SAVE_PATH := "user://save.json"
const COST_GROWTH := 1.15
const IGNITE_COST := 2500.0
const SUPERNOVA_MASS := 40000.0
const OFFLINE_CAP_HOURS := 8.0
const OFFLINE_EFFICIENCY := 0.5
const SHOP_UNLOCK_CONSTELLATIONS := 3
# Acts of accretion per second, run automatically.
const ACCRETION_PER_SEC := 2.0

# Chosen at ignition, locked in until supernova (or black-hole collapse).
# Ordered by mass, and unlocked in that order: you start with the norm and
# earn the specialists. "comet" scales the interval between comets, so
# below 1.0 they arrive more often.
const STAR_TYPES := [
	{
		"id": "yellow", "name": "Yellow Star", "color": Color(1.0, 0.9, 0.6),
		"light": 1.0, "nova": 1.0, "comet": 1.0,
		"desc": "balanced main-sequence star",
		"unlock": {"kind": "none", "at": 0.0},
	},
	{
		"id": "red", "name": "Red Dwarf", "color": Color(1.0, 0.45, 0.3),
		"light": 1.6, "nova": 0.75, "comet": 1.0,
		"desc": "+60% light, -25% stardust\nthe patient star: pays slowly",
		"unlock": {"kind": "nova", "at": 3.0},
	},
	{
		"id": "blue", "name": "Blue Giant", "color": Color(0.6, 0.75, 1.0),
		"light": 2.5, "nova": 1.5, "comet": 1.0,
		"desc": "x2.5 light, +50% stardust\nlives fast and pays well",
		"unlock": {"kind": "peak", "at": 100000.0},
	},
	{
		"id": "pulsar", "name": "Pulsar", "color": Color(0.75, 0.95, 1.0),
		"light": 1.5, "nova": 0.9, "comet": 0.5,
		"desc": "x1.5 light, -10% stardust\nits beam draws comets twice as often",
		"unlock": {"kind": "nova", "at": 12.0},
	},
	{
		"id": "quasar", "name": "Quasar", "color": Color(0.85, 0.7, 1.0),
		"light": 5.0, "nova": 2.0, "comet": 0.75,
		"desc": "x5 light, x2 stardust, comets 25% more often\nthe fiercest thing you can light",
		"unlock": {"kind": "collapse", "at": 1.0},
	},
]

# Constellation skill tree, bought with Stardust. Nodes must be bought in
# order (drawing the constellation line by line). Node bonuses stack per
# node; completing a constellation grants its set bonus. Permanent.
const CONSTELLATIONS := [
	{
		"id": "forge", "name": "The Forge", "color": Color(1.0, 0.6, 0.35),
		"node_desc": "+25% mass production / star",
		"set_desc": "Set bonus: x2 mass production",
		"nodes": [Vector2(-60, 40), Vector2(-20, -30), Vector2(30, -42), Vector2(70, 28)],
		"costs": [6, 9, 15, 21],
	},
	{
		"id": "phoenix", "name": "The Phoenix", "color": Color(1.0, 0.5, 0.45),
		"node_desc": "+30% light / star",
		"set_desc": "Set bonus: x2 light",
		"nodes": [Vector2(-80, 30), Vector2(-30, -18), Vector2(0, -58), Vector2(30, -18), Vector2(80, 30)],
		"costs": [8, 12, 20, 29, 39],
	},
	{
		"id": "crown", "name": "The Crown", "color": Color(0.72, 0.6, 1.0),
		"node_desc": "+50% click power / star",
		"set_desc": "Set bonus: +50% stardust from supernovae",
		"nodes": [Vector2(-80, 20), Vector2(-40, -40), Vector2(0, 8), Vector2(40, -40), Vector2(80, 20)],
		"costs": [9, 17, 26, 36, 51],
	},
	{
		"id": "serpent", "name": "The Serpent", "color": Color(0.5, 0.9, 0.6),
		"node_desc": "+20% feeding effectiveness / star",
		"set_desc": "Set bonus: x2 star mass from comet crashes",
		"nodes": [Vector2(-80, 30), Vector2(-40, -20), Vector2(0, 20), Vector2(40, -20), Vector2(80, 25)],
		"costs": [11, 18, 29, 44, 62],
	},
	{
		"id": "herald", "name": "The Herald", "color": Color(0.6, 0.85, 1.0),
		"node_desc": "+25% comet rewards / star",
		"set_desc": "Set bonus: comets arrive twice as often",
		"nodes": [Vector2(-70, -25), Vector2(-25, -40), Vector2(25, -25), Vector2(70, 10)],
		"costs": [15, 26, 39, 57],
	},
	{
		"id": "anvil", "name": "The Anvil", "color": Color(0.85, 0.75, 0.55),
		"node_desc": "structures 6% cheaper / star",
		"set_desc": "Set bonus: output doubles every 20 owned (not 25)",
		"nodes": [Vector2(-70, -20), Vector2(-25, -28), Vector2(25, -28), Vector2(70, -20), Vector2(0, 35)],
		"costs": [18, 33, 51, 72, 99],
	},
	{
		"id": "void", "name": "The Void", "color": Color(0.55, 0.45, 0.8),
		"node_desc": "+8% stardust from supernovae / star",
		"set_desc": "Set bonus: Solar Wind survives supernovae",
		"nodes": [Vector2(-60, 0), Vector2(0, -45), Vector2(60, 0), Vector2(0, 45), Vector2(0, 0)],
		"costs": [27, 45, 72, 108, 162],
	},
]

# Cosmetics: purely visual, equippable from the Shop tab. All free while
# the game is in development (real pricing would come much later).
const COSMETICS := [
	{"cat": "corona", "name": "STAR CORONAS", "items": [
		["default", "Classic"], ["petal", "Petal Bloom"], ["prism", "Prismatic Ring"],
		["engraved", "Engraver's Halo"], ["candle", "Candlelight"], ["eye", "The Eye"]]},
	{"cat": "comet", "name": "COMET SKINS", "items": [
		["default", "Classic"], ["koi", "Koi"], ["paper", "Paper Plane"],
		["lantern", "Lantern"], ["ribbon", "Silk Ribbon"], ["swimmer", "Lil Swimmer"]]},
	{"cat": "companion", "name": "COMPANIONS", "items": [
		["none", "None"], ["whale", "Space Whale"], ["butterfly", "Monarch Butterfly"],
		["astronomer", "Tiny Astronomer"], ["cat", "Cat"], ["astronaut", "Astronaut"],
		["tiyanki", "Stellar Whale"]]},
	{"cat": "sky", "name": "SKY EFFECTS", "items": [
		["none", "None"], ["petals", "Cherry Blossom"], ["snow", "Snowfall"],
		["fireflies", "Fireflies"], ["aurora", "Aurora"]]},
	{"cat": "nova", "name": "SUPERNOVA STYLES", "items": [
		["default", "Classic"], ["fireworks", "Fireworks"], ["petals", "Flower Bloom"]]},
	{"cat": "hat", "name": "HATS FOR YOUR STAR", "items": [
		["none", "None"], ["tophat", "Top Hat"], ["wizard", "Wizard Hat"],
		["party", "Party Cone"], ["crown", "Crown"], ["beanie", "Beanie"],
		["sprout", "Sprout"], ["halo", "Halo"]]},
]

const GENERATORS := [
	{"id": "dust", "name": "Dust Cloud", "cost": 15.0, "rate": 0.5, "color": Color(0.65, 0.58, 0.5)},
	{"id": "asteroid", "name": "Asteroid Field", "cost": 120.0, "rate": 4.0, "color": Color(0.55, 0.55, 0.62)},
	{"id": "planet", "name": "Planet", "cost": 1500.0, "rate": 35.0, "color": Color(0.35, 0.55, 0.85)},
	{"id": "giant", "name": "Gas Giant", "cost": 12000.0, "rate": 220.0, "color": Color(0.85, 0.6, 0.35)},
	{"id": "nebula", "name": "Nebula", "cost": 150000.0, "rate": 2600.0, "color": Color(0.75, 0.45, 0.85)},
	{"id": "cluster", "name": "Star Cluster", "cost": 2000000.0, "rate": 40000.0, "color": Color(0.95, 0.9, 0.75)},
	{"id": "galaxy", "name": "Galaxy", "cost": 25000000.0, "rate": 600000.0, "color": Color(0.72, 0.8, 1.0)},
	{"id": "filament", "name": "Cosmic Filament", "cost": 400000000.0, "rate": 12000000.0, "color": Color(0.8, 0.7, 0.95)},
]

# Every MILESTONE_STEP copies of a structure doubles that structure's output.
const MILESTONE_STEP := 25

# Wonders: special structures bought with mass, giving the
# fusion chain a spending purpose beyond passive bonuses. Reset on supernova
# (they are material things) — costs double per copy owned.
# Wonders are bought with mass alone. Each stays hidden until you have
# died enough times to have earned the knowledge of it — the unlock is a
# secret until the supernova that reveals it.
const WONDERS := [
	{
		"id": "garden", "name": "Life-Bearing World",
		"desc": "x1.25 mass production each",
		"mass_cost": 25000.0, "unlock": 1,
		"color": Color(0.4, 0.85, 0.5),
	},
	{
		"id": "lens", "name": "Gravity Lens",
		"desc": "x1.3 click power each",
		"mass_cost": 40000.0, "unlock": 2,
		"color": Color(0.6, 0.8, 1.0),
	},
	{
		"id": "bellows", "name": "Stellar Bellows",
		"desc": "feeding the star is 15% more effective each",
		"mass_cost": 50000.0, "unlock": 4,
		"color": Color(1.0, 0.55, 0.25),
	},
	{
		"id": "dyson", "name": "Dyson Swarm",
		"desc": "x1.5 light each",
		"mass_cost": 60000.0, "unlock": 6,
		"color": Color(1.0, 0.8, 0.3),
	},
	{
		"id": "capacitor", "name": "Flare Capacitor",
		"desc": "solar surges last 25% longer each",
		"mass_cost": 70000.0, "unlock": 9,
		"color": Color(1.0, 0.7, 0.2),
	},
	{
		"id": "beacon", "name": "Ion Beacon",
		"desc": "comets arrive 15% more often each",
		"mass_cost": 70000.0, "unlock": 12,
		"color": Color(1.0, 0.45, 0.65),
	},
	{
		"id": "maxwell", "name": "Maxwell's Engine",
		"desc": "structures 10% cheaper each",
		"mass_cost": 80000.0, "unlock": 16,
		"color": Color(0.5, 0.9, 1.0),
	},
	{
		"id": "cage", "name": "Magnetic Cage",
		"desc": "x1.2 light each",
		"mass_cost": 90000.0, "unlock": 20,
		"color": Color(0.85, 0.4, 0.35),
	},
	{
		"id": "orrery", "name": "Grand Orrery",
		"desc": "+6% offline efficiency each (to 90%)",
		"mass_cost": 100000.0, "unlock": 25,
		"color": Color(0.4, 0.75, 0.7),
	},
	{
		"id": "scaffold", "name": "Alloy Scaffold",
		"desc": "x1.3 mass production each",
		"mass_cost": 110000.0, "unlock": 30,
		"color": Color(0.7, 1.0, 0.75),
	},
	{
		"id": "siphon", "name": "Void Siphon",
		"desc": "+5% stardust from supernovae each",
		"mass_cost": 150000.0, "unlock": 40,
		"color": Color(0.6, 0.4, 0.85),
	},
]

# Each unlocked achievement grants +0.5% to all production, forever.
const ACHIEVEMENT_BONUS := 0.005
const ACHIEVEMENTS := [
	{"id": "first_dust", "name": "A Mote of Dust", "desc": "Own your first structure", "icon": "⋆"},
	{"id": "hundred", "name": "Gravity Well", "desc": "Own 100 total structures", "icon": "⊚"},
	{"id": "million", "name": "Planetary Mass", "desc": "Hold 1M mass at once", "icon": "♁"},
	{"id": "ignite", "name": "Let There Be Light", "desc": "Ignite a star", "icon": "☀"},
	{"id": "blue", "name": "Live Fast", "desc": "Ignite a Blue Giant", "icon": "★"},
	{"id": "nova", "name": "Die Magnificently", "desc": "Trigger a supernova", "icon": "✶"},
	{"id": "nova10", "name": "Serial Detonator", "desc": "Trigger 10 supernovae", "icon": "❋"},
	{"id": "constellation", "name": "Sky Writer", "desc": "Complete a constellation", "icon": "✧"},
	{"id": "blackhole", "name": "Event Horizon", "desc": "Collapse into a black hole", "icon": "◉"},
	{"id": "comet", "name": "Wish Granted", "desc": "Catch a comet", "icon": "☄"},
	{"id": "thousand", "name": "Architect of Orbits", "desc": "Own 1,000 total structures", "icon": "⊛"},
	{"id": "billion", "name": "Gas Giant's Envy", "desc": "Hold 1B mass at once", "icon": "♃"},
	{"id": "trillion", "name": "Stellar Magnitude", "desc": "Hold 1T mass at once", "icon": "☉"},
	{"id": "red", "name": "The Long Burn", "desc": "Ignite a Red Dwarf", "icon": "❂"},
	{"id": "nova25", "name": "Cycle of Ages", "desc": "Trigger 25 supernovae", "icon": "✷"},
	{"id": "wind10", "name": "Tempest", "desc": "Reach Solar Wind level 10", "icon": "☴"},
	{"id": "auto_all", "name": "Perpetual Motion", "desc": "Unlock every fusion shell", "icon": "⚙"},
	{"id": "wonder", "name": "First Wonder", "desc": "Build a Wonder", "icon": "❦"},
	{"id": "wonder5", "name": "Garden of Marvels", "desc": "Own 5 Wonders at once", "icon": "❖"},
	{"id": "sky", "name": "Cartographer", "desc": "Complete 3 constellations", "icon": "⁂"},
	{"id": "collapse3", "name": "Serial Singularity", "desc": "Collapse 3 black holes", "icon": "⊗"},
	{"id": "constant", "name": "Lawmaker", "desc": "Buy a Fundamental Constant", "icon": "∞"},
	{"id": "quad", "name": "Beyond Counting", "desc": "Hold 1Qa mass at once", "icon": "✵"},
	{"id": "tenk", "name": "Ten Thousand Worlds", "desc": "Own 10,000 total structures", "icon": "⊞"},
	{"id": "first_galaxy", "name": "Island Universe", "desc": "Own a Galaxy", "icon": "❈"},
	{"id": "first_filament", "name": "The Great Web", "desc": "Own a Cosmic Filament", "icon": "✳"},
	{"id": "nova50", "name": "Fifty Funerals", "desc": "Trigger 50 supernovae", "icon": "❊"},
	{"id": "nova100", "name": "Century of Light", "desc": "Trigger 100 supernovae", "icon": "❁"},
	{"id": "hole10", "name": "Devourer of Eras", "desc": "Collapse 10 black holes", "icon": "⊙"},
	{"id": "sd100", "name": "Dust Hoard", "desc": "Hold 100 Stardust at once", "icon": "✻"},
	{"id": "sing10", "name": "Tenfold Singular", "desc": "Hold 10 Singularity at once", "icon": "◈"},
	{"id": "all_const", "name": "The Whole Sky", "desc": "Complete all 7 constellations", "icon": "✣"},
	{"id": "wonder_all", "name": "Collector of Marvels", "desc": "Own every Wonder type at once", "icon": "✿"},
	{"id": "wonder10", "name": "Age of Wonders", "desc": "Own 10 Wonders at once", "icon": "❀"},
	{"id": "alpha_max", "name": "Fine-Tuned", "desc": "Max the Fine-Structure Constant", "icon": "α"},
	{"id": "const10", "name": "Rewriter of Physics", "desc": "Own 10 Constant levels total", "icon": "Ω"},
	{"id": "wind25", "name": "Hurricane of Light", "desc": "Reach Solar Wind level 25", "icon": "≋"},
	{"id": "blue_nova", "name": "Gambit Fulfilled", "desc": "Supernova a Blue Giant", "icon": "✯"},
	{"id": "gold_comet", "name": "Gilded Visitor", "desc": "Catch a golden comet", "icon": "✪"},
	{"id": "tri_star", "name": "Three Natures", "desc": "Ignite three different star types", "icon": "✰"},
	{"id": "pulsar_lit", "name": "Lighthouse", "desc": "Ignite a Pulsar", "icon": "✵"},
	{"id": "quasar_lit", "name": "Brightest Thing", "desc": "Ignite a Quasar", "icon": "❋"},
	{"id": "all_stars", "name": "Every Kind of Fire", "desc": "Ignite all five star types", "icon": "✺"},
]

# Second prestige layer: collapse into a black hole once you have earned
# enough stardust this era. Resets stardust and constellations; grants
# Singularity, spent on permanent fundamental-constant upgrades.
const BLACK_HOLE_REQ := 75.0
const BLACK_HOLE_REQ_GROWTH := 1.5
# While the horizon is open (collapse → next supernova), mass production
# is doubled. Each collapse also permanently adds +10% mass production.
const HORIZON_ERA_MULT := 2.0
const COLLAPSE_PERM_BONUS := 0.1

# Golden comets stay away until the player has died a few times over.
# the universe slowly winds down while you play — production dims up to
# -50% over ~4 hours of an era. Only a black hole renews it.
# Golden comets stay away until the player has died a few times over.
const GOLD_COMET_MIN_NOVAE := 5

const CONSTANTS := [
	{"id": "gravity", "name": "Gravitational Constant", "desc": "x2 mass production / level", "cost": 1, "max": 0},
	{"id": "light_c", "name": "Speed of Light", "desc": "x2 light / level", "cost": 1, "max": 0},
	{"id": "planck", "name": "Planck Constant", "desc": "x3 click power / level", "cost": 1, "max": 0},
	{"id": "alpha", "name": "Chronon Constant", "desc": "+1 hour offline cap / level", "cost": 2, "max": 5},
]

var mass := 0.0
var light := 0.0
var stardust := 0
var counts := {}
var star_ignited := false
var star_mass := 0.0
var star_type := "yellow"
var solar_wind := 0
var total_supernovae := 0
var offline_message := ""
var offline_seconds := 0.0
var offline_mass := 0.0
var offline_light := 0.0
var fresh_game := true
var tutorial_seen := false
var buy_amount := 1  # 1, 10, or -1 for max affordable
var sfx_volume := 1.0  # 0..1, applied to the Master audio bus
var music_volume := 1.0  # 0..1, applied to the ambient music player
var fullscreen := false
var orbit_speed := 1.0  # 0..2, visual revolution speed of the sky
var surge_time := 0.0  # seconds of x2 production remaining (comet reward)
var achievements := {}
var wonders := {}
var star_types_lit: Array = []
var peak_star_mass := 0.0  # lifetime record, never reset by prestige
var cosmetics := {"corona": "default", "comet": "default", "companion": "none", "sky": "none", "nova": "default", "hat": "none"}
var constellations_owned := {}
var singularity := 0
var era_stardust := 0.0
var total_collapses := 0
# True after a black-hole collapse until the next supernova. The sky is
# the hole; production is doubled; Quasar stays unlocked via total_collapses.
var horizon_era := false
var constants := {}
var chronicle: Array = []  # history of every supernova and collapse


func _ready() -> void:
	for g in GENERATORS:
		counts[g["id"]] = 0
	for c in CONSTELLATIONS:
		var owned: Array = []
		owned.resize(c["nodes"].size())
		owned.fill(false)
		constellations_owned[c["id"]] = owned
	for k in CONSTANTS:
		constants[k["id"]] = 0
	for a in ACHIEVEMENTS:
		achievements[a["id"]] = false
	for w in WONDERS:
		wonders[w["id"]] = 0
	var autosave := Timer.new()
	autosave.wait_time = 10.0
	autosave.timeout.connect(save_game)
	add_child(autosave)
	autosave.start()
	if OS.get_name() == "Web":
		await _wavedash_boot()
	else:
		load_game()


func _process(delta: float) -> void:
	if not tutorial_seen:
		return
	surge_time = max(0.0, surge_time - delta)
	_check_achievements()
	mass += mass_rate() * delta
	if star_ignited:
		peak_star_mass = maxf(peak_star_mass, star_mass)
		light += light_rate() * delta


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


# --- rates & multipliers ---

func prestige_mult() -> float:
	return 1.0 + 0.5 * stardust


func upgrade_mult() -> float:
	return pow(1.25, solar_wind)


# Your gravity pulls matter in on its own — no clicking. This is the
# floor beneath every run: it bootstraps a fresh universe and keeps the
# old click upgrades (Crown, Planck, Gravity Lens) meaningful.
func accretion_power() -> float:
	return 1.0 * prestige_mult() * upgrade_mult() * achievement_mult() \
		* const_click_mult() * pow(3.0, constants["planck"]) * pow(1.3, wonders["lens"])


func accretion_rate() -> float:
	return accretion_power() * ACCRETION_PER_SEC


func milestone_mult(id: String) -> float:
	return pow(2.0, int(counts[id] / milestone_step()))


func mass_rate() -> float:
	var total := 0.0
	for g in GENERATORS:
		total += g["rate"] * counts[g["id"]] * milestone_mult(g["id"])
	return (total * prestige_mult() * upgrade_mult() * const_mass_mult() \
		* pow(2.0, constants["gravity"]) * surge_mult() * achievement_mult() * garden_mult() \
		* pow(1.3, wonders["scaffold"]) + accretion_rate()) \
		* collapse_perm_mult() * horizon_era_mult()


func star_type_by_id(id: String) -> Dictionary:
	for t in STAR_TYPES:
		if t["id"] == id:
			return t
	return STAR_TYPES[0]


func star_type_data() -> Dictionary:
	return star_type_by_id(star_type)


# You may only light what you have earned the right to light.
func star_unlocked(id: String) -> bool:
	var u: Dictionary = star_type_by_id(id)["unlock"]
	match str(u["kind"]):
		"nova":
			return total_supernovae >= int(u["at"])
		"peak":
			return peak_star_mass >= float(u["at"])
		"singularity":
			return singularity >= int(u["at"])
		"collapse":
			return total_collapses >= int(u["at"])
	return true


func star_unlock_text(id: String) -> String:
	var u: Dictionary = star_type_by_id(id)["unlock"]
	match str(u["kind"]):
		"nova":
			return "trigger %d supernovae  (%d)" % [int(u["at"]), total_supernovae]
		"peak":
			return "grow a star to %s mass  (best: %s)" % [fmt(float(u["at"])), fmt(peak_star_mass)]
		"singularity":
			return "collapse into a black hole"
		"collapse":
			if total_collapses >= int(u["at"]):
				return "unlocked by your black hole"
			return "collapse into a black hole"
	return ""


func light_rate() -> float:
	var disk := 1.5 if horizon_era else 1.0
	return star_mass / 50.0 * star_type_data()["light"] \
		* const_light_mult() * pow(2.0, constants["light_c"]) * surge_mult() * achievement_mult() \
		* dyson_mult() * pow(1.2, wonders["cage"]) * disk


func surge_mult() -> float:
	return 2.0 if surge_time > 0.0 else 1.0


func horizon_era_mult() -> float:
	return HORIZON_ERA_MULT if horizon_era else 1.0


func collapse_perm_mult() -> float:
	return 1.0 + COLLAPSE_PERM_BONUS * total_collapses


# --- achievements ---

func achievements_count() -> int:
	var n := 0
	for a in ACHIEVEMENTS:
		if achievements[a["id"]]:
			n += 1
	return n


func achievement_mult() -> float:
	return 1.0 + ACHIEVEMENT_BONUS * achievements_count()


func _try_unlock(id: String, cond: bool) -> void:
	if cond and not achievements[id]:
		achievements[id] = true
		for a in ACHIEVEMENTS:
			if a["id"] == id:
				achievement_unlocked.emit(a["name"], a["icon"])
				return


func total_structures() -> int:
	var n := 0
	for g in GENERATORS:
		n += counts[g["id"]]
	return n


func _check_achievements() -> void:
	_try_unlock("first_dust", total_structures() >= 1)
	_try_unlock("hundred", total_structures() >= 100)
	_try_unlock("million", mass >= 1000000.0)
	_try_unlock("ignite", star_ignited)
	_try_unlock("blue", star_ignited and star_type == "blue")
	_try_unlock("nova", total_supernovae >= 1)
	_try_unlock("nova10", total_supernovae >= 10)
	_try_unlock("blackhole", total_collapses >= 1)
	_try_unlock("thousand", total_structures() >= 1000)
	_try_unlock("billion", mass >= 1e9)
	_try_unlock("trillion", mass >= 1e12)
	_try_unlock("red", star_ignited and star_type == "red")
	_try_unlock("nova25", total_supernovae >= 25)
	_try_unlock("wind10", solar_wind >= 10)
	_try_unlock("collapse3", total_collapses >= 3)
	_try_unlock("quad", mass >= 1e15)
	_try_unlock("tenk", total_structures() >= 10000)
	_try_unlock("first_galaxy", counts["galaxy"] >= 1)
	_try_unlock("first_filament", counts["filament"] >= 1)
	_try_unlock("nova50", total_supernovae >= 50)
	_try_unlock("nova100", total_supernovae >= 100)
	_try_unlock("hole10", total_collapses >= 10)
	_try_unlock("sd100", stardust >= 100)
	_try_unlock("sing10", singularity >= 10)
	_try_unlock("wind25", solar_wind >= 25)
	_try_unlock("alpha_max", constants["alpha"] >= 5)
	_try_unlock("tri_star", star_types_lit.size() >= 3)
	_try_unlock("pulsar_lit", star_types_lit.has("pulsar"))
	_try_unlock("quasar_lit", star_types_lit.has("quasar"))
	_try_unlock("all_stars", star_types_lit.size() >= STAR_TYPES.size())
	var wonder_total := 0
	var all_wonder_types := true
	for w in WONDERS:
		wonder_total += wonders[w["id"]]
		if wonders[w["id"]] < 1:
			all_wonder_types = false
	_try_unlock("wonder", wonder_total >= 1)
	_try_unlock("wonder5", wonder_total >= 5)
	_try_unlock("wonder10", wonder_total >= 10)
	_try_unlock("wonder_all", all_wonder_types)
	var constants_bought := 0
	for k in CONSTANTS:
		constants_bought += constants[k["id"]]
	_try_unlock("constant", constants_bought >= 1)
	_try_unlock("const10", constants_bought >= 10)
	var complete_count := constellations_complete_count()
	_try_unlock("constellation", complete_count >= 1)
	_try_unlock("sky", complete_count >= SHOP_UNLOCK_CONSTELLATIONS)
	_try_unlock("all_const", complete_count >= CONSTELLATIONS.size())


# Gravity slingshot: first click captures the comet into a decaying orbit.
# Clicking it again harvests instant mass; letting it complete the spiral
# crashes it into the star for star mass plus a brief solar flare.

func comet_capture() -> void:
	_try_unlock("comet", true)


func comet_harvest(gold := false) -> String:
	if gold:
		stardust += 1
		era_stardust += 1
		_try_unlock("gold_comet", true)
		return "Golden comet harvested!  +1 Stardust"
	var gain: float = max(mass_rate() * 84.0, 70.0 * accretion_power()) * comet_reward_mult()
	mass += gain
	return "Comet harvested!  +%s mass" % fmt(gain)


func comet_crash(gold := false) -> String:
	if gold:
		stardust += 2
		era_stardust += 2
		_try_unlock("gold_comet", true)
		if star_ignited:
			surge_time = max(surge_time, surge_duration(20.0))
		return "Golden comet consumed!  +2 Stardust — the star flares with borrowed light"
	if star_ignited:
		var boost: float = max(mass_rate() * 105.0, 350.0) * comet_reward_mult() \
			* (2.0 if constellation_complete("serpent") else 1.0)
		star_mass += boost
		surge_time = max(surge_time, surge_duration(20.0))
		return "Comet consumed by your star!  +%s star mass — solar flare: x2 production for 20s" % fmt(boost)
	var gain: float = max(mass_rate() * 105.0, 105.0 * accretion_power()) * comet_reward_mult()
	mass += gain
	return "Comet crashed into your protostar!  +%s mass" % fmt(gain)




# --- wonders ---

func wonder_data(id: String) -> Dictionary:
	for w in WONDERS:
		if w["id"] == id:
			return w
	return {}


func wonder_mass_cost(id: String) -> float:
	return wonder_data(id)["mass_cost"] * pow(2.0, wonders[id])


func wonder_unlocked(id: String) -> bool:
	return total_supernovae >= int(wonder_data(id)["unlock"])


func can_buy_wonder(id: String) -> bool:
	return wonder_unlocked(id) and mass >= wonder_mass_cost(id)


func buy_wonder(id: String) -> bool:
	if not can_buy_wonder(id):
		return false
	mass -= wonder_mass_cost(id)
	wonders[id] += 1
	return true


func garden_mult() -> float:
	return pow(1.25, wonders["garden"])


func offline_efficiency() -> float:
	return minf(OFFLINE_EFFICIENCY + 0.06 * wonders["orrery"], 0.9)


func surge_duration(base: float) -> float:
	return base * pow(1.25, wonders["capacitor"])


func dyson_mult() -> float:
	return pow(1.5, wonders["dyson"])


# --- constellations ---

func nodes_owned_count(cid: String) -> int:
	var n := 0
	for owned in constellations_owned[cid]:
		if owned:
			n += 1
	return n


func constellation_complete(cid: String) -> bool:
	return nodes_owned_count(cid) == constellations_owned[cid].size()


func constellations_complete_count() -> int:
	var n := 0
	for c in CONSTELLATIONS:
		if constellation_complete(c["id"]):
			n += 1
	return n


# Shop is a lifetime unlock: once you've finished three constellations,
# it stays available through black-hole prestige (the Cartographer feat
# is the durable flag). Current count covers the frame you finish the third.
func shop_unlocked() -> bool:
	return achievements["sky"] or constellations_complete_count() >= SHOP_UNLOCK_CONSTELLATIONS


func next_constellation_node(cid: String) -> int:
	var owned: Array = constellations_owned[cid]
	for i in owned.size():
		if not owned[i]:
			return i
	return -1


func constellation_data(cid: String) -> Dictionary:
	for c in CONSTELLATIONS:
		if c["id"] == cid:
			return c
	return {}


func next_node_cost(cid: String) -> int:
	var i := next_constellation_node(cid)
	if i < 0:
		return 0
	return constellation_data(cid)["costs"][i]


func buy_constellation_node(cid: String) -> bool:
	var i := next_constellation_node(cid)
	if i < 0:
		return false
	var cost := next_node_cost(cid)
	if stardust < cost:
		return false
	stardust -= cost
	constellations_owned[cid][i] = true
	save_game()
	return true


func const_mass_mult() -> float:
	var m := 1.0 + 0.25 * nodes_owned_count("forge")
	if constellation_complete("forge"):
		m *= 2.0
	return m


func const_light_mult() -> float:
	return 1.0 + 0.3 * nodes_owned_count("phoenix")


func const_click_mult() -> float:
	return 1.0 + 0.5 * nodes_owned_count("crown")


func const_nova_mult() -> float:
	var m := 1.0 + 0.08 * nodes_owned_count("void")
	if constellation_complete("crown"):
		m *= 1.5
	return m


func serpent_feed_mult() -> float:
	return 1.0 + 0.2 * nodes_owned_count("serpent")


func comet_reward_mult() -> float:
	return 1.0 + 0.25 * nodes_owned_count("herald")


func comet_freq_mult() -> float:
	var m := 0.5 if constellation_complete("herald") else 1.0
	if star_ignited:
		m *= float(star_type_data()["comet"])
	if horizon_era:
		m *= 0.6
	return m * pow(0.85, wonders["beacon"])


func anvil_cost_mult() -> float:
	return pow(0.94, nodes_owned_count("anvil"))


func milestone_step() -> int:
	return 20 if constellation_complete("anvil") else MILESTONE_STEP


# The offline window, extended by the Chronon Constant.
func offline_cap_seconds() -> float:
	return (OFFLINE_CAP_HOURS + constants["alpha"]) * 3600.0


# --- actions ---

func gen_cost_at(id: String, owned: int) -> float:
	for g in GENERATORS:
		if g["id"] == id:
			return g["cost"] * pow(COST_GROWTH, owned) * anvil_cost_mult() \
				* pow(0.9, wonders["maxwell"])
	return INF


func gen_cost(id: String) -> float:
	return gen_cost_at(id, counts[id])


# Returns [count, total_cost] for the current buy_amount setting.
# In max mode with nothing affordable, reports the single-unit cost so the
# UI still has a price to show.
func bulk_info(id: String) -> Array:
	var n := 0
	var total := 0.0
	if buy_amount == -1:
		var c := gen_cost_at(id, counts[id])
		while mass >= total + c and n < 1000:
			total += c
			n += 1
			c = gen_cost_at(id, counts[id] + n)
		if n == 0:
			return [1, gen_cost(id)]
		return [n, total]
	for i in buy_amount:
		total += gen_cost_at(id, counts[id] + i)
	return [buy_amount, total]


func buy_generator(id: String) -> bool:
	var info := bulk_info(id)
	var n: int = info[0]
	var total: float = info[1]
	if n < 1 or mass < total:
		return false
	mass -= total
	counts[id] += n
	return true


func can_ignite() -> bool:
	return not star_ignited and mass >= IGNITE_COST


func ignite_star(type_id := "yellow") -> bool:
	if not can_ignite() or not star_unlocked(type_id):
		return false
	mass -= IGNITE_COST
	star_mass = IGNITE_COST
	star_type = type_id
	star_ignited = true
	if not star_types_lit.has(type_id):
		star_types_lit.append(type_id)
	return true


func feed_star() -> bool:
	if not star_ignited or mass <= 1.0:
		return false
	var transfer := mass * 0.5
	mass -= transfer
	# Stellar Bellows and the Serpent both make feeding land harder than
	# the mass spent.
	star_mass += transfer * pow(1.15, wonders["bellows"]) * serpent_feed_mult()
	return true


func solar_wind_cost() -> float:
	return 50.0 * pow(2.0, solar_wind)


func buy_solar_wind() -> bool:
	var cost := solar_wind_cost()
	if not star_ignited or light < cost:
		return false
	light -= cost
	solar_wind += 1
	return true


func supernova_gain() -> int:
	if not star_ignited or star_mass < SUPERNOVA_MASS:
		return 0
	# Gentle power curve (was sqrt): stardust boosts production linearly, so
	# its own payout must grow much slower than production or the prestige
	# loop runs away into absurd numbers.
	return int(floor(pow(star_mass / SUPERNOVA_MASS, 0.3) * star_type_data()["nova"] * const_nova_mult() * pow(1.05, wonders["siphon"])))


func supernova() -> void:
	var gain := supernova_gain()
	if gain < 1:
		return
	_try_unlock("blue_nova", star_type == "blue")
	stardust += gain
	era_stardust += gain
	total_supernovae += 1
	# A death teaches you something new.
	for w in WONDERS:
		if int(w["unlock"]) == total_supernovae:
			wonder_revealed.emit(w["name"])
	chronicle.append({
		"kind": "nova", "num": total_supernovae,
		"star": star_type_data()["name"], "smass": star_mass, "gain": gain,
	})
	while chronicle.size() > 60:
		chronicle.pop_front()
	mass = 0.0
	light = 0.0
	star_mass = 0.0
	star_ignited = false
	if not constellation_complete("void"):
		solar_wind = 0
	for g in GENERATORS:
		counts[g["id"]] = 0
	for w in WONDERS:
		wonders[w["id"]] = 0
	# Structures are gone, so a bulk-buy setting would only mislead.
	buy_amount = 1
	horizon_era = false
	save_game()


# --- black hole prestige ---

func black_hole_req() -> float:
	return BLACK_HOLE_REQ * pow(BLACK_HOLE_REQ_GROWTH, total_collapses)


func black_hole_gain() -> int:
	var req := black_hole_req()
	if era_stardust < req:
		return 0
	return int(floor(sqrt(era_stardust / req)))


func collapse_black_hole() -> bool:
	var gain := black_hole_gain()
	if gain < 1:
		return false
	singularity += gain
	total_collapses += 1
	chronicle.append({
		"kind": "hole", "num": total_collapses, "sd": era_stardust, "gain": gain,
	})
	while chronicle.size() > 60:
		chronicle.pop_front()
	era_stardust = 0.0
	stardust = 0
	mass = 0.0
	light = 0.0
	star_mass = 0.0
	star_ignited = false
	solar_wind = 0
	for g in GENERATORS:
		counts[g["id"]] = 0
	for c in CONSTELLATIONS:
		constellations_owned[c["id"]].fill(false)
	for w in WONDERS:
		wonders[w["id"]] = 0
	buy_amount = 1
	horizon_era = true
	# The constants survive: physics is forever.
	save_game()
	return true


func constant_data(cid: String) -> Dictionary:
	for k in CONSTANTS:
		if k["id"] == cid:
			return k
	return {}


func constant_cost(cid: String) -> int:
	return int(constant_data(cid)["cost"]) * int(pow(2.0, constants[cid]))


func constant_maxed(cid: String) -> bool:
	var m: int = constant_data(cid)["max"]
	return m > 0 and constants[cid] >= m


func buy_constant(cid: String) -> bool:
	if constant_maxed(cid):
		return false
	var cost := constant_cost(cid)
	if singularity < cost:
		return false
	singularity -= cost
	constants[cid] += 1
	save_game()
	return true


# --- save / load ---

func _state_dict() -> Dictionary:
	return {
		"mass": mass,
		"light": light,
		"stardust": stardust,
		"counts": counts,
		"star_ignited": star_ignited,
		"star_mass": star_mass,
		"star_type": star_type,
		"solar_wind": solar_wind,
		"total_supernovae": total_supernovae,
		"constellations": constellations_owned,
		"singularity": singularity,
		"era_stardust": era_stardust,
		"total_collapses": total_collapses,
		"constants": constants,
		"chronicle": chronicle,
		"star_types_lit": star_types_lit,
		"peak_star_mass": peak_star_mass,
		"cosmetics": cosmetics,
		"achievements": achievements,
		"sfx_volume": sfx_volume,
		"music_volume": music_volume,
		"fullscreen": fullscreen,
		"orbit_speed": orbit_speed,
		"wonders": wonders,
		"tutorial_seen": tutorial_seen,
		"horizon_era": horizon_era,
		"time": Time.get_unix_time_from_system(),
	}


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_state_dict()))
	if OS.get_name() == "Web":
		call_deferred("_cloud_upload")


func _cloud_upload() -> void:
	await WavedashSDK.upload_remote_file(SAVE_PATH)


func _wavedash_boot() -> void:
	# Required by Wavedash: opts the game into platform features.
	WavedashSDK.init({"debug": OS.is_debug_build()})
	var connected := false
	var on_conn := func(_payload):
		connected = true
	WavedashSDK.backend_connected.connect(on_conn)
	var start := Time.get_ticks_msec()
	while not connected and Time.get_ticks_msec() - start < 2500:
		await get_tree().process_frame
	if WavedashSDK.backend_connected.is_connected(on_conn):
		WavedashSDK.backend_connected.disconnect(on_conn)
	if connected:
		var exists = await WavedashSDK.remote_file_exists(SAVE_PATH)
		if typeof(exists) == TYPE_DICTIONARY and exists.get("success", false) and exists.get("data"):
			await WavedashSDK.download_remote_file(SAVE_PATH)
	load_game()


func export_code() -> String:
	return Marshalls.utf8_to_base64(JSON.stringify(_state_dict()))


func import_code(code: String) -> bool:
	var json := Marshalls.base64_to_utf8(code.strip_edges())
	if json.is_empty():
		return false
	var data = JSON.parse_string(json)
	if typeof(data) != TYPE_DICTIONARY or not data.has("mass"):
		return false
	_apply_state(data)
	fresh_game = false
	offline_message = ""
	save_game()
	return true


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	fresh_game = false
	_apply_state(data)
	if not tutorial_seen:
		return
	# Offline progress at reduced efficiency, capped.
	var elapsed: float = clamp(Time.get_unix_time_from_system() - data.get("time", 0.0), 0.0, offline_cap_seconds())
	if elapsed > 30.0:
		var eff := offline_efficiency()
		offline_seconds = elapsed
		offline_mass = mass_rate() * elapsed * eff
		mass += offline_mass
		if star_ignited:
			offline_light = light_rate() * elapsed * eff
			light += offline_light
		offline_message = "Welcome back! +%s mass accreted while away." % fmt(offline_mass)


func _apply_state(data: Dictionary) -> void:
	mass = data.get("mass", 0.0)
	light = data.get("light", 0.0)
	stardust = int(data.get("stardust", 0))
	# One-time migration: saves from before the prestige rebalance could
	# hold runaway stardust totals. Clamp to a generous-but-sane amount.
	if stardust > 500:
		stardust = 500
	star_ignited = data.get("star_ignited", false)
	star_mass = data.get("star_mass", 0.0)
	star_type = data.get("star_type", "yellow")
	solar_wind = int(data.get("solar_wind", 0))
	total_supernovae = int(data.get("total_supernovae", 0))
	var saved_counts = data.get("counts", {})
	for g in GENERATORS:
		counts[g["id"]] = int(saved_counts.get(g["id"], 0))
	singularity = int(data.get("singularity", 0))
	era_stardust = minf(float(data.get("era_stardust", 0.0)), 100000.0)
	total_collapses = int(data.get("total_collapses", 0))
	var saved_constants = data.get("constants", {})
	for k in CONSTANTS:
		constants[k["id"]] = int(saved_constants.get(k["id"], 0))
	var saved_lit = data.get("star_types_lit", [])
	if saved_lit is Array:
		star_types_lit = saved_lit
	peak_star_mass = float(data.get("peak_star_mass", 0.0))
	var saved_cos = data.get("cosmetics", {})
	for k in cosmetics:
		cosmetics[k] = str(saved_cos.get(k, cosmetics[k]))
	# Note: cosmetics deliberately survive wipe_save — they're account-level.
	var saved_chron = data.get("chronicle", [])
	if saved_chron is Array:
		chronicle = saved_chron
	var saved_ach = data.get("achievements", {})
	for a in ACHIEVEMENTS:
		achievements[a["id"]] = bool(saved_ach.get(a["id"], false))
	sfx_volume = clampf(float(data.get("sfx_volume", 1.0)), 0.0, 1.0)
	music_volume = clampf(float(data.get("music_volume", 1.0)), 0.0, 1.0)
	fullscreen = bool(data.get("fullscreen", false))
	orbit_speed = clampf(float(data.get("orbit_speed", 1.0)), 0.0, 2.0)
	var saved_wonders = data.get("wonders", {})
	for w in WONDERS:
		wonders[w["id"]] = int(saved_wonders.get(w["id"], 0))
	var saved_const = data.get("constellations", {})
	for c in CONSTELLATIONS:
		var arr = saved_const.get(c["id"], [])
		for i in constellations_owned[c["id"]].size():
			if i < arr.size():
				constellations_owned[c["id"]][i] = bool(arr[i])
	if data.has("tutorial_seen"):
		tutorial_seen = bool(data["tutorial_seen"])
	else:
		# Older saves never stored this. Skip the intro if they've already played.
		tutorial_seen = total_structures() > 0 or total_supernovae > 0 or singularity > 0 or total_collapses > 0
	horizon_era = bool(data.get("horizon_era", false))


func apply_audio_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if sfx_volume <= 0.001:
		AudioServer.set_bus_volume_db(bus, -80.0)
	else:
		AudioServer.set_bus_volume_db(bus, linear_to_db(sfx_volume))


func reset_settings() -> void:
	# Audio/display preferences only — never progress or cosmetics.
	sfx_volume = 1.0
	music_volume = 1.0
	orbit_speed = 1.0
	fullscreen = false
	save_game()


func reset_cosmetics() -> void:
	# Back to the unadorned defaults: the first entry of every category.
	for group in COSMETICS:
		cosmetics[group["cat"]] = group["items"][0][0]
	save_game()


func wipe_save() -> void:
	# Full hard reset: everything, including both prestige layers.
	mass = 0.0
	light = 0.0
	stardust = 0
	star_ignited = false
	star_mass = 0.0
	star_type = "yellow"
	solar_wind = 0
	total_supernovae = 0
	singularity = 0
	era_stardust = 0.0
	total_collapses = 0
	offline_message = ""
	for g in GENERATORS:
		counts[g["id"]] = 0
	for c in CONSTELLATIONS:
		constellations_owned[c["id"]].fill(false)
	for k in CONSTANTS:
		constants[k["id"]] = 0
	for a in ACHIEVEMENTS:
		achievements[a["id"]] = false
	for w in WONDERS:
		wonders[w["id"]] = 0
	chronicle.clear()
	star_types_lit.clear()
	peak_star_mass = 0.0
	surge_time = 0.0
	buy_amount = 1
	fresh_game = true
	tutorial_seen = false
	offline_seconds = 0.0
	offline_mass = 0.0
	offline_light = 0.0
	horizon_era = false
	save_game()


func can_afford_any_constellation_node() -> bool:
	for c in CONSTELLATIONS:
		var i := next_constellation_node(c["id"])
		if i >= 0 and stardust >= int(c["costs"][i]):
			return true
	return false


# One line of guidance: what the player would most sensibly do next.
func objective() -> String:
	if horizon_era and not star_ignited:
		if mass < IGNITE_COST:
			return "The hole hungers. Gather mass, then ignite its disk (Star tab)."
		return "Ignite the accretion disk — the horizon pays until supernova."
	if total_structures() == 0:
		return "Your gravity is gathering mass. Buy your first Dust Cloud."
	if black_hole_gain() >= 1:
		return "The black hole awaits (Cosmos tab)."
	if not star_ignited:
		if can_afford_any_constellation_node():
			return "Spend stardust — draw constellations (✦, top of the sky)."
		if mass < IGNITE_COST:
			return "Gather %s mass to ignite a star." % fmt(IGNITE_COST)
		return "Ignite a star — choose its nature in the Star tab."
	if supernova_gain() >= 1:
		return "Your star is ready to die magnificently (Star tab)."
	if horizon_era:
		return "Feed the hole toward %s star mass — x2 production until supernova." % fmt(SUPERNOVA_MASS)
	return "Feed your star toward %s star mass." % fmt(SUPERNOVA_MASS)


# --- helpers ---

static func fmt_duration(sec: float) -> String:
	var s := int(sec)
	if s >= 3600:
		return "%d hours, %d minutes" % [s / 3600, (s % 3600) / 60]
	if s >= 60:
		return "%d minutes" % [s / 60]
	return "%d seconds" % s


static func fmt(n: float, pin_suffix := false) -> String:
	if n < 0.0:
		return "-" + fmt(-n, pin_suffix)
	const SUFFIXES := ["", "K", "M", "B", "T", "Qa", "Qi"]
	var i := 0
	while n >= 1000.0 and i < SUFFIXES.size() - 1:
		n /= 1000.0
		i += 1
	if i == 0:
		if n >= 100.0:
			return str(int(n))
		# Always one decimal below 100 so "8" / "8.0" cannot pop.
		return "%.1f" % n
	# Two decimals so "1.1K" / "1.10K" / "1.11K" cannot jump. Optional
	# figure-space pad keeps K/M/B in one column on the header counters:
	# "  1.00K" / " 10.00K" / "100.00K".
	var body := "%.2f" % n
	if body == "1000.00" and i < SUFFIXES.size() - 1:
		i += 1
		body = "1.00"
	if pin_suffix:
		const FIG := "\u2007"
		while body.length() < 6:
			body = FIG + body
	return body + SUFFIXES[i]
