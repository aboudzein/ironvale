shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// One opaque material for every model. Forge writes the finish of each facet
// to UV2.x, metric surface coordinates to UV and the panel outline to CUSTOM0.
// Three filtered lookups replace procedural noise so distant detail settles
// into its mipmaps instead of shimmering.

// R: broad staining. G: pitting and chips. BA: fine surface slope.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable, hint_default_white;

varying vec4 panel;
varying vec3 site;
varying float up;

void vertex() {
	panel = CUSTOM0;
	site = VERTEX;
	up = NORMAL.y;
}

// Coverage of a thin line, widened to a pixel and dimmed to match.
float seam(float distance_to, float width, float pixel) {
	float w = max(width, pixel);
	return (1.0 - smoothstep(w * 0.5, w * 1.5, distance_to)) * width / w;
}

vec3 linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	int finish = int(UV2.x + 0.5);
	vec2 px = fwidth(UV);
	float pixel = max(max(px.x, px.y), 0.0001);
	float close = 1.0 - smoothstep(0.006, 0.02, pixel);
	vec4 broad = texture(grain, UV * 0.83);
	vec4 fine = texture(grain, UV * 4.7);
	float run = texture(grain, UV * vec2(4.1, 0.31) + 0.37).r;

	vec2 inset = panel.zw - abs(panel.xy);
	float border = min(inset.x, inset.y);
	float wall = 1.0 - smoothstep(0.25, 0.75, abs(up));
	float sky = smoothstep(0.45, 0.95, up);
	// Splash and dust gather around footings and along the foot of each panel.
	float low = 1.0 - smoothstep(0.02, 0.34, site.y);
	float foot = wall * (1.0 - smoothstep(0.0, 0.085, panel.y + panel.w));
	float stain = smoothstep(0.42, 0.78, run) * wall;
	float grime = clamp(low * (0.3 + broad.r * 0.5) + foot * 0.34, 0.0, 1.0);

	vec3 tint = COLOR.rgb;
	float rough = 0.6;
	float metal = 0.0;
	float bump = 0.1;
	float wear = 0.0;
	float gap = 0.0;
	float rib = 0.0;
	vec3 under = vec3(0.35, 0.34, 0.32);

	if (finish == 0) {
		// Satin enamel over plate. Chalks on top, streaks below, chips on arrises.
		float edge = 1.0 - smoothstep(0.002, 0.015, border + fine.g * 0.009);
		wear = edge * smoothstep(0.4, 0.62, broad.r) * 0.7;
		wear = max(wear, smoothstep(0.76, 0.84, fine.g) * smoothstep(0.55, 0.75, broad.r) * close * 0.6);
		vec2 plate = panel.zw * 2.0;
		vec2 count = max(floor(plate / 0.27 + 0.5), vec2(1.0));
		vec2 cell = plate / count;
		vec2 joint = abs(fract((panel.xy + panel.zw) / cell + 0.5) - 0.5) * cell;
		joint = mix(vec2(1.0), joint, step(vec2(1.5), count));
		gap = seam(min(max(joint.x, 0.02 - inset.x), max(joint.y, 0.02 - inset.y)), 0.0035, pixel) * 0.65;
		tint = mix(tint, vec3(dot(tint, vec3(0.3, 0.55, 0.15))) * 1.12, sky * 0.12 + broad.r * 0.08);
		rough = 0.5 + broad.r * 0.2;
		metal = wear * 0.55;
	} else if (finish == 1) {
		tint *= 0.92 + run * 0.16;
		tint = mix(tint, vec3(0.34, 0.22, 0.14), smoothstep(0.58, 0.8, broad.r * 0.7 + fine.g * 0.3) * 0.42);
		rough = 0.37 + broad.r * 0.24;
		metal = 0.58;
	} else if (finish == 2) {
		wear = (1.0 - smoothstep(0.001, 0.009, border)) * smoothstep(0.4, 0.7, broad.r) * 0.34;
		rough = 0.56 + fine.g * 0.18;
		metal = 0.28;
	} else if (finish == 3) {
		rough = 0.94;
		bump = 0.05;
	} else if (finish == 4) {
		// Precast bays with dark joints, pitting and rain marks.
		vec2 joint = abs(fract(UV / 0.31 + 0.5) - 0.5) * 0.31;
		gap = seam(min(joint.x, joint.y), 0.0035, pixel) * 0.5;
		tint *= 0.72 + broad.r * 0.34;
		tint *= 1.0 - smoothstep(0.66, 0.84, fine.g) * 0.2 * close;
		rough = 0.88;
		bump = 0.2;
	} else if (finish == 5) {
		tint *= 0.8 + 0.35 * clamp((panel.y + panel.w) / max(panel.w * 2.0, 0.001), 0.0, 1.0);
		rough = 0.11 + broad.r * 0.08 + grime * 0.3;
		metal = 0.35;
		bump = 0.0;
		grime *= 0.4;
	} else if (finish == 7) {
		tint *= 0.8 + broad.r * 0.28 + fine.g * 0.12;
		rough = 0.93;
		bump = 0.24;
	} else if (finish == 8) {
		// Trapezoidal cladding: resolved as relief nearby, a flat average far away.
		float resolved = 1.0 - smoothstep(0.006, 0.014, px.x);
		float wave = sin(UV.x * 205.0);
		rib = clamp(wave * 1.8, -1.0, 1.0) * (1.0 - smoothstep(0.75, 1.0, abs(sin(UV.x * 102.5 + 0.785)) )) * resolved;
		tint *= 1.0 + wave * 0.1 * resolved;
		vec2 lap = abs(fract(UV.yy / 0.3 + 0.5) - 0.5) * 0.3;
		gap = seam(lap.y, 0.003, pixel) * 0.4;
		tint = mix(tint, vec3(0.33, 0.2, 0.12), smoothstep(0.55, 0.8, broad.r) * (0.12 + stain * 0.3));
		rough = 0.52 + broad.r * 0.18;
		metal = 0.25;
	}

	float lamp = 1.0 - COLOR.a;
	if (lamp < 0.05) {
		float keep = finish == 3 || finish == 5 ? 0.4 : 1.0;
		tint = mix(tint, under, wear);
		tint *= 1.0 - gap;
		tint *= mix(1.0, 0.86 + broad.r * 0.24 + (fine.g - 0.5) * 0.12 * close, keep);
		tint *= 1.0 - stain * 0.13 * keep;
		tint = mix(tint, vec3(0.38, 0.335, 0.27), grime * 0.42 * keep);
		// Sun and sky together exceed unity. Seat pigments below the terrain highlights.
		tint *= 0.76;
		rough = mix(rough, 0.92, grime * 0.6);
		lamp = 0.0;
	} else {
		// Light sits behind a diffuser, so its rim falls off slightly.
		rough = 0.24;
		bump = 0.0;
		lamp *= 0.72 + 0.28 * smoothstep(0.0, 0.014, border);
	}
	vec2 slope = (fine.ba - 0.5) * bump * close + vec2(rib * 0.42, 0.0);
	NORMAL = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);

	tint = clamp(tint, vec3(0.0), vec3(1.0));
	vec3 base = OUTPUT_IS_SRGB ? tint : linear(tint);
	ALBEDO = base * (1.0 - lamp * 0.6);
	METALLIC = metal * (1.0 - grime * 0.6);
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	EMISSION = base * lamp * 0.95;
}
