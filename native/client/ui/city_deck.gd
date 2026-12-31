extends RefCounted
## Right-side economy strip, city and defense catalogs, and a selected factory's production line.
const Industry = preload("res://game/industry.gd")
const Army = preload("res://game/army.gd")
const CITY := ["power", "refinery", "district", "factory"]
const CLASSES := ["scout", "tank", "siege"]
const ROW := 454.0


static func factory(h) -> bool:
	var i: int = h.view.selected
	return i >= 0 and i < h.game.buildings.size() and h.game.buildings[i].kind == "factory"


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
	var multi: bool = h.kinds.size() > 8 and h.page > 0 and not producing
	h.tab("city",Rect2(x,418,69,30),"CITY",h.page == 0 and not producing)
	h.tab("defense",Rect2(x+73,418,91,30),"DEFENSE",h.page > 0 and not producing)
	if multi:
		h.button("prev",Rect2(x+168,418,32,30),"<")
		h.label("%d/%d" % [h.page, h.page_count()-1],x+200,433,17,h.MUTED,54,HORIZONTAL_ALIGNMENT_CENTER)
		h.button("next",Rect2(x+254,418,32,30),">")
	else:
		h.tab("works",Rect2(x+168,418,118,30),"WORKS   [B]",producing)
	if producing:
		_production(h, x, g.buildings[h.view.selected])
	else:
		var height: float = (h.size.y - 223 - ROW) * 0.5
		for i in mini(4, h.kinds.size() - h.page * 4):
			var p := Vector2(x + (i%2)*146, ROW + floori(i/2.0)*height)
			h._card(Rect2(p, Vector2(140,height-6)), i, h.kinds[h.page*4+i])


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
	h.label("EXIT BLOCKED" if blocked else queue[0].to_upper(),x+8,line+10,16,tint)
	if not blocked:
		h.label("%.1f s" % plant.seconds_left(b),x+68,line+10,16,h.WHITE,56,HORIZONTAL_ALIGNMENT_RIGHT)
	h.label("%d / %d" % [queue.size(),Industry.MAX_QUEUE],x+130,line+10,15,h.MUTED,50,HORIZONTAL_ALIGNMENT_RIGHT)
	h.meter(Rect2(x+8,line+42,171,3),plant.progress(b.pos),tint)
	h.button("cancel_job",Rect2(x+190,line+5,90,38),"UNDO LAST",false,16)


static func tooltip(h, key: String, x: float) -> bool:
	var title := ""
	var stats := ""
	var note := ""
	var g = h.game
	if key.begins_with("train/") and factory(h):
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
		match b.kind:
			"district", "hq":
				note = "Crew capacity %d → %d. Income %d → %d credits per cycle." % [Industry.crew_for(b), Industry.crew_for(next), Industry.credits_for(b), Industry.credits_for(next)]
				if b.kind == "hq":
					note += " Vanguard gains 15 damage."
			"refinery":
				note = "Each cycle yields %d → %d credits and %d → %d alloy." % [Industry.credits_for(b),Industry.credits_for(next),Industry.alloy_for(b),Industry.alloy_for(next)]
			"factory":
				note = "Unlock %s. Production speed rises from %d%% to %d%%. Current orders keep their progress." % ["tanks" if b.level == 1 else "siege vehicles", 100*Industry.speed(b.level), 100*Industry.speed(next.level)]
			"power":
				note = "Grid capacity rises from %d to %d." % [-b.stats.power,-next.stats.power]
			_:
				note = "Damage %d → %d. Range %d → %d." % [b.stats.damage,next.stats.damage,b.stats.range,next.stats.range]
	else:
		return false
	h.card_tip(x, title, stats, note)
	return true
