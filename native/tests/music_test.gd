extends SceneTree
## The music module by itself, and the files it plays. It is found like any other module,
## so this suite also passes in a copy of the game without it.
const Modules = preload("res://kernel/modules.gd")
const FREE := ["CC BY 4.0", "CC0"]
## Everything the Union does out of sight. Skirmish reports it, and no note may change.
const PRIVATE := ["build", "built", "upgrade", "trained", "truck_lost", "shield", "breach", "strike", "alert", "power", "siphon", "project", "launched", "airborne",
	"silo", "fired", "intercepted", "impact", "meltdown", "held", "dome", "scan"]
var passed := 0
var failed := 0
var modules := Modules.new()
var music


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	modules.setup(root)
	_check(modules.errors.is_empty(), "Load optional modules")
	music = root.get_node_or_null("Module_music")
	if music:
		_files()
		_match()
		_secrets()
		_waves()
		_decks()
		_slow()
		_missing()
		_ahead()
	modules.shutdown()
	_check(not has_group("ironvale_music"), "The music outlived its module")
	print("Music: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


## Time passes in steps of a frame, as it does in the game.
func _wait(seconds: float) -> void:
	for i in roundi(seconds * 30.0):
		music._process(1.0 / 30.0)


func _report(type: String, data := {}) -> void:
	var change := {"type": type, "side": "player"}
	change.merge(data, true)
	music.on_event("combat", {"events": [change]})


func _begin(mode := "skirmish", phase := "prep") -> void:
	music.on_event("start", {"mode": mode, "wave": 1, "phase": phase})
	music.on_event("menu", {"page": "", "title": false})
	_wait(0.1)


func _files() -> void:
	var book: Dictionary = load(music.BOOK).data
	var listed := []
	for piece: Dictionary in book.pieces:
		listed.append(piece.file + ".ogg")
		_check(music.LEVELS.has(piece.mood), "%s belongs to no mood" % piece.title)
		_check(not piece.changes.is_empty() and not piece.sources.is_empty(), "%s doesn't say what it was made from" % piece.title)
		for key: String in piece.sources:
			_check(book.sources.has(key), "%s names an unknown source" % piece.title)
		var stream := load(music._path(piece)) as AudioStreamOggVorbis
		_check(stream != null and stream.get_length() > 15.0, "%s can't be played" % piece.title)
	for key: String in book.sources:
		var source: Dictionary = book.sources[key]
		_check(source.license in FREE, "%s may not be shared and sold" % source.title)
		# A track is one file with a checksum, a set of recorded notes a commit.
		for field in ["title", "author", "site", "page"] + (["commit"] if source.has("commit") else ["file", "sha256"]):
			_check(not str(source.get(field, "")).is_empty(), "%s has no %s" % [key, field])
	for file in DirAccess.get_files_at(music.FOLDER):
		_check(file.trim_suffix(".import") in listed, "%s is not in tracks.json" % file)
	for mood: String in music.LEVELS:
		_check(music._pieces.has(mood), "Nothing plays for %s" % mood)
	_check(music.credits().size() == book.sources.size(), "Somebody is missing from the credits")


func _match() -> void:
	music.on_event("start", {"mode": "no_rush", "wave": 1, "phase": "prep"})
	music.on_event("menu", {"page": "title", "title": true})
	_wait(0.1)
	_check(music.mood == "title", "The title screen has no music of its own")
	music.on_event("menu", {"page": "load", "title": true})
	_wait(1.0)
	_check(music.mood == "title" and music.decks.size() == 1, "A page over the title starts other music")
	_begin()
	_check(music.mood == "build", "Peace sounds like something else")
	for i in 40:
		_report("shot")
	_wait(1.0)
	_check(music.mood == "build", "Shots before the war are no war")
	_report("war")
	_wait(0.1)
	_check(music.mood == "war", "Nobody hears the declaration of war")
	_wait(20.0)
	_check(music.mood == "front", "A quiet war sounds like a fight")
	for i in 6:
		_report("shot")
		_wait(3.0)
	_check(music.mood == "front", "One gun that fires now and then is no battle")
	for i in 12:
		_report("shot")
	_wait(0.1)
	_check(music.mood == "battle", "A fight is not heard")
	for pause: float in [5.0, 12.0, 18.0]:
		_wait(pause)
		_check(music.mood == "battle", "The music gives up after %d quiet seconds" % pause)
		_report("shot")
	_wait(music.QUIET + 1.0)
	_check(music.mood == "front", "The battle never ends")
	for i in 12:
		_report("shot")
	_wait(1.0)
	music.on_event("menu", {"page": "pause", "title": false})
	_wait(90.0)
	_check(music.mood == "battle", "A pause ends the battle")
	music.on_event("menu", {"page": "", "title": false})
	_report("victory")
	_wait(0.1)
	_check(music.mood == "victory", "A victory passes unnoticed")
	_wait(70.0)
	_check(music.decks.is_empty() and music.mood == "victory", "The victory is played twice")
	_begin()
	_check(music.mood == "build", "A new match keeps the old mood")
	_begin("skirmish", "combat")
	_check(music.mood == "front", "A game saved at war is loaded in peace")
	_report("defeat")
	_wait(0.1)
	_check(music.mood == "defeat", "A defeat passes unnoticed")


func _secrets() -> void:
	_begin("skirmish", "combat")
	for type: String in PRIVATE:
		for i in 30:
			_report(type, {"side": "rival", "kind": "attack", "low": true})
		_wait(0.1)
		_check(music.mood == "front" and music._heat == 0.0 and music._hush == 0.0, "The music gives away the Union's %s" % type)
	_report("victory", {"side": "rival"})
	_wait(0.1)
	_check(music.mood == "front", "The Union's news is not ours")


func _waves() -> void:
	_begin("classic")
	_report("wave")
	_wait(0.1)
	_check(music.mood == "front", "A wave on its way sounds like peace")
	for i in 5:
		_report("incoming")
		_report("breach")
	_wait(0.1)
	_check(music.mood == "battle", "Nobody hears that the HQ is hit")
	_report("clear")
	_wait(0.1)
	_check(music.mood == "build", "The fight goes on after the wave is cleared")


func _decks() -> void:
	_begin()
	# However often the mood changes, only one piece is ever heard.
	for i in 6:
		_begin("skirmish", "combat")
		_begin()
		_check(music.decks.size() <= 1, "Two pieces play at once")
	_wait(12.0)
	_check(music.decks.size() == 1 and music.decks[0].gain == 1.0, "The music never comes back")
	# The pieces chosen so far used up part of a round. Count a whole one from its start.
	_begin("skirmish", "combat")
	music._order.clear()
	_begin()
	_wait(12.0)
	var heard := {}
	for i in music._pieces.build.size():
		var title: String = music.decks[0].title
		heard[title] = true
		_wait(music.decks[0].left - 0.5)
		_check(music.decks.size() == 1 and music.decks[0].title == title and music.decks[0].gain < 0.3, "A piece doesn't fade before the next one")
		_wait(0.5 + music.BREATH + 0.1)
		_check(music.decks.size() == 1 and music.decks[0].title != title, "No other piece follows")
		_wait(2.0)
		_check(music.decks[0].gain == 1.0, "The next piece stays down")
	_check(heard.size() == music._pieces.build.size(), "A piece came back before all were played")
	# Out of the title and into a match, and on through a whole war.
	music.on_event("menu", {"page": "title", "title": true})
	_wait(5.0)
	for step in [func(): _begin(), func(): _report("war"), func(): _fight(), func(): _report("victory")]:
		var before: String = music.decks[0].title
		step.call()
		var gap := 0.0
		var most := 0
		for i in 90:
			music._process(1.0 / 30.0)
			most = maxi(most, music.decks.size())
			gap += 1.0 / 30.0 if music.decks.is_empty() else 0.0
		_check(most == 1, "Two pieces play at once after %s" % before)
		_check(music.decks.size() == 1 and music.decks[0].title != before, "Nothing follows %s" % before)
		_check(gap > 0.1 and gap < 0.5, "%.2f seconds of silence after %s" % [gap, before])
		_wait(25.0)
	_begin()
	_wait(5.0)
	# An alert is given room, and the music comes back.
	_report("alert", {"kind": "air"})
	_wait(0.3)
	_check(music._ducking == music.DUCK, "The music doesn't make room for a siren")
	_wait(5.0)
	_check(music._ducking == 0.0, "The music stays down after an alert")
	for type in ["silo", "fired", "impact", "meltdown"]:
		_report(type)
		_wait(0.3)
		_check(music._ducking == music.DUCK, "The music plays over a missile: %s" % type)
		_wait(6.0)
	# Each slider and M reach it.
	var deck: Dictionary = music.decks[-1]
	music._loud(deck)
	var full: float = deck.player.volume_db
	music.on_event("volume", {"music": 0.5, "effects": 1.0})
	music._loud(deck)
	_check(deck.player.volume_db < full - 10.0, "The slider does nothing")
	music.on_event("volume", {"music": 0.0, "effects": 1.0})
	music._loud(deck)
	_check(deck.player.volume_db < -80.0, "The lowest step can still be heard")
	music.on_event("volume", {"music": 1.0, "effects": 1.0})
	music.on_event("mute", {"muted": true})
	var left: float = deck.left
	_wait(3.0)
	_check(deck.left == left, "Muted music plays on unheard")
	music.on_event("mute", {"muted": false})
	_wait(1.0)
	_check(deck.left < left, "M doesn't bring the music back")


func _fight() -> void:
	for i in 12:
		_report("shot")


## A computer that stutters hands over frames of any length. One piece still leaves before
## the next one starts, and nothing stays silent.
func _slow() -> void:
	for step: float in [0.5, 3.0]:
		_begin("skirmish", "combat")
		_wait(5.0)
		_report("war")
		for i in 6:
			music._process(step)
			if music.decks.is_empty():
				break
		_check(music.decks.is_empty() and music._due, "Two pieces are mixed in one frame of %s seconds" % step)
		for i in ceili(30.0 / step):
			music._process(step)
		_check(music.mood == "front" and music.decks.size() == 1, "With frames of %s seconds nothing follows the declaration of war" % step)
	# The declaration is over when the speakers say so, even if the pictures fell behind.
	_report("war")
	_wait(3.0)
	_check(music.mood == "war" and music.decks[0].left > 10.0, "The declaration of war is missing")
	music.decks[0].player.finished.emit()
	_wait(1.0)
	_check(music.mood == "front" and music.decks.size() == 1, "The game waits for a piece that is over")
	# Anything at any time, in frames of any length.
	var dice := RandomNumberGenerator.new()
	dice.seed = 607015
	var news := [func(): _begin(), func(): _begin("skirmish", "combat"), func(): _report("war"), func(): _fight(), func(): _report("defeat"),
		func(): music.on_event("menu", {"page": "title", "title": true})]
	var mixed := 0
	var longest := 0.0
	var gap := 0.0
	for i in 6000:
		if dice.randf() < 0.02:
			news[dice.randi_range(0, news.size() - 1)].call()
		var before: Variant = music.decks[0].player if music.decks else null
		var dt: float = [0.016, 0.033, 0.05, 0.25, 0.5, 3.0][dice.randi_range(0, 5)]
		music._process(dt)
		if music.decks.size() > 1 or (before and music.decks and music.decks[0].player != before):
			mixed += 1
		gap = gap + 1.0 if music.decks.is_empty() and music._over == "" else 0.0
		longest = maxf(longest, gap)
	_check(mixed == 0, "Two pieces were mixed %d times" % mixed)
	_check(longest < 30.0, "The music stayed away for %d frames" % longest)
	_begin()
	_wait(10.0)


## A copy of the game may have only some of the files, or none.
func _missing() -> void:
	var all: Dictionary = music._pieces.duplicate()
	music._pieces.erase("war")
	_begin()
	_report("war")
	_wait(0.1)
	_check(music.mood == "front", "Without a declaration the war starts at once")
	music._pieces.clear()
	_begin()
	_report("war")
	for i in 20:
		_report("shot")
	_wait(30.0)
	_report("defeat")
	_wait(10.0)
	_check(music.decks.is_empty() and music.credits().is_empty(), "Silence needs no files")
	music._pieces = all


## With speakers every piece is read while the title is on. The ones nobody has heard must
## not stay behind when the game ends.
func _ahead() -> void:
	var other = music.get_script().new()
	other._hearing = true
	root.add_child(other)
	var paths := []
	for list: Array in other._pieces.values():
		for piece: Dictionary in list:
			paths.append(other._path(piece))
	_check(paths.size() > 5 and paths.all(other._early), "Some pieces are not read ahead")
	other.free()
	_check(not paths.any(music._early), "Music that never played is left behind")
