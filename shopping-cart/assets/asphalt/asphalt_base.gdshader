shader_type canvas_item;
// The wearing surface of the asphalt lab (scenes/asphalt/asphalt_lab.tscn), drawn on a ColorRect that covers the
// road section; AsphaltCanvas sets the state uniforms each year. UV 0..1 spans size_m metres.
// Colour: binder that oxidises from black to grey, aggregate that shows through and then ravels out, darker tyre
// polish in the wheel paths and oil drips down the middle of each lane. Height (height_mode): 0.5 = design level,
// 0.1 m to white or black; stones, ravelling pits and wheel-path ruts.

uniform bool height_mode = false;
uniform vec2 size_m = vec2(10.0, 10.0);
uniform float surface_age = 0.0;
uniform float ravel = 0.0;          // 0..1 how far the surface has ravelled
uniform float rut_depth = 0.0;      // m
uniform vec4 wheel_paths = vec4(1.95, 3.75, 6.25, 8.05);
uniform float lane_joint = 5.0;
uniform float shoulder = 0.7;
uniform float seed = 0.0;
uniform float age_scale = 6.0;      // years for the binder to go most of the way to grey
uniform vec3 fresh_color : source_color = vec3(0.075, 0.075, 0.08);
uniform vec3 aged_color : source_color = vec3(0.37, 0.365, 0.35);
uniform vec3 stone_color : source_color = vec3(0.50, 0.49, 0.46);
uniform sampler2D fresh_texture : source_color, repeat_enable, filter_linear_mipmap;  // fresh rolled hot mix, seamless
uniform float fresh_texture_m = 1.0;
uniform bool use_fresh_texture = true;
// Sourced grey (T2, placeholders off): the surface is drawn flat at the model's albedo as a linear reflectance,
// white paper being 1. No texture: the stones, grit, mottle and photo have no source yet.
uniform bool use_albedo = false;
uniform float albedo = 0.04;
// Stones (T2 step 6c, with use_albedo): each 5 mm cell drawn from the baked stone tiles (StoneTileSet), albedo =
// binder + (stone - binder) x share of the cell where stone shows at the worn depth. Tiles are laid by the corner
// colours (one texel per tile corner, 0 or 1): tile code = bl + 2 br + 4 tr + 8 tl; atlas row = worn depth.
uniform bool use_stones = false;
uniform sampler2D stone_atlas : filter_nearest;
uniform sampler2D stone_corners : filter_nearest;
uniform float stone_tile_m = 0.1;
uniform int stone_cells = 20;
uniform int stone_row = 0;          // atlas row (worn depth) on the shallow side
uniform float stone_row_f = 0.0;    // 0..1 towards the next row
uniform float binder_albedo = 0.05;
uniform float stone_albedo = 0.216;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1, 0)), f.x), mix(hash1(i + vec2(0, 1)), hash1(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

// Distance to the nearest stone centre (in cell units) and a random id for it.
vec2 stones(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(i + g);
			float d = length(g + o * 0.8 + 0.1 - f);
			if (d < best) {
				best = d;
				id = hash1(i + g + 0.37);
			}
		}
	}
	return vec2(best, id);
}

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

float band(float x, float c, float w) {
	return exp(-pow((x - c) / w, 2.0));
}

