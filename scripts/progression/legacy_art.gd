class_name LegacyArt
extends RefCounted
## Authored pixel silhouettes, with individually seeded painted backgrounds.
## Kept in the native PixelArt system so icons remain sharp at game UI scales.
const SYMBOLS := {
	lock = ["....yyyy....", "...yw..wy...", "...y....y...", "...y....y...", ".yyyyyyyyyy.", ".ywwyyyyyyy.", ".yyyykkyyyy.", ".yyyykkyyyy.", ".yyyyyyyyyy.", ".yyyyyyyyyy.", "..yyyyyyyy..", "............"],
	check = ["............", ".........ww.", "........wwy.", ".......wwy..", "......wwy...", ".ww..wwy....", ".ywwwwy.....", "..ywwy......", "...yy.......", "............", "............", "............"],
	card = ["..kkkkkkkk..", ".kggggggggk.", "kgyyyyyyyygk", "kgywwyyyyygk", "kgywwyyyyygk", "kgyyyyyyyygk", "kgyywwyyyygk", "kgyywwyyyygk", "kgyyyyyyyygk", "kgyyyyyyyygk", ".kggggggggk.", "..kkkkkkkk.."],
	sword = ["..........ww", ".........wwy", "........wwy.", ".......wwy..", "..y...wwy...", "...y.wwy....", "....ywy.....", "...yyy......", "..y.y.y.....", ".y..........", "y...........", "............"],
	bow = ["...yyy......", "..y...y.....", ".y....wy....", "y.....w.y...", "y.....w..y..", "y.....wwwwyw", "y.....w..y..", "y.....w.y...", ".y....wy....", "..y...y.....", "...yyy......", "............"],
	heart = ["............", ".yyy..yyy...", "ywwwyywwyy..", "ywwyyyyyyy..", "ywwyyyyyyy..", ".yyyyyyyy...", "..yyyyyy....", "...yyyy.....", "....yy......", "............", "............", "............"],
	shield = [".....yy.....", "..yyyyyyyy..", ".ywwwyyyyyy.", ".ywyywwyyyy.", ".ywyywwyyyy.", ".yyyywwyyyy.", "..yyywwyyy..", "..yyywwyyy..", "...yyyyyy...", "....yyyy....", ".....yy.....", "............"],
	star = [".....ww.....", ".....wy.....", "....wyyy....", "yyyyyyyyyyyy", ".wyyyyyyyyy.", "..wyyyyyyy..", "...yyyyyy...", "..yyyyyyyy..", "..yyy..yyy..", ".yy......yy.", "............", "............"],
	leaf = [".........yyy", "......yywwwy", "....yyywwwyy", "..yyyyywwyyy", ".yyyyywyyyy.", ".yyyywyyyy..", ".yyywyyyy...", "..ywyyyy....", "..wyyy......", ".y..........", "y...........", "............"],
	boot = ["...yyyyy....", "...ywwyy....", "...ywwyy....", "...yyyyy....", "...yyyyy....", "...yyyyy....", "..yyyyyy....", ".yyyyyyyyy..", "ywwyyyyyyyy.", "yyyyyyyyyyy.", "kkkkkkkkkkk.", "............"],
	eye = ["............", "....yyyy....", "..yywwwwyy..", ".ywwyyyywwy.", "ywwyykkyywwy", "ywwykwkkywwy", "ywwyykkyywwy", ".ywwyyyywwy.", "..yywwwwyy..", "....yyyy....", "............", "............"],
	book = [".yyyy..yyyy.", "ywyyy..yyywy", "ywwyyy yywwy", "ywwyyy yywwy", "ywwyyy yywwy", "yyyyyy yyyyy", "yyyyyy yyyyy", "yyyyyy yyyyy", "yyyyyyyyyyyy", "..yyyyyyyy..", ".....yy.....", "............"],
	crystal = [".....ww.....", "....wwyy....", "...wwyyyy...", "..wwyyyyyy..", ".wwyyyyyyyy.", ".wywyyyyyyy.", ".wywyyyyyyy.", "..ywyyyyyy..", "...wyyyyy...", "....yyyy....", ".....yy.....", "............"],
	flame = ["......w.....", ".....wy.....", "....wyy.....", "....wyyy....", "..y.yyyyy...", "..yyyywyyy..", ".yyyywwwyy..", ".yyywwwwyyy.", ".yyyywwwyyy.", "..yyyyyyyy..", "...yyyyyy...", "............"],
	skull = ["...yyyyyy...", "..ywwwwyyy..", ".ywwyyyyyyy.", ".ywwyyyyyyy.", ".yykkyykkyy.", ".yykkyykkyy.", "..yyyyyyyy..", "...yykkyy...", "...yyyyyy...", "...y.yy.y...", "............", "............"],
	potion = ["....yyyy....", "....ywwy....", ".....yy.....", "....ywwy....", "...ywwyyy...", "..ywwyyyyy..", ".ywwyyyyyyy.", ".yyyyyyyyyy.", ".yyyyyyyyyy.", "..yyyyyyyy..", "...yyyyyy...", "............"],
	coin = ["....yyyy....", "..yywwyyyy..", ".yywwyyyyyy.", ".ywwyyyyyyy.", "ywwyywwyyyyy", "ywwyywwyyyyy", "yyyyywwyyyyy", "yyyyywwyyyyy", ".yyyyyyyyyy.", ".yyyyyyyyyy.", "..yyyyyyyy..", "....yyyy...."],
	egg = [".....yy.....", "....ywwy....", "...ywwwyy...", "..ywwwyyyy..", "..ywwyyyyy..", ".ywwyyyyyyy.", ".ywwyyyyyyy.", ".yyyyyyyyyy.", ".yyyyyyyyyy.", "..yyyyyyyy..", "...yyyyyy...", "............"]
}
static var _cache: Dictionary = {}

