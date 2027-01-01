extends RefCounted
## Tax is quoted per minute. Carry the fractional part between seconds.
static func step(g, side) -> void:
	side.tax_remainder += side.tax
	var credits := floori(side.tax_remainder / 60.0)
	side.tax_remainder -= credits * 60
	pay(g, side, "income", credits, 0, {})
	side.history.append(side.earned)
	if side.history.size() > 61:
		side.history.pop_front()
	side.per_minute = side.earned - side.history.front()


static func pay(g, side, type: String, credits: int, alloy: int, data: Dictionary) -> void:
	side.earned += credits
	side.per_minute = side.earned - side.history.front()
	side.credits += credits
	side.alloy += alloy
	# A trade receipt also names the goods already paid at dispatch.
	data.merge({"amount": credits, "alloy": alloy})
	g.event(side, type, data)
