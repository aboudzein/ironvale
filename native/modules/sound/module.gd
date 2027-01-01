extends Node
## Optional synthesized interface and battlefield effects. No audio assets or music.
const RATE := 22050
const VOICES := 10
var _clips := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _muted := false
var _last := {}


func _ready() -> void:
	add_to_group("ironvale_audio")
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	_clips = {
		"select": _effect(0.055, 820, 520, 0.08),
		"error": _effect(0.17, 160, 87, 0.15),
		"build": _effect(0.21, 170, 590, 0.26),
		"wave": _effect(0.42, 150, 310, 0.08),
		"shot": _effect(0.18, 135, 35, 0.55),
		"tesla": _effect(0.16, 1200, 110, 0.35),
		"destroy": _effect(0.40, 94, 27, 0.80),
		"strike": _effect(0.72, 118, 24, 0.68),
		"ready": _effect(0.32, 480, 1480, 0.02),
		"attack": _effect(0.51, 1140, 590, 0.07),
		"power": _effect(0.65, 460, 47, 0.19),
		"collapse": _effect(1.05, 105, 18, 0.87),
		"rifle": _effect(0.09, 720, 113, 0.91),
		"launcher": _effect(0.36, 280, 75, 0.72),
		"squad": _effect(0.13, 340, 560, 0.37),
	}


func _effect(duration: float, start: float, end: float, noise: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start * 17)
	var size := int(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(size * 2)
	var phase := 0.0
	var rumble := 0.0
	for i in size:
		var t := float(i) / size
		phase += TAU * lerpf(start, end, sqrt(t)) / RATE
		rumble = lerpf(rumble, rng.randf_range(-1, 1), 0.24)
		var wave := lerpf(sin(phase), 2.5 * rumble, noise)
		var envelope := minf(1, i / 64.0) * pow(1.0 - t, 2.4)
		pcm.encode_s16(i * 2, clampi(int(wave * envelope * 10500), -32768, 32767))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = RATE
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.data = pcm
	return sample


func _play(key: String, gain := -6.0) -> void:
	if _muted or AudioServer.get_driver_name() == "Dummy":
		return
	var now := Time.get_ticks_msec()
	if now - _last.get(key, -1000) < 60:
		return
	_last[key] = now
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _clips[key]
	voice.volume_db = gain
	voice.play()


func on_event(event: String, payload: Dictionary) -> void:
	match event:
		"mute", "start":
			_muted = payload.get("muted", _muted)
			for voice in _voices:
				voice.stop()
			_last.clear()
		"cue": _play(payload.name, -12.0)
		"combat":
			for change in payload.events:
				var cue := _cue(change)
				if cue != "":
					_play(cue, -10.0 if change.type == "shot" else (-2.0 if cue == "strike" else -6.0))


# Both sides emit the same events. Never announce the Union's private
# production, power cuts or alerts to the player.
func _cue(change: Dictionary) -> String:
	if change.get("side", "player") != "player" and change.type not in ["shot", "strike", "collapse", "destroy", "war"]:
		return ""
	match change.type:
		"build", "upgrade", "refit", "refitted", "pickup", "clear", "victory", "mended", "taken": return "build"
		"trained": return "squad" if change.kind in ["rifle", "rocket", "engineer"] else "build"
		"entered", "left": return "squad"
		"built": return "ready"
		"alert": return "attack" if change.kind == "attack" else ""
		"power": return "power" if change.low else ""
		"collapse": return "collapse"
		"wave", "war": return "wave"
		"sell": return "select"
		"shot": return change.kind if change.kind in ["tesla", "rifle", "launcher"] else "shot"
		"destroy", "truck_lost", "breach", "rival_destroyed": return "destroy"
		"strike", "defeat": return "strike"
	return ""
