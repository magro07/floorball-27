class_name TouchPad
extends CanvasLayer
## Virtuelles Gamepad der Partie: Stick links, Tasten rechts, Wischen für Schüsse. Alles geht als
## Joypad-Ereignis über Input.parse_input_event, human_controller.gd merkt keinen Unterschied.
## Ohne Partie (m == null) zeigt die Ebene nur die Anordnung für touch_editor.gd.

const DEADZONE := 0.1
const STICK_RADIUS := 118.0
const STICK_ZONE := 0.42  ## Linker Anteil der Breite, in dem der Stick dem Daumen folgt
const SWIPE_MIN := 70.0
const SWIPE_FULL := 400.0
const SWIPE_TIME := 0.45
const FLICK_MIN := 42.0

## id, Pad-Taste, Beschriftung mit Ball, ohne Ball, Standardlage (Anteil der Safe Area), Radius.
## Stick und Moves haben keine einfache Taste: siehe _press und _flick.
const LAYOUT := [
	{"id": "stick", "btn": -1, "on": "", "off": "", "pos": Vector2(0.15, 0.72), "r": 118.0},
	{"id": "shot", "btn": JOY_BUTTON_X, "on": "SCHUSS", "off": "STOCK", "pos": Vector2(0.925, 0.76), "r": 100.0},
	{"id": "pass", "btn": JOY_BUTTON_A, "on": "PASS", "off": "WECHSEL", "pos": Vector2(0.80, 0.86), "r": 88.0},
	{"id": "lob", "btn": JOY_BUTTON_B, "on": "LUPFER", "off": "BLOCK", "pos": Vector2(0.945, 0.44), "r": 70.0},
	{"id": "through", "btn": JOY_BUTTON_Y, "on": "STEIL", "off": "STEIL", "pos": Vector2(0.84, 0.56), "r": 70.0},
	{"id": "sprint", "btn": JOY_BUTTON_RIGHT_SHOULDER, "on": "SPRINT", "off": "SPRINT", "pos": Vector2(0.685, 0.88), "r": 70.0},
	{"id": "switch", "btn": JOY_BUTTON_LEFT_SHOULDER, "on": "WECHSEL", "off": "WECHSEL", "pos": Vector2(0.055, 0.36), "r": 66.0},
	{"id": "moves", "btn": JOY_BUTTON_RIGHT_STICK, "on": "MOVE", "off": "MOVE", "pos": Vector2(0.70, 0.66), "r": 66.0},
	{"id": "pause", "btn": JOY_BUTTON_START, "on": "II", "off": "II", "pos": Vector2(0.5, 0.075), "r": 50.0},
]

var game: Match
var hc: HumanController
var edit := false
var selected := ""
var canvas: Control
var opacity := 0.55
var scale_all := 1.0
var place := {}  ## id -> Mitte in virtuellen Pixeln
var radius := {}
var _touch := {}  ## Finger -> {kind, id, start, t, pos}
var _held := {}
var _axis := Vector2.ZERO
var _knob := Vector2.ZERO
var _base := Vector2.ZERO
var _aim := 0.0
var _shot_step := 0
var _shot_power := 0.0
var _shot_wait := 0
var _label_t := 0.0
var has_ball := false

func _init(m: Match = null) -> void:
	game = m
	layer = 7

func _ready() -> void:
	if game != null:
		hc = game.humans[0]
		game.hud.hint.modulate.a = 0.0  # Tastenhinweis des Anpfiffs: Die Tasten stehen beschriftet im Bild
	process_mode = Node.PROCESS_MODE_ALWAYS
	canvas = _Canvas.new()
	canvas.pad = self
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	load_layout()
	get_viewport().size_changed.connect(load_layout)

# ---------------------------------------------------------------- Anordnung

## Lage als Anteil der Safe Area: Dieselbe Anordnung passt auf 16:9 wie auf 21:9.
func load_layout() -> void:
	var s: Dictionary = Game.settings.get("touch", {})
	var saved: Dictionary = s.get("place", {})
	var sizes: Dictionary = s.get("size", {})
	opacity = float(s.get("opacity", 0.55))
	scale_all = float(s.get("scale", 1.0))
	var r := Platform.safe_rect()
	for c: Dictionary in LAYOUT:
		var p: Vector2 = c.pos
		var a: Variant = saved.get(c.id)
		if a is Array and a.size() == 2:
			p = Vector2(a[0], a[1])
		place[c.id] = _inside(r.position + r.size * p, c.r * scale_all, r)
		radius[c.id] = float(c.r) * float(sizes.get(c.id, 1.0)) * (1.0 if c.id == "pause" else scale_all)
	_base = place.stick
	_knob = _base
	if canvas != null:
		canvas.queue_redraw()

