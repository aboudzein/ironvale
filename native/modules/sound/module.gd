extends Node
## Optional synthesized interface and battlefield effects. No audio assets or music.
const RATE := 22050
const VOICES := 10
## Milliseconds before the same effect may start again.
const GAPS := {"flyby": 1100, "flak": 130, "bomb": 90, "siren": 3000, "rotors": 400, "bell": 3000, "horn": 1500, "engines": 1500, "sonar": 900, "torpedo": 150, "ramp": 500,
	"doom": 1500, "omen": 1500, "roar": 1500, "held": 140, "dart": 90, "dome": 300}
## Everything else plays at -6 dB, and a shot at -10.
const LOUD := {"strike": -2.0, "impact": -3.0, "meltdown": -3.0, "doom": -4.0, "omen": -7.0, "roar": -8.0, "held": -12.0, "count": -9.0}
## The loudest the two blasts ever get, out of 32767.
const CEILING := 28500.0
var _clips := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _muted := false
var _volume := 1.0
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
		# At sea. The bell warns of ships. A siren always means aircraft.
		"horn": _horn(1.7, 98),
		"engines": _engine(1.6, 34, 58, 0.34, 0.45, 9.0),
		"bell": _bell([0.0, 0.24, 0.72, 0.96], 1.9, 830),
		"sonar": _ping(1.3, 1480),
		"torpedo": _engine(0.85, 150, 380, 0.90, 0.16, 26.0),
		"ramp": _bell([0.0, 0.11], 0.5, 176),
		"founder": _groan(1.9),
		# The two that are heard everywhere, whoever they hit.
		"impact": _blast(3.2, false),
		"meltdown": _blast(3.4, true),
		# Strategic weapons. Two hard tones that take turns mean one thing only: a missile
		# is on its way to the player.
		"doom": _alarm(2.8, 784, 554, 0.28),
		"omen": _toll(2.1),
		"roar": _roar(3.4),
		"stopped": _volley(1.9, 3, 0.64),
		"dart": _volley(0.62, 1, 0.17),
		"scan": _sweep(1.5),
		"dome": _locks(1.25),
		"held": _glass(0.42),
		"count": _tune([[1568, 0.05], [0, 0.09], [1568, 0.07]], 0.34),
		"primed": _tune([[294, 0.13], [440, 0.13], [587, 0.42]], 0.46),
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


## Two deep pipes a fifth apart that start and stop together.
func _horn(duration: float, pitch: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, _hold: Dictionary) -> float:
		var at := TAU * i / RATE
		var wave := 0.0
		for k: int in [1, 2, 3, 4, 5]:
			wave += (sin(at * pitch * k) + 0.8 * sin(at * pitch * 1.503 * k)) / k
		return wave * 0.52 * smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.82, 1.0, t)))


## Strokes on bronze or on steel. The high partials die first, and one that can't be
## heard any more isn't worked out.
func _bell(strokes: Array, duration: float, pitch: float) -> AudioStreamWAV:
	var ring := PackedFloat32Array()
	ring.resize(int(duration * RATE))
	for partial: Array in [[0.5, 0.35, 2.6], [1.0, 1.0, 3.2], [1.19, 0.5, 4.0], [2.0, 0.55, 6.0], [2.74, 0.4, 9.0], [4.07, 0.25, 16.0]]:
		var step: float = TAU * pitch * partial[0] / RATE
		var fade := exp(-float(partial[2]) / RATE)
		var level: float = partial[1]
		for i in mini(ring.size(), int(5.0 / partial[2] * RATE)):
			ring[i] += sin(step * i) * level
			level *= fade
	return _sample(duration, func(i: int, t: float, _hold: Dictionary) -> float:
		var wave := 0.0
		for stroke: float in strokes:
			var at := i - int(stroke * RATE)
			if at >= 0:
				wave += ring[at]
		return wave * 0.42 * (1.0 - smoothstep(0.85, 1.0, t)))


## One clear note, and the same one coming back from far away.
func _ping(duration: float, pitch: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, _hold: Dictionary) -> float:
		var age := t * duration
		var echo := age - 0.46
		var level := minf(1.0, age * 400.0) * exp(-age * 7.0) + (0.34 * minf(1.0, echo * 60.0) * exp(-echo * 5.0) if echo > 0.0 else 0.0)
		return sin(TAU * pitch * i / RATE) * level * 0.9 * (1.0 - smoothstep(0.99, 1.0, t)))


