extends SceneTree
## The missiles that the Silo, the battlefield and the cards share.
const Coat = preload("res://client/models/coat.gd")
const Forge = preload("res://client/models/forge.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const SIDES := {"vale": Forge.BLUE, "cinder": Forge.CRIMSON}
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	for style: String in SIDES:
		var big := Rocketry.strategic(SIDES[style], style)
		var slim := Rocketry.dart(SIDES[style], style)
		_check(big == Rocketry.strategic(SIDES[style], style) and slim == Rocketry.dart(SIDES[style], style), "A missile is built twice")
		_sound("strategic of " + style, big, 2600)
		_sound("dart of " + style, slim, 400)
		# The ends are where flames, trails and the flash begin.
		var box := big.get_aabb()
		var ends := Rocketry.points("strategic")
		_check(ends[0] == Vector3.ZERO and absf(box.position.y) < 0.002 and absf(box.end.y - ends[1].y) < 0.002, "The big one is not where it says: %s" % box)
		_check(absf(box.get_center().x) < 0.002 and absf(box.get_center().z) < 0.002 and box.size.y > box.size.x * 2.5, "The big one doesn't stand upright: %s" % box)
		box = slim.get_aabb()
		ends = Rocketry.points("dart")
		_check(ends[0] == Vector3.ZERO and absf(box.position.z) < 0.002 and absf(box.end.z - ends[1].z) < 0.002, "The slim one is not where it says: %s" % box)
		_check(absf(box.get_center().x) < 0.002 and absf(box.get_center().y) < 0.002 and box.size.z > box.size.x * 3.0, "The slim one doesn't fly along its nose: %s" % box)
		_broken(style, big.get_aabb())
	_check(Rocketry.strategic(Forge.BLUE) != Rocketry.strategic(Forge.CRIMSON, "cinder"), "Both sides fire the same missile")
	# A building lists the plain one in its own color and is painted over afterwards.
	var painted: ArrayMesh = preload("res://client/models/cinder_forge.gd").repaint(Rocketry.strategic(Forge.CRIMSON))
	_check(painted == Rocketry.strategic(Forge.CRIMSON, "cinder"), "The missile in the Union's Silo is another one than in the air")
	_check(Rocketry.points("bottle") == [], "A missile nobody has has ends")
	print("Rocketry: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _sound(label: String, mesh: ArrayMesh, most: int) -> void:
	_check(mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == Coat.stock(), label + " brings a material of its own")
	var faces := mesh.get_faces()
	_check(faces.size() / 3 <= most, "%s costs %d triangles" % [label, faces.size() / 3])
	var sound := not faces.is_empty()
	for i in range(0, faces.size(), 3):
		sound = sound and (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() > 1e-16
	_check(sound, label + " has broken faces")


## Put back together, the pieces are as long as the missile was.
func _broken(style: String, whole: AABB) -> void:
	var list := Rocketry.pieces(SIDES[style], style)
	_check(list.size() == 3, "It breaks into %d pieces" % list.size())
	var all := AABB(Vector3(0, 0.5, 0), Vector3.ZERO)
	for piece: Dictionary in list:
		_sound("a piece of " + style, piece.mesh, 1400)
		_check(absf(piece.mesh.get_aabb().get_center().y) < 0.03, "A piece doesn't tumble around its middle")
		all = all.merge(piece.at * piece.mesh.get_aabb())
	_check(absf(all.size.y - whole.size.y) < 0.01 and absf(all.position.y - whole.position.y) < 0.01, "The pieces make %s and not %s" % [all, whole])
