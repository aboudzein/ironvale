shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;
// The shield of a Bastion Projector: plates of light that fly in, lock together from the
// rim to the crown, and hold for a while. Hits run over them as rings. What fights under
// it stays easy to see, so a plate is little more than its edge.
//
//   UV.x      0 in the middle of a plate and 1 along its edge
//   UV2       when it locks, 0 at the rim to 1 at the crown, and a number of its own
//   CUSTOM0   the middle of the plate. Its w is 1 for the band of light on the ground
uniform vec3 tint : source_color = vec3(0.25, 0.68, 1.0);
uniform vec3 core : source_color = vec3(0.82, 0.96, 1.0);
uniform float clock;
// Seconds since it went up, and since it began to go out, or a negative number.
uniform float age = 100.0;
uniform float gone = -1.0;
// Where each of the last hits struck, as a place on the unit dome, and when.
uniform vec4 hits[8];
varying flat vec2 self;
varying flat float band;
varying flat float lock;
varying vec3 place;
varying vec3 glance;

void vertex() {
	vec3 middle = CUSTOM0.xyz;
	band = CUSTOM0.w;
	self = UV2;
	place = VERTEX;
	float due = UV2.x * 0.55 + UV2.y * 0.10;
	lock = clamp((age - due) / 0.30, 0.0, 1.0);
	float off = 0.0;
	if (gone >= 0.0) {
		// It goes out from the crown down, one plate after the other.
		off = clamp((gone - (1.0 - UV2.x) * 0.30 - UV2.y * 0.15) / 0.35, 0.0, 1.0);
	}
	if (band < 0.5) {
		float far = 1.0 - lock;
		far = far * far + off * off * 0.6;
		vec3 out_ = normalize(middle * vec3(1.0, 2.2, 1.0));
		float size = mix(1.0, 0.25, clamp(far, 0.0, 1.0));
		float turn = far * 2.2;
		vec3 arm = (VERTEX - middle) * size;
		arm = arm * cos(turn) + cross(out_, arm) * sin(turn) + out_ * dot(out_, arm) * (1.0 - cos(turn));
		VERTEX = middle + arm + out_ * far * 0.45;
	}
	lock *= 1.0 - off;
	glance = normalize((inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	float snap = exp(-pow((age - self.x * 0.55 - self.y * 0.10 - 0.30) * 7.0, 2.0));
	float glow;
	float solid;
	if (band > 0.5) {
		// Where it ends on the ground, with a light that runs around.
		float soft = 1.0 - abs(UV.x * 2.0 - 1.0);
		float run = 0.55 + 0.45 * sin(UV.y * 25.13 - clock * 3.0);
		float on = smoothstep(0.0, 0.35, age) * (gone < 0.0 ? 1.0 : 1.0 - smoothstep(0.1, 0.6, gone));
		glow = soft * soft * (0.55 + 0.6 * run) * on;
		solid = glow * 0.35;
	} else {
		float edge = smoothstep(0.80, 0.97, UV.x);
		float inner = smoothstep(0.35, 1.0, UV.x);
		// Steeper to the eye at the rim, where one looks through more of it.
		float rim = 1.0 - abs(normalize(NORMAL).z);
		float breath = 0.5 + 0.5 * sin(clock * 1.3 + self.y * 40.0);
		glow = edge * (0.30 + 0.35 * rim) + inner * (0.035 + 0.05 * rim) + 0.012 + breath * 0.018;
		// A slow light climbs over it.
		float climb = fract(clock * 0.16) * 1.5 - 0.2;
		glow += exp(-pow((place.y / 0.56 - climb) * 9.0, 2.0)) * (edge * 0.30 + 0.03);
		glow += snap * (0.55 * inner + 0.35);
		for (int i = 0; i < 8; i++) {
			float since = clock - hits[i].w;
			if (since < 0.0 || since > 0.9) {
				continue;
			}
			float away = distance(place, hits[i].xyz);
			float fade = 1.0 - since / 0.9;
			float ring = exp(-pow((away - since * 1.15) * 16.0, 2.0));
			float spot = exp(-away * away * 70.0) * (1.0 - smoothstep(0.0, 0.45, since));
			glow += fade * (ring * (0.35 + edge * 0.5) + spot * 1.3);
		}
		glow *= lock;
		solid = glow * 0.22;
	}
	ALBEDO = mix(tint, core, clamp(glow * 0.75 - 0.15, 0.0, 1.0)) * glow;
	ALPHA = clamp(solid, 0.0, 0.8);
}
