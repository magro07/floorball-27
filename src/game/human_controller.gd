class_name HumanController
extends RefCounted
## Übersetzt Tastatur und Gamepad in Befehle an den aktiven Spieler.
## Belegung: Game.BIND_ACTIONS über Game.key_for und Game.pad_for, die Tabellen hier gelten für Tests ohne Game.
## cfg.career_player mit control "figur": Der Mensch steuert nur diese Figur, den Rest spielt die KI.
## Mit control "team" gibt es keine Sperre. moves begrenzt die Moves der eigenen Figur, echte Spieler haben keine Grenze.

const CHARGE_TIME := 0.85
const BUFFER := 0.28  ## So lange bleibt ein Tastendruck gültig, wenn er nicht sofort ausführbar ist
const SWITCH_LOCK := 0.12

const DEFAULT_KEYS := {
	"up": [KEY_W], "down": [KEY_S], "left": [KEY_A], "right": [KEY_D],
	"pass": [KEY_J], "shot": [KEY_K], "lob": [KEY_L], "through": [KEY_U], "switch": [KEY_Q], "sprint": [KEY_SHIFT],
	"bank": [KEY_E], "line_change": [KEY_R], "pull_keeper": [KEY_T], "bauer": [KEY_B],
	"shot_fake": [KEY_I], "zorro": [KEY_O], "tunnel": [KEY_P], "spin": [KEY_N], "drag": [KEY_M], "backhand": [KEY_H],
}
const ARROWS := {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT}
const DEFAULT_PAD := {
	"pass": [JOY_BUTTON_A], "shot": [JOY_BUTTON_X], "lob": [JOY_BUTTON_B], "through": [JOY_BUTTON_Y],
	"switch": [JOY_BUTTON_LEFT_SHOULDER], "spin": [JOY_BUTTON_RIGHT_SHOULDER],
	"tunnel": [JOY_BUTTON_LEFT_STICK], "drag": [JOY_BUTTON_RIGHT_STICK],
	"bank": [JOY_BUTTON_DPAD_LEFT], "bauer": [JOY_BUTTON_DPAD_RIGHT],
	"line_change": [JOY_BUTTON_DPAD_DOWN], "pull_keeper": [JOY_BUTTON_DPAD_UP],
}
const MOVE_ACTIONS := ["drag", "backhand", "shot_fake", "tunnel", "spin", "zorro", "bauer"]
const TAP_ACTIONS := ["pass", "shot", "lob", "through", "switch", "bank", "line_change", "pull_keeper",
	"shot_fake", "zorro", "drag", "spin", "tunnel", "bauer", "backhand"]
## Rechter Stick für Moves: oben Zorro, unten Tunnel, zur Seite Drag.
const PAD_FLICK := 0.72
const PAD_DEAD := 0.16  ## Totzone des linken Sticks
const PAD_FULL := 0.92  ## Ab hier volles Tempo
const AIM_DEAD := 0.12  ## Ab dieser Stickauslenkung quer zum Tor wird gezielt
const AIM_FULL := 0.8  ## Ab hier zielt der Schuss an den Pfosten
const AIM_EDGE := 0.62  ## Äußerster Zielpunkt, Abstand von der Tormitte (Pfosten bei 0,8 m)
const TOUCH_DEVICE := 7  ## Platform.VIRTUAL_DEVICE; Platform selbst braucht das Autoload Game, das in Tests fehlt

var sim: MatchSim
var team: int
var use_keyboard: bool
var pad := -1
var sel: SimPlayer = null
var career: SimPlayer = null  ## Karriere: Einzige Figur des Menschen
var charge := -1.0  ## -1 = keine Aufladung; 0..1.15 sonst
var charge_kind := ""
var switch_lock := 0.0
var keys: Dictionary = DEFAULT_KEYS.duplicate(true)
var pads: Dictionary = DEFAULT_PAD.duplicate(true)
var assist_pass := 0.7
var assist_shot := 0.7
var show_aim := true  ## Zielkreuz am Tor und Ring unter dem Passempfänger
var aim_mv := Vector2.ZERO  ## Letzte Stickeingabe, für die Zielanzeige
## Diese Aktionen drehen den Körper selbst zum Ziel: Die Blickvorgabe bleibt stehen, bis sie vorbei sind.
const FACE_ACTIONS := ["wrist", "sweep", "slap", "backhand", "one_timer", "pass", "pass_bh", "shot_fake", "zorro_shot"]

