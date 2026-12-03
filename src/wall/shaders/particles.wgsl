// Particle field + physics for the material wall, one step per frame.
//
// 1:1 WGSL port of two GLSL POPs in the TouchDesigner project AW_materiaalmuur.toe:
//   /project1/particle_field/geo_particles/glsl_field  -> target of every particle
//   /project1/particle_field/geo_particles/glsl_sim    -> damped spring toward that target
// TouchDesigner runs them as two passes with a Feedback POP in between; here they are
// fused into one function: compute the target, then move last frame's state toward it.
//
// Called from src/particles.js through wgslFn(). The main function must stay FIRST in
// this file (wgslFn parses the first declaration); helpers and structs follow below.
//
// Inputs (all in wall meters, wall centred on 0, y up, z = depth toward the camera):
//   id                 particle index
//   prevP              last frame: xyz = position, w = point size (px at 1280 wide)
//   prevV              last frame: xyz = velocity
//   prevC              last frame: rgba colour
//   wall   = (wall width, wall height, init 0/1, unused)
//   blob   = (form count, fraction of points in forms, radius min, radius max)
//   shape  = (seed, warp strength, edge dust, web brightness)
//   flow   = (time, form drift (m), shimmer, image cycle (s))
//   turb   = (3D turbulence, depth range (m), free particle fraction, unused)
//   vol    = (unused, depth fade, camera distance, shading)
//   sim    = (frame time, response speed, damping, orbit strength)
//   misc   = (point size (px), unused, unused, unused)
//   touchA = touches 0..3, touchB = touches 4..7, one column each: (x, y, strength, radius)
//   photos = 2D texture array, layer = photo id (photos.csv order)
// Output columns: 0 = (position, size), 1 = (velocity, 0), 2 = colour, 3 = unused.
fn particleStep(
	id: u32,
	prevP: vec4f,
	prevV: vec4f,
	prevC: vec4f,
	wall: vec4f,
	blob: vec4f,
	shape: vec4f,
	flow: vec4f,
	turb: vec4f,
	vol: vec4f,
	sim: vec4f,
	misc: vec4f,
	touchA: mat4x4f,
	touchB: mat4x4f,
	photos: texture_2d_array<f32>,
	photosSampler: sampler
) -> mat4x4f {
	var touches = array<vec4f, 8>(touchA[0], touchA[1], touchA[2], touchA[3],
	                              touchB[0], touchB[1], touchB[2], touchB[3]);
	let seed = u32(shape.x * 7919.0);

	// ------------------------------------------------------------------
	// glsl_field: where does this particle want to be, in which colour?
	// ------------------------------------------------------------------
	let t = flow.x;
	let nPhotos = max(textureNumLayers(photos), 1u);
	let nF = clamp(u32(blob.x), 1u, MAX_FORMS);
	let halfW = wall.xy * 0.5;
	let warpAmt = shape.y;
	let dust = shape.z;
	let depth = turb.y;
	let uPoint = misc.x;

	// build all forms once for this point
	var forms: array<Form, 8>;
	for (var k = 0u; k < nF; k++) {
		forms[k] = makeForm(k, nF, nPhotos, t, wall.xy, blob, flow, turb, seed);
	}

	var p0: vec2f;      // position before warp: decides weights and photo coords
	var z0: f32;        // depth before turbulence
	var alpha: f32;
	var core: f32;
	var edge = 0.0;
	var own = -1;

	if (rnd(id, 1u, seed) < blob.y) {
		// --- point inside one of the forms ---
		own = i32(min(u32(rnd(id, 2u, seed) * f32(nF)), nF - 1u));
		let f = forms[own];
		var lg = gauss2(id, 3u, seed) * SIGMA;
		let g = length(lg) / SIGMA;                       // distance in sigmas
		// swirl: points circle their form, inner ones a bit faster
		let sw = t * (0.05 + 0.04 * rnd(id, 9u, seed)) / (0.6 + 0.4 * g);
		let cs = cos(sw);
		let sn = sin(sw);
		lg = mat2x2f(cs, sn, -sn, cs) * lg;
		p0 = f.c + f.rot * (lg * f.st * f.r);
		// forms have volume: a lens, thickest at the core, and each form slowly tilts
		let lens = sqrt(max(1.0 - g * g / 9.0, 0.0));
		z0 = f.z + (rnd(id, 15u, seed) * 2.0 - 1.0) * depth * (0.18 * lens + 0.25 * smoothstep(1.0, 2.5, g));
		let tilt = 0.22 * vec2f(sin(t * 0.05 + rnd(u32(own), 27u, seed) * TAU),
		                        sin(t * 0.04 + rnd(u32(own), 28u, seed) * TAU));
		z0 += dot(p0 - f.c, tilt);
		core = exp(-0.5 * g * g);
		alpha = mix(0.22, 1.0, sstep(2.3, 0.7, g));
		edge = max(g - 1.2, 0.0) * dust;
	} else {
		// --- faint web over the whole wall, drifting very slowly ---
		let u = vec2f(rnd(id, 5u, seed), rnd(id, 6u, seed)) + t * 0.004 * vec2f(1.0, 0.4);
		p0 = (fract(u) * 2.0 - 1.0) * halfW;
		z0 = (rnd(id, 15u, seed) - 0.5) * depth * 1.4;
		core = 0.0;
		alpha = shape.w;
	}

	// Which form's photo colours this point: mostly the strongest form here (picked per
	// particle), softly mixed with the second strongest so colours flow across overlaps.
	var d2: array<f32, 8>;
	var d2min = 1e9;
	for (var k = 0u; k < nF; k++) {
		let l = toLocal(forms[k], p0);
		d2[k] = dot(l, l) / (SIGMA * SIGMA);
		d2min = min(d2min, d2[k]);
	}
	var wts: array<f32, 8>;
	var wsum = 0.0;
	for (var k = 0u; k < nF; k++) {
		var w = exp(-0.5 * (d2[k] - d2min));
		if (i32(k) == own) {
			w *= 1.5;
		}
		wts[k] = w;
		wsum += w;
	}
	var pick = rnd(id, 7u, seed) * wsum;
	var chosen = nF - 1u;
	for (var k = 0u; k < nF; k++) {
		pick -= wts[k];
		if (pick <= 0.0) {
			chosen = k;
			break;
		}
	}
	var alt = chosen;
	var wAlt = 0.0;
	for (var k = 0u; k < nF; k++) {
		if (k != chosen && wts[k] > wAlt) {
			wAlt = wts[k];
			alt = k;
		}
	}

	let fc = forms[chosen];
	let uv = mirrorUV(0.5 + toLocal(fc, p0) / (2.0 * PHOTO_SPAN));
	var col = photo(photos, photosSampler, uv, formPid(fc, id, 30u, seed)).rgb;
	if (alt != chosen) {
		let fa = forms[alt];
		let uvA = mirrorUV(0.5 + toLocal(fa, p0) / (2.0 * PHOTO_SPAN));
		let colA = photo(photos, photosSampler, uvA, formPid(fa, id, 31u, seed)).rgb;
		// light touch: mixing photos greys them
		col = mix(col, colA, vec3f(0.15 * wAlt / (wts[chosen] + wAlt)));
	}

	// Organic warp, plus dust that streams outward and swirls at the edges.
	let wv = warpField(p0, t, seed);
	var pos = p0 + wv * warpAmt * 0.45;
	if (own >= 0 && edge > 0.0) {
		let f = forms[own];
		let outDir = normalize(p0 - f.c + 1e-5);
		let stream = fract(rnd(id, 8u, seed) + t * 0.03 * (0.5 + rnd(id, 10u, seed)));
		pos += (outDir * stream + wv * 0.6) * edge * f.r * 0.35;
		alpha *= 1.0 - 0.6 * stream;          // fade as it drifts away
	}

	// Shimmer: every particle trembles a little around its place.
	let sp = 0.8 + 1.6 * rnd(id, 11u, seed);
	let sph = rnd(id, 12u, seed) * TAU;
	pos += flow.z * 0.006 * vec2f(sin(t * sp + sph), cos(t * sp * 1.3 + sph));

	// 3D turbulence, stronger for some particles than others. Mostly depth movement,
	// sideways kept small so photos stay readable, plus a slow swirl through depth.
	let ti = mix(0.35, 1.65, rnd(id, 13u, seed)) * turb.x;
	let tv = turbulence(p0, id, t, seed) * ti;
	var pos3 = vec3f(pos + tv.xy * 0.05, z0 + tv.z * depth * 0.7);
	let swz = 0.08 * ti * sin(t * (0.06 + 0.05 * rnd(id, 16u, seed)) + rnd(id, 17u, seed) * TAU);
	pos3.x += swz * 0.12;
	pos3.z += swz * depth;

	var size = uPoint * mix(0.75, 1.15, core);
	var shadeP = pos;      // where the surface light is evaluated
	var formE = 0.0;       // how much this point belongs to a product shape

	// --- touch: around every hand the material assembles itself ---
	// The material is the one of the form that is strongest at the touch. Part of the
	// joining particles builds the formation; the others float freely around it.
	// (The TouchDesigner name-label branch is left out: Labelamount is 0 there.)
	for (var k = 0; k < MAX_TOUCHES; k++) {
		let T = touches[k];
		let s = T.z;
		if (s <= 0.001) {
			continue;
		}
		let R = T.w;
		let ku = u32(k);
		let se = s * s * (3.0 - 2.0 * s);

		var fk = 0u;
		var best = 1e9;
		for (var j = 0u; j < nF; j++) {
			let l = toLocal(forms[j], T.xy);
			let d = dot(l, l);
			if (d < best) {
				best = d;
				fk = j;
			}
		}
		let tpid = formPid(forms[fk], id, 32u + ku, seed);

		let dvec = pos3.xy - T.xy;
		let dl = length(dvec);
		// a selection joins: mostly nearby particles, smooth falloff, no boundary
		let join = 0.02 + 0.75 * exp(-(dl * dl) / (2.2 * R * 2.2 * R));
		if (rnd(id, 50u + ku, seed) < join) {
			let delay = rnd(id, 40u + ku, seed) * 0.5;
			let e = smoothstep(delay, delay + 0.5, se);
			let freeChance = clamp(turb.z + 0.15 * sin(t * 0.13 + rnd(id, 45u + ku, seed) * TAU), 0.0, 1.0);
			var fp: Formation;
			var tp: vec3f;
			var targetAlpha: f32;
			var targetSize: f32;
			if (rnd(id, 46u + ku, seed) < freeChance) {
				// B. free particle: drifts loosely in a cloud around the shape
				fp = formationPoint(id, ku, T, tpid, t, 1.0, seed);
				let fl = vec2f(snoise(vec3f(fp.p.xy * 1.3, t * 0.06 + 2.0)),
				               snoise(vec3f(fp.p.xy * 1.3 + 5.0, t * 0.06 + 2.0)));
				tp = fp.p + vec3f(fl * 0.12 * R, 0.0) + tv * vec3f(0.04, 0.04, depth * 0.35);
				targetAlpha = 0.6;
				targetSize = uPoint * 0.8;
			} else {
				// A. the product: a flat, dense organic shape so the photo reads clearly
				fp = formationPoint(id, ku, T, tpid, t, 0.0, seed);
				tp = fp.p;
				targetAlpha = mix(1.0, 0.35, fp.fringe);
				targetSize = uPoint * mix(0.85, 0.7, fp.fringe);
				formE = max(formE, e * (1.0 - fp.fringe));
			}
			pos3 = mix(pos3, tp, vec3f(e));
			shadeP = mix(shadeP, tp.xy, vec2f(e));
			// colours cross over gradually; the loose fringe keeps part of the surroundings
			let ce = e * (1.0 - 0.6 * fp.fringe);
			let tc = photo(photos, photosSampler, fp.tuv, tpid).rgb;
			col = mix(col, tc, vec3f(ce));
			alpha = mix(alpha, targetAlpha, e);
			size = mix(size, targetSize, e);
		} else {
			// the rest of the web makes a little room and dims behind the formation
			let fall = exp(-(dl * dl) / (1.6 * R * 1.6 * R)) * se;
			pos3 = vec3f(pos3.xy + normalize(dvec + 1e-5) * fall * R * 0.06, pos3.z);
			alpha *= 1.0 - 0.45 * fall;
		}
	}

	// The first MAX_TOUCHES points are invisible probes in TouchDesigner.
	if (id < u32(MAX_TOUCHES)) {
		alpha = 0.0;
	}

	pos3 = vec3f(clamp(pos3.xy, -halfW * 1.05, halfW * 1.05), pos3.z);
	// surface light and shadow on the folds (Shading)
	let shade = surfShade(shadeP, t, vol.w * (1.0 - 0.45 * formE));
	col *= shade.x;
	pos3.z += (shade.y - 0.45) * depth * 0.25;   // folds stand out in depth
	// the sphere sprite darkens every point a little; lift the product shape
	col *= mix(1.0, 1.18, formE);

	// keep every particle on its own spot in the image while it moves in depth
	// (scale x/y along the camera ray), so photos stay sharp
	let camD = max(vol.z, 1.0);
	pos3 = vec3f(pos3.xy * (camD - pos3.z) / camD, pos3.z);

	// depth cues: nearer particles slightly bigger, farther ones smaller and fainter
	size *= clamp(1.0 + pos3.z * 0.35, 0.7, 1.3);
	alpha *= clamp(1.0 + min(pos3.z, 0.0) * vol.y, 0.25, 1.0);

	let tgt = pos3;            // ("target" is a reserved word in WGSL)
	let targetCol = vec4f(col, alpha);
	let targetSz = size;

	// ------------------------------------------------------------------
	// glsl_sim: a slow, soft, damped spring toward the target
	// ------------------------------------------------------------------
	if (wall.z > 0.5) {
		// (re)start: like the Feedback POP snapshot, every particle starts on its target
		return mat4x4f(vec4f(tgt, targetSz), vec4f(0.0), targetCol, vec4f(0.0));
	}

	var p = prevP.xyz;
	var v = prevV.xyz;
	// explicit Euler steps: a long frame would overshoot the spring, so never step more than 1/30 s
	let dt = clamp(sim.x, 0.0, 1.0 / 30.0);

	// natural frequency (rad/s): slow, and every particle a bit different
	let w = mix(0.8, 2.0, simRnd(id, 1u)) * sim.y;
	let zeta = sim.z;
	var acc = (tgt - p) * (w * w) - v * (2.0 * zeta * w);

	// faint orbit: a soft sideways drift around each hand
	if (sim.w > 0.0) {
		for (var k = 0; k < MAX_TOUCHES; k++) {
			let T = touches[k];
			if (T.z <= 0.001) {
				continue;
			}
			let d = p.xy - T.xy;
			let dist = max(length(d), 0.03);
			let s = T.z * T.z * (3.0 - 2.0 * T.z);
			let fall = exp(-(dist * dist) / (1.8 * T.w * 1.8 * T.w)) * s;
			let dir = select(-1.0, 1.0, k % 2 == 0);
			let side = vec2f(-d.y, d.x) / dist * fall * sim.w * 0.04 * (0.5 + simRnd(id, 2u)) * dir;
			acc += vec3f(side, 0.0);
		}
	}

	v += acc * dt;
	p += v * dt;

	// after a reset or a big jump (seed change) snap instead of flying across
	if (length(tgt - p) > 2.5) {
		p = tgt;
		v = vec3f(0.0);
	}

	// colours, alpha and size ease toward their target: small changes follow almost at
	// once so textures stay sharp; big jumps (new photo, a hand) dissolve slowly
	let diff = length(targetCol - prevC);
	let ct = mix(0.06, COLOR_TIME * mix(0.7, 1.3, simRnd(id, 3u)), smoothstep(0.06, 0.35, diff));
	let kc = 1.0 - exp(-dt / ct);
	let outCol = mix(prevC, targetCol, vec4f(kc));
	let outSize = mix(prevP.w, targetSz, kc);

	return mat4x4f(vec4f(p, outSize), vec4f(v, 0.0), outCol, vec4f(0.0));
}

