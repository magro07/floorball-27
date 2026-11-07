class_name ScreenSettings
extends Screen
## Einstellungen. Alles wirkt sofort und wird gespeichert. in_match blendet aus, was erst
## in der nächsten Partie gilt.

const TABS := ["Spiel", "Grafik", "Ton", "Anzeige", "Tasten", "Moves"]

var in_match := false
var tabs: TabStrip
var list: VBoxContainer
var info_head: Label
var info_text: Label
var first: Control
var capture: _Capture
var start_tab := 0

func _init(match_running := false, tab := 0) -> void:
	super()
	in_match = match_running
	start_tab = tab
	plate_blur = 4.5
	plate_dim = 0.82

func build() -> void:
	set_head("EINSTELLUNGEN", "Änderungen wirken sofort")
	# Touch: Belegung und Moves gibt es dort nicht, die Tasten stehen unter „Steuerung“.
	tabs = TabStrip.new(TABS.slice(0, 4) if Platform.touch else TABS, start_tab)
	tabs.changed.connect(_tab)
	body.add_child(tabs)
	body.add_child(UI.spacer(16))
	var row := UI.grow(UI.hbox(26), true, true)
	body.add_child(row)
	var wrap := UI.grow(ScrollContainer.new(), true, true) as ScrollContainer
	wrap.follow_focus = true
	wrap.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	row.add_child(wrap)
	var pad := UI.grow(UI.margin(10, 8, 14, 8))
	wrap.add_child(pad)
	list = UI.vbox(8)
	pad.add_child(list)
	var p := _Panel.new()
	p.custom_minimum_size = Vector2(500, 0)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(p)
	var m := UI.margin(40, 28, 36, 30)
	m.set_anchors_preset(Control.PRESET_TOP_WIDE)
	p.add_child(m)
	var v := UI.vbox(10)
	m.add_child(v)
	info_head = UI.label("", UI.SIZE_LEAD, UI.VOLT, "ExtraBoldItalic")
	info_text = UI.label("", UI.SIZE_BODY - 2, UI.CHALK, "Medium")
	info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(info_head)
	v.add_child(info_text)
	m.minimum_size_changed.connect(func(): p.custom_minimum_size.y = m.get_combined_minimum_size().y)
	_tab(start_tab)

func show_info(t: String, text: String) -> void:
	info_head.text = t
	info_text.text = text

func on_tab(d: int) -> void:
	if capture == null:
		tabs.step(d)

func _tab(i: int) -> void:
	for c in list.get_children():
		c.queue_free()
	first = null
	match i:
		0:
			_game()
		1:
			_video()
		2:
			_sound()
		3:
			_view()
		4:
			_keys("")
		5:
			_keys("move")
	refresh_hints()
	_grab_first.call_deferred()

func first_focus() -> Control:
	return first

func _add(r: Control) -> Control:
	list.add_child(r)
	if first == null:
		first = r
	return r

func _game() -> void:
	var s: Dictionary = Game.settings
	if not in_match:
		_add(OptionRow.choice("Schwierigkeit", Game.LEVELS, int(s.difficulty), func(i: int): Game.set_setting("difficulty", i),
			"Wie stark die CPU-Teams spielen. Amateur verzeiht vieles, Legende nutzt jeden Fehler."))
		var lens: Array = Game.LENGTHS.map(func(x): return "%d Minuten" % roundi(x / 60.0))
		_add(OptionRow.choice("Drittellänge", lens, int(s.length_idx), func(i: int): Game.set_setting("length_idx", i),
			"Echte Spielzeit je Drittel. Die Uhr im Spiel zählt immer 20 Minuten herunter."))
	var cams: Array = Game.CAMERAS.map(func(c): return Game.CAMERA_NAMES[c])
	_add(OptionRow.choice("Kamera", cams, Game.CAMERAS.find(s.camera), func(i: int): Game.set_setting("camera", Game.CAMERAS[i]),
		"TV zeigt das ganze Feld von der Tribüne. Tief ist näher dran. Hinter dem Tor blickt längs in Angriffsrichtung."))
	_add(OptionRow.toggle("Wiederholungen", bool(s.replays), func(b: bool): Game.set_setting("replays", b),
		"Zeigt Tore und große Chancen noch einmal. Aus spart Zeit in kurzen Partien."))
	_add(OptionRow.percent("Schusshilfe", float(s.assist_shot), func(v: float): Game.set_setting("assist_shot", v),
		"Zieht Schüsse aufs Tor. 0 % heißt: Richtung und Timing liegen ganz bei dir."))
	_add(OptionRow.percent("Passhilfe", float(s.assist_pass), func(v: float): Game.set_setting("assist_pass", v),
		"Wie stark Pässe zum Mitspieler in Blickrichtung gezogen werden."))
	_add(OptionRow.toggle("Zielanzeige", bool(s.get("show_aim", true)), func(b: bool): Game.set_setting("show_aim", b),
		"Zeigt beim Schuss ein Zielkreuz am Tor und mit Ball einen Ring unter dem Mitspieler, der den Pass bekäme."))

