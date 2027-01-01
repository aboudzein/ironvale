extends RefCounted
## Field Operator: two people in cool grey. One carries a tall white pack with a dish
## folded on top, the other goes along to keep watch. They kneel to work, and the
## dish rises, opens toward its target and blinks.
##
## state.doing is "hack" while they are connected or breaking in, and state.aim is
## the bearing of the building, as for a gun.
const Infantry = preload("res://client/models/infantry.gd")
const FIGURES := 2
const TRADES := [Infantry.OPERATOR, Infantry.RIFLE]
## The figures cast their own soft shadows.
const CONTACT := 0.0


static func create(team: Color, style: String) -> Node3D:
	return Infantry.squad(TRADES, team, style)


static func animate(squad: Node3D, state: Dictionary, time: float, dt: float) -> void:
	Infantry.animate(squad, state, time, dt)
