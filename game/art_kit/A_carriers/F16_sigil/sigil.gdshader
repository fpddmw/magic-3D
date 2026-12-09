shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D strokes : repeat_disable, filter_linear;
uniform sampler2D gilding : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D etching : repeat_enable, filter_linear_mipmap;
uniform sampler2D host_stone : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D host_relief : repeat_enable, filter_linear_mipmap;
uniform float host_stone_uv_scale = 0.26;
uniform float host_mortar_cut : hint_range(0.0, 1.0) = 0.85;
uniform float front = 0.0;
uniform vec2 gap = vec2(0.0);
uniform bool sampled = false;
uniform float fill_bind = 0.0;
uniform float breath = 0.0;
uniform float pulse_phase = 0.0;
uniform bool clay = false;
uniform vec4 sigil_color : source_color = vec4(0.76, 0.84, 0.88, 1.0);
uniform float rim_hdr = 0.0;
uniform int motion_signature = -1;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 channels = texture(strokes, UV).rgb;
	float order = channels.g;
	if (channels.r < 0.40 || front <= 0.0 || order > front || (gap.x < gap.y && order >= gap.x && order <= gap.y)) { discard; }

	vec2 stone_uv = v_world_pos.xz * host_stone_uv_scale;
	vec4 h_col = texture(host_stone, stone_uv);
	vec4 h_rel = texture(host_relief, stone_uv);
	float host_mortar = clamp(max(1.0 - smoothstep(0.24, 0.56, h_rel.a), 1.0 - smoothstep(0.34, 0.88, h_col.a)), 0.0, 1.0);

	float bevel = 1.0 - channels.b;
	float groove = channels.b;
	if (host_mortar * host_mortar_cut > 0.84 && groove < 0.52) { discard; }

	bool has_uv2 = dot(UV2, UV2) > 1e-6;
	vec2 stroke_uv = has_uv2
		? vec2(UV2.x * 3.4, clamp(UV2.y, 0.03, 0.97))
		: vec2(UV.x * 2.2 + UV.y * 0.35, clamp(UV.y * 3.0, 0.03, 0.97));
	vec3 gild = texture(gilding, stroke_uv).rgb;
	vec3 chips = texture(etching, stroke_uv).rgb;

	// strokes.b == 1 inside inner groove, 0 at outer carved edge; combine V-groove chisel normals + host stone grain
	float duv = 0.0032;
	vec2 chip_duv = vec2(duv * 2.4, 0.0);
	vec2 chip_dvv = vec2(0.0, duv * 2.4);
	float h_x1 = texture(strokes, UV + vec2(duv, 0.0)).b * 0.82 - texture(etching, stroke_uv + chip_duv).r * 0.28;
	float h_x0 = texture(strokes, UV - vec2(duv, 0.0)).b * 0.82 - texture(etching, stroke_uv - chip_duv).r * 0.28;
	float h_y1 = texture(strokes, UV + vec2(0.0, duv)).b * 0.82 - texture(etching, stroke_uv + chip_dvv).r * 0.28;
	float h_y0 = texture(strokes, UV - vec2(0.0, duv)).b * 0.82 - texture(etching, stroke_uv - chip_dvv).r * 0.28;
	float dx = (h_x1 - h_x0) * 2.35;
	float dy = (h_y1 - h_y0) * 2.35;
	vec2 stone_slope = (h_rel.rg * 2.0 - 1.0) * 0.42;
	NORMAL = normalize(NORMAL + TANGENT * (dx + stone_slope.x) + BINORMAL * (dy + stone_slope.y));

	// Outer chiseled basalt undercut border vs inner hammered antique-bronze inlay, broken across stone mortar joints
	float mortar_break = smoothstep(0.38, 0.84, host_mortar) * host_mortar_cut;
	float inlay_mask = smoothstep(0.24, 0.72, groove + chips.r * 0.14) * (1.0 - mortar_break * 0.92);
	float edge_shoulder = smoothstep(0.06, 0.38, bevel) * (1.0 - smoothstep(0.45, 0.86, bevel)) * (1.0 - mortar_break);
	float rim = 0.28 + bevel * 0.48 + chips.r * 0.56;
	float reserve = (1.0 - smoothstep(fill_bind - 0.018, fill_bind + 0.018, order)) * fill_bind;

	vec3 carved_basalt_trench = mix(vec3(0.06, 0.08, 0.10), h_col.rgb * vec3(0.14, 0.17, 0.20), 0.45) * (0.75 + 0.35 * chips.g);
	float metal_grain = clamp(gild.r * 1.15 + chips.r * 0.45, 0.0, 1.0);
	vec3 bronze_base = mix(vec3(0.36, 0.27, 0.16), vec3(0.76, 0.60, 0.36), metal_grain);
	vec3 hammered_inlay = mix(bronze_base, bronze_base * (0.55 + 0.65 * sigil_color.rgb), 0.22);
	hammered_inlay *= (0.86 + 0.34 * chips.r);

	vec3 base_albedo = mix(carved_basalt_trench, hammered_inlay, inlay_mask) + vec3(0.05, 0.06, 0.07) * edge_shoulder;
	ALBEDO = base_albedo * (1.0 - mortar_break * 0.68);
	ROUGHNESS = mix(0.84, 0.24, inlay_mask * clamp(1.0 - chips.g * 0.35, 0.0, 1.0));
	METALLIC = mix(0.04, 0.84, inlay_mask);
	SPECULAR = mix(0.28, 0.68, inlay_mask);
	AO = mix(0.24, 1.0, inlay_mask) * (1.0 - mortar_break * 0.72);

	// Zero light pollution when unpowered (rim_hdr <= 0.0); restrained glow confined to deep core vein & intact stone
	float core_vein = smoothstep(0.56, 0.94, groove) * (0.45 + 0.55 * chips.r) * (1.0 - mortar_break * 0.85);
	vec3 inlay_col = mix(vec3(0.94, 0.72, 0.38), sigil_color.rgb, 0.40);
	float power_gate = float(sampled) * step(0.0001, rim_hdr);
	EMISSION = inlay_col * core_vein * rim * (rim_hdr * (0.28 + reserve * (0.42 + 0.14 * breath))) * power_gate;
	if (motion_signature >= 0) {
		float radius = length(UV - vec2(0.5));
		float rate = motion_signature == 2 ? 0.0 : (motion_signature == 3 || motion_signature == 0 ? 1.0 : -1.0);
		float progress = motion_signature == 4 ? UV.x : radius;
		float travel = 0.72 + 0.28 * sin(progress * 44.0 + pulse_phase * rate);
		EMISSION = inlay_col * core_vein * rim * (rim_hdr * (0.24 + 0.82 * travel)) * power_gate;
	}
	if (clay) { ALBEDO = vec3(0.46); EMISSION = vec3(0.0); METALLIC = 0.0; ROUGHNESS = 0.72; }
}
