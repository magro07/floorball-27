class_name MatchDirector
extends RefCounted
## Regie einer Partie: entscheidet, was die Kamera zeigt und wann die Simulation pausiert.
## Abläufe sind Folgen von Einstellungen (Beats); jeder Ablauf ist überspringbar.

const SKIP_HINT := "Enter / A: Überspringen"
const QUICK_COOL := 22.0     ## Mindestabstand zwischen kurzen Wiederholungen in Sekunden
const NOTE_MAX_AGE := 9.0    ## So lange wartet eine Parade auf die nächste Unterbrechung

var m: Match
var sim: MatchSim
var cam: MatchCamera
var overlay: MatchOverlay
var replay: MatchReplay

var beats: Array = []
var beat_i := -1
var beat_t := 0.0
var seq_end := Callable()
var skip_to := Callable()
var in_wipe := false
var sim_on := true
var live_fig := true
var choreo: FigureChoreo
var bully := false
var bully_t := 0.0
var hold_shot := Callable()
var orbit_t := 0.0
var last_shot := {"t": -99.0, "power": 0.0}
var note := {}
var cool := QUICK_COOL   ## Direkt nach dem Anpfiff keine kurze Wiederholung
var goal_key := 0
var goal_side := 1.0
var goal_team := 0
var goal_count := 0
var hero := -1
var eye_s := MatchCamera.Spring.new()
var look_s := MatchCamera.Spring.new()
var scene := "live"          ## Name der laufenden Szene, nur für Prüfwerkzeuge

func _init(match_node: Match) -> void:
	m = match_node
	sim = m.sim
	cam = m.cam
	overlay = m.overlay
	replay = m.replay

func sim_running() -> bool:
	return sim_on

func live_figures() -> bool:
	return live_fig

func replays_on() -> bool:
	return bool(Game.settings.get("replays", true))

## Start nach dem Aufbau der Partie.
func begin() -> void:
	if sim.free_play or sim.so_only or not m.cfg.get("intro", true):
		cam.snap()
		m.kickoff_notes()
		return
	_intro()

# ---------------------------------------------------------------- Rahmen

func update(dt: float) -> void:
	cool = maxf(0.0, cool - dt)
	if choreo != null and not replay.running:
		choreo.update(dt)
	if in_wipe:
		return
	if replay.running:
		_skip_check()
		if replay.running and not in_wipe:
			replay.tick(dt)
		return
	if beat_i >= 0:
		beat_t += dt
		var b: Dictionary = beats[beat_i]
		(b.cam as Callable).call(clampf(beat_t / float(b.len), 0.0, 1.0), dt)
		_skip_check()
		if beat_i >= 0 and beat_t >= float(b.len):
			_next_beat()
		return
	_live(dt)

func _live(dt: float) -> void:
	if sim.phase == MatchSim.Phase.FACEOFF:
		if not bully:
			bully = true
			bully_t = 0.0
			scene = "bully"
			overlay.crossfade(0.22)
		bully_t += dt
		_shot_bully()
		return
	if bully:
		bully = false
		scene = "live"
		cam.snap()
	if hold_shot.is_valid():
		hold_shot.call(dt)
		return
	cam.follow(dt)
	_check_note()

func _skip_check() -> void:
	if m.demo or overlay.busy or not skip_to.is_valid():
		return
	if Input.is_action_just_pressed("ui_accept"):
		var target := skip_to
		beats = []
		beat_i = -1
		seq_end = Callable()
		skip_to = Callable()
		replay.stop()
		overlay.set_hint("")
		_wipe(target)

func _run(list: Array, done: Callable, skip: Callable) -> void:
	beats = list
	beat_i = -1
	seq_end = done
	skip_to = skip
	overlay.set_hint(SKIP_HINT)
	_next_beat()

func _next_beat() -> void:
	beat_i += 1
	if beat_i >= beats.size():
		beats = []
		beat_i = -1
		var cb := seq_end
		seq_end = Callable()
		cb.call()
		return
	beat_t = 0.0
	var b: Dictionary = beats[beat_i]
	if b.get("fade", false):
		overlay.crossfade(0.3)
	if b.has("begin"):
		(b.begin as Callable).call()
	scene = String(b.get("name", scene))

func _wipe(mid: Callable) -> void:
	in_wipe = true
	overlay.wipe(func() -> void:
		in_wipe = false
		mid.call())

# ---------------------------------------------------------------- Einlauf und Vorstellung