func _video() -> void:
	var s: Dictionary = Game.settings
	var mob := 1 if Platform.mobile else 0  # Mobilgeräte haben unter Niedrig noch die Mobilstufe -1.
	var levels: Array = (["Mobil"] if Platform.mobile else []) + Array(Game.QUALITIES)
	_add(OptionRow.choice("Grafikstufe", levels, int(s.quality) + mob, func(i: int):
		Game.set_setting("quality", i - mob)
		Game.apply_video(),
		"Hoch: alle Effekte und volles Publikum. Niedrig läuft auch auf der Intel-Grafik. Die ganze Stufe wirkt ab der nächsten Partie."))
	_add(OptionRow.toggle("Vollbild", bool(s.fullscreen), func(b: bool):
		Game.set_setting("fullscreen", b)
		Game.apply_video(),
		"Vollbild nutzt den ganzen Bildschirm, sonst läuft das Spiel im Fenster."))
	_add(OptionRow.choice("Auflösung", Game.RESOLUTIONS, Game.RESOLUTIONS.find(s.resolution), func(i: int):
		Game.set_setting("resolution", Game.RESOLUTIONS[i])
		Game.apply_video(),
		"Im Fenster die Fenstergröße. Im Vollbild die Renderauflösung der 3D-Szene, Menüs bleiben scharf."))

func _sound() -> void:
	var s: Dictionary = Game.settings
	_add(OptionRow.percent("Gesamtlautstärke", float(s.sound), func(v: float): Game.set_setting("sound", v), "Regelt alles zusammen."))
	_add(OptionRow.percent("Musik", float(s.music), func(v: float): Game.set_setting("music", v), "Menümusik und Einlaufmusik."))
	_add(OptionRow.percent("Effekte", float(s.sfx), func(v: float): Game.set_setting("sfx", v), "Ball, Schläger, Pfiffe und Menügeräusche."))
	_add(OptionRow.percent("Publikum", float(s.crowd), func(v: float): Game.set_setting("crowd", v), "Fangesänge, Jubel und Hallenatmosphäre."))

func _view() -> void:
	var s: Dictionary = Game.settings
	_add(OptionRow.toggle("Radar", bool(s.show_radar), func(b: bool): Game.set_setting("show_radar", b),
		"Kleines Spielfeld oben rechts mit allen Spielern und dem Ball."))
	_add(OptionRow.toggle("Spielernamen", bool(s.show_names), func(b: bool): Game.set_setting("show_names", b),
		"Name und Ausdauer über deinem aktiven Spieler. Schusskraft und Passziel bleiben immer sichtbar."))
	if not in_match:
		var fav := Game.favorite_index()
		var f := MenuTile.new("LIEBLINGSTEAM: %s" % (String(Game.teams[fav].name).to_upper() if fav >= 0 else "KEINES"), "", "", Vector2(0, 74), 32)
		f.pressed.connect(func(): host.open(func() -> Screen: return ScreenTeams.new("favorite")))
		f.focus_entered.connect(show_info.bind("Lieblingsteam", "Damit startet das Menü und die Einführung. Jederzeit änderbar."))
		_add(f)
		var t := MenuTile.new("EINFÜHRUNG STARTEN", "", "", Vector2(0, 74), 32)
		t.pressed.connect(func(): host.start_tutorial())
		t.focus_entered.connect(show_info.bind("Einführung", "Lernt dir in wenigen Schritten die Steuerung im echten Spiel."))
		_add(t)

