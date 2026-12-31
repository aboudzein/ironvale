extends RefCounted
## Modal pages share the same hit regions as the battlefield toolbar.
const Standing = preload("res://client/ui/standing_panel.gd")
const Ledger = preload("res://client/ui/ledger.gd")
const PAGE_SIZE := 3
const SELECT_HINT := "Left-drag a box to select vehicles or buildings. Vehicles take priority. Shift-drag adds to the group. Shift-click toggles one member."
const CONFIRMATIONS := {
	"restart": ["RESTART MISSION?", "Your current base will be lost. Enabled extensions will apply to the new skirmish.", "new", "RESTART"],
	"overwrite": ["REPLACE SAVED CITY?", "Saving this city will replace the city in your only save slot. You cannot undo this.", "overwrite_ok", "REPLACE SAVE"],
	"restore": ["LOAD SAVED CITY?", "Return to your saved No Rush city. You will lose unsaved progress in the current skirmish.", "restore_ok", "LOAD CITY"],
}


static func draw(h) -> void:
	var screen := Rect2(Vector2.ZERO, h.size)
	h.draw_rect(screen, Color("030a11ad"))
	h.area(screen, "block")
	match h.menu:
		"directives": Standing.draw(h)
		"economy": Ledger.draw(h)
		"extensions": _extensions(h)
		"help":
			if h.game.no_rush:
				_city_manual(h)
			else:
				_classic_manual(h)
		"pause": _pause(h)
		"restart", "overwrite", "restore": _confirm(h, CONFIRMATIONS[h.menu])
		"won", "lost": _results(h)


static func _panel(h, size: Vector2) -> Vector2:
	var p: Vector2 = (h.size - size) / 2
	h.panel(Rect2(p, size))
	var mode := "NO RUSH" if h.game.no_rush else "CLASSIC"
	h.label("%s     /     %s     /     WAVE %02d" % [h.map_title(255,18), mode, h.game.wave], p.x+32, p.y+36, 18, h.GOLD)
	return p


static func _pause(h) -> void:
	var p := _panel(h, Vector2(590, 586))
	h.label("GAME PAUSED", p.x+32, p.y+86, 44)
	h.button("back", Rect2(p+Vector2(32,128), Vector2(526,56)), "RESUME", true, 24)
	var can_save: bool = h.game.no_rush and h.game.phase == "prep"
	var note := "Ready to load" if h.has_save else "Empty"
	if not h.game.no_rush:
		note = "Saving is available in No Rush"
	elif h.game.phase != "prep":
		note = "Save between waves"
	h.box(Rect2(p+Vector2(32,202), Vector2(526,112)), h.INK, h.EDGE, 5)
	h.label("1 MANUAL SLOT", p.x+46, p.y+226, 17, h.CYAN)
	h.label(note, p.x+171, p.y+226, 17, h.MUTED, 371, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)
	h.button("save", Rect2(p+Vector2(46,251), Vector2(244,48)), "SAVE CITY", false, 20, not can_save)
	h.button("load", Rect2(p+Vector2(300,251), Vector2(244,48)), "LOAD CITY", false, 20, not h.has_save)
	var half := Vector2(257,48)
	h.button("help", Rect2(p+Vector2(32,335), half if h.game.no_rush else Vector2(526,48)), "FIELD MANUAL")
	if h.game.no_rush:
		h.button("economy", Rect2(p+Vector2(301,335), half), "CITY LEDGER")
	h.button("extensions", Rect2(p+Vector2(32,395), half), "EXTENSIONS")
	h.button("survey", Rect2(p+Vector2(301,395), half), "NEW SKIRMISH")
	h.button("restart", Rect2(p+Vector2(32,455), half), "RESTART MISSION")
	h.button("quit", Rect2(p+Vector2(301,455), half), "QUIT TO DESKTOP")
	h.label("Godot Engine   •   godotengine.org/license", p.x+32, p.y+546, 16, h.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)


static func _confirm(h, request: Array) -> void:
	var p := _panel(h, Vector2(566, 309))
	h.label(request[0], p.x+32, p.y+88, 43)
	h.paragraph(request[1], p.x+32, p.y+128, 502, 3)
	h.button("back", Rect2(p+Vector2(32,219), Vector2(219,57)), "CANCEL")
	h.button(request[2], Rect2(p+Vector2(264,219), Vector2(270,57)), request[3], true, 23)


