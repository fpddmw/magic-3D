shader_type sky;
void sky() {
	vec2 p = SCREEN_UV - .5;
	float d = dot(p, p*vec2(1.62,1.));
	vec3 horizon = mix(vec3(.002, .004, .012), vec3(.018, .048, .079), exp(-6.*d));
	float granule = fract(52.982 * fract(dot(floor(SCREEN_UV*vec2(1920.,1080.)),vec2(.06711,.005837))));
	COLOR = horizon * (.93 + .14*granule);
}
