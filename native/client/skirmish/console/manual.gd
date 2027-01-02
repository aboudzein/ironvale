extends RefCounted
## The field manual, in chapters that follow a match from its first minute to the
## last. Numbers come from the rules, so that a change there can't make it lie. What
## needs a sea has "sea" at its end and is only there on a map that has one.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const COLUMNS := 3
const ROWS := 17
## Who or what stands beside a topic. A missile is drawn as on its clock.
const ART := {
	"WIN AND LOSE": "hq", "MONEY": "refinery", "POWER": "power", "CREW AND BUILDERS": "yard", "SCOUT": "vanguard", "AN ARMY": "factory", "GUNS": "gatling", "WAR": "tank", "PLACE A BUILDING": "barracks",
	"CARDS": "district", "UPGRADES": "cannon", "POWER CUTS": "tesla", "INCOME": "refinery", "REPAIR AND REBUILD": "depot", "WALLS AND GATES": "gate", "SHIELDS AND VEILS": "shield",
	"STANDING ORDERS": "hq", "MARKED SITES": "yard",
	"SELECT": "rifle", "GROUPS": "scout", "MOVE AND ATTACK": "tank", "HOLD": "rocket", "BUNKERS": "bunker", "ENGINEERS": "engineer", "REFIT": "siege", "RADAR": "radar", "ALERTS": "mortar",
	"PADS": "airfield", "IN THE AIR": "gunship", "PATROL": "drone", "AIRSTRIKE": "jet", "TARGETS FOR JETS": "jet", "GUNS THAT AIM UP": "flak", "HARBOR": "shipyard", "UNDER WATER": "submarine", "LANDINGS": "lander",
	"HIRE THEM": "bureau", "BREAK IN": "operator", "WHAT THEY DO": "power", "INVESTIGATE": "hq", "WHEN THEY HACK YOU": "bureau", "RESEARCH": "lab", "FREIGHT": "freight", "LET THEM WORK": "operator",
	"FOR A LONG WAR": "lab", "FUSION REACTOR": "reactor", "SATELLITE STATION": "satellite", "MISSILE SILO": "silo", "LAUNCH": "silo", "EVERY CLOCK": "rising", "A MISSILE IS COMING": "falling", "INTERCEPTORS": "interceptor", "BASTION PROJECTOR": "bastion",
}
const PICTURE := Vector2(84, 62)
const CHAPTERS := [
	["FIRST STEPS", [
		["WIN AND LOSE", "Destroy their Command Center, the HQ, and keep yours standing. Both sides build in peace until you declare war, so take your time."],
		["PLACE A BUILDING", "Click a card or press its number, then click ground you have scouted. Hold and drag to turn it, or press [ and ]. An arrow shows where its units come out."],
		["MONEY", "A Refinery sends a truck to known ore and pays when the truck is back. Two of them close to ore are a good start."],
		["POWER", "Almost every building draws power. When demand passes supply, something goes dark. Add a Power Plant before the bar under your credits is full."],
		["CREW AND BUILDERS", "Every unit needs crew, and Housing provides it. The HQ has one construction crew. Each Engineering Yard adds another, up to three."],
		["SCOUT", "Press T for Vanguard and right-click where it should go. It collects supplies, the green crosses on the radar, and takes lookouts, the gold flags."],
		["AN ARMY", "Barracks train squads and Vehicle Works build tanks. Click one of them and pick a unit. Drag a box around your units, then right-click to send them."],
		["GUNS", "Put a few where the road reaches your base. The signs on a card show what it can hit. A few of yours need the plane lit, because only those hit aircraft."],
		["WAR", "Press Space when you are ready. Then lead your army to the red diamond on the radar. Standing orders (O) can look after the base meanwhile."],
	]],
	["YOUR BASE", [
		["CARDS", "A dark card says what it still needs. With nothing in hand, [ and ] go through the groups. Hold Shift to place several, or drag with it to lay a line of them. Esc puts the card back. A puzzle piece means it is from a pack."],
		["UPGRADES", "Select a building and press U for the next of its three levels. Green numbers on the panel show what that adds. It keeps working meanwhile."],
		["POWER CUTS", "When power runs short, whole groups go dark, one after the other. Standing orders decide which goes first. You can also switch off what you don’t need."],
		["INCOME", "Short, safe roads to ore earn the most. Housing pays taxes. Trucks bring alloy as well, and the better units cost it. C opens the ledger."],
		["REPAIR AND REBUILD", "Repair a building from its panel, and send damaged vehicles to a Repair Depot. With an Engineering Yard, the alert of a loss can rebuild it on the spot."],
		["WALLS AND GATES", "Drag to build a wall, then place a gate on it. A gate opens for your own units. Hackers can hold one open for everybody."],
		["SHIELDS AND VEILS", "A Shield Array absorbs hits on buildings near it, one for each charge, but no missile from a Silo. A Veil Tower hides what is around it from radar and satellites."],
		["STANDING ORDERS", "O opens them. Say how many of each unit you want, how far to upgrade and what to keep in the bank. The base does the rest, in peace and in war."],
		["MARKED SITES", "Press L and click where you want buildings later, or drag with Shift for a line. Standing orders build them one by one, as soon as there is money and a free crew."],
	]],
	["YOUR ARMY", [
		["SELECT", "Click a unit or drag a box. Shift adds and removes. Double-click for every unit of that kind in view. G selects all of them, Tab steps through them."],
		["GROUPS", "Ctrl and a number keeps the selection as a group. Alt and the number brings it back, and twice takes you there."],
		["MOVE AND ATTACK", "Right-click ground to move, an enemy to attack. Both work on the radar too. V and a click also moves, but fights whatever it meets on the way."],
		["HOLD", "X makes units stay where they are and fire at anything in range. Without it they follow an enemy for a while and then return."],
		["BUNKERS", "Press J and click a Bunker. Squads inside are protected and shoot farther, even without power. LEAVE on its panel sends them out."],
		["ENGINEERS", "K and a click repairs a building or a unit. Y and a click captures an enemy building below a quarter of its health, but never the HQ."],
		["REFIT", "Select one vehicle and press U for its next mark. That costs credits and alloy, and it can’t move or fire until it is done."],
		["RADAR", "A Radar Station shows who is in the fog as yellow rings, and spots targets for Heavy Mortars. Buildings you have found stay on the map as you last saw them."],
		["ALERTS", "Trouble stands at the left edge. Click an alert to go there, or press Backspace for the newest. I shows your selection up close and takes you back."],
	]],
	["AIRCRAFT", [
		["PADS", "An aircraft needs a pad of its own on an Airfield. If the Airfield falls, it has one minute to find a free one."],
		["IN THE AIR", "Right-click to attack. Jets drop their bombs, fly home to arm and go out again. Gunships stay over a fight. The comma key brings them home to stay."],
		["PATROL", "Press Z and click two places. They fly back and forth between them. A Recon Drone has no weapon, but it shows what hides in the fog."],
		["AIRSTRIKE", "During the war press Space and click a place in sight. Two armed jets drop twelve bombs on it and fly home."],
		["TARGETS FOR JETS", "Select jets or an Airfield, press the period key and click buildings you have scouted. With automation on, spare jets bomb them in pairs."],
		["GUNS THAT AIM UP", "They stand under Defense, Air, with the plane lit. Flak works close by, Skyguard far out. A siren warns you and names the building that aircraft are near."],
		["HARBOR", "Build a Shipyard on the shore for ships. It repairs them too. Offshore Rigs earn from deposits in the sea, without a truck.", "sea"],
		["UNDER WATER", "Only sonar finds a submarine that has dived. Patrol Boats have it, so send one along with every fleet.", "sea"],
		["LANDINGS", "Press J and click a Landing Craft to board. Right-click a beach to send it there. Then select the craft and press J to unload.", "sea"],
	]],
	["HACKERS AND TRADE", [
		["HIRE THEM", "A Signals Bureau has seats for hackers. Each costs 300 credits and one crew. Field Operators are squads that hack from nearby, while they stand still."],
		["BREAK IN", "Pick a hacker, an operation and a building you have scouted. Once inside, a trace runs. Leave before it is full, or they find out where your hacker sits."],
		["WHAT THEY DO", "Siphon steals credits. Blackout stops a plant, Lock stops production, Take over turns a gun around and Open holds a gate open."],
		["INVESTIGATE", "From inside a building you read their money, their power and their next attack: where it goes, and when. It also works before the war."],
		["WHEN THEY HACK YOU", "A red alert names the building. Switch it off and they are out at once. A hacker on Defend slows them down and finds them twice as fast."],
		["RESEARCH", "A Research Lab takes one of two projects at each level, and a second Lab can take the other. What is done stays, even if the Lab falls."],
		["FREIGHT", "A Freight Terminal trades alloy and credits by road. AUTO keeps your alloy between two numbers. Whoever destroys a truck destroys its goods."],
		["LET THEM WORK", "The second page of standing orders hires hackers and gives them work, puts projects in order and sets both numbers for freight."],
	]],
	["STRATEGIC WEAPONS", [
		["FOR A LONG WAR", "Five buildings decide a war that lasts. All need a Research Lab, and the Missile Silo a Satellite Station. Each one’s button is on its panel, and Enter presses it."],
		["FUSION REACTOR", "One makes up to {power} power. When it falls it explodes: {burst} damage to all within {blast}, yours too. Keep it away from your HQ and from other Reactors. Selling it is safe."],
		["SATELLITE STATION", "Press Enter and click any place to see everything there for {scan} seconds. At level 3 it shows the whole map for a moment. Veil Towers still hide what they cover."],
		["MISSILE SILO", "It builds a missile in {slow} minutes, or {quick} at level 3, only with power and during the war. The first one is free. After that each costs {price} credits and {alloy} alloy."],
		["LAUNCH", "Press Enter and click to mark a target. Wait 0.6 seconds, then click the mark again or press Enter to launch. Esc keeps the missile."],
		["EVERY CLOCK", "Both sides see the clock of every Silo at the upper right, but not where it stands. If the Silo falls, its missile is lost. A power cut or a hacker’s Lock stops the clock."],
		["A MISSILE IS COMING", "You see where it lands, 12 seconds before. Leave that place, or put a shield over it. A healthy HQ survives one."],
		["INTERCEPTORS", "They shoot down bombs, rockets and shells that would land within {reach}. A missile takes three rounds at once, and SAVE 3 keeps them for it."],
		["BASTION PROJECTOR", "Nothing of yours in its circle takes damage for {short} to {long} seconds. Click a place you can see, or select units and press Enter: then the shield moves with them."],
	]],
	["KEYS", []],
]
## The last chapter: what each key does, by what one wants to do.
const KEYS := [
	["CAMERA", [["W A S D", "Move, like the arrow keys"], ["+ −", "Zoom, like the wheel"], ["Q R", "Turn"], ["Home", "Go to your HQ"], ["Backspace", "Go to the newest alert"], ["I", "Look up close, and back"]]],
	["SELECT", [["T", "Vanguard"], ["G", "Every unit"], ["Tab", "The next unit"], ["B", "The next building that trains units"], ["Ctrl 1–9", "Keep as a group"], ["Alt 1–9", "Bring a group back"], ["Esc", "Clear, or go back"]]],
	["BUILD", [["1–9", "Press a card. Shift 1–7 opens a group"], ["[ ]", "Turn the building in hand, or other cards"], ["Shift", "Place several, or drag to lay a line"], ["Alt Z X", "Wider or closer together in that line"], ["U", "Upgrade, or refit a vehicle"], ["L", "Mark sites for later"]]],
	["ORDERS", [["V", "Fight along the way, then guard"], ["X", "Hold"], ["J", "Go into a Bunker{sea}"], ["K", "Repair"], ["Y", "Capture"], ["Z", "Patrol between two places"], [",", "Fly home and stay"], [".", "Mark for jets"], ["Enter", "Scan, launch or protect"]]],
	["GAME", [["Space", "Declare war, then airstrike"], ["O", "Standing orders"], ["C", "Ledger"], ["F", "Speed"], ["P", "Pause, save, load and settings"], ["N", "New game"], ["E", "Extensions"], ["M", "Sound"], ["H", "This manual"], ["F11", "Full screen"]]],
]


