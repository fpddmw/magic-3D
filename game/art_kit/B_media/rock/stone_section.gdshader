shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D patina : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 slate : source_color = vec3(0.243, 0.296, 0.353);
uniform vec3 ochre : source_color = vec3(0.44, 0.351, 0.262);
uniform vec3 carbonate : source_color = vec3(0.746, 0.754, 0.716);
uniform vec3 bedding = vec3(.145, .982, -.099);
uniform float layer_spacing_m = .056;
// Optional section study. The stock stone keeps its original beds.
instance uniform vec4 cadence = vec4(0.);
uniform bool profile_bands = false;
#include "res://art_kit/B_media/optical/section.gdshaderinc"
// Imported intact meshes may be scaled and offset in the source file.
// Section surfaces already carry this chart in metres, plus cut age in UV2.
instance uniform vec4 source_centre = vec4(0.);
#include "res://art_kit/B_media/thermal/material_chart.gdshaderinc"
varying float temperature_k;
varying vec3 chart;
varying vec3 side;

void vertex(){
	chart = VERTEX;
	temperature_k = material_state(VERTEX).x;
	side = NORMAL;
	if (source_centre.w > .5) {
		vec3 size = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
		chart = (VERTEX-source_centre.xyz)*size;
		side = NORMAL/max(size,vec3(1.e-6));
	}
}

vec3 tri(sampler2D source, vec3 p, vec3 w){
	return texture(source,p.yz).rgb*w.x+texture(source,p.xz).rgb*w.y+texture(source,p.xy).rgb*w.z;
}

void fragment(){
	vec3 n = normalize(side);
	vec3 w = pow(abs(n),vec3(6.));
	w /= max(.0001,w.x+w.y+w.z);
	// Traces are in metres of the original rock. A newly exposed facet
	// intersects the same mineral beds even after it has rolled away.
	vec3 face = tri(grain,chart*1.13,w);
	vec3 stain = tri(patina,chart*1.68,w);
	vec3 pores = tri(relief,chart*4.7+face*.46,w);
	float fresh = source_centre.w > .5 ? 0. : UV2.x;
	float fleck = tri(relief,chart*.83+stain*.9,w).r;
	float depth = dot(chart,normalize(bedding))/layer_spacing_m;
	float seam = depth+1.48*face.r+.92*fleck+1.54*stain.g+.035*sin(depth*1.9);
	float fine = abs(fract(seam+.07*pores.g)-.5);
	float AA = clamp(fwidth(seam),.001,.23);
	float vein = (1.-smoothstep(.009,.023+AA,fine))*(1.-smoothstep(.02,.23,AA));
	float russet = smoothstep(.7,1.07,face.g*2.4+fleck*.64+stain.r*1.6);
	float bands = .5+.5*sin(3.5*seam-.9*pores.g);
	vec3 stone = mix(slate,ochre,.47*russet*(1.-fresh));
	stone = mix(stone,carbonate,.35*fresh+.24*vein+.022*bands);
	float crystal = 0.;
	if (profile_bands) {
		vec2 bed = vec2(.5+dot(chart,vec3(.49,-.08,.24)),(seam+1.5)*.25);
		vec3 ink = section_coverage(vec2(clamp(bed.x,0.,1.),fract(bed.y)),dFdx(bed),dFdy(bed));
		crystal = (.29*ink.r+.42*ink.g+.19*ink.b)*(.6+.4*fleck);
		stone = mix(stone,carbonate,crystal);
	}
	float cuts = 1.-smoothstep(.0,.12,abs(fract(seam*.381)-.5));
	stone *= (.34+face.g*5.1+stain.g*4.6+pores.b*.29)*(1.-.48*cuts);
	stone *= mix(.84,1.29,fresh)*mix(.77,1.12,.5+.5*n.y);
	ALBEDO = clamp(stone,vec3(.009),vec3(.8));
	ROUGHNESS = mix(.89,.68,fresh)-.13*vein-.27*crystal;
	SPECULAR = .22+.12*fresh;
	// World-space relief is optical only. Its amplitude falls with the
	// footprint. No vertex motion or silhouette expansion.
	float glow = show_heat?smoothstep(744.,1390.,temperature_k):0.;
	EMISSION = glow*glow*mix(vec3(1.8,.056,.002),vec3(6.1,1.27,.043),glow*glow)
		*(.28+.42*vein+.35*bands+.23*face.r+.31*fleck);
	// Oblique facets and existing mineral seams catch the leading beat.
	// The fine flecks return on the delayed part of the stroke.
	if (dot(cadence,cadence)>0.) {
		float facing = clamp(dot(NORMAL,VIEW),0.,1.);
		float raking = pow(1.-facing,2.2);
		float thread = smoothstep(.39,.7,face.r+fleck*.4);
		float rim = (.16+.84*raking)*(.3+.7*bands);
		EMISSION += vec3(.27,.39,.51)*(rim*(.39*cadence.x+1.74*cadence.y)
			+ (vein+.16*thread)*(.14*cadence.x+.94*cadence.w));
		EMISSION += vec3(1.58,.91,.32)*thread*raking*cadence.w;
		ROUGHNESS -= .2*cadence.x;
	}
	float rough = (face.r+fleck*.12+pores.b*.08+vein*.031)*mix(.006,.012,fresh);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r = cross(dy,NORMAL);
	vec3 s = cross(NORMAL,dx);
	float det = dot(dx,r);
	vec3 slope = sign(det)*(dFdx(rough)*r+dFdy(rough)*s);
	NORMAL = normalize(max(abs(det),1.e-10)*NORMAL-slope);
}
