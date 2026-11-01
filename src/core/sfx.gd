extends Node
## Tonausgabe. Autoload "Sfx". Varianten name_1, name_2 … werden zufällig gewählt.

const POOL_SIZE := 14

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}
var _cooldown := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "Game"
		add_child(p)
		_pool.append(p)

func _load(name_: String) -> Array:
	if _streams.has(name_):
		return _streams[name_]
	var found: Array = []
	var single := "res://assets/audio/%s.ogg" % name_
	if ResourceLoader.exists(single):
		found.append(load(single))
	for i in range(1, 6):
		var path := "res://assets/audio/%s_%d.ogg" % [name_, i]
		if ResourceLoader.exists(path):
			found.append(load(path))
	_streams[name_] = found
	return found

func play(name_: String, volume_db := 0.0, pitch_var := 0.05, min_gap := 0.03) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cooldown.get(name_, -10.0)) < min_gap:
		return
	_cooldown[name_] = now
	var list := _load(name_)
	if list.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = list[randi() % list.size()]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Startet oder blendet eine Schleife über einen Bus.
func loop(name_: String, bus := "Crowd", volume_db := 0.0) -> void:
	if not _loops.has(name_):
		var list := _load(name_)
		if list.is_empty():
			return
		var p := AudioStreamPlayer.new()
		p.bus = bus
		var s: AudioStream = list[0]
		if s is AudioStreamOggVorbis:
			s.loop = true
		p.stream = s
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_loops[name_] = p
	fade(name_, volume_db, 0.8)

func fade(name_: String, volume_db: float, time := 0.6) -> void:
	if not _loops.has(name_):
		return
	var p: AudioStreamPlayer = _loops[name_]
	var tw := create_tween()
	tw.tween_property(p, "volume_db", volume_db, time)

func stop_loop(name_: String, time := 0.8) -> void:
	if not _loops.has(name_):
		return
	var p: AudioStreamPlayer = _loops[name_]
	_loops.erase(name_)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, time)
	tw.tween_callback(p.queue_free)
