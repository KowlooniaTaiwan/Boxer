shader_type canvas_item;

// Live2D High-Detail Abdominal Soft-Body Shader (5-Layer Sakuga Impact Detail):
// 1. Anisotropic glove-shaped directional pocket & skin drag
// 2. Expanding soft-tissue shockwave ripple across the abdomen
// 3. Radial skin tension folds, costal-arch under-rib relief shadow & rectus abdominis brace contrast
// 4. Blanch-to-flush physiological hyperemia (brief pressure blanch -> blooming pink flush)
// 5. Seamless Live2D facial expression blending

uniform sampler2D face_tex : filter_linear;
uniform sampler2D ab_tex : filter_linear;
uniform sampler2D head_angle_tex : filter_linear;
uniform sampler2D chest_tex : filter_linear;
uniform sampler2D phys_field : filter_linear; // Live 13x9 SoftBodyPhysics (dx, dy, dz) heightfield!
uniform float phys_active = 0.0;
uniform float face_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 face_rect = vec4(0.26157, 0.15278, 0.41667, 0.28646);
uniform float ab_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ab_rect = vec4(0.08333, 0.37500, 0.83333, 0.62500);
uniform float head_angle_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 head_angle_rect = vec4(0.03704, 0.01736, 0.92593, 0.46875);
uniform float chest_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chest_rect = vec4(0.28472, 0.41493, 0.43981, 0.32986);
uniform float face_pallor : hint_range(0.0, 1.0) = 0.0;  // Vagal shock / nausea sudden pallor!
uniform float face_flush : hint_range(0.0, 1.0) = 0.0;   // Hypoxia / panting cheek flush!
uniform vec2 face_tremor = vec2(0.0);                    // Micro eye/expression tremor on low lucidity!
uniform vec4 face_var_param = vec4(0.0, 0.0, 1.0, 0.0);  // 3-variant micro UV offset/scale
uniform vec3 face_var_tint = vec3(1.0);                  // 3-variant complexion shift
uniform float impact_tint : hint_range(0.0, 1.0) = 0.0;
uniform float body_aspect = 0.75;
uniform float ab_brace : hint_range(0.0, 1.2) = 0.0;       // Phase-2 rectus abdominis tensing
uniform float costal_relief : hint_range(0.0, 1.2) = 0.0;  // Upper-abdomen under-rib shadow relief

// Up to 4 active dents: xy=uv, z=radius, w=strength
uniform vec4 dent0 = vec4(0.0);
uniform vec4 dent1 = vec4(0.0);
uniform vec4 dent2 = vec4(0.0);
uniform vec4 dent3 = vec4(0.0);
// Companion metadata per dent: xy=punch_dir, z=age_norm (0..1), w=is_abdomen (0 or 1)
uniform vec4 dent_meta0 = vec4(0.0);
uniform vec4 dent_meta1 = vec4(0.0);
uniform vec4 dent_meta2 = vec4(0.0);
uniform vec4 dent_meta3 = vec4(0.0);

// Up to 4 hyperemia marks: xy=uv, z=radius, w=alpha; age_norm packed via flush_age
uniform vec4 flush0 = vec4(0.0);
uniform vec4 flush1 = vec4(0.0);
uniform vec4 flush2 = vec4(0.0);
uniform vec4 flush3 = vec4(0.0);
uniform vec4 flush_ages = vec4(1.0); // 0.0 = just hit (blanch), >= 0.15 = blooming flush