static func title(i: int) -> String:
	return "AIR AND SEA" if CHAPTERS[i][0] == "AIRCRAFT" and Rulebook.coastal() else CHAPTERS[i][0]


static func topics(i: int) -> Array:
	return CHAPTERS[i][1].filter(func(topic): return topic.size() < 3 or Rulebook.coastal())


## What the sentences fill in.
static func facts() -> Dictionary:
	var s := func(kind: String, level: int) -> Dictionary: return Rulebook.structures.stats(kind, level)
	var silo: Dictionary = s.call("silo", 1)
	if silo.is_empty():
		return {}
	return {"power": -s.call("reactor", 3).power, "blast": s.call("reactor", 1).blast_reach, "burst": Sidebar.grouped(s.call("reactor", 1).blast), "scan": s.call("satellite", 1).lasts,
		"slow": roundi(silo.build / 60.0), "quick": roundi(s.call("silo", 3).build / 60.0), "price": Sidebar.grouped(silo.price), "alloy": silo.alloy,
		"reach": s.call("interceptor", 1).reach, "short": s.call("bastion", 1).lasts, "long": s.call("bastion", 3).lasts}


static func draw(c) -> void:
	var h = c.h
	var size := Vector2(1450, minf(h.size.y - 20, 760))
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	h.label("FIELD MANUAL", p.x+32, p.y+35, 30)
	h.label("Destroy the %s HQ" % c.game.rival.name, p.x+32, p.y+35, 18, h.GOLD, size.x - 64, Sidebar.RIGHT)
	var inner := size.x - 64
	var w := (inner + 6) / CHAPTERS.size() - 6
	for i in CHAPTERS.size():
		var tab := Rect2(p.x + 32 + i * (w + 6), p.y + 62, w, 36)
		var here: bool = c.chapter == i
		var hover: bool = tab.has_point(h.pointer)
		h.plate(tab, Color("5c6569") if here else (Color("566064") if hover else h.STEEL), Color("3b4447") if here else (Color("363e41") if hover else h.STEEL_LOW))
		if here:
			h.draw_rect(Rect2(tab.position.x+2, tab.end.y-4, tab.size.x-4, 3), h.GOLD)
		h.label(title(i), tab.position.x, tab.get_center().y - (2.0 if here else 1.0), 16, h.WHITE if here else h.MUTED, tab.size.x, Sidebar.CENTER)
		h.area(tab, "manual/%d" % (i + 1))
	var body := Rect2(p + Vector2(32, 114), Vector2(inner, size.y - 114 - 84))
	if CHAPTERS[c.chapter][1].is_empty():
		_keys(h, body)
	else:
		_chapter(h, body, topics(c.chapter))
	var half := (inner - 12) * 0.5
	var last: bool = c.chapter == CHAPTERS.size() - 1
	h.button("back", Rect2(p + Vector2(32, size.y-68), Vector2(half, 48)), "BACK", last, 22)
	h.button("manual/%d" % (1 if last else c.chapter + 2), Rect2(p + Vector2(44 + half, size.y-68), Vector2(half, 48)), "FROM THE START" if last else "NEXT: " + title(c.chapter + 1), not last, 20)