var open_moves: Variant = null  ## Karriere: Freigeschaltete Moves, null ohne Grenze
var move_owner := ""
var _game: Node = null
var _updated := 0  ## Zeitpunkt des letzten update(): Ohne laufendes Spiel zählen Tasten nicht
var _prev := {}
var _buffer := {}
var _flick := ""
var _ot_pending := false

func _init(s: MatchSim, t: int, keyboard: bool, pad_id: int) -> void:
	sim = s
	team = t
	use_keyboard = keyboard
	pad = pad_id
	_load_settings()
	_updated = Time.get_ticks_msec()
	var cp: Variant = s.cfg.get("career_player", null)
	career = _career_player(cp)
	if cp is Dictionary and not cp.get("real", true) and cp.has("moves") and int(cp.get("team", team)) == team:
		open_moves = cp.moves
		move_owner = str(cp.get("name", ""))
	if career != null:
		s.ai[t].cpu_controlled = true  # Der Rest des Teams spielt selbst
	_select(career if career != null else s.roster[t][SimPlayer.Role.C])
	var tree: Variant = Engine.get_main_loop()
	if tree is SceneTree and (tree as SceneTree).root != null:
		(tree as SceneTree).root.window_input.connect(_on_window_input)

func _load_settings() -> void:
	var root: Variant = Engine.get_main_loop()
	if not root is SceneTree:
		return
	_game = (root as SceneTree).root.get_node_or_null("Game")
	if _game == null:
		return
	var st: Dictionary = _game.get("settings")
	assist_pass = float(st.get("assist_pass", 0.7))
	assist_shot = float(st.get("assist_shot", 0.7))
	show_aim = bool(st.get("show_aim", true))

## cfg.career_player: Rückennummer oder Spielerdaten mit num und name, optional team.
func _career_player(v: Variant) -> SimPlayer:
	if v == null:
		return null
	var num := -1
	var who := ""
	if v is Dictionary:
		if v.is_empty() or int(v.get("team", team)) != team or v.get("control", "figur") == "team":
			return null
		num = int(v.get("num", -1))
		who = str(v.get("name", ""))
	elif v is int or v is float:
		num = int(v)
	else:
		return null
	for p: SimPlayer in sim.squad[team]:
		if (who != "" and p.name_ == who) or (who == "" and p.number == num):
			return p
	return null

func _keys_of(n: String) -> Array:
	var out: Array = keys.get(n, [])
	if _game != null:
		var k: int = _game.key_for(n)
		out = [k] if k != 0 else []
	if ARROWS.has(n):
		out = out + [ARROWS[n]]
	return out

## Gamepad: Knopf aus der Belegung, -1 ohne Knopf, Achsen laufen über _btn.
func _pads_of(n: String) -> Array:
	if _game != null:
		var b: int = _game.pad_for(n)
		return [b] if b >= 0 and b < int(_game.get("PAD_AXIS")) else []
	return pads.get(n, [])

## Sehr kurze Tastendrücke zwischen zwei Takten: Das Ereignis kommt auch dann an.
## Im Pausenmenü oder einer Szene läuft update() nicht: E, R und das Steuerkreuz gehören dann den Menüs.
func _on_window_input(e: InputEvent) -> void:
	if Time.get_ticks_msec() - _updated > 500:
		return
	if e is InputEventKey and e.pressed and not e.echo and use_keyboard:
		for n: String in TAP_ACTIONS:
			if int(e.physical_keycode) in _keys_of(n):
				_buffer[n] = BUFFER
	elif e is InputEventJoypadButton and e.pressed and e.device == pad:
		for n: String in TAP_ACTIONS:
			if int(e.button_index) in _pads_of(n):
				_buffer[n] = BUFFER

