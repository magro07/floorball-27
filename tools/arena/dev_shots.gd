extends Node
## Entwicklerhilfe für Standbilder und Messungen aus dem echten Spiel. Nur aktiv mit --dev=<ordner>.
## --set=camera:tief,quality:1,replays:0  --every=1.5  --goal=8  --save=8  --post=8  --quit=40
## --skip-intro  --bench=6  --penalty  --from=20  (Bilder erst ab Sekunde 20)
## --figstat: Gleichmäßigkeit der Figuren- und Ballbewegung je Bild, sinnvoll mit --fixed-fps 144 oder 50.

var dir := ""
var every := 0.0
var goal_at := -1.0
var save_at := -1.0
var post_at := -1.0
var quit_at := 0.0
var from_t := 0.0
var bench := 0.0
var eye := PackedFloat64Array()  ## Feste Kamera ex,ey,ez,tx,ty,tz,fov für Nahaufnahmen
var skip_intro := false
var penalty := false
var stat := false
var st_frames := 0
var st_off := 0
var st_edge := 0
var st_step := 0.0
var st_jerk := 0.0
var st_eye := 0.0
var st_dir := Vector3.ZERO
var st_rate := 0.0
var st_pos := Vector3.INF
var s3d := 0.0
var press_at := -1.0
var end_at := -1.0
var t := 0.0
var next_shot := 0.0
var n := 0
var play_t := 0.0
var scene := ""
var times := PackedFloat32Array()
var m: Match
var box_at := -1.0
var figstat := false
var fs_prev := {}  ## Figur oder Ball -> letzte dargestellte Lage
var fs_last := {}  ## -> letzter Schritt in Metern
var fs_sum := [0.0, 0.0]  ## Figuren, Ball: Summe der Schritte
var fs_jerk := [0.0, 0.0]  ## Summe der Schrittänderungen von Bild zu Bild
var fs_n := 0
var out_of_room := 0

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
		elif a.begins_with("--teams="):
			var ids := a.substr(8).split_floats(",")
			m.cfg = Game.make_match_cfg(int(ids[0]), int(ids[1]), [false, false], {"period_sec": 60.0})
		elif a.begins_with("--hall="):
			m.cfg["hall"] = a.substr(7)
		elif a.begins_with("--box="):
			box_at = float(a.substr(6))
		elif a.begins_with("--eye="):
			eye = a.substr(6).split_floats(",")
		elif a.begins_with("--bench="):
			bench = float(a.substr(8))
		elif a.begins_with("--win="):
			var wh := a.substr(6).split("x")
			get_window().mode = Window.MODE_WINDOWED
			get_window().size = Vector2i(int(wh[0]), int(wh[1]))
		elif a == "--skip-intro":
			skip_intro = true
		elif a.begins_with("--s3d="):
			s3d = float(a.substr(6))
		elif a.begins_with("--press="):
			press_at = float(a.substr(8))
		elif a.begins_with("--end="):
			end_at = float(a.substr(6))
		elif a == "--camstat":
			stat = true
		elif a == "--figstat":
			figstat = true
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

func _box_info(q: SimPlayer) -> void:
	await get_tree().process_frame
	if m.stage.box_figures.has(q):
		print("dev: Strafbank ", q.name_, " bei ", m.stage.box_figures[q].position)

## Zählt Bilder, in denen die Kamera außerhalb des Raums steht: Dann sähe sie durch eine Wand.
func _room_check() -> void:
	var h: Dictionary = m.stage.hall
	var e: Vector3 = m.cam.global_position
	var r: Dictionary = h.room
	var bowl: bool = h.get("bowl", false)
	var hx: float = 37.5 if bowl else float(h.hx)
	var over: float = float(h.ceil) if h.roof == "flach" or h.roof == "binder" else float(r.eave)
	if absf(e.x) > hx or e.z < float(r.z0) or e.z > float(r.z1) or e.y > (20.0 if bowl else maxf(over, float(h.ceil))):
		out_of_room += 1
		if out_of_room == 1:
			print("dev: Kamera außerhalb des Raums ", e,)

