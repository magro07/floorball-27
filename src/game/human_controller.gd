class_name HumanController
extends RefCounted
## Übersetzt Tastatur und Gamepad in Befehle an den aktiven Spieler.

const CHARGE_TIME := 0.85

var sim: MatchSim
var team: int
var use_keyboard: bool
var pad := -1
var sel: SimPlayer = null
var charge := -1.0  ## -1 = keine Aufladung; 0..1.15 sonst
var charge_kind := ""
var switch_lock := 0.0

var _prev := {}

func _init(s: MatchSim, t: int, keyboard: bool, pad_id: int) -> void:
	sim = s
	team = t
	use_keyboard = keyboard
	pad = pad_id
	_select(s.roster[t][SimPlayer.Role.C])

func _select(p: SimPlayer) -> void:
	if sel != null:
		sel.human_control = false
		sel.cmd_move = Vector2.ZERO
		sel.cmd_sprint = false
		sel.cmd_face = Vector2.ZERO
	sel = p
	if p != null:
		p.human_control = true

func stick() -> Vector2:
	var v := Vector2.ZERO
	if use_keyboard:
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): v.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): v.x += 1
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): v.y -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): v.y += 1
	if pad >= 0:
		var j := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if j.length() > 0.18:
			v += j
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_LEFT): v.x -= 1
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_RIGHT): v.x += 1
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_UP): v.y -= 1
		if Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_DOWN): v.y += 1
	return v.limit_length(1.0)

func _btn(name_: String) -> bool:
	var keys := {"pass": KEY_J, "shot": KEY_K, "lob": KEY_L, "through": KEY_U, "switch": KEY_Q, "sprint": KEY_SHIFT}
	var pads := {"pass": JOY_BUTTON_A, "shot": JOY_BUTTON_X, "lob": JOY_BUTTON_B, "through": JOY_BUTTON_Y, "switch": JOY_BUTTON_LEFT_SHOULDER, "sprint": JOY_BUTTON_RIGHT_SHOULDER}
	if use_keyboard and Input.is_physical_key_pressed(keys[name_]):
		return true
	if pad >= 0:
		if Input.is_joy_button_pressed(pad, pads[name_]):
			return true
		if name_ == "sprint" and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.4:
			return true
	return false

func _pressed(name_: String) -> bool:
	var now := _btn(name_)
	var was: bool = _prev.get(name_, false)
	_prev[name_] = now
	return now and not was

func _released(name_: String, now: bool) -> bool:
	var key := name_ + "_r"
	var was: bool = _prev.get(key, false)
	_prev[key] = now
	return was and not now

func update(dt: float) -> void:
	switch_lock = maxf(0.0, switch_lock - dt)
	var pass_p := _pressed("pass")
	var shot_p := _pressed("shot")
	var lob_p := _pressed("lob")
	var through_p := _pressed("through")
	var switch_p := _pressed("switch")
	var pass_h := _btn("pass")
	var shot_h := _btn("shot")
	var pass_rel := _released("pass", pass_h)
	var shot_rel := _released("shot", shot_h)
	var mv := stick()
	match sim.phase:
		MatchSim.Phase.FACEOFF:
			if pass_p or shot_p:
				sim.press_faceoff(team)
			charge = -1.0
			return
		MatchSim.Phase.SHOOTOUT, MatchSim.Phase.SHOOTOUT_SETUP:
			if sim.so_team != team or sim.so_taker == null:
				return
			if sel != sim.so_taker:
				_select(sim.so_taker)
		MatchSim.Phase.SET_PIECE:
			if sim.set_team == team and sim.set_taker != null and sel != sim.set_taker:
				_select(sim.set_taker)
		MatchSim.Phase.PLAY:
			pass
		_:
			charge = -1.0
			return
	if sel == null or not sel.active:
		_switch_nearest()
		if sel == null:
			return
	var owner := sim.ball.owner
	if owner != null and owner.team == team and owner != sel and not owner.is_keeper():
		_select(owner)
	elif owner == null and sim.ball.pass_to != null and sim.ball.pass_to.team == team and sim.ball.pass_to != sel:
		_select(sim.ball.pass_to)
	owner = sim.ball.owner
	var has_ball := owner == sel
	if not sel.locked:
		sel.cmd_move = mv
		sel.cmd_sprint = _btn("sprint")
	sel.cmd_face = Vector2.ZERO
	if sim.phase == MatchSim.Phase.SET_PIECE and sel.locked:
		sel.cmd_face = mv if mv.length() > 0.2 else sel.dir()
	if has_ball:
		_with_ball(dt, mv, pass_p, shot_p, lob_p, through_p, pass_h, shot_h, pass_rel, shot_rel)
	else:
		charge = -1.0
		if sim.phase != MatchSim.Phase.PLAY:
			return
		if switch_p or pass_p:
			_switch_nearest()
		if shot_p:
			sim.tackle(sel)
		if lob_p:
			sim.block(sel)

