extends SceneTree
## Torwart: Griff zum Ball, gehaltener Ball, Clip-Wahl und Aufstehen. Läuft mit echter Figur, ohne Bild.
## Aufruf: godot --headless --path . --script res://tools/tests/keeper_test.gd

const DT := 1.0 / 60.0
var GS
var fails := 0

func _ok(what: String, good: bool, note := "") -> void:
	if not good:
		fails += 1
	print("%s %s %s" % ["ok    " if good else "FEHLER", what, note])

func _figure() -> PlayerVisual:
	var p := SimPlayer.new()
	p.role = SimPlayer.Role.G
	p.name_ = "Test"
	p.number = 1
	var w := PlayerVisual.new()
	get_root().add_child(w)
	w.setup(p, GS.teams[0], false)
	return w

func _hand(w: PlayerVisual, tag: String) -> Vector3:
	var s: Skeleton3D = w._skel
	return s.global_transform * s.get_bone_global_pose(s.find_bone("hand_" + tag)).origin

func _sim() -> MatchSim:
	var s := MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [2, 2], "period_sec": 180.0, "seed": 5, "ref_error": 0.0})
	var i := 0
	while s.phase != MatchSim.Phase.PLAY and i < 720:
		s.tick(DT)
		i += 1
	return s

func _init() -> void:
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	_ik.call_deferred()

func _ik() -> void:
	var w := _figure()
	await process_frame
	w.viewer_pose("g_idle", 0.0)
	await process_frame
	var worst := 0.0
	var sk: Skeleton3D = w._skel
	for off: Vector3 in [Vector3(0.3, -0.2, 0.25), Vector3(-0.25, 0.3, 0.2), Vector3(0.1, -0.35, -0.3), Vector3(0.4, 0.1, 0.0)]:
		w.viewer_pose("g_idle", 0.0)
		var t := sk.get_bone_global_pose(sk.find_bone("upper_arm_L")).origin + off
		w._arm_ik("L", t, 1.0)
		worst = maxf(worst, sk.get_bone_global_pose(sk.find_bone("hand_L")).origin.distance_to(t))
	_ok("Hand erreicht den Ball", worst < 0.03, "%.3f m" % worst)
	w.viewer_pose("g_hold", 0.2)
	var a := w.glove_anchor(Vector3.ZERO)
	var l := _hand(w, "L")
	var r := _hand(w, "R")
	_ok("Handschuhe liegen am Ball", l.distance_to(r) < 0.3, "%.2f m" % l.distance_to(r))
	_ok("Ball liegt an der Brust", a.y > 0.55 and a.y < 1.1, "%.2f m" % a.y)
	_clips(w)
	_choice()
	print("FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)

func _clips(w: PlayerVisual) -> void:
	for c: String in ["g_relax", "g_hold", "g_catch_low", "g_kick", "g_save_body", "g_save_mid_L", "g_save_mid_R", "g_shuffle_L", "g_shuffle_R", "g_getup_L", "g_getup_R"]:
		_ok("Clip " + c, w._has_clip(c))

func _shoot(s: MatchSim, z: float, y: float) -> SimPlayer:
	var k := s.keeper(0)
	var side: int = -s.attack_side(0)
	k.pos = Vector2(side * (Rink.GOAL_X - 0.8), 0.0)
	k.vel = Vector2.ZERO
	k.keeper_react = 0.0
	k.keeper_read = 0.0
	k.keeper_track = false
	k.cancel_action()
	s.keepers._begin_dive(k, Vector3(0.3, z, y), side)
	return k

func _choice() -> void:
	var s := _sim()
	_ok("Auf den Körper kein Sprung", _shoot(s, 0.05, 0.6).keeper_dive == "g_save_body")
	_ok("Flach zur Seite", _shoot(s, 0.6, 0.1).keeper_dive.begins_with("g_save_low_"))
	_ok("Hüfthoch zur Seite", _shoot(s, -0.6, 0.6).keeper_dive.begins_with("g_save_mid_"))
	_ok("Hoch zur Seite", _shoot(s, 0.6, 1.0).keeper_dive.begins_with("g_save_high_"))
	var k := _shoot(s, 0.6, 0.1)
	_ok("Tiefe Parade verlangt Aufstehen", k.keeper_down != "")
	var side := ""
	for i in 120:
		s.tick(DT)
		if k.action == "g_getup":
			side = k.keeper_down
			break
	_ok("Steht nach der Parade auf", side != "", side)