func _process(dt: float) -> void:
	if m.director == null:
		return
	t += dt
	if stat:
		_camstat(dt)
	if figstat:
		_figstat()
	if m.sim.phase == MatchSim.Phase.PLAY:
		play_t += dt
	_room_check()
	if box_at >= 0.0 and play_t > box_at and m.sim.phase == MatchSim.Phase.PLAY:
		box_at = -1.0
		for i in [2, 9, 10]:
			var q: SimPlayer = m.sim.players[i]
			if not q.is_keeper():
				q.penalty_left = 90.0
				q.active = false
				print("dev: Strafe ", q.name_, " Team ", q.team)
				call_deferred("_box_info", q)
	if end_at >= 0.0 and t > end_at:
		end_at = -1.0
		m.sim.clock = 0.2
	if goal_at >= 0.0 and play_t > goal_at and m.sim.phase == MatchSim.Phase.PLAY:
		goal_at = play_t + 3.0 if m.sim.score[0] + m.sim.score[1] == 0 else -1.0
		_shoot(0.62)
	if save_at >= 0.0 and play_t > save_at and m.sim.phase == MatchSim.Phase.PLAY:
		save_at = -1.0
		_shoot(0.0, 11.0)
	if post_at >= 0.0 and play_t > post_at and m.sim.phase == MatchSim.Phase.PLAY:
		post_at = -1.0
		_shoot(0.86)
		# Pfostentreffer lassen sich nicht zuverlässig schießen, darum direkt vormerken.
		m.director._note_post()
		m.director.note["at"] = m.sim.time + 0.7
	# Überspringen prüfen: Die Bestätigung löst in jeder Szene ab Sekunde press_at einmal aus.
	if press_at >= 0.0 and t > press_at and m.director.skip_to.is_valid() and not m.overlay.busy:
		press_at = -1.0
		m.demo = false
		var ev := InputEventAction.new()
		ev.action = "ui_accept"
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
		var up := InputEventAction.new()
		up.action = "ui_accept"
		Input.parse_input_event(up)
		await get_tree().process_frame
		m.demo = true
	if eye.size() == 7:
		m.cam.aim(Vector3(eye[0], eye[1], eye[2]), Vector3(eye[3], eye[4], eye[5]), eye[6], 0.1)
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
	if s3d > 0.0:
		get_viewport().scaling_3d_scale = s3d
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
		print("dev: Bilder außerhalb des Raums ", out_of_room)
		get_tree().quit()

## Kameraführung im Live-Bild: Ball im Bild, größter Drehschritt und Ruck je Bild. Schnitte zählen nicht.
func _camstat(dt: float) -> void:
	var live: bool = m.director.scene == "live" and not m.director.bully and m.sim.phase == MatchSim.Phase.PLAY
	var cam: MatchCamera = m.cam
	var d := -cam.global_transform.basis.z
	var p := cam.global_position
	if live and st_pos != Vector3.INF and dt > 0.0:
		st_frames += 1
		var s := cam._ball_screen()
		var e := maxf(absf(s.x), absf(s.y))
		if e > 1.0:
			st_off += 1
		if e > 0.92:
			st_edge += 1
		var rate := rad_to_deg(st_dir.angle_to(d)) / dt
		st_step = maxf(st_step, rate)
		st_jerk = maxf(st_jerk, absf(rate - st_rate))
		st_rate = rate
		st_eye = maxf(st_eye, st_pos.distance_to(p) / dt)
	st_dir = d
	st_pos = p if live else Vector3.INF

