// Both studio desks use the same normal computation, orbit projection and light rig.
const depthRange=data.base==='body'?6000:370;
const vSource = `#version 300 es
layout(location=0) in vec3 p;
layout(location=1) in vec3 n;
layout(location=2) in float displacement;
uniform mat3 rot; uniform vec2 viewport,pan; uniform float span,cameraD; uniform vec3 focus; uniform bool ortho;
out vec3 norm; out float dist;
void main(){
  vec3 v=rot*(p-focus);
  float d=cameraD, w=ortho?d:d-v.z;
  gl_Position=vec4((v.xy-pan)*2.*d/span*vec2(viewport.y/viewport.x,1.),-v.z*w/${depthRange}.,w);
  norm=rot*n; dist=displacement;
}
`;
const fSource = `#version 300 es
precision highp float;
in vec3 norm; in float dist; uniform int role; uniform bool heat; uniform float heatLimit; uniform int lamp;
layout(location=0) out vec4 base;layout(location=1) out vec4 surface;
vec3 palette(float t){
 vec3 a=mix(vec3(.28,.45,.51),vec3(.38,.76,.74),smoothstep(0.,.36,t));
 vec3 b=mix(vec3(.93,.84,.51),vec3(.99,.44,.27),smoothstep(.68,1.,t));
 return mix(a,b,smoothstep(.33,.68,t));}
void main(){
 vec3 n=normalize(norm);if(n.z<0.)n=-n;
 vec3 tint=vec3(.925,.895,.843);
 if(role==1)tint=vec3(.85,.816,.755);
 if(role==2)tint=vec3(.665,.60,.533);
 if(role==3)tint=vec3(.215,.18,.16);
 if(role==4)tint=vec3(.83,.818,.787);
 if(role==5)tint=vec3(.41,.397,.36);
 if(role==6)tint=vec3(.215,.215,.20);
 if(role==7)tint=vec3(.11,.105,.108);
 if(role==8)tint=vec3(.485,.465,.421);
 if(role==9)tint=vec3(.34,.45,.50);
 if(role==10)tint=vec3(.53,.69,.70);
 if(role==11)tint=vec3(.88,.68,.42);
 if(role==12)tint=vec3(.89,.86,.79);
 if(role==13)tint=vec3(.37,.45,.51);
 if(role==14)tint=vec3(.37,.44,.45);
 if(role==15)tint=vec3(.98,.74,.34);
 if(role==16)tint=vec3(.49,.69,.72);
 if(role==17)tint=vec3(.93,.68,.45);
 if(role==18)tint=vec3(.40,.58,.69);
 if(role==19)tint=mix(vec3(.34,.45,.50),vec3(.89,.86,.79),smoothstep(.491,.509,dist));
 if(heat && role==0)tint=palette(dist/heatLimit);
 vec3 L=normalize(vec3(-.51,.68,.88));
 if(lamp==1)L=normalize(vec3(-.95,.13,.15));
 if(lamp==2)L=normalize(vec3(.01,.93,.10));
 float key=max(0.,(dot(L,n)+.16)/1.16);
 float fill=max(0.,dot(n,normalize(vec3(.92,.27,.42))));
 float rim=pow(1.-max(0.,n.z),3.)*max(0.,dot(n,normalize(vec3(.6,.65,-.47))));
 float shine=pow(max(0.,dot(normalize(vec3(-.4,.62,1.9)),n)),24.);
 vec3 c=tint*(vec3(.516,.52,.532)+key*vec3(.46,.454,.44)+fill*vec3(.075,.088,.1)+.045*n.y)+rim*.31+shine*.028;
 if(role>=4 && role<=8)c+=.58*pow(max(0.,dot(n,normalize(vec3(-.14,.18,1.)))),620.);
 if(lamp!=0)c=tint*(.31+.73*key+.08*fill)+.14*rim;
 base=vec4(c,1.);surface=vec4(n*.5+.5,gl_FragCoord.z);
}
`;
const postVertex = `#version 300 es
out vec2 uv;
void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(uv*2.-1.,0.,1.);}
`;
// Screen-space occlusion, with separate neighbourhoods for each half of the comparison.
const postFragment = `#version 300 es
precision highp float;precision highp sampler2D;
uniform sampler2D albedo,normalMap,depthMap,before;
uniform float scale;uniform bool dual,quick,outline,ink;
in vec2 uv;out vec4 pixel;
float depth(vec2 p){return (.5-texture(depthMap,p).r)*${depthRange*2}.;}
float edge(sampler2D src){
 vec2 d=vec2(2.)/vec2(textureSize(src,0));
 float a=texture(src,uv).a;
 float m=texture(src,uv+d*vec2(1,0)).a+texture(src,uv-d*vec2(1,0)).a;
 m+=texture(src,uv+d*vec2(0,1)).a+texture(src,uv-d*vec2(0,1)).a;
 return smoothstep(.0,1.0,abs(4.*a-m));
}
void main(){
 vec4 c=texture(albedo,uv);
 if(outline){
  float a=edge(before), b=edge(albedo);
  if(max(a,b)>.01){
    vec3 col=mix(vec3(.43,.89,.89),vec3(1.,.76,.36),b);
    pixel=vec4(mix(col,vec3(.94,.94,.87),min(a,b)),1.);return;
  }
  c.rgb*=.74;
 }
 if(c.a<.5){pixel=vec4(0.);return;}
 vec3 n=normalize(texture(normalMap,uv).xyz*2.-1.);float z=depth(uv);
 if(ink){
   vec2 d=vec2(1.65)/vec2(textureSize(albedo,0));
   vec2 u=vec2(d.x,0.),v=vec2(0.,d.y);
   vec3 gx=texture(normalMap,uv+u).xyz-texture(normalMap,uv-u).xyz;
   vec3 gy=texture(normalMap,uv+v).xyz-texture(normalMap,uv-v).xyz;
   float normalChange=sqrt(dot(gx,gx)+dot(gy,gy));
   float jump=abs(depth(uv-u)+depth(uv+u)-2.*z)+abs(depth(uv-v)+depth(uv+v)-2.*z);
   // A shallow change in slope at the edge of a cage triangle is not an occlusion.
   float line=max(smoothstep(.045,.26,normalChange),smoothstep(2.,6.,jump/max(.25,scale)));
   vec3 paper=vec3(.93,.923,.87)*(.91+.09*max(0.,dot(n,normalize(vec3(-.25,.6,.8)))));
   pixel=vec4(mix(paper,vec3(.118,.16,.17),line),1.);return;
 }
 float rnd=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
 vec2 size=vec2(textureSize(albedo,0));float phase=rnd*6.283185;
 vec2 d=vec2(cos(phase),sin(phase));float occlusion=0.;
 int count=quick?10:30;
 for(int i=0;i<30;i++){
  if(i==count)break;
  float t=(float(i)+.5)/float(count);float radius=max(1.3*scale,.29+21.*t*t);
  vec2 off=d*radius;vec2 q=uv+off/(size*scale);
  d=mat2(-.73737,.67549,-.67549,-.73737)*d;
  if(dual && (q.x-.5)*(uv.x-.5)<0.) continue;
  vec3 v=vec3(off,depth(q)-z);float len=length(v);
  occlusion+=max(dot(n,v)/len-.066,0.)*(1.-smoothstep(6.,34.,len));
 }
 float ao=exp(-2.22*occlusion/float(count));
 pixel=vec4(c.rgb*mix(vec3(.16,.14,.12),vec3(1.),ao),1.);
}
`;

