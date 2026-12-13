// All pattern coordinates are material coordinates. Directions use the
// studio/world frame so that turning a carrier changes its reflection.
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable;
uniform sampler2D scatter : filter_linear_mipmap, repeat_enable;
uniform sampler2D veins : filter_linear_mipmap, repeat_enable;

float line(float x, float w) {
	return 1. - smoothstep(w*.25,w,abs(x));
}

float sparkle(float value, float threshold) {
	return smoothstep(threshold,threshold+.08,value);
}

// Ink-blue troughs, pale celadon edges and a warm, broken reflected key.
vec3 water(vec3 n, vec3 eye, vec2 uv, float agitation, float depth) {
	vec3 marks = texture(strokes,uv).rgb;
	vec3 ink = texture(strokes,uv*vec2(1.81,2.44)+vec2(.345,.065)+.09*marks.rg).rgb;
	vec2 perturb = (marks.rg-.5) + .35*(ink.rg-.5);
	vec3 bump = vec3(perturb.x, .84*perturb.y, .61*perturb.x);
	vec3 m = normalize(n + agitation*bump);
	float graze = 1.-max(0.,abs(dot(eye,m)));
	vec3 r = reflect(-eye,m);
	float up = r.y + .085*sin(5.*r.x+3.*r.z) + .13*agitation*(marks.b-.28);
	float light = clamp(dot(m,normalize(vec3(-.71,.64,.21)))*.5+.5,0.,1.);
	float reach = exp(-1.2*depth);
	float bounce = pow(max(0.,dot(m, normalize(vec3(.35,-.84,.44)))),3.);
	vec3 deep = mix(vec3(.002,.012,.052),vec3(.004,.115,.245),.46*reach+.5*light);
	vec3 c = mix(deep,vec3(.016,.46,.57),.52*bounce+.68*smoothstep(.13,.96,up));
	c += vec3(.04,.29,.38) * (marks.b*.56 + .53*ink.b) * (.15+agitation);
	c *= .78+.38*light;
	float arch = line(up - .38 - .14*r.x, .107);
	float echo = line(up - .49 - .14*r.x, .014);
	float band = smoothstep(.56,.92,up+.21*r.z);
	float high = smoothstep(.63,.93,up-.31*r.x);
	c += vec3(.15,.52,.64) * (arch*.88+echo+.56*band) * (.4+.6*light);
	c += vec3(1.42,1.55,1.31) * high * (.35+sparkle(marks.b+.21*ink.b,.43));
	c += vec3(.1,.8,.87)*pow(graze,2.6) + vec3(.82,1.,.88)*pow(graze,8.);
	c += vec3(.17,.78,.8)*sparkle(ink.b + .25*marks.b, .61)*(.18+agitation);
	c += vec3(1.6,1.33,.7)*pow(max(0.,dot(r,normalize(vec3(.86,.37,-.42)))),28.);
	return c;
}

// The crack pass and the deeper, displaced facets have different parallax.
vec3 ice(vec3 n, vec3 eye, vec2 st, float thickness, float tip) {
	vec3 frost = texture(scatter,st).rgb;
	vec3 rind = texture(veins,st*vec2(.73,.84)).rgb;
	float path = 1.-abs(dot(eye,n));
	vec2 bend = .068*vec2(n.x,n.y+.42*n.z) * smoothstep(0.,.22,thickness);
	vec3 lower = texture(scatter,st*1.43 + bend + .035*(rind.rg-.5)).rgb;
	float top = smoothstep(-.63,1.,n.y + .47*n.x);
	float plate = dot(n,normalize(vec3(-.83,.54,.012)));
	float light = smoothstep(-.75,.94,plate);
	float glint = dot(reflect(-eye,n),normalize(vec3(-.48,.74,-.39)));
	float veil = smoothstep(.028,.54,thickness);
	float fleck = frost.r + lower.r*.4;
	float grain = texture(strokes,st*vec2(2.,1.)).b;
	float cracks = frost.g*.95 + lower.g*.35 + rind.g*.5;
	float flake = frost.b*.55 + lower.b*.4;
	vec3 deep = mix(vec3(.014,.034,.118),vec3(.035,.21,.39),light*.75+.25*top);
	vec3 polar = mix(vec3(.036,.265,.42),vec3(.31,.83,.93),top*.73+light*.27);
	vec3 c = mix(deep,polar,.29+.34*flake+.28*tip);
	c *= .63+.58*light+.35*rind.r;
	c += vec3(.026,.27,.33)*(.8*flake + grain*.32 + .41*top)*veil;
	c += vec3(.21,.31,.47)*(.22+.59*tip)*(.35+.75*pow(path,2.));
	c += vec3(.18,.55,.68)*(cracks + .38*fleck + .25*rind.b);
	c += vec3(.096,.49,.61)*pow(path,3.) + vec3(.73,.92,.88)*pow(path,9.);
	c += vec3(1.1,1.09,.82)*(pow(max(0.,glint),18.)*.89 + pow(tip,6.)*.55 + fleck*.41);
	return c;
}
