extends RefCounted
## Rifle Squad: five soldiers in light kit who run with rifles at port and take a
## knee to fire.
const Infantry = preload("res://client/models/infantry.gd")
const TRADES := [Infantry.RIFLE, Infantry.RIFLE, Infantry.RIFLE, Infantry.RIFLE, Infantry.RIFLE]
## The figures cast their own soft shadows.
const CONTACT := 0.0


static func create(team: Color, style: String) -> Node3D:
	return Infantry.squad(TRADES, team, style)


static func animate(squad: Node3D, state: Dictionary, time: float, dt: float) -> void:
	Infantry.animate(squad, state, time, dt)
