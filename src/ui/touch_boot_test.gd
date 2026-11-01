class_name TouchBootTest
extends Node
## Erster Start wie auf dem Telefon, ohne Entwicklermodus: Willkommen-Abfrage und Hauptmenü mit
## simulierten Fingern. Aufruf: -- --touch --touchboot --profil=<leerer Ordner>

var failed := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _ok(what: String, good: bool, note := "") -> void:
	if not good:
		failed += 1
	print("%s %s %s" % ["ok  " if good else "FEHL", what, note])

func _win(p: Vector2) -> Vector2:
	return p * (Vector2(get_window().size) / get_viewport().get_visible_rect().size)

func _touch(p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = _win(p)
	e.pressed = down
	Input.parse_input_event(e)

## Mit unruhigem Finger: Bewegung über die Tipp-Grenze hinaus, wie sie auf dem Glas vorkommt.
func _tap(c: Control, shake := 32.0) -> void:
	var p := c.get_global_rect().get_center()
	_touch(p, true)
	await get_tree().process_frame
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = _win(p + Vector2(shake, 6))
	Input.parse_input_event(d)
	await get_tree().process_frame
	await get_tree().process_frame
	_touch(p, false)
	for i in 8:
		await get_tree().process_frame

func _find_box(n: Node) -> ConfirmBox:
	for c in n.get_children():
		if c is ConfirmBox:
			return c
		var r := _find_box(c)
		if r != null:
			return r
	return null

func _tile(n: Node, title: String) -> MenuTile:
	for c in n.get_children():
		if c is MenuTile and c.title == title:
			return c
		var r := _tile(c, title)
		if r != null:
			return r
	return null

func _run() -> void:
	var host: Node = get_tree().current_scene
	var box: ConfirmBox
	for i in 600:
		await get_tree().process_frame
		box = _find_box(host)
		if box != null:
			break
	var win := get_window()
	print("     Fenster %s, Inhalt %s, sichtbar %s, Modus %d, dev %s" % [win.size, win.content_scale_size, get_viewport().get_visible_rect().size, win.mode, Game.dev_mode])
	_ok("Willkommen erscheint", box != null)
	if box == null:
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.6).timeout
	Platform._menu.hover = false  # So wie Android: Keine Maus, kein Hover
	var later := _tile(box, "SPÄTER")
	_ok("Taste vorhanden", later != null)
	await _tap(later)
	await get_tree().create_timer(0.5).timeout
	_ok("Willkommen geht zu", not is_instance_valid(box))
	_ok("Abfrage gilt als gesehen", bool(Game.settings.tutorial_done))
	var intro := _tile(host.screen, "EINFÜHRUNG")
	_ok("Kachel vorhanden", intro != null)
	await _tap(intro)
	await get_tree().create_timer(0.8).timeout
	_ok("Lieblingsteam wird gefragt", host.screen is ScreenTeams)
	var card: TeamCard = host.screen.cards[2]
	var pick: String = Game.teams[card.idx].name
	await _tap(card, 14.0)  # In Listen scrollt eine größere Bewegung
	await get_tree().create_timer(6.0).timeout
	_ok("Lieblingsteam gespeichert", String(Game.settings.favorite_team) == pick, pick)
	_ok("Einführung startet", host.match_node != null)
	_ok("Einführung läuft mit dem Lieblingsteam", host.match_node != null and String(host.match_node.sim.teams[0].name) == pick)
	print("Start-Test: %d Fehler" % failed)
	get_tree().quit(1 if failed > 0 else 0)
