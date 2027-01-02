extends Node
## Optional music that follows the match. tracks.json lists the pieces and where they come
## from, and mix.py made them. A piece that is missing is skipped, and without any of them
## the game is as silent as before.
##
## The music tells the player nothing new. It follows the menus, the declaration of war and
## the end of the match, and it hears a fight only through shots and losses in sight and
## through what happens to the player's own side.
const BOOK := "res://modules/music/tracks.json"
const FOLDER := "res://modules/music/tracks/"
## How loud a mood plays with the volume all the way up, in dB. Every file is equally loud.
const LEVELS := {"title": -3.0, "build": -10.0, "war": -5.0, "front": -7.0, "battle": -5.0, "victory": -3.0, "defeat": -4.0}
## Most pieces differ in tempo and key, and two at once sound like a mistake. So one leaves
## in this many seconds, by the mood that follows, then comes a breath, and then the next
## one starts on its first beat.
const LEAVE := {"title": 1.2, "build": 2.0, "war": 0.4, "front": 2.5, "battle": 0.7, "victory": 0.4, "defeat": 0.8}
const BREATH := 0.2
## The quieter moods come in softly.
const ENTER := {"build": 1.2, "front": 1.2}
## These are played once, from their first note.
const ONCE := ["war", "victory", "defeat"]
## Before another piece of the same mood, one fades out over its last seconds.
const ENDING := 3.0
## What a fight is made of. Skirmish only reports these where the player can see them.
const SEEN := {"shot": 1.0, "destroy": 2.0, "collapse": 4.0}
## And these are reported for both sides, so only the player's own count.
const OWN := {"truck_lost": 4.0, "shield": 1.0, "held": 1.0, "incoming": 1.0, "breach": 4.0, "impact": 8.0, "meltdown": 8.0}
## A few shots a second make a fight. It is over after this many quiet seconds, and not before.
const FIGHT := 8.0
const QUIET := 20.0
const COOLING := 1.2
## An alert turns the music down for a moment. So does everything about a missile.
const DUCK := -9.0
const DUCKED := 3.0
const GRAVE := ["silo", "fired", "intercepted", "impact", "meltdown"]
const PAUSED := -6.0

var mood := ""
## What plays, never more than one. It is {player, title, once, level, gain, target, pace, left}.
var decks: Array[Dictionary] = []
## Another piece of this mood starts as soon as it is quiet.
var _due := false
var _quiet := 0.0
var _played := ""
var _pieces := {}
var _sources := {}
var _streams := {}
var _order := {}
var _rng := RandomNumberGenerator.new()
var _title := false
var _page := ""
var _war := false
var _over := ""
var _declared := false
var _heat := 0.0
var _hush := 0.0
var _ducking := 0.0
var _volume := 1.0
var _muted := false
var _hearing := AudioServer.get_driver_name() != "Dummy"


func _ready() -> void:
	_rng.randomize()
	var book = load(BOOK).data if ResourceLoader.exists(BOOK) else {}
	_sources = book.get("sources", {})
	for piece: Dictionary in book.get("pieces", []):
		if ResourceLoader.exists(_path(piece)):
			_pieces.get_or_add(piece.mood, []).append(piece)
			if _hearing:
				# They are large. Read them while the title is on, not when a war breaks out.
				ResourceLoader.load_threaded_request(_path(piece))
	if not _pieces.is_empty():
		add_to_group("ironvale_music")


# What was read ahead and never played has to be fetched once, or it is left behind when
# the program ends.
func _exit_tree() -> void:
	for list: Array in _pieces.values():
		for piece: Dictionary in list:
			if _early(_path(piece)):
				ResourceLoader.load_threaded_get(_path(piece))


## One line for every recording the music was made from and the pieces it is heard in, for
## the page with the credits.
func credits() -> Array:
	var used := {}
	for list: Array in _pieces.values():
		for piece: Dictionary in list:
			for key: String in piece.sources:
				used.get_or_add(key, []).append(piece.title)
	var lines := []
	for key: String in _sources:
		if used.has(key):
			var item: Dictionary = _sources[key]
			lines.append({"title": item.title, "author": item.author, "site": item.site, "license": item.license, "pieces": used[key]})
	return lines


func on_event(event: String, payload: Dictionary) -> void:
	match event:
		"start":
			_title = false
			_war = payload.get("phase", "prep") == "combat"
			_declared = false
			_over = ""
			_heat = 0.0
			_hush = 0.0
		"menu":
			_page = payload.get("page", "")
			_title = payload.get("title", false)
		"volume": _volume = clampf(payload.get("music", 1.0), 0.0, 1.0)
		"mute": _muted = payload.get("muted", false)
		"combat":
			for change: Dictionary in payload.get("events", []):
				_hear(change)


