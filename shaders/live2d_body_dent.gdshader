shader_type canvas_item;

// Live2D Soft-Body Indentation + Seamless Facial Expression Blending + 3D Concave Crater Shader
uniform sampler2D face_tex : filter_linear;
uniform float face_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 face_rect = vec4(0.34259, 0.23090, 0.25463, 0.17361); // (296/864, 266/1152, 220/864, 200/1152)
uniform float impact_tint : hint_range(0.0, 1.0) = 0.0;
uniform float body_aspect = 0.75; // 864 / 1152

// Up to 4 active soft-body impact dents in UV space: xy=uv, z=radius, w=strength
uniform vec4 dent0 = vec4(0.0);
uniform vec4 dent1 = vec4(0.0);
uniform vec4 dent2 = vec4(0.0);
uniform vec4 dent3 = vec4(0.0);

// Up to 4 lingering warm skin flush marks in UV space: xy=uv, z=radius, w=alpha
uniform vec4 flush0 = vec4(0.0);
uniform vec4 flush1 = vec4(0.0);
uniform vec4 flush2 = vec4(0.0);
uniform vec4 flush3 = vec4(0.0);

void apply_dent_field(vec4 d, vec2 base_uv, inout vec2 uv, inout vec2 normal_off, inout float dent_depth) {
	if (d.w <= 0.01) {
		return;
	}
	vec2 delta = vec2((base_uv.x - d.x) * body_aspect, base_uv.y - d.y);
	float dist = length(delta);
	float r = max(d.z, 0.001);
	if (dist < r) {
		float q = dist / r;
		float w = cos(q * 1.5707963);
		float profile = w * w;
		dent_depth += profile * d.w;
		vec2 dir = dist > 0.0005 ? (delta / dist) : vec2(0.0);
		float slope = sin(q * 3.1415926) * d.w;
		normal_off += dir * slope;
		uv += vec2(dir.x / body_aspect, dir.y) * (0.018 * profile * d.w);
	} else if (dist < r * 1.65) {
		float rim_u = (dist - r) / (r * 0.65);
		float bulge = sin(rim_u * 3.1415926) * 0.25 * d.w;
		vec2 dir = delta / max(dist, 0.0005);
		normal_off -= dir * bulge * 0.45;
	}
}

void apply_flush_field(vec4 fm, vec2 uv, inout float flush_amt) {
	if (fm.w <= 0.01) {
		return;
	}
	vec2 delta = vec2((uv.x - fm.x) * body_aspect, uv.y - fm.y);
	float dist = length(delta);
	if (dist < fm.z) {
		float fw = 1.0 - dist / max(fm.z, 0.001);
		flush_amt += fw * fw * fm.w;
	}
}

void fragment() {
	vec2 uv = UV;
	vec2 normal_off = vec2(0.0);
	float dent_depth = 0.0;

	apply_dent_field(dent0, UV, uv, normal_off, dent_depth);
	apply_dent_field(dent1, UV, uv, normal_off, dent_depth);
	apply_dent_field(dent2, UV, uv, normal_off, dent_depth);
	apply_dent_field(dent3, UV, uv, normal_off, dent_depth);

	vec4 col = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0)));
	if (col.a < 0.02) {
		discard;
	}

	// Seamless facial expression overlay
	if (face_blend > 0.01) {
		vec2 fuv = (uv - face_rect.xy) / face_rect.zw;
		if (fuv.x > 0.0 && fuv.x < 1.0 && fuv.y > 0.0 && fuv.y < 1.0) {
			vec4 fcol = texture(face_tex, fuv);
			col.rgb = mix(col.rgb, fcol.rgb, clamp(fcol.a * face_blend, 0.0, 1.0));
		}
	}

	// Persistent warm skin flush marks
	float flush_amt = 0.0;
	apply_flush_field(flush0, uv, flush_amt);
	apply_flush_field(flush1, uv, flush_amt);
	apply_flush_field(flush2, uv, flush_amt);
	apply_flush_field(flush3, uv, flush_amt);
	col.rgb = mix(col.rgb, vec3(0.95, 0.34, 0.42), clamp(flush_amt * 0.52, 0.0, 0.48));

	// Overhead spotlight 3D concave crater lighting
	if (dent_depth > 0.005 || length(normal_off) > 0.005) {
		float ao = clamp(dent_depth * 0.55, 0.0, 0.58);
		col.rgb = mix(col.rgb, col.rgb * vec3(0.56, 0.36, 0.40), ao);
		float light_dot = dot(normal_off, vec2(0.08, 1.0));
		if (light_dot < 0.0) {
			col.rgb *= (1.0 + light_dot * 0.38);
		} else {
			col.rgb += vec3(1.0, 0.92, 0.86) * clamp(light_dot * 0.28, 0.0, 0.32);
		}
	}

	col.rgb = mix(col.rgb, vec3(1.0, 0.72, 0.74), impact_tint * 0.24);
	COLOR = col;
}
