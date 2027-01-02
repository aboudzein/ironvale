extends RefCounted
## The two largest explosions of the game: a strategic missile that comes down, and a
## Fusion Reactor that melts. Both are placed by the crater the rules remember, so a game
## loaded in the middle of one shows the rest of it.
##
##   Blast.play(crater, clock) -> Dictionary   a show that is put up piece by piece
##   Blast.go_on(air, show, clock)             every frame until `steps` is empty. Each piece
##                                             is there before its time, and one frame never
##                                             has to make all of them. `fires` keep burning
##                                             until `until` and are the caller's to drop.
##                                             `glow` is the ember light of the ground
##   Blast.spare(air, crater, show)            put out what burns where a shield held, for
##                                             somebody who learns of the shield only now
##   Blast.wave(crater, pos)                   seconds after the hit until it gets there
##   Blast.shake(crater, clock, center, span)  how far the picture jumps
##
## The missile is fire: a white flash, a ring of dust that runs outward, a leaning column
## and burning pieces that trail smoke. The reactor is light: half a second of blue arcs
## around a shaft before anything breaks, then a cold blast and steam.
const Air = preload("air.gd")
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
## How long a reactor shines before it bursts.
const FUSE := 0.5
## After this the battle can be seen again.
const OVER := 2.6
const BURNS := 24.0
## Small fires that are left.
const FIRES := 13
const FROTH := 40.0
## How high a shield of one metre stands over its middle. skirmish/domes.gd draws it.
const SHELL := 0.56
## The ring of dust runs at this pace and slows down as it arrives.
const PACE := 6.0
const COLD := Color("58d0ff")
## A piece is made this long before it is seen. It has to be more than a slow frame takes.
const AHEAD := 0.045


static func fuse(crater: Dictionary) -> float:
	return FUSE if crater.kind == "reactor" else 0.0


## It takes a third of a second to the edge, and a reactor its half second more.
static func wave(crater: Dictionary, pos: Vector2) -> float:
	var far := clampf(Terrain.distance(pos, crater.pos) / crater.reach, 0.0, 1.0)
	return fuse(crater) - log(1.0 - far * 0.865) / PACE


## Ground that is covered by a shield which held.
static func covered(crater: Dictionary, pos: Vector2) -> bool:
	return crater.domes.any(func(dome: Dictionary) -> bool: return Terrain.distance(pos, dome.pos) <= dome.radius)


# The sea, or a lake on a map without one.
static func _wet(pos: Vector2) -> bool:
	return Terrain.water(pos) or Terrain.LAKES.any(func(i: int) -> bool:
		var lake: Vector4 = Terrain.EDGES[i]
		return ((pos - Vector2(lake.x, lake.y)) / Vector2(lake.z, lake.w)).length() < 0.95)


static func _dice(seed: float, lane: float) -> float:
	return fposmod(sin(seed * 91.7 + lane * 37.3) * 43758.5, 1.0)


static func play(crater: Dictionary, clock: float) -> Dictionary:
	var fires: Array[Dictionary] = []
	var steps := []
	var show := {"crater": crater, "fires": fires, "glow": {}, "steps": steps, "domes": crater.domes.size()}
	var birth: float = crater.at + fuse(crater)
	if clock > birth + FROTH:
		return show
	var seed := fposmod(crater.pos.x * 0.37 + crater.pos.y * 0.11, 89.0)
	var wide: float = crater.reach / Camera.UNITS
	var cold: bool = crater.kind == "reactor"
	var wet := _wet(crater.pos)
	var held := covered(crater, crater.pos)
	var foot := Camera.ground(crater.pos, -0.07 if wet else 0.0)
	# A shield takes it on its shell, and nothing below that is touched.
	var lift := 0.0
	for dome: Dictionary in crater.domes:
		var off: float = Terrain.distance(crater.pos, dome.pos) / dome.radius
		if off < 1.0:
			lift = maxf(lift, SHELL * dome.radius / Camera.UNITS * sqrt(1.0 - off * off))
	var heart := foot + Vector3(0, lift + 0.7, 0)
	if clock < birth + OVER * 2.0:
		if cold:
			steps.append([crater.at, func(air: Air) -> void: _overload(air, crater.at, foot, wide, seed)])
		steps.append([birth, func(air: Air) -> void: _burst(air, birth, foot, heart, wide, seed, cold, held)])
		if not held:
			steps.append([birth, func(air: Air) -> void: _ring(air, birth, foot, wide, seed, cold, wet)])
			steps.append([birth + 0.06, func(air: Air) -> void: _column(air, birth + 0.06, foot, seed, cold, wet)])
			steps.append([birth + 0.08, func(air: Air) -> void: _pieces(air, birth + 0.08, foot, wide, seed, cold, wet)])
	steps.append([birth + 0.13, func(air: Air) -> void:
		if wet:
			air.cast("froth", foot + Vector3(0, 0.012, 0), birth + 0.13, seed, {"size": wide * 1.05, "life": FROTH})
		elif show.crater.domes.is_empty():
			show.glow = air.cast("cinders", foot + Vector3(0, 0.012, 0), birth + 0.13, seed, {"size": wide * 0.80, "life": BURNS,
				"tint": "2fc4ffff" if cold else "ff5a14ff"})])
	if clock < birth + BURNS:
		for i in FIRES:
			steps.append([birth + 0.2 + i * 0.03, func(air: Air) -> void: _smoulder(air, show.crater, birth, seed, cold, i, fires)])
	return show


