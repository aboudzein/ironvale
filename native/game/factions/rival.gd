extends RefCounted
## The rival owns one operating base and one paid production line. Its field
## commander may take completed vehicles from stock in order of completion.
const Base = preload("res://game/factions/rival_base.gd")
const Industry = preload("res://game/industry.gd")
const LAUNCH_BUFFER := Base.LAUNCH_BUFFER
const MAX_STOCK := 6
# Limit stores so a long peace cannot fund unlimited replacements after
# the refinery is destroyed. The next purchase waits for both resources.
const CREDIT_LIMIT := 640
const ALLOY_LIMIT := 20
const PLAN := ["scout", "tank", "scout", "siege", "tank"]
var sites: Array[Dictionary] = []
var launch := Vector2.ZERO
var escort := Vector2.ZERO
var credits := 0
var alloy := 0
var stock: Array[String] = []
var producing := ""
var produced := 0
var _cycle := 0
var _work := 0


func setup(buildings: Array) -> bool:
	if buildings.is_empty() or not buildings[0] is Dictionary or not buildings[0].get("pos") is Vector2:
		return false
	var base := Base.locate(buildings[0].pos)
	if base.is_empty() or not Base.fits(base.sites, base.launch, buildings):
		return false
	sites = base.sites
	launch = base.launch
	escort = base.escort
	credits = 540
	alloy = 18
	stock.clear()
	producing = ""
	produced = 0
	_cycle = 0
	_work = 0
	return true


func damage(id: String, amount: int) -> void:
	if amount <= 0:
		return
	for site in sites:
		if site.id != id:
			continue
		site.hp = maxi(0, site.hp - amount)
		if site.hp == 0 and id == "factory":
			# Work on the line is lost. Already deployed or parked armor survives.
			producing = ""
			_work = 0
		return


# A repair must never consume the alloy being saved for an expensive order.
# Work may divert resources only while a vehicle is paid for or storage is full.
func repair() -> void:
	var hq := sites[0]
	if hq.hp <= 0 or hq.hp >= hq.max_hp or sites[1].hp == 0:
		return
	if producing.is_empty() and stock.size() < MAX_STOCK:
		return
	if credits >= 10 and alloy >= 1:
		credits -= 10
		alloy -= 1
		hq.hp = mini(hq.max_hp, hq.hp + 45)


func progress() -> float:
	return 0.0 if producing.is_empty() else float(_work) / Industry._required(producing)


func kind_for_id(id: int) -> String:
	return PLAN[(id - 1) % PLAN.size()] if id > 0 else ""


func step() -> void:
	if sites[0].hp == 0:
		return
	_cycle += 1
	if _cycle == Industry.CYCLE_TICKS:
		_cycle = 0
		var refinery := sites[2]
		if refinery.hp > 0:
			credits = mini(CREDIT_LIMIT, credits + Industry.credits_for(refinery))
			alloy = mini(ALLOY_LIMIT, alloy + Industry.alloy_for(refinery))
	var factory := sites[1]
	if factory.hp == 0 or stock.size() == MAX_STOCK:
		return
	if producing.is_empty():
		var kind := kind_for_id(produced + 1)
		var spec: Dictionary = Industry.UNITS[kind]
		if credits < spec.cost or alloy < spec.alloy:
			return
		credits -= spec.cost
		alloy -= spec.alloy
		producing = kind
	_work += Industry.WORK_PER_TICK[factory.level - 1]
	if _work >= Industry._required(producing):
		stock.append(producing)
		produced += 1
		producing = ""
		_work = 0


func snapshot() -> Dictionary:
	var hp := {}
	for site in sites:
		hp[site.id] = site.hp
	return {
		"hp": hp, "credits": credits, "alloy": alloy, "cycle": _cycle,
		"stock": stock.duplicate(), "produced": produced, "producing": producing, "work": _work,
	}


static func _bounded(value: Variant, limit: int) -> bool:
	return value is int and value >= 0 and value <= limit


# Call setup on the original map first. Only mutable state is loaded. Stored
# data cannot supply positions, weapon statistics, production costs or rates.
func restore(data: Variant) -> bool:
	if sites.is_empty() or not data is Dictionary or not data.get("hp") is Dictionary:
		return false
	if data.hp.size() != sites.size():
		return false
	for site in sites:
		if not _bounded(data.hp.get(site.id), site.max_hp):
			return false
	if not _bounded(data.get("credits"), CREDIT_LIMIT) or not _bounded(data.get("alloy"), ALLOY_LIMIT):
		return false
	if not _bounded(data.get("cycle"), Industry.CYCLE_TICKS - 1) or not _bounded(data.get("produced"), 2147483647):
		return false
	if not data.get("stock") is Array or data.stock.size() > mini(MAX_STOCK, data.produced):
		return false
	var first: int = data.produced - data.stock.size()
	for i in data.stock.size():
		if not data.stock[i] is String or data.stock[i] != kind_for_id(first + i + 1):
			return false
	if not data.get("producing") is String or not data.get("work") is int:
		return false
	if data.producing.is_empty():
		if data.work != 0:
			return false
	else:
		if data.hp.factory == 0 or data.stock.size() == MAX_STOCK or data.producing != kind_for_id(data.produced + 1):
			return false
		var rate: int = Industry.WORK_PER_TICK[sites[1].level - 1]
		if data.work <= 0 or data.work >= Industry._required(data.producing) or data.work % rate != 0:
			return false
	for site in sites:
		site.hp = data.hp[site.id]
	credits = data.credits
	alloy = data.alloy
	_cycle = data.cycle
	produced = data.produced
	stock.assign(data.stock)
	producing = data.producing
	_work = data.work
	return true
