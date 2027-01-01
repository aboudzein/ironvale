// The life of a building, added to the end of the enamel's fragment function by
// coat.gd. Everything here reads instance uniforms, so one material serves every
// building that is rising, burnt, dark or fallen.
//
//   hurt.x  soot, 0 to 1           works.x  panels are fitted up to this height
//   hurt.y  collapse, 0 to 1       works.y  bare steel stands up to this height
//   hurt.z  lights out, 0 to 1     works.z  0 finished shape over its own steel,
//   hurt.w  embers, 0 to 1                  1 only what is left above works.x,
//                                           2 temporary works between the two
//   body.x  roof height in metres  works.w  painted up to this height
//   body.y  size of a broken block
//   body.z  worn away to the ground, 0 to 1
//   body.w  rust and black iron instead of pale steel, 0 or 1
//
// Heights are metres above the field. fract and sin give the same picture for the
// same numbers, so a loaded or paused game shows what it showed before.

	// It runs down the walls in streaks, so height barely moves the pattern.
	float soot = texture(grain, stand.xz * 0.47 + stand.y * 0.11).r * 0.7 + texture(grain, stand.xz * 1.7 - stand.y * 0.45).g * 0.3;

	if (works.y < 90.0) {
		// Panels go up one at a time, so the working edge steps from bay to bay.
		vec3 bay = floor((stand + up * 0.02) * vec3(4.3, 7.0, 4.3));
		float bid = fract(sin(dot(bay, vec3(12.9898, 39.425, 78.233))) * 43758.5453);
		float clad = works.x + (bid - 0.5) * 0.16 * smoothstep(0.10, 0.26, works.x);
		if (works.z > 1.5) {
			if (stand.y < works.x || stand.y > works.y) {
				discard;
			}
		} else if (works.z > 0.5) {
			if (stand.y <= clad) {
				discard;
			}
		} else if (stand.y > clad) {
			// The building's own edges stand as girders before its panels arrive.
			vec2 rim = panel.zw - abs(panel.xy);
			float wide = max(0.011, pixel * 0.95);
			float edge = min(rim.x, rim.y);
			if (panel.z > 100.0) {
				edge = min(rim.y, abs(fract(UV.x / 0.17) - 0.5) * 0.17);
			}
			// Long spans carry studs at the pitch of the cladding.
			vec2 pitch = abs(fract(panel.xy / 0.31 + 0.5) - 0.5) * 0.31;
			float stud = mix(1.0, min(pitch.x, pitch.y), step(0.20, min(panel.z, panel.w)));
			bool scrap = min(panel.z, panel.w) < 0.026;
			if (stand.y > works.y || scrap || (edge > wide && stud > wide * 0.55)) {
				discard;
			}
			ALBEDO = mix(vec3(0.40, 0.42, 0.43), vec3(0.30, 0.135, 0.08), body.w) * (0.75 + 0.5 * broad.r);
			METALLIC = 0.35;
			ROUGHNESS = 0.55;
			EMISSION = vec3(0.0);
			lamp = 0.0;
		}
		if (works.z < 0.5 && stand.y > works.w + (bid - 0.5) * 0.10 && stand.y <= clad) {
			// Fresh panels wear zinc primer until the painters reach them.
			float grey = dot(ALBEDO, vec3(0.3, 0.55, 0.15));
			vec3 primer = mix(vec3(0.46, 0.47, 0.43), vec3(0.27, 0.215, 0.19), body.w);
			ALBEDO = mix(primer * (0.45 + grey * 1.5), ALBEDO, 0.14);
			EMISSION = vec3(0.0);
			METALLIC *= 0.5;
			lamp = 0.0;
		}
	}

	if (hurt.z > 0.0) {
		// Without current the panes go black and the whole shape loses its sheen.
		float sum = dot(ALBEDO, vec3(0.3, 0.55, 0.15));
		ALBEDO = mix(ALBEDO, mix(vec3(sum), ALBEDO, 0.45) * vec3(0.40, 0.44, 0.54), hurt.z);
		ALBEDO = mix(ALBEDO, vec3(0.012, 0.015, 0.022), hurt.z * step(0.05, lamp));
		EMISSION *= 1.0 - hurt.z;
		METALLIC *= 1.0 - hurt.z * 0.7;
	}

	float burnt = smoothstep(0.70 - hurt.x * 0.36, 0.86 - hurt.x * 0.34, soot) * min(hurt.x * 2.5, 1.0);
	ALBEDO *= 1.0 - 0.88 * burnt;
	EMISSION *= 1.0 - 0.7 * burnt;
	if (hurt.w > 0.0) {
		// Hot cracks breathe where the soot is thickest.
		float vein = abs(texture(grain, UV * 1.3).g - 0.5) + abs(broad.r - 0.5) * 0.25;
		float crack = (1.0 - smoothstep(0.010, 0.050, vein)) * smoothstep(0.35, 0.9, burnt);
		// Too fine for the normal view, where the same heat shows as dull patches.
		crack = mix(crack, 0.30 * smoothstep(0.62, 0.78, soot) * burnt, smoothstep(0.004, 0.009, pixel));
		float breath = 0.65 + 0.35 * sin(beat * 3.1 + stand.x * 5.0 + stand.z * 7.0);
		EMISSION += vec3(1.0, 0.23, 0.03) * crack * breath * hurt.w * 1.2;
	}

	if (hurt.y > 0.0) {
		// Walls break in blocks, each split along a slant. A roof that has come
		// down leaves only the stumps between them.
		float tall = body.x / 1.3;
		vec2 block = stand.xz * body.y;
		vec2 id = floor(block);
		float chance = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
		float mass = texture(grain, (id + 0.5) / body.y * 0.36).r;
		float slant = dot(fract(block) - 0.5, vec2(chance - 0.5, 0.6 - chance)) * 0.16;
		float top = (0.13 + 0.62 * smoothstep(0.42, 0.72, mass) * (0.45 + 0.75 * chance)) * tall + slant;
		// Blocks let go one after another.
		float gone = smoothstep(chance * 0.35, 0.65 + chance * 0.35, hurt.y);
		top = mix((2.8 + slant * 4.0) * tall, top, mix(smoothstep(0.0, 1.0, hurt.y), gone, step(8.0, body.y)));
		// In the end the last stumps wear away into the ground.
		top *= 1.0 - body.z;
		if (stand.y > top || stand.y < 0.002) {
			discard;
		}
		// Pale ash settles on whatever still faces the sky.
		ALBEDO = mix(ALBEDO, vec3(0.105, 0.098, 0.092) * (0.6 + 0.8 * soot), hurt.y * smoothstep(0.35, 0.8, up) * 0.85);
		EMISSION *= 1.0 - hurt.y;
		EMISSION += vec3(1.0, 0.25, 0.04) * (1.0 - smoothstep(0.0, 0.045, top - stand.y)) * (1.35 - 1.13 * hurt.y)
			* step(0.15, stand.y) * (1.0 - body.z);
		if (!FRONT_FACING) {
			ALBEDO = vec3(0.020, 0.017, 0.016);
			EMISSION *= 0.4;
		}
	}
