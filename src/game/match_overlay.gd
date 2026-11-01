class_name MatchOverlay
extends CanvasLayer
## Regie-Einblendungen über dem Bild: Schrägblende mit Logo, Überblendung, Wiederholungsmarke,
## Kinobalken, Titel und Aufstellungstafel. Zeigt nichts von der Simulation, nur was die Regie setzt.

const NAVY := Color("#071325")
const ROLE := ["Tor", "Verteidigung", "Verteidigung", "Center", "Sturm", "Sturm"]

var wipe_rect: ColorRect
var wipe_mat: ShaderMaterial
var logo: TextureRect
var freeze: TextureRect
var black: ColorRect
var tag: PanelContainer
var bars: Array[ColorRect] = []
var title_box: VBoxContainer
var title_big: Label
var title_small: Label
var hint: Label
var card: PanelContainer
var busy := false
var c1 := Color("#d6112c")
var c2 := Color("#ffffff")

func _init() -> void:
	layer = 6

func _ready() -> void:
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.anchor_right = 1.0
		b.anchor_top = 0.0 if i == 0 else 1.0
		b.anchor_bottom = 0.0 if i == 0 else 1.0
		b.offset_bottom = 0.0
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		bars.append(b)
	freeze = TextureRect.new()
	freeze.set_anchors_preset(Control.PRESET_FULL_RECT)
	freeze.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	freeze.stretch_mode = TextureRect.STRETCH_SCALE
	freeze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	freeze.visible = false
	add_child(freeze)
	tag = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.09, 0.86)
	sb.border_width_left = 6
	sb.border_color = Color("#ffc22e")
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	tag.add_theme_stylebox_override("panel", sb)
	tag.anchor_left = 0.5
	tag.anchor_right = 0.5
	tag.offset_top = 100
	tag.offset_left = -130
	tag.offset_right = 130
	var tl := Label.new()
	tl.text = "WIEDERHOLUNG"
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 24)
	tag.add_child(tl)
	tag.visible = false
	add_child(tag)
	title_box = VBoxContainer.new()
	title_box.anchor_left = 0.5
	title_box.anchor_right = 0.5
	title_box.anchor_top = 0.74
	title_box.anchor_bottom = 0.74
	title_box.offset_left = -640
	title_box.offset_right = 640
	title_big = _shadow_label(62)
	title_small = _shadow_label(30)
	title_box.add_child(title_big)
	title_box.add_child(title_small)
	title_box.modulate.a = 0.0
	add_child(title_box)
	hint = _shadow_label(19)
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -300
	hint.offset_right = 300
	hint.offset_top = -40
	hint.offset_bottom = -10
	add_child(hint)
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.modulate.a = 0.0
	add_child(black)
	wipe_mat = ShaderMaterial.new()
	wipe_mat.shader = load("res://src/game/wipe.gdshader")
	wipe_rect = ColorRect.new()
	wipe_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	wipe_rect.material = wipe_mat
	wipe_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wipe_rect.visible = false
	add_child(wipe_rect)
	logo = TextureRect.new()
	logo.texture = load("res://assets/textures/logo.png")
	logo.anchor_left = 0.5
	logo.anchor_right = 0.5
	logo.anchor_top = 0.5
	logo.anchor_bottom = 0.5
	logo.offset_left = -300
	logo.offset_right = 300
	logo.offset_top = -120
	logo.offset_bottom = 120
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.modulate.a = 0.0
	add_child(logo)

