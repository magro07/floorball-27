class_name UI
extends RefCounted
## Visuelles System: Farben, Schrift, Wappen und Bausteine für Menüs und HUD.
## Grundidee: Hallenboden bei Nacht. Karbonschwarz, Kreideweiß, das Neongelb des Balls als
## einziger Akzent, dazu die Vereinsfarben. Alles ist schräg geschnitten wie eine TV-Einblendung.

const CARBON := Color("#0b0c0f")
const GRAPHITE := Color("#15171c")
const STEEL := Color("#23262d")
const EDGE := Color("#3a3f48")
const CHALK := Color("#f3f4ef")
const MUTED := Color("#a7acb3")
const DIM := Color("#70757d")
const VOLT := Color("#d6ff3a")
const SIGNAL := Color("#ff5240")
const ICE := Color("#4fd2ff")
const WIN := Color("#5fe08a")

## Spielerfarben: Ring und Namensschild (Spieler 1, Spieler 2).
const PLAYER_COLORS := [VOLT, ICE]

static var SIZE_TINY := 22  ## Auf Touch größer, siehe platform.gd
const SIZE_SMALL := 25
const SIZE_BODY := 29
const SIZE_LEAD := 36
const SIZE_H2 := 46
const SIZE_H1 := 72

static var _fonts := {}
static var _crests := {}
static var _dark := {}
static var _halo: ShaderMaterial
static var _halo_small: ShaderMaterial
static var _theme: Theme
static var _backplate: Shader

static func font(weight := "Bold") -> Font:
	if not _fonts.has(weight):
		_fonts[weight] = load("res://assets/fonts/BarlowCondensed-%s.ttf" % weight)
	return _fonts[weight]

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("SemiBold")
	t.default_font_size = SIZE_BODY
	var none := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		t.set_stylebox(s, "Button", none)
	t.set_color("font_color", "Label", CHALK)
	t.set_font_size("font_size", "Label", SIZE_BODY)
	t.set_color("font_color", "Button", CHALK)
	t.set_color("font_focus_color", "Button", CHALK)
	t.set_color("font_hover_color", "Button", CHALK)
	t.set_color("font_pressed_color", "Button", CHALK)
	var grab := StyleBoxFlat.new()
	grab.bg_color = VOLT
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.08)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("scroll_focus", "VScrollBar", track)
	t.set_constant("separation", "VBoxContainer", 0)
	t.set_constant("separation", "HBoxContainer", 0)
	_theme = t
	return t

