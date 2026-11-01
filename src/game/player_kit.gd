class_name PlayerKit
extends RefCounted
## Spielkleidung und Aussehen zur Laufzeit: Materialien, Rückendruck, Merkmale aus dem Namen.

const PRINT_SIZE := 256
const SKINS := ["#f0c8a8", "#e9b995", "#f4d3b8", "#dca47c", "#c58b60", "#f1cdb2", "#e3ae87", "#8c5a3a", "#f3cfb4", "#5f3b28"]
const HAIRS := ["#2c1d13", "#47301e", "#6d4a26", "#a67c44", "#caa763", "#17130f", "#7d3a1c", "#39261a"]
const SHOES := ["#e8e9ee", "#14151a", "#e0342c", "#1d56c9", "#f2c21a", "#17a35c", "#ee6a1d", "#b93ad0"]
const STICKS := ["#ff2a8a", "#e3202b", "#ff2a8a", "#ff5a24", "#e3202b", "#ffd52e", "#26b8ff", "#f4f4f6"]  ## Schaufeln: bunt, meist pink oder rot

static var _shaders := {}
static var _tex := {}
static var _crests := {}
static var _glyph_img: Image
static var _glyph_info := {}

## Stabiler Wert aus einem Text (FNV-1a), unabhängig von Sitzung und Plattform.
static func stable_hash(txt: String) -> int:
	var h := 2166136261
	for b in txt.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xffffffff
	return h

static func _bits(h: int, shift: int, count: int) -> int:
	return ((h >> shift) ^ (h >> (shift + 11))) % count

## Alle Merkmale eines Spielers, abgeleitet aus seinem Namen.
static func look_of(full_name: String, woman: bool, keeper: bool) -> Dictionary:
	var h := stable_hash(full_name)
	var h2 := stable_hash(full_name + "#2")
	var f := func(bit: int) -> float: return float((h2 >> bit) & 15) / 15.0
	var hairs: Array = (["ponytail", "bun", "bob", "long", "braid", "ponytail"] if woman else ["crop", "side", "buzz", "quiff", "messy", "spike", "crop"])
	var l := {
		"skin": Color(SKINS[_bits(h, 0, SKINS.size())]),
		"hair": Color(HAIRS[_bits(h, 5, HAIRS.size())]),
		"style": hairs[_bits(h, 9, hairs.size())],
		"shoe": Color(SHOES[_bits(h, 13, SHOES.size())]),
		"stick": Color(STICKS[_bits(h, 3, STICKS.size())]),
		"beard": 0.0,
		"morph": {
			"jaw": f.call(0) * 1.25 - 0.3, "chin": f.call(4) * 1.2 - 0.3, "nose": f.call(8) * 1.3 - 0.35,
			"cheek": f.call(12) * 1.1 - 0.2, "brow": f.call(16) * 1.1 - 0.2, "lips": f.call(20) * 1.0 - 0.1,
			"fem": 1.0 if woman else 0.0,
		},
	}
	if not woman:
		var b := (h2 >> 24) & 7
		l.beard = 0.0 if b < 3 else (0.35 if b < 6 else 0.95)
	return l

## Eigene Figur: Merkmale aus dem Editor überschreiben die aus dem Namen. Farben als Hex-Text,
## damit das Dictionary in den Spielstand passt. Schlüssel: skin, hair, style, beard, shoe, stick
## (Schaufel), shaft, sock, height, build, jubel, morph {jaw, chin, nose, cheek, brow, lips}.
static func look_from(custom: Dictionary, full_name: String, woman: bool, keeper: bool) -> Dictionary:
	var l := look_of(full_name, woman, keeper)
	for k: String in ["skin", "hair", "shoe", "stick", "shaft", "sock"]:
		if custom.has(k) and String(custom[k]) != "":
			l[k] = Color(String(custom[k]))
	if custom.has("style"):
		l.style = String(custom.style)
	if custom.has("beard") and not woman:
		l.beard = float(custom.beard)
	for k: String in custom.get("morph", {}).keys():
		l.morph[k] = float(custom.morph[k])
	l.height = float(custom.get("height", 1.0))
	l.build = float(custom.get("build", 0.0))
	l.jubel = String(custom.get("jubel", ""))
	return l

## Schläger mit eigener Schaftfarbe: gleiche Karten, nur für das Schlägernetz.
static func stick_material(look: Dictionary, team: Dictionary, kit_alt: bool) -> ShaderMaterial:
	var m := body_material(look, team, kit_alt)
	m.set_shader_parameter("col_shaft", look.shaft)
	m.set_shader_parameter("shaft_on", 1.0)
	return m