// ---------------------------------------------------------------------------
// constants and helpers (same names and maths as the GLSL originals)
// ---------------------------------------------------------------------------

const TAU = 6.28318530718;
const SIGMA = 0.42;        // gaussian spread of a form, in units of its radius
const PHOTO_SPAN = 0.9;    // the photo covers -0.9..0.9 radius around the centre
const MAX_FORMS = 8u;
const MAX_TOUCHES = 8;     // must match touchA + touchB (4 columns each)
const COLOR_TIME = 0.7;    // seconds for a colour change to settle (avg)

struct Form {
	c: vec2f,        // centre (m)
	z: f32,          // depth layer (m)
	r: f32,          // radius (m)
	rot: mat2x2f,    // orientation
	st: vec2f,       // ellipse stretch
	pid: f32,        // current photo slice
	pidB: f32,       // next photo slice
	blendB: f32,     // crossfade 0..1 from pid to pidB
}

struct Formation {
	p: vec3f,        // target position (m)
	tuv: vec2f,      // photo coordinate
	fringe: f32,     // 0 = inside the shape, 1 = loose fringe
}

fn hashU(xIn: u32) -> u32 {
	var x = xIn;
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

// Random 0..1 per (element, salt); changes with the Seed parameter (glsl_field).
fn rnd(i: u32, salt: u32, seed: u32) -> f32 {
	return f32(hashU((i * 0x9E3779B9u) ^ hashU(salt + seed * 0x85EBCA6Bu))) / 4294967295.0;
}

// Random 0..1 per (element, salt) without seed (glsl_sim).
fn simRnd(i: u32, salt: u32) -> f32 {
	return f32(hashU((i * 0x9E3779B9u) ^ hashU(salt))) / 4294967295.0;
}

// Two independent gaussian numbers (Box-Muller).
fn gauss2(i: u32, salt: u32, seed: u32) -> vec2f {
	let r = sqrt(-2.0 * log(max(rnd(i, salt, seed), 1e-6)));
	let a = rnd(i, salt + 1u, seed) * TAU;
	return r * vec2f(cos(a), sin(a));
}

// GLSL mod() (WGSL % differs for negative numbers)
fn glslMod2(x: vec2f, y: f32) -> vec2f {
	return x - y * floor(x / y);
}

fn mirrorUV(uv: vec2f) -> vec2f {
	return 1.0 - abs(1.0 - glslMod2(uv, 2.0));
}

// smoothstep that also works when e0 > e1 (GLSL drivers allow it, WGSL/Metal do not promise it)
fn sstep(e0: f32, e1: f32, x: f32) -> f32 {
	let s = clamp((x - e0) / (e1 - e0), 0.0, 1.0);
	return s * s * (3.0 - 2.0 * s);
}

// Photo pixel: TouchDesigner textures have v = 0 at the bottom, ours at the top.
fn photo(tex: texture_2d_array<f32>, smp: sampler, uv: vec2f, pid: f32) -> vec4f {
	return textureSampleLevel(tex, smp, vec2f(uv.x, 1.0 - uv.y), i32(pid + 0.5), 0.0);
}

// Form k of n at time t: spread along the wall so together they cover it and overlap,
// each drifting on its own slow path and cycling photos.
fn makeForm(k: u32, n: u32, nPhotos: u32, t: f32, wall: vec2f, blob: vec4f, flow: vec4f, turb: vec4f, seed: u32) -> Form {
	var f: Form;
	let slot = (f32(k) + 0.5) / f32(n) - 0.5;
	let jx = (rnd(k, 12u, seed) - 0.5) * 0.5 / f32(n);
	let base = vec2f((slot + jx) * wall.x, (rnd(k, 13u, seed) - 0.5) * wall.y * 0.45);
	let freq = mix(vec2f(0.07), vec2f(0.15), vec2f(rnd(k, 20u, seed), rnd(k, 21u, seed)));
	let ph = vec2f(rnd(k, 22u, seed), rnd(k, 23u, seed)) * TAU;
	f.c = base + flow.y * vec2f(sin(t * freq.x + ph.x), 0.6 * sin(t * freq.y + ph.y));
	f.z = turb.y * (0.5 * (rnd(k, 26u, seed) - 0.5) + 0.25 * sin(t * 0.09 + ph.y));
	f.r = mix(blob.z, blob.w, rnd(k, 11u, seed));
	let a = rnd(k, 14u, seed) * TAU + t * (rnd(k, 24u, seed) - 0.5) * 0.08;
	f.rot = mat2x2f(cos(a), sin(a), -sin(a), cos(a));
	let breathe = 1.0 + 0.08 * sin(t * 0.21 + ph.x * 1.7);
	f.st = vec2f(mix(1.0, 1.6, rnd(k, 15u, seed)), mix(0.65, 1.0, rnd(k, 16u, seed))) * breathe;

	// photo cycle: distinct photos per form (7 is coprime with 20); every form moves on
	// 3 photos per cycle, each at its own moment, crossfading in the last 45% of its cycle
	let offs = hashU(seed + 3u) % nPhotos;
	let cyc = t / max(flow.w, 1.0) + rnd(k, 25u, seed);
	let cycStep = u32(floor(cyc));
	let baseIdx = k * 7u + offs;
	f.pid = f32((baseIdx + cycStep * 3u) % nPhotos);
	f.pidB = f32((baseIdx + (cycStep + 1u) * 3u) % nPhotos);
	f.blendB = smoothstep(0.55, 1.0, fract(cyc));
	return f;
}

// The photo a particle shows for this form: during a crossfade particles switch one
// by one (and the sim eases each switch), so the image dissolves.
fn formPid(f: Form, id: u32, salt: u32, seed: u32) -> f32 {
	return select(f.pid, f.pidB, rnd(id, salt, seed) < f.blendB);
}

// Position p (m) in the form's local frame, 1.0 = one radius.
fn toLocal(f: Form, p: vec2f) -> vec2f {
	return (transpose(f.rot) * (p - f.c)) / (f.st * f.r);
}

// One shared, slowly evolving domain warp for the whole wall.
fn warpField(p: vec2f, t: f32, seed: u32) -> vec2f {
	let s = f32(seed % 1000u) * 0.37 + t * 0.035;
	var q = p * 0.55;
	var d = vec2f(snoise(vec3f(q, s)), snoise(vec3f(q + 17.3, s)));
	q *= 2.3;
	d += 0.5 * vec2f(snoise(vec3f(q, s * 1.6 + 5.0)), snoise(vec3f(q + 9.1, s * 1.6 + 5.0)));
	return d;
}

// Layered 3D turbulence: a broad layer shared by neighbours plus a finer per-particle one.
fn turbulence(p: vec2f, id: u32, t: f32, seed: u32) -> vec3f {
	let s = t * 0.07;
	let broad = vec3f(snoise(vec3f(p * 0.8 + 3.1, s)),
	                  snoise(vec3f(p * 0.8 + 11.7, s)),
	                  snoise(vec3f(p * 0.6 + 23.5, s * 0.8)));
	let ph = rnd(id, 14u, seed) * 100.0;
	let fine = vec3f(snoise(vec3f(ph, 0.0, t * 0.18)),
	                 snoise(vec3f(ph, 7.0, t * 0.18)),
	                 snoise(vec3f(ph, 13.0, t * 0.15)));
	return broad + 0.5 * fine;
}

// Target of particle id inside the formation of touch T, for the material with photo
// slice pid: a few merged lobes placed a little off the hand, with an irregular,
// slowly evolving outline. loose > 0 places the point in a looser cloud around it.
fn formationPoint(id: u32, ku: u32, T: vec4f, pid: f32, t: f32, loose: f32, seed: u32) -> Formation {
	var o: Formation;
	let R = T.w;
	let key = u32(pid) * 31u + ku * 977u + 7u;           // shape per material and hand
	let nL = 2u + hashU(key + seed) % 3u;                // 2..4 lobes

	// the whole shape sits a little off the hand, and drifts slowly
	let oa = rnd(key, 60u, seed) * TAU + 0.9 * sin(t * 0.08 + rnd(key, 61u, seed) * TAU);
	let shapeOff = R * 0.3 * vec2f(cos(oa), sin(oa));

	// pick a lobe
	let j = min(u32(rnd(id, 70u + ku, seed) * f32(nL)), nL - 1u);
	let lk = key * 8u + j;
	let la = rnd(lk, 62u, seed) * TAU + 0.6 * sin(t * 0.07 + rnd(lk, 63u, seed) * TAU);
	let ld = select(R * mix(0.45, 0.85, rnd(lk, 64u, seed)) * (1.0 + 0.15 * sin(t * 0.06 + rnd(lk, 69u, seed) * TAU)),
	                0.0, j == 0u);
	let lc = shapeOff + ld * vec2f(cos(la), sin(la));
	let lr = R * mix(0.55, 0.9, rnd(lk, 65u, seed)) * select(1.0, 1.15, j == 0u)
	       * (1.0 + 0.14 * sin(t * 0.11 + rnd(lk, 66u, seed) * TAU));
	let st = vec2f(mix(0.8, 1.35, rnd(lk, 67u, seed)), 1.0);   // slightly oval lobes
	let lo = rnd(lk, 68u, seed) * TAU;

	// point in the lobe (even fill), or in the loose cloud / fringe around it
	let a = rnd(id, 72u + ku, seed) * TAU;
	var rr = sqrt(rnd(id, 74u + ku, seed));
	o.fringe = 0.0;
	if (loose > 0.0) {
		o.fringe = 0.6;
		rr = mix(1.0, 1.9, rnd(id, 75u + ku, seed));
	} else if (rnd(id, 76u + ku, seed) < 0.06) {
		o.fringe = rnd(id, 77u + ku, seed);
		rr = 1.0 + o.fringe * 0.5;
	}
	var q = vec2f(cos(a), sin(a)) * rr * st * lr;
	let co = cos(lo);
	let so = sin(lo);
	q = mat2x2f(co, so, -so, co) * q;
	var local = lc + q;

	// irregular outline: displace by slow noise so no edge stays round
	let ns = f32(key % 977u) * 0.13;
	let nq = local / R * 1.4;
	local += R * 0.32 * vec2f(snoise(vec3f(nq, ns + t * 0.11)),
	                          snoise(vec3f(nq + 7.7, ns + t * 0.11)));

	// photo spans the whole shape and stays put
	o.tuv = mirrorUV(0.5 + (local - shapeOff) / (2.0 * R * 1.5));
	o.p = vec3f(T.xy + local, 0.0);
	return o;
}

// Meandering folds over the wall (ridged noise): 0 = crease, 1 = crest.
fn foldHeight(q: vec2f, t: f32) -> f32 {
	let r1 = 1.0 - abs(snoise(vec3f(q * 1.5, t * 0.035 + 5.0)));
	let r2 = 1.0 - abs(snoise(vec3f(q * 3.4 + 3.3, t * 0.05)));
	return 0.65 * r1 * r1 + 0.35 * r2 * r2;
}

// Light from the top-left on the folds. Returns (shade multiplier, fold height).
fn surfShade(p: vec2f, t: f32, amount: f32) -> vec2f {
	let w = 0.35 * vec2f(snoise(vec3f(p * 0.5, t * 0.025 + 11.0)),
	                     snoise(vec3f(p * 0.5 + 4.1, t * 0.025 + 11.0)));
	let q = p + w;
	let E = 0.018;
	let h = foldHeight(q, t);
	let hx = foldHeight(q + vec2f(E, 0.0), t);
	let hy = foldHeight(q + vec2f(0.0, E), t);
	let n = normalize(vec3f(-(hx - h) / E * 1.1, -(hy - h) / E * 1.1, 1.0));
	let L = normalize(vec3f(-0.5, 0.6, 0.62));
	let lam = max(dot(n, L), 0.0);
	let cavity = mix(0.18, 1.0, smoothstep(0.05, 0.7, h));
	// crests may brighten a little, never enough to bleach the photo colours
	return vec2f(mix(1.0, min((0.12 + 1.25 * lam) * cavity, 1.12), amount), h);
}

// ---------------------------------------------------------------------------
// 3D simplex noise (Ashima Arts / Stefan Gustavson, MIT, classic 2011 version),
// stands in for TouchDesigner's TDSimplexNoise(), whose source is not public.
// Measured in TouchDesigner 2025.33230 along 48 lines of 4096 samples:
//   TDSimplexNoise: std 0.415, 1.21 zero crossings per unit
//   this function : std 0.376, 1.22 zero crossings per unit
// Same feature size, so only the amplitude is matched with NOISE_GAIN.
// The values themselves differ (other hash), so shapes are alike, not identical.
// ---------------------------------------------------------------------------

const NOISE_GAIN = 1.1;

fn mod289v3(x: vec3f) -> vec3f {
	return x - floor(x * (1.0 / 289.0)) * 289.0;
}

fn mod289v4(x: vec4f) -> vec4f {
	return x - floor(x * (1.0 / 289.0)) * 289.0;
}

fn permute4(x: vec4f) -> vec4f {
	return mod289v4(((x * 34.0) + 1.0) * x);
}

fn taylorInvSqrt4(r: vec4f) -> vec4f {
	return 1.79284291400159 - 0.85373472095314 * r;
}

fn snoise(v: vec3f) -> f32 {
	let C = vec2f(1.0 / 6.0, 1.0 / 3.0);
	let D = vec4f(0.0, 0.5, 1.0, 2.0);

	// first corner
	var i = floor(v + dot(v, C.yyy));
	let x0 = v - i + dot(i, C.xxx);

	// other corners
	let g = step(x0.yzx, x0.xyz);
	let l = 1.0 - g;
	let i1 = min(g.xyz, l.zxy);
	let i2 = max(g.xyz, l.zxy);
	let x1 = x0 - i1 + C.xxx;
	let x2 = x0 - i2 + C.yyy;
	let x3 = x0 - D.yyy;

	// permutations
	i = mod289v3(i);
	let p = permute4(permute4(permute4(
		i.z + vec4f(0.0, i1.z, i2.z, 1.0))
		+ i.y + vec4f(0.0, i1.y, i2.y, 1.0))
		+ i.x + vec4f(0.0, i1.x, i2.x, 1.0));

	// gradients: 7x7 points over a square, mapped onto an octahedron
	let n_ = 0.142857142857;   // 1/7
	let ns = n_ * D.wyz - D.xzx;
	let j = p - 49.0 * floor(p * ns.z * ns.z);
	let x_ = floor(j * ns.z);
	let y_ = floor(j - 7.0 * x_);
	let x = x_ * ns.x + ns.yyyy;
	let y = y_ * ns.x + ns.yyyy;
	let h = 1.0 - abs(x) - abs(y);
	let b0 = vec4f(x.xy, y.xy);
	let b1 = vec4f(x.zw, y.zw);
	let s0 = floor(b0) * 2.0 + 1.0;
	let s1 = floor(b1) * 2.0 + 1.0;
	let sh = -step(h, vec4f(0.0));
	let a0 = b0.xzyw + s0.xzyw * sh.xxyy;
	let a1 = b1.xzyw + s1.xzyw * sh.zzww;
	var p0 = vec3f(a0.xy, h.x);
	var p1 = vec3f(a0.zw, h.y);
	var p2 = vec3f(a1.xy, h.z);
	var p3 = vec3f(a1.zw, h.w);

	// normalise gradients
	let norm = taylorInvSqrt4(vec4f(dot(p0, p0), dot(p1, p1), dot(p2, p2), dot(p3, p3)));
	p0 *= norm.x;
	p1 *= norm.y;
	p2 *= norm.z;
	p3 *= norm.w;

	// mix final noise value
	var m = max(0.6 - vec4f(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), vec4f(0.0));
	m = m * m;
	return NOISE_GAIN * 42.0 * dot(m * m, vec4f(dot(p0, x0), dot(p1, x1), dot(p2, x2), dot(p3, x3)));
}