## Beschriftung. weight ist der Schnitt der Barlow Condensed.
static func label(text: String, size := SIZE_BODY, color := CHALK, weight := "SemiBold", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Überschrift im schweren, kursiven Schnitt.
static func display(text: String, size := SIZE_H1, color := CHALK, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return label(text, size, color, "BlackItalic", align)

static func spacer(h := 0.0, w := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func grow(c: Control, h := true, v := false) -> Control:
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func hbox(sep := 0) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func vbox(sep := 0) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func margin(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m

## Wappen auf den sichtbaren Teil zugeschnitten, verkleinert und mit Mipmaps:
## Die Originale haben 512 px, keine Mipmaps und teils viel leeren Rand.
static func crest(team_id: String) -> Texture2D:
	if _crests.has(team_id):
		return _crests[team_id]
	var path := "res://assets/textures/crest_%s.png" % team_id
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var src: Texture2D = load(path)
		var img := src.get_image()
		img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var r := img.get_used_rect()
		if r.size.x > 16 and r.size.y > 16:
			var side := maxi(r.size.x, r.size.y)
			var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
			sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
			img = sq
		_dark[team_id] = _is_dark(img)
		img.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	_crests[team_id] = tex
	return tex

## Erfundene Vereine: Schild in den Vereinsfarben mit Schrägband, zur Laufzeit gezeichnet.
static func made_crest(t: Dictionary) -> Texture2D:
	var id := String(t.id)
	if _crests.get(id) != null:
		return _crests[id]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c1 := Color(String(t.c1))
	var c2 := Color(String(t.c2))
	for y in n:
		for x in n:
			var u := float(x) / n - 0.5
			var v := float(y) / n
			# Schild: gerade oben, unten zur Spitze.
			var half := 0.44 if v < 0.55 else 0.44 * sqrt(maxf(0.0, 1.0 - pow((v - 0.55) / 0.42, 2.0)))
			if v < 0.04 or v > 0.97 or absf(u) > half:
				continue
			var edge := minf(half - absf(u), v - 0.04)
			var band := absf(v - 0.5 + u * 0.8) < 0.13
			img.set_pixel(x, y, Color.WHITE if edge < 0.025 else (c2 if band else c1))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_crests[id] = tex
	return tex

## Mittlere Helligkeit der sichtbaren Pixel.
static func _is_dark(img: Image) -> bool:
	var p := img.duplicate() as Image
	p.resize(12, 12, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	var w := 0.0
	for y in 12:
		for x in 12:
			var c := p.get_pixel(x, y)
			sum += c.get_luminance() * c.a
			w += c.a
	return w > 0.0 and sum / w < 0.3

static func crest_rect(t: Dictionary, size_px: float) -> TextureRect:
	var r := TextureRect.new()
	r.custom_minimum_size = Vector2(size_px, size_px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.texture = crest(String(t.id))
	if r.texture == null and t.has("c1"):
		r.texture = made_crest(t)
	if _dark.get(String(t.id), false):
		if _halo == null:
			_halo = ShaderMaterial.new()
			_halo.shader = load("res://src/ui/crest_halo.gdshader")
			_halo_small = ShaderMaterial.new()
			_halo_small.shader = _halo.shader
			_halo_small.set_shader_parameter("radius", 0.02)
			_halo_small.set_shader_parameter("zoom", 1.3)
			_halo_small.set_shader_parameter("chip", 0.5)
		r.material = _halo_small if size_px <= 80.0 else _halo
	return r

## Schrift, die auf einer Fläche gut lesbar ist.
static func ink_on(c: Color) -> Color:
	return CARBON if c.get_luminance() > 0.58 else CHALK

## Vereinsfarbe, die auf Karbon sichtbar bleibt (schwarze Trikots weichen auf die Zweitfarbe aus).
static func team_color(t: Dictionary) -> Color:
	var c := Color(t.c1)
	if c.get_luminance() < 0.09:
		var c2 := Color(t.c2)
		return c2 if c2.get_luminance() > 0.09 else Color("#8a8f98")
	return c

## Dieselbe Farbe, aber hell genug für kleine Marken und Balken auf Karbon.
static func bright(c: Color, min_lum := 0.42) -> Color:
	var out := c
	while out.get_luminance() < min_lum:
		out = out.lerp(Color.WHITE, 0.12)
	return out

## Vollflächiger Hintergrund mit Unschärfe und Teamfarben.
static func backplate() -> ColorRect:
	if _backplate == null:
		_backplate = load("res://src/ui/backplate.gdshader")
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = _backplate
	r.material = m
	return r

## Schräge Fläche: Punkte im Uhrzeigersinn für draw_colored_polygon.
static func slab(w: float, h: float, s: float, x := 0.0, y := 0.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x + s, y), Vector2(x + w, y), Vector2(x + w - s, y + h), Vector2(x, y + h)])

## Fläche mit weicher Kante: Polygone haben kein Antialiasing, also wird die Kante nachgezogen.
static func fill_slab(c: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	c.draw_colored_polygon(pts, col)
	var line := pts.duplicate()
	line.append(pts[0])
	c.draw_polyline(line, col, 1.0, true)

static func outline_slab(c: CanvasItem, pts: PackedVector2Array, col: Color, width := 2.0) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	line.append(pts[1])
	c.draw_polyline(line, col, width, true)
