shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://art_kit/effects/front_segments.gdshaderinc"
uniform sampler2D flow_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D erosion_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D pressure_ripples : filter_linear, repeat_enable;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float art_clock;
uniform float mist_density = 1.;
uniform float reveal = 1.;
uniform bool central_gather = false;
uniform float erosion = -0.05;
uniform float retreat;
uniform float flow_speed = 1.;
uniform float edge_gain = 1.;
uniform float distortion;
uniform int optical_pack = 0;
uniform bool gray_preview = false;
uniform bool closed_front = false;
uniform vec3 windup_shape = vec3(0.0); // Faceted growth, spiral compression, lens pinch.
uniform float windup_envelope = 0.0;
uniform float detached_decay = 0.0;
uniform float optical_absorption : hint_range(0.0, 1.0) = 0.0;
uniform float optical_transmission : hint_range(0.0, 1.0) = 1.0;
uniform float cold_edge : hint_range(0.0, 3.0) = .38;
uniform vec4 family_core : source_color = vec4(1.0);
uniform sampler2D wake_map : repeat_disable, filter_linear_mipmap;
uniform float core_hdr = 0.0;

void vertex() {
	float s = UV2.x;
	float v = UV.y;
	vec3 shape = windup_shape * windup_envelope;
	float span = sin(PI * s);
	float facet = abs(fract(s * 14.0 + .16) * 2.0 - 1.0);
	float coil = TAU * (s * 2.5 + v * .27) - art_clock * 3.8;
	float face = COLOR.r * 2.0 - 1.0;
	// Crystals lift in angular teeth, air rolls the trailing lip into coils,
	// and the two optical membranes separate into opposing smooth lenses.
	VERTEX.y += span * (shape.x * (.035 + .29 * facet) * v
			+ shape.y * .25 * sin(coil) * (.32 + v)
			+ shape.z * face * .18 * sin(PI * v));
	VERTEX.z += span * v * (shape.x * .18 * facet + shape.y * .24 * cos(coil)
			- shape.z * .21 * sin(PI * v));
}

