extends RefCounted
## Shared texture regions. HUD cards and world actors use the same atlas and paint.

const STRUCTURES = preload("res://assets/buildings.webp")
const CONVOY = preload("res://assets/convoy.webp")
const SCENERY = preload("res://assets/scenery.webp")
const WIDTH := {"hq": 236, "cannon": 120, "missile": 121, "power": 132, "refinery": 157, "tesla": 105}
const BUILDINGS := {
	"hq": Rect2(0, 0, 543, 480),
	"cannon": Rect2(544, 0, 494, 477),
	"missile": Rect2(1070, 0, 459, 480),
	"power": Rect2(0, 491, 509, 528),
	"refinery": Rect2(514, 491, 560, 523),
	"tesla": Rect2(1080, 488, 441, 536),
}
const VEHICLES := {
	"scout": [Rect2(21, 69, 348, 290), Rect2(450, 50, 350, 345), Rect2(886, 67, 343, 309)],
	"tank": [Rect2(7, 470, 405, 278), Rect2(425, 454, 408, 342), Rect2(858, 461, 388, 326)],
	"siege": [Rect2(7, 855, 400, 315), Rect2(417, 834, 418, 410), Rect2(844, 848, 407, 376)],
}
const PROPS := {
	"pine": Rect2(57, 4, 405, 511),
	"grove": Rect2(522, 4, 444, 507),
	"rock": Rect2(1026, 118, 506, 374),
	"ore": Rect2(5, 572, 455, 396),
	"camp": Rect2(485, 520, 550, 492),
	"crate": Rect2(1055, 570, 472, 421),
}

static var _frames: Dictionary = {}
static var _vanguard: Array[Texture2D] = []


static func building(sprite: String) -> Texture2D:
	return _frame(STRUCTURES, BUILDINGS.get(sprite, BUILDINGS.cannon))


static func vanguard() -> Texture2D:
	return vehicle("tank", 1, true)


static func vehicle(kind: String, angle: int, friendly: bool = false) -> Texture2D:
	var rect: Rect2 = VEHICLES[kind][angle]
	if not friendly:
		return _frame(CONVOY, rect)
	if _vanguard.is_empty():
		_paint_vanguard()
	return _vanguard[angle]


static func prop(kind: String) -> Texture2D:
	return _frame(SCENERY, PROPS[kind])


static func _frame(sheet: Texture2D, region: Rect2) -> Texture2D:
	if not _frames.has(sheet):
		_frames[sheet] = {}
	var regions: Dictionary = _frames[sheet]
	if not regions.has(region):
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = region
		frame.filter_clip = true
		regions[region] = frame
	return regions[region]


static func _paint_vanguard() -> void:
	# Remap only the excess red paint. Neutral metal, highlights and treads stay intact.
	var source := CONVOY.get_image()
	if source == null or source.is_empty():
		for rect in VEHICLES.tank:
			_vanguard.append(_frame(CONVOY, rect))
		return
	if source.is_compressed():
		source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	source.clear_mipmaps()
	for rect in VEHICLES.tank:
		var patch := source.get_region(Rect2i(rect))
		var pixels := patch.get_data()
		for i in range(0, pixels.size(), 4):
			if pixels[i + 3] == 0:
				continue
			var paint := pixels[i] - maxi(pixels[i + 1], pixels[i + 2])
			if paint > 0:
				pixels[i] -= paint
				pixels[i + 1] = mini(255, pixels[i + 1] + roundi(paint * 0.28))
				pixels[i + 2] = mini(255, pixels[i + 2] + roundi(paint * 1.1))
		patch.set_data(patch.get_width(), patch.get_height(), false, Image.FORMAT_RGBA8, pixels)
		patch.generate_mipmaps()
		_vanguard.append(ImageTexture.create_from_image(patch))