function program(v,f){
  const p=gl.createProgram();
  for(const [kind,code] of [[gl.VERTEX_SHADER,v],[gl.FRAGMENT_SHADER,f]]){
    const s=gl.createShader(kind); gl.shaderSource(s,code); gl.compileShader(s);
    if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(s));
    gl.attachShader(p,s);gl.deleteShader(s);
  }
  gl.linkProgram(p);
  if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(p));
  const loc = {};
  for(let i=0;i<gl.getProgramParameter(p,gl.ACTIVE_UNIFORMS);i++){
    const {name}=gl.getActiveUniform(p,i);loc[name]=gl.getUniformLocation(p,name);
  }
  return {p,...loc};
}
let scene,resolve,frame,textures,outlineTex,width=0,height=0;
function setupFrame(w,h){
  if(w===width && h===height)return;
  canvas.width=width=w;canvas.height=height=h;
  if(textures)textures.forEach(t=>gl.deleteTexture(t));
  if(outlineTex)gl.deleteTexture(outlineTex);
  outlineTex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,outlineTex);
  gl.texStorage2D(gl.TEXTURE_2D,1,gl.RGBA8,w,h);
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.NEAREST);
  for(const wrap of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,wrap,gl.CLAMP_TO_EDGE);
  gl.bindFramebuffer(gl.FRAMEBUFFER,frame);
  textures=[0,1,2].map(i=>{
    const t=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,t);
    gl.texStorage2D(gl.TEXTURE_2D,1,i===2?gl.DEPTH_COMPONENT24:gl.RGBA8,w,h);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
    gl.framebufferTexture2D(gl.FRAMEBUFFER,i===2?gl.DEPTH_ATTACHMENT:gl.COLOR_ATTACHMENT0+i,gl.TEXTURE_2D,t,0);
    return t;
  });
  gl.drawBuffers([gl.COLOR_ATTACHMENT0,gl.COLOR_ATTACHMENT1]);
  if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw Error('图形缓冲区不可用');
}
function attribute(index,size,arr){
  const b=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,b);
  gl.bufferData(gl.ARRAY_BUFFER,arr,gl.DYNAMIC_DRAW);
  gl.enableVertexAttribArray(index);gl.vertexAttribPointer(index,size,gl.FLOAT,false,0,0);return b;
}
function update(buffer,arr){
  gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferSubData(gl.ARRAY_BUFFER,0,arr);
}
// Recompute smooth normals per mesh only when one of its own weights changes.
function mesh(part,bytes){
  const read16=range=>new Int16Array(bytes,...range),read32=range=>new Uint32Array(bytes,...range);
  const frames=part.samples?.map(read16);
  const rest=Float32Array.from(read16(part.base),(v,j)=>v*part.step+(part.offsets?.[0][j%3]??0));
  const faces=part.faces.map(([i,range])=>[i,read32(range)]);
  const targets=part.targets.map(([k,ix,delta,step])=>[k,read32(ix),read16(delta),step]);
  const index=gl.createBuffer();
  gl.bindVertexArray(null);gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,index);
  const order=new Uint32Array(faces.reduce((n,[,v])=>n+v.length,0));
  let start=0;
  const sections=faces.map(([mat,v])=>{
    order.set(v,start);const info=[mat,v.length,start*4];start+=v.length;return info;
  });
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,order,gl.STATIC_DRAW);
  function geometry(){
    const vao=gl.createVertexArray();
    gl.bindVertexArray(vao);gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,index);
    const pos=attribute(0,3,rest), normals=attribute(1,3,rest.byteLength);
    const distance=attribute(2,1,part.cut?Float32Array.from(read16(part.cut),v=>v/4095):rest.byteLength/3);
    gl.bindVertexArray(null);
    return {vao,pos,normals,distance};
  }
  const states=[geometry()];states.push(targets.length?geometry():states[0]);
  const p=new Float32Array(rest.length), n=new Float32Array(rest.length);
  const dis=new Float32Array(rest.length/3);
  function apply(weights,slot){
    const state=states[slot];
    const signature=frames?weights:targets.map(t=>weights[t[0]]).join('|');
    if(state.key===signature)return;
    state.key=signature;n.fill(0);
    if(frames){
      const sample=frames[weights],step=part.steps?.[weights]??part.step,origin=part.offsets?.[weights];
      for(let j=0;j<p.length;j++)p[j]=sample[j]*step+(origin?.[j%3]??0);
    }else p.set(rest);
    for(const [k,ids,d,step] of targets){
      const w=weights[k]*step;if(!w)continue;
      for(let i=0;i<ids.length;i++){
        const j=ids[i]*3;
        p[j]+=d[3*i]*w;p[j+1]+=d[3*i+1]*w;p[j+2]+=d[3*i+2]*w;
      }
    }
    for(let i=0;i<order.length;i+=3){
      const a=3*order[i],b=3*order[i+1],c=3*order[i+2];
      const x=p[b]-p[a],y=p[b+1]-p[a+1],z=p[b+2]-p[a+2];
      const u=p[c]-p[a],v=p[c+1]-p[a+1],w=p[c+2]-p[a+2];
      const nx=y*w-z*v,ny=z*u-x*w,nz=x*v-y*u;
      n[a]+=nx;n[a+1]+=ny;n[a+2]+=nz;
      n[b]+=nx;n[b+1]+=ny;n[b+2]+=nz;
      n[c]+=nx;n[c+1]+=ny;n[c+2]+=nz;
    }
    for(let j=0;j<p.length;j+=3){
      const len=1/(Math.sqrt(n[j]*n[j]+n[j+1]*n[j+1]+n[j+2]*n[j+2])||1);
      n[j]*=len;n[j+1]*=len;n[j+2]*=len;
    }
    update(state.pos,p);update(state.normals,n);
    if(part.id===data.face)state.xyz=p.slice();
  }
  function compare(){
    if(part.id!==data.face)return;
    const a=states[0].xyz,b=states[1].xyz;
    for(let j=0;j<a.length;j+=3){
      const dx=b[j]-a[j],dy=b[j+1]-a[j+1],dz=b[j+2]-a[j+2];
      dis[j/3]=Math.sqrt(dx*dx+dy*dy+dz*dz);
    }
    update(states[1].distance,dis);
  }
  const tag=part.id.split('.')[0];
  function draw(slot,visible=settings.visible){
    if(part.group && !visible.has(part.group))return;
    if(tag==='Hair' && settings.style!=='full')return;
    if(settings.style==='clay' && ['Gaze','Brows','Lids'].includes(tag))return;
    if(data.base==='gnm' && tag==='Eye' && settings.style!=='clay')return;
    gl.uniform1i(scene.heat,settings.heat && slot===1 && part.id===data.face);
    gl.bindVertexArray(states[slot].vao);
    for(const [mat,count,offset] of sections){
      const role=part.roles?(settings.style==='clay'?0:part.roles[mat]):data.base!=='c1' && settings.style!=='clay' && ['Gaze','Eye'].includes(tag)?
        [4,6,7][mat]:tag==='Gaze'?5+mat:({Hair:1,Brows:2,Lids:3,Eye:settings.style==='clay'?0:4}[tag]||0);
      gl.uniform1i(scene.role,part.cut&&settings.style!=="clay"?19:role);gl.drawElements(gl.TRIANGLES,count,gl.UNSIGNED_INT,offset);
    }
  }
  return {apply,draw,compare,id:part.id,states,order};
}