## Plates that tear: a blow, then steel that gives way in jerks.
func _groan(duration: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1912
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var age := t * duration
		var jerk := 0.5 + 0.5 * sin(TAU * (2.3 * age + 0.6 * sin(age * 7.0)))
		hold.phase += TAU * (lerpf(128.0, 52.0, t) + 34.0 * jerk) / RATE
		hold.air = lerpf(hold.air, rng.randf_range(-1, 1), 0.16)
		var steel: float = sin(hold.phase + 2.2 * sin(hold.phase * 1.41)) * (0.25 + 0.75 * jerk) * smoothstep(0.05, 0.3, t)
		var blow: float = (sin(TAU * 46.0 * i / RATE) + hold.air * 2.6) * exp(-age * 5.0)
		return (steel * 0.62 + blow * 0.8 + hold.air * 0.5) * smoothstep(0.0, 0.002, age) * (1.0 - smoothstep(0.55, 1.0, t)))


## A crack, a blow that goes on falling, and a rumble that rolls away over the land. A
## reactor first hums up for half a second and crackles, and its thunder is thinner.
## These are the longest sounds here and have no high notes, so they get half the samples.
func _blast(duration: float, reactor: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 if reactor else 41
	var rate := RATE / 2
	var size := int(duration * rate)
	var pcm := PackedByteArray()
	pcm.resize(size * 2)
	var fuse := 0.5 if reactor else 0.0
	var phase := 0.0
	var air := 0.0
	for i in size:
		var age := float(i) / rate - fuse
		var noise := rng.randf_range(-1, 1)
		var wave := 0.0
		if age < 0.0:
			var up := 1.0 + age / fuse
			phase += TAU * lerpf(95.0, 760.0, up * up) / rate
			wave = (sin(phase) + 0.5 * sin(phase * 1.51)) * 0.5 * up
			if sin(i * 0.022) * sin(i * 0.0074) > 0.55:
				wave += noise * 0.5 * up
		else:
			var early := exp(-age * 4.0)
			air = lerpf(air, noise, 0.11 + 0.65 * early * early)
			phase += TAU * (26.0 + 74.0 * early) / rate
			wave = (sin(phase) + 0.35 * sin(phase * 2.0)) * 1.2 * exp(-age * 1.7)
			wave += air * (1.4 * early + 5.5 * exp(-age * 0.95) * minf(1.0, age * 5.0) * (0.65 + 0.35 * sin(age * 11.0 + sin(age * 4.3) * 2.0)))
			if reactor:
				wave += sin(age * (2400.0 - 300.0 * age)) * exp(-age * 3.5) * 0.28
			wave *= minf(1.0, age * 900.0) * minf(1.0, (size - 1 - i) / (0.9 * rate))
		# The first blow is more than a sample can hold. Round it off, because cutting it
		# flat would crackle.
		pcm.encode_s16(i * 2, int(CEILING * tanh(wave * 12500.0 / CEILING)))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = rate
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.data = pcm
	return sample


## Two hard tones in turn, like a horn in a bunker.
func _alarm(duration: float, high: float, low: float, turn: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var age := float(i) / RATE
		var beat := fposmod(age, turn) / turn
		hold.phase += TAU * (high if int(age / turn) % 2 == 0 else low) / RATE
		var wave: float = tanh(2.6 * sin(hold.phase)) + 0.5 * tanh(3.0 * sin(hold.phase * 0.5)) + 0.25 * sin(hold.phase * 3.0)
		return wave * 1.25 * smoothstep(0.0, 0.05, beat) * (1.0 - smoothstep(0.90, 1.0, beat)) * (1.0 - smoothstep(0.90, 1.0, t)))


## Something very large begins: two low tones that don't go together, and the second
## lies lower than the first.
func _toll(duration: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var second := t >= 0.45
		var part := (t - 0.45) / 0.55 if second else t / 0.45
		hold.phase += TAU * (87.0 if second else 110.0) / (RATE / 2)
		var growl: float = sin(hold.phase) + 0.7 * sin(hold.phase * 1.06) + 0.55 * sin(hold.phase * 2.83) + 0.3 * sin(hold.phase * 4.0)
		return growl * 0.95 * (0.8 + 0.2 * sin(TAU * 9.0 * i / (RATE / 2))) * smoothstep(0.0, 0.07, part) * (1.0 - smoothstep(0.55, 1.0, part)), RATE / 2)


## A rocket engine that climbs away: a deep rush that crackles, and then only distance.
func _roar(duration: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1977
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		hold.air = lerpf(hold.air, rng.randf_range(-1, 1), lerpf(0.30, 0.05, t))
		hold.phase += TAU * lerpf(58.0, 34.0, t) / (RATE / 2)
		var age := t * duration
		var crackle := 0.75 + 0.25 * sin(age * 61.0 + 3.0 * sin(age * 23.0))
		return (hold.air * lerpf(3.4, 6.5, t) * crackle + sin(hold.phase) * 0.8) * smoothstep(0.0, 0.06, t) * pow(1.0 - t, 1.3) * 0.95, RATE / 2)


## So many darts out of their tubes, and the blow where they meet something after `meets`
## seconds. Three of them meet something big.
func _volley(duration: float, darts: int, meets: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + darts
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var age := t * duration
		hold.air = lerpf(hold.air, rng.randf_range(-1, 1), 0.55 if age < meets else maxf(0.06, 0.5 - (age - meets) * 1.2))
		var wave := 0.0
		for k in darts:
			var gone := age - k * 0.06
			if gone > 0.0 and gone < meets:
				wave += (hold.air * 1.5 + 0.22 * sin(TAU * (520.0 + 900.0 * gone) * gone)) * minf(1.0, gone * 90.0) * pow(1.0 - gone / meets, 1.5) / sqrt(darts)
		if age > meets:
			var since := age - meets
			var big := 1.0 if darts > 1 else 0.55
			wave += (hold.air * 3.4 + sin(TAU * lerpf(120.0, 42.0, minf(1.0, since * 3.0)) * since)) * big * minf(1.0, since * 400.0) * exp(-since * (4.2 if darts > 1 else 11.0))
		return wave * 0.85 * (1.0 - smoothstep(0.85, 1.0, t)), RATE / 2)


## Far above somebody looks down: a shimmer that rises, and one clear answer.
func _sweep(duration: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var age := float(i) / RATE
		hold.phase += TAU * lerpf(310.0, 1240.0, t * t) / RATE
		var shimmer: float = (sin(hold.phase) + 0.6 * sin(hold.phase * 1.5) + 0.4 * sin(hold.phase * 2.01)) * (0.55 + 0.45 * sin(age * 84.0)) * sin(PI * minf(1.0, t / 0.72))
		var after := age - duration * 0.62
		var answer := sin(TAU * 1865.0 * age) * minf(1.0, after * 300.0) * exp(-after * 6.0) if after > 0.0 else 0.0
		return (shimmer * 0.42 + answer * 0.55) * (1.0 - smoothstep(0.92, 1.0, t)))


## Plates that lock one after the other, faster and faster, over a hum that stays.
func _locks(duration: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, hold: Dictionary) -> float:
		var age := float(i) / RATE
		var wave := 0.0
		for k in 11:
			var since := age - 0.62 * (1.0 - pow(1.0 - k / 11.0, 1.7))
			if since > 0.0 and since < 0.09:
				wave += sin(TAU * (900.0 + 85.0 * k) * since) * exp(-since * 60.0) * minf(1.0, since * 2500.0) * 0.75
		hold.phase += TAU * lerpf(150.0, 196.0, smoothstep(0.0, 0.55, t)) / RATE
		var hum: float = sin(hold.phase) + 0.6 * sin(hold.phase * 1.5) + 0.35 * sin(hold.phase * 3.0)
		return wave + hum * 0.42 * smoothstep(0.05, 0.55, t) * (1.0 - smoothstep(0.62, 1.0, t)))