static func _shader(path: String) -> Shader:
	if not _shaders.has(path):
		_shaders[path] = load(path)
	return _shaders[path]

static func _t(file: String) -> Texture2D:
	if not _tex.has(file):
		_tex[file] = load("res://assets/models/" + file)
	return _tex[file]

static func _crest(team: Dictionary) -> Texture2D:
	var id := str(team.get("id", ""))
	if not _crests.has(id):
		var p := "res://assets/textures/crest_%s.png" % id
		_crests[id] = load(p) if ResourceLoader.exists(p) else null
	return _crests[id]

static func luminance(c: Color) -> float:
	return 0.2126 * c.srgb_to_linear().r + 0.7152 * c.srgb_to_linear().g + 0.0722 * c.srgb_to_linear().b

static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a) + 0.05
	var lb := luminance(b) + 0.05
	return maxf(la, lb) / minf(la, lb)

## Reines Schwarz und Weiß verlieren jede Faltenzeichnung; leicht in die Mitte ziehen.
static func _cloth(c: Color) -> Color:
	var v := maxf(c.r, maxf(c.g, c.b))
	if v < 0.09:
		return c.lerp(Color("#15171c"), 0.8)
	if minf(c.r, minf(c.g, c.b)) > 0.93:
		return Color("#e9eaee")
	return c

static func kit_colors(team: Dictionary, kit_alt: bool, keeper: bool) -> Dictionary:
	var c1 := Color(team.c1)
	var c2 := Color(team.c2)
	if kit_alt:
		var t := c1
		c1 = c2
		c2 = t
	var d := {}
	var h := stable_hash(str(team.get("id", team.get("name", ""))))
	if keeper:  # Torwart in Schwarz wie in der 1. FBL
		c1 = Color("#15161a")
		c2 = Color("#2d2f37")
	var main := _cloth(c1)
	var second := _cloth(c2)
	# Falls beide Farben zu nah liegen: Zierfarbe abheben
	if contrast(main, second) < 1.35:
		second = main.lightened(0.45) if luminance(main) < 0.35 else main.darkened(0.45)
	var text := second
	if contrast(main, text) < 3.0:
		text = Color("#f4f4f6") if luminance(main) < 0.32 else Color("#15171c")
	d.main = main
	d.second = second
	d.text = text
	d.edge = main.darkened(0.45) if luminance(text) > luminance(main) else main.lightened(0.55)
	var sh := second if not keeper else Color("#1b1d24")
	if contrast(sh, main) < 1.2:
		sh = main
	d.short = sh
	d.short2 = main if contrast(main, sh) > 1.3 else second
	d.design = 0 if keeper else _bits(h, 2, 4)
	return d

## Schiedsrichter: gelbes Hemd, schwarze Hose und Stutzen, kein Wappen und kein Rückendruck.
static func referee_material() -> ShaderMaterial:
	var m := kit_material({"c1": "#f2d21c", "c2": "#15161a", "id": "referee"}, false, false, 0, "")
	var y := Color("#f0d018")
	var b := Color("#15161a")
	m.set_shader_parameter("col_main", y)
	m.set_shader_parameter("col_second", b)
	m.set_shader_parameter("col_short", b)
	m.set_shader_parameter("col_short2", b)
	m.set_shader_parameter("col_edge", b)
	m.set_shader_parameter("plain", 1.0)
	return m

