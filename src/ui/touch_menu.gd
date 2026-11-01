class_name TouchMenu
extends Node
## Menüs mit dem Finger: Erst beim Loslassen wird ein Tipp an die GUI gegeben, Ziehen scrollt Listen.
## So löst Scrollen nie aus Versehen eine Kachel aus. Liegt ein Tipp knapp neben einer Schaltfläche,
## zählt die nächste. Debug-Pakete zeigen oben eine Diagnosezeile.

const TAP_MOVE := 26.0
const SNAP := 44.0  ## Fangradius in virtuellen Pixeln

var _finger := -1
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _scroll: ScrollContainer
var _queue: Array[InputEvent] = []
var _pushing := false
var hover := true  ## Test: ohne Mausbewegung prüfen, dass der Tipp keinen Hover braucht
var _diag: Label
var _touches := 0
var _last_tap := Vector2(-1, -1)
var _diag_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.is_debug_build() and (OS.has_feature("mobile") or "--touchboot" in OS.get_cmdline_user_args()):
		var layer := CanvasLayer.new()
		layer.layer = 128
		add_child(layer)
		_diag = Label.new()
		_diag.position = Vector2(60, 2)
		_diag.add_theme_font_size_override("font_size", 20)
		_diag.add_theme_color_override("font_outline_color", Color.BLACK)
		_diag.add_theme_constant_override("outline_size", 6)
		layer.add_child(_diag)

## Während des Spiels gehört der Bildschirm dem TouchPad.
func _pad_owns_screen() -> bool:
	var m: Match = Platform.match_node
	return m != null and m.hud != null and m.hud.pause == null and m.hud.board == null

func _input(e: InputEvent) -> void:
	if _pushing or not (e is InputEventScreenTouch or e is InputEventScreenDrag) or _pad_owns_screen():
		return
	# Die GUI nähme den Finger sonst selbst an: Ein Tipp wirkte doppelt, Scrollen löste Kacheln aus.
	get_viewport().set_input_as_handled()
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches += 1
		if e.pressed and _finger < 0:
			_finger = e.index
			_start = e.position
			_last = e.position
			_moved = false
			_scroll = null if Platform.editor_open else _scroll_at(e.position)
		elif not e.pressed and e.index == _finger:
			_finger = -1
			# Wo es nichts zu scrollen gibt, zählt auch ein unruhiger Finger als Tipp.
			if not _moved or _scroll == null:
				_tap(_snap(e.position))
	elif e is InputEventScreenDrag and e.index == _finger:
		if e.position.distance_to(_start) > TAP_MOVE:
			_moved = true
		if _moved and _scroll != null:
			_scroll.scroll_vertical -= int(e.position.y - _last.y)
		_last = e.position

func _scroll_at(p: Vector2) -> ScrollContainer:
	var hit := get_viewport().get_tree().root
	return _find_scroll(hit, p)

func _find_scroll(n: Node, p: Vector2) -> ScrollContainer:
	for i in range(n.get_child_count() - 1, -1, -1):
		var c := n.get_child(i)
		if c is CanvasItem and not c.visible:
			continue
		var r := _find_scroll(c, p)
		if r != null:
			return r
		if c is ScrollContainer and c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return c
	return null

## Nächste Schaltfläche, wenn der Finger keine getroffen hat.
func _snap(p: Vector2) -> Vector2:
	var best := p
	var best_d := SNAP
	for b: Button in _buttons(get_tree().root, []):
		var r := b.get_global_rect()
		if r.has_point(p):
			return p
		var d := Vector2(maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x), maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)).length()
		if d < best_d:
			best_d = d
			best = p.clamp(r.position + Vector2(6, 6), r.end - Vector2(6, 6))
	return best

func _buttons(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is CanvasItem and not c.visible:
			continue
		if c is Button and not c.disabled and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			out.append(c)
		_buttons(c, out)
	return out

## Die Mausbewegung setzt nur den Fokus. Geklickt wird mit dem Touch-Ereignis, das Godots
## Schaltflächen auch ohne Hover annehmen: Android meldet nie, dass eine Maus im Fenster ist.
func _tap(p: Vector2) -> void:
	_last_tap = p
	if hover:
		var m := InputEventMouseMotion.new()
		m.position = p
		m.global_position = p
		_queue.append(m)
	for down: bool in [true, false]:
		var t := InputEventScreenTouch.new()
		t.position = p
		t.pressed = down
		_queue.append(t)

## Eines je Bild: Der Fokus muss ankommen, bevor der Tipp folgt.
func _process(dt: float) -> void:
	_show_diag(dt)
	if _queue.is_empty():
		return
	_pushing = true
	get_viewport().push_input(_queue.pop_front(), true)
	_pushing = false

func _show_diag(dt: float) -> void:
	if _diag == null:
		return
	_diag_t -= dt
	if _diag_t > 0.0:
		return
	_diag_t = 0.25
	var win := get_window()
	var focus := get_viewport().gui_get_focus_owner()
	var screen: Variant = get_tree().current_scene.get("screen") if get_tree().current_scene != null else null
	_diag.text = "Touch %d · Tipp %s · %s · %s · %d fps · %s/%s" % [_touches, Vector2i(_last_tap),
		"kein Fokus" if focus == null else str(focus.name),
		screen.get_script().get_global_name() if screen != null else "-",
		Engine.get_frames_per_second(), win.size, win.content_scale_size]