func _keys(group: String) -> void:
	var head := UI.hbox(0)
	var m := UI.margin(30, 0, 30, 0)
	m.add_child(head)
	head.add_child(UI.grow(UI.label("AKTION", UI.SIZE_TINY, UI.MUTED)))
	head.add_child(UI.label("TASTATUR", UI.SIZE_TINY, UI.MUTED, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER))
	head.get_child(-1).custom_minimum_size.x = 200
	head.add_child(UI.label("GAMEPAD", UI.SIZE_TINY, UI.MUTED, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER))
	head.get_child(-1).custom_minimum_size.x = 150
	list.add_child(m)
	for a: Dictionary in Game.BIND_ACTIONS:
		if String(a.get("group", "")) != group:
			continue
		var r := BindRow.new(a)
		r.chosen.connect(_capture)
		_add(r)
	var t := MenuTile.new("BELEGUNG ZURÜCKSETZEN", "", "", Vector2(0, 64), 30)
	t.pressed.connect(func():
		Game.reset_bindings()
		_tab(tabs.index)
		Toast.say(self, "Standardbelegung wiederhergestellt"))
	t.focus_entered.connect(show_info.bind("Zurücksetzen", "Stellt die Standardbelegung für Tastatur und Gamepad wieder her."))
	list.add_child(t)
	show_info("Belegung", "Links und Rechts wählen Tastatur oder Gamepad. Bestätigen und neue Taste drücken. Ist die Taste schon belegt, tauschen beide Aktionen. Laufen per Stick, Pause auf Esc und Start bleiben fest.")

func _capture(row: BindRow, col: int) -> void:
	capture = _Capture.new(row, col, self)
	add_child(capture)

func capture_done(row: BindRow, swapped: String) -> void:
	capture = null
	row.grab_focus()
	for c in list.get_children():
		if c is BindRow:
			c.refresh()
	if swapped != "":
		Toast.say(self, "Getauscht mit „%s“" % Game.action_name(swapped))

func capture_refused(text: String) -> void:
	Toast.say(self, text, UI.SIGNAL)

func hints() -> Array:
	var h: Array = [["prev", "Bereich wechseln"]]
	if tabs != null and tabs.index >= 4:
		h.append(["accept", "Taste ändern"])
	else:
		h.append(["move", "Wert ändern"])
	h.append(["back", "Zurück", go_back])
	return h

func go_back() -> void:
	if capture == null:
		super()

class _Panel extends Control:
	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), Color(UI.GRAPHITE, 0.92))

## Wartet auf die nächste Eingabe. Esc bricht ab; Menü- und Bewegungstasten sind geschützt.
class _Capture extends Control:
	var row: BindRow
	var col: int
	var owner_screen: ScreenSettings

	func _init(r: BindRow, c: int, s: ScreenSettings) -> void:
		row = r
		col = c
		owner_screen = s
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _ready() -> void:
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.78)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
		var l := UI.display("%s DRÜCKEN" % ("GAMEPAD-TASTE" if col == 1 else "TASTE"), UI.SIZE_H1, UI.VOLT, HORIZONTAL_ALIGNMENT_CENTER)
		l.set_anchors_preset(Control.PRESET_CENTER)
		l.anchor_left = 0.0
		l.anchor_right = 1.0
		l.offset_top = -80
		l.offset_bottom = 10
		add_child(l)
		var s := UI.label("%s · Esc oder Select bricht ab" % row.action.name, UI.SIZE_LEAD, UI.CHALK, "Medium", HORIZONTAL_ALIGNMENT_CENTER)
		s.set_anchors_preset(Control.PRESET_CENTER)
		s.anchor_left = 0.0
		s.anchor_right = 1.0
		s.offset_top = 16
		s.offset_bottom = 70
		add_child(s)
		get_viewport().gui_release_focus()

	func _input(e: InputEvent) -> void:
		get_viewport().set_input_as_handled()
		if e is InputEventKey and e.pressed and not e.echo:
			var code: int = e.physical_keycode
			if code == KEY_ESCAPE:
				_finish("")
			elif col == 0:
				_key(code)
		elif e is InputEventJoypadButton and e.pressed:
			if col == 0 or e.button_index == JOY_BUTTON_BACK:
				_finish("")  # Am Gamepad lässt sich keine Taste aufnehmen: abbrechen
			else:
				_pad(e.button_index)
		elif col == 1 and e is InputEventJoypadMotion and e.axis_value > 0.6 and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			_pad(Game.PAD_AXIS + e.axis)

	func _key(code: int) -> void:
		if code in [KEY_ENTER, KEY_KP_ENTER]:
			owner_screen.capture_refused("Enter bleibt dem Menü vorbehalten.")
			return
		if code in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT] and not row.action.id in ["up", "down", "left", "right"]:
			owner_screen.capture_refused("Pfeiltasten laufen immer.")
			return
		_finish(Game.bind_key(row.action.id, code))

	func _pad(code: int) -> void:
		if code in [JOY_BUTTON_START, JOY_BUTTON_GUIDE, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			owner_screen.capture_refused("Diese Taste ist fest vergeben.")
			return
		_finish(Game.bind_pad(row.action.id, code))

	func _finish(swapped: String) -> void:
		owner_screen.capture_done(row, swapped)
		queue_free()
