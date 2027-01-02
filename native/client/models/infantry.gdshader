shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Poses a whole squad in one draw call. Every part of a soldier is modelled
// around its own joint, and UV2.y names that joint. The pose is a set of targets
// for hips, feet, hands and weapon. Thighs, shins and arms then reach for them,
// so a planted foot stays on its spot and hands never leave the weapon.
//
// The figure faces +X, and +Z is its right hand side.

const int PELVIS = 0;
const int CHEST = 1;
const int HEAD = 2;
const int THIGH = 3;
const int SHIN = 5;
const int FOOT = 7;
const int ARM = 9;
const int FOREARM = 11;
const int WEAPON = 13;
const int COAT = 14;
const int CART = 16;
const int WHEEL = 17;
const int WARHEAD = 18;
const int ARC = 19;
const int CASE = 20;
const int DISH = 21;
const int FEED = 22;
const int POLE = 23;
const int RIFLE = 1;
const int LAUNCHER = 2;
const int WELDER = 3;
const int MECHANIC = 4;
const int TROLLEY = 5;
const int OPERATOR = 6;

const float LEG = 0.0405;
const float REACH = 0.036;
const float ANKLE = 0.011;
// Share of a stride each foot spends on the ground, and the ground it covers.
const float STANCE = 0.36;
const float STRIDE = 0.30;
const float AXLE = 0.024;

// Metres walked, running, crouching to enter a bunker, heading.
instance uniform vec4 gait : instance_index(0) = vec4(0.0);
// Aiming, mending or hacking, seconds since the last shot, animation clock. A negative clock
// means the one all squads on the field share.
uniform float tempo = 0.0;
instance uniform vec4 act : instance_index(1) = vec4(0.0, 0.0, 100.0, 0.0);
// Turn of the upper body toward a target while the legs run elsewhere.
instance uniform float twist : instance_index(2) = 0.0;
// A light passes over a squad when it is selected, from 0 to 1.
instance uniform float lit : instance_index(3) = 0.0;
#include "res://client/models/light.gdshaderinc"
uniform sampler2D grain : filter_linear_mipmap, repeat_enable, hint_default_white;

varying float shown;
varying float tall;
varying float glow;
varying float light;

vec3 pitched(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x * c + v.y * s, v.y * c - v.x * s, v.z);
}

vec3 turned(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x * c + v.z * s, v.y, v.z * c - v.x * s);
}

vec3 rolled(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x, v.y * c - v.z * s, v.z * c + v.y * s);
}

// Two equal bones from a toward b. The joint between them bends toward hint.
void reach(vec3 a, vec3 b, float bone, vec3 hint, out vec3 joint, out vec3 end) {
	vec3 d = b - a;
	float r = clamp(length(d), 0.004, bone * 1.998);
	d = normalize(d + vec3(0.0, -0.00001, 0.0));
	end = a + d * r;
	vec3 side = normalize(hint - d * dot(hint, d) + vec3(0.00001, 0.0, 0.0));
	joint = a + d * r * 0.5 + side * sqrt(max(bone * bone - r * r * 0.25, 0.0));
}

// Hang a limb modelled along -Y between two joints, with its front along hint.
void hang(vec3 top, vec3 low, vec3 hint, inout vec3 p, inout vec3 n) {
	vec3 y = normalize(top - low);
	vec3 x = normalize(hint - y * dot(hint, y) + vec3(0.00001, 0.0, 0.0));
	vec3 z = cross(x, y);
	p = top + x * p.x + y * p.y + z * p.z;
	n = x * n.x + y * n.y + z * n.z;
}

