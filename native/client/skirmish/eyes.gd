extends RefCounted
## Does the player have this unit, truck or building in front of them, so that the field
## draws it as it stands? Everything that draws a record asks here.
##
## game.shows() knows what may be known at all. A hidden submarine is in plain sight and
## must not show. It also says yes to a hacker who was traced and stands in the fog, and
## that one gets a mark on the map but no picture.
##
## This is asked for every enemy on every tick. So the plain question comes first, and the
## rules are only asked about something that can hide at all, which carries "hidden".


static func see(game, record: Dictionary) -> bool:
	return record.owner == "player" or (game.sees(record.pos) and (not record.has("hidden") or game.shows(record)))


## A hidden fight must neither make a sound nor delay background drawing.
## A captured gun may fire for us where neither end of the shot is in sight.
static func combat(game, event: Dictionary) -> bool:
	if event.type == "shot":
		return game.sees(event.from) or game.sees(event.to)
	# A blast can reach a submerged ship even in water we can see. The
	# shield that saved it must not mark its position with a ripple.
	if event.type == "held" and event.side != game.player.id:
		var target: Dictionary = game.find(event.id)
		return game.sees(event.pos) and not target.is_empty() and game.shows(target)
	return event.side == game.player.id or (not event.get("hidden", false) and game.sees(event.pos))
