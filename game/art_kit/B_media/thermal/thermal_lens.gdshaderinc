// Integrate the temperature excess along the visible part of the ray.
// Bending is differential. Uniform hot air does not displace the image.
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_linear;
uniform bool show_lens=true;
uniform float refraction=.018;
void refract_heat(vec2 uv,vec2 viewport,float path,inout vec3 colour,inout float trans){
    vec2 gradient=vec2(dFdx(path),dFdy(path))*viewport.y;
    if(!show_lens || pure_clay || path<.004)return;
    float slope=length(gradient);
    float amount=smoothstep(.02,.23,path)*smoothstep(.012,1.1,slope)*.53;
    vec2 offset=gradient/(1.+slope)*vec2(viewport.y/viewport.x,1.)*refraction;
    // The screen texture holds opaque geometry. Add the image difference
    // only, so transparent mist, water and falling drops remain visible.
    vec3 through=textureLod(background,uv-offset,0.).rgb;
    vec3 behind=textureLod(background,uv,0.).rgb;
    vec3 delta=through-behind;
    float negative=max(0.,-min(delta.r,min(delta.g,delta.b)));
    float alpha=clamp(negative/max(.001,max(behind.r,max(behind.g,behind.b))),.008,1.)*amount;
    colour+=trans*max(vec3(0.),behind*alpha+delta*amount);
    trans*=1.-alpha;
}
