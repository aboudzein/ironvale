extends RefCounted
## Right-side economy strip, city and defense catalogs, and a selected factory's production line.
const Industry = preload("res://game/industry.gd")
const Army = preload("res://game/army.gd")
const CITY := ["power", "refinery", "district", "factory"]
const CLASSES := ["scout", "tank", "siege"]
const ROW := 454.0
const HARVESTER_STATES := {
	"outbound": "TO ORE", "loading": "MINING", "returning": "RETURNING",
	"unloading": "UNLOADING", "idle": "IDLE", "blocked": "BLOCKED",
}


static func factory(h) -> bool:
	var i: int = h.view.selected
	return i >= 0 and i < h.game.buildings.size() and h.game.buildings[i].kind == "factory"


static func vehicle(h) -> bool:
	return h.view.army.size() == 1 and not h.view.tank_selected


## True until the city can field vehicles. Only softens the wave button.
static func settling(g) -> bool:
	if not g.no_rush or g.phase != "prep" or g.wave > 1 or not g.army.units.is_empty():
		return false
	return not g.buildings.any(func(b: Dictionary) -> bool: return b.sprite == "factory")


static func _economy(h, x: float) -> void:
	var g = h.game
	var plant = g.industry
	var free: int = plant.capacity(g.buildings) - plant.used(g.army)
	var region := Rect2(x,287,193,124)
	h.line(Vector2(x+6,341), Vector2(x+187,341), Color("333b3e"))
	h.label("ALLOY", x+8, 354, 14, h.MUTED)
	var metal := str(plant.alloy)
	h.label(metal, x+43, 353.5, h.fitted(metal,29,17), h.WHITE)
	var gain: float = x + 47 + h.DISPLAY.get_string_size(metal, HORIZONTAL_ALIGNMENT_LEFT, -1, h.fitted(metal,29,17)).x
	h.label("+%d" % plant.output(g.buildings), gain, 354, 14, h.GREEN)
	h.label("CREW", x+104, 354, 14, h.MUTED)
	var crew := "%d / %d" % [plant.used(g.army), plant.capacity(g.buildings)]
	h.label(crew, x+136, 353.5, h.fitted(crew,51,17), h.WHITE if free > 0 else h.RED)
	# The payout strip is the way in to the full ledger.
	var hover: bool = region.has_point(h.pointer) and h.menu == ""
	var strip := Rect2(x+3,367,187,41)
	h.plate(strip, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW)
	var seconds := ceili((1.0 - plant.cycle_progress()) * Industry.CYCLE_SECONDS)
	var income := "+%d" % g.income()
	var px: int = h.fitted(income, 54, 21)
	h.label(income, x+10, 377, px, h.GREEN)
	h.label("/ %ds" % Industry.CYCLE_SECONDS, x+15+h.DISPLAY.get_string_size(income, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 378, 15, h.MUTED)
	h.label("Next in %ds" % seconds, x+10, 394, 13, h.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.line(Vector2(x+98,372), Vector2(x+98,400), Color(0,0,0,0.45))
	h.label("LEDGER", x+106, 386, 17, h.GOLD if hover else h.WHITE)
	h.keycap(Rect2(x+161,376,20,20), "C")
	h.meter(Rect2(x+5,403,183,3), plant.cycle_progress(), h.GREEN)
	h.area(region, "economy")


static func draw(h, x: float) -> void:
	var g = h.game
	_economy(h, x)
	var massed: bool = not h.view.army.is_empty()
	h.tab("army", Rect2(x+197,363,89,48), "", massed)
	h.label("ARMY", x+206,376,14,h.MUTED)
	h.label(str(g.army.units.size()), x+206,395,22,h.WHITE)
	h.keycap(Rect2(x+258,378,20,20), "G", massed)

	var producing := factory(h)
	var building := not producing and not vehicle(h)
	var multi: bool = h.kinds.size() > 8 and h.page > 0 and building
	h.tab("city",Rect2(x,418,69,30),"CITY",h.page == 0 and building)
	h.tab("defense",Rect2(x+73,418,91,30),"DEFENSE",h.page > 0 and building)
	if multi:
		h.button("prev",Rect2(x+168,418,32,30),"<")
		h.label("%d/%d" % [h.page, h.page_count()-1],x+200,433,17,h.MUTED,54,HORIZONTAL_ALIGNMENT_CENTER)
		h.button("next",Rect2(x+254,418,32,30),">")
	else:
		h.tab("works",Rect2(x+168,418,118,30),"WORKS   [B]",producing)
	if producing:
		_production(h, x, g.buildings[h.view.selected])
	elif vehicle(h):
		_vehicle(h, x, g.army.get_unit(h.view.army[0]))
	else:
		var bottom: float = h.size.y - 223
		var site: int = h.view.selected
		if site >= 0 and site < g.buildings.size() and g.buildings[site].sprite == "refinery":
			bottom -= 64
			_harvester(h, x, bottom, g.hauling.trucks[g.buildings[site].pos])
		var height := (bottom - ROW) * 0.5
		for i in mini(4, h.kinds.size() - h.page * 4):
			var p := Vector2(x + (i%2)*146, ROW + floori(i/2.0)*height)
			h._card(Rect2(p, Vector2(140,height-6)), i, h.kinds[h.page*4+i])


static func _harvester(h, x: float, y: float, truck: Dictionary) -> void:
	var paused: bool = truck.state in ["blocked", "idle"]
	var tint: Color = h.RED if paused else h.CYAN
	h.well(Rect2(x,y,286,59))
	h.label("HARVESTER", x+9, y+14, 18, h.WHITE)
	h.label(HARVESTER_STATES[truck.state], x+98, y+14, 17, tint)
	h.label("CARGO  %d%%" % roundi(truck.cargo * 100), x+185, y+14, 16, h.GOLD, 92, HORIZONTAL_ALIGNMENT_RIGHT)
	h.meter(Rect2(x+9,y+27,268,5), truck.cargo, h.GOLD)
	if paused:
		var hint := "Scout for ore to start mining" if truck.state == "idle" else "Clear a route between ore and refinery"
		if h.Terrain.ORE.is_empty():
			hint = "No ore deposits on this map"
		h.label(hint, x+9, y+45, 15, h.MUTED, 268, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	else:
		var load_value: Dictionary = h.game.hauling.reward(truck.level)
		var receipt := "%d CREDITS + %d ALLOY / LOAD" % [load_value.credits, load_value.alloy]
		h.label(receipt, x+9, y+45, h.fitted(receipt,164,16), h.GREEN, 164)
		var total := "%d DELIVERED" % truck.deliveries
		h.label(total, x+181, y+45, h.fitted(total,96,16,11), h.MUTED, 96, HORIZONTAL_ALIGNMENT_RIGHT)


## A single vehicle occupies the catalog and selection strip. The tabs above
## still switch directly to construction or factory orders.
static func _vehicle(h, x: float, unit: Dictionary) -> void:
	var bottom: float = h.size.y - 159
	var frame := Rect2(x, ROW, 286, bottom - ROW)
	h.plate(frame, h.STEEL, h.STEEL_LOW)
	h.label(unit.kind.to_upper(), x+10, ROW+17, 23)
	h.keycap(Rect2(x+77,ROW+7,44,22), "MK %d" % unit.level, true)
	var status := "REFITTING" if unit.refitting else ("MOVING" if unit.moving else "READY")
	h.label(status, x+126, ROW+17, 16, h.CYAN if unit.refitting or unit.moving else h.GREEN, 113, HORIZONTAL_ALIGNMENT_RIGHT)
	h.button("cancel", Rect2(x+250,ROW+5,30,25), "×", false, 21)

	var stage := Rect2(x+6, ROW+36, 274, bottom - ROW - 176)
	h.well(stage)
	h.glow(stage.grow(-2), Color(0.77,0.88,0.96,0.35))
	var art := stage.grow(-3)
	var texture: Texture2D = h._portraits.get_vehicle(unit.kind, unit.level)
	h.artwork(texture, Rect2(art.position+Vector2(2,3), art.size), Color(0,0,0,0.6))
	h.artwork(texture, art)
	var full: bool = unit.level >= Army.MAX_LEVEL
	var next := Army.stats(unit.kind, unit.level + 1) if not full else {}
	var stats := [["damage","DAMAGE"], ["range","RANGE"], ["speed","SPEED"]]
	for i in stats.size():
		var at: float = x + 7 + i * 91
		var key: String = stats[i][0]
		var current := roundi(unit[key])
		var delta := roundi(next[key]) - current if not full else 0
		if i > 0:
			h.line(Vector2(at,bottom-132), Vector2(at,bottom-95), h.INK)
		h.label(stats[i][1], at, bottom-126, 14, h.MUTED, 91, HORIZONTAL_ALIGNMENT_CENTER)
		if delta > 0:
			h.label(str(current), at, bottom-106, 21, h.WHITE, 46, HORIZONTAL_ALIGNMENT_RIGHT)
			h.label("+%d" % delta, at+51, bottom-106, 16, h.GREEN)
		else:
			h.label(str(current), at, bottom-106, 21, h.WHITE, 91, HORIZONTAL_ALIGNMENT_CENTER)

	var cost: Dictionary = h.game.refit_cost(unit.id)
	var issue: String = h.game.refit_problem(unit.id)
	var caption := "UPGRADE TO MK %d   [U]" % (unit.level + 1)
	h.well(Rect2(x+6, bottom-86, 274, 33))
	if unit.refitting:
		var left: float = (1.0 - unit.refit_progress) * cost.seconds
		h.label("FITTING MK %d" % (unit.level + 1), x+15, bottom-75, 15, h.CYAN)
		h.label("%.1f s" % left, x+187, bottom-75, 15, h.WHITE, 84, HORIZONTAL_ALIGNMENT_RIGHT)
		h.meter(Rect2(x+15,bottom-63,256,5), unit.refit_progress, h.CYAN)
		caption = "UPGRADING   %d%%" % floori(unit.refit_progress * 100)
	elif full:
		h.label("Right-click to move", x, bottom-70, 16, h.MUTED, 286, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
		caption = "MAXIMUM TIER"
	else:
		h.bullion(Vector2(x+23,bottom-69), 0.52)
		h.label(str(cost.credits), x+38, bottom-70, 19, h.GOLD if h.game.credits >= cost.credits else h.RED)
		h.label("%d alloy" % cost.alloy, x+95, bottom-70, 16, h.WHITE if h.game.industry.alloy >= cost.alloy else h.RED, 96, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
		h.label("%d s" % cost.seconds, x+199, bottom-70, 16, h.MUTED, 67, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)
	h.button("refit", Rect2(x+6,bottom-47,169,41), caption, issue.is_empty(), 17, unit.refitting or full)
	h.inspect_button(Rect2(x+180,bottom-47,100,41))


static func assembly_stage(progress: float) -> String:
	if progress < 0.25:
		return "CHASSIS"
	if progress < 0.55:
		return "HULL"
	if progress < 0.8:
		return "TURRET"
	if progress < 0.96:
		return "FINISHING"
	return "ROLLOUT"


static func _production(h, x: float, b: Dictionary) -> void:
	var plant = h.game.industry
	var queue: Array = plant.queue_for(b.pos)
	var slot: float = (h.size.y - 223 - ROW - 54) / 3
	for i in CLASSES.size():
		var kind: String = CLASSES[i]
		var spec: Dictionary = Industry.UNITS[kind]
		var y: float = ROW + i * slot
		var r := Rect2(x,y,286,slot-4)
		var mid := r.get_center().y
		var lock: bool = b.level < spec.level
		var hover: bool = r.has_point(h.pointer) and h.menu == ""
		if lock:
			h.box(r, Color("1a1f21"), Color("343b3e"), 3)
		else:
			h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, Color("b9c0c0") if hover else Color("0a0d0e"))
			h.glow(Rect2(x+2,y+1,84,slot-6), Color(0.86,0.92,0.95,0.2))
		h.artwork(h._portraits.get_icon("unit/"+kind),Rect2(x+16,y+2,68,slot-8),Color("7b8182") if lock else Color.WHITE)
		h.keycap(Rect2(x+5,y+5,17,17), str(i+1))
		h.label(spec.name.to_upper(),x+92,mid-10,20,h.MUTED if lock else h.WHITE)
		if lock:
			h.label("REQUIRES LV %d" % spec.level,x+150,mid-10,16,h.GOLD,126,HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			var cost := str(spec.cost)
			var cost_w: float = h.DISPLAY.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			h.bullion(Vector2(x+265-cost_w,mid-9),0.46)
			h.label(cost,x+276-cost_w,mid-10,19,h.GOLD if h.game.credits >= spec.cost else h.RED)
		# Red marks the resource that is holding an order back.
		var free: int = plant.capacity(h.game.buildings) - plant.used(h.game.army)
		var quiet: Color = Color("7c8485") if lock else h.WHITE
		var parts := [
			["%d alloy" % spec.alloy, h.RED if plant.alloy < spec.alloy and not lock else quiet, 92],
			["%d crew" % spec.crew, h.RED if free < spec.crew and not lock else quiet, 157],
			["%.1f s" % Industry.duration(kind,b.level), quiet if lock else h.MUTED, 218],
		]
		for part in parts:
			h.label(part[0],x+part[2],mid+11,15,part[1],58,HORIZONTAL_ALIGNMENT_RIGHT if part[2] == 218 else HORIZONTAL_ALIGNMENT_LEFT,h.BODY)
		h.area(r,"train/"+kind)
	var line: float = h.size.y-277
	h.well(Rect2(x,line,286,48))
	# Five slots mirror the real queue limit, so a full line reads at a glance.
	for i in Industry.MAX_QUEUE:
		var cell := Rect2(x+7+i*35,line+19,33,20)
		h.box(cell, Color("2b3336") if i < queue.size() else Color("181d1f"), h.CYAN if i == 0 and not queue.is_empty() else Color("343b3e"), 2)
		if i < queue.size():
			h.artwork(h._portraits.get_icon("unit/"+queue[i]),cell.grow(-1))
	if queue.is_empty():
		h.label("QUEUE EMPTY",x+8,line+10,15,h.MUTED)
		h.label("Pick a vehicle",x+186,line+24,13,h.MUTED,94,HORIZONTAL_ALIGNMENT_CENTER,h.BODY)
		return
	var blocked: bool = plant.blocked(b.pos)
	var tint: Color = h.RED if blocked else h.CYAN
	var progress: float = plant.progress(b.pos)
	var stage := "EXIT BLOCKED" if blocked else assembly_stage(progress)
	var caption := "%s   /   %s" % [queue[0].to_upper(), stage]
	h.label(caption,x+8,line+10,h.fitted(caption,171 if blocked else 125,16),tint)
	if not blocked:
		h.label("%.1f s" % plant.seconds_left(b),x+134,line+10,15,h.WHITE,45,HORIZONTAL_ALIGNMENT_RIGHT)
	h.meter(Rect2(x+8,line+42,171,3),progress,tint)
	h.label("%d / %d QUEUED" % [queue.size(),Industry.MAX_QUEUE],x+190,line+10,14,h.MUTED,90,HORIZONTAL_ALIGNMENT_CENTER)
	h.button("cancel_job",Rect2(x+190,line+18,90,27),"UNDO LAST",false,15)


static func tooltip(h, key: String, x: float) -> bool:
	var title := ""
	var stats := ""
	var note := ""
	var g = h.game
	if key == "refit" and vehicle(h):
		var unit: Dictionary = g.army.get_unit(h.view.army[0])
		var cost: Dictionary = g.refit_cost(unit.id)
		title = "%s    /    MK %d UPGRADE" % [unit.kind.to_upper(), unit.level+1]
		stats = "%d CREDITS     /     %d ALLOY     /     %d s" % [cost.credits,cost.alloy,cost.seconds]
		note = g.refit_problem(unit.id)
		if note.is_empty():
			note = "The green numbers show gains in damage and range. The vehicle stops moving and firing during the refit."
	elif key.begins_with("train/") and factory(h):
		var kind := key.trim_prefix("train/")
		var unit: Dictionary = Industry.UNITS[kind]
		var arms: Dictionary = Army.TYPES[kind]
		title = "TRAIN %s" % unit.name.to_upper()
		stats = "%d DAMAGE     /     %d RANGE     /     %d SPEED" % [arms.damage, arms.range, arms.speed]
		note = g.industry.can_enqueue(h.view.selected,kind,g.credits,g.buildings,g.army)
		if note.is_empty():
			note = {"scout": "Fast reconnaissance with the longest sight range.", "tank": "A mobile gun for protecting vulnerable approaches.", "siege": "Slow, long-range guns inflict splash damage on columns."}[kind]
	elif key == "upgrade" and h.view.selected >= 0 and h.view.selected < g.buildings.size():
		var b: Dictionary = g.buildings[h.view.selected]
		if b.level >= 3:
			return false
		title = "%s    /    LEVEL %d" % [g.catalog[b.kind].name.to_upper(), b.level+1]
		var next := b.duplicate()
		next.level += 1
		next.stats = g.stats(b.kind,next.level)
		stats = "%d CREDITS     /     %+d POWER DRAW" % [g.upgrade_cost(h.view.selected),next.stats.power-b.stats.power]
		match b.sprite:
			"district", "hq":
				note = "Crew capacity %d → %d. Income %d → %d credits per cycle." % [Industry.crew_for(b), Industry.crew_for(next), Industry.credits_for(b), Industry.credits_for(next)]
				if b.kind == "hq":
					note += " Vanguard gains 15 damage."
			"refinery":
				var haul: Dictionary = g.hauling.reward(next.level)
				note = "New output every %d s is %d credits and %d alloy. Each delivery adds %d credits and %d alloy." % [Industry.CYCLE_SECONDS, Industry.credits_for(next), Industry.alloy_for(next), haul.credits, haul.alloy]
			"factory":
				note = "Unlock %s. Production speed rises from %d%% to %d%%. Current orders keep their progress." % ["tanks" if b.level == 1 else "siege vehicles", 100*Industry.speed(b.level), 100*Industry.speed(next.level)]
			"shield":
				note = "Charges %d → %d. Coverage %d → %d. " % [b.stats.shield, next.stats.shield, b.stats.range, next.stats.range]
				note += "Restores one charge every 30 seconds." if g.factions else "Recharges between waves."
			"radar":
				note = "Detection range %d → %d. Contacts guide mortar fire through fog." % [b.stats.range, next.stats.range]
			"power":
				note = "Grid capacity rises from %d to %d." % [-b.stats.power,-next.stats.power]
			_:
				note = "Damage %d → %d. Range %d → %d." % [b.stats.damage,next.stats.damage,b.stats.range,next.stats.range]
	else:
		return false
	h.card_tip(x, title, stats, note)
	return true