static func _results(h) -> void:
	var p := _panel(h, Vector2(566, 309))
	var won: bool = h.menu == "won"
	h.label("VALLEY SECURED" if won else "BASE OVERRUN", p.x+32, p.y+90, 45, h.GREEN if won else h.RED)
	h.label("%d vehicles destroyed    •    %d / 20 HP remaining" % [h.game.kills,h.game.hp], p.x+32, p.y+151, 21, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.button("extensions", Rect2(p+Vector2(32,217), Vector2(219,58)), "EXTENSIONS")
	h.button("new", Rect2(p+Vector2(264,217), Vector2(270,58)), "PLAY AGAIN", true, 23)


static func _city_manual(h) -> void:
	var p: Vector2 = h.size / 2 - Vector2(470, 412)
	h.panel(Rect2(p, Vector2(940,824)))
	h.label("NO RUSH    /    FIELD MANUAL", p.x+32, p.y+36, 20, h.GOLD)
	h.label("Build until you’re ready", p.x+32, p.y+82, 40)
	h.paragraph(SELECT_HINT, p.x+32, p.y+108, 876, 2, h.WHITE, 18)
	var topics := [
		["CITY INCOME", "Earn credits and alloy every 10 seconds. C opens the ledger. F changes speed even between waves."],
		["CAMERA", "WASD, middle-drag or Alt-drag to pan. Scroll to zoom. Q/R rotate. I inspects a selection or returns. Home resets."],
		["PLANNING", "L marks future sites. Choose a card, then click explored land. Housing adds crew. Refineries earn more near ore."],
		["SCOUTING", "Press T for Vanguard. Right-click to explore. Collect supply crates and capture gold flags for permanent vision."],
		["VEHICLE WORKS", "B cycles through factories. Train scouts at level 1. Press U to upgrade buildings. Level 2 adds tanks, level 3 siege."],
		["ARMY ORDERS", "Right-click to move the group. G selects all trained vehicles. U refits one vehicle or upgrades a building group."],
		["DEFENSE", "Press Space to start each wave. During combat, press Space and click a target for one airstrike per wave."],
		["STANDING ORDERS", "O sets budgets, rally points, army and upgrade targets. Save between waves with P. N opens New Skirmish."],
	]
	for i in topics.size():
		var a := p + Vector2(32 + (i%2)*450, 170 + floori(i/2.0)*121)
		h.line(a, a + Vector2(426,0), h.EDGE)
		h.label(topics[i][0], a.x, a.y+22, 20, h.CYAN)
		h.paragraph(topics[i][1], a.x, a.y+40, 425, 3, h.WHITE, 18)
	var tip: String = h.field_tips[(h.game.wave-1) % h.field_tips.size()] if h.field_tips.size() else "Select any building to upgrade it. Hold Shift to place several of the same type."
	h.paragraph(tip, p.x+32, p.y+670, 876, 2, h.GOLD, 18)
	h.button("back", Rect2(p+Vector2(32,741), Vector2(876,51)), "BACK", true, 22)


static func _classic_manual(h) -> void:
	var p: Vector2 = h.size/2 - Vector2(392,399)
	h.panel(Rect2(p, Vector2(784,798)))
	h.label("%s    /    FIELD MANUAL" % h.map_title(445,20), p.x+32, p.y+38, 20, h.GOLD)
	h.label("Hold the valley for 12 waves", p.x+32, p.y+86, 40)
	h.paragraph(SELECT_HINT, p.x+32, p.y+120, 720, 2, h.WHITE, 18)
	var rows := [
		["CAMERA", "WASD, middle-drag or Alt-drag to pan. Scroll or pinch to zoom. Q/R rotate. I inspects one selection. Home resets. N picks a new site."],
		["SCOUT", "Press T to select Vanguard. Right-click the ground or radar to scout the dark shroud. Click a supply crate to collect 100 credits."],
		["LOOKOUTS", "Approach a gold flag to capture a lookout and keep the area in sight. Enemy units disappear in fog, but scouted land stays mapped."],
		["BUILD", "Choose a card or press 1–6. Place on clear, explored ground. Hold Shift to repeat. Press U to upgrade selected buildings."],
		["EXPAND", "Refineries near gold ore earn 55 extra credits per wave. Add power plants to expand. Upgrading HQ strengthens Vanguard."],
		["DEFEND", "Space starts a wave or arms one airstrike per wave. Click the ground to strike. F changes combat speed. Esc cancels or pauses."],
	]
	for i in rows.size():
		var y: float = p.y + 206 + i * 73
		h.label(rows[i][0], p.x+32, y, 21, h.CYAN)
		h.paragraph(rows[i][1], p.x+170, y-13, 580, 3, h.WHITE, 18)
	var tip: String = h.field_tips[(h.game.wave-1) % h.field_tips.size()] if h.field_tips.size() else "Use E to manage community extensions. F11 toggles fullscreen."
	h.paragraph(tip, p.x+32, p.y+636, 720, 3, h.GOLD, 18)
	h.button("back", Rect2(p+Vector2(32,719), Vector2(720,51)), "BACK", true, 22)


static func _extensions(h) -> void:
	var p: Vector2 = h.size/2-Vector2(422,347)
	h.panel(Rect2(p,Vector2(844,694)))
	h.label("FIELD COMMAND   /   CONTENT PACKS",p.x+32,p.y+35,17,h.CYAN)
	h.label("EXTENSIONS",p.x+32,p.y+78,44)
	h.button("back",Rect2(p+Vector2(764,30),Vector2(46,46)),"×",false,28)
	h.paragraph("Drop a folder containing extension.json into the extensions folder, then rescan. Changes are saved for the next skirmish.",p.x+32,p.y+115,770,2,h.MUTED,19)
	var entries: Array = h.extensions.packs.duplicate()
	for error in h.extensions.errors:
		entries.append({"error":error})
	var pages := maxi(1,ceili(entries.size()/float(PAGE_SIZE)))
	h.pack_page = clampi(h.pack_page,0,pages-1)
	var first: int = h.pack_page*PAGE_SIZE
	if entries.is_empty():
		h.label("No packs installed. The core mission is ready.",p.x+32,p.y+220,22,h.MUTED)
	for i in range(first,mini(first+PAGE_SIZE,entries.size())):
		var entry: Dictionary = entries[i]
		var a := p+Vector2(32,184+(i-first)*107)
		h.box(Rect2(a,Vector2(780,98)),h.INK,h.EDGE,4)
		if entry.has("error"):
			h.label("SKIPPED",a.x+17,a.y+24,19,h.RED)
			h.paragraph(str(entry.error),a.x+17,a.y+46,740,2,h.MUTED,17)
			continue
		h.label(entry.name,a.x+17,a.y+25,25,h.WHITE,405)
		h.label("%s   /   v%s" % [entry.origin.to_upper(),entry.version],a.x+399,a.y+25,16,h.MUTED,212,HORIZONTAL_ALIGNMENT_RIGHT)
		h.paragraph(entry.description,a.x+17,a.y+43,605,2,h.MUTED,17)
		h.button("toggle/"+entry.id,Rect2(a+Vector2(633,24),Vector2(130,49)),"ENABLED" if entry.enabled else "DISABLED",entry.enabled,19)
	h.button("folder",Rect2(p+Vector2(32,514),Vector2(180,46)),"OPEN FOLDER")
	h.button("rescan",Rect2(p+Vector2(223,514),Vector2(121,46)),"RESCAN")
	if pages>1:
		h.button("pack_prev",Rect2(p+Vector2(632,514),Vector2(43,46)),"<",false,20,h.pack_page==0)
		h.label("%d / %d" % [h.pack_page+1,pages],p.x+678,p.y+536,19,h.WHITE,85,HORIZONTAL_ALIGNMENT_CENTER)
		h.button("pack_next",Rect2(p+Vector2(768,514),Vector2(43,46)),">",false,20,h.pack_page==pages-1)
	h.line(p+Vector2(32,581),p+Vector2(812,581),h.EDGE)
	var changed: bool = h.extension_snapshot != h.extensions.structures() or h.field_tips != h.extensions.tips()
	h.label("A restart will replace your current base." if changed else "Your current base is unchanged.",p.x+32,p.y+629,17,h.GOLD if changed else h.MUTED,397,HORIZONTAL_ALIGNMENT_LEFT,h.BODY)
	h.button("back",Rect2(p+Vector2(439,603),Vector2(136,55)),"CLOSE")
	h.button("restart",Rect2(p+Vector2(586,603),Vector2(226,55)),"APPLY & RESTART",true,21,not changed)
