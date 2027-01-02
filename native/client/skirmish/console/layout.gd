extends RefCounted
## Where every module of the console sits. 900 logical pixels is the smallest window
## the app opens, and every wide screen has just that many: a larger one shows the same
## picture larger. There a page has nine cards, one for each number key. The radar gives
## up some height for them, and the standing orders stand beside it. Taller windows
## have room for a radar across the whole width, then for larger cards, then for a
## fuller panel. Only tests go lower than 900, and take from everything in turn.
const Sidebar = preload("res://client/ui/sidebar.gd")
const INSIDE := 286.0
const COLUMNS := 3
const ROWS := 3
const GAP := 5.0
const CELL := Vector2(92, 88)
## The lowest card, one whose picture is as wide as itself, and the tallest. What
## comes after the picture is room for numbers.
const LOW := 71.0
const WHOLE := 101.0
const TALL := 144.0
## The switches of the radar and the standing orders, while both are beside it.
const ASIDE := 82.0


static func solve(size: Vector2) -> Dictionary:
	var spare := size.y - 900.0
	var rows := ROWS
	var cell := CELL
	var radar := 124.0
	var panel := 130.0
	var strip := 34.0
	var wide := spare >= 90
	if spare < -102:
		rows -= 1
		spare += CELL.y + GAP
	if spare < 0:
		var cut := minf(-spare, 30)
		panel -= cut
		spare += cut
		cut = minf(-spare, 24)
		radar -= cut
		spare += cut
		cell.y = maxf(LOW, floorf(CELL.y + spare / rows))
	else:
		if wide:
			spare -= 44 + strip + 7
			radar += 44
		var more := minf(spare, (WHOLE - CELL.y) * rows)
		cell.y += floorf(more / rows)
		spare -= floorf(more / rows) * rows
		more = minf(spare, 110)
		panel += more
		spare -= more
		more = minf(floorf(spare / rows), TALL - cell.y)
		cell.y += more
		panel += spare - more * rows

	var x := size.x - Sidebar.WIDTH + 16
	var dock := size.y - 100
	var scope := Rect2(x + 3, 58, 246 if wide else INSIDE - ASIDE - 12, radar)
	var nav := Rect2(scope.end.x + 9, 55, 28 if wide else ASIDE, radar + 6 if wide else floorf((radar + 1) * 0.5))
	var stock := Rect2(x, scope.end.y + 10, INSIDE, 80)
	var tabs := Rect2(x, stock.end.y + 9, INSIDE, 26)
	var groups := Rect2(x, tabs.end.y, INSIDE, 30)
	var cards := Rect2(x, groups.end.y + 4, INSIDE, rows * (cell.y + GAP) - GAP)
	var muster := Rect2(x, cards.end.y + 8, INSIDE, 30)
	return {
		"rows": rows, "cell": cell,
		"map": scope, "nav": nav,
		"stock": stock, "tabs": tabs, "groups": groups, "deck": cards, "jump": muster,
		"panel": Rect2(x, muster.end.y + 7, INSIDE, panel),
		"orders": Rect2(x, dock - 10 - strip, INSIDE, strip) if wide else Rect2(nav.position.x, nav.end.y + 5, ASIDE, scope.end.y + 3 - nav.end.y - 5),
		"dock": Rect2(x, dock, INSIDE, 92),
	}


## How many things of one size fill a deck: three in a row, and no more rows than they
## take. `wanted` is the height of whatever likes to stand below them. It gets what is
## left once every row has its usual height. Returns the size of one, the rows and that
## place, which may be empty.
static func deal(deck: Rect2, count: int, wanted := 0.0) -> Dictionary:
	var rows := maxi(1, ceili(count / float(COLUMNS)))
	var step := (deck.size.y + GAP) / rows
	var below := minf(wanted, deck.size.y - rows * minf(step, CELL.y + GAP))
	if below < 44:
		below = 0
	else:
		step = (deck.size.y - below) / rows
	var cell := Vector2(CELL.x, minf(TALL, floorf(step - GAP)))
	return {"cell": cell, "rows": rows, "below": Rect2(deck.position.x, deck.end.y - below, deck.size.x, below)}


static func place(deck: Rect2, cell: Vector2, i: int) -> Rect2:
	return Rect2(deck.position + Vector2(i % COLUMNS, i / COLUMNS) * (cell + Vector2.ONE * GAP), cell)
