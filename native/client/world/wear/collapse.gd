extends RefCounted
## The seconds in which a building comes down, as a function of its age. ruin.gd
## owns the model and calls this while it falls.
##
##   seconds(radius)        how long it takes. A gun post drops, a hall goes slowly
##   amount(age, radius)    0 standing, 1 down
##   blow(air, ...)         queue every blast, cloud and chunk of one collapse. `swept`
##                          is for a building that went down in a blast from outside
##
## All of it is placed by the moment of the collapse and the building's id, so a
## game loaded in the middle shows the rest of the same collapse, and one loaded
## later shows none of it.
const Air = preload("air.gd")
## Beyond this age nothing thrown by a collapse is still moving.
const OVER := 9.0


static func seconds(radius: float) -> float:
	return clampf(0.55 + radius * 1.20, 0.8, 2.0)


static func amount(age: float, radius: float) -> float:
	# It holds for a moment after the first blast, and then goes all at once.
	return clampf((age - 0.16) / seconds(radius), 0.0, 1.0)


static func blow(air: Air, seen: Dictionary, at: Transform3D, radius: float, birth: float, clock: float, seed: float,
		rust: bool, light: bool, swept := false) -> void:
	if clock - birth > OVER:
		return
	var half: Vector2 = seen.half
	var top: float = seen.top
	var fall := seconds(radius)
	var dirt := Color("5f5148b8") if rust else Color("9b9080b8")
	var brick := Color("4f4541") if rust else Color("8b877d")
	if light:
		# Sections break along their length, with dust instead of fire.
		for i in 3:
			var spot := at * Vector3(half.x * (i - 1) * 0.66, top * 0.5, 0)
			air.burst("puff", at * Vector3(half.x * (i - 1) * 0.66, 0.05, 0), birth + i * 0.13, 1.5, seed + i, dirt)
			air.throw(spot, birth + i * 0.13, 5, 0.42, brick, seed + i * 3.0, 0.13)
		air.burst("flash", at * Vector3(0, top * 0.5, 0), birth, 0.45, seed)
		air.burst("sparks", at * Vector3(0, top * 0.5, 0), birth, 0.55, seed, Color.TRANSPARENT, 0.5)
		return
	var size := clampf(radius * 1.25, 0.6, 1.5)
	if swept:
		# Something far larger has just gone off next to it. That brings its own fire.
		air.throw(at * Vector3(0, top * 0.5, 0), birth, roundi(9 * size), radius * 1.3, brick, seed, 0.12 * sqrt(size))
		air.burst("dust", at * Vector3(0, 0.10, 0), birth + fall * 0.35, size, seed + 3.0, dirt, 0.45)
		return
	# Fire breaks out at the worst places first, then the core goes.
	var places: Array = seen.fires
	for i in places.size():
		var when := birth + i * 0.17 * size
		var spot: Vector3 = at * places[i]
		air.burst("flash", spot, when, size * 0.75, seed + i)
		air.burst("ball", spot, when, size * 0.72, seed + i * 5.0)
		air.burst("sparks", spot, when, size, seed + i * 7.0)
	var core := birth + 0.34 * size
	var heart := at * Vector3(0, top * 0.35, 0)
	air.burst("flash", heart, core, size * 1.7, seed + 11.0)
	air.burst("ball", heart, core, size * 1.35, seed + 12.0)
	air.throw(at * Vector3(0, top * 0.55, 0), birth + 0.05, roundi(22 * size), radius * 1.15, brick, seed, 0.13 * sqrt(size))
	air.throw(heart, core, roundi(14 * size), radius * 0.8, brick, seed + 31.0, 0.10 * sqrt(size))
	if not seen.plot.has_area():
		# It breaks into the sea.
		for i in 5:
			var wide := Vector2.from_angle(seed + i * 1.9) * half * 0.8
			air.burst("splash", at * Vector3(wide.x, -0.06, wide.y), birth + fall * (0.3 + 0.16 * i), size * 1.2, seed + 20.0 + i)
		return
	# Masonry dust rolls out as the walls land, in two waves.
	air.burst("dust", at * Vector3(0, 0.10, 0), birth + fall * 0.30, size, seed + 3.0, dirt)
	air.burst("dust", at * Vector3(0, 0.10, 0), birth + fall * 0.66, size * 0.8, seed + 4.0, dirt, 0.6)
