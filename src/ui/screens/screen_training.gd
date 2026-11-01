class_name ScreenTraining
extends Screen
## Trainingswoche: Schwerpunkt wählen. Bei einer Verletzung bleibt nur die Reha.

var first: Tile

func _init() -> void:
	super()
	plate_blur = 4.5
	plate_dim = 0.84

func build() -> void:
	var c: Career = Game.career
	set_head("TRAINING", "Spieltag %d · Kraft %d %%" % [Game.season_matchday(), int(c.d.player.fit)])
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	if c.injured():
		var t := MenuTile.new("REHA", "%s, noch %d Spieltage" % [c.d.player.injury_name, int(c.d.player.injury)], "flag", Vector2(580, 240), 48)
		t.pressed.connect(_go.bind("erholung"))
		grid.add_child(t)
		first = t
		return
	for p: Dictionary in Career.world.training:
		var t := MenuTile.new(String(p.name).to_upper(), String(p.text), String(p.icon), Vector2(580, 230), 44)
		t.pressed.connect(_go.bind(String(p.id)))
		grid.add_child(t)
		if first == null or p.id == c.d.get("last_focus", ""):
			first = t

func _go(id: String) -> void:
	Game.career.train(id)
	host.back()

func first_focus() -> Control:
	return first
