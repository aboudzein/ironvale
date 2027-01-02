extends RefCounted
## Everything the console knows about a building or unit comes through here.
## Cards, tooltips, panels and pages never name a kind, so a new rules file is
## enough to appear on all of them. Tests hand in books of their own.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Soldiers = preload("res://game/catalogs/units.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Research = preload("res://game/skirmish/jobs/research.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const TABS := ["city", "military", "defense"]
## What the cards of each tab are dealt into, in the order of the buttons. A tab with
## one group needs no button for it. `belongs()` says who goes where.
const GROUPS := {"city": ["city"], "military": ["train", "support"], "defense": ["ground", "air", "sea", "protect"]}
## Jobs that keep harm away from something else.
const GUARDS := ["shield", "bastion", "intercept", "veil", "garrison", "wall", "gate"]
## Armor as a player would call it.
const ARMORS := {"soldier": "soldiers", "light": "light vehicles", "heavy": "heavy vehicles", "building": "buildings", "air": "aircraft", "ship": "ships"}
## The armor that stands on each layer, and the layer that a group of guns is for.
const LAYERS := {"ground": ["soldier", "light", "heavy", "building", "ship"], "air": ["air"], "hull": ["ship"]}
const FIRST := {"ground": "ground", "air": "air", "sea": "hull"}
const LEVELS := 3
const VOWELS := "AEIOU"
const ALIKE := {"weapon": "powered gun", "produce": "building that trains units", "power": "plant"}
static var structures = Buildings:
	set(book):
		structures = book
		_kept.clear()
static var units = Soldiers:
	set(book):
		units = book
		_kept.clear()
## Lists that stay the same for as long as the books do. They are read many times
## a frame, and the registries sort on every call.
static var _kept := {}


static func reset() -> void:
	_kept.clear()


static func spec(kind: String) -> Dictionary:
	return structures.spec(kind)


static func name(kind: String) -> String:
	var found := spec(kind)
	if found.is_empty():
		found = units.spec(kind)
	return found.get("name", kind.capitalize())


## The pack a building came with, or "" for one of the game's own.
static func pack(kind: String) -> String:
	return str(spec(kind).get("pack", ""))


## Whether the map has a sea. Without one nothing of it is on the screen.
static func coastal() -> bool:
	return Terrain.coastal


## A building that stands at the water or in it, or a unit that sails.
static func marine(kind: String) -> bool:
	var rules := spec(kind)
	return rules.has("site") if not rules.is_empty() else units.spec(kind).get("layer") == "sea"


## The kinds of this map, in the order of the books. Every list on the screen starts
## here, so that a map without a sea never mentions a ship.
static func kinds(tab := "") -> Array:
	return structures.ids(tab).filter(func(kind): return coastal() or not marine(kind))


## The groups of a tab on this map. Without a sea there is no group for it.
static func groups(tab: String) -> Array:
	return GROUPS[tab].filter(func(group): return group != "sea" or coastal())


## The tab that has a group, or "" for a word that is none.
static func home(group: String) -> String:
	for tab in TABS:
		if group in GROUPS[tab]:
			return tab
	return ""


## The tab that has the card of a building. Whatever shoots or protects is looked for
## among the defenses, even if its rules file counts it to the military.
static func tab_of(kind: String) -> String:
	var rules := spec(kind)
	if rules.get("tab", "") == "military" and not rules.jobs.has("produce") and (rules.jobs.has("weapon") or protects(kind)):
		return "defense"
	return rules.get("tab", "")


static func protects(kind: String) -> bool:
	return GUARDS.any(func(job): return spec(kind).jobs.has(job))