static func kit_material(team: Dictionary, kit_alt: bool, keeper: bool, number: int, last: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("res://src/game/player_kit.gdshader")
	var c := kit_colors(team, kit_alt, keeper)
	m.set_shader_parameter("map_detail", _t("player_kit_detail.png"))
	m.set_shader_parameter("map_normal", _t("player_kit_normal.png"))
	m.set_shader_parameter("map_zones", _t("player_kit_zones.png"))
	var cr := _crest(team)
	if cr != null:
		m.set_shader_parameter("tex_crest", cr)
	m.set_shader_parameter("tex_print", print_texture(number, last))
	m.set_shader_parameter("col_main", c.main)
	m.set_shader_parameter("col_second", c.second)
	m.set_shader_parameter("col_short", c.short)
	m.set_shader_parameter("col_short2", c.short2)
	m.set_shader_parameter("col_text", c.text)
	m.set_shader_parameter("col_edge", c.edge)
	var dv := Vector4.ZERO
	dv[int(c.design)] = 1.0
	m.set_shader_parameter("design", dv)
	return m

static func set_socks(m: ShaderMaterial, c: Color) -> void:
	m.set_shader_parameter("col_sock", c)
	m.set_shader_parameter("sock_on", 1.0)

static func body_material(look: Dictionary, team: Dictionary, kit_alt: bool, keeper := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("res://src/game/player_body.gdshader")
	m.set_shader_parameter("map_albedo", _t("player_body_albedo.png"))
	m.set_shader_parameter("map_mask", _t("player_body_mask.png"))
	m.set_shader_parameter("col_skin", look.skin)
	m.set_shader_parameter("col_hair", look.hair)
	m.set_shader_parameter("col_accent", Color("#17181d") if keeper else look.shoe)
	m.set_shader_parameter("col_stick", look.stick)
	if keeper:
		m.set_shader_parameter("gear_tint", Color("#2a2b31"))
	return m

static func head_material(look: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("res://src/game/player_head.gdshader")
	m.set_shader_parameter("map_albedo", _t("player_head_albedo.png"))
	m.set_shader_parameter("map_mask", _t("player_head_mask.png"))
	m.set_shader_parameter("col_skin", look.skin)
	m.set_shader_parameter("col_hair", look.hair)
	m.set_shader_parameter("beard", look.beard)
	m.set_shader_parameter("buzz", 1.0)
	m.set_shader_parameter("brow", 0.8 if look.morph.fem > 0.5 else 1.0)
	return m

static func _glyphs() -> void:
	if _glyph_img != null:
		return
	var tex: Texture2D = load("res://assets/models/player_glyphs.png")
	_glyph_img = tex.get_image()
	if _glyph_img.is_compressed():
		_glyph_img.decompress()
	_glyph_img.convert(Image.FORMAT_RGBA8)
	var f := FileAccess.open("res://assets/models/player_glyphs.json", FileAccess.READ)
	_glyph_info = JSON.parse_string(f.get_as_text())

## Reihe in voller Zellgröße setzen. Rückgabe: Bild mit Alpha als weichem Feld.
static func _line(txt: String, tight: float) -> Image:
	var cell := int(_glyph_info.cell)
	var cols := int(_glyph_info.cols)
	var chars: String = _glyph_info.chars
	var adv: Dictionary = _glyph_info.adv
	var w := 0.0
	var pad := 10
	for ch in txt:
		w += float(adv.get(ch, 0.5)) * cell * tight
	var img := Image.create(int(w) + cell, cell, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var x := 0.0
	for ch in txt:
		var i := chars.find(ch)
		var a := float(adv.get(ch, 0.5)) * cell
		if i >= 0:
			var src := Rect2i((i % cols) * cell, (i / cols) * cell, cell, cell)
			img.blend_rect(_glyph_img, src, Vector2i(int(x + a * tight * 0.5 - cell * 0.5) + cell / 2, 0))
		x += a * tight
	var used := Rect2i(cell / 2 - pad, 0, int(w) + pad * 2, cell)
	return img.get_region(used)

static func _fold(txt: String) -> String:
	var t := txt.to_upper().replace("ß", "SS").replace("ẞ", "SS")
	var out := ""
	_glyphs()
	var chars: String = _glyph_info.chars
	for ch in t:
		out += ch if chars.find(ch) >= 0 else " "
	return out.strip_edges()

## Name und Nummer als weiches Feld: oberes Viertel Name, darunter die Nummer.
static func print_texture(number: int, last: String) -> ImageTexture:
	_glyphs()
	var s := PRINT_SIZE
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var nm := _line(_fold(last), 0.92)
	var nh := int(s * 0.19)
	var nw := mini(int(float(nm.get_width()) * nh / nm.get_height()), int(s * 0.94))
	nm.resize(maxi(nw, 8), nh, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(nm, Rect2i(Vector2i.ZERO, nm.get_size()), Vector2i((s - nw) / 2, int(s * 0.05)))
	var di := _line(str(number), 0.9)
	var dh := int(s * 0.70)
	var dw := int(float(di.get_width()) * dh / di.get_height())
	di.resize(dw, dh, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(di, Rect2i(Vector2i.ZERO, di.get_size()), Vector2i((s - dw) / 2, int(s * 0.27)))
	# Alpha nach R, damit der Shader nur einen Kanal braucht
	var r := Image.create(s, s, false, Image.FORMAT_R8)
	r.set_data(s, s, false, Image.FORMAT_R8, _alpha_bytes(img))
	r.generate_mipmaps()
	return ImageTexture.create_from_image(r)

static func _alpha_bytes(img: Image) -> PackedByteArray:
	var d := img.get_data()
	var o := PackedByteArray()
	o.resize(d.size() / 4)
	for i in o.size():
		o[i] = d[i * 4 + 3]
	return o
