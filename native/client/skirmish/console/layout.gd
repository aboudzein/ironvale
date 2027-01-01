extends RefCounted
## Where every module of the console sits. 900 logical pixels is the smallest
## window the app opens, and it shows twelve cards. Shorter tests and windows
## give up a row and some radar. Taller ones gain rows, then a fuller panel,
## then larger cards, then another row.
const Sidebar = preload("res://client/ui/sidebar.gd")
const INSIDE := 286.0
const COLUMNS := 4
const GAP := 6.0
const CELL := Vector2(67, 66)
const TALL := 106.0


static func solve(size: Vector2, most: int) -> Dictionary:
	var spare := size.y - 900.0
	var rows := 3
	var cell := CELL
	var radar := 168.0
	var jump := 30.0
	var strip := 34.0
	var panel := 136.0
	if spare < 0:
		if spare < -60:
			rows = 2
			spare += CELL.y + GAP
		var cut := clampf(-spare, 0, 56)
		radar -= cut
		spare += cut
		cut = clampf(-spare, 0, 12)
		strip -= cut
		spare += cut
		panel += minf(spare, 0)
		spare = maxf(spare, 0)
	else:
		var wanted := maxi(4, ceili(most / float(COLUMNS)))
		while spare >= CELL.y + GAP and rows < wanted:
			rows += 1
			spare -= CELL.y + GAP
		var more := minf(spare, 110)
		panel += more
		spare -= more
		cell.y = minf(TALL, floorf(CELL.y + spare / rows))
		spare -= (cell.y - CELL.y) * rows
		if spare > cell.y + GAP:
			rows += 1
			spare -= cell.y + GAP
		panel += spare

	var x := size.x - Sidebar.WIDTH + 16
	var deck := rows * (cell.y + GAP) - GAP
	var dock := size.y - 100
	var scope := Rect2(x + 3, 58, 246, radar)
	var stock := Rect2(x, scope.end.y + 10, INSIDE, 80)
	var tabs := Rect2(x, stock.end.y + 9, INSIDE, 28)
	var cards := Rect2(x, tabs.end.y + 5, INSIDE, deck)
	var muster := Rect2(x, cards.end.y + 8, INSIDE, jump)
	return {
		"rows": rows, "cell": cell,
		"map": scope, "nav": Rect2(scope.end.x + 9, 55, 28, radar + 6),
		"stock": stock, "tabs": tabs, "deck": cards, "jump": muster,
		"panel": Rect2(x, muster.end.y + 7, INSIDE, panel),
		"orders": Rect2(x, dock - 10 - strip, INSIDE, strip),
		"dock": Rect2(x, dock, INSIDE, 92),
	}