func _select(p: SimPlayer) -> void:
	if sel != null:
		sel.human_control = false
		sel.cmd_move = Vector2.ZERO
		sel.cmd_sprint = false
		sel.cmd_face = Vector2.ZERO
	sel = p
	if p != null:
		p.human_control = true

func _key(name_: String) -> bool:
	for k: int in _keys_of(name_):
		if Input.is_physical_key_pressed(k as Key):
			return true
	return false

func stick() -> Vector2:
	var v := Vector2.ZERO
	if use_keyboard:
		if _key("left"): v.x -= 1
		if _key("right"): v.x += 1
		if _key("up"): v.y -= 1
		if _key("down"): v.y += 1
	if pad >= 0:
		var j := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		# Der Touch-Stick hat seine eigene Totzone und liefert schon fertige Werte.
		v += j if pad == TOUCH_DEVICE else pad_curve(j)
	return v.limit_length(1.0)

## Runde Totzone mit Neuskalierung: Hinter der Totzone beginnt das Tempo bei null statt bei einem Fünftel,
## kurz vor dem Anschlag ist es voll. Leichtes Antippen lässt so auch langsam gehen und fein zielen.
static func pad_curve(j: Vector2) -> Vector2:
	var l := j.length()
	if l <= PAD_DEAD:
		return Vector2.ZERO
	var u := clampf((l - PAD_DEAD) / (PAD_FULL - PAD_DEAD), 0.0, 1.0)
	return j / l * u

func _btn(name_: String) -> bool:
	if use_keyboard and _key(name_):
		return true
	if pad < 0:
		return false
	if _game != null:
		return _game.pad_down(pad, name_)
	for b: int in pads.get(name_, []):
		if Input.is_joy_button_pressed(pad, b as JoyButton):
			return true
	return name_ == "sprint" and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.4

## Tastendruck merken: Wird er gerade nicht verarbeitet, bleibt er BUFFER Sekunden gültig.
func _poll_buffer(dt: float) -> void:
	for n: String in TAP_ACTIONS:
		var now := _btn(n)
		var was: bool = _prev.get(n, false)
		_prev[n] = now
		if now and not was:
			_buffer[n] = BUFFER
		elif _buffer.has(n):
			_buffer[n] = float(_buffer[n]) - dt
			if float(_buffer[n]) <= 0.0:
				_buffer.erase(n)
	_poll_flick()

func _poll_flick() -> void:
	if pad < 0:
		return
	var r := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	if r.length() < PAD_FLICK:
		_flick = ""
		return
	var f := "tunnel" if r.y > 0.5 else ("zorro" if r.y < -0.5 else "drag")
	if f != _flick:
		_flick = f
		_buffer[f] = BUFFER

func _take(n: String) -> bool:
	if _buffer.has(n):
		_buffer.erase(n)
		return _move_open(n)
	return false

## Karriere: Nicht freigeschaltete Moves verpuffen, gilt nur für die eigene Figur.
func _move_open(n: String) -> bool:
	if open_moves == null or sel == null or sel.name_ != move_owner or not MOVE_ACTIONS.has(n):
		return true
	return (open_moves as Array).has(n)

func _peek(n: String) -> bool:
	return _buffer.has(n)

func _released(name_: String, now: bool) -> bool:
	var key := name_ + "_r"
	var was: bool = _prev.get(key, false)
	_prev[key] = now
	return was and not now

