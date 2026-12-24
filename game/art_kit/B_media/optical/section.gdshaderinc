// Linear coverage. R is mass, G a thin crest and B a broken return stroke.
// Derivatives are explicit: a turn, the angular seam or a UV wrap should not
// smear a sharp crest over a whole mip level.
uniform sampler2D profile : repeat_disable, filter_linear_mipmap_anisotropic;

vec3 section_coverage(vec2 coord, vec2 dx, vec2 dy) {
	return textureGrad(profile,coord,dx,dy).rgb;
}
