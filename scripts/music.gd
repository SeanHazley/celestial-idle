extends Node
# Autoloaded as "Music". A six-track ambient soundtrack, played as a
# shuffled queue with long crossfades between tracks — two players
# alternate, one fading out while the next fades in.

const FADE := 8.0
const TRACKS := [
	"res://audio/ambient_loop.wav",  # Stellar Nursery
	"res://audio/ambient_02.wav",    # Drifting Light
	"res://audio/ambient_03.wav",    # Deep Field
	"res://audio/ambient_04.wav",    # Perihelion
	"res://audio/ambient_05.wav",    # Ashes of Suns
	"res://audio/ambient_06.wav",    # Ancient Orbits
]

var players: Array = []
var streams: Array = []
var queue: Array = []
var last_track := -1
var active := 0
var fading := false
var fade_t := 0.0


func _ready() -> void:
	for i in 2:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	for path in TRACKS:
		var s = load(path)
		if s != null:
			streams.append(s)
	if streams.is_empty():
		set_process(false)
		return
	_start_next(players[active])
	apply_volume()


func _refill_queue() -> void:
	queue.clear()
	for i in streams.size():
		queue.append(i)
	queue.shuffle()
	# Never repeat the track that just played back-to-back.
	if queue.size() > 1 and queue[0] == last_track:
		queue.append(queue.pop_front())


func _start_next(p: AudioStreamPlayer) -> void:
	if queue.is_empty():
		_refill_queue()
	last_track = queue.pop_front()
	p.stream = streams[last_track]
	p.play()


func _process(delta: float) -> void:
	if fading:
		fade_t += delta
		var k: float = clamp(fade_t / FADE, 0.0, 1.0)
		_set_vol(players[1 - active], 1.0 - k)
		_set_vol(players[active], k)
		if k >= 1.0:
			players[1 - active].stop()
			fading = false
			_set_vol(players[active], 1.0)
		return
	var cur: AudioStreamPlayer = players[active]
	if cur.playing and cur.stream != null:
		var remain: float = cur.stream.get_length() - cur.get_playback_position()
		if remain <= FADE:
			active = 1 - active
			_set_vol(players[active], 0.0)
			_start_next(players[active])
			fading = true
			fade_t = 0.0
	elif not cur.playing:
		# Safety net: if playback somehow stopped, move on.
		_start_next(cur)
		_set_vol(cur, 1.0)


func _set_vol(p: AudioStreamPlayer, fade_mult: float) -> void:
	var v: float = Game.music_volume * fade_mult
	p.volume_db = -80.0 if v <= 0.001 else linear_to_db(v) - 6.0


func apply_volume() -> void:
	if not fading:
		_set_vol(players[active], 1.0)