func update(dt: float) -> void:
	_updated = Time.get_ticks_msec()
	switch_lock = maxf(0.0, switch_lock - dt)
	_poll_buffer(dt)
	var pass_h := _btn("pass")
	var shot_h := _btn("shot")
	var pass_rel := _released("pass", pass_h)
	var shot_rel := _released("shot", shot_h)
	var mv := stick()
	aim_mv = mv
	if _game != null:
		show_aim = bool((_game.get("settings") as Dictionary).get("show_aim", true))
	if career == null:
		if _take("line_change"):
			sim.coach.request_change(team)
		if _take("pull_keeper"):
			if sim.coach.keeper_out(team):
				sim.coach.return_keeper(team)
			else:
				sim.coach.pull_keeper(team)
	match sim.phase:
		MatchSim.Phase.FACEOFF:
			if _take("pass") or _take("shot"):
				sim.press_faceoff(team)
			charge = -1.0
			return
		MatchSim.Phase.SHOOTOUT, MatchSim.Phase.SHOOTOUT_SETUP, MatchSim.Phase.PENALTY_SHOT, MatchSim.Phase.PENALTY_SETUP:
			if sim.ps_team != team:
				if career == null or career.is_keeper():
					_penalty_keeper(mv)
				return
			if sim.ps_taker == null or (career != null and career != sim.ps_taker):
				return
			if sel != sim.ps_taker:
				_select(sim.ps_taker)
		MatchSim.Phase.SET_PIECE:
			if career == null and sim.set_team == team and sim.set_taker != null and sel != sim.set_taker:
				_select(sim.set_taker)
		MatchSim.Phase.PLAY:
			pass
		_:
			_clear()
			return
	if sim.ball.owner == sim.keeper(team) and sim.keeper(team).active:
		if career == null or career.is_keeper():
			_throw(mv)
		return
	if career != null:
		if not _career_ready():
			return
	elif sel == null or not sel.active or sel.is_keeper() or sel.leaving:
		_force_switch()
		if sel == null:
			return
	var owner := sim.ball.owner
	if career != null:
		pass
	elif owner != null and owner.team == team and owner != sel and not owner.is_keeper():
		_select(owner)
	elif owner == null and sim.ball.pass_to != null and sim.ball.pass_to.team == team and sim.ball.pass_to != sel and not sim.ball.pass_to.is_keeper():
		_select(sim.ball.pass_to)
	owner = sim.ball.owner
	var has_ball := owner == sel
	if not sel.locked:
		sel.cmd_move = mv
		sel.cmd_sprint = _btn("sprint")
		# Ohne Eingabe bleibt der Ballführer am Ball, statt ihn wegrollen zu lassen.
		if has_ball and mv.length() < 0.2:
			var to := Vector2(sim.ball.pos.x, sim.ball.pos.z) - sel.pos
			if to.length() > 0.75:
				sel.cmd_move = to.normalized() * 0.75
	# Schuss und Pass drehen den Körper zum Ziel. Bisher löschte diese Zeile die Vorgabe in jedem Takt,
	# der Spieler blieb in Laufrichtung und der Ball zog beim Abschlag zur Körperseite weg.
	if not (sel.action in FACE_ACTIONS):
		sel.cmd_face = Vector2.ZERO
	if sim.phase == MatchSim.Phase.SET_PIECE and sel.locked:
		sel.cmd_face = mv if mv.length() > 0.2 else sel.dir()
	if has_ball:
		_with_ball(dt, mv, pass_h, shot_h, pass_rel, shot_rel)
	else:
		_clear()
		if sim.phase != MatchSim.Phase.PLAY:
			return
		_no_ball(mv)

## Karriere: Auf der Bank, auf dem Weg dorthin oder als Torwart übernimmt die KI.
func _career_ready() -> bool:
	if not career.active or career.leaving or career.is_keeper():
		career.human_control = false
		_clear()
		return false
	if sel != career or not career.human_control:
		_select(career)
	return true

## Karriere: Die Passtaste fordert den Ball vom Mitspieler.
func _call_for_pass() -> void:
	var o := sim.ball.owner
	if o != null and o.team == team and o != sel and not o.is_keeper() and sim.can_act(o):
		sim.pass_to_point(o, Rink.constrain(sel.pos + sel.vel * 0.4, 0.9), 0.6, false, sel, 0.5)

func _no_ball(mv: Vector2) -> void:
	var incoming := sim.ball.pass_to == sel
	if incoming:
		# Annahme: Der Spieler öffnet sich zum Ball, von hinten kommende Pässe springen sonst eher weg.
		var bp := Vector2(sim.ball.pos.x, sim.ball.pos.z)
		if bp.distance_to(sel.pos) > 0.8 and sel.action == "" and not sel.ot_armed:
			sel.cmd_face = bp - sel.pos
		# Schuss beim ankommenden Pass: Direktabnahme, das Loslassen legt das Timing fest.
		if _take("shot"):
			_ot_pending = true
			sim.arm_one_timer(sel, _shot_target(mv), 0.9, _ot_quality())
		return
	_ot_pending = false
	if career != null:
		if _take("pass"):
			_call_for_pass()
	elif _take("switch") or _take("pass"):
		_switch_smart(mv)
	if _take("shot"):
		sim.tackle(sel)
	if _take("lob"):
		sim.block(sel)

