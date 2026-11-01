class_name PrimaryTile
extends MenuTile
## Hauptaktion eines Bildschirms: die einzige volle Volt-Fläche.

func _init(t: String, sz: Vector2, ts: int) -> void:
	super(t, "", "", sz, ts)
	base = UI.VOLT.darkened(0.2)
	hot = UI.VOLT
	accent = UI.CHALK

func build() -> void:
	super()
	_title.add_theme_color_override("font_color", UI.CARBON)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func focused(_on: bool) -> void:
	pass