## Whether a building of its tab goes into a group. The rules decide, never a name, so
## that one from a pack sorts itself, and a gun with two kinds of target is in both.
static func belongs(kind: String, group: String) -> bool:
	var at := hits(kind)
	match group:
		"train": return desk(kind) in ["pads", "harbor", "produce"]
		"support": return not belongs(kind, "train")
		"ground": return "ground" in at or "hull" in at and not coastal()
		"air": return "air" in at
		"sea": return "ground" in at or "hull" in at
		"protect": return aims(kind).is_empty() or protects(kind)
	return true


## The cards of a tab or of one of its groups, in order. A kind without a price, such
## as the headquarters, is never for sale.
static func cards(which: String) -> Array:
	return keep("cards/" + which, _deal.bind(which))


## A list that is made once and holds until the books or the sea change.
static func keep(key: String, make: Callable) -> Array:
	key += "/sea" if coastal() else ""
	if not _kept.has(key):
		_kept[key] = make.call()
	return _kept[key]


static func _deal(which: String) -> Array:
	if which in TABS:
		var list := []
		# Its own come first, and then those that the rules keep elsewhere.
		for tab in [which] + TABS.filter(func(each): return each != which):
			list.append_array(kinds(tab).filter(func(kind): return spec(kind).price > 0 and tab_of(kind) == which))
		return list
	var found := cards(home(which)).filter(belongs.bind(which))
	if which in FIRST:
		# Guns that were made for this target, before those that hit it as well.
		var made := func(kind): return hits(kind)[0] == FIRST[which]
		return found.filter(made) + found.filter(func(kind): return not made.call(kind))
	return found


## Every building that is for sale, once.
static func priced() -> Array:
	return TABS.reduce(func(list, tab): return list + cards(tab), [])


## The layers a building or a unit shoots at, the one it prefers first. Empty for
## whatever has no weapon.
static func aims(kind: String) -> Array:
	var rules := spec(kind)
	if not rules.is_empty():
		return rules.jobs.weapon.get("aims", ["ground"]) if rules.jobs.has("weapon") else []
	rules = units.spec(kind)
	return rules.get("aims", ["ground"]) if rules.get("damage", 0) > 0 else []


## Those of them that its weapon can hurt at all. A gun from a pack may aim at aircraft
## and fire shells, which do nothing to them.
static func hits(kind: String) -> Array:
	var rules := spec(kind)
	var weapon: String = rules.jobs.get("weapon", {}).get("weapon", "") if not rules.is_empty() else units.spec(kind).get("weapon", "")
	if not Damage.TABLE.has(weapon):
		return aims(kind)
	return aims(kind).filter(func(layer): return LAYERS[layer].any(func(armor): return Damage.TABLE[weapon][Damage.ARMOR.find(armor)] > 0))


## The sign of every kind of target there is on this map, and whether `kind` can hit
## it. Empty for whatever has no weapon. What the rules call ground is everything on the
## surface, ships included.
static func strikes(kind: String) -> Array:
	if aims(kind).is_empty():
		return []
	var at := hits(kind)
	var list := [["tank", "ground" in at], ["plane", "air" in at]]
	if coastal():
		list.append(["ship", "ground" in at or "hull" in at])
	return list


## What its weapon hurts most among everything it can hit, or "" if it only hits one
## kind of thing anyway.
static func best(kind: String) -> String:
	var rules := spec(kind)
	var weapon: String = rules.jobs.get("weapon", {}).get("weapon", "") if not rules.is_empty() else units.spec(kind).get("weapon", "")
	var found := []
	for layer: String in aims(kind):
		found.append_array({"ground": ["soldier", "light", "heavy", "building"] + (["ship"] if coastal() else []), "air": ["air"], "hull": ["ship"]}.get(layer, []))
	if found.size() < 2 or not Damage.TABLE.has(weapon):
		return ""
	var harm := func(armor): return Damage.TABLE[weapon][Damage.ARMOR.find(armor)]
	var most: int = found.map(harm).max()
	found = found.filter(func(armor): return harm.call(armor) == most)
	var words := found.map(func(armor): return ARMORS[armor])
	if "light" in found and "heavy" in found:
		words[found.find("light")] = "vehicles"
		words.remove_at(found.find("heavy"))
	return ", ".join(words.slice(0, -1)) + (" and " if words.size() > 1 else "") + words[-1]