## Timing: Wer drückt, wenn der Ball etwa 0,18 s entfernt ist, trifft ihn sauber.
func _ot_quality() -> float:
	var d := Vector2(sim.ball.pos.x, sim.ball.pos.z).distance_to(sel.blade_point())
	var eta := d / maxf(sim.ball.speed2d(), 1.0)
	return clampf(1.0 - absf(eta - 0.18) * 2.2, 0.2, 1.0)

func _with_ball(dt: float, mv: Vector2, pass_h: bool, shot_h: bool, pass_rel: bool, shot_rel: bool) -> void:
	# Zorro: Taste halten trägt, Schusstaste schließt ab, Loslassen legt den Ball ab.
	if sel.in_zorro():
		sel.zorro_hold = _btn("zorro") or _flick == "zorro"
		if sel.action == "zorro_carry" and _take("shot"):
			sim.moves.zorro_shot(sel, _shot_target(mv, true), 0.85)
		if sel.action == "zorro_carry" and _take("pass"):
			_do_pass(mv, 0.5, false, false)
		return
	if sel.action == "shot_fake" and _take("shot"):
		sel.cancel_action()
	if not sim.can_act(sel):
		return
	if charge_kind == "" and sim.moves.can(sel):
		if _take("zorro"):
			if sim.moves.zorro_lift(sel):
				return
		if _take("bauer"):
			if sim.moves.bauer(sel):
				return
		if _take("shot_fake"):
			if sim.moves.shot_fake(sel, _shot_target(mv)):
				return
		if _take("backhand"):
			var bk := ShotModel.power_for_charge("backhand", 0.7)
			sim.shoot(sel, _shot_target(mv), bk, "backhand", ShotModel.timing_for_charge(0.7), assist_shot)
			return
		if _take("spin"):
			if sim.moves.spin(sel):
				return
		if _take("drag"):
			if sim.moves.drag(sel, _lateral(mv)):
				return
		if _take("tunnel"):
			if sim.moves.tunnel(sel, _lateral(mv)):
				return
	if charge_kind == "":
		if _take("pass"):
			charge_kind = "pass"
			charge = 0.0
		elif _take("shot"):
			charge_kind = "shot"
			charge = 0.0
	if charge_kind != "":
		charge = minf(charge + dt / CHARGE_TIME, 1.15)
		_face_charge(mv)
	# Pass während der Schussaufladung: Schussfinte.
	if charge_kind == "shot" and _move_open("shot_fake") and (_take("pass") or _take("shot_fake")):
		sim.moves.shot_fake(sel, _shot_target(mv))
		_clear()
		return
	if charge_kind == "pass" and (pass_rel or not pass_h):
		_do_pass(mv, charge, false, false)
		_clear()
	elif charge_kind == "shot" and (shot_rel or not shot_h):
		_do_shot(mv, charge)
		_clear()
	elif charge_kind == "" and _take("lob"):
		_do_pass(mv, 0.6, true, false)
	elif charge_kind == "" and _take("through"):
		_do_pass(mv, 0.7, false, true)
	elif charge_kind == "" and _take("bank"):
		_do_bank(mv)

## Beim Aufladen dreht sich der Spieler schon zum Ziel: Er holt sichtbar Richtung Tor oder Mitspieler aus,
## und beim Abschlag zeigen Körper und Schaufel dorthin, wohin der Ball soll.
func _face_charge(mv: Vector2) -> void:
	var to := Vector2.ZERO
	if charge_kind == "shot":
		var t := _shot_target(mv)
		to = Vector2(t.x, t.z) - sel.pos
	elif charge_kind == "pass":
		var m := _pass_target(mv if mv.length() > 0.2 else sel.dir())
		if m != null:
			to = m.pos - sel.pos
	if to.length() > 0.5:
		sel.cmd_face = to

