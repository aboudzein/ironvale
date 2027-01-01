extends RefCounted
## Rocket Squad: two gunners with launcher tubes on the shoulder, covered by three
## riflemen. The escorts fall first, so a weakened squad keeps its launchers longest.
const Infantry = preload("res://client/models/infantry.gd")
const TRADES := [Infantry.LAUNCHER, Infantry.LAUNCHER, Infantry.RIFLE, Infantry.RIFLE, Infantry.RIFLE]
## The figures cast their own soft shadows.
const CONTACT := 0.0


static func create(team: Color, style: String) -> Node3D:
	return Infantry.squad(TRADES, team, style)


static func animate(squad: Node3D, state: Dictionary, time: float, dt: float) -> void:
	Infantry.animate(squad, state, time, dt)