static func go_on(air: Air, show: Dictionary, clock: float) -> void:
	var steps: Array = show.steps
	var idle := true
	while not steps.is_empty() and (idle or steps[0][0] < clock + AHEAD):
		steps.pop_front()[1].call(air)
		idle = false


static func spare(air: Air, crater: Dictionary, show: Dictionary) -> void:
	show.crater = crater
	show.domes = crater.domes.size()
	if not show.glow.is_empty():
		air.quench(show.glow)
	var fires: Array = show.fires
	for i in range(fires.size() - 1, -1, -1):
		if covered(crater, Vector2(fires[i].at.x, fires[i].at.z * Terrain.ASPECT) * Camera.UNITS):
			air.drop(fires[i])
			fires.remove_at(i)


# Light first: it climbs out of the core, and lightning crawls over the ground.
static func _overload(air: Air, at: float, foot: Vector3, wide: float, seed: float) -> void:
	var core := foot + Vector3(0, 0.55, 0)
	air.cast("shaft", foot, at, seed, {})
	air.cast("shaft", foot, at + 0.06, seed + 4.0, {"size": 0.35, "speed": 9.0, "life": 0.9, "tint": "d8f8ffff"})
	air.cast("arc", core, at, seed, {"life": FUSE + 0.15, "spill": 0.05})
	air.cast("arc", foot + Vector3(0, 0.06, 0), at + 0.12, seed + 20.0, {"life": FUSE + 0.5, "speed": wide * 0.85, "spread": 0.06, "size": 0.26, "count": 12, "spill": 0.1})
	for i in 3:
		air.cast("wave", foot + Vector3(0, 0.03 + i * 0.01, 0), at + i * 0.15, seed + i, {"size": wide * (0.45 + i * 0.16), "life": 0.34, "tint": "3fb8ffb0"})
	air.cast("flash", core, at, seed, {"size": wide * 0.9, "life": FUSE + 0.1, "tint": "49c4ff70"})


static func _burst(air: Air, birth: float, foot: Vector3, heart: Vector3, wide: float, seed: float, cold: bool, held: bool) -> void:
	# One flash lights the whole picture for a moment, and a smaller one blinds.
	air.cast("flash", heart, birth, seed, {"size": wide * 8.0, "life": 0.45, "tint": "4f9fc8ff" if cold else "c8a070ff"})
	air.cast("flash", heart, birth, seed + 1.0, {"size": wide * 2.4, "life": 0.55, "tint": "c8f2ffff" if cold else "ffe2b0ff"})
	air.cast("ball", heart, birth, seed + 2.0, {"count": 30, "life": 1.15 if cold else 1.5, "size": 0.85, "speed": 4.6, "spread": 0.35, "growth": 1.35,
		"spill": 0.12, "tint": "3a5566c0" if cold else "2b2421d0"})
	air.cast("sparks", heart, birth, seed + 3.0, {"count": 46, "life": 1.3, "size": 0.020, "speed": 4.6, "tint": "9ce8ffff" if cold else "ffb24dff"})
	var ground := foot + Vector3(0, 0.03, 0)
	air.cast("wave", heart if held else ground, birth, seed, {"size": wide * (0.7 if held else 1.12), "tint": "8fdcffff" if cold else "ffd9a0ff"})


