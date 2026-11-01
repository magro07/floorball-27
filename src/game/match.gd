class_name Match
extends Node3D
## Eine Partie: verbindet Simulation, Figuren, Kamera, Ton und Wiederholung.

signal finished(result: Dictionary)
signal quit_requested

const FIXED_DT := 1.0 / 60.0
const REPLAY_SEC := 5.0
const REPLAY_RATE := 0.5
const REC_EVERY := 2

var cfg: Dictionary
var sim: MatchSim
var stage: ArenaStage
var hud: MatchHud
var cam: MatchCamera
var audio: MatchAudio
var visuals: Array[PlayerVisual] = []
var ball_mesh: MeshInstance3D
var ball_shadow: MeshInstance3D
var marker: Array[MeshInstance3D] = []
var meter: Array[Label3D] = []
var humans: Array[HumanController] = []
var acc := 0.0
var demo := false
var paused := false
var pause_box: Control
var pause_btns: Array[Button] = []
var tick_n := 0
var rec: Array = []
var replay_i := -1.0
var replay_cam := 0
var waiting_input := false
var goal_pending := false
var so_wait := 0.0
var end_shown := false

func _init(config: Dictionary, is_demo := false) -> void:
	cfg = config
	demo = is_demo

func _ready() -> void:
	sim = MatchSim.new(cfg)
	stage = ArenaStage.new()
	add_child(stage)
	_players()
	_ball()
	cam = MatchCamera.new(sim)
	add_child(cam)
	_markers()
	hud = MatchHud.new()
	add_child(hud)
	hud.setup(sim)
	sim.event.connect(_on_event)
	_humans()
	audio = MatchAudio.new(sim, stage)
	hud.show_banner("%s  –  %s" % [sim.teams[0].name, sim.teams[1].name], "%s, %s" % [sim.teams[0].get("arena", ""), sim.teams[0].city], 3.5)
	if not humans.is_empty():
		hud.set_hint("J Pass · K Schuss · L Lupfer · U Steilpass · Shift Sprint · Q Wechsel · Esc Pause")
		get_tree().create_timer(9.0).timeout.connect(func(): if is_instance_valid(hud): hud.set_hint(""))

func _kit_clash() -> bool:
	var a := Color(sim.teams[0].c1)
	var b := Color(sim.teams[1].c1)
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.45

func _players() -> void:
	var alt := _kit_clash()
	for p in sim.players:
		var v := PlayerVisual.new()
		add_child(v)
		v.setup(p, sim.teams[p.team], alt and p.team == 1)
		visuals.append(v)

func _ball() -> void:
	ball_mesh = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = SimBall.R * 1.7
	s.height = SimBall.R * 3.4
	s.radial_segments = 16
	s.rings = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#e6ff3c")
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = Color("#d8ff20")
	m.emission_energy_multiplier = 0.7
	s.material = m
	ball_mesh.mesh = s
	add_child(ball_mesh)
	ball_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	q.orientation = PlaneMesh.FACE_Y
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.4)
	q.material = sm
	ball_shadow.mesh = q
	add_child(ball_shadow)

func _markers() -> void:
	for i in 2:
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.52
		t.outer_radius = 0.6
		t.rings = 32
		t.ring_segments = 6
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("#ffc22e") if i == 0 else Color("#4fd2ff")
		t.material = m
		mi.mesh = t
		mi.scale.y = 0.2
		mi.visible = false
		add_child(mi)
		marker.append(mi)
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 48
		l.pixel_size = 0.012
		l.outline_size = 10
		l.visible = false
		add_child(l)
		meter.append(l)

func _humans() -> void:
	var pads := Input.get_connected_joypads()
	var want: Array = cfg.humans
	var n_h := int(want[0]) + int(want[1])
	var pad_i := 0
	for t in 2:
		if not want[t]:
			continue
		var keyboard := true
		var pad := -1
		if n_h == 2:
			if t == 1 or pads.size() >= 2:
				keyboard = t == 0 and pads.size() < 2
			if pads.size() > pad_i and not (t == 0 and pads.size() < 2):
				pad = pads[pad_i]
				pad_i += 1
		elif not pads.is_empty():
			pad = pads[0]
		var c := HumanController.new(sim, t, keyboard, pad)
		humans.append(c)
		sim.controllers.append(c)

# ---------------------------------------------------------------- Rahmen