## Stick quer zur Laufrichtung gibt die Seite an, ohne Eingabe die freie Seite.
func _lateral(mv: Vector2) -> float:
	if mv.length() > 0.3:
		var s := mv.dot(sel.left())
		if absf(s) > 0.2:
			return signf(s)
	var q := sim.nearest_opp_player(sel)
	if q != null:
		return -1.0 if (q.pos - sel.pos).dot(sel.left()) > 0.0 else 1.0
	return 1.0

func _clear() -> void:
	charge = -1.0
	charge_kind = ""

## Ziel am Tor: Der Stick quer zur Angriffsrichtung wählt stufenlos die Stelle zwischen den Pfosten,
## ohne Eingabe nimmt der Schütze die offene Ecke gegenüber dem Torwart. Die Schusshilfe zieht nur
## noch leicht zur offenen Ecke, damit gewählte Ziele auch gewählt bleiben.
func _shot_target(mv: Vector2, high := false) -> Vector3:
	var side: int = sim.attack_side(team)
	var k := sim.keeper(1 - team)
	var z: float
	var pick := k.pos.y
	var auto := -signf(pick) * 0.5 if absf(pick) > 0.1 else (0.5 if sel.pos.y < 0.0 else -0.5)
	var aimed := absf(mv.y) > AIM_DEAD
	if aimed:
		var u := clampf((absf(mv.y) - AIM_DEAD) / (AIM_FULL - AIM_DEAD), 0.0, 1.0)
		z = signf(mv.y) * u * AIM_EDGE
	else:
		z = auto
	if k.active:
		z = lerpf(z, auto, clampf(assist_shot, 0.0, 1.0) * (0.15 if aimed else 0.35))
	return Vector3(side * Rink.GOAL_X, 0.95 if high else 0.3, z)

## Ziel des laufenden Schusses mit Höhe aus der Aufladung, für die Anzeige am Tor. INF ohne Schuss.
func aim_shot() -> Vector3:
	if not show_aim or charge_kind != "shot" or sel == null or sim.ball.owner != sel:
		return Vector3.INF
	var t := _shot_target(aim_mv)
	t.y = _shot_height(charge)
	return t

## Wer den Pass bekäme, wenn jetzt abgespielt würde. Nur mit Ball und ohne laufenden Schuss.
func aim_receiver() -> SimPlayer:
	if not show_aim or sel == null or sim.ball.owner != sel or charge_kind == "shot" or sel.busy():
		return null
	return _pass_target(aim_mv if aim_mv.length() > 0.2 else sel.dir())

static func _shot_height(c: float) -> float:
	return lerpf(0.14, 0.95, clampf(c, 0.0, 1.0)) + maxf(0.0, c - 1.0) * 3.0

## Schussart aus Haltedauer, Rückhand aus der Lage des Ziels, Abzug beim Loslassen.
func _do_shot(mv: Vector2, c: float) -> void:
	var t := _shot_target(mv)
	t.y = _shot_height(c)
	var to := Vector2(t.x, t.z) - sel.pos
	var backhand := to.normalized().dot(-sel.left()) > 0.72 and to.length() < 9.0
	var space := sim.nearest_opponent(sel) > 2.0
	var kind := ShotModel.kind_for_charge(c, backhand, space)
	sim.shoot(sel, t, ShotModel.power_for_charge(kind, c), kind, ShotModel.timing_for_charge(c), assist_shot)

func _do_pass(mv: Vector2, c: float, lob: bool, through: bool) -> void:
	var d := mv if mv.length() > 0.2 else sel.dir()
	var m := _pass_target(d)
	if m == null:
		var tgt := Rink.constrain(sel.pos + d.normalized() * lerpf(6.0, 16.0, clampf(c, 0.0, 1.0)), 1.0)
		sim.pass_to_point(sel, tgt, c, lob, null, assist_pass)
		return
	var dist := sel.pos.distance_to(m.pos)
	var t := dist / 13.0
	var lead := m.pos + m.vel * t
	if through:
		lead += Vector2(sim.attack_side(team), 0) * 3.5
		m.run_to = Rink.constrain(lead, 0.9)
		m.run_until = sim.time + 1.5
		m.cmd_sprint = true
	sim.pass_to_point(sel, Rink.constrain(lead, 0.9), c, lob, m, assist_pass)

