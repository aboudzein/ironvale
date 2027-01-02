extends SceneTree
## Use discovery like the app so source modules remain optional.
const Modules = preload("res://kernel/modules.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var modules := Modules.new()
	modules.setup(root)
	_check(modules.errors.is_empty(), "Load optional modules")
	modules.dispatch("start", {"mode": "skirmish", "wave": 1})
	var audio = root.get_node_or_null("Module_sound")
	if audio:
		var sounds := []
		for change in [
			{"type": "built"}, {"type": "alert", "kind": "attack"}, {"type": "power", "low": true},
			{"type": "collapse"}, {"type": "shot", "kind": "rifle"}, {"type": "shot", "kind": "launcher"},
			{"type": "trained", "kind": "engineer"}, {"type": "hack", "state": "breaking"}, {"type": "hack", "state": "connected"}, {"type": "hack", "state": "cut"},
			{"type": "alert", "kind": "breach"}, {"type": "alert", "kind": "traced"}, {"type": "project"}, {"type": "trade"},
			{"type": "alert", "kind": "air"}, {"type": "alert", "kind": "fuel"}, {"type": "airborne", "kind": "jet"}, {"type": "airborne", "kind": "gunship"},
			{"type": "landed", "kind": "jet"}, {"type": "shot", "kind": "bomb"}, {"type": "shot", "kind": "flak"}, {"type": "shot", "kind": "skyguard"},
			{"type": "destroy", "kind": "jet", "layer": "air"},
			{"type": "launched", "kind": "boat"}, {"type": "alert", "kind": "sea"}, {"type": "surfaced", "why": "sonar"}, {"type": "shot", "kind": "torpedo"},
			{"type": "ashore", "kind": "lander"}, {"type": "destroy", "kind": "frigate", "layer": "sea"},
			{"type": "alert", "kind": "fired"}, {"type": "alert", "kind": "silo", "left": 300}, {"type": "fired"}, {"type": "silo", "left": 30}, {"type": "silo", "left": 0},
			{"type": "intercepted", "what": "missile"}, {"type": "intercepted", "what": "shell"}, {"type": "scan"}, {"type": "dome"}, {"type": "held"},
		]:
			change.side = "player"
			var cue: String = audio._cue(change)
			_check(audio._clips.has(cue) and audio._clips[cue].data not in sounds, "Distinct effect for " + str(change))
			sounds.append(audio._clips[cue].data)
		# Both observers get the same ready event. Only the opponent gets an alert.
		var ours := {"type": "silo", "side": "player", "id": 7, "left": 0}
		var theirs := {"type": "silo", "side": "player", "id": 8, "left": 0}
		var warning := {"type": "alert", "side": "player", "kind": "silo", "id": 8, "left": 0}
		var events := [ours, theirs, warning, {"type": "alert", "side": "rival", "kind": "silo", "id": 7, "left": 0}]
		_check(audio._cue(ours, events) == "primed", "Another Silo's warning must not silence our ready signal")
		_check(audio._cue(theirs, events) == "" and audio._cue(warning, events) == "omen", "Only the warning sounds for their Silo")
		_check(audio._cue({"type": "power", "low": false}) == "", "Restored power cannot sound like a power cut")
		_check(audio._cue({"type": "built", "side": "rival"}) == "", "No announcement of hidden construction")
		for change in [{"type": "hack", "state": "connected"}, {"type": "project"}, {"type": "trade"}, {"type": "siphon"}, {"type": "airborne", "kind": "jet"},
				{"type": "landed", "kind": "jet"}, {"type": "armed", "kind": "jet"}, {"type": "alert", "kind": "air"}, {"type": "alert", "kind": "fuel"},
				{"type": "launched", "kind": "submarine"}, {"type": "boarded"}, {"type": "ashore"}, {"type": "alert", "kind": "sea"},
				{"type": "alert", "kind": "fired"}, {"type": "alert", "kind": "silo", "left": 0}, {"type": "scan"}, {"type": "dome"}, {"type": "fired"}, {"type": "silo", "left": 0}]:
			change.side = "rival"
			_check(audio._cue(change) == "", "The Union's hackers, trucks and Airfields make no sound")
		_check(audio._clips.has("flyby") and audio._cue({"type": "strike", "side": "player", "ids": [1, 2]}) != "strike", "Jets that only take off don't explode yet")
		_check(audio._cue({"type": "surfaced", "side": "rival", "why": "sonar"}) == "sonar", "Nobody hears that a submarine was found")
		_check(audio._cue({"type": "surfaced", "side": "player", "why": "shot"}) == "", "A submarine that fires sounds like one that was found")
		if AudioServer.get_driver_name() != "Dummy":
			var trained := {"type": "trained", "id": 7, "kind": "boat", "side": "player"}
			var launch := {"type": "launched", "id": 7, "kind": "boat", "side": "player"}
			var combat := {"events": [trained, launch]}
			modules.dispatch("combat", combat)
			_check(audio._last.has("engines") and audio._last.has("horn") and audio._last.size() == 2, "A launch also sounds like a building")
			var voices: int = audio._next
			modules.dispatch("combat", combat)
			_check(audio._next == voices, "Repeated launches drown out other sounds")
			modules.dispatch("start", {"mode": "skirmish", "wave": 1})
			_check(audio._last.is_empty() and audio._voices.all(func(v): return not v.playing), "A launch outlasted the match")
		for key in ["bell", "siren", "horn", "engines", "founder", "sonar", "torpedo", "ramp", "impact", "meltdown", "doom", "omen", "roar", "stopped", "dart", "scan", "dome", "held"]:
			var data: PackedByteArray = audio._clips[key].data
			_check(data.decode_s16(0) == 0 and data.decode_s16(data.size() - 2) == 0, "%s cuts into or out of silence" % key)
		for key: String in audio._clips:
			var loud := 0
			for at in range(0, audio._clips[key].data.size() - 1, 2):
				loud = maxi(loud, absi(audio._clips[key].data.decode_s16(at)))
			_check(loud > 2500 and loud < 32767, "%s is %d loud" % [key, loud])
		_check(audio._cue({"type": "shot", "kind": "tesla"}) == "tesla", "Wave gun cues remain available")
	var threats = root.get_node_or_null("Module_threats")
	if threats:
		var state := {"hq": Vector2(90, 100), "hostiles": [Vector2(240, 300)]}
		var attack := {"type": "alert", "side": "player", "kind": "attack", "pos": Vector2(50, 300)}
		var hidden := {"type": "alert", "side": "rival", "kind": "lost", "pos": Vector2(700, 600)}
		modules.dispatch("combat", {"events": [attack, hidden]})
		var markers: Array = threats.map_markers(state, threats._until - 1)
		_check(markers.size() == 3 and markers[0].pos == attack.pos, "Show the local warning first")
		_check(markers[1].pos == state.hq and markers[2].pos == state.hostiles[0], "Keep known objectives")
		_check(threats.map_markers(state, threats._until).size() == 2, "Warning expires")
		modules.dispatch("combat", {"events": [attack]})
		modules.dispatch("start", {"mode": "classic", "wave": 1})
		_check(threats.map_markers(state, 0).size() == 2, "Clear warnings on a new game")
	modules.shutdown()
	print("Skirmish modules: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
