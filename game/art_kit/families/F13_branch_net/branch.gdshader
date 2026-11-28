shader_type spatial;
render_mode cull_disabled;

uniform sampler2D swatch : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D channels : repeat_enable, filter_linear_mipmap;
uniform sampler2D metalwork : source_color, repeat_enable, filter_linear_mipmap;
uniform bool gilt = false;
uniform bool clay = false;
uniform float front = 0.0;
uniform float flow_phase = 0.0;
uniform float energized = 0.0;
uniform vec4 pulses = vec4(-2.0);
uniform vec3 root_offset = vec3(0.0);
uniform vec3 tip_offset = vec3(0.0);
uniform bool severed = false;
uniform float fracture = 0.5;
uniform float retreat = 0.0;

void vertex() {
	VERTEX += mix(root_offset,tip_offset,UV2.x);
	if (severed) {
		float d = abs(UV2.x - fracture);
		VERTEX.y -= retreat * (0.045 + 0.065 * sin(3.14159 * UV2.x)) * exp(-4.0 * d);
	}
}

void fragment() {
	float s = UV2.x;
	if (front <= 0.0 || s > front) { discard; }
	float left_tip = min(front,fracture) * (1.0 - retreat);
	float right_tip = mix(fracture, max(fracture,front), retreat);
	if (severed && (retreat >= 0.999 || (s >= left_tip && s <= right_tip))) { discard; }
	vec3 sample_color = texture(swatch, UV).rgb;
	vec3 masks = texture(channels, UV).rgb;
	vec3 metal = gilt ? vec3(0.49,0.26,0.063) : vec3(0.30,0.55,0.50);
	vec3 base = mix(metal * 0.34, sample_color, 0.55);
	bool binding = UV.y > 1.5;
	if (binding) {
		metal = vec3(0.43,0.28,0.12);
		base = vec3(0.16,0.089,0.032) + texture(metalwork, UV*vec2(3.0,0.75)).rgb*0.85;
	}
	float grain = 0.38 + 0.62 * masks.r;
	float wave = 0.5 + 0.5 * cos(6.28318 * (3.0*s-flow_phase));
	vec4 dist = abs(vec4(s)-pulses);
	vec4 peaks = 1.0-smoothstep(vec4(0.008),vec4(0.090),dist);
	float crest = max(max(peaks.x,peaks.y),max(peaks.z,peaks.w));
	ALBEDO = base;
	METALLIC = 0.56;
	ROUGHNESS = 0.29 + 0.34*masks.g;
	EMISSION = metal * grain * energized * (0.28 + 0.28*wave) * (binding ? 0.35 : 1.0) + vec3(2.9,1.37,0.44) * crest * (0.55+grain);
	if (energized < 0.5) {
		ALBEDO = mix(vec3(0.15,0.16,0.15),base,0.22);
		METALLIC = 0.10; ROUGHNESS = 0.78;
	}
	if (severed) {
		SPECULAR = 0.0; METALLIC = 0.0; ROUGHNESS = 0.92;
		ALBEDO = mix(vec3(0.092,0.085,0.071),base,0.09);
		EMISSION = vec3(0.0);
	}
	if (clay) {
		ALBEDO = vec3(0.43); METALLIC = 0.0; ROUGHNESS = 0.68; EMISSION = vec3(0.0);
	}
}
