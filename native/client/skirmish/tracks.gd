extends "res://client/world/trails.gd"
## Tread marks and dust behind the vehicles of both sides. ranks.gd reports what
## it drew this frame, so nothing in the fog leaves a trace.
var _current := {}


func begin(dt: float) -> void:
	_time += dt
	_current = {}


## The player's heavier hulls are told apart by their negative key.
func drive(id: int, kind: String, pos: Vector2, own: bool, dt: float) -> void:
	_observe(-id if own else id, kind, pos, dt, _current)


func finish() -> void:
	# No joining two sightings across unseen ground.
	_seen = _current
	_marks.advance(_time)
	_dust.advance(_time)
