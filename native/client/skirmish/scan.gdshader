shader_type canvas_item;
render_mode unshaded, blend_add;
// The beam of a scan, the ring that opens the fog, and the line that sweeps the circle
// while it lasts. All of it in the pixels of the screen.
uniform vec2 corner;
uniform vec2 extent;
uniform vec2 middle;
uniform float reach;
// How flat a circle on the ground looks.
uniform float flat_ = 0.72;
uniform float open;
uniform float age;
uniform float gone = -1.0;
uniform bool whole;
uniform float clock;

void fragment() {
	// A quad counts its height from below.
	vec2 at = corner + vec2(UV.x, 1.0 - UV.y) * extent;
	vec2 off = (at - middle) / vec2(reach, reach * flat_);
	float r = length(off);
	float pixel = 1.0 / reach;
	float fade = gone < 0.0 ? 1.0 : clamp(1.0 - gone / 0.7, 0.0, 1.0);
	float glow = 0.0;
	// The ring is where the fog lifts, and then it stays as the edge.
	float front = whole ? 1.0 : open;
	float moving = whole ? 1.0 : 1.0 - smoothstep(0.85, 1.0, open);
	float line = exp(-pow((r - front) / (pixel * 2.2), 2.0));
	float wash = (1.0 - smoothstep(0.0, 1.0, (front - r) * (whole ? 9.0 : 4.0))) * step(r, front);
	glow += line * mix(0.45, 1.0, moving) + wash * moving * 0.35;
	if (!whole && r < 1.0) {
		// A quiet sweep, and rings that keep the distance.
		float turn = atan(off.y, off.x);
		float behind = fract((clock * 1.1 - turn) / TAU);
		float settled = smoothstep(0.9, 1.0, open);
		glow += pow(1.0 - behind, 9.0) * 0.16 * settled;
		glow += exp(-pow((r - 0.5) / (pixel * 1.2), 2.0)) * 0.10 * settled;
	}
	// The beam: a cone of light from far above onto the circle.
	if (!whole) {
		float on = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(1.2, 1.9, age));
		float up = (middle.y - at.y) / max(extent.y - reach * flat_ * 1.15, 1.0);
		if (on > 0.0 && up > -1.0) {
			float wide = mix(max(open, 0.06), 0.03, clamp(up, 0.0, 1.0));
			float across = (at.x - middle.x) / reach / wide;
			float body = 1.0 - smoothstep(0.65, 1.0, abs(across));
			float streak = 0.65 + 0.35 * sin(across * 17.0 + clock * 5.0) * sin(across * 7.0 - clock * 3.0);
			float inside = up >= 0.0 ? 1.0 : step(r, max(open, 0.06));
			glow += body * streak * inside * on * mix(0.22, 0.10, clamp(up, 0.0, 1.0));
		}
	}
	vec3 tint = mix(vec3(0.20, 0.78, 0.95), vec3(0.85, 1.0, 1.0), clamp(glow - 0.35, 0.0, 1.0));
	COLOR = vec4(tint * glow * fade, 1.0);
}
