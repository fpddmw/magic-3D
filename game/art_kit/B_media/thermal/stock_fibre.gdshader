shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D oak : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D coal : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D oak_relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D char_relief : repeat_enable, filter_linear_mipmap_anisotropic;
#include "material_chart.gdshaderinc"
varying vec3 rest;
varying vec3 face;
varying vec4 state;

void vertex(){
    rest=VERTEX;
    face=NORMAL;
    state=material_state(rest);
}

void fragment(){
    vec3 n=abs(normalize(face));
    float cross_grain = n.y>n.z ? rest.z : rest.y;
    vec2 uv=vec2(cross_grain*2.6,rest.x*1.42)+vec2(.19,.51);
    if(n.x>max(n.y,n.z))uv=rest.zy*2.62+.51;
    vec4 fibre=texture(oak_relief,uv);
    vec4 crust=texture(char_relief,uv*1.38);
    vec3 timber=texture(oak,uv).rgb;
    float ash=smoothstep(.0008,.035,state.g*(.47+1.04*fibre.a));
    float edge=smoothstep(.007,.067,state.g*(.52+1.75*crust.b));
    float film=smoothstep(0.,.18,state.a)*(.72+.28*fibre.a);
    vec3 burnt=texture(coal,uv*1.38).rgb;
    ALBEDO=mix(timber*vec3(.96,.79,.71),burnt*.29,ash);
    ALBEDO*=mix(vec3(1.),vec3(.25,.31,.38),film);
    ALBEDO*=1.+.23*UV2.x;
    SPECULAR=mix(.26,.37,film);
    ROUGHNESS=mix(max(.47,mix(fibre.b,crust.b,ash)),.35,film);
    CLEARCOAT=film*.09;
    CLEARCOAT_ROUGHNESS=.49;
    vec2 slope=(mix(fibre.rg,crust.rg,ash)*2.-1.)*(.96-.58*film);
    vec3 a=cross(dFdy(VERTEX),NORMAL),b=cross(NORMAL,dFdx(VERTEX));
    vec3 u=a*dFdx(uv).x+b*dFdy(uv).x;
    vec3 v=a*dFdx(uv).y+b*dFdy(uv).y;
    NORMAL=normalize(NORMAL+(u*slope.x-v*slope.y)*inversesqrt(max(.0000000001,max(dot(u,u),dot(v,v)))));
    float gloss=show_heat?smoothstep(494.,889.,state.r):0.;
    float ember=smoothstep(.00025,.0105,state.b)*gloss*(1.-film);
    // Relief cavities retain more incandescence than the flaked shell.
    float seams=(1.-smoothstep(.0017,.010,burnt.r))*edge;
    seams*=.31+.69*smoothstep(.2,.75,fibre.a);
    EMISSION=mix(vec3(.36,.006,.001),vec3(6.4,.83,.018),seams*gloss)*ember*(.068+1.24*seams);
}