void fragment() {
	vec2 m = UV * size_m;
	vec2 sp = m + vec2(seed * 1.3, seed * 0.7);
	float ox = 1.0 - exp(-surface_age / age_scale);

	float wheel = band(m.x, wheel_paths.x, 0.28) + band(m.x, wheel_paths.y, 0.28)
		+ band(m.x, wheel_paths.z, 0.28) + band(m.x, wheel_paths.w, 0.28);
	float lane_mid = band(m.x, (wheel_paths.x + wheel_paths.y) * 0.5, 0.35)
		+ band(m.x, (wheel_paths.z + wheel_paths.w) * 0.5, 0.35);

	// Aggregate: 1-2 cm stones.
	vec2 st = stones(sp * 70.0);
	float stone_r = 0.42 * (0.75 + 0.5 * st.y);
	float stone = smoothstep(stone_r, stone_r - 0.12, st.x);
	// Fines between the stones.
	float fines = vnoise(sp * 260.0);
	// Ravelling: stones pluck out, more in the wheel paths and as the surface gets older.
	float rv = ravel * (0.6 + 0.6 * wheel) * (0.7 + 0.6 * fbm(sp * 1.5));
	float pit = step(st.y, rv * 0.45) * stone;
	float mottle = fbm(sp * 0.8) - 0.5;

	if (height_mode) {
		float h = 0.0;
		h += stone * mix(0.0008, 0.002, ox) - pit * 0.004 + (fines - 0.5) * 0.0006;
		h -= rut_depth * (band(m.x, wheel_paths.x, 0.35) + band(m.x, wheel_paths.y, 0.35)
			+ band(m.x, wheel_paths.z, 0.35) + band(m.x, wheel_paths.w, 0.35));
		float v = clamp(0.5 + h / 0.2, 0.0, 1.0);
		COLOR = vec4(vec3(v), 1.0);
	} else if (use_albedo && use_stones) {
		vec2 t = m / stone_tile_m;
		ivec2 ti = ivec2(floor(t));
		ivec2 c = min(ivec2(fract(t) * float(stone_cells)), ivec2(stone_cells - 1));
		int bl = int(texelFetch(stone_corners, ti, 0).r > 0.5);
		int br = int(texelFetch(stone_corners, ti + ivec2(1, 0), 0).r > 0.5);
		int tr = int(texelFetch(stone_corners, ti + ivec2(1, 1), 0).r > 0.5);
		int tl = int(texelFetch(stone_corners, ti + ivec2(0, 1), 0).r > 0.5);
		int code = bl + 2 * br + 4 * tr + 8 * tl;
		int x = code * stone_cells + c.x;
		int y = stone_cells - 1 - c.y;
		float a = texelFetch(stone_atlas, ivec2(x, stone_row * stone_cells + y), 0).r;
		float b = texelFetch(stone_atlas, ivec2(x, (stone_row + 1) * stone_cells + y), 0).r;
		float share = mix(a, b, stone_row_f);
		COLOR = vec4(to_srgb(vec3(binder_albedo + (stone_albedo - binder_albedo) * share)), 1.0);
	} else if (use_albedo) {
		COLOR = vec4(to_srgb(vec3(albedo)), 1.0);
	} else {
		vec3 binder = mix(fresh_color, aged_color, ox) * (1.0 + mottle * 0.18) * (0.92 + 0.16 * fines);
		// Stones show more once the binder film wears off them.
		float show = 0.08 + 0.45 * ox + 0.4 * ravel;
		vec3 rock = stone_color * (0.8 + 0.4 * st.y);
		vec3 col = mix(binder, mix(binder, rock, show), stone);
		col = mix(col, binder * 0.55, pit);
		if (use_fresh_texture) {
			// A new hot-mix surface (or overlay): the rolled mix photo, fading into the procedural surface as the
			// binder greys and the stones show.
			vec3 fresh = texture(fresh_texture, sp / fresh_texture_m).rgb;
			col = mix(col, fresh * (1.0 + mottle * 0.12), pow(1.0 - ox, 1.5) * 0.85);
		}
		// Tyre polish and rubber in the wheel paths; oil and fuel drips down the middle of the lane.
		col *= 1.0 - 0.10 * clamp(wheel, 0.0, 1.0) * min(surface_age / 3.0, 1.0);
		float oil = smoothstep(0.6, 0.78, fbm(sp * vec2(3.5, 1.2) + 11.0) + 0.25 * vnoise(sp * 9.0) - 0.12) * lane_mid * min(surface_age / 4.0, 1.0);
		col = mix(col, col * vec3(0.62, 0.6, 0.57), oil * 0.6);
		COLOR = vec4(col, 1.0);
	}
}
