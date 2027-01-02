extends RefCounted
## The player's selection and cursor belong to this match. The simulation
## owns every order, including refusals. Never retain an array index across ticks.
const Aloft = preload("res://client/skirmish/sky.gd")
const Terrain = preload("res://game/terrain.gd")
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Library = preload("res://client/models/library.gd")
const Damage = preload("res://game/skirmish/damage.gd")
const Movement = preload("res://game/skirmish/movement.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Hack = preload("res://game/skirmish/jobs/hack.gd")
const Wall = preload("res://game/skirmish/jobs/wall.gd")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const Builders = preload("res://game/skirmish/jobs/builders.gd")
const Door = preload("res://game/skirmish/jobs/door.gd")
const ROUTE_ISSUES := [Movement.UNREACHABLE, "Out of reach from the water"]
const CONFIRM_MS := 600
## A building turns as far as the camera does with one press.
const TURN := PI / 4.0
## A drag turns what is in hand once the pointer has left this much of its footprint, and
## at least this many pixels. Less than that is a click by an unsteady hand.
const MIDDLE := 0.5
const UNSTEADY := 12.0
## One step of the gap in a line, and the widest.
const GAP := 20.0
const WIDEST := 400.0
const STRATEGIC := {"scan": "scan", "protect": "bastion", "fire_silo": "silo"}
const LABEL := {
	"scan": "Scan an area", "protect": "Shield an area", "fire_silo": "Choose the impact point",
	"move": "Move", "attack": "Attack", "guard": "Attack-move", "mend": "Repair",
	"repair": "Return for repairs", "capture": "Capture", "enter": "Enter Bunker",
	"rally": "Set rally point", "strike": "Airstrike", "board": "Board Landing Craft",
}
signal message(text: String, bad: bool)
var game
var camera
var wing
var side
var shelter_spent := false
var view := {
	"selected": [], "army": [], "sites": [], "marquee": Rect2(), "hover": 0,
	"pointer": Rules.IDLE, "placing": "", "valid": false, "site_issue": "",
	"from": Rules.IDLE, "laying": "", "toward": Rules.IDLE, "wall": [], "wall_cost": 0, "row": [], "row_cost": 0, "blocked": [],
	"angle": 0.0, "turn": 0.0, "hint": "", "intent": "", "issue": "",
	"aim": "", "zero": Rules.IDLE, "patrol": Rules.IDLE, "hack": {}, "targeting": false, "planning": false, "rallying": false,
	"reach": false,
}
## Extra room between the buildings of a line, for each kind. It outlasts the match.
static var gaps := {}
var _confirm_after := 0
var _groups := {}
var _cycle := []
var _last_group := 0
var _last_recall := 0
var _truck := 0
var _preview_orders
var _watching := false
var _desk: WeakRef
var _dismissal: WeakRef


func _init(match_game, viewport) -> void:
	game = match_game
	side = game.player
	camera = viewport


func aiming() -> bool:
	return view.placing != "" or view.targeting or view.planning or view.rallying or view.aim != ""


func map_target() -> bool:
	return view.aim in ["hack", "mark"] or view.aim in STRATEGIC


func busy() -> bool:
	return aiming() or not view.sites.is_empty() or not view.army.is_empty()


# Keep ordinary right-click movement available to Field Operators.
func at_desk(over_panel: bool) -> bool:
	if view.sites.size() == 1:
		var b: Dictionary = game.find(_single())
		return b.get("owner") == side.id and b.kind in ["bureau", "lab", "freight"]
	return over_panel and not view.army.is_empty() and view.army.all(func(id): return game.find(id).get("kind") == "operator")


func disarm() -> void:
	_preview_orders = null
	_watching = false
	view.placing = ""
	view.aim = ""
	view.zero = Rules.IDLE
	_confirm_after = 0
	view.patrol = Rules.IDLE
	view.hack = {}
	_desk = null
	view.targeting = false
	view.planning = false
	view.rallying = false
	view.valid = false
	view.hint = ""
	view.intent = ""
	view.issue = ""
	view.site_issue = ""
	view.angle = 0.0
	let_go()


func cancel() -> void:
	# Picking on the field bypasses console.act(). A confirmation must
	# never survive closing the desk and coming back to the same seat.
	if _dismissal:
		var console = _dismissal.get_ref()
		if console:
			console.act("cancel")
		_dismissal = null
	camera.release_inspection()
	disarm()
	view.army.clear()
	view.sites.clear()
	view.marquee = Rect2()
	_truck = 0
	_cycle = []
	_last_group = 0


func _own(id: int) -> bool:
	var record: Dictionary = game.find(id)
	return record.get("owner") == side.id and not record.get("inside", 0) and game.shows(record)


func _prune() -> void:
	for i in range(view.army.size() - 1, -1, -1):
		if not _own(view.army[i]):
			view.army.remove_at(i)
	var group: bool = view.sites.size() > 1
	for i in range(view.sites.size() - 1, -1, -1):
		var b: Dictionary = game.find(view.sites[i])
		if not b or b.owner != side.id and (group or not game.shows(b)):
			view.sites.remove_at(i)
	if view.aim == "hack":
		var reason := _lost_signal()
		if reason:
			disarm()
			_report(reason)
	elif view.aim == "mark":
		if not _can_mark():
			disarm()
	elif view.aim in STRATEGIC:
		if not _has_job(STRATEGIC[view.aim]):
			disarm()
		elif view.zero != Rules.IDLE:
			var issue: String = side.fireable(_single(), view.zero)
			if issue:
				disarm()
				_report(issue)
	elif view.aim != "" and not _can_aim(view.aim):
		disarm()
	if view.targeting and side.strike_ready() != "":
		disarm()
	if view.rallying and not _preview_orders and not _own(_single()):
		disarm()


func _single() -> int:
	if view.army.size() == 1:
		return view.army.front()
	return view.sites.front() if view.sites.size() == 1 else 0


func _selection(army: bool, ids: Array, append := false, toggle := false) -> void:
	var previous: Array = view.army if army else view.sites
	if append and not army:
		previous = previous.filter(_own)
	var result := []
	if append:
		result = previous.duplicate()
		for id in ids:
			if id in result:
				result.erase(id)
			else:
				result.append(id)
	elif not toggle or previous != ids:
		result = ids.duplicate()
	cancel()
	result.sort()
	# The field draws one list. The sidebar distinguishes troops from sites.
	# Share the array so a loss is reflected in both on this very frame.
	view.selected = result
	if army:
		view.army = result
	else:
		view.sites = result


func group(number: int, save: bool, now := Time.get_ticks_msec()) -> void:
	_prune()
	if save:
		_last_group = 0
		var ids: Array = view.army if not view.army.is_empty() else view.sites
		_groups[number] = ids.filter(_own)
		message.emit("Group %d    •    %d selected" % [number, _groups[number].size()], false)
		return
	var members: Array = _groups.get(number, []).filter(_own)
	if members.is_empty():
		_last_group = 0
		message.emit("Group %d is empty" % number, false)
		return
	var jump := _last_group == number and now - _last_recall <= 500
	_selection(game.find(members[0]).has("order"), members)
	_last_group = number
	_last_recall = now
	if jump:
		var center := Vector2.ZERO
		for id in members:
			center += _center(game.find(id))
		camera.focus(center / members.size())


# Take-off and approach ease between the pad and the simulated position.
# Use the last frame for input. A fresh match has no frame yet.
func _drawn(record: Dictionary):
	return wing.find(record.id) if wing and Aloft.flies(record) else null


func _screen(record: Dictionary) -> Vector2:
	var craft = _drawn(record)
	if craft:
		return Aloft.to_screen(camera, record, craft.spot, craft.up)
	return Aloft.to_screen(camera, record)


func _center(record: Dictionary) -> Vector2:
	return camera.to_world(_screen(record)) if Aloft.flies(record) else record.pos


# Keep cycling through the original group after showing one of its members.
# Any other selection starts a new cycle. A lone unit steps through the army.
func cycle() -> void:
	_prune()
	var ids := _cycle.filter(_own)
	if not ids:
		ids = view.army.duplicate() if view.army.size() > 1 else side.units.filter(func(u): return not u.inside).map(func(u): return u.id)
	if ids:
		_focus(ids[(ids.find(_single()) + 1) % ids.size()])
		_cycle = ids


func _focus(id: int) -> void:
	if not _own(id):
		return
	var record: Dictionary = game.find(id)
	_selection(record.has("order"), [id])
	camera.focus(_center(record))


func inspect() -> void:
	var b: Dictionary = game.find(_truck if _truck else _single())
	if not b or b.owner != side.id or not game.shows(b):
		message.emit("Select one of your buildings or units to inspect", false)
	elif b.has("ready"):
		camera.inspect(b.pos, 3.05, Library.height(b.kind, b.level) * 0.4)
	elif Aloft.flies(b):
		# Keep the horizon steady and enough ground in view to read a fast pass.
		var craft = _drawn(b)
		camera.inspect(craft.spot if craft else b.pos, 1.8, Aloft.lift(b, craft.up if craft else b.height), true)
	else:
		camera.inspect(b.pos, clampf(245.0 / b.radius, 5.2, 7.8), 0.26)


# Project a vertical capsule through each footprint, including a gate's
# outer slots. A roof click and a box edge use the same test at every yaw.
func _score(rect: Rect2, b: Dictionary) -> float:
	if Aloft.flies(b):
		var at := _screen(b)
		var reach := maxf(5.0, b.radius * camera.zoom)
		return at.distance_squared_to(at.clamp(rect.position, rect.end)) / (reach * reach)
	var height := Library.height(b.kind, b.level) if b.has("ready") else 0.45
	var best := INF
	var radius: float = b.radius * camera.zoom
	for point in b.get("slots", [b.pos]):
		var base: Vector2 = camera.to_screen(point)
		var roof: Vector2 = camera.to_screen(point, height)
		var nearest := Vector2(base.x, clampf(rect.get_center().y, roof.y, base.y))
		var delta := (nearest - nearest.clamp(rect.position, rect.end)) * Terrain.GROUND
		best = minf(best, delta.length_squared() / (radius * radius))
	return best


func _hit(pos: Vector2) -> Dictionary:
	var rect := Rect2(camera.to_screen(pos), Vector2.ZERO)
	var hit := {}
	var score := 1.0
	var aircraft := false
	for records in [game.units, game.trucks, game.structures]:
		for b in records:
			if b.get("inside", 0) or not Terrain.inside(b.pos):
				continue
			if not game.shows(b):
				continue
			var above := Aloft.flies(b)
			if aircraft and not above:
				continue
			var d := _score(rect, b)
			if d < (score if above == aircraft else 1.0):
				score = d
				hit = b
				aircraft = above
		if hit:
			return hit
	# Use last-seen positions only. Unseen units and unscouted buildings
	# must never change the cursor or reveal themselves through targeting.
	for b in game.scouted.values():
		if not game.shows(b):
			var d := _score(rect, b)
			if d < score:
				score = d
				hit = b
	return hit


func select_area(append: bool) -> void:
	var rect: Rect2 = view.marquee.abs().intersection(camera.field_rect())
	view.marquee = Rect2()
	if not rect.has_area():
		return
	var units: Array = side.units.filter(func(u): return not u.inside and game.shows(u) and _score(rect, u) <= 1)
	if units:
		_selection(true, units.map(func(u): return u.id), append)
		return
	var buildings: Array = side.buildings.filter(func(b): return game.shows(b) and _score(rect, b) <= 1)
	if buildings or not append:
		_selection(false, buildings.map(func(b): return b.id), append)


func _pick(pos: Vector2, append: bool, double: bool) -> void:
	var b := _hit(pos)
	if not b or b.owner != side.id and (not b.has("ready") or not game.shows(b)):
		if not append:
			cancel()
	elif b.owner != side.id:
		if not append:
			_selection(false, [b.id], false, true)
	elif b.has("rig"):
		_selection(false, [b.home])
		_truck = b.id
	elif b.has("order") and double:
		var units: Array = side.units.filter(func(u):
			return not u.inside and u.kind == b.kind and game.shows(u) and camera.field_rect().has_point(_screen(u)))
		_selection(true, units.map(func(u): return u.id), append)
	else:
		_selection(b.has("order"), [b.id], append, true)


func _landing_craft() -> Dictionary:
	var u: Dictionary = game.find(view.army[0]) if view.army.size() == 1 else {}
	return u if u.has("aboard") else {}


# J boards when ground units are selected. A fleet uses it to unload.
func unload_shortcut() -> bool:
	_prune()
	return not _eligible("unload").is_empty() and view.army.all(func(id): return game.find(id).get("layer") == "sea")


func _unload_here() -> String:
	var ids := _eligible("unload")
	if not ids:
		return "Select a Landing Craft first"
	var loaded := false
	var issue := ""
	for id in ids:
		var craft: Dictionary = game.find(id)
		if craft.aboard:
			loaded = true
			var reason: String = side.unload(id, craft.pos)
			if reason:
				issue = reason
	return issue if loaded else "Nobody is on board"


func _can_aim(kind: String) -> bool:
	if kind == "enter" and Terrain.coastal:
		return not _eligible("board").is_empty()
	return not _eligible(kind).is_empty()


func _eligible(kind: String, target := {}) -> Array:
	var ids := []
	for id in view.army:
		var u: Dictionary = game.find(id)
		if not u or u.inside or u.refitting or u.owner != side.id:
			continue
		match kind:
			"attack":
				# A drone follows the target without firing.
				if not u.damage:
					if not Aloft.flies(u): continue
				elif target and not Damage.aims_at(u.aims, target):
					continue
			"home":
				if not Aloft.flies(u): continue
			"patrol":
				if u.layer not in ["air", "sea"]: continue
			"board":
				if u.layer != "ground": continue
			"unload":
				if not u.has("aboard"): continue
			"enter":
				if "garrison" not in u.can: continue
			"capture", "mend":
				if kind not in u.can: continue
			"repair":
				if u.layer != ("sea" if target.has("dock") else "ground"): continue
				if u.armor == "soldier" or u.hp >= u.max_hp: continue
		ids.append(id)
	return ids


# Hover and release resolve the same action. Only capable members of a
# mixed selection receive special orders. The others keep their posts.
func _context(b: Dictionary, pos: Vector2) -> String:
	if view.targeting:
		return "strike"
	if view.rallying:
		return "rally"
	if view.aim == "enter" and b.has("aboard") and b.owner == side.id:
		return "board"
	if view.aim != "":
		return view.aim
	if view.army.is_empty():
		# Right-click closes a specialist desk. Only an explicit rally
		# order above asks for a point while the Bureau is selected.
		if at_desk(false):
			return ""
		var producer: Dictionary = game.find(_single())
		return "rally" if producer.get("owner") == side.id and producer.jobs.has("produce") else ""
	if not b:
		if Terrain.coastal and _landing_craft() and Terrain.inside(pos) and not Terrain.water(pos):
			return "unload"
		return "move"
	if b.owner != side.id:
		if b.get("ready", false) and b.kind != "hq" and b.hp * 4 < b.max_hp and game.shows(b) and _eligible("capture"):
			return "capture"
		return "attack"
	if b.has("aboard") and _eligible("board"):
		return "board"
	if b.get("layer") == "ground" and b.has("order") and _landing_craft():
		return "board"
	var jobs: Dictionary = b.get("jobs", {})
	if jobs.has("pads") and _eligible("home"):
		return "home"
	if (jobs.has("mend") or b.has("dock")) and _eligible("repair", b):
		return "repair"
	if b.hp < b.max_hp and not b.has("rig") and b.get("layer", "ground") == "ground" \
			and b.get("ready", true) and b.armor != "soldier" and _eligible("mend"):
		return "mend"
	if jobs.has("garrison") and _eligible("enter"):
		return "enter"
	return "move"


# A blocked factory exit can strand a single vehicle. Preserve the simulation's
# all-or-nothing order for each group, then retry smaller groups only on a
# routing failure. Other refusals (ceasefire, fog) apply to everyone.
func _attack(ids: Array, target: int) -> String:
	var issue: String = side.attack(ids, target)
	if issue not in ROUTE_ISSUES or ids.size() < 2:
		return issue
	var blocked := _retry_attack(ids, target)
	if blocked == ids.size():
		return issue
	if blocked:
		message.emit("%d of %d attacking    •    %d cannot reach the target" % [ids.size() - blocked, ids.size(), blocked], true)
	return ""


func _retry_attack(ids: Array, target: int) -> int:
	var mid := ids.size() / 2
	var blocked := 0
	for group: Array in [ids.slice(0, mid), ids.slice(mid)]:
		var issue: String = side.attack(group, target)
		if issue in ROUTE_ISSUES and group.size() > 1:
			blocked += _retry_attack(group, target)
		elif issue:
			blocked += group.size()
	return blocked


# A tank refused at the waterline must not stop ships or aircraft.
# Keep each layer's formation together and show any refusal once.
func _formation(kind: String, ids: Array, pos: Vector2, target: int) -> String:
	if not Terrain.coastal or ids.size() < 2:
		return _order(kind, ids, pos, target)
	var groups := {}
	for id in ids:
		groups.get_or_add(game.find(id).layer, []).append(id)
	var issues := []
	var accepted := false
	for group in groups.values():
		var issue := _order(kind, group, pos, target)
		if issue == "":
			accepted = true
		elif issue not in issues:
			issues.append(issue)
	if accepted and issues:
		message.emit("    •    ".join(issues), true)
		return ""
	return "    •    ".join(issues)


func _order(kind: String, ids: Array, pos: Vector2, target: int) -> String:
	if kind in ["move", "guard"] and ids and Terrain.water(pos) and game.find(ids[0]).layer == "ground":
		return "Ground units need a Landing Craft to cross open water"
	match kind:
		"move": return side.move(ids, pos)
		"guard": return side.guard(ids, pos)
		"patrol": return side.patrol(ids, view.patrol, pos)
		"attack": return _attack(ids, target)
		"hold": return side.hold(ids)
	return ""


func _issue(kind: String, pos: Vector2, hit := {}) -> String:
	var target: int = hit.get("id", 0)
	var ids := _eligible(kind, hit)
	match kind:
		"move", "guard", "patrol", "attack", "hold":
			if kind == "attack" and target and ids.is_empty():
				return "Select units that can attack this target"
			return _formation(kind, ids, pos, target)
		"home": return side.home(ids)
		"board":
			if hit.has("aboard"):
				return side.load(target, ids)
			return side.load(_single(), [target])
		"unload": return side.unload(_single(), pos)
		"enter": return side.enter(ids, target)
		"capture": return side.capture(ids, target)
		"mend": return side.mend(ids, target)
		"repair":
			for id in ids:
				var problem: String = side.repair(id)
				if problem != "": return problem
		"strike": return side.strike(pos)
		"rally": return side.rally(_single(), pos) if Terrain.inside(pos) else "Outside the map"
	return ""


func _report(issue: String) -> bool:
	if issue != "":
		message.emit(issue, true)
	return issue == ""


func move(pos: Vector2) -> void:
	_prune()
	var b := _hit(pos)
	_report(_issue(_context(b, pos), pos, b))


func choose(kind: String) -> void:
	if view.planning:
		view.placing = "" if view.placing == kind else kind
		return
	if view.placing == kind:
		disarm()
		return
	cancel()
	view.placing = kind
	var missing: Array = side.missing(kind)
	if missing:
		message.emit("Requires " + Buildings.spec(missing[0]).name, true)


func _automatic(key: String) -> void:
	if key not in ["auto/plan", "auto/rally", "auto/watch_at"]:
		_report(side.orders.change(key))
		return
	var leaving: bool = view.planning and key == "auto/plan"
	var kind: String = view.placing
	cancel()
	if leaving:
		return
	# Rehearse the real commands on a private order book. Hovering must
	# never change the player's plan or rally point, even for a frame.
	_preview_orders = side.orders.get_script().new(side)
	_watching = key == "auto/watch_at"
	view.planning = key == "auto/plan"
	view.rallying = not view.planning
	if view.planning:
		view.placing = kind


func _mark(book, pos: Vector2) -> String:
	if _watching:
		return book.watch_over(pos)
	if view.rallying:
		return book.set_rally(pos) if Terrain.inside(pos) else "Outside the map"
	if view.placing == "":
		return book.cancel_plan(pos)
	return book.plan(view.placing, pos, view.angle)


## The nearest of the eight ways a building can stand. 0 is exactly 0.
static func _eighth(angle: float) -> float:
	return wrapi(roundi(angle / TURN), -3, 5) * TURN


## Turn what is in hand, and everything after it. A positive step goes clockwise.
func turn(step: int) -> void:
	if Builders.turns(view.placing):
		view.turn = _eighth(view.turn + step * TURN)
		view.angle = view.turn
		return
	message.emit({"wall": "A wall follows the line you drag", "gate": "A gate follows its wall"}.get(
		view.placing, "A %s looks out to sea by itself" % Buildings.spec(view.placing).name), false)


func widen(step: int) -> void:
	if not Builders.lines_up(view.placing):
		return
	gaps[view.placing] = clampf(gaps.get(view.placing, 0.0) + step * GAP, 0.0, WIDEST)
	message.emit("%s in a line    •    Gap %d" % [Buildings.spec(view.placing).name, gaps[view.placing]], false)


## What holding the left button does with what is in hand: lay a "wall" or a "line", or
## "turn" it. Nothing else holds on to the button, and the drag moves the map.
func grasp(shift: bool) -> String:
	if view.placing == "wall":
		return "wall"
	if not Builders.turns(view.placing):
		return ""
	return "line" if shift and Builders.lines_up(view.placing) else "turn"


func hold_on(way: String, pos: Vector2) -> void:
	view.laying = way
	view.from = pos
	track(pos)


func let_go() -> void:
	view.laying = ""
	view.toward = Rules.IDLE
	view.from = Rules.IDLE
	view.wall = []
	view.wall_cost = 0
	view.row = []
	view.row_cost = 0
	view.blocked = []


## The front looks at the pointer, from where the building stands and not from where the
## button went down. Close to either of them it stays as it was.
func _pointed(pos: Vector2) -> float:
	var middle := maxf(UNSTEADY, Buildings.spec(view.placing).radius * MIDDLE * camera.zoom)
	for p: Vector2 in [view.from, view.pointer]:
		if camera.to_screen(pos).distance_to(camera.to_screen(p)) < middle:
			return view.turn
	view.toward = pos
	return _eighth(((pos - view.pointer) * Terrain.GROUND).angle() - Door.FRONT)


## Where the last building of the line stands. A short drag is a click.
func _lay_out(pos: Vector2) -> Vector2:
	var row: Array = Builders.line(view.placing, view.from, pos.clamp(Vector2.ZERO, Terrain.WORLD), gaps.get(view.placing, 0.0))
	view.pointer = row.back() if row else view.from
	if row.size() > 1:
		view.row = row
		view.hint = "[ and ] turn them.  Alt + Z and Alt + X change the gap"
	return view.pointer


## Those that don't fit are left out. The price is for the rest, and for all of them as
## long as something else is missing.
func _row() -> String:
	var first := ""
	for p in view.row:
		var issue: String = side.problem(view.placing, p, view.angle, true)
		if issue:
			view.blocked.append(p)
			first = first if first else issue
	var fits: int = view.row.size() - view.blocked.size()
	view.row_cost = (fits if fits else view.row.size()) * Buildings.price(view.placing)
	if not fits:
		return first
	return "Insufficient credits" if side.credits < view.row_cost else ""


## The same for marked sites. Each place of a line or a wall is a site of its own.
func _mark_out(book) -> String:
	var spots: Array = view.row if view.row else view.wall
	if spots.is_empty():
		return _mark(book, view.pointer)
	var first := ""
	view.blocked = []
	for p in spots:
		var issue := _mark(book, p)
		if issue:
			view.blocked.append(p)
			first = first if first else issue
	view.row_cost = (spots.size() - view.blocked.size()) * Buildings.price(view.placing)
	return first if view.blocked.size() == spots.size() else ""


func _line(pos: Vector2) -> String:
	var start: Vector2 = pos if view.from == Rules.IDLE else view.from
	view.wall = side.wall_line(start, pos)
	view.wall_cost = view.wall.size() * Buildings.price("wall")
	view.angle = ((pos - start) * Terrain.GROUND).angle()
	if view.wall.is_empty():
		return "Choose an empty section"
	for point in view.wall:
		var issue: String = side.problem("wall", point, view.angle)
		if issue != "":
			return issue
	return "Insufficient credits" if side.credits < view.wall_cost else ""


func _gate(pos: Vector2) -> void:
	view.pointer = Wall.snap(side, pos)
	for b in side.forts:
		if b.kind != "wall" or b.pos != view.pointer:
			continue
		view.angle = b.angle
		# A section at a join may have been laid by an earlier drag.
		for id in b.links:
			var other: Dictionary = game.find(id)
			if other.kind == "wall":
				var angle: float = ((other.pos - b.pos) * Terrain.GROUND).angle()
				if side.problem("gate", b.pos, angle) == "":
					view.angle = angle
					break
		return


# A slot may remember the open desk. Keep it separate from the simulation:
# loading must never spend money, start an operation or confirm a dismissal.
func panel(console) -> Dictionary:
	# Keep the 0.13 panel key for any selection able to patrol.
	if view.army.any(func(id): return game.find(id).get("layer") in ["air", "sea"]):
		var flight := {"flight": view.army.duplicate(), "follow": camera.inspecting}
		if view.aim == "patrol":
			flight.patrol = view.patrol
		return flight
	if not at_desk(true) or (aiming() and view.aim != "hack"):
		return {}
	console.look()
	if console.aside():
		return {}
	var id: int = view.hack.get("hacker", 0)
	if not id and console.has_method("hacker"):
		id = console.hacker().get("id", 0)
	return {"ids": view.selected.duplicate(), "hacker": id, "op": view.hack.get("op", "")}


# A selection may mix all three layers. Treat bad optional view data as a
# closed panel, never as an order and never as a reason to refuse the save.
func _restore_flight(data: Dictionary) -> void:
	if not data.flight is Array or not data.get("follow") is bool:
		return
	var ids: Array = data.flight
	if not ids or ids.size() > side.units.size() or (data.follow and ids.size() != 1):
		return
	var seen := {}
	var can_patrol := false
	var center := Vector2.ZERO
	for id in ids:
		if not id is int or seen.has(id) or not _own(id):
			return
		var record: Dictionary = game.find(id)
		if not record.has("order"):
			return
		seen[id] = true
		can_patrol = can_patrol or record.layer in ["air", "sea"]
		center += _center(record)
	if not can_patrol:
		return
	var start: Variant = data.get("patrol", Rules.IDLE)
	if not start is Vector2 or start != Rules.IDLE and not Terrain.inside(start):
		return
	_selection(true, ids)
	if data.follow:
		inspect()
	else:
		camera.focus(start if start != Rules.IDLE else center / ids.size())
	if data.has("patrol"):
		view.aim = "patrol"
		view.patrol = start


func restore_panel(data: Dictionary, console) -> void:
	if data.has("flight"):
		_restore_flight(data)
		return
	if not data.get("ids") is Array or not data.get("hacker") is int or not data.get("op") is String:
		return
	var ids: Array = data.ids
	if not ids or ids.size() > maxi(1, side.hackers.size()):
		return
	var army := false
	var seen := {}
	for id in ids:
		if not id is int or seen.has(id) or not _own(id):
			return
		seen[id] = true
		var source: Dictionary = game.find(id)
		army = source.kind == "operator"
		if not army and (ids.size() != 1 or source.kind not in ["bureau", "lab", "freight"] or not source.ready):
			return
	_selection(army, ids)
	var h: Dictionary = side.hacker(data.hacker)
	if not h or (h.unit if army else h.seat) not in ids:
		return
	console.look()
	console.act("hacker/%d" % h.id)
	if data.op in Operations.ids() and data.op != "defend" and _can_connect(h.id, data.op):
		_arm(h, data.op, console)


func _can_connect(id: int, op: String) -> bool:
	if side.hackable(id, op):
		return false
	for target in side.scouted:
		if side.hackable(id, op, target) == "":
			return true
	return false


func _seat(h: Dictionary, console) -> void:
	if not h:
		_report("Choose one of your hackers")
		return
	disarm()
	if not console.act("hacker/%d" % h.id):
		_selection(h.unit != 0, [h.unit if h.unit else h.seat])


func _arm(h: Dictionary, op: String, console) -> void:
	view.aim = "hack"
	view.hack = {"hacker": h.id, "op": op}
	_desk = weakref(console)


func _operation(op: String, console) -> void:
	var again: bool = view.hack.get("op") == op
	disarm()
	if again:
		return
	console.look()
	if not _report(console.refusal(op)):
		return
	var h: Dictionary = console.hacker()
	if op == "defend":
		_report(side.hack(h.id, op))
	else:
		_arm(h, op, console)


func _lost_signal() -> String:
	var op: String = view.hack.op
	var h: Dictionary = side.hacker(view.hack.hacker)
	if not h or (h.seat if h.seat else h.unit) not in view.selected:
		return "Hacker no longer available"
	var reason: String = side.hackable(h.id, op)
	if reason:
		return reason
	for b in side.scouted.values():
		if Hack.accepts(b, op):
			return ""
	return "No known target for " + Operations.spec(op).name


# A soldier standing on the roof must not intercept a building order.
# Use the same remembered footprints even if a hidden building has gone.
func _target(pos: Vector2, map_size: Vector2) -> int:
	var rect := Rect2(camera.to_screen(pos), Vector2.ZERO)
	var best := 1.0
	var target := 0
	for b in side.scouted.values():
		var score := INF
		if map_size == Vector2.ZERO:
			score = _score(rect, b)
		else:
			# Six pixels around each minimap mark, closest mark wins.
			for point in b.get("slots", [b.pos]):
				var delta: Vector2 = (point - pos) * map_size / Terrain.WORLD
				score = minf(score, delta.length_squared() / 36.0)
		if score < best:
			best = score
			target = b.id
	return target


func _can_mark() -> bool:
	return view.army.any(func(id): return game.find(id).kind == "jet") or view.sites.any(func(id):
		var b: Dictionary = game.find(id)
		return b.owner == side.id and b.jobs.has("pads"))


func _has_job(job: String) -> bool:
	var b: Dictionary = game.find(_single())
	return b.get("owner") == side.id and b.get("jobs", {}).has(job)


func strategic_key() -> String:
	if view.army:
		return "protect"
	for key in STRATEGIC:
		if _has_job(STRATEGIC[key]):
			return key
	return "ration" if _has_job("intercept") else ""


func _shield_group() -> void:
	var center := Vector2.ZERO
	for id in view.army:
		center += game.find(id).pos
	center /= view.army.size()
	var reason := "Build a Bastion Projector first"
	for b in side.buildings:
		if b.jobs.has("bastion"):
			reason = side.protectable(b.id, center, view.army)
			if not reason:
				_report(side.protect(b.id, center, view.army.duplicate()))
				return
	_report(reason)


func _strategic_issue(pos: Vector2) -> String:
	match view.aim:
		"scan": return side.scannable(_single(), pos)
		"protect": return side.protectable(_single(), pos)
		"fire_silo": return side.fireable(_single(), pos)
	return ""


func _strategic(key: String) -> void:
	if key == "protect" and view.army:
		disarm()
		_shield_group()
		return
	if not _has_job(STRATEGIC[key]):
		return
	if view.aim == key:
		if view.zero != Rules.IDLE:
			_designate(view.zero)
		return
	disarm()
	view.aim = key
	# The building's own ground is in sight and in reach. Report a
	# stopped clock or missing power before asking for a destination.
	if not _report(_strategic_issue(game.find(_single()).pos)):
		disarm()


func waiting_to_fire() -> bool:
	return Time.get_ticks_msec() < _confirm_after


func _designate(pos: Vector2) -> void:
	if not _report(_strategic_issue(pos)):
		return
	var issue := ""
	match view.aim:
		"scan": issue = side.scan(_single(), pos)
		"protect": issue = side.protect(_single(), pos)
		"fire_silo":
			# Never spend a missile on the pointer's new location. A new
			# designation starts a fresh wait, independent of game speed.
			if view.zero != pos:
				view.zero = pos
				_confirm_after = Time.get_ticks_msec() + CONFIRM_MS
				return
			if waiting_to_fire():
				return
			issue = side.fire_silo(_single(), view.zero)
	if _report(issue):
		disarm()


func _point_at(pos: Vector2, map_size: Vector2) -> void:
	view.hover = _target(pos, map_size)
	view.site_issue = "" if view.hover else "Choose a scouted enemy building"
	if view.aim == "mark":
		view.hint = "Remove jet mark" if view.hover in side.orders.marks else "Mark a building for jets"
	else:
		view.hint = Operations.spec(view.hack.op).name
		if view.hover:
			view.site_issue = side.hackable(view.hack.hacker, view.hack.op, view.hover)
	view.issue = view.site_issue
	view.valid = view.issue == ""


func _connect(pos: Vector2, repeat: bool, map_size: Vector2) -> void:
	_point_at(pos, map_size)
	if not _report(view.site_issue):
		return
	if view.aim == "mark":
		var issue: String = side.unmark(view.hover) if view.hover in side.orders.marks else side.mark(view.hover)
		if _report(issue) and not repeat:
			disarm()
		return
	var op: String = view.hack.op
	if not _report(side.hack(view.hack.hacker, op, view.hover)):
		return
	var console = _desk.get_ref()
	disarm()
	if not repeat or not console:
		return
	# Prefer another seat at this desk, then try the rest in ID order.
	# An idle operator across the map might have no targets in reach.
	console.look()
	var here: Array = console.seated()
	for h in here + side.hackers.filter(func(each): return each not in here):
		if _can_connect(h.id, op):
			_seat(h, console)
			_arm(h, op, console)
			return
	message.emit("No free hacker with another target in reach", false)


func _shut(id: int) -> void:
	var b: Dictionary = game.find(id)
	if not b or b.owner != side.id:
		_report("Building no longer available")
	elif not b.on:
		_report("Building already switched off")
	elif not b.breaches:
		_report("The intruder has left")
	else:
		_report(side.switch(id))


func track(pos: Vector2, map_size := Vector2.ZERO) -> void:
	_prune()
	if camera.inspecting:
		var inspected: Dictionary = game.find(_truck if _truck else _single())
		if inspected and inspected.owner == side.id and game.shows(inspected):
			var craft = _drawn(inspected)
			if craft:
				camera.follow_inspection(craft.spot, Aloft.lift(inspected, craft.up))
			else:
				camera.follow_inspection(inspected.pos, Aloft.lift(inspected))
		else:
			camera.release_inspection()
	view.pointer = pos
	view.hover = 0
	view.hint = ""
	view.intent = ""
	view.issue = ""
	view.reach = Input.is_key_pressed(KEY_ALT)
	view.angle = view.turn if Builders.turns(view.placing) else 0.0
	view.valid = false
	view.site_issue = ""
	view.row = []
	view.blocked = []
	view.toward = Rules.IDLE
	if view.placing != "wall":
		view.wall = []
	if pos == Rules.IDLE or view.marquee.has_area():
		return
	if view.laying == "turn":
		# A rig stands on its deposit, wherever beside it the button went down.
		view.pointer = Harbor.snap(side, view.placing, view.from, view.turn).get("pos", view.from)
		view.angle = _pointed(pos)
		pos = view.pointer
	elif view.laying == "line":
		pos = _lay_out(pos)
	if view.placing == "gate":
		_gate(pos)
	elif view.placing != "" and view.row.is_empty() and Buildings.spec(view.placing).has("site"):
		var snapped := Harbor.snap(side, view.placing, pos, view.angle)
		if snapped.has("error"):
			view.site_issue = snapped.error
			view.issue = snapped.error
			return
		view.pointer = snapped.pos
		view.angle = snapped.angle
	if view.aim in STRATEGIC:
		view.hint = LABEL[view.aim] if view.zero == Rules.IDLE else "Click the same place or press Enter to fire"
		view.site_issue = _strategic_issue(pos)
		view.issue = view.site_issue
		view.valid = not view.issue
	elif map_target():
		_point_at(pos, map_size)
	elif view.aim == "patrol":
		view.hint = "Choose the start of the patrol" if view.patrol == Rules.IDLE else "Choose the end of the patrol"
		view.issue = _patrol_issue(pos)
		view.valid = view.issue == ""
	elif _preview_orders:
		_preview_orders.plans = side.orders.plans.duplicate()
		if view.placing == "wall":
			_line(pos)
		view.site_issue = _mark_out(_preview_orders)
		view.issue = view.site_issue
		view.valid = view.issue == ""
		if _watching:
			view.hint = "Choose a place for a drone to watch"
		elif view.rallying:
			view.hint = "Choose a rally point for new units"
		elif view.placing == "":
			view.hint = "Choose a card or click a marked site to remove it"
	elif view.placing != "":
		if view.placing == "wall":
			view.site_issue = _line(pos)
		elif view.row:
			view.site_issue = _row()
		else:
			view.site_issue = side.problem(view.placing, view.pointer, view.angle, true)
		view.issue = view.site_issue
		view.valid = view.site_issue == ""
	else:
		var b := _hit(pos)
		view.hover = b.get("id", 0)
		var kind := _context(b, pos)
		if aiming():
			view.hint = LABEL.get(kind, "")
			if kind == "enter" and Terrain.coastal:
				if _eligible("enter").is_empty():
					view.hint = "Choose a Landing Craft"
				elif not b:
					view.hint = "Choose a Bunker or Landing Craft"
			elif kind == "rally" and game.find(_single()).has("dock") and Terrain.inside(pos) and not Terrain.water(pos):
				view.issue = "Choose open water"
				view.hint = view.issue
				return
		else:
			view.intent = kind
		view.valid = Terrain.inside(pos) and (not view.targeting or game.sees(pos))


func _patrol_issue(pos: Vector2) -> String:
	if not Terrain.inside(pos):
		return "Outside the map"
	return "Choose two different patrol points" if pos == view.patrol else ""


func click(pos: Vector2, repeat: bool, double := false, map_size := Vector2.ZERO) -> void:
	var aim: String = view.aim
	var strike: bool = view.targeting
	var rally: bool = view.rallying
	_prune()
	if aim != view.aim or strike != view.targeting or rally != view.rallying:
		return
	if aim in STRATEGIC:
		if not double or aim != "fire_silo":
			_designate(pos)
	elif map_target():
		_connect(pos, repeat, map_size)
	elif aim == "patrol":
		if not _report(_patrol_issue(pos)):
			return
		if view.patrol == Rules.IDLE:
			view.patrol = pos
		elif _report(_issue("patrol", pos)):
			disarm()
	elif _preview_orders:
		track(pos)
		if view.laying == "turn":
			view.turn = view.angle
		if _report(view.site_issue) and _report(_mark_out(side.orders)) and view.rallying:
			disarm()
		let_go()
	elif view.placing != "":
		track(pos)
		if view.laying == "turn":
			view.turn = view.angle
		var issue: String = view.site_issue
		if issue == "":
			if view.placing == "wall":
				issue = side.place_wall(pos if view.from == Rules.IDLE else view.from, pos)
			elif view.row:
				issue = side.place_line(view.placing, view.row.filter(func(p): return p not in view.blocked), view.angle)
			else:
				issue = side.place(view.placing, view.pointer, view.angle)
		let_go()
		if _report(issue) and not repeat:
			_selection(false, [side.buildings.back().id])
	elif aiming():
		var b := _hit(pos)
		if _report(_issue(_context(b, pos), pos, b)):
			disarm()
	else:
		_pick(pos, repeat, double)


func _sites(key: String) -> void:
	var first_issue := ""
	for id in view.sites.duplicate():
		if view.sites.size() > 1:
			var b: Dictionary = game.find(id)
			if b.owner != side.id or not b.ready:
				continue
			if key == "upgrade" and (b.raising or b.level == 3):
				continue
			if key == "switch" and id == side.hq or key == "repair" and b.hp >= b.max_hp:
				continue
		var issue := ""
		match key:
			"upgrade": issue = side.upgrade(id)
			"switch": issue = side.switch(id)
			"repair": issue = side.repair(id)
			"halt": issue = side.cancel(id)
			"sell": issue = side.sell(id)
			"leave": issue = side.leave(id)
		if first_issue == "":
			first_issue = issue
	_report(first_issue)
	_prune()


func _strike(console) -> void:
	disarm()
	if _report(side.strike_ready()):
		view.targeting = true
		return
	# The player can go straight to a new field even while it is being built.
	var field: int = console.producer("airfield")
	if not field:
		for b in side.buildings:
			if b.jobs.has("pads"):
				field = b.id
				break
	if field:
		_focus(field)
	else:
		cancel()
		console.show_card("airfield")


func action(key: String, console) -> bool:
	shelter_spent = false
	var cancel_strike: bool = key == "primary" and view.targeting
	_prune()
	if cancel_strike:
		disarm()
		return true
	_dismissal = null
	if key in ["prev", "next"] and view.placing != "":
		turn(1 if key == "next" else -1)
		return true
	var what := key.get_slice("/", 0)
	var arg := key.get_slice("/", 1) if "/" in key else ""
	if what == "hacker":
		console.look()
		_seat(side.hacker(arg.to_int()), console)
		return true
	if what == "dismiss":
		disarm()
	var confirming: bool = key == "cancel" and console.has_method("parting") and console.parting() != 0
	if console.act(key) or confirming:
		if what == "dismiss":
			_dismissal = weakref(console)
		if view.aim == "hack":
			disarm()
		return true
	match what:
		"scan", "protect", "fire_silo": _strategic(what)
		"shelter":
			if console.has_method("shelter"):
				var id: int = console.shelter(arg.to_int())
				if id:
					shelter_spent = _report(side.protect(id, console.place_of("missile/" + arg)))
		"ration":
			if _has_job("intercept"):
				_report(side.ration(_single(), not game.find(_single()).ration))
		"recruit":
			if _report(side.recruit(arg.to_int())):
				console.look()
				_seat(side.hackers.back(), console)
		"op": _operation(arg, console)
		"unhack": _report(side.unhack(arg.to_int()))
		"dismiss": _report(side.dismiss(arg.to_int()))
		"shut": _shut(arg.to_int())
		"wake":
			var b: Dictionary = game.find(arg.to_int())
			if b and not b.on:
				_report(side.switch(b.id))
		"defend":
			console.look()
			var spare: Dictionary = console.spare()
			if not spare:
				_report(console.defenseless())
			elif _report(side.hack(spare.id, "defend")) and spare.id == view.hack.get("hacker"):
				disarm()
		"research": _report(side.research(_single(), arg))
		"abandon": _report(side.abandon(_single()))
		"trade": _report(side.trade(_single(), arg))
		"auto": _automatic(key)
		"build": choose(arg)
		"train": _report(side.train(_single(), arg))
		"cancel_job": _report(side.untrain(_single()))
		"upgrade", "switch", "repair", "halt", "sell", "leave": _sites(key)
		"refit": _report(side.refit(_single()))
		"rebuild": _report(side.rebuild(arg.to_int()))
		"site", "pad": _focus(arg.to_int())
		"alert", "rival", "incoming", "silo", "missile":
			var pos: Vector2 = console.place_of(key)
			if pos != Rules.IDLE:
				camera.focus(pos)
			elif key == "incoming":
				_report("No attack announced")
		"works", "producer":
			var id: int = console.producer(arg)
			if id:
				_focus(id)
			else:
				console.show_card("factory" if arg == "" else arg)
		"tank":
			if side.vanguard:
				_focus(side.vanguard)
			else:
				message.emit("Vanguard is being replaced", false)
		"army":
			_selection(true, side.units.filter(func(u): return not u.inside).map(func(u): return u.id))
		"inspect": inspect()
		"mark":
			var arm: bool = view.aim != "mark"
			disarm()
			if not _can_mark():
				_report("Select jets or an Airfield first")
			elif arm:
				view.aim = "mark"
		"cancel":
			if map_target() or view.aim == "patrol":
				disarm()
			else:
				cancel()
		"rally":
			disarm()
			view.rallying = true
		"hold":
			disarm()
			_report(_issue("hold", Rules.IDLE))
		"land":
			disarm()
			if _eligible("home"):
				_report(_issue("home", Rules.IDLE))
			else:
				_report("Select aircraft first")
		"unload":
			disarm()
			_report(_unload_here())
		"guard", "enter", "mend", "capture", "patrol":
			if not _can_aim(key):
				var patrol := "Select aircraft or ships first" if Terrain.coastal else "Select aircraft first"
				message.emit(patrol if key == "patrol" else "Select units for this order first", true)
			else:
				var arm: bool = view.aim != key
				disarm()
				if arm:
					view.aim = key
		"primary":
			if game.phase == "prep":
				_report(side.declare_war())
			elif game.phase == "combat":
				_strike(console)
		_: return false
	return true