func _process(dt: float) -> void:
	if paused:
		return
	if replay_i >= 0.0:
		_tick_replay(dt)
	else:
		acc = minf(acc + dt, 0.1)
		while acc >= FIXED_DT:
			acc -= FIXED_DT
			sim.tick(FIXED_DT)
			tick_n += 1
			if tick_n % REC_EVERY == 0:
				_record()
		_sync_visuals(dt)
		cam.follow(dt)
		_flow(dt)
	audio.update(dt)
	stage.set_screen("%s %d : %d %s" % [sim.teams[0].abbr, sim.score[0], sim.score[1], sim.teams[1].abbr])

func _sync_visuals(dt: float) -> void:
	for v in visuals:
		var p := v.sim_player
		v.visible = p.active
		if not p.active:
			continue
		v.pose_at(p.pos, p.facing)
		var want := v.desired_anim(sim.ball.owner == p)
		v.play(want[0], want[1])
		v.advance(dt)
	_ball_visual(sim.ball.pos)
	for i in 2:
		var on := i < humans.size() and humans[i].sel != null and humans[i].sel.active
		marker[i].visible = on
		meter[i].visible = false
		if on:
			var s := humans[i].sel
			marker[i].position = Vector3(s.pos.x, 0.015, s.pos.y)
			var c := humans[i].charge
			if c >= 0.0:
				meter[i].visible = true
				meter[i].position = Vector3(s.pos.x, 2.25, s.pos.y)
				var bars := clampi(int(c * 10.0), 0, 12)
				meter[i].text = "▮".repeat(bars) + "▯".repeat(12 - bars)
				meter[i].modulate = Color("#ff5a4a") if c > 1.0 else Color("#ffc22e")

func _ball_visual(p: Vector3) -> void:
	ball_mesh.position = p
	ball_shadow.position = Vector3(p.x, 0.012, p.z)
	var s := clampf(1.0 + p.y * 0.8, 1.0, 3.0)
	ball_shadow.scale = Vector3(s, 1, s)

func _flow(dt: float) -> void:
	if sim.phase == MatchSim.Phase.GOAL and goal_pending and sim.phase_t > 2.4:
		goal_pending = false
		_start_replay()
	if sim.so_pending:
		so_wait += dt
		if so_wait > 2.4:
			so_wait = 0.0
			sim.so_advance()
	if sim.phase == MatchSim.Phase.FULL_TIME and not end_shown:
		end_shown = true
		sim.hold = true
		get_tree().create_timer(3.0).timeout.connect(_show_end)
	if waiting_input and _any_confirm():
		waiting_input = false
		if sim.phase == MatchSim.Phase.FULL_TIME:
			_leave()
		else:
			hud.hide_stats()
			sim.hold = false

func _any_confirm() -> bool:
	if Input.is_action_just_pressed("ui_accept"):
		return true
	return demo

func _show_end() -> void:
	var w := sim.winner()
	var title := "UNENTSCHIEDEN" if w < 0 else "SIEG: %s" % String(sim.teams[w].name).to_upper()
	hud.show_stats(title, "Enter / A: Weiter")
	waiting_input = true
	audio.quiet()

func _leave() -> void:
	if demo:
		print("Partie beendet: ", sim.score, " Sieger ", sim.winner())
	audio.stop()
	finished.emit({"score": sim.score.duplicate(), "so": sim.so_score.duplicate(), "extra": sim.went_extra(), "winner": sim.winner(), "cfg": cfg})

# ---------------------------------------------------------------- Ereignisse

func _on_event(kind: String, d: Dictionary) -> void:
	match kind:
		"goal":
			var tm: Dictionary = sim.teams[d.team]
			var who: String = d.scorer.name_ if d.scorer != null else "Eigentor"
			var sub := "#%d %s" % [d.scorer.number, who] if d.scorer != null else who
			if d.own:
				sub = "Eigentor – %s" % who
			elif d.assist != null:
				sub += "   Vorlage: %s" % d.assist.name_
			hud.show_banner("TOR! %s" % String(tm.name).to_upper(), sub, 4.5)
			cam.kick()
			goal_pending = true
		"foul":
			var tm2: Dictionary = sim.teams[d.player.team]
			hud.show_banner("2 MINUTEN" if d.two_min else "FOUL", "#%d %s, %s" % [d.player.number, d.player.name_, tm2.name], 2.6)
		"period_end":
			var title := "ENDE %d. DRITTEL" % d.period
			if sim.overtime and d.period >= MatchSim.PERIODS:
				title = "UNENTSCHIEDEN – VERLÄNGERUNG"
			sim.hold = true
			hud.show_stats(title, "Enter / A: Weiter")
			waiting_input = true
		"period_start":
			hud.show_banner("VERLÄNGERUNG" if sim.overtime else "%d. DRITTEL" % d.period, "Golden Goal" if sim.overtime else "", 2.2)
		"shootout_start":
			hud.show_banner("PENALTYSCHIESSEN", "", 2.4)
		"shootout_next":
			hud.show_banner("%s" % sim.teams[d.team].name, "#%d %s tritt an" % [d.taker.number, d.taker.name_], 1.8)
		"shootout_result":
			hud.show_banner("TOR!" if d.scored else "VERGEBEN", "Stand %d : %d" % sim.so_score, 2.0)
		"penalty_over":
			hud.show_banner("WIEDER VOLLZÄHLIG", d.player.name_, 1.6)