## A hit that a shield gives back.
func _glass(duration: float) -> AudioStreamWAV:
	return _sample(duration, func(i: int, t: float, _hold: Dictionary) -> float:
		var age := float(i) / RATE
		return (sin(TAU * 1730.0 * age) * exp(-age * 15.0) + 0.6 * sin(TAU * 2610.0 * age) * exp(-age * 22.0) + 0.5 * sin(TAU * 430.0 * age) * exp(-age * 18.0)) \
			* minf(1.0, age * 900.0) * 0.62 * (1.0 - smoothstep(0.9, 1.0, t)))


## Deep and long ones get half the samples, or they would hold up the start of the game.
func _sample(duration: float, wave: Callable, rate := RATE) -> AudioStreamWAV:
	var size := int(duration * rate)
	var pcm := PackedByteArray()
	pcm.resize(size * 2)
	var hold := {"phase": 0.0, "air": 0.0}
	for i in size:
		pcm.encode_s16(i * 2, clampi(int(wave.call(i, float(i) / size, hold) * 10500), -32768, 32767))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = rate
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
	if _muted or _volume <= 0.0 or AudioServer.get_driver_name() == "Dummy":
		return
	var now := Time.get_ticks_msec()
	# Six bombs are one jet, and a battery of Flak is not a drum roll.
	if now - _last.get(key, -9999) < GAPS.get(key, 60):
		return
	_last[key] = now
	# A whole base falling makes many small sounds. None of them cuts off the big one.
	while _voices[_next].playing and _grand(_voices[_next].stream) and _voices.any(_lesser):
		_next = (_next + 1) % VOICES
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _clips[key]
	voice.volume_db = gain + linear_to_db(_volume * _volume)
	voice.play()