function renderViews(w,h,quick){
  setupFrame(w,h);
  const a=yaw*Math.PI/180,b=pitch*Math.PI/180,c=Math.cos(a),s=Math.sin(a),v=Math.cos(b),q=Math.sin(b);
  gl.bindFramebuffer(gl.FRAMEBUFFER,frame);gl.clearColor(0,0,0,0);
  gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
  gl.useProgram(scene.p);
  const vw=settings.split?w/2:w;
  const viewSpan=span*(data.base==='body'?Math.max(1.,.50*h/vw):Math.max(1.16, .84*h/vw));
  const rot=[c,q*s,-v*s,0,v,q,s,-q*c,v*c];
  const r=roll*Math.PI/180;
  for(let i=0;i<9;i+=3){
    const x=rot[i],y=rot[i+1];rot[i]=x*Math.cos(r)+y*Math.sin(r);rot[i+1]=y*Math.cos(r)-x*Math.sin(r);
  }
  gl.uniformMatrix3fv(scene.rot,false,rot);
  gl.uniform1i(scene.ortho,settings.ortho);gl.uniform1f(scene.cameraD,span*(data.base==='body'?55:91.66)/24);
  gl.uniform1i(scene.lamp,settings.lamp);
  gl.uniform2f(scene.viewport,vw,h);gl.uniform2f(scene.pan,panX,panY);
  gl.uniform3fv(scene.focus,data.base==='body'?center:[0,center,0]);gl.uniform1f(scene.span,viewSpan);
  gl.uniform1f(scene.heatLimit,Number(el('heatLimit')?.value || 1));
  if(settings.silhouette){
    gl.viewport(0,0,w,h);parts.forEach(p=>p.draw(0));
    gl.activeTexture(gl.TEXTURE3);gl.bindTexture(gl.TEXTURE_2D,outlineTex);
    gl.readBuffer(gl.COLOR_ATTACHMENT0);
    gl.copyTexSubImage2D(gl.TEXTURE_2D,0,0,0,0,0,w,h);
    gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
  } else if(settings.split){
    gl.viewport(0,0,vw,h);parts.forEach(p=>p.draw(0));
  }
  gl.viewport(w-vw,0,vw,h);parts.forEach(p=>p.draw(1));
  drawGuide({rot,w,h,vw,viewSpan,quick});
  gl.bindVertexArray(null);gl.bindFramebuffer(gl.FRAMEBUFFER,null);
  gl.disable(gl.DEPTH_TEST);gl.viewport(0,0,w,h);gl.useProgram(resolve.p);
  textures.forEach((tex,i)=>{
    gl.activeTexture(gl.TEXTURE0+i);gl.bindTexture(gl.TEXTURE_2D,tex);
    gl.uniform1i([resolve.albedo,resolve.normalMap,resolve.depthMap][i],i);
  });
  gl.uniform1f(resolve.scale,viewSpan/h);gl.uniform1i(resolve.dual,settings.split);gl.uniform1i(resolve.quick,quick);
  gl.activeTexture(gl.TEXTURE3);gl.bindTexture(gl.TEXTURE_2D,outlineTex);
  gl.uniform1i(resolve.before,3);gl.uniform1i(resolve.outline,settings.silhouette);
  gl.uniform1i(resolve.ink,settings.lines);
  gl.drawArrays(gl.TRIANGLES,0,3);
}
async function setupGL(){
  if(!gl)throw Error('请在启用 WebGL 2 的 Safari 或 Chrome 中打开此页');
  const raw=atob(el('dat').textContent.trim()), compressed=new Uint8Array(raw.length);
  for(let i=0;i<raw.length;i++)compressed[i]=raw.charCodeAt(i);
  el('dat').remove();
  const payload=new Blob([compressed]).stream().pipeThrough(new DecompressionStream('deflate'));
  const bytes=await new Response(payload).arrayBuffer();
  scene=program(vSource,fSource);resolve=program(postVertex,postFragment);
  frame=gl.createFramebuffer();
  return bytes;
}
