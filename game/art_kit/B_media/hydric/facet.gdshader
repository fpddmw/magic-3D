shader_type spatial;
render_mode specular_disabled, diffuse_lambert;
#include "clay.gdshaderinc"
#include "optics.gdshaderinc"
uniform float solid_fraction;
uniform float spin;
uniform float linear_scale = 1.;
uniform bool prismatic = false;
varying vec3 ref;
varying vec3 normal_local;
void vertex() {
	ref = VERTEX;
	normal_local = NORMAL;
	if (prismatic) {
		vec2 root = (UV-.5)*4.;
		float s = max(.0001,linear_scale);
		float stretch = pow(s, .17+.42*length(root));
		// Object scaling supplies volume. This local map has unit determinant.
		VERTEX.xz = root / s + (VERTEX.xz - root) * inversesqrt(stretch);
		VERTEX.y *= stretch;
		NORMAL = normalize(NORMAL * vec3(sqrt(stretch), 1./stretch, sqrt(stretch)));
	}
}
void fragment() {
	ALBEDO = clay_color();
	ROUGHNESS = .74;
	if (!pure_clay) {
		vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
		vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW,0.)).xyz);
		vec3 norm = normalize(normal_local);
		vec3 c;
		if (prismatic) {
			float h = clamp(ref.y / 2.62,0.,1.);
			vec2 st = vec2(ref.x + .48*ref.z,ref.y - .4*ref.z);
			vec2 axis = abs(norm.x)>abs(norm.z) ? ref.zy : ref.xy;
			float flute = texture(strokes,axis.yx*vec2(.22,1.83)+.15*norm.zy).b;
			float strata = texture(veins,st*vec2(1.85,.51)).r;
			float rim = pow(abs(dot(n,normalize(vec3(-.79,.22,-.59)))),8.);
			float polish = .45*norm.x + .25*norm.z;
			c = ice(n,eye,st*vec2(.85,.56)+.42*norm.xz,.36,h);
			// Faces divided by cleavage planes, frozen-in veils and narrow warm arrises.
			float plane = dot(n,normalize(vec3(-.75,.27,.33)));
			float shadow = smoothstep(.17,.49,plane);
			float lantern = .56 + .37*strata + .15*flute;
			vec3 core = mix(vec3(.014,.055,.18), vec3(.036,.31,.47),shadow);
			float edge = pow(1.-clamp(dot(n,eye),0.,1.),4.);
			float side = step(.53,abs(norm.x));
			vec3 axes = mix(vec3(.02,.26,.36),vec3(.012,.042,.19),side);
			float ridge = smoothstep(.62,.69,plane+h*.32+strata*.13);
			c = c * (axes + .53*core) * lantern * (.32+.97*h);
			c += vec3(.018,.15,.26) * rim;
			c += vec3(.07,.32,.34)*ridge*(.4+.6*strata);
			c += vec3(.13,.68,.78) * edge * (.57+strata*.4);
			c += vec3(.37,.79,.89) * pow(flute,2.9)*(.36+.47*h);
			c += vec3(.46,.99,1.) * smoothstep(.38,.74,n.y)*(.35+.69*h);
			c += vec3(1.32,1.14,.77)*pow(max(0.,n.y),6.);
			c += vec3(.8,1.36,1.52)*pow(h,8.);
			c += vec3(.11,.38,.49)*smoothstep(.81,.87,texture(veins,st*.74).g);
		} else {
			// Meridians wind round a material axis, with no global shader clock.
			vec2 xz = ref.xz;
			float a = 1.42*ref.y + .54*dot(xz,xz);
			vec2 swirl = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*xz;
			vec2 st = vec2(swirl.x-.35*swirl.y,ref.y + .11*sin(6.*swirl.y));
			float wall = 1.-pow(max(0.,1.-solid_fraction),1./3.);
			float fluid = 1.-smoothstep(.0,.69,wall);
			float motion = .49+.31*(1.-exp(-.23*abs(spin)));
			c = water(n,eye,st*vec2(.83,1.15),motion*fluid,.72);
			c = pow(max(c,vec3(0.)),vec3(1.33,1.56,1.47));
			float belt = texture(strokes,st*vec2(.63,1.96)+.27).b;
			float shell = smoothstep(.0,.35,wall);
			c += vec3(.015,.28,.34) * belt*fluid;
			vec3 frost = ice(n,eye,ref.xy+.37*ref.zx,wall,.25+.42*norm.y);
			c = mix(c,frost,clamp(shell*(1.16-.30*abs(dot(n,eye))),0.,1.));
		}
		ALBEDO = c*.21;
		EMISSION = c*.91;
		ROUGHNESS = .21;
	}
}
