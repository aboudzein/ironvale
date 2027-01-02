extends RefCounted
## A light passes over whatever was just selected, on the model itself. It is there at once
## and has faded a third of a second later. After that marks.gd says who is selected.
##
## Nothing flashes while the selection stays as it is, and what was selected before the
## first picture of a match doesn't flash either. The seconds are the player's own and not
## the game's, so it works in a pause as well.
##
## Vehicles, ships, aircraft and sound walls are rows that herd.gd lights, a squad has a
## number for it in company.gd, and a building in whole.gd. What is left are parts with a
## material for all of their kind: a gun on its mount, a gate, a hurt wall, a vehicle in its
## refit rig. Those get a coat of light over their paint.
const Armada = preload("armada.gd")
const Coat = preload("res://client/models/coat.gd")
const Grip = preload("grip.gd")
const Herd = preload("herd.gd")
const COAT = preload("flash.gdshader")
const LASTS := 0.3
const PARTS: Array[NodePath] = [^"Body", ^"Turret", ^"Gear"]


class Lit:
	var record: Dictionary
	var age := 0.0
	# What was lit for it: rows and their herd, a squad or a joined building, and a coat on
	# parts of a model.
	var herd: Herd
	var stall: Herd.Stall
	var body: Node
	var model: Node3D
	var coat: ShaderMaterial
	var clad: Array[MeshInstance3D] = []


var _field
var _seen := []
var _begun := false
var _lit := {}


func _init(field) -> void:
	_field = field


## How brightly this is lit right now, from 0 to 1, for tests.
func glow(id: int) -> float:
	return _strength(_lit[id].age) if _lit.has(id) else 0.0


func count() -> int:
	return _lit.size()


static func _strength(age: float) -> float:
	var left := 1.0 - age / LASTS
	return left * sqrt(left) if left > 0.0 else 0.0


## Call it after everything on the field has been placed. `passed` is real time.
func present(game, selected: Array, passed: float) -> void:
	if _begun and _lit.is_empty() and selected == _seen:
		return
	for lit: Lit in _lit.values():
		lit.age += passed
	if selected != _seen:
		_compare(game, selected)
	_begun = true
	for id: int in _lit.keys():
		var lit: Lit = _lit[id]
		if lit.age >= LASTS or not _shine(lit, _strength(lit.age)):
			_put_out(lit)
			_lit.erase(id)


func _compare(game, selected: Array) -> void:
	var before := {}
	for id: int in _seen:
		before[id] = true
	_seen = selected.duplicate()
	if not _begun:
		return
	for id: int in selected:
		var record: Dictionary = game.find(id)
		if not before.has(id) and not record.is_empty():
			_lit[id] = Lit.new()
			_lit[id].record = record
	for id: int in _lit.keys():
		if id not in selected:
			_put_out(_lit[id])
			_lit.erase(id)


## False for something that isn't on the field any more.
func _shine(lit: Lit, glow_: float) -> bool:
	var record := lit.record
	if record.has("ready"):
		var hall = _field.estate.find(record.id)
		if hall == null or hall.node == null:
			return false
		if hall.stall and hall.stall.inside:
			_row(lit, _field.estate.herd, hall.stall, glow_)
		else:
			if hall.node.has_meta(&"whole"):
				lit.body = hall.node.get_meta(&"whole")
				lit.body.light(glow_)
			_coat(lit, hall.node, _walls(hall.node) if lit.model != hall.node else [], glow_)
		return true
	var layer = _field.wing if record.has("height") else (_field.armada if Armada.sails(record) else _field.ranks)
	var actor = layer.find(record.id)
	if actor == null:
		return false
	if actor.stall:
		_row(lit, layer.herd, actor.stall, glow_)
	if layer == _field.ranks and actor.node:
		if actor.squad:
			lit.body = actor.node.get_child(0)
			lit.body.light(glow_)
		else:
			_coat(lit, actor.node, _hull(actor.node) if lit.model != actor.node else [], glow_)
	return true


func _row(lit: Lit, herd: Herd, stall: Herd.Stall, glow_: float) -> void:
	if lit.stall != stall:
		if lit.stall:
			lit.herd.light(lit.stall, 0.0)
		lit.herd = herd
		lit.stall = stall
	herd.light(stall, glow_)


func _put_out(lit: Lit) -> void:
	if lit.stall:
		lit.herd.light(lit.stall, 0.0)
	if is_instance_valid(lit.body):
		lit.body.light(0.0)
	for part in lit.clad:
		if is_instance_valid(part):
			_strip(part, lit.coat)


# A coat of light --------------------------------------------------------------

static func coat() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = COAT
	paint.render_priority = 3
	return paint


func _coat(lit: Lit, model: Node3D, parts: Array, glow_: float) -> void:
	lit.model = model
	for part: MeshInstance3D in parts:
		if lit.coat == null:
			lit.coat = coat()
			# A wall that is being built is only as tall as it is by now.
			var works: Variant = part.get_instance_shader_parameter(&"works")
			if works is Vector4 and works.z == Coat.NEW and part.material_override:
				lit.coat.set_shader_parameter(&"top", works.x)
		wear(part, lit.coat)
		lit.clad.append(part)
	if lit.coat:
		lit.coat.set_shader_parameter(&"glow", glow_)


## What is painted and not joined.
static func _walls(model: Node3D) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool:
		return part.name != &"Whole" and Grip._solid(part))


## A vehicle in its refit rig. The mark that is taken off it lights up, not the new one.
static func _hull(model: Node3D) -> Array:
	return PARTS.map(model.get_node_or_null).filter(func(part: Node) -> bool: return part is MeshInstance3D)


## The same on a building or a vehicle, for rehearsal.gd.
static func sample(model: Node3D) -> void:
	for part: MeshInstance3D in _walls(model) + _hull(model):
		wear(part, coat())


## Over the paint, and after whatever a hacker has laid there.
static func wear(part: MeshInstance3D, paint: ShaderMaterial) -> void:
	var last := part.material_overlay
	if last == null:
		part.material_overlay = paint
		return
	while last.next_pass and last != paint:
		last = last.next_pass
	if last != paint:
		last.next_pass = paint


static func _strip(part: MeshInstance3D, paint: ShaderMaterial) -> void:
	var last := part.material_overlay
	if last == paint:
		part.material_overlay = null
		return
	while last:
		if last.next_pass == paint:
			last.next_pass = null
		last = last.next_pass
