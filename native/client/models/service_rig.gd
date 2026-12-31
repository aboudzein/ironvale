extends "res://client/models/forge.gd"
## Retractable service rig. One mesh shared by all installations of each kind.

func rails() -> void:
	for s: int in [-1, 1]:
		var z := s * 0.96
		box(Vector3(0, 0.055, z), Vector3(2.20, 0.09, 0.103), DARK, 0.021)
		for side: int in [-1, 1]:
			var foot := Vector3(side, 0.038, z)
			box(foot, Vector3(0.24, 0.076, 0.24), RUBBER, 0.038)
			box(foot + Y * 0.061, Vector3(0.198, 0.073, 0.185), OCHRE, 0.026)
			drum(foot + Y * 0.132, 0.071, 0.092, DECK)
			drum(foot + Y * 0.199, 0.06, 0.042, ALLOY)
			for i in 4:
				var pin := foot + Vector3(0.07 * (1 if i%2 else -1), 0.104, 0.066 * (1 if i>1 else -1))
				drum(pin, 0.011, 0.012, PALE, 6)


func mast() -> void:
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var p := Vector3(sx, 0, sz * 0.96)
			for side: int in [-1, 1]:
				var edge := p + Vector3(side * 0.038,0,0)
				bar(edge, edge + Y, 0.025, ALLOY)
			for i in 7:
				var low := p + Y * (i / 7.0)
				var crossbar := X * (0.039 if i % 2 else -0.039)
				bar(low + crossbar, low - crossbar + Y / 7.0, 0.017, STEEL)
			box(p + Y, Vector3(0.118,0.062,0.119), BRASS, 0.018)
			drum(p + Y * 1.048, 0.03, 0.043, lens(BEACON), 8)


func platform() -> void:
	# A pair of one-sided galleries leave the loading bay open.
	for side: int in [-1, 1]:
		var x := side * 1.038
		var base := Vector3(x,0,0)
		box(base, Vector3(0.145,0.052,2.067), DECK, 0.012)
		for i in 16:
			var p := base + Z * ((i - 7.5) * 0.124)
			box(p + Y * 0.029, Vector3(0.126,0.012,0.097), STEEL)
			box(p + X * (side * 0.078), Vector3(0.013,0.054,0.123), BRASS if i%2 else BLACK)
		for i in 5:
			var post := base + Vector3(side * 0.066, 0, (i - 2) * 0.48)
			bar(post, post + Y * 0.141, 0.012, BRASS)
		var top := base + Vector3(side * 0.066,0.143,0)
		bar(top - Z * 0.965, top + Z * 0.965, 0.015, BRASS)
		for sz: int in [-1,1]:
			var joint := base + Z * (sz * 0.96)
			box(joint, Vector3(0.16,0.15,0.17), OCHRE, 0.025)
			box(joint + Y * 0.081, Vector3(0.119,0.039,0.129), DARK, 0.01)


func carriage() -> void:
	box(Vector3.ZERO, Vector3(0.169, 0.104, 0.267), DARK, 0.026)
	box(Y * 0.078, Vector3(0.139, 0.09, 0.205), BRASS, 0.021)
	grate(Y * 0.125,0.102,0.164,5)
	var elbow := Vector3(-0.12,0.215,0)
	var head := Vector3(-0.218,0.039,0)
	bar(Y * 0.083,elbow,0.052,OCHRE)
	tube(elbow - Z*0.049, elbow + Z*0.049,0.043, STEEL)
	bar(elbow,head,0.042,BRASS)
	tube(head, Vector3(-0.285,0.016,0),0.022,BLACK,8,0.011)
	drum(Vector3(-0.29,0.017,0),0.019,0.038,lens(CYAN),8)


func spatter() -> void:
	for i in 13:
		var at := Vector3(0.01,i * 0.005,0)
		var ray := Vector3(0.14 + 0.10 * sin(i*3.7), 0.14 * sin(i * 2.8), 0.16 * cos(i * 1.74))
		bar(at + ray * (0.12 + i * 0.055), at + ray, 0.006, lens(WHITE_LIGHT if i % 3 else BRASS))
