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
uniform vec4 ab_rect = vec4(0.28009, 0.60590, 0.43981, 0.32986);
uniform float head_angle_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 head_angle_rect = vec4(0.03704, 0.01736, 0.92593, 0.46875);
uniform float chest_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chest_rect = vec4(0.28472, 0.41493, 0.43981, 0.32986);
uniform float face_pallor : hint_range(0.0, 1.0) = 0.0;  // Vagal shock / nausea sudden pallor!
uniform float face_flush : hint_range(0.0, 1.0) = 0.0;   // Hypoxia / panting cheek flush!
uniform vec2 face_tremor = vec2(0.0);                    // Micro eye/expression tremor on low lucidity!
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

void apply_dent_detail(vec4 d, vec4 meta, vec2 base_uv, inout vec2 uv, inout vec2 normal_off, inout float dent_depth, inout float fold_shade) {
	if (d.w <= 0.01 && meta.z <= 0.001) {
		return;
	}
	vec2 delta = vec2((base_uv.x - d.x) * body_aspect, base_uv.y - d.y);
	// Anisotropic glove-shaped pocket (wider horizontally along knuckle ridge, tighter vertically)
	vec2 aniso = vec2(delta.x / 1.22, delta.y / 0.86);
	float dist = length(aniso);
	float r = max(d.z, 0.001);

	if (d.w > 0.01) {
		if (dist < r) {
			float q = dist / r;
			float w = cos(q * 1.5707963);
			float profile = w * w * (1.25 - 0.25 * w);
			dent_depth += profile * d.w;
			vec2 dir = dist > 0.0005 ? (aniso / dist) : vec2(0.0);
			float slope = sin(q * 3.1415926) * d.w;
			normal_off += dir * (slope * 0.85);
			// Gentle depth parallax on soft tissue only (rigid bony skull NEVER warps!)
			float soft_uv_mask = smoothstep(0.43, 0.50, base_uv.y);
			vec2 drag = meta.xy * (0.006 * profile * d.w * soft_uv_mask);
			uv += (vec2(dir.x / body_aspect, dir.y) * (0.0085 * profile * d.w) - drag) * soft_uv_mask;
		}
		// Plush volume-preserving torus lip around sunken fist (no radial paper folds!)
		if (dist > r * 0.68 && dist < r * 1.72) {
			float rim_u = (dist - r * 0.68) / (r * 1.04);
			float bulge = sin(rim_u * 3.1415926);
			bulge = bulge * bulge * 0.42 * d.w;
			fold_shade += bulge * 0.24;
			vec2 dir = aniso / max(dist, 0.0005);
			normal_off -= dir * (bulge * 0.72);
		}
	}

	// Subtle plush compression ring (pillow feel, no liquid water-bag ripple)
	if (meta.w > 0.5 && meta.z > 0.005 && meta.z < 0.32 && base_uv.y > 0.67 && base_uv.y < 0.88) {
		float real_dist = length(delta);
		float wave_r = meta.z * 0.28;
		float band = abs(real_dist - wave_r);
		if (band < 0.022) {
			float wave_env = cos((band / 0.022) * 1.5707963) * exp(-meta.z * 6.5);
			vec2 wdir = real_dist > 0.0005 ? (delta / real_dist) : vec2(0.0, 1.0);
			float sign_wave = (real_dist > wave_r) ? 1.0 : -1.0;
			normal_off += wdir * (wave_env * sign_wave * 0.16);
		}
	}
}

void apply_flush_field(vec4 fm, float age_s, vec2 uv, inout float flush_amt, inout float blanch_amt) {
	if (fm.w <= 0.01) {
		return;
	}
	vec2 delta = vec2((uv.x - fm.x) * body_aspect, uv.y - fm.y);
	float dist = length(delta);
	// Hyperemia blooms outward as age grows from 0.0 -> 0.35s
	float bloom_r = fm.z * mix(0.62, 1.12, clamp(age_s / 0.35, 0.0, 1.0));
	if (dist < bloom_r) {
		float fw = 1.0 - dist / max(bloom_r, 0.001);
		if (age_s < 0.14) {
			// Brief pale pressure blanching right as the fist compresses capillaries
			blanch_amt += fw * fw * (1.0 - age_s / 0.14) * 0.28;
		}
		float bloom_in = clamp((age_s - 0.06) / 0.22, 0.0, 1.0);
		flush_amt += fw * fw * fm.w * bloom_in;
	}
}