func _intro() -> void:
	sim_on = false
	live_fig = false
	sim.hold = true
	m.hud.visible = false
	m.hide_markers()
	overlay.set_black(true)
	overlay.fade_in(1.3)
	overlay.letterbox(true, 0.01)
	var t0: Dictionary = sim.teams[0]
	var t1: Dictionary = sim.teams[1]
	overlay.title("%s  –  %s" % [t0.name, t1.name], "%s, %s" % [t0.get("arena", ""), t0.city], 2.8)
	scene = "intro"
	_run([
		{"name": "halle", "len": 4.2, "cam": _shot_hall},
		{"name": "einlauf", "len": 5.2, "begin": _start_walkon, "cam": _shot_walkon, "fade": true},
		{"name": "heim", "len": 3.8, "begin": func() -> void: _show_card(0), "cam": func(t: float, dt: float) -> void: _shot_line(0, t, dt), "fade": true},
		{"name": "gast", "len": 3.8, "begin": func() -> void: _show_card(1), "cam": func(t: float, dt: float) -> void: _shot_line(1, t, dt), "fade": true},
		{"name": "totale", "len": 2.4, "begin": overlay.hide_card, "cam": _shot_wide, "fade": true},
	], func() -> void: _wipe(_intro_end), _intro_end)

func _shot_hall(t: float, _dt: float) -> void:
	var k := smoothstep(0.0, 1.0, t)
	var start := Vector3(-minf(22.5, cam.hall_hx - 1.4), minf(7.8, cam.hall_top - 0.7), minf(12.6, cam.hall_zn - 0.8))
	cam.aim(start.lerp(Vector3(-8.0, cam.tv_y, cam.tv_z), k), Vector3(2, 1.8, -5).lerp(Vector3(0, 0.4, -1), k), lerpf(62.0, 50.0, k), 0.2)

## Spielerpositionen in der Aufstellung: beide Teams nebeneinander, Blick zur Hauptkamera.
func _line_pos(team: int, i: int) -> Vector2:
	var s := -1.0 if team == 0 else 1.0
	return Vector2(s * (2.0 + 1.55 * float(5 - i)), 1.2)

func _start_walkon() -> void:
	choreo = FigureChoreo.new()
	for team in 2:
		var s := -1.0 if team == 0 else 1.0
		var list: Array = sim.roster[team]
		for i in list.size():
			var p: SimPlayer = list[i]
			var v := m.visuals[m.index_of(p)]
			var order := list.size() - 1 - i
			var start := Vector2(s * 1.4, -9.0 - float(order) * 0.9)
			choreo.add(v, start, PI * 0.5, _line_pos(team, i), 6.4, "idle", float(order) * 0.32, PI * 0.5)

func _shot_walkon(t: float, _dt: float) -> void:
	cam.aim(Vector3(lerpf(-0.8, 0.8, t), 1.1, 9.4), Vector3(lerpf(-1.0, 1.0, t), 1.05, -3.0), 34.0, 0.1)

func _show_card(team: int) -> void:
	var path := "res://assets/textures/crest_%s.png" % sim.teams[team].id
	var crest: Texture2D = load(path) if ResourceLoader.exists(path) else null
	overlay.show_card(sim.teams[team], crest, sim.teams[team].players)

func _shot_line(team: int, t: float, _dt: float) -> void:
	var s := -1.0 if team == 0 else 1.0
	var k := smoothstep(0.0, 1.0, t)
	var x := s * lerpf(10.6, 2.8, k)
	cam.aim(Vector3(x + s * 1.6, 1.25, 6.8), Vector3(x, 1.15, 1.2), 26.0, 0.1)
	cam.set_dof(true, 6.5)

func _shot_wide(t: float, _dt: float) -> void:
	cam.set_dof(false)
	var k := smoothstep(0.0, 1.0, t)
	cam.aim(Vector3(lerpf(-5.0, 5.0, k), cam.tv_y, cam.tv_z), Vector3(lerpf(-3.0, 3.0, k), 0.6, -1.0), cam.tv_fov + 2.0, cam.tv_near)

func _intro_end() -> void:
	overlay.hide_card()
	overlay.letterbox(false)
	overlay.set_hint("")
	skip_to = Callable()
	choreo = null
	live_fig = true
	m.hud.visible = true
	sim_on = true
	sim.hold = false
	cam.set_dof(false)
	scene = "live"
	m.fast_setup()
	cam.snap()
	m.kickoff_notes()