## Ruck der Darstellung: Wie stark schwankt der Weg von Bild zu Bild bei gleichmäßigem Lauf?
## Ohne Zwischenstände springt eine Figur bei 144 Bildern abwechselnd null und einen ganzen Takt weit.
func _figstat() -> void:
	var live: bool = m.director.scene == "live" and m.sim.phase == MatchSim.Phase.PLAY and not m.replay.running
	if not live:
		fs_prev.clear()
		return
	fs_n += 1
	for v: PlayerVisual in m.visuals:
		if v.visible and v.sim_player.vel.length() > 2.5 and v.sim_player.active:
			_fs_step(v, v.position, 0)
		else:
			fs_prev.erase(v)
	if m.sim.ball.owner == null and m.sim.ball.speed2d() > 3.0:
		_fs_step(m.ball, m.ball.shown, 1)
	else:
		fs_prev.erase(m.ball)

func _fs_step(key: Object, at: Vector3, k: int) -> void:
	if fs_prev.has(key):
		var step: float = (at - fs_prev[key]).length()
		if fs_last.has(key) and step < 1.0:
			fs_jerk[k] += absf(step - float(fs_last[key]))
			fs_sum[k] += step
		fs_last[key] = step
	fs_prev[key] = at

func _exit_tree() -> void:
	if figstat:
		print("FIGSTAT bilder=", fs_n, " ruck_figuren=", snappedf(fs_jerk[0] / maxf(fs_sum[0], 0.001), 0.001),
			" ruck_ball=", snappedf(fs_jerk[1] / maxf(fs_sum[1], 0.001), 0.001))
	if stat:
		print("CAMSTAT mode=", Game.settings.get("camera", "tv"), " frames=", st_frames, " ball_off=", st_off, " ball_rand=", st_edge,
			" max_grad_s=", snappedf(st_step, 0.1), " max_ruck_grad_s_je_bild=", snappedf(st_jerk, 0.1), " max_augpunkt_m_s=", snappedf(st_eye, 0.1), " tore=", m.sim.score)

func _report(tot: float) -> void:
	var s := times.duplicate()
	s.sort()
	var low := s[int(s.size() * 0.99)]
	print("BENCH quality=", Game.settings.get("quality", 2), " camera=", Game.settings.get("camera", "tv"), " frames=", s.size(),
		" avg_fps=", snappedf(s.size() / tot, 0.1), " p99_ms=", snappedf(low * 1000.0, 0.1), " max_ms=", snappedf(s[s.size() - 1] * 1000.0, 0.1),
		" size=", get_viewport().size, " real=", DisplayServer.window_get_size(), " scale3d=", get_viewport().scaling_3d_scale, " gpu=", RenderingServer.get_video_adapter_name(),
		" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

## Schuss aufs Tor des Teams 1. z bestimmt die Lage: 0 mittig, 0.62 Ecke, 0.82 Pfosten.
func _shoot(z: float, speed := 24.0) -> void:
	var sim := m.sim
	print("dev: shoot z=", z, " t=", sim.time, " phase=", sim.phase)
	if not sim.event.is_connected(_log_event):
		sim.event.connect(_log_event)
	var side := sim.attack_side(0)
	var b := sim.ball
	var p: SimPlayer = sim.roster[0][SimPlayer.Role.C]
	b.owner = null
	b.last_touch = p
	b.shot_by = p
	b.pass_to = null
	b.pos = Vector3(side * 12.0, 0.15, z * 0.3)
	var to := Vector3(side * Rink.GOAL_X, 0.28, z)
	b.vel = (to - b.pos).normalized() * speed
	sim.event.emit("shot", {"player": p, "power": 0.9, "slap": false})

func _log_event(kind: String, d: Dictionary) -> void:
	if kind in ["save", "shot", "goal", "set_piece"] or (kind == "bounce" and d.kind == "post"):
		print("dev: ", kind, " t=", snappedf(m.sim.time, 0.01), " caught=", d.get("caught", ""), " str=", d.get("strength", ""), " power=", d.get("power", ""))