func _with_ball(dt: float, mv: Vector2, pass_p: bool, shot_p: bool, lob_p: bool, through_p: bool, pass_h: bool, shot_h: bool, pass_rel: bool, shot_rel: bool) -> void:
	if not sim.can_act(sel):
		return
	if charge_kind == "" :
		if pass_p:
			charge_kind = "pass"
			charge = 0.0
		elif shot_p:
			charge_kind = "shot"
			charge = 0.0
	if charge_kind != "":
		charge = minf(charge + dt / CHARGE_TIME, 1.15)
	if charge_kind == "pass" and pass_rel:
		_do_pass(mv, charge, false, false)
		_clear()
	elif charge_kind == "shot" and shot_rel:
		_do_shot(mv, charge)
		_clear()
	elif charge_kind == "" and lob_p:
		_do_pass(mv, 0.6, true, false)
	elif charge_kind == "" and through_p:
		_do_pass(mv, 0.7, false, true)

func _clear() -> void:
	charge = -1.0
	charge_kind = ""

func _do_shot(mv: Vector2, c: float) -> void:
	var side: int = sim.attack_side(team)
	var k := sim.keeper(1 - team)
	var z: float
	if absf(mv.y) > 0.25:
		z = signf(mv.y) * 0.6
	else:
		z = -signf(k.pos.y) * 0.5 if absf(k.pos.y) > 0.1 else (0.5 if sel.pos.y < 0.0 else -0.5)
	var over := maxf(0.0, c - 1.0)
	var y := lerpf(0.14, 0.95, clampf(c, 0.0, 1.0)) + over * 3.0
	var dist := sel.pos.distance_to(sim.goal_center(team))
	var kind := "slap" if c > 0.72 and dist > 6.0 else ("snap" if c > 0.2 else "wrist")
	sim.shoot(sel, Vector3(side * Rink.GOAL_X, y, z), clampf(c * 0.7 + 0.35, 0.0, 1.0), kind)

func _do_pass(mv: Vector2, c: float, lob: bool, through: bool) -> void:
	var d := mv if mv.length() > 0.2 else sel.dir()
	var m := _pass_target(d)
	if m == null:
		var tgt := Rink.constrain(sel.pos + d.normalized() * lerpf(6.0, 16.0, clampf(c, 0.0, 1.0)), 1.0)
		sim.pass_to_point(sel, tgt, c, lob, null)
		return
	var dist := sel.pos.distance_to(m.pos)
	var t := dist / 13.0
	var lead := m.pos + m.vel * t
	if through:
		lead += Vector2(sim.attack_side(team), 0) * 3.5
		m.cmd_sprint = true
	sim.pass_to_point(sel, Rink.constrain(lead, 0.9), c, lob, m)

func _pass_target(d: Vector2) -> SimPlayer:
	var best: SimPlayer = null
	var best_s := -1e9
	var n := d.normalized()
	for m: SimPlayer in sim.roster[team]:
		if m == sel or not m.active or m.is_keeper():
			continue
		var to := m.pos - sel.pos
		var l := to.length()
		if l < 1.5:
			continue
		var s := n.dot(to / l) * 3.0 - l * 0.06
		if s > best_s:
			best_s = s
			best = m
	return best if best_s > 0.2 else null

func _switch_nearest() -> void:
	if switch_lock > 0.0:
		return
	switch_lock = 0.18
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var best: SimPlayer = null
	var best_d := 1e9
	for m: SimPlayer in sim.roster[team]:
		if m == sel or not m.active or m.is_keeper():
			continue
		var d := m.pos.distance_to(b)
		if d < best_d:
			best_d = d
			best = m
	if best != null:
		_select(best)
