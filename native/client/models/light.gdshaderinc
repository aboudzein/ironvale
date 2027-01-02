// The light that passes over whatever was just selected, see flash.gd and light.gd. `shine`
// goes from 0 to 1.
//
// Dark paint gains the most. Bare sheet and concrete gain little and white nothing, so a pale
// tank keeps its shape and its colors as well as a dark one, and nothing burns out in the sun.
const float SHINE = 0.65;

vec3 brightened(vec3 base_paint, float shine) {
	float pale = dot(base_paint, vec3(0.30, 0.59, 0.11));
	return base_paint * (1.0 + shine * SHINE * (1.0 - smoothstep(0.10, 0.70, pale)));
}
