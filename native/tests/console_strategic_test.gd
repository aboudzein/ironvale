extends "res://tests/console_test.gd"
## The third tier on the Skirmish console: clocks that nobody overlooks, a missile on
## its way, five panels, aiming, warnings about a blast, standing orders, packs and
## the manual. It reads the screen the same way as console_test.gd.
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Scope = preload("res://client/skirmish/console/scope.gd")
const Doom = preload("res://client/skirmish/console/doom.gd")
const Manual = preload("res://client/skirmish/console/manual.gd")
const Standing = preload("res://client/skirmish/console/standing.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const FIVE := ["reactor", "satellite", "silo", "bastion", "interceptor"]
const FAR := Vector2(9030, 1700)


func _run() -> void:
	var maps := Maps.new()
	maps.discover()
	Terrain.use_map(maps.find("highland-reach"))
	hud = Probe.new()
	hud.sound_available = true
	root.add_child(hud)
	for height in HEIGHTS:
		await _panels(height)
		await _cards(height)
		await _pages(height)
	await _clocks()
	await _secret()
	await _in_the_air()
	await _answers()
	await _from_any_hand()
	await _aiming()
	await _blast()
	await _two_shields()
	await _cover()
	await _stopped()
	await _news()
	await _by_itself()
	await _explained()
	await _packed()
	await _from_creators()
	await _another_shield()
	await _book()
	await _dry_land()
	await _real_rules()
	await _kept_promises()
	await _in_the_app()
	_table(30)
	hud.free()
	Rulebook.structures = Rulebook.Buildings
	Rulebook.units = Rulebook.Soldiers
	_doubles()
	print("Console strategic: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _start(height := 900, scene := "arsenal") -> StandIn:
	var g := StandIn.new(scene)
	_open(g, height).look()
	g.events.clear()
	return g


func _settle() -> void:
	await _frames(8)
	await _drawn()


# --- Panels ------------------------------------------------------------------------

## Every state one of the five can be in, and something its panel has to say then.
func _arsenal_states() -> Dictionary:
	var pick := func(g, kind: String) -> Dictionary:
		hud.view.sites = [g.of(kind).id]
		return g.of(kind)
	return {
		"a Reactor": [func(g): pick.call(g, "reactor"), ["BLAST", "300", "IN REACH", "+550"]],
		"a Reactor beside the HQ": [func(g): pick.call(g, "reactor").pos = g.of("hq").pos + Vector2(260, 0), ["The HQ stands inside its blast"]],
		"a station that can scan": [func(g): pick.call(g, "satellite").ready_in = 0, ["NEXT SCAN", "READY", "SCAN"]],
		"a station that waits": [func(g): pick.call(g, "satellite").ready_in = 75 * 60, ["NEXT SCAN", "1:15"]],
		"a station that looks": [func(g):
			pick.call(g, "satellite").ready_in = 60 * 60
			g.scans.append({"id": g.of("satellite").id, "pos": FAR, "radius": 450.0, "left": 11 * 60}), ["LOOKING", "11 s", "Looking from above"]],
		"a station that shows everything": [func(g):
			pick.call(g, "satellite")
			g.scans.append({"id": g.of("satellite").id, "pos": FAR, "radius": 0.0, "left": 4 * 60}), ["LOOKING", "4 s"]],
		"a Silo at work": [func(g): pick.call(g, "silo"), ["NEXT MISSILE", "1:36", "Building a missile"]],
		"a Silo with a missile": [func(g): pick.call(g, "silo").clock = 0, ["READY", "The missile is ready"]],
		"a Silo in peace": [func(g):
			pick.call(g, "silo").why = "Waiting for the ceasefire to end"
			g.phase = "prep", ["Starts with the war", "1:36"]],
		"a Silo in the dark": [func(g): pick.call(g, "silo").merge({"working": false, "powered": false, "why": "Low power"}, true), ["Low power", "1:36"]],
		"a Silo without money": [func(g):
			pick.call(g, "silo").merge({"paid": false, "clock": 240 * 60, "why": "Needs 1500 credits and 12 alloy"}, true)
			g.player.credits = 900, ["PRICE", "1,500", "12", "Waits for 1,500 credits"]],
		"a Silo without alloy": [func(g):
			pick.call(g, "silo").merge({"paid": false, "clock": 240 * 60, "why": "Needs 1500 credits and 12 alloy"}, true)
			g.player.alloy = 3, ["PRICE", "Waits for 12 alloy"]],
		"a Silo somebody has locked": [func(g): pick.call(g, "silo").merge({"why": "Locked by hackers", "spell": {"lock": 3}}, true), ["Locked by hackers"]],
		"a Projector that recharges": [func(g): pick.call(g, "bastion"), ["NEXT SHIELD", "2:20", "Recharging"]],
		"a Projector that is ready": [func(g): pick.call(g, "bastion").ready_in = 0, ["READY", "Ready to protect"]],
		"a Projector at work": [func(g):
			pick.call(g, "bastion")
			g.domes.append({"id": g.of("bastion").id, "side": "player", "pos": g.of("hq").pos, "radius": 350.0, "left": 9 * 60}), ["HOLDING", "9 s", "Its shield holds"]],
		"a battery that reloads": [func(g): pick.call(g, "interceptor"), ["SAVE 3", "13 s", "A missile takes 3 rounds"]],
		"a battery in the hands of hackers": [func(g): pick.call(g, "interceptor").spell = {"takeover": 3}, ["SAVE 3", "Hackers let everything through"]],
		"a full battery": [func(g): pick.call(g, "interceptor").merge({"rounds": 4, "cooldown": 0.0}, true), ["SAVE 3", "Can stop a missile"]],
		"a battery that saves nothing": [func(g): pick.call(g, "interceptor").merge({"ration": false, "rounds": 0}, true), ["SAVE 3"]],
	}


func _panels(height: int) -> void:
	var scenes := _arsenal_states()
	for state: String in scenes:
		var g := _start(height)
		scenes[state][0].call(g)
		await _settle()
		_clean("%s at %d" % [state, height])
		_whole("%s at %d" % [state, height])
		for text: String in scenes[state][1]:
			_check(_says(text), "%s at %d doesn't say %s" % [state, height, text])
	for level in [1, 2, 3]:
		for kind: String in FIVE:
			var g := _start(height)
			var b := g.of(kind)
			b.merge({"level": level, "stats": g.book.stats(kind, level)}, true)
			if b.has("rounds"):
				b.rounds = b.stats.rounds
			hud.view.sites = [b.id]
			await _drawn()
			_clean("%s of level %d at %d" % [kind, level, height])
			_whole("%s of level %d at %d" % [kind, level, height])


# --- Cards -------------------------------------------------------------------------

## 32 buildings, and every name whole on its card.
func _cards(height: int) -> void:
	var g := StandIn.new("base", true)
	var c := _open(g, height)
	var named := {}
	for group in Rulebook.TABS.reduce(func(list, tab): return list + Rulebook.groups(tab), []):
		for page in c.pages(group):
			c.open(group, page)
			await _drawn()
			_clean("%s, page %d, at %d" % [group, page + 1, height])
			var deck: Rect2 = c.places().deck
			var words: Array = hud.texts.filter(func(item): return deck.encloses(item[1])).map(func(item): return item[0])
			for kind: String in c.cards():
				var spec := Rulebook.spec(kind)
				named[kind] = [str(spec.name).to_upper(), str(spec.get("short", spec.name)).to_upper()].any(func(text): return text in words)
	_check(named.size() == 33 and named.values().all(func(whole): return whole), "Not whole at %d: %s" % [height, named.keys().filter(func(kind): return not named[kind])])


# --- Clocks ------------------------------------------------------------------------

func _clocks() -> void:
	for height in HEIGHTS:
		var g := _start(height)
		var c: Console = hud.console
		await _settle()
		_check(_says("YOUR MISSILE") and _says("1:36") and _says("THEIR MISSILE") and _says("2:41"), "Both clocks stand on the field at %d" % height)
		_clean("Two clocks at %d" % height)
		# Whatever is selected, armed or open on the left, they stay.
		for hand in [{"sites": [g.of("factory").id]}, {"placing": "cannon"}, {"army": g.player_units()}]:
			hud.view.merge(hand, true)
			await _drawn()
			_check(_says("YOUR MISSILE") and _says("THEIR MISSILE"), "A clock went away at %d" % height)
			_clean("Clocks and something in hand at %d" % height)
			hud.view.merge({"sites": [], "placing": "", "army": []}, true)
		# The last half minute is larger, and the number alone is as large as a headline.
		var small := _plate("countdown/%d" % g.of("silo").id)
		g.of("silo").clock = 30 * 60
		await _settle()
		var large := _plate("countdown/%d" % g.of("silo").id)
		_check(large.get_area() > small.get_area() * 2 and _says("is ready in"), "The last 30 seconds need a larger clock at %d" % height)
		var digits: Array = hud.texts.filter(func(item): return item[0] == "30" and large.encloses(item[1]))
		_check(digits.size() == 1 and digits[0][1].size.y > 28, "The last seconds have to be huge at %d" % height)
		_check(_plate("countdown/%d" % g.of("silo").id).position.y < _plate("countdown/%d" % g.of("silo", "rival").id).position.y, "What is due first comes first")
		_clean("The last seconds at %d" % height)
		# The number runs without anybody asking for the whole picture again.
		g.of("silo").clock = 12 * 60
		hud.texts.clear()
		await _frames(12)
		_check(_says("12"), "The clock stands still at %d" % height)
		g.of("silo").clock = 0
		g.of("silo", "rival").clock = 0
		await _settle()
		_check(hud.texts.filter(func(item): return item[0] == "READY").size() >= 2, "Both missiles are ready at %d" % height)
		# One that stands still says so by its color and two bars, and comes last.
		g.of("silo").merge({"clock": 20 * 60, "working": false}, true)
		g.of("silo", "rival").clock = 200 * 60
		await _settle()
		_check(_says("20 s") and not _says("is ready in"), "A clock that stands still isn't urgent")
		_check(_plate("countdown/%d" % g.of("silo").id).position.y > _plate("countdown/%d" % g.of("silo", "rival").id).position.y, "A clock that runs comes before one that doesn't")
		g.missile(g.rival, FAR, 540)
		g.missile(g.player, FAR, 180)
		hud.survey.reset(hud.size)
		for page in ["pause", "directives", "economy", "help", "restart", "exit", "leave", "extensions", "save", "load", "overwrite", "restore", "survey"]:
			hud.menu = page
			await _drawn()
			_check(_says("THEIR MISSILE") and _says("3:20") and _says("20 s") and _says("THEIR MISSILE LANDS IN 9 s") and _says("YOUR MISSILE LANDS IN 3 s"),
					"Both sides' clocks and flights stay visible on %s at %d" % [page, height])
			_check(_keys().all(func(key): return key.get_slice("/", 0) not in ["silo", "missile"]), "No jump through a menu")
			_check(hud.texts.filter(func(item): return "MISSILE" in item[0] and item[1].position.y < 24).all(func(item):
				return hud.texts.all(func(other): return other == item or not other[1].intersects(item[1]))), "The clocks cover text on " + page)
		hud.menu = ""
	# Seven Silos don't fill the field.
	var g := _start(720)
	for i in 6:
		g.build(g.rival, "silo", 1, FAR + Vector2(i * 30, 400)).clock = (10 + i) * 60
	await _settle()
	_clean("Seven Silos")
	_check(g.player.countdowns().all(func(row): return _plate("countdown/%d" % row.id).has_area()),
			"A seventh Silo still has its own clock")
	_check(Doom.place(hud.console).end.y < 420, "Too many clocks for a small window")
	# In peace, without one, nothing of it is there.
	g = _start(900, "base")
	await _settle()
	_check(not _says("MISSILE") or not _says("YOUR MISSILE"), "No Silo, no clock")
	_check(hud.regions.all(func(region): return not region[1].begins_with("silo/")), "No Silo, nothing to click")


func _plate(zone: String) -> Rect2:
	for part in hud.console.stack._parts:
		for hint in part.hints:
			if hint[1] == zone:
				return hint[0]
	return Rect2()


## The clock is for everybody, the place only for whoever found it.
func _secret() -> void:
	var g := _start()
	var c: Console = hud.console
	var foe: Dictionary = g.of("silo", "rival")
	g.events.append({"type": "alert", "side": "player", "kind": "silo", "id": foe.id, "left": 161})
	c.hear(g.events)
	await _settle()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("They build a missile") and _says("Ready in 2:41"), "An alert says that it has started")
	_check(hud.regions.all(func(region): return region[1] != "silo/%d" % foe.id), "A hidden Silo must not have a button")
	_check(c.place_of("silo/%d" % foe.id) == Console.NOWHERE and c.place_of("alert") == Console.NOWHERE, "Nobody may be taken to a hidden Silo")
	_check(c.still("silo/%d" % foe.id) == "block", "Not even by an old picture")
	var clock := _plate("countdown/%d" % foe.id)
	_check(hud.hit(clock.get_center()) == "block", "The plate still covers the field")
	hud.pointer = clock.get_center()
	await _settle()
	_check(_says("Nobody has found this Silo yet"), "The hint says why one can't go there")
	_clean("The hint of a clock")
	hud.pointer = Vector2(-1, -1)
	var all := JSON.stringify(c.alerts.notes)
	_check(not all.contains(str(foe.pos)), "An alert carries the place of a hidden Silo")
	g.scouted[foe.id] = foe.duplicate(true)
	await _settle()
	_check(hud.hit(_plate("countdown/%d" % foe.id).get_center()) == "silo/%d" % foe.id and c.place_of("silo/%d" % foe.id) == foe.pos, "Once it is found, its clock leads there")
	_check(c.place_of("silo/%d" % g.of("silo").id) == g.of("silo").pos, "The own clock leads to the own Silo")


func _in_the_air() -> void:
	for height in [720, 900, 1440]:
		var g := _start(height)
		var c: Console = hud.console
		var near: Dictionary = g.missile(g.rival, g.of("refinery").pos, 500)
		g.missile(g.player, Vector2(6000, 4300), 130)
		c.hear(g.events)
		await _settle()
		c.alerts.advance(1.0)
		await _drawn()
		_check(_says("MISSILE LANDS") and _says("On your Refinery") and _says("9") and _says("YOUR MISSILE LANDS") and _says("3"), "Where and in how many seconds, at %d" % height)
		_check(_says("Missile on its way") and _says("Our missile is in the air"), "The alerts name them at %d" % height)
		_clean("Two missiles at %d" % height)
		_whole("Two missiles at %d" % height)
		_check(_region("missile/%d" % near.id).get_center().x < hud.size.x - Hud.WIDTH and c.place_of("missile/%d" % near.id) == near.to, "A click goes to where it lands")
		_check(c.place_of("alert") == near.to or c.place_of("alert") == Vector2(6000, 4300), "So does Backspace")
		# Five other alerts don't push it out, and it goes when the missile is gone.
		for b in g.structures.filter(func(b): return b.owner == "player").slice(0, 7):
			g.alert("attack", b)
		c.hear(g.events)
		await _settle()
		_check(c.alerts.notes[0].kind == "fired" and c.alerts.notes.filter(func(note): return note.kind == "fired").size() == 2, "Nothing swallows the alert of a missile")
		near.left = 60
		hud.texts.clear()
		await _frames(12)
		_check(_says("1"), "The seconds run at %d" % height)
		g.missiles.clear()
		await _settle()
		_check(not _says("MISSILE LANDS") and not c.alerts.notes.any(func(note): return note.kind == "fired"), "When it has landed nothing of it stays at %d" % height)
		_check(c.still("missile/%d" % near.id) == "block", "An old picture of it can't be clicked")
	# No launch alert is replayed when a match is loaded.
	var salvo := _start(720)
	for i in 3:
		salvo.missile(salvo.player, FAR, 160 + i)
	var incoming := salvo.missile(salvo.rival, salvo.of("hq").pos, 240)
	await _settle()
	_check(_region("missile/%d" % incoming.id).has_area() and _says("THEIR MISSILE LANDS"),
			"Three friendly missiles cannot hide an incoming one after loading")
	# Far from everything the banner says so, and a hidden building isn't given away.
	var g := _start()
	g.missile(g.player, g.of("silo", "rival").pos, 300)
	await _settle()
	_check(_says("Near their Vehicle Works"), "It names the nearest thing the player knows")
	# The alert and the banner never say different things, whatever happens there.
	g = _start()
	var ground := Vector2(5200, 6900)
	g.missile(g.rival, ground, 600)
	hud.console.hear(g.events)
	await _settle()
	_check(hud.texts.filter(func(item): return item[0] == "On open ground").size() == 2, "Both should say that nothing stands there")
	g.build(g.player, "district", 1, ground)
	hud.console.stack.stir()
	await _settle()
	_check(hud.texts.filter(func(item): return item[0] == "On your Housing").size() == 2, "Both should notice what was built there")
	_check(not _says("Missile Silo"), "The banner gives the enemy Silo away")


# --- What can still be done --------------------------------------------------------

## A place with a building, a tank and the larger battery in reach.
func _target(g) -> Vector2:
	var to: Vector2 = g.of("hq").pos + Vector2(-200, 420)
	g.spawn(g.player, "tank", to + Vector2(60, 0))
	return to


## What the strip under an incoming missile says, and whether it offers the shield. The
## list is in the order of importance: what comes first is said even if the rest is true.
func _answers() -> void:
	var dome := func(g, at: Vector2, left: int) -> void:
		g.domes.append({"id": g.of("bastion").id, "side": "player", "pos": at, "radius": 350.0, "left": left})
	var states := {
		"Your shield covers it": [false, func(g, to):
			g.of("interceptor").rounds = 4
			g.of("bastion").ready_in = 0
			dome.call(g, to, 600)],
		"Interceptors will stop it  ·  4 rounds": [false, func(g, _to):
			g.of("interceptor").rounds = 4
			g.of("bastion").ready_in = 0],
		"Your shield covers a part of it": [true, func(g, to):
			g.of("bastion").ready_in = 0
			dome.call(g, to + Vector2(330, 0), 600)],
		"Only 2 of 3 rounds ready": [true, func(g, _to): g.of("bastion").ready_in = 0],
		"Your shield can cover it": [true, func(g, _to):
			g.of("bastion").ready_in = 0
			g.of("interceptor").rounds = 0],
		"Nothing covers it. Move your units away.": [false, func(g, _to): g.of("interceptor").rounds = 0],
	}
	for height in HEIGHTS:
		for text: String in states:
			var g := _start(height)
			var to := _target(g)
			var row := g.missile(g.rival, to, 500)
			states[text][1].call(g, to)
			await _settle()
			_check(hud.texts.any(func(item): return item[0] == text), "At %d it should say: %s. It says: %s" % [height, text, Doom.answer(hud.console, row).text])
			var button := _region("shelter/%d" % row.id)
			_check(button.has_area() == states[text][0], "PROTECT beside “%s” at %d is wrong" % [text, height])
			if button.has_area():
				_check(button.size.x >= 160 and button.size.y >= 36 and hud.hit(button.get_center()) == "shelter/%d" % row.id, "The button is too small at %d" % height)
				_check(hud.console.shelter(row.id) == g.of("bastion").id and hud.console.still("shelter/%d" % row.id) != "block", "It should lead to the ready Projector")
			else:
				_check(hud.console.shelter(row.id) == 0 and hud.console.still("shelter/%d" % row.id) == "block", "Without a use there is no shield to spend")
			_clean("%s at %d" % [text, height])
			_whole("%s at %d" % [text, height])
	# The same with what can go wrong on the way, without drawing each one.
	var g := _start()
	var c: Console = hud.console
	var to := _target(g)
	var row := g.missile(g.rival, to, 500)
	var battery: Dictionary = g.of("interceptor")
	var say := func() -> String: return Doom.answer(c, row).text
	battery.rounds = 4
	_check(say.call().begins_with("Interceptors"), "A full battery will stop it")
	battery.working = false
	_check(say.call().begins_with("Nothing covers it"), "A battery without power stops nothing")
	battery.working = true
	battery.spell = {"takeover": 4}
	_check(say.call().begins_with("Nothing covers it"), "A battery in the hands of hackers stops nothing")
	battery.spell = {}
	battery.pos = to + Vector2(900, 0)
	_check(say.call().begins_with("Nothing covers it"), "A battery out of reach stops nothing")
	battery.pos = to
	battery.rounds = 0
	var array := g.build(g.player, "shield", 3, to + Vector2(-60, 0))
	array.charge = 4
	c.look()
	_check(say.call().begins_with("Nothing covers it"), "A Shield Array can't hold a missile, so it is no cover")
	g.structures.erase(array)
	c.look()
	# Two batteries add up, and what lands first takes its rounds first.
	battery.rounds = 2
	var second := g.build(g.player, "interceptor", 1, to + Vector2(200, 0))
	second.rounds = 1
	c.look()
	_check(say.call() == "Interceptors will stop it  ·  3 rounds", "Batteries that reach the same missile add up")
	var sooner := g.missile(g.rival, to + Vector2(50, 0), 300)
	_check(Doom.answer(c, sooner).text.begins_with("Interceptors") and say.call().begins_with("Nothing covers it"), "Three rounds stop one missile, the one that lands first")
	second.rounds = 3
	_check(say.call() == "Only 2 of 3 rounds ready", "What the first one leaves is counted for the second")
	battery.rounds = 0
	second.rounds = 2
	_check(Doom.answer(c, sooner).text == "Only 2 of 3 rounds ready" and say.call() == "Only 2 of 3 rounds ready", "Two rounds aren't spent on a missile, so they are there for both")
	g.missiles.erase(sooner)
	second.rounds = 0
	# A shield has to stand until the end.
	dome.call(g, to, 499)
	_check(not say.call().begins_with("Your shield covers"), "A shield that ends before the impact covers nothing")
	g.domes[0].left = 500
	_check(say.call() == "Your shield covers it", "One that just lasts does")
	g.domes[0].side = "rival"
	_check(not say.call().begins_with("Your shield"), "An enemy shield is no help")
	g.domes.clear()
	g.of("bastion").ready_in = 0
	g.of("bastion").stats.lasts = 8
	_check(c.shelter(row.id) == 0, "A short shield isn't offered while it would end too early")
	row.left = 480
	_check(c.shelter(row.id) == g.of("bastion").id, "But as soon as it lasts")
	# Only buildings there: nobody to move. Nothing there: nothing to fear.
	g.of("bastion").ready_in = 600
	g.units.clear()
	_check(say.call() == "Nothing covers it.", "Without units there is nobody to move")
	row.to = Vector2(5200, 6900)
	_check(say.call() == "Nothing of yours stands there" and c.shelter(row.id) == 0, "An empty place needs no shield")
	g.trucks[0].pos = row.to
	_check(say.call().begins_with("Nothing covers it"), "A truck is something too")
	# A larger circle, as a pack can have, takes in more.
	g.trucks[0].pos = row.to + Vector2(450, 0)
	_check(say.call() == "Nothing of yours stands there", "Out of a common circle")
	row.reach = 520.0
	_check(say.call().begins_with("Nothing covers it"), "But inside a wider one")
	# A pack's wide missile and small shields: a second one over the same place is no use,
	# and of several the one that saves most is offered.
	g = _start()
	c = hud.console
	to = g.of("hq").pos
	row = g.missile(g.rival, to, 600)
	row.reach = 550.0
	g.of("interceptor").rounds = 0
	for b in g.structures.filter(func(b): return b.owner == "player" and b.jobs.has("intercept")):
		b.rounds = 0
	var small: Dictionary = g.of("bastion")
	small.ready_in = 0
	small.stats = small.stats.merged({"reach": 150}, true)
	dome.call(g, to, 700)
	g.domes[0].radius = 150.0
	# `say` still asks about the match before.
	_check(Doom.answer(c, row).text == "Your shield covers a part of it" and c.shelter(row.id) == 0, "A second small shield would cover nothing new")
	g.domes.clear()
	_check(c.shelter(row.id) == small.id, "Without the first one it is of use")
	var wide := g.build(g.player, "bastion", 1, to + Vector2(-300, -700))
	wide.ready_in = 0
	c.look()
	_check(c.shelter(row.id) == wide.id, "The one that saves most goes first")
	dome.call(g, to, 700)
	g.domes[0].radius = 150.0
	_check(c.shelter(row.id) == wide.id, "And it still helps what the small one leaves open")
	wide.ready_in = 600
	_check(c.shelter(row.id) == 0, "But not while it recharges")
	# The own missile asks for nothing.
	g.missiles.clear()
	var own := g.missile(g.player, FAR, 400)
	await _settle()
	_check(c.shelter(own.id) == 0 and hud.regions.all(func(region): return not region[1].begins_with("shelter/")), "Nobody shields the enemy")
	# Many at once: the soonest keep their strips, and nothing leaves the window.
	for height in [720, 900]:
		g = _start(height)
		to = _target(g)
		for i in 9:
			g.missile(g.rival, to + Vector2(i * 20, 0), 700 - i * 50)
		await _settle()
		_clean("Nine missiles at %d" % height)
		_check(Doom.sky(hud.console).end.y <= height and _says("Only 2 of 3 rounds ready"), "Nine banners have to fit into %d" % height)


## The most important click of a match works whatever is in hand, and leaves it there.
func _from_any_hand() -> void:
	for hand in [{}, {"placing": "cannon", "valid": true}, {"aim": "fire_silo", "zero": FAR, "sites": "silo"}, {"aim": "scan", "sites": "satellite"}, {"aim": "guard", "army": true}, {"army": true},
			{"sites": "factory"}, {"targeting": true}, {"rallying": true, "sites": "factory"}, {"planning": true}, {"sites": "interceptor"}]:
		for height in [720, 900]:
			var g := _start(height)
			var row := g.missile(g.rival, _target(g), 600)
			g.of("bastion").ready_in = 0
			for key in hand:
				hud.view[key] = hand[key]
			if hand.get("sites"):
				hud.view.sites = [g.of(hand.sites).id]
			if hand.get("army"):
				hud.view.army = g.player_units()
			await _settle()
			var before := JSON.stringify(hud.view)
			var key := "shelter/%d" % row.id
			_check(hud.hit(_region(key).get_center()) == key, "No PROTECT with %s in hand at %d" % [hand, height])
			_check(hud.console.still(key) == key and hud.console.shelter(row.id) == g.of("bastion").id and JSON.stringify(hud.view) == before, "The answer should not touch %s" % [hand])
			_clean("An incoming missile with %s in hand at %d" % [hand, height])
			hud.pointer = _region(key).get_center()
			await _settle()
			_check(_hint_texts().any(func(item): return "Put your shield" in item[0]), "The button explains itself")
			hud.pointer = Vector2(-1, -1)


# --- Aiming ------------------------------------------------------------------------

func _aiming() -> void:
	for height in HEIGHTS:
		for row in [["satellite", "scan", "Click any place on the map"], ["silo", "fire_silo", "Click where it should land"], ["bastion", "protect", "Click a place you can see"]]:
			var g := _start(height)
			var b := g.of(row[0])
			b["clock" if row[0] == "silo" else "ready_in"] = 0
			hud.view.sites = [b.id]
			await _drawn()
			_check(hud.hit(_region(row[1]).get_center()) == row[1], "%s has no button at %d" % [row[0], height])
			_check(hud.console.still(row[1]) == row[1], "The button of %s is dead" % row[0])
			hud.view.aim = row[1]
			await _drawn()
			_check(_says(row[2]), "%s at %d doesn't say what to click" % [row[1], height])
			_clean("Aiming %s at %d" % [row[1], height])
			_whole("Aiming %s at %d" % [row[1], height])
		# The first click pins the place. Then the panel says what the second one does.
		var g := _start(height)
		g.of("silo").clock = 0
		hud.view.sites = [g.of("silo").id]
		hud.view.aim = "fire_silo"
		hud.view.zero = FAR
		await _drawn()
		_check(_says("Click it again to launch") and _says("AIMED") and _says("On their Command Center"), "The second step has to be announced at %d" % height)
		_clean("The pinned missile at %d" % height)
		hud.view.zero = g.of("hq").pos + Vector2(100, 0)
		await _drawn()
		_check(_says("It hits your Command Center"), "A missile on the own base needs a warning at %d" % height)
		_clean("The pinned missile over the own base at %d" % height)
		_whole("The pinned missile over the own base at %d" % height)
		hud.view.zero = Vector2(-1, -1)
		await _drawn()
		_check(_says("Click where it should land"), "Without a pin it asks for one at %d" % height)
	var c: Console = hud.console
	_check(["scan", "fire_silo", "protect"].all(func(key): return Keys.LETTERS[key] == "Enter"), "Enter does what the building is there for")
	hud.view.sites = []
	_check(c.still("fire_silo") == "block", "Without its Silo the button is gone")


# --- The Reactor -------------------------------------------------------------------

func _blast() -> void:
	for height in HEIGHTS:
		var g := _start(height)
		hud.view.placing = "reactor"
		hud.view.valid = true
		hud.view.pointer = g.of("hq").pos + Vector2(250, 0)
		await _drawn()
		_check(_says("The HQ stands inside its blast"), "No warning about the HQ at %d" % height)
		_clean("A Reactor beside the HQ at %d" % height)
		_whole("A Reactor beside the HQ at %d" % height)
		hud.view.pointer = g.of("refinery").pos + Vector2(250, 120)
		await _drawn()
		_check(_says("Its blast reaches") and not _says("The HQ stands"), "No count of what it would take along at %d" % height)
		_clean("A Reactor beside a Refinery at %d" % height)
		hud.view.pointer = Vector2(5200, 6900)
		await _drawn()
		_check(not _says("blast reaches") and not _says("inside its blast"), "Out there is nothing to warn about")
		hud.view.placing = "power"
		hud.view.pointer = g.of("hq").pos + Vector2(250, 0)
		await _drawn()
		_check(not _says("blast"), "A Power Plant doesn't explode")
		hud.view.placing = ""
	# The panel counts what is in reach, without itself, by asking the rules.
	var g := _start()
	var b := g.of("reactor")
	hud.view.sites = [b.id]
	b.pos = g.of("refinery").pos + Vector2(180, 60)
	await _drawn()
	var near: Array = g.player.caught(b.pos, 300).filter(func(id): return id != b.id)
	_check(near.size() > 0 and Arsenal.risk(hud.console, b).value == str(near.size()), "The Reactor counts its neighbors")
	hud.pointer = _plate("blast").get_center()
	await _settle()
	_check(_says("In reach now:") and _says("Refinery"), "The hint names them")
	hud.pointer = Vector2(-1, -1)
	# Its card warns before it is built, and no other card does.
	hud.view.sites = []
	for pair in [["reactor", true], ["power", false]]:
		hud.console.open("city")
		await _drawn()
		hud.pointer = _region("build/" + pair[0]).get_center()
		await _settle()
		_check(_says("Whatever stands within 300 is hit, yours too") == pair[1], "The card of %s is wrong about a blast" % pair[0])
		hud.pointer = Vector2(-1, -1)
		await _settle()


## Two things are called a shield, and only one of them holds a missile. The hint of the
## other says so, and so does the manual.
func _two_shields() -> void:
	for height in [720, 1200]:
		for kind in ["shield", "bastion", "cannon"]:
			var g := _start(height)
			hud.console.show_card(kind)
			await _drawn()
			hud.pointer = _region("build/" + kind).get_center()
			await _settle()
			_check(_hint_texts().any(func(item): return "can’t hold a missile" in item[0]) == (kind == "shield"), "The hint of %s is wrong about missiles at %d" % [kind, height])
			_clean_hint(kind, height)
			hud.pointer = Vector2(-1, -1)
		hud.menu = "help"
		hud.console.act("manual/2")
		await _drawn()
		_check(_says("but no missile from a Silo"), "The manual keeps the two shields apart")
		_clean("Shields in the manual at %d" % height)
		hud.menu = ""


func _clean_hint(kind: String, height: int) -> void:
	_check(hud.clipped.is_empty(), "The hint of %s at %d cuts off %s" % [kind, height, hud.clipped])
	_check(_hint_texts().all(func(item): return Rect2(Vector2.ZERO, hud.size).encloses(item[1])), "The hint of %s leaves a %d pixel window" % [kind, height])


# --- Shields over units ------------------------------------------------------------

func _cover() -> void:
	for height in HEIGHTS:
		for group in ["tank", "all"]:
			var g := _start(height)
			hud.view.army = [g.of("tank").id] if group == "tank" else g.player_units()
			await _drawn()
			_check(not _region("protect").has_area(), "A Projector that recharges can't protect anybody at %d" % height)
			g.of("bastion").ready_in = 0
			await _settle()
			_check(hud.hit(_region("protect").get_center()) == "protect" and _says("PROTECT"), "%s at %d needs a button for the shield" % [group, height])
			_clean("PROTECT for %s at %d" % [group, height])
			_whole("PROTECT for %s at %d" % [group, height])
			_check(Arsenal.cover(hud.console, hud.console.squad()) == g.of("bastion").id, "It should name the Projector that is ready")
			g.of("bastion").working = false
			await _settle()
			_check(not _region("protect").has_area(), "Without power there is no shield at %d" % height)


## The switch of a battery says what it is, and the clock of a Silo nobody can read
## as running does not run.
func _stopped() -> void:
	var g := _start()
	var b := g.of("interceptor")
	hud.view.sites = [b.id]
	await _drawn()
	_check(hud.hit(_region("ration").get_center()) == "ration" and hud.console.still("ration") == "ration", "Rationing needs a switch")
	for on in [true, false]:
		b.ration = on
		hud.pointer = _region("ration").get_center()
		await _settle()
		_check(_says("It keeps its last 3 rounds" if on else "It fires at whatever comes first"), "The switch has to say what it does")
	hud.pointer = Vector2(-1, -1)


# --- Alerts and investigators ------------------------------------------------------

func _news() -> void:
	var g := _start()
	var c: Console = hud.console
	var foe: Dictionary = g.of("silo", "rival")
	foe.clock = 0
	g.of("silo").clock = 0
	for event in [
		{"type": "alert", "side": "player", "kind": "silo", "id": foe.id, "left": 0},
		{"type": "silo", "side": "player", "id": g.of("silo").id, "left": 0, "pos": g.of("silo").pos},
		{"type": "intercepted", "side": "player", "what": "missile", "pos": Vector2(5000, 3000), "from": Vector2(5000, 3000), "by": g.of("interceptor").id},
		{"type": "intercepted", "side": "player", "what": "rocket", "pos": Vector2(5000, 3000), "from": Vector2(5000, 3000), "by": g.of("interceptor").id},
		{"type": "silo", "side": "player", "id": foe.id, "left": 30},
	]:
		c.hear([event])
	await _settle()
	c.alerts.advance(1.0)
	await _drawn()
	_check(c.alerts.notes.size() == 3, "A rocket and half a minute are no alerts: %s" % [c.alerts.notes.map(func(note): return note.text)])
	_check(_says("Their missile is ready") and _says("Our missile is ready") and _says("Their missile was shot down"), "What happened to missiles stands on the left")
	_clean("Alerts about missiles")
	_whole("Alerts about missiles")
	var tints: Array = c.alerts.TINTS.values()
	_check(["silo", "fired", "stopped", "armed"].all(func(kind): return tints.count(c.alerts.TINTS[kind]) == 1), "Each alert has a color of its own")
	_check(c.place_of("alert") == Vector2(5000, 3000), "Backspace goes to the newest one that has a place")
	# A launch without money for the next missile has no new start alert.
	foe.clock = 18000
	foe.paid = false
	await _settle()
	_check(not _says("Their missile is ready"), "An unfunded launch must retire the enemy ready alert")
	foe.clock = 0
	c.hear([{"type": "alert", "side": "player", "kind": "silo", "id": foe.id, "left": 0}])
	# The Silo is gone, and with it what was said about it.
	g.structures.erase(foe)
	await _settle()
	_check(not _says("Their missile is ready"), "An alert about a Silo that fell has to go")
	# What investigators read about a launch.
	g = StandIn.new("signals")
	c = _open(g)
	for each in g.player.hackers:
		if each.op == "investigate":
			each.merge({"state": "connected"}, true)
	c.look()
	c.read()
	var reading: Dictionary = c.readings()
	_check(not reading.is_empty(), "Somebody should read the enemy's plans")
	for found in reading.values():
		found.attack = {"by": "missile", "target": g.of("refinery").id, "pos": g.of("refinery").pos, "in": 41.0}
	# The reading is asked for anew now and then. Draw this one before that.
	var sheet = c.stack.get_node("reading")
	sheet.face = func(): return 0
	c.stack.refresh()
	hud.texts.clear()
	hud.queue_redraw()
	await process_frame
	await process_frame
	_check(_says("NEXT MISSILE") and _says("Aimed at Refinery") and _says("41 s"), "A planned launch names its target")


# --- Standing orders ---------------------------------------------------------------

func _by_itself() -> void:
	for height in HEIGHTS:
		for scene in ["arsenal", "sea", "base"]:
			var g := StandIn.new(scene)
			var c := _open(g, height)
			hud.menu = "directives"
			c.act("orders/2")
			for pair in [["hq", "both"], ["attack", "army"], ["off", "hq"], ["hq", "off"]]:
				g.player.orders.state.merge({"scan": pair[0], "dome": pair[1]}, true)
				for notes in [{}, {"scan": "Waiting for the next attack to start", "dome": "Ready again in 120 seconds, for army"}]:
					g.player.orders.state.notes = notes
					await _drawn()
					_clean("Strategic orders %s in %s at %d" % [pair, scene, height])
					_whole("Strategic orders %s in %s at %d" % [pair, scene, height])
			_check(_says("A missile is never fired by an order."), "It has to stand there in words, in %s at %d" % [scene, height])
			for key in ["auto/scan/off", "auto/scan/hq", "auto/scan/attack", "auto/dome/off", "auto/dome/hq", "auto/dome/army", "auto/dome/both"]:
				_check(hud.hit(_region(key).get_center()) == key, "%s is missing in %s at %d" % [key, scene, height])
				_check(g.player.orders.change(key) == "" and g.player.orders.report()[key.get_slice("/", 1)] == key.get_slice("/", 2), "%s does nothing" % key)
			_check(hud.regions.all(func(region): return not region[1].begins_with("auto/") or not ("silo" in region[1] or "ration" in region[1])), "No order may launch a missile")
			hud.menu = ""
	# Without the building the page says what is missing, unless the order is off.
	var g := StandIn.new("base")
	var c := _open(g)
	hud.menu = "directives"
	c.act("orders/2")
	g.player.orders.state.merge({"scan": "hq", "dome": "off"}, true)
	await _drawn()
	_check(_says("Needs a Satellite Station") and not _says("Needs a Bastion Projector"), "An order without its building says so")
	hud.menu = ""


# --- Hints -------------------------------------------------------------------------

func _explained() -> void:
	for height in [720, 900, 1200]:
		for row in [["reactor", "blast"], ["satellite", "deed/scan"], ["silo", "deed/fire_silo"], ["bastion", "deed/protect"], ["interceptor", "intercept"], ["interceptor", "ration"], ["", "countdown/"], ["", "incoming_missile"]]:
			for ready in [false, true]:
				var g := _start(height)
				if row[1] == "incoming_missile":
					g.missile(g.rival, g.of("hq").pos, 600)
				for clock in ["silo", "satellite", "bastion"]:
					g.of(clock)["clock" if clock == "silo" else "ready_in"] = 0 if ready else 99 * 60
				if row[0] != "":
					hud.view.sites = [g.of(row[0]).id]
				await _settle()
				var place := Rect2()
				for part in hud.console.stack._parts:
					for hint in part.hints:
						if hint[1].begins_with(row[1]):
							place = hint[0]
				_check(place.has_area(), "Nothing explains %s at %d" % [row, height])
				hud.pointer = place.get_center()
				await _settle()
				var said := _hint_texts()
				_check(said.size() > 0, "The hint of %s at %d is empty" % [row, height])
				_check(said.all(func(item): return Rect2(Vector2.ZERO, hud.size).encloses(item[1])), "The hint of %s leaves a %d pixel window" % [row, height])
				_check(hud.clipped.is_empty(), "The hint of %s at %d cuts off %s" % [row, height, hud.clipped])
				if row[1] == "countdown/":
					_check(said.all(func(item): return not item[1].intersects(Doom.place(hud.console))), "The hint of a clock covers the clocks at %d" % height)
				hud.pointer = Vector2(-1, -1)


## What the hint alone has written.
func _hint_texts() -> Array:
	return hud.texts.filter(func(item): return item[2] == "hint")


# --- Packs -------------------------------------------------------------------------

## A building from a pack has a mark on its card and on its panel, and both say where
## it comes from. The game's own have none.
func _packed() -> void:
	for height in [720, 900, 1200]:
		var g := StandIn.new("base", true)
		for kind in ["depot", "cannon", "bastion", "airfield"]:
			g.book.specs[kind].pack = "Northern Works"
		var c := _open(g, height)
		for row in [["depot", "city", true], ["cannon", "defense", true], ["yard", "city", false]]:
			c.show_card(row[0])
			hud.view.sites = []
			await _drawn()
			_clean("Cards from a pack at %d" % height)
			hud.pointer = _region("build/" + row[0]).get_center()
			await _settle()
			_check(_hint_texts().any(func(item): return item[0] == "Northern Works") == row[2], "The card of %s is wrong about its origin at %d" % [row[0], height])
			hud.pointer = Vector2(-1, -1)
			hud.view.sites = [g.of(row[0]).id]
			await _settle()
			_clean("%s from a pack at %d" % [row[0], height])
			_check(_plate("pack/" + row[0]).has_area() == row[2], "The panel of %s is wrong about its origin at %d" % [row[0], height])
			if row[2]:
				hud.pointer = _plate("pack/" + row[0]).get_center()
				await _settle()
				_check(_says("Comes with the pack “Northern Works”"), "The mark has to say what it means at %d" % height)
				hud.pointer = Vector2(-1, -1)


class RadarInk extends "res://tests/support/ledger.gd":
	const RED := Color.RED
	const GOLD := Color.GOLD

	func line(a: Vector2, b: Vector2, tint: Color, thick: float) -> void:
		draw_line(a, b, tint, thick)


## What a building can do goes by its job, never by its name: an airfield and a Silo
## that somebody else has made work like the game's own.
func _from_creators() -> void:
	var g := StandIn.new("arsenal")
	for row in [["airfield", "skyport", "Sky Port"], ["silo", "pit", "Rocket Pit"], ["satellite", "dish", "Listening Dish"], ["bastion", "umbrella", "Umbrella"], ["interceptor", "net", "Safety Net"], ["reactor", "sun", "Small Sun"]]:
		var spec: Dictionary = g.book.specs[row[0]].duplicate(true)
		spec.merge({"name": row[2], "short": row[2], "pack": "Northern Works", "order": spec.order + 1}, true)
		g.book.specs[row[1]] = spec
	g.book.specs.umbrella.jobs.bastion.away = 1750
	var c := _open(g)
	var built := {}
	for kind in ["skyport", "pit", "dish", "umbrella", "net", "sun"]:
		built[kind] = g.build(g.player, kind, 1, g.of("hq").pos + Vector2(built.size() * 90 - 200, 330))
	built.pit.clock = 0
	built.umbrella.ready_in = 0
	c.look()
	for row in [["skyport", "mark"], ["pit", "fire_silo"], ["dish", "scan"], ["umbrella", "protect"], ["net", "ration"]]:
		hud.view.sites = [built[row[0]].id]
		await _settle()
		_check(_region(row[1]).has_area() and hud.hit(_region(row[1]).get_center()) == row[1] and c.still(row[1]) == row[1], "%s lacks its button %s" % [row[0], row[1]])
		_clean("%s from a pack" % row[0])
		if row[0] in ["dish", "umbrella"]:
			hud.pointer = _plate("deed/" + row[1]).get_center()
			await _settle()
			if row[0] == "dish":
				_check(_says("SCAN AGAIN IN") and _says(Rulebook.seconds(built.dish.stats.wait)), "A scan recharges from the moment it starts")
			else:
				_check(_says("1,750"), "A Projector should explain the reach of its own pack")
			hud.pointer = Vector2(-1, -1)
	_check(c.desk() == "" and Rulebook.desk("skyport") == "pads", "Its deck has pads")
	hud.view.sites = [built.sun.id]
	await _settle()
	_check(_says("IN REACH"), "Its blast counts what is near")
	g.missile(g.player, FAR, 220).reach = 520
	g.missile(g.rival, FAR, 320).reach = 350
	var ink := RadarInk.new()
	Scope._heavens({"h": ink, "side": g.player}, Rect2(Vector2.ZERO, Terrain.WORLD * 0.03), Vector2.ONE * 0.03)
	var rings := ink.rows.filter(func(item): return item.what == "arc")
	_check(rings.size() == 2 and is_equal_approx(rings[0].box.size.x, 31.2) and is_equal_approx(rings[1].box.size.x, 21.0),
			"Each missile on the radar has its own blast radius")
	g.missiles.clear()
	hud.view.sites = []
	for kind in ["skyport", "pit", "dish", "umbrella", "sun"]:
		c.show_card(kind)
		await _drawn()
		_check(_region("build/" + kind).has_area(), "No card for " + kind)
		_clean("The card of %s" % kind)


## A pack can make a shield smaller than a missile's blast. After the first
## click another shield of the same size at the same place would save nobody.
func _another_shield() -> void:
	var g := _start()
	var c: Console = hud.console
	var hq: Vector2 = g.of("hq").pos
	var spare := g.of("bastion")
	spare.ready_in = 0
	spare.stats.reach = 150
	g.of("interceptor").rounds = 0
	g.build(g.player, "power", 1, hq + Vector2(330, 0))
	var missile := g.missile(g.rival, hq, 500)
	missile.reach = 550
	await _settle()
	_check(c.shelter(missile.id) == spare.id, "Even a small shield can save the HQ")
	g.domes.append({"id": 20003, "side": g.player.id, "pos": hq, "radius": 150.0, "left": 700})
	_check(c.shelter(missile.id) == 0, "An identical second shield cannot protect anything new")
	spare.stats.reach = 550
	_check(c.shelter(missile.id) == spare.id, "A wider shield can still save the Power Plant")


# --- The manual --------------------------------------------------------------------

func _pages(height: int) -> void:
	for scene in ["arsenal", "sea"]:
		var g := StandIn.new(scene)
		var c := _open(g, height)
		hud.menu = "help"
		for i in Manual.CHAPTERS.size():
			_check(c.act("manual/%d" % (i + 1)), "Chapter %d doesn't open" % (i + 1))
			await _drawn()
			_clean("Chapter %d in %s at %d" % [i + 1, scene, height])
			_whole("Chapter %d in %s at %d" % [i + 1, scene, height])
			_check(_says(Manual.title(i)) and "back" in _keys() and hud.texts.size() > 20, "Chapter %d is empty at %d" % [i + 1, height])
			_check(hud.texts.all(func(item): return not "{" in item[0]), "A number is missing in chapter %d" % (i + 1))
			var panel := Rect2((hud.size.x - 1450) / 2, (hud.size.y - minf(hud.size.y - 20, 760)) / 2, 1450, minf(hud.size.y - 20, 760))
			_check(hud.texts.all(func(item): return panel.grow(-8).encloses(item[1]) or ("MISSILE" in item[0] and item[1].end.y <= 22)), "Chapter %d in %s at %d leaves its page: %s" % [i + 1, scene, height, hud.texts.filter(func(item): return not panel.grow(-8).encloses(item[1])).map(func(item): return item[0])])
			# Topics must not run into the one below or into the buttons.
			for button in hud.regions.filter(func(region): return region[1] == "back"):
				_check(hud.texts.all(func(item): return item[0] == "BACK" or not button[0].grow(4).intersects(item[1])), "Text runs into the buttons")
		hud.menu = ""


## Every letter that the console prints is explained, and the numbers are those of
## the rules, whatever they are changed to.
func _book() -> void:
	var g := _start()
	var c: Console = hud.console
	var explained := {}
	for group in Manual.KEYS:
		for pair in group[1]:
			_check(not explained.has(pair[0]), "The manual lists %s twice" % pair[0])
			explained[pair[0]] = true
	for order in Keys.LETTERS:
		_check(explained.has(Keys.LETTERS[order]), "The manual leaves out %s for %s" % [Keys.LETTERS[order], order])
	g.book.specs.silo.jobs.silo.merge({"price": 1750, "alloy": 15, "build": [360, 240, 120]}, true)
	hud.menu = "help"
	c.act("manual/6")
	await _drawn()
	_check(_says("1,750 credits and 15 alloy") and _says("6 minutes, or 2 at level 3"), "The manual takes its numbers from the rules")
	_check(_says("0.6 seconds"), "Explain the deliberate pause before confirming a launch")
	_check(Manual.CHAPTERS.size() == 7, "The next button leads through all of them")
	c.act("manual/1")
	for i in Manual.CHAPTERS.size():
		await _drawn()
		var next := hud.regions.filter(func(region): return region[1].begins_with("manual/")).back()[1] as String
		_check(next == "manual/%d" % ((i + 1) % 7 + 1), "Chapter %d leads to %s" % [i + 1, next])
		c.act(next)
	_check(c.chapter == 0, "After the last one it starts again")
	for topic in Manual.ART:
		_check(Manual.CHAPTERS.any(func(chapter): return chapter[1].any(func(each): return each[0] == topic)), "A picture without a topic: " + topic)
		_check(not Rulebook.Buildings.spec(Manual.ART[topic]).is_empty() or not Rulebook.Soldiers.spec(Manual.ART[topic]).is_empty() or Manual.ART[topic] in FIVE + ["rising", "falling"], "Nothing looks like " + Manual.ART[topic])
	hud.menu = ""


# --- A map without a sea -----------------------------------------------------------

func _dry_land() -> void:
	for height in [720, 900]:
		var g := StandIn.new("arsenal")
		var c := _open(g, height)
		c.look()
		g.missile(g.rival, g.of("hq").pos, 400)
		c.hear(g.events)
		for kind in FIVE:
			hud.view.sites = [g.of(kind).id]
			await _settle()
			_dry("%s at %d" % [kind, height])
			for part in c.stack._parts:
				for hint in part.hints.duplicate():
					hud.pointer = hint[0].get_center()
					await _settle()
					_dry("The hint of %s at %d" % [hint[1], height])
			hud.pointer = Vector2(-1, -1)
		hud.view.sites = []
		hud.menu = "help"
		for i in Manual.CHAPTERS.size():
			c.act("manual/%d" % (i + 1))
			await _drawn()
			_dry("Chapter %d at %d" % [i + 1, height])
		hud.menu = ""


# --- The real rules ----------------------------------------------------------------

func _tick(g, c: Console, seconds: float) -> void:
	for i in ceili(seconds * 60):
		g.update(1.0 / 60.0)
	c.hear(g.events)
	g.events.clear()


## The same with the game's own rules: an enemy Silo that nobody has found, its
## missile, and the four commands from the buttons of the panels.
func _real_rules() -> void:
	var land: Dictionary = Terrain.current
	Terrain.use_map(Terrain.decode(load("res://tests/fixtures/bay.json").data))
	var g := _arena()
	var side = g.player
	var foe: Dictionary = g.structure(g.rival, "silo", g.find(g.rival.hq).pos + Vector2(200, 420))
	for i in 3:
		g.structure(g.rival, "power", g.find(g.rival.hq).pos + Vector2(-600, -200 + i * 170))
	var mine := {}
	for row in [["silo", -900, 900], ["satellite", -500, 1000], ["bastion", -620, 760], ["interceptor", -300, 760], ["reactor", -1500, 500]]:
		mine[row[0]] = g.structure(side, row[0], WEST + Vector2(row[1], row[2]))
	for i in 3:
		g.structure(side, "power", WEST + Vector2(-1250, -950 + i * 160))
	g.refresh(side, true)
	g.refresh(g.rival, true)
	var c := _open(g)
	c.look()
	_tick(g, c, 1.0)
	_check(not side.sees(foe.pos) and not side.scouted.has(foe.id), "This Silo should be hidden, or it proves nothing")
	await _frames(20)
	_tick(g, c, 0.5)
	await _settle()
	c.alerts.advance(1.0)
	await _drawn()
	var notes: Array = c.alerts.notes.filter(func(note): return note.kind == "silo")
	_check(notes.size() == 1 and _says("They build a missile") and _says("THEIR MISSILE"), "The alert about a hidden Silo has to stay")
	_check(notes.size() == 1 and notes[0].pos == Console.NOWHERE and c.place_of("silo/%d" % foe.id) == Console.NOWHERE, "And nobody learns where it stands")
	_clean("A real Silo that nobody has found")
	# Its missile flies, and the alert stays until it lands.
	foe.clock = 1
	_tick(g, c, 0.1)
	await _settle()
	_check(_says("Their missile is ready"), "The alert says when it is ready")
	side.buildings.filter(func(b): return b.kind == "interceptor")[0].rounds = 0
	var goal: Vector2 = WEST + Vector2(-1500, 300)
	_check(g.rival.fire_silo(foe.id, goal) == "", "The rival can't launch: " + g.rival.fireable(foe.id, goal))
	_tick(g, c, 0.1)
	await _frames(20)
	_tick(g, c, 2.0)
	await _settle()
	_check(c.alerts.notes.any(func(note): return note.kind == "fired" and note.pos == goal) and _says("Missile on its way") and _says("MISSILE LANDS"), "The alert about a missile has to stay while it flies")
	_check(c.place_of("alert") == goal, "And it leads to where it will land")
	_clean("A real missile on its way")
	# Every second on the screen is one of the rules.
	var left: int = side.missiles()[0].left
	hud.texts.clear()
	await _frames(6)
	_check(hud.texts.any(func(item): return item[2] == "above" and item[0] == str(ceili(left / 60.0))), "The seconds are not those of the rules")
	_tick(g, c, 11.0)
	await _settle()
	_check(side.missiles().is_empty() and not c.alerts.notes.any(func(note): return note.kind == "fired") and not _says("MISSILE LANDS"), "After the impact it is gone")
	g.refresh(side, true)
	# The own buildings, from their buttons through the real commands.
	var orders: Commands = hud.orders
	for row in [["satellite", "scan", "scans"], ["bastion", "protect", "domes"]]:
		var b: Dictionary = mine[row[0]]
		orders.cancel()
		hud.view.army = []
		hud.view.sites = [b.id]
		await _settle()
		_check(hud.hit(_region(row[1]).get_center()) == row[1] and _says("READY"), "%s should be ready: %s" % [row[0], b.why])
		orders.action(row[1], c)
		_check(hud.view.aim == row[1], "The button should ask for a place for " + row[1])
		await _settle()
		_clean("Aiming a real " + row[1])
		orders.click(b.pos, false)
		_check(side.call(row[2]).size() == 1, "The click should start a " + row[1])
		_tick(g, c, 1.0)
		await _settle()
		_check(not Arsenal.running(c, b).is_empty() and (_says("LOOKING") or _says("HOLDING")), "%s should say that it is at work" % row[0])
		_clean("A real %s at work" % row[1])
	var battery: Dictionary = mine.interceptor
	hud.view.sites = [battery.id]
	await _settle()
	var before: bool = battery.ration
	orders.action("ration", c)
	_check(battery.ration != before, "The switch should turn rationing over")
	var silo: Dictionary = mine.silo
	hud.view.sites = [silo.id]
	silo.clock = 30
	_tick(g, c, 1.0)
	await _settle()
	_check(silo.clock == 0 and _says("The missile is ready") and c.alerts.notes.any(func(note): return note.kind == "armed"), "The own missile is ready and says so")
	orders.action("fire_silo", c)
	orders.click(goal, false)
	await _settle()
	_check(hud.view.zero == goal and _says("Click it again to launch") and side.missiles().is_empty(), "The first click only aims")
	_clean("A real pinned missile")
	orders._confirm_after = 0
	orders.click(goal, false)
	_tick(g, c, 0.1)
	await _settle()
	_check(side.missiles().size() == 1 and _says("YOUR MISSILE LANDS"), "The second one launches")
	_check(not _says("Our missile is ready"), "Launching clears the ready alert before its normal expiry")
	_check(_says("NEXT MISSILE") and silo.paid, "And the next one is paid for and begins")
	# Without the money it says what is missing, in a line that fits.
	side.credits = 200
	side.missiles()
	silo.merge({"paid": false, "started": false}, true)
	_tick(g, c, 0.1)
	hud.view.sites = [silo.id]
	await _settle()
	_check(_says("Waits for 1,500 credits") and _says("PRICE"), "A Silo without money names the price: " + silo.why)
	_clean("A real Silo without money")
	_whole("A real Silo without money")
	Terrain.use_map(land)


## Everything the strip promises, compared with what the rules then do. The last word
## before the impact counts, and the first one where nothing changes on the way.
func _kept_promises() -> void:
	var land: Dictionary = Terrain.current
	Terrain.use_map(Terrain.decode(load("res://tests/fixtures/bay.json").data))
	var spot := WEST + Vector2(-620, -480)
	var cases := {
		"three rounds": ["Interceptors will stop it", func(_g, _c, put): put.call("interceptor", 300, 0)],
		"two and one": ["Interceptors will stop it", func(_g, _c, put):
			put.call("interceptor", 300, 0).merge({"rounds": 2, "cooldown": 20.0}, true)
			put.call("interceptor", 60, 250).merge({"rounds": 1, "cooldown": 20.0}, true)],
		"two rounds": ["Only 2 of 3 rounds ready", func(_g, _c, put): put.call("interceptor", 300, 0).merge({"rounds": 2, "cooldown": 20.0}, true)],
		"a third round in time": ["Interceptors will stop it", func(_g, _c, put): put.call("interceptor", 300, 0).merge({"rounds": 2, "cooldown": 6.0}, true)],
		"a third round too late": ["Only 2 of 3 rounds ready", func(_g, _c, put): put.call("interceptor", 300, 0).merge({"rounds": 2, "cooldown": 12.2}, true)],
		"a battery that was switched off": ["Nothing covers it", func(g, _c, put): g.player.switch(put.call("interceptor", 300, 0).id)],
		"a battery too far away": ["Nothing covers it", func(_g, _c, put): put.call("interceptor", 560, 0)],
		"nothing": ["Nothing covers it", func(_g, _c, _put): pass],
		"only a Shield Array": ["Nothing covers it", func(_g, _c, put): put.call("shield", 200, 100).charge = 2],
		"a click on PROTECT": ["Your shield covers it", func(g, c, put):
			put.call("bastion", -900, 300)
			g.refresh(g.player, true)
			c.look()
			var id: int = g.player.missiles()[0].id
			_check(Doom.answer(c, g.player.missiles()[0]).text == "Your shield can cover it", "A ready Projector is an answer")
			_check(g.player.protect(c.shelter(id), c.place_of("missile/%d" % id)) == "", "The rules should take what the button offers")
			_check(c.shelter(id) == 0, "A second click must not spend a second shield")],
		"a click beside two rounds": ["Your shield covers it", func(g, c, put):
			put.call("interceptor", 300, 0).merge({"rounds": 2, "cooldown": 20.0}, true)
			put.call("bastion", -900, 300)
			put.call("bastion", -900, 500)
			g.refresh(g.player, true)
			c.look()
			var id: int = g.player.missiles()[0].id
			g.player.protect(c.shelter(id), c.place_of("missile/%d" % id))
			_check(c.shelter(id) == 0 and g.player.domes().size() == 1, "The second Projector stays in reserve")],
		"a shield over one side": ["Your shield covers a part of it", func(g, _c, put):
			var b: Dictionary = put.call("bastion", -900, 300)
			g.refresh(g.player, true)
			_check(g.player.protect(b.id, spot + Vector2(340, 0)) == "", "No shield beside the place")],
	}
	for name: String in cases:
		var g := _besieged()
		var c := _open(g)
		var put := func(kind: String, x: float, y: float) -> Dictionary: return g.structure(g.player, kind, spot + Vector2(x, y))
		var silo: Dictionary = g.rival.buildings.filter(func(b): return b.kind == "silo")[0]
		_check(g.rival.fire_silo(silo.id, spot) == "", "No missile for %s: %s" % [name, g.rival.fireable(silo.id, spot)])
		cases[name][1].call(g, c, put)
		g.refresh(g.player, true)
		await _outcome(g, c, name, [cases[name][0]])
	# Two at once and rounds for one of them.
	var g := _besieged()
	var c := _open(g)
	var silos: Array = g.rival.buildings.filter(func(b): return b.kind == "silo")
	g.structure(g.player, "interceptor", spot + Vector2(300, 0)).rounds = 3
	g.refresh(g.player, true)
	g.rival.fire_silo(silos[0].id, spot)
	_tick(g, c, 0.5)
	g.rival.fire_silo(silos[1].id, spot + Vector2(40, 0))
	await _outcome(g, c, "two missiles", ["Interceptors will stop it", "Nothing covers it"])
	# A shield from before the launch ends before the impact.
	g = _besieged()
	c = _open(g)
	var early: Dictionary = g.structure(g.player, "bastion", spot + Vector2(-900, 300))
	g.refresh(g.player, true)
	_check(g.player.protect(early.id, spot) == "", "No early shield")
	_tick(g, c, 2.0)
	g.rival.fire_silo(g.rival.buildings.filter(func(b): return b.kind == "silo")[0].id, spot)
	await _outcome(g, c, "a shield that came too early", ["Nothing covers it"])
	Terrain.use_map(land)


## The player's base on the small map, and two enemy Silos with a missile each.
func _besieged() -> Skirmish:
	var g := _arena()
	var home: Vector2 = g.find(g.rival.hq).pos
	for i in 4:
		g.structure(g.rival, "power", home + Vector2(-600, -360 + i * 170))
	for i in 2:
		g.structure(g.rival, "silo", home + Vector2(200 + i * 300, 420)).clock = 0
	for i in 3:
		g.structure(g.player, "power", WEST + Vector2(-1250, -950 + i * 160))
	g.refresh(g.rival, true)
	g.refresh(g.player, true)
	return g


## Let every missile come down. Just before its last second, the strip has to say what
## happens then: it is stopped, nothing is hurt, a part is, or all of it.
func _outcome(g, c: Console, what: String, expected: Array) -> void:
	c.look()
	for text: String in expected:
		var flying: Array = g.player.missiles()
		if flying.is_empty():
			_check(false, "%s: nothing left to answer" % what)
			return
		var row: Dictionary = flying[0]
		while row.left > 63:
			_tick(g, c, 1.0 / 60.0)
			row = g.player.missiles().filter(func(each): return each.id == row.id)[0]
		c.look()
		var said: String = Doom.answer(c, row).text
		_check(said.begins_with(text), "%s: it says “%s”, expected “%s”" % [what, said, text])
		var struck: Array = g.player.caught(row.to, row.reach).map(func(id): return g.find(id))
		_check(struck.size() >= 2, "%s: too little stands there to prove anything" % what)
		var before := struck.map(func(b): return b.hp)
		var landed := false
		var stopped := false
		while g.player.missiles().any(func(each): return each.id == row.id):
			g.update(1.0 / 60.0)
			landed = landed or g.events.any(func(event): return event.type == "impact" and event.pos == row.to)
			stopped = stopped or g.events.any(func(event): return event.type == "intercepted" and event.what == "missile")
			g.events.clear()
		var hurt := 0
		for i in struck.size():
			hurt += int(struck[i].hp < before[i])
		_check(stopped == text.begins_with("Interceptors") and landed != stopped, "%s: promised “%s”, and it was %s" % [what, said, "stopped" if stopped else "not stopped"])
		if landed:
			var whole := text.begins_with("Your shield covers it")
			var part := text.begins_with("Your shield covers a part")
			_check(hurt == 0 if whole else (hurt > 0 and hurt < struck.size() if part else hurt == struck.size()), "%s: promised “%s”, and %d of %d were hurt" % [what, said, hurt, struck.size()])


# --- The app itself ----------------------------------------------------------------

## The same banner on the real sidebar in the real app. Its parts can't be read there,
## so this asks for the buttons, and the ears hear whether anything broke on the way.
func _in_the_app() -> void:
	var scratch := DirAccess.create_temp("ironvale_console_strategic")
	var path := scratch.get_current_dir()
	var app = load("res://app/main.tscn").instantiate()
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = load("res://app/city_store.gd").new(path.path_join("slots.iv"))
	app.extensions = load("res://kernel/extensions.gd").new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	app.set_process(false)
	app.hud.survey.change_mode("skirmish")
	app._start(Mission.IDLE, true, true)
	app.hud.menu = ""
	var drawn := func() -> void:
		for i in 14:
			app._process(0.0)
			await process_frame
	await drawn.call()
	var g = app.game
	var side = g.player
	_check(g is Skirmish and app.hud.canvas == load("res://client/skirmish/console/sheet.gd"), "This has to be the real match on the real canvas")
	var home: Vector2 = g.find(side.hq).pos
	var put := func(owner, kind: String, at: Vector2) -> Dictionary:
		for i in 300:
			var spot: Vector2 = at + Vector2.from_angle(i * 2.4) * (i * 9)
			if Terrain.inside(spot) and not Terrain.blocked(spot, 100) and g.structures.all(func(b): return Terrain.distance(b.pos, spot) > b.radius + 130):
				return g.structure(owner, kind, spot)
		return {}
	for i in 6:
		put.call(side, "power", home)
	var projector: Dictionary = put.call(side, "bastion", home)
	var battery: Dictionary = put.call(side, "interceptor", home)
	battery.merge({"rounds": 2, "cooldown": 20.0}, true)
	for i in 4:
		put.call(g.rival, "power", g.find(g.rival.hq).pos)
	var silo: Dictionary = put.call(g.rival, "silo", g.find(g.rival.hq).pos)
	g.refresh(side, true)
	g.refresh(g.rival, true)
	_check(side.declare_war() == "", "No war in the app")
	silo.clock = 0
	_check(g.rival.fire_silo(silo.id, home) == "", "No missile in the app: " + g.rival.fireable(silo.id, home))
	await drawn.call()
	var row: Dictionary = side.missiles()[0]
	var find := func(key: String) -> Rect2:
		for region in app.hud.regions:
			if region[1] == key:
				return region[0]
		return Rect2()
	_check(find.call("missile/%d" % row.id).has_area(), "The banner is missing in the app")
	var key := "shelter/%d" % row.id
	app.orders.choose("power")
	await drawn.call()
	_check(app.orders.view.placing == "power" and app.hud.hit(find.call(key).get_center()) == key, "PROTECT is missing in the app, or lies under something")
	_check(app.hud.console.shelter(row.id) == projector.id, "And it should lead to the Projector")
	# The click itself, twice, as in a hurry, and with a card in hand.
	var at: Vector2 = find.call(key).get_center()
	var before: int = g.structures.size()
	for press in [true, false, true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = press
		app._input(event)
	_check(side.domes().size() == 1 and side.domes()[0].pos == home and side.domes()[0].id == projector.id, "One click should put up one shield where the missile lands")
	_check(g.structures.size() == before, "The card in hand must not be placed under the button")
	await drawn.call()
	_check(not find.call(key).has_area() and app.hud.console.shelter(row.id) == 0 and app.orders.view.placing == "power", "Once covered there is nothing left to press, and the card stays in hand")
	app.free()
	await process_frame