static func _chapter(h, r: Rect2, list: Array) -> void:
	var wide := (r.size.x - 48) / COLUMNS
	var tall := floorf(r.size.y / COLUMNS)
	var known := facts()
	for i in list.size():
		var at := r.position + Vector2((i % COLUMNS) * (wide + 24), i / COLUMNS * tall)
		h.draw_rect(Rect2(at, Vector2(wide, 1)), h.EDGE)
		h.label(list[i][0], at.x, at.y+20, 20, h.CYAN)
		var left := 0.0
		if ART.has(list[i][0]):
			# It fills its stage, as on a card, and the text begins beside it.
			var stage := Rect2(at + Vector2(0, 38), PICTURE)
			var kind: String = ART[list[i][0]]
			h.well(stage)
			h.gradient(stage.grow(-1), Color("313a3e"), Color("14191b"))
			if kind in ["rising", "falling"]:
				Arsenal.rocket(h, stage.get_center(), h.CYAN if kind == "rising" else h.RED, 2.2, 0.0 if kind == "rising" else PI)
			else:
				(Cards.structure if not Rulebook.spec(kind).is_empty() else Cards.portrait).call(h, stage.grow(-3), kind)
			left = PICTURE.x + 14
		h.paragraph(list[i][1].format(known), at.x + left, at.y+33, wide - left, 5, h.WHITE, 17)