# ---------------------------------------------------------------- Bully

## Nahaufnahme von der Seite auf Höhe der Schläger, schiebt langsam heran.
func _shot_bully() -> void:
	var s := sim.faceoff_pos
	var k := smoothstep(0.0, 1.3, bully_t)
	cam.aim(Vector3(s.x + 1.3, 0.8, s.y + lerpf(4.8, 4.2, k)), Vector3(s.x, 0.58, s.y), 25.0, 0.1)
	cam.set_dof(true, 4.8)

# ---------------------------------------------------------------- Ereignisse

func on_event(kind: String, d: Dictionary) -> void:
	match kind:
		"goal":
			_goal(d)
		"shot":
			last_shot = {"t": sim.time, "power": d.power}
		"save":
			_note_save(d)
		"bounce":
			if d.kind == "post" and d.strength > 4.0:
				_note_post()
		"set_piece":
			if not note.is_empty():
				note["at"] = sim.time + 0.9
		"period_end":
			hold_shot = _shot_break
		"period_start":
			hold_shot = Callable()
			cam.snap()
		"full_time":
			hold_shot = _shot_break
		"shootout_next":
			overlay.crossfade(0.4)
			cam.snap()
		"shootout_result":
			m.stage.crowd_gasp(0.8)

func _shot_break(dt: float) -> void:
	orbit_t += dt * 0.055
	var a := orbit_t + 1.1
	cam.aim(Vector3(cos(a) * 20.0, minf(7.6, cam.hall_top - 0.8), clampf(sin(a) * 11.0 + 1.0, cam.hall_zf + 0.8, cam.hall_zn - 0.6)), Vector3(0, 0.4, 0), 54.0, 0.3)

## Merkt sich eine große Parade; beim Fangen läuft die Wiederholung gleich, sonst bei der nächsten Unterbrechung.
func _note_save(d: Dictionary) -> void:
	if sim.time - float(last_shot.t) > 1.6 or float(last_shot.power) < 0.5:
		return
	m.stage.crowd_gasp(0.7)
	note = {"view": "tor", "key": replay.now(), "side": signf(d.player.pos.x), "hero": m.index_of(d.player), "t": sim.time}
	if d.caught:
		note["at"] = sim.time + 0.7

func _note_post() -> void:
	m.stage.crowd_gasp(1.0)
	var b := sim.ball
	var who := b.last_touch
	note = {"view": "bande", "key": replay.now(), "side": signf(b.pos.x), "hero": m.index_of(who) if who != null else -1, "t": sim.time}

func _check_note() -> void:
	if note.is_empty():
		return
	var pause: bool = sim.phase in [MatchSim.Phase.SET_PIECE, MatchSim.Phase.SETUP, MatchSim.Phase.FACEOFF]
	if sim.time - float(note.t) > NOTE_MAX_AGE or not (pause or sim.phase == MatchSim.Phase.PLAY):
		note = {}
		return
	var due := pause or (note.has("at") and sim.time >= float(note.at))
	if due and cool <= 0.0 and replays_on() and replay.has_frames():
		_quick_replay()

func _quick_replay() -> void:
	var n := note
	note = {}
	cool = QUICK_COOL
	sim.hold = true
	skip_to = _quick_end
	scene = "kurz"
	_wipe(func() -> void:
		sim_on = false
		live_fig = false
		m.hide_markers()
		overlay.replay_tag(true)
		overlay.set_hint(SKIP_HINT)
		var plan := [{"view": n.view, "from": -2.0, "to": 1.0, "rate": 0.8, "slow": 0.36}]
		replay.start(plan, n.key, n.side, n.hero, func() -> void: _wipe(_quick_end)))

func _quick_end() -> void:
	replay.stop()
	overlay.replay_tag(false)
	overlay.set_hint("")
	skip_to = Callable()
	sim_on = true
	live_fig = true
	sim.hold = false
	scene = "live"
	cam.snap()

# ---------------------------------------------------------------- Tor

func _goal(d: Dictionary) -> void:
	note = {}
	goal_count += 1
	goal_key = replay.now()
	goal_side = signf(sim.ball.pos.x)
	goal_team = d.team
	var scorer: SimPlayer = d.scorer
	if scorer == null or d.own:
		scorer = sim.roster[d.team][SimPlayer.Role.C]
	hero = m.index_of(scorer)
	cam.kick(0.8)
	m.stage.on_goal(d.team, sim.ball.pos)
	sim.hold = true
	_run([
		{"name": "tor", "len": 1.6, "cam": func(_t: float, dt: float) -> void: cam.follow(dt)},
		{"name": "schuetze", "len": 3.5, "begin": _start_cele, "cam": _shot_hero, "fade": true},
		{"name": "fans", "len": 2.0, "cam": _shot_fans},
	], _goal_replay, _goal_finish)