# ---------------------------------------------------------------- Wiederholung

func _record() -> void:
	var f := {"b": sim.ball.pos, "p": PackedVector3Array(), "a": []}
	for v in visuals:
		var p := v.sim_player
		f.p.append(Vector3(p.pos.x, p.pos.y, p.facing))
		var want := v.desired_anim(sim.ball.owner == p)
		f.a.append([want[0], want[1], p.active])
	rec.append(f)
	var maxn := int(REPLAY_SEC * 60.0 / REC_EVERY) + 40
	if rec.size() > maxn:
		rec.pop_front()

func _start_replay() -> void:
	if rec.size() < 30:
		return
	sim.hold = true
	if demo:
		print("Wiederholung startet, Frames: ", rec.size())
	replay_i = float(maxi(0, rec.size() - int(4.2 * 30.0)))
	replay_cam = (replay_cam + 1) % 2
	hud.show_banner("WIEDERHOLUNG", "", 2.0)
	hud.set_hint("Enter / A: Überspringen")

func _tick_replay(dt: float) -> void:
	replay_i += dt * 30.0 * REPLAY_RATE
	if replay_i >= rec.size() - 1 or Input.is_action_just_pressed("ui_accept") or demo and replay_i >= rec.size() - 1:
		replay_i = -1.0
		sim.hold = false
		sim.phase_t = 2.3
		hud.set_hint("")
		rec.clear()
		return
	var f: Dictionary = rec[int(replay_i)]
	var g: Dictionary = rec[mini(int(replay_i) + 1, rec.size() - 1)]
	var t := replay_i - floorf(replay_i)
	for i in visuals.size():
		var v := visuals[i]
		var a: Vector3 = f.p[i]
		var b: Vector3 = g.p[i]
		var info: Array = f.a[i]
		v.visible = info[2]
		v.pose_at(Vector2(lerpf(a.x, b.x, t), lerpf(a.y, b.y, t)), lerp_angle(a.z, b.z, t))
		v.play(info[0], info[1])
		v.advance(dt * REPLAY_RATE)
	var bp: Vector3 = (f.b as Vector3).lerp(g.b, t)
	_ball_visual(bp)
	cam.replay(bp, signf(sim.ball.pos.x), replay_cam)

# ---------------------------------------------------------------- Pause

func _unhandled_input(e: InputEvent) -> void:
	var esc: bool = e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE
	var start: bool = e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START
	if esc or start:
		_toggle_pause()

func _toggle_pause() -> void:
	paused = not paused
	if paused:
		pause_box = ColorRect.new()
		pause_box.color = Color(0, 0.02, 0.05, 0.62)
		pause_box.set_anchors_preset(Control.PRESET_FULL_RECT)
		hud.add_child(pause_box)
		var cc := CenterContainer.new()
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		pause_box.add_child(cc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		vb.custom_minimum_size.x = 400
		cc.add_child(vb)
		var t := Label.new()
		t.text = "PAUSE"
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_font_size_override("font_size", 48)
		vb.add_child(t)
		pause_btns.clear()
		for pair: Array in [["Weiterspielen", _toggle_pause], ["Spiel aufgeben", _abort]]:
			var b := Button.new()
			b.text = pair[0]
			b.add_theme_font_size_override("font_size", 28)
			b.pressed.connect(pair[1])
			vb.add_child(b)
			pause_btns.append(b)
		pause_btns[0].grab_focus()
	elif pause_box != null:
		pause_box.queue_free()

func _abort() -> void:
	audio.stop()
	quit_requested.emit()