func _hear(change: Dictionary) -> void:
	var ours: bool = change.get("side", "player") == "player"
	var weight: float = SEEN.get(change.type, 0.0)
	if ours and change.type in GRAVE:
		_hush = DUCKED
	match change.type:
		"war":
			_war = true
			_declared = true
		"wave": _war = true
		"clear":
			_war = false
			_heat = 0.0
		"victory", "defeat":
			if ours:
				_over = change.type
		"alert":
			if ours:
				_hush = DUCKED
				weight = 3.0 if change.get("kind") == "attack" else 0.0
		"power", "jammed":
			if ours and change.get("low", true):
				_hush = DUCKED
		"surfaced":
			if change.get("why") == "sonar":
				_hush = DUCKED
		_:
			if ours:
				weight += OWN.get(change.type, 0.0)
	if _war and weight > 0.0:
		_heat += weight
		if mood == "battle" or _heat >= FIGHT:
			# However small the last exchange was, a whole pause has to follow it.
			_heat = QUIET * COOLING


func _wanted() -> String:
	if _title:
		return "title"
	if _over != "":
		return _over
	if not _war:
		return "build"
	if _declared:
		return "war"
	if mood == "battle":
		return "battle" if _heat > 0.0 else "front"
	return "battle" if _heat >= FIGHT else "front"


func _process(dt: float) -> void:
	# A muted piece waits where it is.
	for deck in decks:
		if _hearing:
			deck.player.stream_paused = _muted
	if _muted:
		return
	if _page == "":
		_heat = maxf(0.0, _heat - COOLING * dt)
	var next := _wanted()
	if next != mood:
		_change(next)
	elif not _due and mood == "war":
		# It fades out by itself, and nobody should wait for the last of it. After a long
		# frame it may be over already.
		if decks.is_empty() or decks[0].left <= 2.5:
			_declared = false
			_change(_wanted())
			_follow(minf(LEAVE[mood], 1.0))
	elif not _due and not decks.is_empty() and decks[0].left <= ENDING and mood not in ONCE and _pieces.get(mood, []).size() > 1:
		_follow(ENDING)
	_hush = maxf(0.0, _hush - dt)
	_ducking = move_toward(_ducking, DUCK if _hush > 0.0 else 0.0, dt * (60.0 if _hush > 0.0 else 9.0))
	# The frame in which a piece leaves is still full of it, however long it was.
	var silent := decks.is_empty()
	_turn(dt)
	if _due and silent:
		_quiet += dt
		if _quiet >= BREATH:
			_begin(mood)


func _change(next: String) -> void:
	mood = next
	if next == "war" and not _pieces.has("war"):
		_declared = false
		mood = "battle" if _heat >= FIGHT else "front"
	_follow(LEAVE[mood])


## Let what plays go within these seconds. A piece of the mood comes after it.
func _follow(seconds: float) -> void:
	_due = true
	_quiet = 0.0
	for deck in decks:
		deck.target = 0.0
		deck.pace = 1.0 / seconds


func _begin(kind: String) -> void:
	_due = false
	var piece := _pick(kind)
	if piece.is_empty():
		return
	var stream := _stream(_path(piece))
	var once := kind in ONCE
	stream.loop = not once
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	_played = piece.title
	var deck := {"player": player, "title": piece.title, "once": once, "level": LEVELS[kind], "gain": 0.0 if ENTER.has(kind) else 1.0,
		"target": 1.0, "pace": 1.0 / ENTER.get(kind, 1.0), "left": stream.get_length()}
	decks.append(deck)
	# The speakers keep time when the pictures don't, so the end of a piece counts from there.
	player.finished.connect(func() -> void: deck.left = 0.0)
	if _hearing:
		_loud(deck)
		player.play()


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = ResourceLoader.load_threaded_get(path) if _early(path) else load(path)
	return _streams[path]


static func _early(path: String) -> bool:
	return ResourceLoader.load_threaded_get_status(path) in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]


## Every piece of a mood once, in no fixed order, before one comes back.
func _pick(kind: String) -> Dictionary:
	var list: Array = _pieces.get(kind, [])
	if list.is_empty():
		return {}
	var order: Array = _order.get_or_add(kind, [])
	if order.is_empty():
		for i in list.size():
			order.insert(_rng.randi_range(0, order.size()), i)
		if list.size() > 1 and list[order[0]].title == _played:
			order.push_back(order.pop_front())
	return list[order.pop_front()]


func _turn(dt: float) -> void:
	for deck in decks:
		deck.gain = move_toward(deck.gain, deck.target, deck.pace * dt)
		deck.left -= dt
		if deck.left <= 0.0 and not deck.once:
			deck.left += deck.player.stream.get_length()
		if _hearing:
			_loud(deck)
	for deck: Dictionary in decks.filter(func(d: Dictionary) -> bool: return d.left <= 0.0 or d.gain <= 0.0 and d.target <= 0.0):
		deck.player.queue_free()
		decks.erase(deck)


func _loud(deck: Dictionary) -> void:
	var level := sin(deck.gain * PI / 2.0) * _volume * _volume
	deck.player.volume_db = linear_to_db(maxf(level, 0.00001)) + deck.level + _ducking + (PAUSED if _page != "" and not _title and _over == "" else 0.0)


func _path(piece: Dictionary) -> String:
	return FOLDER + piece.file + ".ogg"
