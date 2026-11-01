class_name PlayerCard
extends Tile
## Spieler in der Aufstellung: Position, Nummer, Name, Stärke auf dieser Position.

var player: Dictionary
var role: int
var slot: int
var keeper: bool
var held := false

func _init(p: Dictionary, r: int, s: int, is_keeper := false) -> void:
	super()
	player = p
	role = r
	slot = s
	keeper = is_keeper
	custom_minimum_size = Vector2(226, 100 if Platform.touch else 122)  # Fünf Zeilen müssen auf ein Telefon passen
	slant = 10.0
	zoom = 1.05

func build() -> void:
	var m := UI.margin(24, 8, 18, 8)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	if player.is_empty():
		base = Color(UI.GRAPHITE, 0.4)
		m.add_child(UI.label("frei", UI.SIZE_SMALL, UI.DIM, "Medium", HORIZONTAL_ALIGNMENT_CENTER))
		return
	var v := UI.vbox(-2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(v)
	var top := UI.hbox(8)
	top.add_child(UI.label(Game.ROLE_NAMES[role], UI.SIZE_SMALL, UI.VOLT, "ExtraBoldItalic"))
	top.add_child(UI.grow(UI.label("#%d" % int(player.num), UI.SIZE_SMALL, UI.MUTED, "SemiBold")))
	top.add_child(UI.label(str(PlayerStats.ovr(player, role)), UI.SIZE_LEAD + 2, UI.CHALK, "BlackItalic"))
	v.add_child(top)
	var n := UI.label(String(player.last), UI.SIZE_BODY + 3, UI.CHALK, "Bold")
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(n)

func set_held(on: bool) -> void:
	held = on
	base = Color(UI.ICE, 0.32) if on else Color(UI.GRAPHITE, 0.9)
	hot = Color(UI.ICE, 0.42) if on else Color(UI.STEEL, 0.96)
	accent = UI.ICE if on else UI.VOLT
	queue_redraw()
