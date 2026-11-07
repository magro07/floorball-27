class_name Match
extends Node3D
## Eine Partie: verbindet Simulation, Figuren, Ball, Halle, Kamera, Ton und Regie.
## Abläufe rund ums Spiel stehen in MatchDirector, die Wiederholung in MatchReplay.

signal finished(result: Dictionary)
signal quit_requested

const FIXED_DT := 1.0 / 60.0
const REC_EVERY := 2
## Weiter springt in einem Takt niemand: Dann wurde versetzt (Bully, Standard), nicht gelaufen.
const SNAP_PLAYER := 1.2
const SNAP_BALL := 2.5

var cfg: Dictionary
var sim: MatchSim
var stage: ArenaStage
var hud: MatchHud
var cam: MatchCamera
var audio: MatchAudio
var overlay: MatchOverlay
var director: MatchDirector
var replay: MatchReplay
var ball: BallVisual
var shadows: ContactShadows
var refs: MatchRefs
var visuals: Array[PlayerVisual] = []
var marker: Array[MeshInstance3D] = []
var meter: Array[Label3D] = []
var aim_goal: Array[MeshInstance3D] = []  ## Zielkreuz am Tor beim Aufladen eines Schusses
var aim_pass: Array[MeshInstance3D] = []  ## Ring unter dem Mitspieler, der den Pass bekäme
var humans: Array[HumanController] = []
var acc := 0.0
var demo := false
var paused := false
var pause_box: Control
var pause_btns: Array[Button] = []
var tick_n := 0
var waiting_input := false
var so_wait := 0.0
var end_shown := false
var blade_w := 0.0
## Darstellung zwischen zwei Simulationstakten: Stand vor dem letzten Takt und Anteil bis zum nächsten.
## Ohne das ruckeln Figuren und Ball auf Bildschirmen mit mehr oder weniger als 60 Bildern je Sekunde.
var prev_pos := PackedVector3Array()  ## x, z, Blickwinkel je Spieler
var prev_ball := Vector3.ZERO
var alpha := 1.0

func _init(config: Dictionary, is_demo := false) -> void:
	cfg = config
	demo = is_demo

func _ready() -> void:
	_dev_tools()
	sim = MatchSim.new(cfg)
	stage = ArenaStage.new()
	stage.hall_id = ArenaStage.pick_hall(cfg, sim.teams[0])
	stage.home = sim.teams[0]
	stage.away = sim.teams[1]
	stage.kit_alt = _kit_clash()
	add_child(stage)
	_players()
	shadows = ContactShadows.new()
	add_child(shadows)
	shadows.setup(visuals.size())
	refs = MatchRefs.new()
	add_child(refs)
	refs.setup(sim)
	cam = MatchCamera.new(sim, stage.hall)
	add_child(cam)
	ball = BallVisual.new()
	add_child(ball)
	_markers()
	hud = MatchHud.new()
	add_child(hud)
	hud.setup(sim)
	overlay = MatchOverlay.new()
	add_child(overlay)
	overlay.set_colors(Color(sim.teams[0].c1), Color(sim.teams[0].c2))
	sim.event.connect(_on_event)
	_humans()
	cam.human_team = humans[0].team if humans.size() == 1 else -1
	audio = MatchAudio.new(sim, stage)
	replay = MatchReplay.new(self)
	director = MatchDirector.new(self)
	director.begin()

func _dev_tools() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev="):
			var d: Node = load("res://tools/arena/dev_shots.gd").new()
			add_child(d)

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

func index_of(p: SimPlayer) -> int:
	return sim.players.find(p)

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
		var col := Color("#ffc22e") if i == 0 else Color("#4fd2ff")
		aim_goal.append(_aim_mesh(0.13, 0.17, col, true))
		aim_pass.append(_aim_mesh(0.42, 0.48, Color(col, 0.55), false))

