class_name TutorialCoach
extends Control
## Einführung im echten Spiel. Jeder Schritt wartet, bis der Spieler ihn wirklich ausgeführt hat.

var hud: MatchHud
var step := 0
var progress := 0.0
var steps: Array = []
var head: Label
var text: Label
var count: Label
var bar: ColorRect
var plate: Control
var done_t := -1.0
var shots := 0
var passes := 0
var slaps := 0
var tackles := 0

func _init(h: MatchHud) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	steps = [
		{"t": "LAUFEN", "x": "Lauf mit %s los. Der Ring am Boden zeigt deinen Spieler." % _move()},
		{"t": "SPRINTEN", "x": "Halte %s beim Laufen. Der Balken unter dem Namen zeigt die Ausdauer." % Game.input_label("sprint")},
		{"t": "PASSEN", "x": "Hol dir den Ball und tippe %s. Die Marke zeigt, wer den Pass bekommt." % Game.input_label("pass")},
		{"t": "SCHIESSEN", "x": "Halte %s, lass los und zieh ab. Je länger, desto härter." % Game.input_label("shot")},
		{"t": "SCHLAGSCHUSS", "x": "Halte %s bis kurz vor die weiße Marke der Leiste. Darüber fliegt der Ball zu hoch." % Game.input_label("shot")},
		{"t": "STOCHEINSATZ", "x": "Ohne Ball: %s spitzelt dem Gegner den Ball weg. Von hinten droht ein Foul." % Game.input_label("shot")},
		{"t": "SPIELER WECHSELN", "x": "Ohne Ball: %s nimmt den Spieler, der dem Ball am nächsten ist." % Game.input_label("switch")},
	]
	if Platform.touch:
		steps = [
			{"t": "LAUFEN", "x": "Zieh den Stick links unter dem Daumen. Der Ring am Boden zeigt deinen Spieler."},
			{"t": "SPRINTEN", "x": "Halte die Sprint-Taste beim Laufen. Der Balken unter dem Namen zeigt die Ausdauer."},
			{"t": "PASSEN", "x": "Hol dir den Ball und tippe auf Pass. Die Marke zeigt, wer den Pass bekommt."},
			{"t": "SCHIESSEN", "x": "Halte Schuss, lass los und zieh ab. Oder wische rechts: Die Länge gibt die Härte."},
			{"t": "SCHLAGSCHUSS", "x": "Halte Schuss bis kurz vor die weiße Marke der Leiste. Darüber fliegt der Ball zu hoch."},
			{"t": "STOCHEINSATZ", "x": "Ohne Ball spitzelt die Schuss-Taste dem Gegner den Ball weg. Von hinten droht ein Foul."},
			{"t": "SPIELER WECHSELN", "x": "Ohne Ball nimmt die Wechsel-Taste links den Spieler, der dem Ball am nächsten ist."},
		]
	plate = _Plate.new()
	plate.anchor_left = 0.5
	plate.anchor_right = 0.5
	plate.anchor_top = 1.0
	plate.anchor_bottom = 1.0
	plate.offset_left = -480
	plate.offset_right = 480
	plate.offset_top = -214
	plate.offset_bottom = -64
	add_child(plate)
	var m := UI.margin(46, 12, 34, 16)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.add_child(m)
	var v := UI.vbox(2)
	m.add_child(v)
	var top := UI.hbox(0)
	head = UI.display("", UI.SIZE_H2, UI.VOLT)
	top.add_child(UI.grow(head))
	count = UI.label("", UI.SIZE_SMALL, UI.MUTED, "SemiBold")
	top.add_child(count)
	v.add_child(top)
	text = UI.label("", UI.SIZE_BODY, UI.CHALK, "Medium")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(text)
	bar = ColorRect.new()
	bar.color = UI.VOLT
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_top = -6
	bar.offset_left = 14
	plate.add_child(bar)
	hud.sim.event.connect(_on_event)
	_show()

func _move() -> String:
	if Game.pad_active:
		return "dem linken Stick"
	return "%s%s%s%s" % [Game.key_label(Game.key_for("up")), Game.key_label(Game.key_for("left")), Game.key_label(Game.key_for("down")), Game.key_label(Game.key_for("right"))]

func _show() -> void:
	if step >= steps.size():
		head.text = "GESCHAFFT"
		text.text = "Du kennst jetzt alles Wichtige. Weiter im Training oder mit Esc oder Start zurück ins Menü."
		count.text = ""
		bar.offset_right = 946
		done_t = 0.0
		Game.set_setting("tutorial_done", true)
		return
	head.text = steps[step].t
	text.text = steps[step].x
	count.text = "Schritt %d von %d" % [step + 1, steps.size()]
	progress = 0.0

func _next() -> void:
	Sfx.play("ui_ok", -4.0)
	step += 1
	_show()

func _on_event(kind: String, d: Dictionary) -> void:
	if step >= steps.size():
		return
	var mine: bool = d.has("player") and d.player is SimPlayer and d.player.team == 0
	match kind:
		"pass":
			if mine and step == 2:
				_next()
		"shot":
			if mine and step == 3:
				_next()
			elif mine and step == 4 and bool(d.get("slap", false)):
				_next()

func _process(dt: float) -> void:
	var hs: Array = hud.game_node.humans
	if hs.is_empty() or step >= steps.size():
		return
	var hc: HumanController = hs[0]
	var s: SimPlayer = hc.sel
	if s == null:
		return
	match step:
		0:
			if s.vel.length() > 2.5 and hc.stick().length() > 0.2:  # Einlaufen zur Grundstellung zählt nicht
				progress += dt / 1.4
		1:
			if s.cmd_sprint and s.vel.length() > 5.0:
				progress += dt / 1.4
		5:
			if s.action == "tackle":
				progress = 1.0
		6:
			if s != _last and _last != null:
				progress = 1.0
	_last = s
	bar.offset_right = (946.0 - 14.0) * (float(step) + clampf(progress, 0.0, 1.0)) / float(steps.size()) + 14.0
	if progress >= 1.0:
		_next()

var _last: SimPlayer = null

class _Plate extends Control:
	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 14.0), Color(UI.CARBON, 0.9))
		UI.fill_slab(self, UI.slab(22.0, size.y, 14.0), UI.VOLT)
