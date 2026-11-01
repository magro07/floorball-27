class_name TouchMenu
extends Node
## Menüs mit dem Finger: Tippen wird zum Mausklick, Ziehen scrollt Listen. So löst Scrollen nie
## aus Versehen eine Kachel aus. Liegt ein Tipp knapp neben einer Schaltfläche, zählt die nächste.

const TAP_MOVE := 26.0
const SNAP := 44.0  ## Fangradius in virtuellen Pixeln

var _finger := -1
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _scroll: ScrollContainer
var _queue: Array[InputEvent] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## Während des Spiels gehört der Bildschirm dem TouchPad.
func _pad_owns_screen() -> bool:
	var m: Match = Platform.match_node
	return m != null and m.hud != null and m.hud.pause == null and m.hud.board == null

func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag) or _pad_owns_screen():
		return
	# Die GUI nähme den Finger sonst selbst an: Ein Tipp wirkte doppelt, Scrollen löste Kacheln aus.
	get_viewport().set_input_as_handled()
	if e is InputEventScreenTouch:
		if e.pressed and _finger < 0:
			_finger = e.index
			_start = e.position
			_last = e.position
			_moved = false
			_scroll = null if Platform.editor_open else _scroll_at(e.position)
		elif not e.pressed and e.index == _finger:
			_finger = -1
			if not _moved:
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

func _tap(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	_queue.append(m)
	for down: bool in [true, false]:
		var b := InputEventMouseButton.new()
		b.position = p
		b.global_position = p
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		_queue.append(b)

## Eines je Bild: Der Hover muss ankommen, bevor der Klick folgt.
func _process(_dt: float) -> void:
	if _queue.is_empty():
		return
	get_viewport().push_input(_queue.pop_front(), true)