// Plan 2C: Persistent Cumulative Localized Damage (up to 8 bruised zones: xy=uv, z=radius, w=damage_norm 0..1)
uniform vec4 bruise0 = vec4(0.0);
uniform vec4 bruise1 = vec4(0.0);
uniform vec4 bruise2 = vec4(0.0);
uniform vec4 bruise3 = vec4(0.0);
uniform vec4 bruise4 = vec4(0.0);
uniform vec4 bruise5 = vec4(0.0);
uniform vec4 bruise6 = vec4(0.0);
uniform vec4 bruise7 = vec4(0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_bruise(vec2 p) {
	return vnoise(p) * 0.58 + vnoise(p * 2.13 + 7.4) * 0.28 + vnoise(p * 4.31 + 13.1) * 0.14;
}

void apply_flush_field(vec4 fm, float age_s, vec2 uv, inout float flush_amt, inout float blanch_amt) {
	if (fm.w <= 0.01) {
		return;
	}
	vec2 delta = vec2((uv.x - fm.x) * body_aspect, uv.y - fm.y);
	float dist = length(delta);
	float bloom_r = fm.z * mix(0.62, 1.12, clamp(age_s / 0.35, 0.0, 1.0));
	if (dist < bloom_r) {
		float fw = 1.0 - dist / max(bloom_r, 0.001);
		if (age_s < 0.14) {
			blanch_amt += fw * fw * (1.0 - age_s / 0.14) * 0.28;
		}
		float bloom_in = clamp((age_s - 0.06) / 0.22, 0.0, 1.0);
		flush_amt += fw * fw * fm.w * bloom_in;
	}
}

void apply_bruise_slot(vec4 br, float idx, vec2 uv, float skin_mask, inout vec3 rgb) {
	if (br.w <= 0.10) {
		return;
	}
	vec2 dlt = vec2((uv.x - br.x) * body_aspect, uv.y - br.y);
	float dist = length(dlt);
	float max_r = br.z * (0.85 + 0.35 * br.w);
	if (dist >= max_r * 1.25) {
		return;
	}
	float n = fbm_bruise(uv * vec2(26.0, 34.0) + vec2(idx * 3.7, idx * 1.9));
	float org_dist = dist / max(max_r, 0.001) + (n - 0.5) * 0.42;
	float outer_w = 1.0 - smoothstep(0.18, 1.08, org_dist);
	float core_w  = 1.0 - smoothstep(0.02, 0.62, org_dist);
	float rim_w   = smoothstep(0.45, 0.78, org_dist) * (1.0 - smoothstep(0.78, 1.12, org_dist));

	float st1 = smoothstep(0.10, 0.36, br.w);
	float st2 = smoothstep(0.36, 0.72, br.w);
	float st3 = smoothstep(0.70, 0.98, br.w);

	rgb = mix(rgb, vec3(0.96, 0.36, 0.44), outer_w * st1 * 0.42 * skin_mask);
	rgb = mix(rgb, vec3(0.62, 0.19, 0.38), (core_w * 0.75 + outer_w * 0.25) * st2 * 0.52 * skin_mask);
	rgb = mix(rgb, vec3(0.32, 0.18, 0.46), core_w * st3 * 0.58 * skin_mask);
	rgb = mix(rgb, vec3(0.78, 0.66, 0.36), rim_w * st3 * 0.24 * skin_mask);
	float sheen = smoothstep(0.62, 0.84, n) * core_w * (st2 * 0.14 + st3 * 0.16) * skin_mask;
	rgb += vec3(1.0, 0.96, 0.95) * sheen;
}

void fragment() {
	// Plan 1A: ZERO UV warping! Keep every pixel 100% crisp and undistorted.
	vec2 uv = UV;
	vec4 col = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));

	// 1. Unified Whole-Torso Headless Impact Swap (shoulders + chest + abdomen + shorts in 1 cohesive drawing!)
	vec2 auv = (UV - ab_rect.xy) / ab_rect.zw;
	if (ab_blend > 0.01 && auv.x > 0.0 && auv.x < 1.0 && auv.y > 0.0 && auv.y < 1.0) {
		vec4 acol = texture(ab_tex, auv);
		float neck_keep = smoothstep(0.425, 0.455, UV.y);
		float t_w = clamp(ab_blend * neck_keep, 0.0, 1.0);
		col = mix(col, acol, t_w);
	}

	// 2. Full-Head 3D-Angle Redrawn Keyframe Swap (CHIN/TEMPLE/STERNUM whip only)
	vec2 huv = (UV - head_angle_rect.xy) / head_angle_rect.zw;
	bool head_swapped = false;
	if (head_angle_blend > 0.01 && huv.x > 0.0 && huv.x < 1.0 && huv.y > 0.0 && huv.y < 1.0) {
		vec4 hcol = texture(head_angle_tex, huv);
		float h_seam = 1.0 - smoothstep(0.955, 1.0, huv.y);
		float h_w = clamp(head_angle_blend * h_seam, 0.0, 1.0);
		col = mix(col, hcol, h_w);
		head_swapped = (h_w > 0.5);
	}
	if (col.a < 0.02) {
		discard;
	}

	// 3. Seamless facial expression overlay (ZERO UV scaling/shifting -> zero face distortion!)
	vec2 fuv = (uv - face_rect.xy) / face_rect.zw;
	if (fuv.x > 0.0 && fuv.x < 1.0 && fuv.y > 0.0 && fuv.y < 1.0) {
		if (!head_swapped && face_blend > 0.01) {
			vec4 fcol = texture(face_tex, clamp(fuv, vec2(0.0), vec2(1.0)));
			fcol.rgb *= face_var_tint;
			col.rgb = mix(col.rgb, fcol.rgb, clamp(fcol.a * face_blend, 0.0, 1.0));
		}
		float fmask = sin(fuv.x * 3.1415926) * sin(fuv.y * 3.1415926);
		if (face_pallor > 0.01) {
			float lum = dot(col.rgb, vec3(0.299, 0.587, 0.114));
			vec3 pale = mix(vec3(lum), vec3(0.84, 0.89, 0.96), 0.35);
			col.rgb = mix(col.rgb, pale, clamp(face_pallor * 0.55 * fmask, 0.0, 0.55));
		}
		if (face_flush > 0.01) {
			vec2 cl = (fuv - vec2(0.28, 0.64)) * vec2(3.6, 4.5);
			vec2 cr = (fuv - vec2(0.72, 0.64)) * vec2(3.6, 4.5);
			float cheek = exp(-dot(cl, cl)) + exp(-dot(cr, cr));
			col.rgb = mix(col.rgb, vec3(0.98, 0.42, 0.50), clamp(cheek * face_flush * 0.48, 0.0, 0.45));
		}
	}

	// Skin-tone mask so flushes & bruises tint skin naturally without staining navy bra/shorts or crimson hair!
	float skin_lum = dot(col.rgb, vec3(0.299, 0.587, 0.114));
	float skin_warm = col.r - col.b;
	float skin_mask = smoothstep(0.42, 0.62, skin_lum) * smoothstep(0.03, 0.14, skin_warm) * smoothstep(0.32, 0.52, col.g);

	// 4. Transient Blanch-to-Flush physiological hyperemia
	float flush_amt = 0.0;
	float blanch_amt = 0.0;
	apply_flush_field(flush0, flush_ages.x, uv, flush_amt, blanch_amt);
	apply_flush_field(flush1, flush_ages.y, uv, flush_amt, blanch_amt);
	apply_flush_field(flush2, flush_ages.z, uv, flush_amt, blanch_amt);
	apply_flush_field(flush3, flush_ages.w, uv, flush_amt, blanch_amt);
	col.rgb = mix(col.rgb, vec3(1.0, 0.95, 0.92), clamp(blanch_amt * skin_mask, 0.0, 0.32));
	col.rgb = mix(col.rgb, vec3(0.95, 0.34, 0.42), clamp(flush_amt * 0.48 * skin_mask, 0.0, 0.44));

	// 5. Plan 2C: Persistent Cumulative Multi-Stage Localized Bruising
	apply_bruise_slot(bruise0, 0.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise1, 1.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise2, 2.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise3, 3.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise4, 4.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise5, 5.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise6, 6.0, uv, skin_mask, col.rgb);
	apply_bruise_slot(bruise7, 7.0, uv, skin_mask, col.rgb);

	col.rgb = mix(col.rgb, vec3(1.0, 0.72, 0.74), impact_tint * 0.20);
	COLOR = col;
}