void fragment() {
	vec2 uv = UV;
	vec2 normal_off = vec2(0.0);
	float dent_depth = 0.0;
	float fold_shade = 0.0;

	apply_dent_detail(dent0, dent_meta0, UV, uv, normal_off, dent_depth, fold_shade);
	apply_dent_detail(dent1, dent_meta1, UV, uv, normal_off, dent_depth, fold_shade);
	apply_dent_detail(dent2, dent_meta2, UV, uv, normal_off, dent_depth, fold_shade);
	apply_dent_detail(dent3, dent_meta3, UV, uv, normal_off, dent_depth, fold_shade);

	// Live 13x9 3D Cylindrical Soft-Body Heightfield Normal & Deep Z-Sink Pocket Lighting (clamped below 3/4 bony costal arch!)
	float uc_rib = 0.480 + (0.70 - 0.65) * 0.22;
	float hw_rib = 0.146 + 0.048 * pow((0.70 - 0.735) / 0.135, 2.0);
	float theta_rib = asin(clamp((UV.x - uc_rib) / hw_rib, -0.995, 0.995)) + 0.42;
	float costal_v = clamp(0.668 + pow(min(abs(theta_rib) / 1.15, 1.15), 1.38) * 0.095, 0.668, 0.772);
	float below_rib = smoothstep(costal_v - 0.008, costal_v + 0.012, UV.y);
	float uc_v = 0.480 + (UV.y - 0.65) * 0.22;
	float tw_v = (UV.y - 0.735) / 0.135;
	float hw_v = 0.146 + 0.048 * tw_v * tw_v + max(0.0, UV.y - 0.75) * 0.16;
	float cyl_s = (UV.x - uc_v) / max(hw_v, 0.05);
	if (phys_active > 0.5 && abs(cyl_s) < 1.02 && UV.y > 0.655 && UV.y < 0.875) {
		float alpha_v = asin(clamp(cyl_s, -0.995, 0.995));
		vec2 puv = vec2(clamp(alpha_v / 1.42 * 0.5 + 0.5, 0.0, 1.0), (UV.y - 0.655) / 0.22);
		vec2 texel = vec2(1.0 / 12.0, 1.0 / 8.0);
		float z_c = (texture(phys_field, puv).b - 0.5) * 4.8 * below_rib;
		float z_l = (texture(phys_field, clamp(puv - vec2(texel.x, 0.0), vec2(0.0), vec2(1.0))).b - 0.5) * 4.8;
		float z_r = (texture(phys_field, clamp(puv + vec2(texel.x, 0.0), vec2(0.0), vec2(1.0))).b - 0.5) * 4.8;
		float z_u = (texture(phys_field, clamp(puv - vec2(0.0, texel.y), vec2(0.0), vec2(1.0))).b - 0.5) * 4.8;
		float z_d = (texture(phys_field, clamp(puv + vec2(0.0, texel.y), vec2(0.0), vec2(1.0))).b - 0.5) * 4.8;
		vec2 grad = vec2(z_r - z_l, z_d - z_u) * below_rib;
		// Taut elastic skin pulling inward into the sunken fist pocket + sharp bony costal-arch ledge!
		normal_off += grad * 1.75;
		dent_depth += max(0.0, -z_c) * 1.05;
		uv += grad * vec2(0.018, 0.015);
	}

	vec4 col = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));

	// Full-Head 3D-Angle Redrawn Keyframe Swap (replaces RGB+Alpha above collarbone seam so zero double-head!)
	vec2 huv = (UV - head_angle_rect.xy) / head_angle_rect.zw;
	bool head_swapped = false;
	if (head_angle_blend > 0.01 && huv.x > 0.0 && huv.x < 1.0 && huv.y > 0.0 && huv.y < 1.0) {
		vec4 hcol = texture(head_angle_tex, huv);
		float h_seam = 1.0 - smoothstep(0.90, 1.0, huv.y);
		float h_w = clamp(head_angle_blend * h_seam, 0.0, 1.0);
		col = mix(col, hcol, h_w);
		head_swapped = (h_w > 0.5);
	}
	if (col.a < 0.02) {
		discard;
	}

	// Seamless facial expression overlay + autonomic pallor/flush/eye-tremor physiology layer!
	vec2 fuv = (uv - face_rect.xy) / face_rect.zw;
	if (fuv.x > 0.0 && fuv.x < 1.0 && fuv.y > 0.0 && fuv.y < 1.0) {
		if (!head_swapped && face_blend > 0.01) {
			vec4 fcol = texture(face_tex, clamp(fuv + face_tremor, vec2(0.0), vec2(1.0)));
			col.rgb = mix(col.rgb, fcol.rgb, clamp(fcol.a * face_blend, 0.0, 1.0));
		}
		float fmask = sin(fuv.x * 3.1415926) * sin(fuv.y * 3.1415926);
		if (face_pallor > 0.01) {
			float lum = dot(col.rgb, vec3(0.299, 0.587, 0.114));
			vec3 pale = mix(vec3(lum), vec3(0.84, 0.89, 0.96), 0.35);
			col.rgb = mix(col.rgb, pale, clamp(face_pallor * 0.55 * fmask, 0.0, 0.55));
		}
		if (face_flush > 0.01) {
			float cheek_l = exp(-dot((fuv - vec2(0.28, 0.64)) * vec2(3.6, 4.5), (fuv - vec2(0.28, 0.64)) * vec2(3.6, 4.5)));
			float cheek_r = exp(-dot((fuv - vec2(0.72, 0.64)) * vec2(3.6, 4.5), (fuv - vec2(0.72, 0.64)) * vec2(3.6, 4.5)));
			col.rgb = mix(col.rgb, vec3(0.98, 0.42, 0.50), clamp((cheek_l + cheek_r) * face_flush * 0.48, 0.0, 0.45));
		}
	}

	// Whole-Abdomen Fighting-Manga Block Swap (sampled on unwarped UV so hand-drawn 3/4 anatomy never pinches!)
	vec2 auv = (UV - ab_rect.xy) / ab_rect.zw;
	float ab_swap_mask = 0.0;
	if (ab_blend > 0.01 && auv.x > 0.0 && auv.x < 1.0 && auv.y > 0.0 && auv.y < 1.0) {
		vec4 acol = texture(ab_tex, auv);
		ab_swap_mask = clamp(acol.a * ab_blend, 0.0, 1.0);
		col.rgb = mix(col.rgb, acol.rgb, ab_swap_mask);
	}
	// Chest / Sternum Fighting-Manga Block Swap (sports-bra compression & sternum shockwave!)
	vec2 cuv = (UV - chest_rect.xy) / chest_rect.zw;
	float chest_swap_mask = 0.0;
	if (chest_blend > 0.01 && cuv.x > 0.0 && cuv.x < 1.0 && cuv.y > 0.0 && cuv.y < 1.0) {
		vec4 ccol = texture(chest_tex, cuv);
		chest_swap_mask = clamp(ccol.a * chest_blend, 0.0, 1.0);
		col.rgb = mix(col.rgb, ccol.rgb, chest_swap_mask);
	}
	float proc_ab_keep = 1.0 - max(ab_swap_mask, chest_swap_mask) * 0.80;

	// Dynamic Abdominal Micro-Anatomy (Real Inverted-V Costal Arch Bony Ledge + Rectus Abdominis Brace!)
	if (uv.y > 0.65 && uv.y < 0.87) {
		float ab_mask = sin(clamp((uv.y - 0.66) / 0.21, 0.0, 1.0) * 3.1415926);
		// 1. Sharp Inverted-V Costal Arch bony ledge when soft belly sinks behind rigid ribs!
		float arch_d = abs(uv.y - costal_v);
		float rib_shadow = max(costal_relief, clamp(dent_depth * 0.75, 0.0, 1.1)) * proc_ab_keep;
		if (rib_shadow > 0.01 && arch_d < 0.028 && uv.x > 0.29 && uv.x < 0.71) {
			float aw = cos((arch_d / 0.028) * 1.5707963);
			if (uv.y < costal_v) {
				col.rgb += vec3(1.0, 0.94, 0.90) * (aw * aw * clamp(rib_shadow, 0.0, 1.0) * 0.14);
			} else {
				col.rgb = mix(col.rgb, col.rgb * vec3(0.56, 0.36, 0.40), aw * aw * clamp(rib_shadow, 0.0, 1.0) * 0.65);
			}
		}
		// 2. Rectus Abdominis & Linea Alba muscle tensing contrast during Phase-2 contraction
		if (ab_brace > 0.01 && proc_ab_keep > 0.05) {
			float mid_line = exp(-pow((uv.x - 0.50) / 0.018, 2.0));
			float ob_l = exp(-pow((uv.x - 0.39) / 0.024, 2.0));
			float ob_r = exp(-pow((uv.x - 0.61) / 0.024, 2.0));
			float groove = clamp(mid_line * 0.75 + (ob_l + ob_r) * 0.55, 0.0, 1.0) * ab_mask * below_rib * proc_ab_keep;
			float ridge = exp(-pow((abs(uv.x - 0.50) - 0.052) / 0.022, 2.0)) * ab_mask * below_rib * proc_ab_keep;
			col.rgb *= (1.0 - groove * ab_brace * 0.16);
			col.rgb += vec3(1.0, 0.94, 0.90) * (ridge * ab_brace * 0.07);
		}
	}

	// Blanch-to-Flush physiological hyperemia
	float flush_amt = 0.0;
	float blanch_amt = 0.0;
	apply_flush_field(flush0, flush_ages.x, uv, flush_amt, blanch_amt);
	apply_flush_field(flush1, flush_ages.y, uv, flush_amt, blanch_amt);
	apply_flush_field(flush2, flush_ages.z, uv, flush_amt, blanch_amt);
	apply_flush_field(flush3, flush_ages.w, uv, flush_amt, blanch_amt);
	col.rgb = mix(col.rgb, vec3(1.0, 0.95, 0.92), clamp(blanch_amt * proc_ab_keep, 0.0, 0.35));
	col.rgb = mix(col.rgb, vec3(0.95, 0.34, 0.42), clamp(flush_amt * 0.52 * proc_ab_keep, 0.0, 0.48));

	// Deep 3D Concave Fist-Sink Cavity Lighting (dark buried pocket + taut elastic-skin rim highlight + creases!)
	if ((dent_depth > 0.005 || length(normal_off) > 0.005 || abs(fold_shade) > 0.005) && proc_ab_keep > 0.05) {
		float ao = clamp(dent_depth * 0.68 * proc_ab_keep, 0.0, 0.76);
		col.rgb = mix(col.rgb, col.rgb * vec3(0.42, 0.24, 0.30), ao);
		float light_dot = dot(normal_off, vec2(0.08, 1.0)) * proc_ab_keep;
		if (light_dot < 0.0) {
			col.rgb *= (1.0 + clamp(light_dot * 0.46, -0.55, 0.0));
		} else {
			col.rgb += vec3(1.0, 0.93, 0.88) * clamp(light_dot * 0.36, 0.0, 0.42);
		}
		// Apply radial tension fold micro-shadow / highlight ridges
		if (fold_shade < 0.0) {
			col.rgb *= (1.0 + fold_shade * 0.78 * proc_ab_keep);
		} else {
			col.rgb += vec3(1.0, 0.95, 0.91) * (fold_shade * 0.30 * proc_ab_keep);
		}
	}

	col.rgb = mix(col.rgb, vec3(1.0, 0.72, 0.74), impact_tint * 0.22);
	COLOR = col;
}
