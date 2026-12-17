// The world clock arrives with each immutable sample. The same step
// renders identically in single-step, slow inspection and a still image.
uniform float clock_s=0.;
uniform float lifetime_s=.88;
uniform float bed=0.;
uniform vec3 gravity=vec3(0.,-9.81,0.);
uniform bool pure_clay=false;
uniform float drag=1.7;
varying flat vec4 seed;
varying flat float age;
varying flat float visibility;
varying flat float width;

vec3 flight(vec4 launch,vec3 origin,vec4 tone,out float t_age,out float alpha){
    float t=max(0.,clock_s-launch.a);
    float life=(.43+.57*tone.b)*lifetime_s;
    t_age=t/life;
    float r=drag*(.66+.65*tone.r);
    float coast=(1.-exp(-r*t))/r;
    vec3 p=origin+launch.xyz*coast+gravity*((t-coast)/r);
    alpha=(1.-smoothstep(.47,1.,t_age))*smoothstep(-.004,.012,p.y-bed);
    if(launch.a<=0.)alpha=0.;
    return p;
}
