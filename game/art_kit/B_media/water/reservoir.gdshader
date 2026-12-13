shader_type spatial;
render_mode cull_back, specular_disabled;
#include "../hydric/clay.gdshaderinc"
#include "../hydric/terrace_surface.gdshaderinc"
#include "river_paint.gdshaderinc"
#include "liquid_light.gdshaderinc"

void fragment() {
	if (profile.y<.00002 || wet<.29) discard;
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL=n*sign(dot(n,VIEW));
	ALBEDO=clay_color();
	ROUGHNESS=.7;
	if (!pure_clay) {
		vec2 st=local.xz;
		vec2 d=st-disturbance.xy;
		float radius=length(d);
		float reach=exp(-2.*radius);
		float k=clamp(abs(disturbance.w)*3.+abs(normal_speed)*.2,0.,1.);
		vec2 e=vec2(.006,0.);
		vec2 slope=vec2(exchange_height(d-e.xy,profile.y)-exchange_height(d+e.xy,profile.y),
			exchange_height(d-e.yx,profile.y)-exchange_height(d+e.yx,profile.y))/(2.*e.x);
		vec3 eye=normalize(mat3(INV_VIEW_MATRIX)*VIEW);
		RiverPaint wash=river_paint(st.x,st.y,0.);
		float activity=clamp(k*reach+.70*impact_wash.z,0.,1.);
		slope+=impact_wash.xy+activity*(wash.grain*.32+wash.wash*.55);
		vec3 normal=normalize(MODEL_NORMAL_MATRIX*vec3(slope.x,1.,slope.y));
		float facing=clamp(dot(eye,normal),0.,1.);
		float reflected=reflect(-eye,normal).y;
		float wall=min(.5*extent_m.x-abs(st.x),.5*extent_m.y-abs(st.y));
		float shelter=smoothstep(.0,.24,wall);
		float depth=profile.y/max(.1,facing);
		float trough=exp(-2.8*depth);
		float opening=clamp(.15+.81*(.5-st.y/extent_m.y)+.19*wash.broad,0.,1.);
		vec3 color=mix(RIVER_DEEP*.38,RIVER_JADE*.23,opening*smoothstep(.0,.84,reflected));
		color+=vec3(.018,.105,.096)*trough*(.44+.6*wash.broad);
		color+=vec3(.03,.101,.073)*trough*wash.broken;
		color*=.17+.83*shelter;
		float foam=activity*(.27*wash.broken+.33*wash.bubbles+.11*wash.silver);
		vec3 bounce=liquid_light(normal,eye,activity,wash.broad,foam);
		color+=bounce*(.05+.16*shelter+.46*activity)+vec3(.014,.134,.145)*activity;
		color+=vec3(.045,.11,.11)*smoothstep(.34,.71,slope.y)*activity;
		// Sky catches the short advancing bows of a weak impact. Break the
		// reflected edge across the brush grain without scrolling the wash.
		float crest = smoothstep(.011,.084,length(impact_wash.xy));
		float edge = smoothstep(.002,.026,impact_wash.z)*(1.-smoothstep(.085,.22,impact_wash.z));
		color += RIVER_FOAM * crest * edge * (.06+.14*wash.silver+.08*wash.broken);
		color+=RIVER_FOAM*foam*.83;
		float crown=1.-smoothstep(.015,.109,abs(radius-.171+.024*wash.wash.x));
		color+=vec3(.12,.33,.34)*k*crown*(.16+.62*wash.broken+.54*wash.bubbles);
		ALBEDO=color*.52;
		EMISSION=color*.74;
		NORMAL=normalize(mat3(VIEW_MATRIX)*normal);
		ROUGHNESS=.22;
	}
}