static func symbol(id: String, tint := UIStyle.LEGACY) -> Texture2D:
	var key := id + tint.to_html()
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(PixelArt.image_from_rows(PackedStringArray(SYMBOLS.get(id, SYMBOLS.crystal)), {k = Color("100f19"), g = tint.darkened(.4), y = tint, w = tint.lightened(.55)}))
	return _cache[key]

static func perk(node: Dictionary) -> Texture2D:
	var key := str(node.id)
	if _cache.has(key): return _cache[key]
	var tint := UIStyle.SOULBOUND
	for branch: Dictionary in LegacyDefs.data().branches:
		if branch.id == node.branch: tint = Color(str(branch.color))
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var seed_value := absi(key.hash())
	for y in 64:
		for x in 64:
			var radius := Vector2(x - 31.5, y - 28.0).length() / 44.0
			var noise := float(posmod(x * 1747 + y * 3517 + seed_value, 19)) / 500.0
			var c := Color("13111e").lerp(tint.darkened(.72), maxf(0.0, 1.0-radius) * .8 + noise)
			image.set_pixel(x, y, c)
	# A painted constellation, individual to each perk.
	for i in 16:
		var at := Vector2i(6 + posmod(seed_value + i * 271, 52), 7 + posmod(seed_value / 11 + i * 173, 49))
		image.set_pixelv(at, tint.lightened(.2))
		if i % 4 == 0:
			image.set_pixel(at.x + 1, at.y, tint.darkened(.2))
	var pixels := (symbol(str(node.icon), tint) as ImageTexture).get_image()
	for y in pixels.get_height():
		for x in pixels.get_width():
			var c := pixels.get_pixel(x, y)
			if c.a < .1: continue
			for dy in 3:
				for dx in 3: image.set_pixel(14 + x * 3 + dx, 12 + y * 3 + dy, c)
	for i in int(node.tier):
		for x in 5: image.set_pixel(17 + i * 7 + x, 55, tint.lightened(.35))
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]

static func blessed_badge() -> Texture2D:
	if _cache.has("blessed_badge"): return _cache.blessed_badge
	var image := Image.create_empty(96, 25, false, Image.FORMAT_RGBA8)
	for y in 25:
		for x in 96:
			var edge := 3 + posmod(y * 7, 4)
			if x < edge or x >= 96-edge or y < 2 or y > 22: continue
			image.set_pixel(x,y, Color("b99a61").lerp(Color("4f735b"), float(posmod(x*3+y*17,13))/24.0))
	_cache.blessed_badge = ImageTexture.create_from_image(image)
	return _cache.blessed_badge

static func points_icon() -> Texture2D:
	return preload("res://assets/ui/tactical/legacy_points.svg")