## The same in words, or "" without a weapon. One word for one thing, wherever it
## stands. What the rules call ground is everything on the surface, so at a coast it
## has two names, and a boat isn't taken for something that drives.
static func sights(kind: String) -> String:
	var words := []
	for layer: String in hits(kind):
		words.append_array({"ground": ["LAND", "SEA"] if coastal() else ["GROUND"], "air": ["AIR"], "hull": ["SHIPS"]}.get(layer, [layer.to_upper()]))
	return ", ".join(words.slice(0, -1)) + (" + " if words.size() > 1 else "") + words[-1] if words else ""


## The group a building belongs to when power runs short.
static func group(kind: String) -> String:
	var rules := spec(kind)
	if rules.has("group"):
		return rules.group
	for pair in [["weapon", "guns"], ["shield", "shields"], ["radar", "radar"], ["research", "research"], ["hack", "hackers"], ["trade", "trade"]]:
		if rules.jobs.has(pair[0]):
			return pair[1]
	return "production"


## Every kind with a second level, the headquarters included.
static func raisable() -> Array:
	var list := []
	for tab in TABS:
		list.append_array(kinds(tab).filter(func(kind): return structures.price(kind, 2) > 0))
	return list


static func producers() -> Array:
	return keep("producers", func(): return kinds().filter(func(kind: String) -> bool: return spec(kind).jobs.has("produce")))


static func trained(kind: String) -> Array:
	return spec(kind).get("jobs", {}).get("produce", {}).get("units", [])


## What fills the deck while a building is in hand, or "" for the build cards.
static func desk(kind: String) -> String:
	var jobs: Dictionary = spec(kind).get("jobs", {})
	for job in ["hack", "research", "trade", "pads"]:
		if jobs.has(job):
			return job
	if trained(kind).any(marine):
		return "harbor"
	return "produce" if not trained(kind).is_empty() else ""


## The kinds an operation works on. An empty list means any.
static func targets(op: String) -> Array:
	var on: Array = Operations.spec(op).on
	return keep("targets/" + op, func():
		return kinds().filter(func(kind): return kind != "hq" and on.any(func(job): return spec(kind).jobs.has(job))))


## What an operation works on, as "Refinery or Freight Terminal". More than two
## kinds go by what they have in common.
static func prey(op: String) -> String:
	var found := targets(op).map(func(kind): return name(kind))
	if found.size() > 2:
		return ALIKE.get(Operations.spec(op).on[0], "%s or %s" % [found[0], found[1]])
	return " or ".join(found)


## Every unit a building can train, in the order of the buildings.
static func soldiers() -> Array:
	return keep("soldiers", _enlist)


static func _enlist() -> Array:
	var list := []
	for kind in producers():
		for unit in trained(kind):
			if unit not in list and not units.spec(unit).is_empty():
				list.append(unit)
	return list


## A name that fits. The whole name if there is room, then the one a rules file
## brings in `short`. Otherwise the last word gives way first, because the first
## one tells buildings apart.
static func short(kind: String, w: float, px: int) -> String:
	var rules := spec(kind)
	var full := str(rules.get("name", kind)).to_upper()
	if Sidebar.span(full, px) <= w:
		return full
	var words: PackedStringArray = str(rules.get("short", rules.get("name", kind))).to_upper().split(" ")
	var order := range(words.size() - 1, -1, -1).filter(func(i): return words[i].length() > 6)
	order.append_array(range(words.size()).filter(func(i): return i not in order))
	for i in order:
		var whole := words[i]
		for length in range(whole.length(), 3, -1):
			if Sidebar.span(" ".join(words), px) <= w:
				return " ".join(words)
			if whole[length - 2] not in VOWELS:
				words[i] = whole.left(length - 1) + "."
	return Sidebar.cut(" ".join(words), w, px)