func _shadow_label(font_size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	return l

func set_colors(a: Color, b: Color) -> void:
	c1 = a
	c2 = b

## Schrägblende mit Logo: mid läuft, wenn das Bild ganz bedeckt ist.
func wipe(mid: Callable, dur := 0.7) -> void:
	busy = true
	wipe_mat.set_shader_parameter("c1", c1)
	wipe_mat.set_shader_parameter("c2", c2)
	wipe_mat.set_shader_parameter("base", NAVY)
	wipe_mat.set_shader_parameter("cover", 0.0)
	wipe_mat.set_shader_parameter("leave", 0.0)
	wipe_rect.visible = true
	var t := create_tween()
	t.tween_method(func(v: float) -> void: wipe_mat.set_shader_parameter("cover", v), 0.0, 1.0, dur * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(logo, "modulate:a", 1.0, dur * 0.2).set_delay(dur * 0.25)
	t.tween_callback(mid)
	t.tween_interval(dur * 0.22)
	t.tween_property(logo, "modulate:a", 0.0, dur * 0.12)
	t.tween_method(func(v: float) -> void: wipe_mat.set_shader_parameter("leave", v), 0.0, 1.0, dur * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		wipe_rect.visible = false
		busy = false)

## Weiche Überblendung: friert das letzte Bild ein und blendet es aus.
func crossfade(dur := 0.35) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	freeze.texture = ImageTexture.create_from_image(img)
	freeze.modulate.a = 1.0
	freeze.visible = true
	var t := create_tween()
	t.tween_property(freeze, "modulate:a", 0.0, dur)
	t.tween_callback(func() -> void: freeze.visible = false)

func set_black(on: bool) -> void:
	black.modulate.a = 1.0 if on else 0.0

func fade_in(dur := 1.0) -> void:
	create_tween().tween_property(black, "modulate:a", 0.0, dur)

func replay_tag(on: bool) -> void:
	tag.visible = on

func letterbox(on: bool, dur := 0.4) -> void:
	var h := get_viewport().get_visible_rect().size.y * 0.085 if on else 0.0
	var t := create_tween().set_parallel()
	t.tween_property(bars[0], "offset_bottom", h, dur)
	t.tween_property(bars[1], "offset_top", -h, dur)

func title(big: String, small: String, hold := 3.0) -> void:
	title_big.text = big
	title_small.text = small
	var t := create_tween()
	t.tween_property(title_box, "modulate:a", 1.0, 0.4)
	t.tween_interval(hold)
	t.tween_property(title_box, "modulate:a", 0.0, 0.4)

func set_hint(t: String) -> void:
	hint.text = t

## Aufstellungstafel eines Teams am rechten Bildrand.
func show_card(team: Dictionary, crest: Texture2D, players: Array) -> void:
	hide_card()
	card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.09, 0.9)
	sb.border_width_left = 8
	sb.border_color = Color(team.c1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", sb)
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -500
	card.offset_right = -40
	card.offset_top = -240
	card.offset_bottom = 240
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	if crest != null:
		var cr := TextureRect.new()
		cr.texture = crest
		cr.custom_minimum_size = Vector2(64, 64)
		cr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.add_child(cr)
	var name_l := Label.new()
	name_l.text = String(team.name)
	name_l.clip_text = true
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.add_theme_font_size_override("font_size", 30)
	name_l.add_theme_color_override("font_color", Color("#ffc22e"))
	head.add_child(name_l)
	for i in mini(players.size(), 6):
		var p: Dictionary = players[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var num := Label.new()
		num.text = "%d" % int(p.num)
		num.custom_minimum_size.x = 50
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.add_theme_font_size_override("font_size", 26)
		num.add_theme_color_override("font_color", Color("#ffc22e"))
		var nm := Label.new()
		nm.text = String(p.name)
		nm.clip_text = true
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_font_size_override("font_size", 26)
		var role := Label.new()
		role.text = ROLE[i]
		role.add_theme_font_size_override("font_size", 18)
		role.add_theme_color_override("font_color", Color("#9fb0c8"))
		row.add_child(num)
		row.add_child(nm)
		row.add_child(role)
		vb.add_child(row)
	add_child(card)
	move_child(card, wipe_rect.get_index())
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 0.3)

func hide_card() -> void:
	if card != null:
		card.queue_free()
		card = null