func _lesser(voice: AudioStreamPlayer) -> bool:
	return not voice.playing or not _grand(voice.stream)


func _grand(clip: AudioStream) -> bool:
	return clip in [_clips.impact, _clips.meltdown, _clips.doom]


func on_event(event: String, payload: Dictionary) -> void:
	match event:
		"mute", "start":
			_muted = payload.get("muted", _muted)
			for voice in _voices:
				voice.stop()
			_last.clear()
		"volume": _volume = clampf(payload.get("effects", 1.0), 0.0, 1.0)
		"cue": _play(payload.name, -12.0)
		"combat":
			# Both sides are told about a trace. It is good news only for the one who
			# found somebody.
			var caught: bool = payload.events.any(func(change: Dictionary) -> bool:
				return change.type == "hack" and change.state == "cut" and change.get("side", "player") == "player")
			for change in payload.events:
				# A ship leaving the slip also completes its training.
				if change.type == "trained" and payload.events.any(func(other: Dictionary) -> bool:
					return other.type == "launched" and other.id == change.id):
					continue
				var cue := _cue(change, payload.events)
				if cue == "found" and caught:
					continue
				if cue == "bomb":
					# The jet is overhead at that moment.
					_play("flyby", -7.0)
				if cue == "horn":
					_play("engines", -11.0)
				if cue != "":
					_play(cue, -10.0 if change.type == "shot" else LOUD.get(cue, -6.0))


# Both sides emit the same events. Never announce the Union's private
# production, power cuts or alerts to the player.
func _cue(change: Dictionary, events: Array = []) -> String:
	if change.type == "surfaced":
		# Either side's sonar has found somebody. One that fires gives itself away, and
		# its torpedo says so.
		return "sonar" if change.why == "sonar" else ""
	if change.get("side", "player") != "player" and change.type not in ["shot", "strike", "collapse", "destroy", "war", "impact", "meltdown"]:
		return ""
	match change.type:
		"build", "upgrade", "refit", "refitted", "pickup", "clear", "victory", "mended", "taken": return "build"
		"trained": return "squad" if change.kind in ["rifle", "rocket", "engineer", "operator"] else "build"
		"entered", "left": return "squad"
		"built": return "ready"
		"alert": return {"attack": "attack", "breach": "intruder", "traced": "found", "air": "siren", "fuel": "fuel", "sea": "bell", "silo": "omen", "fired": "doom"}.get(change.kind, "")
		"hack": return {"breaking": "dial", "connected": "link", "cut": "cut"}.get(change.state, "")
		"project": return "project"
		"trade": return "paid"
		"power": return "power" if change.low else ""
		"collapse": return "collapse"
		"impact", "meltdown": return change.type
		"fired": return "roar"
		"silo":
			if change.left > 0:
				return "count"
			# The other side's ready missile already has its own warning.
			if events.any(func(other: Dictionary) -> bool:
					return other.type == "alert" and other.get("kind") == "silo" and other.get("side") == "player" and other.get("id") == change.get("id")):
				return ""
			return "primed"
		"intercepted": return "stopped" if change.what == "missile" else "dart"
		"scan", "dome", "held": return change.type
		"wave", "war": return "wave"
		"sell": return "select"
		"airborne": return "takeoff" if change.kind == "jet" else "rotors"
		"landed": return "touchdown"
		"launched": return "horn"
		"boarded", "ashore": return "ramp"
		"armed": return "ready"
		"shot":
			if change.kind in ["tesla", "rifle", "launcher", "bomb", "flak", "skyguard", "torpedo"]:
				return change.kind
			return "launcher" if change.kind == "rocket" else "shot"
		"destroy" when change.get("layer", "") == "air": return "crash"
		"destroy" when change.get("layer", "") == "sea": return "founder"
		"destroy", "truck_lost", "breach", "rival_destroyed": return "destroy"
		"strike", "defeat":
			# In a Skirmish two real jets take off, and their bombs are heard later.
			return "wave" if change.has("ids") else "strike"
	return ""
