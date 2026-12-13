// A film lives on the receiving stone. Its mask and physical thickness are
// independent of the moving liquid's bounding box and visibility.
uniform bool film_enabled = false;
uniform sampler2D film_cells : filter_linear, repeat_disable, hint_default_black;
uniform vec2 film_extent = vec2(1.);
uniform vec3 film_origin;
uniform float film_max_mm;

vec2 water_film(vec3 point, float relief, float facing) {
	if (!film_enabled) return vec2(0.);
	vec2 uv=(point.xz-film_origin.xz)/film_extent;
	if (any(lessThan(uv,vec2(0.))) || any(greaterThan(uv,vec2(1.)))) return vec2(0.);
	float h=textureLod(film_cells,uv,0.).r*film_max_mm;
	h*=smoothstep(.54,.95,facing)*(1.-smoothstep(.025,.065,abs(point.y-film_origin.y)));
	// Pores darken first, small pools polish the high points last.
	float wet=smoothstep(.002,.090,h*(1.35-.71*relief));
	float coat=smoothstep(.048,.28,h*(1.48-.94*relief));
	return vec2(wet,coat);
}
