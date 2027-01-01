extends RefCounted
const Rules = preload("res://game/rules.gd")
var cuts := Rules.CUTS.duplicate()


func report() -> Dictionary:
	return {"cuts": cuts.duplicate(), "why": "Standing orders are not available yet"}


func change(_key: String) -> String:
	return "Standing orders are not available yet"