// Ankle position and toe pitch of one running foot, half a stride apart.
vec4 running(float f, float side, float stride) {
	float half_step = stride * STANCE * 0.5;
	if (f < STANCE) {
		float t = f / STANCE;
		float push = smoothstep(0.6, 1.0, t);
		return vec4(mix(half_step, -half_step, t), ANKLE + push * 0.010, side * 0.013, push * 0.7);
	}
	float t = (f - STANCE) / (1.0 - STANCE);
	float swing = t * t * (3.0 - 2.0 * t);
	float lift = sin(PI * pow(t, 0.75));
	return vec4(mix(-half_step, half_step, swing) - 0.014 * lift * (1.0 - t), ANKLE + 0.010 * (1.0 - t) + 0.046 * lift,
		side * 0.013, mix(0.7, -0.25, smoothstep(0.0, 0.8, t)) + lift * 0.5);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	int role = int(INSTANCE_CUSTOM.y + 0.5);
	float fell = INSTANCE_CUSTOM.z;
	shown = INSTANCE_CUSTOM.w;
	int tag = int(UV2.y + 0.5);
	int bone = tag % 32;
	int kit = tag / 32;
	float clock = act.w < 0.0 ? tempo : act.w;
	bool tows = role == WELDER && INSTANCE_CUSTOM.y < 3.1;
	bool down = fell >= 0.0;
	float limp = down ? smoothstep(0.0, 0.28, fell) : 0.0;
	float run = gait.y * (1.0 - limp);
	float aim = act.x * (1.0 - limp);
	float mend = act.y * (1.0 - limp);
	float duck = gait.z * (1.0 - limp);
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	glow = 1.0;
	light = lit;

	if ((kit != 0 && kit != role) || (kit == 0 && role == TROLLEY)) {
		// Another soldier's equipment. Fold it away.
		VERTEX = vec3(0.0);
		tall = 0.0;
	} else if (role == TROLLEY) {
		if (bone == WHEEL) {
			p = pitched(p, mod(gait.x / AXLE, TAU)) + vec3(-0.165, AXLE, 0.0);
			n = pitched(n, mod(gait.x / AXLE, TAU));
		} else {
			float jolt = sin(gait.x * 61.0) * 0.02 * gait.y;
			p = pitched(p - vec3(-0.165, AXLE, 0.0), jolt) + vec3(-0.165, AXLE, 0.0);
		}
		VERTEX = p;
		NORMAL = n;
		tall = p.y;
	} else {
		float other = fract(seed * 7.31 + 0.17);
		float third = fract(seed * 13.7 + 0.61);

		// Running ----------------------------------------------------------
		float stride = STRIDE * (0.95 + 0.10 * other);
		float f = fract(gait.x / stride + seed);
		float beat = sin(TAU * f);
		float bob = cos(TAU * (2.0 * f - STANCE));
		mat4 body = mat4(vec4(0.004, 0.0815 - 0.0045 * bob, 0.0, 0.16 * beat), vec4(0.30, -0.24 * beat, 0.10, 0.0),
			running(f, -1.0, stride), running(fract(f + 0.5), 1.0, stride));
		// Weapon at port: grip, pitch, then yaw, roll and how free each hand is.
		mat4 arms = mat4(vec4(0.034, 0.018 + 0.002 * bob, 0.014, 0.42 + 0.04 * bob), vec4(0.78 + 0.10 * beat, 0.0, 0.0, 0.0),
			vec4(0.022 - 0.034 * beat, 0.012 + 0.012 * beat, -0.040, 0.0), vec4(0.022 + 0.034 * beat, 0.012 - 0.012 * beat, 0.040, 0.0));
		if (role == LAUNCHER) {
			arms[0] = vec4(0.030, 0.034 + 0.003 * bob, 0.030, 0.20 + 0.03 * bob);
			arms[1] = vec4(0.06, 0.0, 0.6, 0.0);
		} else if (role == WELDER) {
			// One hand stays on the trolley behind.
			arms[1] = vec4(0.0, 0.0, 1.0, 1.0);
			arms[3] = tows ? vec4(-0.030, 0.000, 0.034, 0.0) : arms[3];
		} else if (role == MECHANIC) {
			arms[1] = vec4(0.0, 0.0, 1.0, 1.0);
			arms[3] = vec4(0.004 + 0.008 * beat, -0.016, 0.046, 0.0);
		} else if (role == OPERATOR) {
			arms[1] = vec4(0.0, 0.0, 1.0, 1.0);
		}

		// Standing easy, each with a different footing and gaze ----------------
		float breath = sin(clock * 1.7 + seed * TAU);
		float gaze = sin(clock * 0.43 + seed * 17.0) * 0.6 + sin(clock * 0.19 + other * 9.0) * 0.4;
		float shift = 0.005 * sin(clock * 0.31 + third * TAU);
		mat4 stand = mat4(vec4(0.0, 0.0845, shift, (other - 0.5) * 0.5), vec4(0.03 + 0.012 * breath, gaze * 0.25, 0.06, gaze * 0.85),
			vec4(0.010 + 0.012 * other, ANKLE, -0.022 - 0.006 * third, 0.0), vec4(-0.012 * third, ANKLE, 0.022 + 0.006 * other, 0.0));
		mat4 rest = mat4(vec4(0.034, 0.014 + 0.001 * breath, 0.016, -0.50 + 0.25 * third), vec4(0.55 + 0.35 * other, 0.0, 0.0, 0.0),
			vec4(0.016, -0.010, -0.044, 0.0), vec4(0.014, -0.012, 0.044, 0.0));
		if (role == LAUNCHER) {
			rest[0] = vec4(0.028, 0.034, 0.030, 0.42 + 0.02 * breath);
			rest[1] = vec4(0.05, 0.0, 1.0, 0.0);
		} else if (role == WELDER) {
			rest[1] = vec4(0.0, 0.0, 1.0, 1.0);
			rest[3] = tows ? vec4(-0.026, -0.008, 0.032, 0.0) : rest[3];
		} else if (role == MECHANIC || role == OPERATOR) {
			// Hands on hips beside the open case, or arms loose.
			rest[1] = vec4(0.0, 0.0, 1.0, 1.0);
		}

		// Aiming, on one knee or upright ---------------------------------------
		bool kneels = role == LAUNCHER || other < 0.62;
		mat4 knee = mat4(vec4(-0.004, 0.048, 0.0, -0.30), vec4(0.10, 0.06, 0.06, 0.0),
			vec4(0.040, ANKLE, -0.022, 0.0), vec4(-0.046, 0.016, 0.020, 1.25));
		mat4 brace = mat4(vec4(0.002, 0.0785, 0.0, -0.55), vec4(0.14, 0.10, 0.08, 0.0),
			vec4(0.030, ANKLE, -0.020, 0.0), vec4(-0.030, ANKLE + 0.003, 0.022, 0.25));
		mat4 level = mat4(vec4(0.030, 0.0405, 0.018, 0.0), vec4(0.0), vec4(0.0), vec4(0.0));
		float since = act.z - (role == LAUNCHER ? 0.16 * step(0.5, third) : 0.0);
		float kick = 0.0;
		if (role == LAUNCHER) {
			level[0] = vec4(0.034, 0.034, 0.030, 0.06);
			kick = since < 0.0 ? 0.0 : exp(-since * 5.5) * smoothstep(0.0, 0.03, since);
			level[0] += vec4(-0.010, 0.002, 0.0, 0.20) * kick;
			knee[1].x -= 0.22 * kick;
			knee[0].x -= 0.006 * kick;
		} else {
			// Short bursts, out of step across the squad.
			kick = pow(1.0 - fract(clock * (5.0 + other) + seed * 3.0), 3.0) * step(act.z, 0.9) * step(0.35, fract(clock * 1.1 + third));
			level[0] += vec4(-0.0045, 0.0, 0.0, 0.035) * kick;
		}

		// Mending: a welder on one knee, a mechanic bent over a wrench ------------
		mat4 work = knee;
		mat4 tool = mat4(vec4(0.050, 0.020, 0.014, -0.55), vec4(0.10, 0.0, 0.0, 0.0), vec4(0.0), vec4(0.0));
		if (role == WELDER) {
			work[1] = vec4(0.34, 0.0, 0.30, 0.0);
			tool[0] += vec4(0.003 * sin(clock * 1.9 + seed * 9.0), 0.004 * sin(clock * 1.3 + seed * 5.0), 0.005 * sin(clock * 0.9), 0.0);
		} else if (role == OPERATOR) {
			// On one knee over a screen held in both hands.
			work[1] = vec4(0.16, 0.0, 0.42 + 0.05 * sin(clock * 0.8 + seed * 9.0), 0.0);
			tool[0] = vec4(0.050, 0.012 + 0.0015 * sin(clock * 9.0), 0.020, 0.45);
			tool[1] = vec4(0.0);
		} else if (role == RIFLE) {
			// Whoever goes along covers the other side, rifle at the ready.
			work[1] = vec4(0.08, gaze * 0.2, 0.05, gaze * 0.7);
			tool[0] = vec4(0.032, 0.026, 0.018, -0.16);
			tool[1] = vec4(0.10 + gaze * 0.25, 0.0, 0.0, 0.0);
		} else {
			float pull = sin(clock * 4.2 + seed * TAU);
			work = brace;
			work[0].y = 0.068;
			work[1] = vec4(0.62 + 0.05 * pull, 0.10 * pull, 0.25, 0.0);
			tool[0] = vec4(0.050, 0.020 + 0.006 * pull, 0.008, -0.35 + 0.5 * pull);
			tool[1] = vec4(0.5, 0.0, 0.0, 0.0);
		}

		// Blend the targets, never the joints, so limbs keep their length.
		body = body * run + stand * (1.0 - run);
		arms = arms * run + rest * (1.0 - run);
		float hold = aim * (1.0 - run);
		mat4 ready = kneels ? knee : brace;
		body = body * (1.0 - hold) + ready * hold;
		arms = arms * (1.0 - aim) + level * aim;
		arms[1].x += twist * aim * run;
		body[1].yw += vec2(twist, twist) * aim * run * 0.8;
		float busy = mend * (1.0 - run);
		body = body * (1.0 - busy) + work * busy;
		arms = arms * (1.0 - busy) + tool * busy;
		// Bent low under the lintel, weapon held close.
		body[0].y -= 0.017 * duck;
		body[1].x += 0.62 * duck;
		body[1].z += 0.25 * duck;
		arms[0] += vec4(-0.006, -0.012, 0.0, -0.30) * duck * (role == LAUNCHER ? 0.5 : 1.0);
		if (limp > 0.0) {
			mat4 slack = mat4(vec4(0.0, 0.066, 0.0, 0.0), vec4(0.10, 0.5 * (other - 0.5), -0.3, 0.7 * (third - 0.5)),
				vec4(0.016 + 0.02 * other, 0.014, -0.034, 0.5), vec4(-0.020, 0.014, 0.030, 0.6));
			mat4 loose = mat4(vec4(0.05, 0.0, 0.055, -0.3), vec4(0.9, 0.0, 1.0, 1.0),
				vec4(0.012, 0.045 + 0.03 * third, -0.072, 0.0), vec4(0.016, 0.010 + 0.05 * other, 0.068, 0.0));
			body = body * (1.0 - limp) + slack * limp;
			arms = arms * (1.0 - limp) + loose * limp;
		}

		// Skeleton ------------------------------------------------------------
		vec3 hip = body[0].xyz;
		vec3 waist = hip + vec3(0.0, 0.010, 0.0);
		float lean = body[1].x;
		float spine = body[1].y + body[0].w * 0.4;
		vec3 gun = waist + turned(pitched(arms[0].xyz, lean), spine);
		vec3 second = role == LAUNCHER ? vec3(0.036, -0.002, -0.006) : (role == OPERATOR ? vec3(0.0, 0.0, -0.038) : vec3(0.046, 0.001, -0.002));
		float side = 1.0;
		if (bone >= THIGH && bone <= FOREARM) {
			side = (bone - THIGH) % 2 == 0 ? -1.0 : 1.0;
		}
		if (bone == PELVIS) {
			p = hip + turned(p, body[0].w);
			n = turned(n, body[0].w);
		} else if (bone == CHEST) {
			p = waist + turned(pitched(p, lean), spine);
			n = turned(pitched(n, lean), spine);
		} else if (bone == HEAD) {
			vec3 neck = waist + turned(pitched(vec3(0.002, 0.053, 0.0), lean), spine);
			float nod = body[1].z + lean * 0.25;
			p = neck + turned(pitched(p, nod), body[1].w);
			n = turned(pitched(n, nod), body[1].w);
		} else if (bone < ARM || bone == COAT || bone == COAT + 1) {
			if (bone >= COAT) {
				side = bone == COAT ? -1.0 : 1.0;
			}
			vec4 step_at = side < 0.0 ? body[2] : body[3];
			vec3 top = hip + turned(vec3(0.0, -0.002, side * 0.014), body[0].w);
			vec3 front = turned(vec3(1.0, 0.0, side * 0.18), body[0].w * 0.5);
			vec3 joint;
			vec3 end;
			reach(top, step_at.xyz, LEG, front, joint, end);
			if (bone >= COAT) {
				// Coat tails follow the thigh loosely and never point upward.
				vec3 fall = normalize(mix(joint - top, vec3(-0.012 * run, -LEG, side * 0.006), 0.45));
				hang(top, top + fall, front, p, n);
			} else if (bone < SHIN) {
				hang(top, joint, front, p, n);
			} else if (bone < FOOT) {
				hang(joint, end, front, p, n);
			} else {
				p = end + turned(pitched(p, step_at.w), -side * 0.15);
				n = turned(pitched(n, step_at.w), -side * 0.15);
			}
		} else if (bone < WEAPON || bone == CASE) {
			vec3 shoulder = waist + turned(pitched(vec3(0.0, 0.043, side * 0.034), lean), spine);
			vec3 grip = side < 0.0 ? gun + turned(pitched(second, -arms[0].w), arms[1].x) : gun;
			vec3 open = waist + turned(pitched(side < 0.0 ? arms[2].xyz : arms[3].xyz, lean), spine);
			vec3 joint;
			vec3 end;
			vec3 hint = turned(vec3(-0.35, -1.0, side * 0.75), spine);
			reach(shoulder, mix(grip, open, side < 0.0 ? arms[1].z : arms[1].w), REACH, hint, joint, end);
			if (bone == CASE) {
				vec3 ground = vec3(0.018, 0.034, 0.066);
				end = mix(ground, end, run);
				p = end + turned(p, 0.12);
				n = turned(n, 0.12);
			} else if (bone < FOREARM) {
				hang(shoulder, joint, vec3(1.0, 0.0, 0.0), p, n);
			} else {
				hang(joint, end, vec3(0.2, 1.0, 0.0), p, n);
			}
		} else if (bone >= DISH) {
			// The dish rides folded on the pack. At work it rises over the operator's
			// head, opens petal by petal length and tilts toward the target.
			float raised = smoothstep(0.0, 0.55, busy);
			float open = smoothstep(0.35, 1.0, busy);
			vec3 foot = waist + turned(pitched(vec3(-0.050, 0.084, 0.0), lean), spine);
			float rise = 0.054 * raised;
			if (bone == POLE) {
				p.y *= max(rise, 0.0005);
				p = foot + turned(pitched(p, lean * (1.0 - raised)), spine);
			} else {
				if (bone == DISH) {
					float fold = (1.0 - open) * 1.36;
					float r = length(p.xz);
					vec2 out_way = r > 0.0001 ? p.xz / r : vec2(1.0, 0.0);
					float away = max(r - 0.012, 0.0);
					float inside = min(r, 0.012);
					float c = cos(fold);
					float s = sin(fold);
					p = vec3(out_way.x * (inside + away * c - p.y * s * step(0.012, r)), p.y * mix(1.0, c, step(0.012, r)) + away * s,
						out_way.y * (inside + away * c - p.y * s * step(0.012, r)));
					float nr = dot(n.xz, out_way);
					vec2 rest_n = n.xz - out_way * nr;
					vec2 bent = rest_n + out_way * (nr * c - n.y * s);
					n = vec3(bent.x, n.y * c + nr * s, bent.y);
				} else {
					float pulse = step(0.45, fract(clock * 1.25 + seed)) * open;
					p = vec3(0.0, 0.062, 0.0) + (p - vec3(0.0, 0.062, 0.0)) * (0.45 + 1.0 * pulse);
					glow = 0.35 + 1.5 * pulse;
				}
				float tilt = mix(lean, 0.60, open);
				float scan = 0.16 * sin(clock * 0.7 + seed * TAU) * open;
				p = foot + vec3(0.0, rise, 0.0) + turned(pitched(p, tilt), mix(spine, scan, raised));
				n = turned(pitched(n, tilt), mix(spine, scan, raised));
			}
		} else {
			if (role == WELDER || role == MECHANIC || role == OPERATOR) {
				// Hand tools come out only for the job.
				p *= smoothstep(0.1, 0.7, busy);
			}
			if (bone == WARHEAD) {
				p *= smoothstep(0.95, 1.25, since) + step(since, 0.02);
			} else if (bone == ARC) {
				float flare = step(0.24, fract(clock * 0.37 + seed)) * (0.55 + 0.45 * fract(sin(floor(clock * 24.0) * 12.9898 + seed * 78.2) * 43758.5));
				p = vec3(0.046, 0.004, 0.0) + (p - vec3(0.046, 0.004, 0.0)) * flare * busy;
				glow = 1.0 + flare;
			}
			p = gun + turned(pitched(rolled(p, arms[1].y), -arms[0].w), arms[1].x);
			n = turned(pitched(rolled(n, arms[1].y), -arms[0].w), arms[1].x);
		}

		// The whole figure -------------------------------------------------------
		if (down) {
			float angle = (other - 0.5) * 1.5 + (third < 0.4 ? 0.0 : PI);
			vec3 way = vec3(cos(angle), 0.0, sin(angle));
			float tip = smoothstep(0.10, 0.62, fell);
			float over = 1.50 * tip * tip - 0.07 * sin(PI * smoothstep(0.62, 0.85, fell));
			float c = cos(over);
			float s = sin(over);
			float u = dot(p, way);
			p += way * (u * c + p.y * s - u);
			p.y = p.y * c - u * s;
			float w = dot(n, way);
			n += way * (w * c + n.y * s - w);
			n.y = n.y * c - w * s;
			p.y = max(p.y + 0.014 * tip, 0.004) - 0.03 * smoothstep(2.0, 3.0, fell);
		} else {
			// At ease they face outward, each their own way.
			float easy = (1.0 - gait.y) * (1.0 - aim) * (1.0 - mend);
			float heading = gait.w + easy * ((seed - 0.5) * 2.6 + 0.25 * sin(clock * 0.13 + other * TAU)) + (third - 0.5) * 0.12 + (role == RIFLE ? busy * 2.4 : 0.0);
			p = turned(p, heading);
			n = turned(n, heading);
		}
		VERTEX = p;
		NORMAL = n;
		tall = p.y;
	}
}