func _inside(p: Vector2, rad: float, r: Rect2) -> Vector2:
	return p.clamp(r.position + Vector2.ONE * rad, r.end - Vector2.ONE * rad)

func save_layout() -> void:
	var r := Platform.safe_rect()
	var saved := {}
	for id: String in place:
		var a: Vector2 = (place[id] - r.position) / r.size
		saved[id] = [a.x, a.y]
	var old: Dictionary = Game.settings.get("touch", {})
	Game.set_setting("touch", {"place": saved, "size": old.get("size", {}), "opacity": opacity, "scale": scale_all})

func reset_layout() -> void:
	Game.set_setting("touch", {})
	load_layout()

func grow(id: String, d: float) -> void:
	var old: Dictionary = Game.settings.get("touch", {})
	var sizes: Dictionary = old.get("size", {})
	if id == "":
		scale_all = clampf(scale_all + d, 0.7, 1.4)
		old["scale"] = scale_all
	else:
		sizes[id] = clampf(float(sizes.get(id, 1.0)) + d, 0.7, 1.5)
		old["size"] = sizes
	Game.settings["touch"] = old
	load_layout()

# ---------------------------------------------------------------- Eingabe

func _visible_now() -> bool:
	if edit:
		return true
	if game == null or game.hud == null:
		return false
	return game.hud.pause == null and game.hud.board == null

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if _visible_now():
				_down(e.index, e.position)
		else:
			_up(e.index, e.position)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position)

func _hit(p: Vector2) -> String:
	var best := ""
	var best_d := 1e9
	for c: Dictionary in LAYOUT:
		if c.id == "stick":
			continue
		var d: float = p.distance_to(place[c.id])
		if d < radius[c.id] * 1.12 and d < best_d:
			best = c.id
			best_d = d
	return best

func _down(i: int, p: Vector2) -> void:
	if edit:
		var id := _hit(p)
		if id == "" and p.distance_to(place.stick) < radius.stick:
			id = "stick"
		selected = id
		if id != "":
			_touch[i] = {"kind": "move", "id": id, "off": place[id] - p}
		canvas.queue_redraw()
		return
	var id := _hit(p)
	if id != "":
		_touch[i] = {"kind": "btn", "id": id, "start": p, "pos": p}
		_press(id, true)
	elif p.x < get_viewport().get_visible_rect().size.x * STICK_ZONE and p.y > 90.0:
		if _stick_finger() >= 0:
			return
		_base = p
		_knob = p
		_touch[i] = {"kind": "stick"}
		_set_axis(Vector2.ZERO)
	else:
		_touch[i] = {"kind": "swipe", "start": p, "t": Time.get_ticks_msec()}
	get_viewport().set_input_as_handled()
	canvas.queue_redraw()

func _stick_finger() -> int:
	for i: int in _touch:
		if _touch[i].kind == "stick":
			return i
	return -1

func _drag(i: int, p: Vector2) -> void:
	if not _touch.has(i):
		return
	var t: Dictionary = _touch[i]
	match t.kind:
		"move":
			var r := Platform.safe_rect()
			place[t.id] = _inside(p + t.off, radius[t.id], r)
		"stick":
			var d := (p - _base).limit_length(STICK_RADIUS * scale_all)
			_knob = _base + d
			var v := d / (STICK_RADIUS * scale_all)
			_set_axis(v if v.length() > DEADZONE else Vector2.ZERO)
		"btn":
			t.pos = p
			if t.id == "moves":
				_flick(p - t.start)
	canvas.queue_redraw()

func _up(i: int, p: Vector2) -> void:
	if not _touch.has(i):
		return
	var t: Dictionary = _touch[i]
	_touch.erase(i)
	match t.kind:
		"move":
			save_layout()
		"stick":
			_base = place.stick
			_knob = _base
			_set_axis(Vector2.ZERO)
		"btn":
			if t.id == "moves":
				_flick(Vector2.ZERO)
			_press(t.id, false)
		"swipe":
			_swipe(p - t.start, (Time.get_ticks_msec() - int(t.t)) / 1000.0)
	canvas.queue_redraw()

