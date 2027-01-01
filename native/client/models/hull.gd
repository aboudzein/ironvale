extends "res://client/models/airframe.gd"
## Builds what floats, with the tools and the shader of what flies. A ship is one mesh
## with everything in it, and all of one kind and side are drawn in one call.
##
## Local +X is the bow, lengths are metres, and y = 0 is the water when it lies at rest.
## There is a whole hull below that, because a ship is built and launched on dry land.
##
## The numbers of a row mean something else than for an aircraft:
##
##   travel   the fraction is where its guns look, as a part of a full turn to the left.
##            The whole number says who stands in a hold, see cargo() in ships.gd. From
##            100 to 200 it is how much of the hull has been built
##   recoil   how far its ramp is down or its tubes are up, 0 to 1, plus 2 when it is
##            hurt and 4 when it is about to sink
##   pace     how far its guns are still pushed back by the last shot, 0 to 1. For a
##            submarine how far it has risen, 0 under water and 1 on the surface
##   clock    seconds. Radars and lamps follow it
##
## ships.gd works them out. Nobody else needs to know how they are packed.
const BOTTOM := Color("7a2f26")


func _init(team := BLUE, style := "vale") -> void:
	super(team, style)


## One mesh, with its stern and bow for the slip.
func finish_afloat(look: GDScript) -> ArrayMesh:
	var plan := look.get_script_constant_map()
	if plan.get("DRAUGHT", 0.0) > 0.0:
		_top_first()
	return finish_aloft(PackedVector3Array(), plan.get("RACK", Vector2.ZERO), 0.0,
		{"draught": plan.get("DRAUGHT", 0.0), "keel": Vector2(-look.LENGTH * 0.5 - 0.02, look.LENGTH * 0.5 + 0.02)})


## Under water a hull is laid flat and shows through itself unless what lies on top
## is drawn first.
func _top_first() -> void:
	var faces := []
	for i in range(0, _indices.size(), 3):
		faces.append([-(_points[_indices[i]].y + _points[_indices[i + 1]].y + _points[_indices[i + 2]].y), i])
	faces.sort()
	var sorted := PackedInt32Array()
	for row: Array in faces:
		for k in 3:
			sorted.append(_indices[row[1] + k])
	_indices = sorted
