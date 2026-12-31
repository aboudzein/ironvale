extends RefCounted
## Modal pages share the same hit regions as the battlefield toolbar.
const PAGE_SIZE := 3

static func draw(h) -> void:
	h.draw_rect(Rect2(Vector2.ZERO,h.size),Color("030a11ad"))
	h.area(Rect2(Vector2.ZERO,h.size),"block")
	if h.menu=="extensions":
		_extensions(h)
		return
	if h.menu=="help":
		_help(h)
		return
	var size := Vector2(566,452 if h.menu=="pause" else 309)
	var p: Vector2 = (h.size-size)/2
	h.panel(Rect2(p,size))
	h.label("TWIN LAKES     /     WAVE %02d" % h.game.wave,p.x+32,p.y+36,18,h.GOLD)
	if h.menu=="pause":
		h.label("GAME PAUSED",p.x+32,p.y+87,44)
		h.button("back",Rect2(p+Vector2(32,134),Vector2(502,58)),"RESUME",true,24)
		h.button("help",Rect2(p+Vector2(32,204),Vector2(246,50)),"FIELD MANUAL")
		h.button("extensions",Rect2(p+Vector2(288,204),Vector2(246,50)),"EXTENSIONS")
		h.button("restart",Rect2(p+Vector2(32,267),Vector2(246,50)),"RESTART MISSION")
		h.button("quit",Rect2(p+Vector2(288,267),Vector2(246,50)),"QUIT TO DESKTOP")
		h.button("survey",Rect2(p+Vector2(32,330),Vector2(502,48)),"NEW SKIRMISH   /   CHOOSE HQ SITE")
		h.label("Godot Engine   •   godotengine.org/license",p.x+32,p.y+409,16,h.MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,h.BODY)
	elif h.menu=="restart":
		h.label("RESTART MISSION?",p.x+32,p.y+88,43)
		h.paragraph("Your current base will be lost. Enabled extensions will be applied to the new skirmish.",p.x+32,p.y+131,502,3)
		h.button("back",Rect2(p+Vector2(32,219),Vector2(219,57)),"CANCEL")
		h.button("new",Rect2(p+Vector2(264,219),Vector2(270,57)),"RESTART",true,23)
	else:
		var won: bool = h.menu=="won"
		h.label("VALLEY SECURED" if won else "BASE OVERRUN",p.x+32,p.y+90,45,h.GREEN if won else h.RED)
		h.label("%d vehicles destroyed    •    %d / 20 HP remaining" % [h.game.kills,h.game.hp],p.x+32,p.y+151,21,h.WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT,h.BODY)
		h.button("extensions",Rect2(p+Vector2(32,217),Vector2(219,58)),"EXTENSIONS")
		h.button("new",Rect2(p+Vector2(264,217),Vector2(270,58)),"PLAY AGAIN",true,23)

static func _help(h) -> void:
	var p: Vector2 = h.size/2 - Vector2(392,368)
	h.panel(Rect2(p, Vector2(784,736)))
	h.label("TWIN LAKES    /    FIELD MANUAL", p.x+32, p.y+38, 20, h.GOLD)
	h.label("Hold the valley for 12 waves", p.x+32, p.y+86, 40)
	var rows := [
		["CAMERA", "Drag, use WASD or move to an edge. Scroll or pinch to zoom. Q and R rotate. Home resets. Press N to choose a new base site."],
		["SCOUT", "Press T to select Vanguard. Right-click the ground or radar to scout the dark shroud. Click a supply crate to collect 100 credits."],
		["LOOKOUTS", "Approach a gold flag to capture a lookout and keep the area in sight. Enemy units disappear in fog, but scouted land stays mapped."],
		["BUILD", "Select a card or press 1–6. Place on clear, explored ground. Hold Shift to repeat. Select a building to upgrade or sell."],
		["EXPAND", "Refineries near gold ore earn 55 extra credits per wave. Add power plants to expand. Upgrading HQ strengthens Vanguard."],
		["DEFEND", "Space starts a wave or arms one airstrike per wave. Click the ground to strike. F changes combat speed. Esc cancels or pauses."],
	]
	for i in rows.size():
		var y: float = p.y + 144 + i * 73
		h.label(rows[i][0], p.x+32, y, 21, h.CYAN)
		h.paragraph(rows[i][1], p.x+170, y-13, 580, 3, h.WHITE, 18)
	var tip: String = h.field_tips[(h.game.wave-1) % h.field_tips.size()] if h.field_tips.size() else "Use E to manage community extensions. F11 toggles fullscreen."
	h.paragraph(tip, p.x+32, p.y+574, 720, 3, h.GOLD, 18)
	h.button("back", Rect2(p+Vector2(32,657), Vector2(720,51)), "BACK", true, 22)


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
