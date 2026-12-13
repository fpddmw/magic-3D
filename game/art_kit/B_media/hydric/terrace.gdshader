shader_type spatial;
render_mode cull_back, depth_prepass_alpha, specular_disabled;
#include "clay.gdshaderinc"
#include "optics.gdshaderinc"
#include "terrace_surface.gdshaderinc"
float activity_at(vec2 uv) {
	float q = texture(heights,uv).b;
	return max(layer == 2 ? q : -q, 0.) / (.01 + abs(q));
}
void fragment() {
	vec2 p = local.xz / extent_m + .5;
	vec4 s = read_field(p);
	vec3 h = s.rgb / max(.001,s.a);
	float a = layer == 0 ? profile.g : profile.r;
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	float mass = max(.0001,h.x+h.y);
	float progress = h.x / mass;
	float rate = (layer == 2 ? h.b : -h.b);
	float activity = max(rate,0.) / (.025 + abs(rate));
	float fraction = layer == 2 ? progress : 1.-progress;
	float boundary = 1. - smoothstep(.06,.34, abs(fraction-.18));
	float gradient = length(vec2(dFdx(fraction),dFdy(fraction)));
	if (layer > 1) {
		vec2 d = 1.12 / vec2(textureSize(heights,0));
		float mean = .25*(activity_at(p+d)+activity_at(p-d)+activity_at(p+vec2(d.x,-d.y))+activity_at(p+vec2(-d.x,d.y)));
		a = activity * (1.-mean + .1*boundary + .1*smoothstep(0.,.006,gradient)) - .16;
		if (level < .94 || wet < .78) discard;
	}
	if (a < .00002 || wet < .29) discard;
	NORMAL = n * sign(dot(n,VIEW));
	ALBEDO = clay_color();
	ROUGHNESS = .73;
	ALPHA = 1.;
	if (!pure_clay) {
		vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
		vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW,0.)).xyz);
		float side = 1.-abs(normal.y);
		vec2 st = local.xz + vec2(.25,.92)*local.y;
		vec3 grain = texture(veins, st*.92).rgb;
		vec2 cut = mat2(vec2(.914,.406),vec2(-.406,.914))*st;
		vec3 flake = texture(scatter, cut*.54 + .08*grain.rb).rgb;
		vec3 frost = texture(scatter, st*1.26+vec2(.12,.2)).rgb;
		vec3 c;
		if (layer == 0) {
			// Still water has no scrolling normals. A submerged caustic is fixed to the bed.
			c = water(normal,eye,st*.4,.0,h.y);
			float meniscus = line(wet-.74,.12);
			float caustic = texture(strokes,st*vec2(.44,.65)+.086*normal.xz).b;
			c += vec3(.012,.21,.24) * caustic * (.36+.64*level);
			c += vec3(.22,.86,.96) * meniscus * (.4 + .6*level);
			c *= .48+.52*level;
			c *= mix(vec3(.19,.41,.63),vec3(.033,.12,.27),side);
			float sky = smoothstep(.07,1.,p.y+.27*grain.r+.13*p.x);
			c *= .47+sky;
			c += vec3(.02,.17,.19)*pow(caustic,1.45);
			c += vec3(.14,.64,.72)*meniscus*level;
			c += vec3(.12,.52,.55)*smoothstep(.41,.88,side)*abs(disturbance.w)*level;
			ALPHA = 1.;
		} else if (layer == 1) {
			float wall = smoothstep(.012,.45,h.r);
			c = ice(normal,eye,st*.63,h.r,.19+.15*grain.r);
			float etched = line(wet-.79,.1);
			float seam = smoothstep(.15,.72,flake.b*.78+.33*frost.b+.21*grain.r);
			float mineral = texture(veins,st*.4 + .13*frost.rb).r;
			float rime = smoothstep(.25,.87,grain.r*.58+.35*seam+.53*mineral);
			c *= mix(vec3(.14,.28,.46),vec3(.58,.89,.86),seam);
			c *= (.63+.3*level)*mix(.63,.31,side)*(.34+rime*.84);
			c += vec3(.048,.19,.24)*pow(rime,3.) + vec3(.24,.61,.74)*pow(frost.g,.82);
			c += vec3(.36,.52,.58)*smoothstep(.82,.96,mineral+frost.r*.28)*(.21+flake.g);
			c += vec3(.31,.68,.78)*line(wet-.92,.05);
			c += vec3(.36,.6,.79)*(.41*etched + .35*flake.g + .34*grain.g);
			c += vec3(.05,.27,.29)*side*wall*texture(strokes,st.yx*vec2(.19,1.12)).b;
			ALPHA = clamp(.29+wall*.75+.66*flake.g+.37*grain.g+.42*pow(side,3.)+.25*etched,.25,1.);
		} else {
			float thin = smoothstep(.03,.63,a);
			float veins_mask = grain.g+.62*flake.r+.47*flake.g;
			float fringe = line(a-.055,.067);
			float tip = line(a-.24-grain.r*.25,.071);
			if (layer == 2) {
				c = mix(vec3(.01,.44,.72),vec3(1.12,2.2,2.4),clamp(tip + veins_mask + fringe*.46,0.,1.));
				ALPHA = clamp(.23+thin*.26+veins_mask+tip+fringe*.62,0.,1.);
			} else {
				float glint = texture(strokes,st*.67+grain.r*.06).b;
				c = mix(vec3(.017,.126,.21),vec3(1.72,1.38,.82),clamp(fringe+.71*glint+tip*.42,0.,1.));
				ALPHA = clamp(.57+fringe+glint,.0,1.);
			}
		}
		ALBEDO = c*.19;
		EMISSION = c*.91;
		ROUGHNESS = .24;
	}
}
