extends "res://client/ui/skin.gd"

const Terrain = preload("res://game/terrain.gd")
const Sprites = preload("res://client/world/sprites.gd")
const Plate = preload("res://assets/frontier.webp")
const Screens = preload("res://client/ui/screens.gd")
const PER_PAGE := 6
var game
var orders
var camera
var extensions
var view: Dictionary
var menu := ""
var speed := 1
var muted := false
var sound_available := false
var page := 0
var pack_page := 0
var kinds: Array = []
var alert := ""
var bad_alert := false
var alert_time := 0.0
var map_rect := Rect2()
var marker_positions := {}
var extension_snapshot := {}
var field_tips: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func setup(mission, controller, viewport, registry) -> void:
	game = mission
	orders = controller
	camera = viewport
	view = orders.view
	extensions = registry
	kinds = game.catalog.keys()
	kinds.erase("hq")
	page = 0
	menu = ""
	speed = 1
	alert_time = 0
	extension_snapshot = registry.structures()
	field_tips = registry.tips()
	queue_redraw()

func notify(text: String, bad := false) -> void:
	alert = text
	bad_alert = bad
	alert_time = 2.65

func _draw() -> void:
	if not game:
		return
	regions.clear()
	_header()
	_draw_map()
	_deck()
	_wave()
	_context()
	_markers()
	if alert_time > 0 and menu == "":
		var w := minf(790.0,BODY.get_string_size(alert,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+54)
		box(Rect2((size.x-w)/2,99,w,44),INK,RED if bad_alert else GREEN,5,5)
		label(alert,(size.x-w)/2,120,20,RED if bad_alert else GREEN,w,HORIZONTAL_ALIGNMENT_CENTER,BODY)
	if menu != "":
		regions.clear()
		Screens.draw(self)

func _header() -> void:
	var r := Rect2(0,0,size.x,78)
	area(r,"block")
	draw_rect(r, Color("101c26"))
	draw_rect(Rect2(0,77,size.x,2),Color("596870"))
	draw_rect(Rect2(0,79,size.x,3),Color("050e1988"))
	emblem(Vector2(58,37),1.03)
	label("IRONVALE",101,37,43,WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT,BRAND)
	var x := size.x/2-376
	bullion(Vector2(x,38),1.18)
	label("CREDITS",x+32,21,15,MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,BODY)
	label(str(game.credits),x+32,48,33)
	label("+%d/wave" % game.income(),x+44+DISPLAY.get_string_size(str(game.credits),HORIZONTAL_ALIGNMENT_LEFT,-1,33).x,50,18,GREEN)
	line(Vector2(x+232,18),Vector2(x+219,62),EDGE,1.5)
	x += 269
	var a := Vector2(x,39)
	poly([a+Vector2(-1,-18),a+Vector2(14,-18),a+Vector2(2,-3),a+Vector2(10,-3),a+Vector2(-12,18),a+Vector2(-5,2),a+Vector2(-14,2)],CYAN)
	label("POWER",x+28,21,15,MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,BODY)
	label(str(game.used())+" / "+str(game.capacity()),x+28,48,30)
	line(Vector2(x+180,18),Vector2(x+167,62),EDGE,1.5)
	x += 214
	var shield := Vector2(x,39)
	draw_polyline(PackedVector2Array([shield+Vector2(0,-16),shield+Vector2(14,-10),shield+Vector2(11,5),shield+Vector2(0,16),shield+Vector2(-11,5),shield+Vector2(-14,-10),shield+Vector2(0,-16)]),GREEN,4,true)
	line(shield-Vector2(6,2),shield+Vector2(6,-2),GREEN,3)
	line(shield-Vector2(0,8),shield+Vector2(0,4),GREEN,3)
	label("BASE HP",x+29,21,15,MUTED,-1,HORIZONTAL_ALIGNMENT_LEFT,BODY)
	label("%d / 20" % game.hp,x+29,48,30,RED if game.hp<7 else WHITE)
	x = size.x - 80
	button("pause",Rect2(x,16,56,45),"")
	for offset in [22,34]:
		draw_rect(Rect2(x+offset-2,30,5,17),WHITE)
	if sound_available:
		x -= 64
		button("mute",Rect2(x,16,56,45),"")
		var c := Vector2(x+26,39)
		poly([c+Vector2(-10,-4),c+Vector2(-5,-4),c+Vector2(2,-10),c+Vector2(2,10),c+Vector2(-5,4),c+Vector2(-10,4)],MUTED if muted else WHITE)
		if muted:
			line(c+Vector2(6,-4),c+Vector2(14,4),RED,2)
			line(c+Vector2(14,-4),c+Vector2(6,4),RED,2)
		else:
			for rad in [8,13]:
				draw_arc(c,rad,-0.78,0.78,12,WHITE,2,true)
	x -= 86
	button("speed",Rect2(x,16,78,45),"")
	for dx in [14,24]:
		poly([Vector2(x+dx,32),Vector2(x+dx+9,39),Vector2(x+dx,46)],GOLD)
	label(str(speed)+"×",x+43,38,21)
	button("extensions",Rect2(x-151,16,143,45),"EXTENSIONS",false,19)

func _draw_map() -> void:
	var pos := Vector2(24,size.y-222)
	panel(Rect2(pos,Vector2(294,200)))
	label("TWIN LAKES",pos.x+16,pos.y+21,19,WHITE)
	rule(pos.x+113,pos.y+22,91)
	for data in [["out","−"],["in","+"],["home","HQ"]]:
		var j := ["out","in","home"].find(data[0])
		button(data[0],Rect2(pos.x+183+j*32,pos.y+7,28,28),data[1],false,15 if j==2 else 23)
	map_rect = Rect2(pos+Vector2(12,42),Vector2(270,146))
	draw_texture_rect(Plate,map_rect,false,Color("788e94"))
	draw_rect(map_rect,Color("0b273366"))
	for j in range(1,10):
		var start := map_rect.position+Vector2(j*27,0)
		line(start,start+Vector2(0,146),Color("96c5cd28"))
	for j in range(1,6):
		var start := map_rect.position+Vector2(0,j*24.3333)
		line(start,start+Vector2(270,0),Color("96c5cd28"))
	var ratio := map_rect.size / Terrain.WORLD
	var visible_rect := Rect2(map_rect.position + camera.to_world(Vector2(0,80))*ratio,Vector2(size.x,size.y-296)/camera.zoom * ratio)
	draw_rect(visible_rect,Color("b5e8eb25"))
	draw_rect(visible_rect,Color("d8f5f1"),false,1.5)
	for p in Terrain.ORE:
		var c: Vector2 = map_rect.position+p*ratio
		poly([c+Vector2(0,-4),c+Vector2(4,0),c+Vector2(0,4),c+Vector2(-4,0)],GOLD)
	for i in Terrain.SUPPLIES.size():
		if i not in game.claimed:
			var c: Vector2 = map_rect.position+Terrain.SUPPLIES[i]*ratio
			draw_rect(Rect2(c-Vector2(1,4),Vector2(2,8)),GREEN)
			draw_rect(Rect2(c-Vector2(4,1),Vector2(8,2)),GREEN)
	for b in game.buildings:
		var r := Rect2(map_rect.position+b.pos*ratio-Vector2(3,3),Vector2(7,7))
		draw_rect(r,Color("34a7ff"))
		draw_rect(r,WHITE,false,1)
	for unit in game.enemies:
		draw_circle(map_rect.position+unit.pos*ratio,3.2,Color("ff5f42"))
	draw_circle(map_rect.position+game.tank.pos*ratio,3.6,CYAN)
	draw_rect(map_rect,EDGE,false,1)
	area(map_rect,"minimap")

func _deck() -> void:
	var count := mini(PER_PAGE,kinds.size()-page*PER_PAGE)
	var cards_width := 122.0*(count+1)+18
	var w := maxf(cards_width,410)
	var pos := Vector2((size.x-w)/2,size.y-222)
	panel(Rect2(pos,Vector2(w,200)))
	label("FIELD COMMAND",pos.x+16,pos.y+20,19)
	rule(pos.x+166,pos.y+21,w-370)
	if kinds.size()>PER_PAGE:
		button("prev",Rect2(pos.x+w-174,pos.y+6,35,27),"<")
		label("%d / %d" % [page+1,ceili(kinds.size()/float(PER_PAGE))],pos.x+w-130,pos.y+19,16)
		button("next",Rect2(pos.x+w-87,pos.y+6,35,27),">")
	button("help",Rect2(pos.x+w-42,pos.y+6,29,27),"?")
	for i in count+1:
		var r := Rect2(pos+Vector2((w-cards_width)/2+12+i*122,41),Vector2(116,146))
		var tank := i==count
		var kind: String = "" if tank else kinds[page*PER_PAGE+i]
		var spec: Dictionary = {} if tank else game.catalog[kind]
		var chosen: bool = view.tank_selected if tank else view.placing == kind
		var affordable: bool = tank or (game.credits >= spec.cost and game.used()+spec.power <= game.capacity())
		var over := r.has_point(pointer) and menu==""
		var edge := GOLD if chosen else (WHITE if over else (Color("407b7d") if tank else EDGE))
		var bg := Color("16363e") if tank else Color("233541")
		box(r,bg.lightened(0.14 if over else 0.0),edge,4)
		if chosen:
			draw_rect(r.grow(-2),GOLD,false,2)
		var p := r.position
		box(Rect2(p+Vector2(5,6),Vector2(19,22)),INK,EDGE,3)
		label("T" if tank else str(i+1),p.x+5,p.y+17,15,WHITE,19,HORIZONTAL_ALIGNMENT_CENTER)
		var texture := Sprites.vanguard() if tank else Sprites.building(spec.sprite)
		var paint := Color.WHITE if tank else Color.from_string(spec.color,Color.WHITE)
		artwork(texture,Rect2(p+Vector2(11,8),Vector2(95,81)),paint if affordable else paint.darkened(0.42))
		var title: String = "VANGUARD" if tank else spec.name.to_upper()
		var px := 19
		while px > 12 and DISPLAY.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > 108:
			px -= 1
		label(title,p.x+3,p.y+103,px,WHITE if affordable else MUTED,110,HORIZONTAL_ALIGNMENT_CENTER)
		if tank:
			label("READY" if chosen else "SELECT",p.x,p.y+127,18,CYAN,116,HORIZONTAL_ALIGNMENT_CENTER)
		else:
			bullion(p+Vector2(38,127),0.53)
			label(str(spec.cost),p.x+54,p.y+127,20,GOLD if affordable else RED)
		area(r,"tank" if tank else "build/"+kind)

func _wave() -> void:
	var p := Vector2(size.x-318,size.y-222)
	panel(Rect2(p,Vector2(294,200)))
	for i in 2:
		var c := p+Vector2(33,24+i*10)
		draw_polyline(PackedVector2Array([c+Vector2(-12,-5),c+Vector2(0,1),c+Vector2(12,-5)]),GOLD,5,true)
	label("WAVE %02d" % game.wave,p.x+59,p.y+30,31)
	label("/ 12",p.x+171,p.y+32,23,MUTED)
	rule(p.x+217,p.y+31,56)
	for i in 12:
		var r := Rect2(p+Vector2(16+i*22,60),Vector2(19,7))
		draw_rect(r,GOLD if i+1==game.wave else (GREEN if i+1<game.wave else EDGE))
	var prep: bool = game.phase=="prep"
	draw_circle(p+Vector2(21,94),4,GREEN if prep else RED)
	label("PREPARING" if prep else "IN COMBAT",p.x+34,p.y+94,17,GREEN if prep else RED)
	label("%d HOSTILES" % game.remaining,p.x+140,p.y+94,17,MUTED,135,HORIZONTAL_ALIGNMENT_RIGHT)
	var text := "START WAVE   »" if prep else ("CANCEL STRIKE" if view.targeting else "AIRSTRIKE")
	var spent: bool = not prep and not game.strike_ready
	button("primary",Rect2(p+Vector2(15,120),Vector2(264,63)),"STRIKE USED" if spent else text,true,27,spent)

func _context() -> void:
	var action := hit(pointer)
	var pos := Vector2(size.x/2-376,size.y-309)
	var title := ""
	var note := ""
	var selected: int = view.selected
	if selected >= 0 and selected < game.buildings.size():
		var b: Dictionary = game.buildings[selected]
		var spec: Dictionary = game.catalog[b.kind]
		title = "%s   /   LEVEL %d" % [spec.name.to_upper(),b.level]
		note = "%d damage    %d range    %d power" % [b.stats.damage,b.stats.range,b.stats.power]
		if b.stats.damage == 0:
			note = "%+d grid capacity    +%d credits per wave" % [-b.stats.power,b.stats.income + (game.ore_bonus(b.pos) if b.kind=="refinery" else 0)]
	elif view.targeting:
		title = "AIRSTRIKE   /   SELECT TARGET"
		note = "One strike per wave. Right-click to cancel."
	elif view.placing != "":
		var spec: Dictionary = game.catalog[view.placing]
		title = spec.name.to_upper()+"   /   PLACE ON CLEAR GROUND"
		note = "Hold Shift to repeat. Right-click to cancel."
		if view.placing == "refinery":
			note = "Build in a gold zone for 55 extra credits per wave."
	elif view.tank_selected:
		title = "VANGUARD   /   LEVEL %d" % game.buildings[0].level
		note = "Click to move or collect green supply crates. Vanguard fires automatically."
	elif action.begins_with("build/") or action=="tank":
		if action=="tank":
			title = "VANGUARD   /   T"
			note = "Select your tank and scout for supply crates before launching a wave."
		else:
			var spec: Dictionary = game.catalog[action.trim_prefix("build/")]
			title = spec.name.to_upper()+"    /    "+("%d POWER" % spec.power if spec.power>0 else "+%d POWER" % -spec.power)
			if spec.damage>0:
				title += "    /    %d DAMAGE    /    %d RANGE" % [spec.damage,spec.range]
			note = spec.description
		box(Rect2(pos,Vector2(752,73)),PANEL,EDGE,5,5)
		label(title,pos.x+18,pos.y+18,19,GOLD)
		paragraph(note,pos.x+18,pos.y+32,715,2,WHITE,16)
		return
	if title == "":
		return
	panel(Rect2(pos,Vector2(752,73)))
	label(title,pos.x+17,pos.y+21,20,GOLD)
	label(note,pos.x+17,pos.y+49,17,WHITE,426 if selected>=0 else 648,HORIZONTAL_ALIGNMENT_LEFT,BODY)
	if selected>=0:
		if game.buildings[selected].level<3:
			button("upgrade",Rect2(pos+Vector2(417,13),Vector2(148,47)),"UPGRADE  %d" % game.upgrade_cost(selected),true,19)
		if selected>0:
			button("sell",Rect2(pos+Vector2(574,13),Vector2(109,47)),"SELL  %d" % game.refund(selected),false,18)
	button("cancel",Rect2(pos+Vector2(695,13),Vector2(44,47)),"×",false,26)

func _markers() -> void:
	marker_positions.clear()
	var bounds := Rect2(42,124,size.x-84,size.y-390)
	var mid := bounds.get_center()
	var providers := get_tree().get_nodes_in_group("ironvale_markers")
	if providers.is_empty() or menu != "":
		return
	var hostiles := PackedVector2Array()
	for enemy in game.enemies:
		hostiles.append(enemy.pos)
	var targets := []
	for provider in providers:
		var state := {"hq": game.buildings[0].pos, "tank": game.tank.pos, "hostiles": hostiles.duplicate()}
		targets.append_array(provider.map_markers(state))
	var occupied := []
	for i in targets.size():
		var marker: Dictionary = targets[i]
		var p: Vector2 = camera.to_screen(marker.pos)
		if bounds.grow(34).has_point(p):
			continue
		var d := p-mid
		var at := mid + d * minf(bounds.size.x / maxf(2*absf(d.x),0.01),bounds.size.y / maxf(2*absf(d.y),0.01))
		var near := false
		for prev in occupied:
			if at.distance_to(prev)<78:
				near = true
		if near or occupied.size()>=5:
			continue
		occupied.append(at)
		var key := "jump/%d" % i
		var r := Rect2(at-Vector2(22,20),Vector2(44,40))
		var col: Color = marker.get("color",CYAN)
		box(r,INK.lerp(col,0.27),col,5,4)
		draw_set_transform(at,d.angle())
		poly([Vector2(25,-7),Vector2(35,0),Vector2(25,7)],col)
		draw_set_transform(Vector2.ZERO)
		if marker.get("icon") != "armor":
			label(marker.get("label","?"),at.x-22,at.y,18,WHITE,44,HORIZONTAL_ALIGNMENT_CENTER)
		else:
			draw_rect(Rect2(at+Vector2(-12,0),Vector2(24,6)),Color("ffd2b7"))
			draw_rect(Rect2(at+Vector2(-7,-7),Vector2(12,5)),Color("ffd2b7"))
			line(at+Vector2(4,-4),at+Vector2(12,-4),Color("ffd2b7"),2)
		marker_positions[key] = marker.pos
		area(r,key)
