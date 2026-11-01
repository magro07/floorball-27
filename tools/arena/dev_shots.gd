extends Node
## Entwicklerhilfe für Standbilder und Messungen aus dem echten Spiel. Nur aktiv mit --dev=<ordner>.
## --set=camera:tief,quality:1,replays:0  --every=1.5  --goal=8  --save=8  --post=8  --quit=40
## --skip-intro  --bench=6  --penalty  --from=20  (Bilder erst ab Sekunde 20)

var dir := ""
var every := 0.0
var goal_at := -1.0
var save_at := -1.0
var post_at := -1.0
var quit_at := 0.0
var from_t := 0.0
var bench := 0.0
var skip_intro := false
var penalty := false
var t := 0.0
var next_shot := 0.0
var n := 0
var play_t := 0.0
var scene := ""
var times := PackedFloat32Array()
var m: Match

func _enter_tree() -> void:
	m = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev="):
			dir = a.substr(6)
		elif a.begins_with("--every="):
			every = float(a.substr(8))
		elif a.begins_with("--goal="):
			goal_at = float(a.substr(7))
		elif a.begins_with("--save="):
			save_at = float(a.substr(7))
		elif a.begins_with("--post="):
			post_at = float(a.substr(7))
		elif a.begins_with("--quit="):
			quit_at = float(a.substr(7))
		elif a.begins_with("--from="):
			from_t = float(a.substr(7))
		elif a.begins_with("--bench="):
			bench = float(a.substr(8))
		elif a == "--skip-intro":
			skip_intro = true
		elif a == "--penalty":
			penalty = true
		elif a.begins_with("--set="):
			for pair in a.substr(6).split(","):
				var kv := pair.split(":")
				var v: Variant = kv[1]
				if kv[1].is_valid_int():
					v = int(kv[1])
				Game.settings[kv[0]] = v
	if skip_intro or bench > 0.0:
		m.cfg["intro"] = false
	if penalty:
		m.cfg["shootout_only"] = true
	if bench > 0.0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(dir)

func _process(dt: float) -> void:
	if m.director == null:
		return
	t += dt
	if m.sim.phase == MatchSim.Phase.PLAY:
		play_t += dt
	if goal_at >= 0.0 and play_t > goal_at and m.sim.phase == MatchSim.Phase.PLAY:
		goal_at = play_t + 3.0 if m.sim.score[0] + m.sim.score[1] == 0 else -1.0
		_shoot(0.62)
	if save_at >= 0.0 and play_t > save_at and m.sim.phase == MatchSim.Phase.PLAY:
		save_at = -1.0
		_shoot(0.0)
	if post_at >= 0.0 and play_t > post_at and m.sim.phase == MatchSim.Phase.PLAY:
		post_at = -1.0
		_shoot(0.82)
	var s := m.director.scene
	if every > 0.0 and t >= from_t and (t >= next_shot or s != scene):
		next_shot = t + every
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			n += 1
			var path := "%s/%03d_%s.png" % [dir, n, s]
			img.save_png(path)
			print("shot ", path, " t=", snappedf(t, 0.1), " cam=", m.cam.global_position.snappedf(0.1), " fov=", snappedf(m.cam.fov, 0.1), " ball=", m.ball.shown.snappedf(0.1))
	scene = s
	if bench > 0.0 and t > 3.0:
		times.append(dt)
		if times.size() % 60 == 0:
			var tot := 0.0
			for x in times:
				tot += x
			if tot >= bench:
				_report(tot)
				get_tree().quit()
	if quit_at > 0.0 and t > quit_at:
		get_tree().quit()

func _report(tot: float) -> void:
	var s := times.duplicate()
	s.sort()
	var low := s[int(s.size() * 0.99)]
	print("BENCH quality=", Game.settings.get("quality", 2), " camera=", Game.settings.get("camera", "tv"), " frames=", s.size(),
		" avg_fps=", snappedf(s.size() / tot, 0.1), " p99_ms=", snappedf(low * 1000.0, 0.1), " max_ms=", snappedf(s[s.size() - 1] * 1000.0, 0.1),
		" size=", get_viewport().get_visible_rect().size, " real=", DisplayServer.window_get_size(), " gpu=", RenderingServer.get_video_adapter_name(),
		" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

## Schuss aufs Tor des Teams 1. z bestimmt die Lage: 0 mittig, 0.62 Ecke, 0.82 Pfosten.
func _shoot(z: float) -> void:
	var sim := m.sim
	var side := sim.attack_side(0)
	var b := sim.ball
	var p: SimPlayer = sim.roster[0][SimPlayer.Role.C]
	b.owner = null
	b.last_touch = p
	b.shot_by = p
	b.pass_to = null
	b.pos = Vector3(side * 12.0, 0.15, z * 0.3)
	var to := Vector3(side * Rink.GOAL_X, 0.28, z)
	b.vel = (to - b.pos).normalized() * 24.0
	sim.event.emit("shot", {"player": p, "power": 0.9, "slap": false})