## Three columns. A group is never torn apart, so that one finds it at a glance.
static func _keys(h, r: Rect2) -> void:
	var wide := (r.size.x - 48) / COLUMNS
	var step := floorf(r.size.y / ROWS)
	var column := 0
	var row := 0
	for group in KEYS:
		if row > 0 and row + group[1].size() + 1 > ROWS:
			column += 1
			row = 0
		var at := r.position + Vector2(column * (wide + 24), row * step)
		h.draw_rect(Rect2(at, Vector2(wide, 1)), h.EDGE)
		h.label(group[0], at.x, at.y + step * 0.6, 19, h.CYAN)
		row += 1
		for pair in group[1]:
			var y := r.position.y + (row + 0.5) * step
			var cap := Rect2(at.x, y - 11, maxf(26, Sidebar.span(pair[0], 15) + 14), 22)
			h.box(cap, Color("2f383b"), Color("5b6568"), 4)
			h.label(pair[0], cap.position.x, y - 0.5, 15 if pair[0] not in [",", "."] else 24, h.WHITE, cap.size.x, Sidebar.CENTER)
			h.label(pair[1].format({"sea": " or a Landing Craft, or unload one" if Rulebook.coastal() else ""}), at.x + 112, y, 16, h.WHITE, -1, Sidebar.LEFT, h.BODY)
			row += 1
