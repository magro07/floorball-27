class_name ScreenCareerNew
extends Screen
## Karrierestart: Verein aus der 2. Liga und Steuerung wählen.

var figure: Dictionary
var cards: Array[TeamCard] = []
var mode := "figur"

func _init(f: Dictionary) -> void:
	super()
	figure = f
	plate_blur = 4.5
	plate_dim = 0.84

func build() -> void:
	set_head("ERSTER VEREIN", "%s · #%d · %s" % [figure.name, int(figure.num), Career.POS_NAMES[figure.pos]])
	var ctrl := OptionRow.choice("Im Spiel steuerst du", ["Nur deine Figur", "Das ganze Team"], 0, func(i: int): mode = "figur" if i == 0 else "team")
	body.add_child(ctrl)
	body.add_child(UI.spacer(10))
	var scroll := UI.grow(ScrollContainer.new(), true, true)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	var list: Array = Career.START_LEAGUES[bool(figure.woman)]
	for lid: int in list:
		for i: int in Game.league_teams(lid):
			var c := TeamCard.new(i)
			c.custom_minimum_size = Vector2(340, 236)
			c.pressed.connect(_start.bind(i))
			grid.add_child(c)
			cards.append(c)

func _start(i: int) -> void:
	var s := figure.duplicate()
	s.team = i
	s.mode = mode
	var c := Career.create(s)
	ScreenEditor.draft = {}
	Game.enter_career(c)
	c.begin()
	Game.enter_career(c)
	host.replace_all(func() -> Screen: return ScreenCareer.new())

func first_focus() -> Control:
	return cards[0] if not cards.is_empty() else null

func hints() -> Array:
	return [["accept", "Verein wählen"], ["back", "Zurück", go_back]]
