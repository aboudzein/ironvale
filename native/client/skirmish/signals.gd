extends RefCounted
## What the player may know about hackers on this frame: where their own are at
## work, and which of their own buildings somebody else is in. Everything the field
## draws about hackers starts here, so this is the one place that keeps secrets.
## It never looks at the Union's hackers, and a target counts only while the
## player has it on their map.
##
## The fields a hacker and a breach have are described with the rules. Nothing here
## changes them.

## Somebody in a building, or on the way in.
class Guest:
	var op := ""
	var state := ""
	var work := 0.0
	var trace := 0.0


class Hold:
	var id := 0
	# The player's hacker in somebody else's building, or the other way round.
	var own := false
	var guests: Array[Guest] = []
	var inside := false
	# What each of them does, or "" for one on the way in. While this stays the same,
	# nothing about the building has to be built again.
	var spells: Array[String] = []


## The player's hackers that have a line, as the game's own records.
var links: Array[Dictionary] = []
## Building id -> Hold.
var holds := {}
## Field Operator id -> the map point its dish looks at.
var dishes := {}
## Bureau id -> how many of its hackers are connected.
var seats := {}
## Ids of the player's hackers who were found and cut off.
var severed := {}
var _quiet := true


func read(game) -> void:
	# The rules keep a list of every building that somebody is in.
	var quiet: bool = game.player.hackers.is_empty() and game.intrusions.is_empty()
	if quiet and _quiet:
		return
	_quiet = quiet
	links.clear()
	holds.clear()
	dishes.clear()
	seats.clear()
	severed.clear()
	for hacker: Dictionary in game.player.hackers:
		_follow(game, hacker)
	for id: int in game.intrusions:
		if game.intrusions[id].owner == "player":
			for breach: Dictionary in game.intrusions[id].breaches:
				_enter(id, false, breach)


func _follow(game, hacker: Dictionary) -> void:
	if hacker.state == "cut":
		severed[hacker.id] = true
	if hacker.state not in ["breaking", "connected"]:
		return
	if hacker.seat and hacker.state == "connected":
		seats[hacker.seat] = seats.get(hacker.seat, 0) + 1
	# Somebody on guard has no target. One that left the map takes the line with it.
	var target: Dictionary = game.scouted.get(hacker.target, {})
	if target.is_empty():
		return
	links.append(hacker)
	if hacker.unit:
		dishes[hacker.unit] = target.pos
	_enter(hacker.target, true, hacker)


func _enter(id: int, own: bool, record: Dictionary) -> void:
	var hold: Hold = holds.get(id)
	if hold == null:
		hold = Hold.new()
		hold.id = id
		hold.own = own
		holds[id] = hold
	var guest := Guest.new()
	guest.op = record.op
	guest.state = record.state
	guest.work = record.work
	guest.trace = record.trace
	hold.guests.append(guest)
	var connected := guest.state == "connected"
	hold.inside = hold.inside or connected
	hold.spells.append(guest.op if connected else "")
