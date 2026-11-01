class_name ArenaBanners
extends SubViewport
## Hallenbanner: neutrale Liga-Motive aus dem Atlas, jedes zweite trägt Wappen und Namen des Heimteams.
## Wird einmal gezeichnet und als Textur mit Mipmaps übernommen, kostet danach nichts mehr.

const W := 256
const H := 704

func setup(team: Dictionary, on_ready: Callable) -> void:
	if team.is_empty() or DisplayServer.get_name() == "headless":
		return
	size = Vector2i(W * 8, H)
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var base := TextureRect.new()
	base.texture = load("res://assets/textures/banners_atlas.png")
	base.size = Vector2(W * 8, H)
	add_child(base)
	var c1 := Color(team.c1)
	var c2 := Color(team.c2)
	var fg := Color.WHITE if c1.get_luminance() < 0.6 else Color("#10131a")
	var crest: Texture2D = null
	var path := "res://assets/textures/crest_%s.png" % team.id
	if ResourceLoader.exists(path):
		crest = load(path)
	for i in [1, 3, 5, 7]:
		var x := float(i * W)
		var r := ColorRect.new()
		r.color = c1
		r.position = Vector2(x, 0)
		r.size = Vector2(W, H)
		add_child(r)
		var stripe := ColorRect.new()
		stripe.color = c2
		stripe.position = Vector2(x, H - 110)
		stripe.size = Vector2(W, 36)
		add_child(stripe)
		var top := ColorRect.new()
		top.color = c2
		top.position = Vector2(x, 0)
		top.size = Vector2(W, 14)
		add_child(top)
		if crest != null:
			var tr := TextureRect.new()
			tr.texture = crest
			tr.position = Vector2(x + 18, 70)
			tr.size = Vector2(W - 36, W - 36)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			add_child(tr)
		var l := Label.new()
		l.text = String(team.name)
		l.position = Vector2(x + 10, 320)
		l.size = Vector2(W - 20, 240)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_color_override("font_color", fg)
		add_child(l)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_texture().get_image()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		img.generate_mipmaps()
		on_ready.call(ImageTexture.create_from_image(img))
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	queue_free()