static func _ring(air: Air, birth: float, foot: Vector3, wide: float, seed: float, cold: bool, wet: bool) -> void:
	var dust := "a9b6b4b0" if cold else "a08c6fb4"
	if wet:
		dust = "d6e3e6b8"
	air.cast("wall", foot + Vector3(0, 0.03, 0), birth, seed + 5.0, {"spread": wide, "tint": dust, "speed": PACE})


# Steam goes straight up and thins out, where the missile leaves a dark, torn column.
static func _column(air: Air, birth: float, foot: Vector3, seed: float, cold: bool, wet: bool) -> void:
	air.cast("stem", foot, birth, seed + 7.0, {"tint": "8fb0bea0" if cold else ("b9c4c6c8" if wet else "352f2cd8"),
		"speed": 3.2 if cold else 4.4, "count": 40 if cold else 72, "life": 1.9 if cold else 2.5})


# Burning pieces that trail smoke, and solid ones that lie where they land.
static func _pieces(air: Air, birth: float, foot: Vector3, wide: float, seed: float, cold: bool, wet: bool) -> void:
	for i in (4 if cold else 9):
		var way := Vector2.from_angle(TAU * (i + _dice(seed + i, 1.0) * 0.7) / (4.0 if cold else 9.0)) * lerpf(0.55, 1.15, _dice(seed + i, 2.0))
		air.cast("trail", foot + Vector3(0, 0.3, 0), birth, seed + i * 3.1, {"lean": way, "speed": lerpf(1.5, 2.3, _dice(seed + i, 3.0)),
			"spread": lerpf(0.9, 1.5, _dice(seed + i, 4.0)), "tint": "7f98a4a0" if cold else "3a3431c0"})
	if wet:
		for i in 9:
			var spot := foot + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * wide * (0.25 + 0.5 * _dice(seed + i, 5.0))
			air.burst("splash", spot, birth + 0.1 + i * 0.03, 2.2, seed + i)
		return
	air.throw(foot + Vector3(0, 0.3, 0), birth, 44, wide * 0.72, Color("54483e"), seed, 0.14)


# One of those that still burn when the dust has settled: small fires, far enough from
# each other to see the ground between them, and never on ore or under a shield.
static func _smoulder(air: Air, crater: Dictionary, birth: float, seed: float, cold: bool, i: int, fires: Array[Dictionary]) -> void:
	var away: float = crater.reach * lerpf(0.10, 0.95, sqrt((i + 0.4) / FIRES))
	var pos: Vector2 = crater.pos + Vector2.from_angle(seed + i * 2.4) * away / Terrain.GROUND
	if Terrain.blocked(pos, 0.0) or covered(crater, pos) \
			or Terrain.ORE.any(func(ore: Vector2) -> bool: return Terrain.distance(ore, pos) < 110.0):
		return
	var at := Camera.ground(pos, 0.03)
	var since := birth + 0.2 + i * 0.03
	var size := lerpf(0.5, 0.95, _dice(seed + i, 6.0))
	var until := birth + lerpf(9.0, BURNS, _dice(seed + i, 7.0))
	if not cold:
		fires.append(air.plume("flame", at, since, 0.9, size))
		air.lasts(fires[-1], until)
	if i % 2 == 0:
		fires.append(air.plume("steam" if cold else "ember", at, since + 0.6, 1.0, size * (1.7 if cold else 1.3)))
		air.lasts(fires[-1], until + 1.0)


## A short jolt when the wave comes by. `span` is half of what the view shows, both in map
## units. Further away than that nothing moves.
static func shake(crater: Dictionary, clock: float, center: Vector2, span: float) -> Vector3:
	var age: float = clock - crater.at - fuse(crater)
	if age < 0.0 or age >= 1.0:
		return Vector3.ZERO
	var near := 1.0 - smoothstep(span + crater.reach, span * 1.6 + crater.reach * 2.0, Terrain.distance(center, crater.pos))
	var force := 0.075 * near * pow(1.0 - age, 2.5)
	return Vector3(sin(age * 61.0), sin(age * 47.0 + 1.0), sin(age * 53.0 + 2.0)) * force
