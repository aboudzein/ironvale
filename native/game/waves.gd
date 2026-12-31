extends RefCounted
## Entrance indices run clockwise from west. Letters specify deployment order.

const UNITS := preload("res://game/hostiles.gd").UNITS
const DATA := [
	{"health": 80, "entrances": [0], "column": "SSSSSSSSS"},
	{"health": 95, "entrances": [1], "column": "SSSTSSTSSS"},
	{"health": 120, "entrances": [7], "column": "TSSTSSTSSTS"},
	{"health": 145, "entrances": [4], "column": "SSSHTSSTSTSS"},
	{"health": 174, "entrances": [0, 4], "column": "TTSSSTTTSSSTSS"},
	{"health": 195, "entrances": [2, 6], "column": "STHTTHSTSTTHSS"},
	{"health": 215, "entrances": [3, 5], "column": "TTSSTTSSTHTTSSS"},
	{"health": 235, "entrances": [1, 7], "column": "HTSSTHHTSSTTHTSS"},
	{"health": 258, "entrances": [0, 3, 6], "column": "TTSHTTSSSTTHTTSSSS"},
	{"health": 282, "entrances": [1, 4, 7], "column": "HSTTTHSSTTTHSHTTTSS"},
	{"health": 305, "entrances": [2, 5, 0], "column": "THTSSSHTTTHTSSSHTTSS"},
	{"health": 330, "entrances": [0, 2, 4, 6], "column": "HTTHSSHTTHSSHTTHSSHTTS"},
]


static func entrance(wave: int, deployed: int) -> int:
	var fronts: Array = DATA[wave - 1].entrances
	# Show at least one unit on each active front, then alternate small columns.
	var batch := deployed if deployed < fronts.size() else floori((deployed - fronts.size()) / 3.0)
	return fronts[batch % fronts.size()]
