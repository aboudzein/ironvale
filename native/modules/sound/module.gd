extends Node
## Optional synthesized interface and battlefield effects. No audio assets or music.
const RATE := 22050
const VOICES := 10
## Milliseconds before the same effect may start again.
const GAPS := {"flyby": 1100, "flak": 130, "bomb": 90, "siren": 3000, "rotors": 400}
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
		# Signals are notes, so they stand apart from everything that is fired or built.
		"dial": _tune([[523, 0.05], [784, 0.05], [587, 0.05], [880, 0.07]], 0.34),
		"link": _tune([[587, 0.07], [880, 0.07], [1175, 0.24]], 0.40),
		"cut": _tune([[932, 0.05], [466, 0.06], [233, 0.20]], 0.46),
		"found": _tune([[659, 0.06], [988, 0.06], [1319, 0.18]], 0.36),
		"intruder": _tune([[988, 0.09], [0, 0.03], [740, 0.09], [0, 0.03], [988, 0.09], [0, 0.03], [740, 0.14]], 0.46),
		"project": _tune([[392, 0.10], [494, 0.10], [587, 0.10], [784, 0.34]], 0.38),
		"paid": _tune([[1319, 0.05], [1760, 0.22]], 0.30),
		# In the air. Engines are a hiss over a low tone, and each rises or falls its way.
		"siren": _wail(1.9, 420, 760, 2.0),
		"fuel": _tune([[880, 0.08], [0, 0.05], [880, 0.08], [0, 0.05], [587, 0.22]], 0.40),
		"takeoff": _engine(1.25, 70, 210, 0.62, 0.55),
		"rotors": _engine(1.0, 46, 92, 0.45, 0.50, 17.0),
		"touchdown": _engine(0.5, 130, 52, 0.55, 0.12),
		"flyby": _engine(1.15, 260, 74, 0.72, 0.38),
		"bomb": _effect(0.62, 88, 22, 0.86),
		"flak": _effect(0.13, 230, 62, 0.62),
		"skyguard": _engine(0.75, 190, 520, 0.85, 0.10),
		"crash": _engine(1.15, 620, 48, 0.58, 0.72),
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


## Something with an engine: loudest at `peak`, a share of its time. `chop` is how often
## a second its rotor beats the air.
func _engine(duration: float, start: float, end: float, noise: float, peak: float, chop := 0.0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start * 31)
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		hold.phase += TAU * lerpf(start, end, smoothstep(0.0, 1.0, t)) / RATE
		hold.air = lerpf(hold.air, rng.randf_range(-1, 1), lerpf(0.10, 0.45, minf(1.0, t / peak) if t < peak else 1.0 - t))
		var tone: float = sin(hold.phase) + 0.4 * sin(hold.phase * 2.02)
		var beat := 1.0 if chop == 0.0 else 0.45 + 0.55 * pow(absf(sin(PI * chop * i / RATE)), 0.6)
		var swell := smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, 1.0, t))
		return lerpf(tone * 0.7, hold.air * 2.4, noise) * beat * swell)


## Up and down between two pitches, like the siren on a roof.
func _wail(duration: float, low: float, high: float, turns: float) -> AudioStreamWAV:
	return _sample(duration, func(_i: int, t: float, hold: Dictionary) -> float:
		hold.phase += TAU * lerpf(low, high, 0.5 - 0.5 * cos(TAU * turns * t)) / RATE
		return (sin(hold.phase) + 0.35 * sin(hold.phase * 2.0) + 0.18 * sin(hold.phase * 3.0)) * 0.42 * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.8, 1.0, t)))


func _sample(duration: float, wave: Callable) -> AudioStreamWAV:
	var size := int(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(size * 2)
	var hold := {"phase": 0.0, "air": 0.0}
	for i in size:
		pcm.encode_s16(i * 2, clampi(int(wave.call(i, float(i) / size, hold) * 10500), -32768, 32767))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = RATE
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.data = pcm
	return sample


## A few notes in a row, as [pitch, seconds]. A pitch of 0 is a rest.
func _tune(notes: Array, loud: float) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var phase := 0.0
	for i in notes.size():
		var size := int(notes[i][1] * RATE)
		var last := i == notes.size() - 1
		for k in size:
			phase += TAU * notes[i][0] / RATE
			var t := float(k) / size
			# Every note starts and ends in silence, and the last one rings out.
			var envelope := minf(1.0, k / 90.0) * (pow(1.0 - t, 1.8) if last else minf(1.0, (size - k) / 90.0))
			var wave := sin(phase) + 0.28 * sin(phase * 2.0) + 0.10 * sin(phase * 3.0)
			var at := pcm.size()
			pcm.resize(at + 2)
			pcm.encode_s16(at, clampi(int(wave * envelope * loud * 13000 if notes[i][0] else 0.0), -32768, 32767))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = RATE
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.data = pcm
	return sample


func _play(key: String, gain := -6.0) -> void:
	if _muted or AudioServer.get_driver_name() == "Dummy":
		return
	var now := Time.get_ticks_msec()
	# Six bombs are one jet, and a battery of Flak is not a drum roll.
	if now - _last.get(key, -9999) < GAPS.get(key, 60):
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
			# Both sides are told about a trace. It is good news only for the one who
			# found somebody.
			var caught: bool = payload.events.any(func(change: Dictionary) -> bool:
				return change.type == "hack" and change.state == "cut" and change.get("side", "player") == "player")
			for change in payload.events:
				var cue := _cue(change)
				if cue == "found" and caught:
					continue
				if cue == "bomb":
					# The jet is overhead at that moment.
					_play("flyby", -7.0)
				if cue != "":
					_play(cue, -10.0 if change.type == "shot" else (-2.0 if cue == "strike" else -6.0))


# Both sides emit the same events. Never announce the Union's private
# production, power cuts or alerts to the player.
func _cue(change: Dictionary) -> String:
	if change.get("side", "player") != "player" and change.type not in ["shot", "strike", "collapse", "destroy", "war"]:
		return ""
	match change.type:
		"build", "upgrade", "refit", "refitted", "pickup", "clear", "victory", "mended", "taken": return "build"
		"trained": return "squad" if change.kind in ["rifle", "rocket", "engineer", "operator"] else "build"
		"entered", "left": return "squad"
		"built": return "ready"
		"alert": return {"attack": "attack", "breach": "intruder", "traced": "found", "air": "siren", "fuel": "fuel"}.get(change.kind, "")
		"hack": return {"breaking": "dial", "connected": "link", "cut": "cut"}.get(change.state, "")
		"project": return "project"
		"trade": return "paid"
		"power": return "power" if change.low else ""
		"collapse": return "collapse"
		"wave", "war": return "wave"
		"sell": return "select"
		"airborne": return "takeoff" if change.kind == "jet" else "rotors"
		"landed": return "touchdown"
		"armed": return "ready"
		"shot":
			if change.kind in ["tesla", "rifle", "launcher", "bomb", "flak", "skyguard"]:
				return change.kind
			return "launcher" if change.kind == "rocket" else "shot"
		"destroy" when change.get("layer", "") == "air": return "crash"
		"destroy", "truck_lost", "breach", "rival_destroyed": return "destroy"
		"strike", "defeat":
			# In a Skirmish two real jets take off, and their bombs are heard later.
			return "wave" if change.has("ids") else "strike"
	return ""
