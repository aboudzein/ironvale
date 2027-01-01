extends RefCounted
const SPEC := {
	"name": "Freight Terminal", "short": "Freight", "tab": "city", "order": 60,
	"price": 800, "power": 10, "radius": 92.0, "sight": 450.0,
	"class": "city", "needs": ["radar"], "group": "trade",
	"text": "Trades alloy and credits by road.",
	"adds": ["Sells 10 alloy for 120 credits", "A second truck", "Trades for 140 credits both ways"],
	"facts": [["TRUCKS", "trucks"], ["SELL", "sell"], ["BUY", "buy"]],
	"jobs": {"trade": {"trucks": [1, 2, 2], "sell": [120, 120, 140], "buy": [160, 160, 140], "lot": 10}},
}