vec3 linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	// A dissolving pattern keeps the squad opaque, so it needs no sorting.
	if (shown < 0.995 && shown < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	int finish = int(UV2.x + 0.5);
	float lamp = 1.0 - COLOR.a;
	vec3 tint = COLOR.rgb;
	vec4 weave = texture(grain, UV * 9.0);
	float metal = finish == 1 || finish == 2 ? 0.35 : 0.0;
	float rough = finish == 7 || finish == 3 ? 0.92 : (finish == 5 ? 0.16 : 0.52);
	if (lamp < 0.05) {
		lamp = 0.0;
		tint *= 0.90 + 0.20 * weave.r;
		// Dust on the boots and shade between the legs seat them on the ground.
		float low = 1.0 - smoothstep(0.0, 0.085, tall);
		tint = mix(tint, vec3(0.36, 0.31, 0.24), low * 0.28);
		// The sun and sky together exceed unity, as they do for every model. People
		// stay a step brighter than machines, because grass is darker than either.
		tint *= mix(0.56, 0.90, smoothstep(0.0, 0.11, tall));
	}
	tint = clamp(tint, vec3(0.0), vec3(1.0));
	vec3 base = OUTPUT_IS_SRGB ? tint : linear(tint);
	ALBEDO = brightened(base * (1.0 - lamp * 0.6), light);
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = base * lamp * glow;
}
