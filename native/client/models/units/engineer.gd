extends RefCounted
## Engineer Squad: yellow work gear, tool packs and a trolley of welding gas. Two weld
## on one knee while the others work with wrenches beside their cases.
const Infantry = preload("res://client/models/infantry.gd")
const TRADES := [Infantry.WELDER, Infantry.MECHANIC, Infantry.WELDER, Infantry.MECHANIC, Infantry.MECHANIC]
## The figures cast their own soft shadows.
const CONTACT := 0.0


static func create(team: Color, style: String) -> Node3D:
	return Infantry.squad(TRADES, team, style, true)


static func animate(squad: Node3D, state: Dictionary, time: float, dt: float) -> void:
	Infantry.animate(squad, state, time, dt)