## Zielanzeige: dünner Ring, ohne Tiefentest, damit Tornetz und Figuren ihn nicht verdecken.
func _aim_mesh(inner: float, outer: float, col: Color, upright: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 32
	t.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = upright
	mat.render_priority = 1
	t.material = mat
	mi.mesh = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if upright:
		mi.rotation.z = PI / 2.0  # Ring steht in der Torebene
	else:
		mi.scale.y = 0.2
	mi.visible = false
	add_child(mi)
	return mi

func hide_markers() -> void:
	for i in 2:
		marker[i].visible = false
		meter[i].visible = false
		aim_goal[i].visible = false
		aim_pass[i].visible = false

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

## Hinweise zum Spielbeginn, nach dem Einlauf.
func kickoff_notes() -> void:
	if not humans.is_empty():
		hud.set_hint("J Pass · K Schuss · L Lupfer · U Steilpass · Shift Sprint · Q Wechsel · Esc Pause")
		get_tree().create_timer(9.0).timeout.connect(func(): if is_instance_valid(hud): hud.set_hint(""))

## Überbrückt unter einer Blende den Weg zur Aufstellung, die Regie zeigt danach sofort den Bully.
func fast_setup() -> void:
	if sim.phase == MatchSim.Phase.GOAL:
		sim.phase_t = 3.0
	var n := 0
	while sim.phase in [MatchSim.Phase.GOAL, MatchSim.Phase.SETUP] and n < 400:
		sim.tick(FIXED_DT)
		n += 1
	alpha = 1.0
	_sync_figures(0.0)

# ---------------------------------------------------------------- Rahmen

func _process(dt: float) -> void:
	if paused:
		return
	if director.sim_running():
		_step_sim(dt)
	else:
		alpha = 1.0
	if director.live_figures():
		_sync_figures(dt)
	if not replay.running:
		ball.show_at(_ball_anchor(dt), dt, cam, sim.ball.spin)
		for t in 2:
			var ki := index_of(sim.keeper(t))
			if ki >= 0 and visuals[ki].get("keeper_ball") != null:
				visuals[ki].set("keeper_ball", ball.shown)
	director.update(dt)
	shadows.update(visuals)
	refs.visible = not replay.running
	refs.update(dt, director.sim_running())
	_flow(dt)
	audio.update(dt)
	_show_board()

func _step_sim(dt: float) -> void:
	acc = minf(acc + dt, 0.1)
	while acc >= FIXED_DT:
		acc -= FIXED_DT
		_remember()
		sim.tick(FIXED_DT)
		tick_n += 1
		if tick_n % REC_EVERY == 0:
			replay.record()
	alpha = clampf(acc / FIXED_DT, 0.0, 1.0)

## Stand vor dem Takt merken, damit das Bild zwischen den Takten weich weiterläuft.
func _remember() -> void:
	var n := sim.players.size()
	if prev_pos.size() != n:
		prev_pos.resize(n)
	for i in n:
		var p := sim.players[i]
		prev_pos[i] = Vector3(p.pos.x, p.pos.y, p.facing)
	prev_ball = sim.ball.pos

## Dargestellte Lage eines Spielers: zwischen letztem und aktuellem Takt.
func shown_pos(i: int) -> Vector3:
	var p := sim.players[i]
	var now := Vector3(p.pos.x, p.pos.y, p.facing)
	if alpha >= 1.0 or i >= prev_pos.size():
		return now
	var a := prev_pos[i]
	if Vector2(a.x, a.y).distance_to(p.pos) > SNAP_PLAYER:
		return now
	return Vector3(lerpf(a.x, now.x, alpha), lerpf(a.y, now.y, alpha), lerp_angle(a.z, now.z, alpha))

func _shown_ball() -> Vector3:
	var b := sim.ball.pos
	if alpha >= 1.0 or prev_ball.distance_to(b) > SNAP_BALL:
		return b
	return prev_ball.lerp(b, alpha)

func _show_board() -> void:
	var c := sim.game_clock()
	stage.board.show_state(sim.teams[0].abbr, sim.teams[1].abbr, sim.score[0], sim.score[1], "%02d:%02d" % [int(c) / 60, int(c) % 60], str(sim.period))

func _sync_figures(dt: float) -> void:
	for i in visuals.size():
		var v := visuals[i]
		var p := v.sim_player
		v.visible = p.active or p.boxed
		if not v.visible:
			continue
		var at := shown_pos(i)
		v.pose_at(Vector2(at.x, at.y), at.z)
		var want := v.desired_anim(sim.ball.owner == p)
		v.play(want[0], want[1])
		v.advance(dt)
	stage.sync_penalty(visuals)
	for i in 2:
		var on := i < humans.size() and humans[i].sel != null and humans[i].sel.active
		marker[i].visible = on
		meter[i].visible = false
		if on:
			var s := humans[i].sel
			var si := index_of(s)
			var sp := shown_pos(si) if si >= 0 else Vector3(s.pos.x, s.pos.y, 0.0)
			marker[i].position = Vector3(sp.x, 0.015, sp.y)
			var c := humans[i].charge
			if c >= 0.0:
				meter[i].visible = true
				meter[i].position = Vector3(sp.x, 2.25, sp.y)
				var bars := clampi(int(c * 10.0), 0, 12)
				meter[i].text = "▮".repeat(bars) + "▯".repeat(12 - bars)
				meter[i].modulate = Color("#ff5a4a") if c > 1.0 else Color("#ffc22e")
		_show_aim(i, on)

func _show_aim(i: int, on: bool) -> void:
	aim_goal[i].visible = false
	aim_pass[i].visible = false
	if not on or replay.running:
		return
	var h := humans[i]
	var t := h.aim_shot()
	if t != Vector3.INF:
		# Etwas vor der Torlinie, Höhe aus der Aufladung; überladen steigt das Kreuz über die Latte.
		var side := signf(t.x)
		aim_goal[i].position = Vector3(t.x - side * 0.05, minf(t.y, Rink.GOAL_H + 0.6), t.z)
		var over := t.y > Rink.GOAL_H
		(aim_goal[i].mesh as TorusMesh).material.albedo_color.a = 0.45 if over else 0.95
		aim_goal[i].visible = true
	var r := h.aim_receiver()
	if r != null and r.active:
		var ri := index_of(r)
		var rp := shown_pos(ri) if ri >= 0 else Vector3(r.pos.x, r.pos.y, 0.0)
		aim_pass[i].position = Vector3(rp.x, 0.02, rp.y)
		aim_pass[i].visible = true

## Ballbezug an der Schaufel: Hält ein Feldspieler den Ball, liefert seine Figur den Punkt am Schläger
## (PlayerVisual.blade_anchor(sim_pos) -> Vector3, Figuren-Session). Fehlt die Funktion, gilt die Simulation.
func _ball_anchor(dt: float) -> Vector3:
	var b := sim.ball
	var o := b.owner
	var p := _shown_ball()
	var want := 0.0
	var a := p
	if o != null:
		var v := visuals[index_of(o)]
		var fn := "glove_anchor" if o.is_keeper() else "blade_anchor"
		if v.has_method(fn):
			a = v.call(fn, p)
			want = 1.0
	blade_w = move_toward(blade_w, want, dt * 12.0)
	return p.lerp(a, blade_w)

func _flow(dt: float) -> void:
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
	refs.on_event(kind, d)
	director.on_event(kind, d)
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
		"penalty":
			var off: SimPlayer = d.offender
			hud.show_banner(String(d.art_text).to_upper(), "#%d %s, %s" % [off.number, off.name_, sim.teams[off.team].name], 2.6)
		"foul":
			var tm2: Dictionary = sim.teams[d.player.team]
			hud.show_banner(String(d.get("art_text", "2 MINUTEN")).to_upper() if d.two_min else "FOUL", "#%d %s, %s" % [d.player.number, d.player.name_, tm2.name], 2.6)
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
			if not d.get("bench", false):
				hud.show_banner("WIEDER VOLLZÄHLIG", d.player.name_, 1.6)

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