func _do_bank(mv: Vector2) -> void:
	var d := mv if mv.length() > 0.2 else sel.dir()
	var m := _pass_target(d)
	if m == null:
		return
	sim.bank_pass(sel, m, m.pos + m.vel * 0.5, assist_pass)

func _pass_target(d: Vector2) -> SimPlayer:
	var best: SimPlayer = null
	var best_s := -1e9
	var n := d.normalized()
	for m: SimPlayer in sim.ice[team]:
		if m == sel or m.leaving:
			continue
		var to := m.pos - sel.pos
		var l := to.length()
		if l < 1.5:
			continue
		var s := n.dot(to / l) * (2.2 + 1.6 * assist_pass) - l * 0.06
		if s > best_s:
			best_s = s
			best = m
	return best if best_s > 0.2 else null

## Abwurf: Der Mensch steuert den Torwart, solange er den Ball hält.
func _throw(mv: Vector2) -> void:
	var k := sim.keeper(team)
	if sel != k:
		_select(k)
	k.cmd_move = Vector2.ZERO
	if k.action == "g_throw" or k.action == "g_roll":
		return
	var d := mv if mv.length() > 0.2 else Vector2(sim.attack_side(team), 0)
	var m := _pass_target_from(k, d)
	if _take("pass"):
		_release_keeper(k, m, d, "roll")
	elif _take("lob") or _take("shot"):
		_release_keeper(k, m, d, "throw")

func _pass_target_from(k: SimPlayer, d: Vector2) -> SimPlayer:
	var best: SimPlayer = null
	var best_s := 0.3
	var n := d.normalized()
	for m: SimPlayer in sim.ice[team]:
		var to := m.pos - k.pos
		var l := to.length()
		if l < 1.5:
			continue
		var s := n.dot(to / l) * 3.0 - l * 0.03
		if s > best_s:
			best_s = s
			best = m
	return best

func _release_keeper(k: SimPlayer, m: SimPlayer, d: Vector2, mode: String) -> void:
	var at := Rink.constrain(k.pos + d.normalized() * 10.0, 1.0)
	if m != null:
		at = Rink.constrain(m.pos + m.vel * 0.5, 0.9)
	sim.keepers.throw_to(k, at, mode, m)

## Strafschuss gegen sich: Der Mensch steht im Tor, Stick führt, Schusstaste hechtet.
func _penalty_keeper(mv: Vector2) -> void:
	var k := sim.keeper(team)
	if not k.active:
		return
	if sel != k:
		_select(k)
	k.cmd_move = mv
	k.cmd_face = Vector2(sim.ball.pos.x, sim.ball.pos.z) - k.pos
	if sim.phase == MatchSim.Phase.PENALTY_SHOT or sim.phase == MatchSim.Phase.SHOOTOUT:
		if _take("shot") and absf(mv.y) > 0.2:
			sim.keepers.human_dive(k, signf(mv.y))

## Vorhersehbarer Wechsel: Bei Stickeingabe der Spieler in Stickrichtung, sonst wer zuerst am Ball ist.
func _switch_smart(mv: Vector2) -> void:
	if switch_lock > 0.0 or career != null:
		return
	switch_lock = SWITCH_LOCK
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var best: SimPlayer = null
	var best_s := 1e9
	for m: SimPlayer in sim.ice[team]:
		if m == sel or m.leaving:
			continue
		var s: float = sim.ai[team]._reach_time(m, b)
		if mv.length() > 0.4:
			var to := m.pos - sel.pos
			if to.length() > 0.1:
				s -= to.normalized().dot(mv.normalized()) * 1.5
		if s < best_s:
			best_s = s
			best = m
	if best != null:
		_select(best)

func _force_switch() -> void:
	if career != null:
		return
	switch_lock = 0.0
	_switch_smart(Vector2.ZERO)