## The same name at the larger of two sizes, if either holds it whole.
static func label(kind: String, w: float, px: int) -> Array:
	for field in ["name", "short"]:
		var text := str(spec(kind).get(field, "")).to_upper()
		for size in [px, px - 1]:
			if text != "" and Sidebar.span(text, size) <= w:
				return [text, size]
	return [short(kind, w, px - 1), px - 1]


# --- Numbers ---------------------------------------------------------------------

## How a statistic reads. Power is stored as what a building draws.
static func reading(key: String, value: Variant) -> String:
	if value is Array:
		return str(value.size())
	if value is String:
		return value.to_upper()
	if value == 0:
		return "–"
	match key:
		"power": return Sidebar.signed(-int(value))
		"build", "wait": return seconds(value)
		"interval", "delay", "seconds", "lasts", "arm", "reload": return ("%.1f s" if value != roundf(value) else "%d s") % value
		"rate": return "%d%%" % roundi(value * 100)
	if value is float and value != roundf(value):
		return "%.1f" % value
	return Sidebar.grouped(roundi(value))


## What one level adds to a number, or "" when nothing changes.
static func gain(key: String, now: Variant, next: Variant) -> String:
	if now is Array or now is String:
		return ""
	var by: float = next - now
	if absf(by) < 0.005:
		return ""
	match key:
		"power": return Sidebar.signed(-roundi(by))
		"rate": return "+%d%%" % roundi(by * 100)
		"build", "wait": return Sidebar.signed(roundi(by)) + " s"
	if by != roundf(by):
		return "%+.1f" % by
	return Sidebar.signed(roundi(by))


## Less is better for waiting times. Everything else should rise.
static func better(key: String, by: float) -> bool:
	return by < 0 if key in ["power", "interval", "delay", "arm", "reload", "build", "wait"] else by > 0


## Apply the same projects as a new unit or a refit, without changing the catalog.
static func unit_stats(side, kind: String, level := 1) -> Dictionary:
	var stats: Dictionary = units.stats(kind, level)
	if units == Soldiers and side.get("researched") and not stats.is_empty():
		stats.merge({"kind": kind, "level": level, "hp": stats.health, "max_hp": stats.health, "cooldown": 0.0}, true)
		Research.unit(side, stats)
	return stats


## Named numbers for a card, a tooltip or a panel. `live` is a standing building.
static func facts(kind: String, level := 1, live := {}) -> Array:
	var rules := spec(kind)
	var now: Dictionary = live.stats if live.has("stats") else structures.stats(kind, level)
	var next := {}
	if live.has("stats") and level < LEVELS:
		if live.get("applied"):
			var raised := live.duplicate()
			raised.level = level + 1
			Research.building(raised, live.applied)
			next = raised.stats
		else:
			next = structures.stats(kind, level + 1)
	var list := []
	for fact in rules.get("facts", []):
		var key: String = fact[1]
		if not now.has(key):
			continue
		var item := {"name": fact[0], "key": key, "value": reading(key, now[key])}
		if key == "shield" and live.has("charge"):
			item.value = "%d/%d" % [live.charge, now.shield]
		if next.has(key):
			item.gain = gain(key, now[key], next[key])
			item.good = item.gain == "" or better(key, next[key] - now[key])
		list.append(item)
	return list


static func seconds(amount: float) -> String:
	var whole := ceili(amount)
	return "%d:%02d" % [whole / 60, whole % 60] if whole >= 60 else "%d s" % whole


## The missing buildings of a card, as the screen names them.
static func needs(missing: Array, w: float, px: int) -> String:
	if missing.is_empty():
		return ""
	var more := " +%d" % (missing.size() - 1) if missing.size() > 1 else ""
	return short(missing[0], w - Sidebar.span(more, px), px) + more
