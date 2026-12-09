// GS1 Ice v2.3 Batch 2: 3D Opaque Jagged Wavefront Water -> Ice Handover Header (Contract 3)
// Shared by B01 (ice_stylized_solid_v2.gdshader) and B03 streams.
// STRICT CONTRACT: ZERO ALPHA blending! Handover uses world-space crystal jagged coordinate + hard `discard`.

uniform bool phase_front_enabled = false;
uniform vec3 phase_front_origin_world = vec3(0.0, 0.0, 0.0);
uniform vec3 phase_front_dir_world = vec3(0.0, 0.0, 1.0);
uniform float phase_front_span_m = 3.2;
uniform float phase_front_progress : hint_range(-0.30, 1.40) = 1.0;
uniform float phase_front_band_width : hint_range(0.03, 0.45) = 0.16;
uniform float phase_front_jagged_amp : hint_range(0.0, 0.35) = 0.14;

float eval_phase_front_raw(vec3 world_pos) {
	vec3 dir = phase_front_dir_world;
	float d_len = max(length(dir), 1e-4);
	dir /= d_len;
	float along = dot(world_pos - phase_front_origin_world, dir);
	return along / max(phase_front_span_m, 0.1);
}

float eval_phase_front_coord(vec3 world_pos, vec3 world_nrm, sampler2D crack_tex) {
	float base_u = eval_phase_front_raw(world_pos);
	vec3 an = abs(normalize(world_nrm + vec3(1e-4)));
	vec2 uv_p;
	if (an.x >= an.y && an.x >= an.z) {
		uv_p = world_pos.zy * 0.62;
	} else if (an.y >= an.x && an.y >= an.z) {
		uv_p = world_pos.xz * 0.62;
	} else {
		uv_p = world_pos.xy * 0.62;
	}
	vec3 c_a = texture(crack_tex, uv_p).rgb;
	vec3 c_b = texture(crack_tex, uv_p * 1.95 + vec2(0.37, 0.61)).rgb;
	float jag = (c_a.g * 0.58 + c_b.b * 0.42 - 0.38) * phase_front_jagged_amp;
	return base_u + jag;
}

float eval_ice_burst_factor(float raw_coord) {
	if (!phase_front_enabled) {
		return 1.0;
	}
	float t = clamp((phase_front_progress - raw_coord) / max(phase_front_band_width, 0.02), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

float eval_ice_front_rime(float f_coord) {
	if (!phase_front_enabled) {
		return 0.0;
	}
	float dist_behind = phase_front_progress - f_coord;
	return (dist_behind >= 0.0) ? exp(-dist_behind / max(phase_front_band_width * 0.20, 0.012)) : 0.0;
}

void eval_water_front_handover(float f_coord, out float lock_flow, out float frost_lip, out bool should_discard) {
	lock_flow = 0.0;
	frost_lip = 0.0;
	should_discard = false;
	if (!phase_front_enabled) {
		return;
	}
	float lag = max(phase_front_band_width * 0.38, 0.032);
	float pre_chill = max(phase_front_band_width * 0.34, 0.042);
	if (f_coord < phase_front_progress - lag) {
		should_discard = true;
		return;
	}
	lock_flow = smoothstep(phase_front_progress + pre_chill, phase_front_progress - lag * 0.55, f_coord);
	frost_lip = smoothstep(phase_front_progress + pre_chill * 0.85, phase_front_progress - lag * 0.35, f_coord);
}