void fragment() {
	float s = UV2.x;
	vec2 state = front_segment(closed_front ? fract(s) : s);
	state.x *= 1.0 - detached_decay;
	if (state.x <= 0.0) { discard; }
	float fray = max(state.y, 1.0 - state.x);
	vec3 shape = windup_shape * windup_envelope;
	float v = UV.y;
	float fold = 0.0;
	vec2 ripple_slope = vec2(0.0);
	if (fray + shape.y > 0.0) {
		float ripple_time = art_clock + detached_decay * .32;
		vec3 ripple = texture(pressure_ripples, vec2(s * 3.0 - ripple_time * .31, v * .87 + ripple_time * .14)).rgb;
		ripple_slope = ripple.rg * 2.0 - 1.0;
		fold = ripple.b;
		// Warp the cross-section inside this bin only. UV2.x keeps the original address.
		v = abs(v + ripple_slope.y * .12 * fray);
	}
	float section = texture(erosion_map, UV).r;
	float window = 1.0 - smoothstep(reveal-.025, reveal+.002, central_gather ? abs(2.0*s-1.0) : s);
	// During a slow draw the first roll or lens spans the crown before the
	// narrow cutting rim has travelled all the way from the root.
	float crown = 1.0 - smoothstep(.14, .87, abs(s*2.0-1.0));
	window = max(window, crown * max(shape.y, shape.z) * .83);
	float retract_mask = 1.0-smoothstep(1.02-retreat*1.06, 1.055-retreat*1.06, s);
	float threshold = erosion;
	threshold += fray * (.12 + .51 * fold + .27 * v);
	float intact = smoothstep(threshold-.016,threshold+.012,section);
	float t = art_clock*flow_speed;
	vec2 advect = vec2(.037*sin(t*1.7 + s*6.0 + v*2.), .019*sin(s*21.0-t*1.4+v*5.0));
	float phase = fract(t*.19);
	float phase_b = fract(phase+.5);
	float blend = abs(2.*phase-1.);
	float silk = mix(texture(flow_map,UV+advect-vec2(phase*.13,0.)).r,
		texture(flow_map,UV+advect-vec2(phase_b*.13,0.)).r,blend);
	float threads = texture(flow_map, vec2(.08+.84*s+.049*sin(t*.9+s*10.),v*.83+.034)).r;
	float taper = closed_front ? 1.0 : smoothstep(0.0,.095,min(s,1.0-s));
	float front = COLOR.r;
	float rim_width = core_hdr > 0.0 ? .046 : .044;
	float rim = exp(-pow(v/rim_width,2.0))*(.55+.45*section)*mix(.032,1.,front);
	float density = rim + taper*mist_density*(pow(silk,.72)*.88+threads*.32)*mix(.42,1.,front);
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	float gap = -behind.z/behind.w + VERTEX.z;
	float soft = smoothstep(-.012,.11,gap);
	vec3 smoke = mix(vec3(.06,.12,.20),vec3(.61,.84,1.05),clamp(silk*1.6,0.,1.));
	vec3 color = smoke + vec3(2.6,3.15,3.75)*rim*edge_gain;
	if (core_hdr > 0.0) {
		float roll = .50 + .50*sin(s*18.0 + 3.8*silk - art_clock*3.0);
		float cell = floor(25. + 9.*sin(t*1.4));
		vec2 tile = vec2(mod(cell,8.),floor(cell/8.));
		vec2 gas_uv = vec2(.13+.74*(.5-.5*cos(TAU*(s*3.2-t*.15))), .12+.74*clamp(v+.14*roll,0.,1.));
		float gas = texture(wake_map,(tile+gas_uv)/8.).r;
		float band = exp(-pow((v-.21-.024*roll)/.25,2.));
		vec3 jade = mix(vec3(.014,.42,.57),vec3(.041,.84,1.06),clamp(.34*silk+.36*roll+.30*gas,0.,1.));
		color = jade*(.70+.72*band+gas*.40) + family_core.rgb*rim*core_hdr;
		density = max(density, taper * (.25+.60*band+.22*gas) * (1.-smoothstep(.55,1.,v)));
	}
	float alpha = clamp(density,0.,.88);
	if (core_hdr > 0.) {
		float brush = .31+.15*sin(17.*s+4.*silk)+.10*sin(37.*s-2.*t);
		float feather = 1.-smoothstep(.045,brush+.40*silk,v);
		float glint = exp(-pow((v-.12-.037*sin(12.*s+3.*silk))/.035,2.));
		color += family_core.rgb*glint*1.60;
		alpha = max(.96*rim, (.20*silk+.57*feather+.25*glint)*taper)*mix(.32,1.,front);
	}
	float tear = smoothstep(.025,.11,threshold)*(1.-smoothstep(.014,.060,abs(section-threshold)));
	color += vec3(.92,1.32,1.8)*tear;
	alpha = max(alpha,tear*.70*taper);
	if (optical_pack>0 || shape.z > 0.0 || shape.y > 0.0 || fray > 0.0) {
		float notch = exp(-pow(v/.11,2.0))*front;
		vec2 shear = vec2(.75*cos(3.*s+.3)+.22*sin(11.*s+t),.40+sin(7.*s-t*.34)*.27);
		float thickness = sin(3.14159*clamp(v,0.,1.));
		float gust = texture(erosion_map,vec2(fract(4.*s-t*.10),clamp(.42+v*.36,.0,1.))).r;
		float pulse = sin(v*27.+s*13.+5.*gust-t*6.)*.5+.5;
		vec2 offset = shear*distortion*(.24+thickness*.97+silk*.61);
		offset += ripple_slope * (.013 * shape.y + .019 * fray) + shear * .013 * shape.z * thickness;
		if (optical_pack==2) { offset *= (.22+.75*pulse)*(.25+thickness); }
		vec2 sampled_uv = clamp(SCREEN_UV+offset,vec2(.001),vec2(.999));
		float shifted_depth = texture(scene_depth,sampled_uv).r;
		if (shifted_depth>FRAGCOORD.z) { sampled_uv=SCREEN_UV; }
		vec3 background = texture(scene_color,sampled_uv).rgb;
		float caustic = exp(-pow((v-.15)/.047,2.0))*.24;
		// The committed sheet controls transmission at full thickness. The
		// pinched dark core belongs to the windup and opens on release.
		float through = mix(1.0, optical_transmission, thickness);
		vec3 lens = background * through * (1.0 - optical_absorption * shape.z * (.3+.7*thickness))
				+ vec3(.23,.54,.88) * (caustic + notch) * cold_edge;
		color = mix(color, lens, optical_pack > 0 ? 1.0 : shape.z);
		if (optical_pack==2) {
			float dust = pow(max(0.,threads*.68+silk*.59),1.65);
			color = mix(background, vec3(.42,.37,.30), clamp((gust*.53+dust*.75)*(.33+.62*pulse),0.,.70));
			color += vec3(.19,.17,.14)*pulse*thickness*gust;
		}
		float refraction_alpha = clamp((.20+.76*thickness+.45*silk+.75*notch)*mix(.35,1.,front)*taper,0.,.98);
		alpha = mix(alpha, refraction_alpha, optical_pack > 0 ? 1.0 : shape.z);
		float rolls = clamp(shape.y + fray, 0., 1.);
		color = mix(color, background + vec3(.21,.32,.40) * fold, rolls * (.50 + .50 * fold));
		alpha = mix(alpha, .18 + .78 * fold, rolls * taper);
	}
	if (optical_pack==2) { alpha *= .24+.76*smoothstep(.10,.72,section+silk*.21); }
	// The faceted lamina grows in little chevrons. The optical slot closes
	// smoothly toward its central dark line without turbulent surface noise.
	float facets = abs(fract(s*14.0 + .16)*2.0 - 1.0);
	float crystal = 1.0 - smoothstep(.025, .085, abs(v - facets * .82));
	color += vec3(.47,.88,1.24) * crystal * shape.x;
	float windup_mask = mix(1.0, 1.0 - smoothstep(.14 + facets*.69, .23 + facets*.69, v), shape.x);
	windup_mask *= mix(1.0, .14 + .86 * abs(2.0*v-1.0), shape.z);
	float strip_width = 1.04 - fray * (.37 + .49 * fold);
	float coverage = state.x * (1.0 - smoothstep(strip_width, strip_width+.04, v)) * windup_mask;
	ALBEDO = color;
	ALPHA = alpha*intact*window*retract_mask*soft*coverage;
	if (gray_preview) {
		float key=abs(dot(normalize(NORMAL),normalize(vec3(-.43,.71,.55))));
		ALBEDO=vec3(.47,.49,.51)*(.19+.81*key);
		ALPHA=intact*window*retract_mask*coverage;
	}
}