## Jubel: Der Schütze läuft zur Bande, die Mitspieler holen ihn ein, die Gegner trotten zurück.
func _start_cele() -> void:
	live_fig = false
	m.hide_markers()
	choreo = FigureChoreo.new()
	var hv := m.visuals[hero]
	var hp := Vector2(hv.position.x, hv.position.z)
	var spot := Rink.constrain(Vector2(goal_side * minf(absf(hp.x) + 1.0, 15.0), signf(hp.y if hp.y != 0.0 else 1.0) * 8.3), 1.0)
	var n := 0
	for i in m.visuals.size():
		var v := m.visuals[i]
		var p := v.sim_player
		if not p.active:
			continue
		var from := Vector2(v.position.x, v.position.z)
		if p.is_keeper():
			choreo.add(v, from, p.facing, from, 1.0, "g_celebrate" if p.team == goal_team else "g_idle")
		elif i == hero:
			choreo.add(v, from, p.facing, spot, 6.8, "celebrate", 0.0, (-spot).angle())
		elif p.team == goal_team:
			n += 1
			var around := spot + Vector2.from_angle(float(n) * 1.25 + 0.4) * 1.05
			choreo.add(v, from, p.facing, Rink.constrain(around, 0.6), 6.4, "celebrate", 0.25 + 0.2 * float(n), (spot - around).angle())
		else:
			var away_dir := (Vector2(-goal_side * 3.0, 0.0) - from).normalized()
			choreo.add(v, from, p.facing, from + away_dir * 3.0, 1.7, "idle", 0.4)
	var hp3 := Vector3(hp.x, 1.2, hp.y)
	eye_s.reset(_hero_eye(hp3))
	look_s.reset(hp3)

func _hero_eye(h: Vector3) -> Vector3:
	var inward := Vector3(-h.x, 0, -h.z).normalized()
	return Vector3(h.x, 1.05, h.z) + inward * 5.6 + Vector3(0.8, 0, 0)

func _shot_hero(t: float, dt: float) -> void:
	var p := choreo.position_of(m.visuals[hero])
	var h := Vector3(p.x, 1.2, p.y)
	var e := eye_s.step(_hero_eye(h), 0.5, dt)
	var l := look_s.step(h, 0.22, dt)
	cam.aim(e, l, lerpf(27.0, 21.0, t), 0.1)
	cam.set_dof(true, e.distance_to(h))

func _shot_fans(t: float, _dt: float) -> void:
	cam.set_dof(false)
	# Tele quer durch die Halle auf die Galerie, dorthin, wo die Leute des Schützen sitzen.
	var v := m.stage.fan_view(goal_team, lerpf(-1.2, 1.2, t))
	cam.aim(v[0], v[1], v[2], 0.1)

func _goal_replay() -> void:
	if not replays_on() or not replay.has_frames():
		_wipe(_goal_finish)
		return
	scene = "wiederholung"
	_wipe(func() -> void:
		sim_on = false
		live_fig = false
		choreo = null
		m.hide_markers()
		overlay.replay_tag(true)
		var plan: Array = [
			{"view": "bande", "from": -3.0, "to": 0.9, "rate": 0.85, "slow": 0.42},
			{"view": "tor", "from": -1.5, "to": 0.75, "rate": 0.7, "slow": 0.36},
		]
		if goal_count % 2 == 0:
			plan.push_front({"view": "schuetze", "from": -2.2, "to": 0.4, "rate": 0.8, "slow": 0.45})
		else:
			plan.append({"view": "hoch", "from": -1.2, "to": 0.5, "rate": 0.7, "slow": 0.4})
		replay.start(plan, goal_key, goal_side, hero, func() -> void: _wipe(_goal_finish)))

func _goal_finish() -> void:
	replay.stop()
	overlay.replay_tag(false)
	overlay.set_hint("")
	skip_to = Callable()
	choreo = null
	live_fig = true
	sim_on = true
	sim.hold = false
	scene = "live"
	cam.set_dof(false)
	m.fast_setup()
	cam.snap()