## Die Moves-Taste: Tippen dreht, Ziehen wirkt wie der rechte Stick (oben Zorro, unten Tunnel, Seite Drag).
func _flick(d: Vector2) -> void:
	var v := d.normalized() if d.length() >= FLICK_MIN else Vector2.ZERO
	_motion(JOY_AXIS_RIGHT_X, v.x)
	_motion(JOY_AXIS_RIGHT_Y, v.y)

func _swipe(d: Vector2, secs: float) -> void:
	if d.length() < SWIPE_MIN or secs > SWIPE_TIME or _shot_step != 0:
		return
	_shot_power = lerpf(0.35, 1.0, clampf((d.length() - SWIPE_MIN) / (SWIPE_FULL - SWIPE_MIN), 0.0, 1.0))
	_aim = signf(d.y) if absf(d.y) > absf(d.x) * 0.35 else 0.0
	_shot_step = 1
	_shot_wait = 0

## Der Schuss läuft über dieselbe Taste wie am Pad. Nur die Ladung kommt aus der Wischlänge,
## sonst müsste man erst lange halten und danach wischen.
func _shot_steps() -> void:
	match _shot_step:
		1:
			if _aim != 0.0:
				_motion(JOY_AXIS_LEFT_Y, _aim)
			_button(JOY_BUTTON_X, true)
			_shot_step = 2
		2:
			_shot_wait += 1
			if hc.charge_kind == "shot" or _shot_wait > 8:
				if hc.charge_kind == "shot":
					hc.charge = _shot_power
				_button(JOY_BUTTON_X, false)
				_shot_step = 3
		3:
			_motion(JOY_AXIS_LEFT_Y, _axis.y)
			_shot_step = 0

func _press(id: String, down: bool) -> void:
	for c: Dictionary in LAYOUT:
		if c.id == id and c.btn >= 0:
			_button(c.btn, down)
	_held[id] = down

func _button(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = Platform.VIRTUAL_DEVICE
	e.button_index = b as JoyButton
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)

func _motion(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = Platform.VIRTUAL_DEVICE
	e.axis = axis as JoyAxis
	e.axis_value = value
	Input.parse_input_event(e)

func _set_axis(v: Vector2) -> void:
	if v.x != _axis.x:
		_motion(JOY_AXIS_LEFT_X, v.x)
	if v.y != _axis.y:
		_motion(JOY_AXIS_LEFT_Y, v.y)
	_axis = v

## Geht das Menü auf, darf kein Finger in der Luft hängen bleiben.
func release_all() -> void:
	for i: int in _touch.keys():
		_up(i, Vector2.ZERO)
	_touch.clear()

func _process(dt: float) -> void:
	var on := _visible_now()
	canvas.visible = on
	if edit or game == null:
		return
	if not on:
		if not _touch.is_empty():
			release_all()
		return
	if _shot_step != 0:
		_shot_steps()
	_label_t -= dt
	if _label_t <= 0.0:
		_label_t = 0.12
		var now := hc.sel != null and game.sim.ball.owner == hc.sel
		if now != has_ball:
			has_ball = now
			canvas.queue_redraw()

class _Canvas extends Control:
	var pad: TouchPad

	func _draw() -> void:
		var a := pad.opacity
		var ring := Color(UI.CHALK, a)
		var r: float = pad.radius.stick
		draw_circle(pad._base, r, Color(UI.CARBON, a * 0.45))
		draw_arc(pad._base, r, 0.0, TAU, 56, ring, 3.0, true)
		draw_circle(pad._knob, r * 0.42, Color(UI.CHALK, a * 0.8))
		var f := UI.font("Bold")
		for c: Dictionary in TouchPad.LAYOUT:
			if c.id == "stick":
				continue
			var p: Vector2 = pad.place[c.id]
			var rad: float = pad.radius[c.id]
			var down: bool = pad._held.get(c.id, false)
			var fill := Color(UI.VOLT, a) if down else Color(UI.CARBON, a * 0.6)
			draw_circle(p, rad, fill)
			var edge := UI.VOLT if pad.selected == c.id else ring
			draw_arc(p, rad, 0.0, TAU, 48, edge, 3.0, true)
			var t: String = c.on if pad.has_ball or pad.edit else c.off
			var size_px := 25 if t.length() > 5 else 29
			var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
			draw_string(f, p + Vector2(-w * 0.5, size_px * 0.34), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, UI.CARBON if down else Color(UI.CHALK, minf(1.0, a + 0.4)))
