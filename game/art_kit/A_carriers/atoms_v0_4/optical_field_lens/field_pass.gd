extends CompositorEffect
## Snapshot only the projected neighborhood before a bounded gather. Both
## chromatic samples and simultaneous fields read complete, ordered radiance.
const SNAPSHOT := """
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform readonly image2D scene;
layout(set=0,binding=1,rgba16f) uniform writeonly image2D region_out;
layout(push_constant,std430) uniform Copy { ivec4 rect; } c;
void main() {
 ivec2 at=ivec2(gl_GlobalInvocationID.xy);
 if(all(lessThan(at,c.rect.zw))) imageStore(region_out,at,imageLoad(scene,c.rect.xy+at));
}
"""
const TRANSPORT := """
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform image2D color;
layout(set=0,binding=1) uniform sampler2D depth;
layout(set=0,binding=2) uniform sampler2D incident;
layout(push_constant,std430) uniform P {
 vec4 tile; vec4 optics; vec4 eye; vec4 phase; vec4 dye; vec4 control; vec4 other_disk; vec4 other_front;
} p;
float dist(vec2 pixel,vec2 size) {
 vec4 raw=textureGather(depth,pixel/size,0);
 float z=max(max(raw.x,raw.y),max(raw.z,raw.w));
 return p.eye.y*p.eye.z/(p.eye.y+z*(p.eye.z-p.eye.y));
}
vec3 read_color(vec2 pixel,ivec2 last) {
 return textureLod(incident,(pixel-p.control.yz)/vec2(textureSize(incident,0)),0.).rgb;
}
float hash(float n) {return fract(sin(n*37.21)*4271.13);}
// Signed pressure deflections superpose at the receiver. A pair shares
// incident HDR storage, foreground depth and a single transported colour.
vec4 pressure(vec2 pixel,vec4 disk,vec4 front,float z){
 if(disk.w<=0.)return vec4(0.);
 vec2 b=(pixel-disk.xy)/disk.z;
 float r=length(b),u=r/disk.w, width=max(.20,disk.w*.15);
 float visible=smoothstep(.004,.05,z-front.x);
 float t=(r-front.y)/width;
 if(u>=1. || visible==0. || (front.w==0. && (t < -4.9 || t > 3.6)))return vec4(0.);
 vec2 radial=b/max(.00001,r);
 float gust=.82+.18*radial.y*(3.-4.*radial.y*radial.y);
 float impulse=(exp(-t*t)-.65*exp(-pow(abs(t+1.25)*.86,2.)))*front.z*width*gust;
 vec2 offset=radial*impulse*smoothstep(.065,.24,u)*(1.-smoothstep(.87,1.,u))*disk.z;
 float tau=front.w*exp(-3.1*u*u)*(1.-smoothstep(.48,1.,u));
 return vec4(offset*visible,tau*visible,front.x);
}
void main() {
 ivec2 at=ivec2(gl_GlobalInvocationID.xy);
 if(any(greaterThanEqual(at,ivec2(p.tile.zw)))) return;
 ivec2 dest=at+ivec2(p.tile.xy);
 vec2 pixel=vec2(dest)+.5, size=vec2(imageSize(color));
 if(p.dye.w>=0.){
   float z=dist(pixel,size);
   vec4 a=pressure(pixel,p.optics,vec4(p.eye.x,p.dye.w,p.control.x,p.control.w),z);
   vec4 b=pressure(pixel,p.other_disk,p.other_front,z);
   vec2 offset=a.xy+b.xy;float tau=a.z+b.z;
   if(dot(offset,offset)<.0049 && tau<.00001)return;
   vec2 tap=pixel+offset, local=tap-p.control.yz;
   vec2 guard=min(min(tap,size-tap),min(local,vec2(textureSize(incident,0))-local));
   float safe=smoothstep(1.,3.,min(guard.x,guard.y));
   float nearest=dist(tap,size);
   if(dot(offset,offset)>36.)nearest=min(nearest,dist(pixel+.5*offset,size));
   safe*=smoothstep(.018,.17,nearest-max(a.w,b.w));
   vec4 original=imageLoad(color,dest);
   vec3 bent=mix(original.rgb,read_color(tap,imageSize(color)-1),safe);
   imageStore(color,dest,vec4(bent*exp(-vec3(1.08,1.24,.79)*tau),original.a));
   return;
 }
 float ppm=p.optics.z,extent=p.optics.w;
 vec2 b=(pixel-p.optics.xy)/ppm;
 float r=length(b),u=r/extent;
 if(u>=1.)return;
 float near_limb=sqrt(max(0.,p.phase.x*p.phase.x-r*r))*smoothstep(.96,1.04,p.phase.y);
 float visible=smoothstep(.004,.05,dist(pixel,size)-(p.eye.x-near_limb));
 if(visible==0.)return;
 float cutoff=1.-smoothstep(.48,1.,u);
 vec2 radial=b/max(r,.00001);
 float angle=atan(b.y,b.x+.000001);
 float rs=p.phase.x, chi=p.phase.y;
 float closure=smoothstep(.96,1.04,chi);
 float strength=1.-exp(-.16*sqrt(p.eye.w));
 vec2 azimuth=vec2(-radial.y,radial.x);
 // Subcritical transport is one-to-one. Its displacement and derivative
 // vanish near the centre; an open well cannot image the dark water there.
 float g=u/.47;
 float inward=.57*strength*r/(1.+g*g*g)*smoothstep(.09,.30,u);
 vec2 near_map=(-radial+.23*azimuth*(.45+sin(angle*2.+u*3.)))*inward;
 // At closure the primary ray grazes the far lip. Its source radius stays
 // finite across the limb, so the mortar grain keeps angular detail.
 float limb=rs/max(r,rs*.75+.00001);
 float twist=.21*rs*limb*limb*(.56+.44*sin(2.*angle+.4));
 vec2 far_map=radial*(.49*rs*limb*limb)+azimuth*twist;
 vec2 delta=mix(near_map,far_map,closure)*cutoff;
 float dust=0.;
 {
   float swirl=angle+.64*log(.12+u);
   float lane=(swirl+4.)*5.25;
   float id=floor(lane);
   float head=fract(hash(id)+p.phase.z*(.25+.12*hash(id+6.))+u*2.8);
   vec2 q=vec2((fract(lane)-.5)/.043,(head-.52)/.047);
   float stroke=exp(-dot(q,q));
   dust=stroke*cutoff*smoothstep(.08,.3,u)*.16*p.phase.w*min(1.,sqrt(p.eye.w)*.22);
 }
 float swallow=closure*(1.-smoothstep(rs*.977-.75/ppm,rs*1.036+.75/ppm,r));
 vec2 offset=delta*ppm, tap=pixel+offset, fringe=.008*offset;
 vec2 edge=min(tap-abs(fringe),size-tap-abs(fringe));
 float safe=smoothstep(.5,3.,min(edge.x,edge.y));
 if(length(offset)<.07 && dust<.0001 && swallow==0. && p.control.w==0.) return;
 vec2 local=tap-p.control.yz;
 vec2 bound=min(local,vec2(textureSize(incident,0))-local)-abs(fringe);
 safe*=smoothstep(1.,3.,min(bound.x,bound.y));
 float nearest=dist(tap,size);
 if(length(offset)>12.) nearest=min(nearest,min(dist(tap+fringe,size),dist(tap-fringe,size)));
 if(length(offset)>6.) nearest=min(nearest,dist(pixel+offset*.5,size));
 safe*=smoothstep(.018,.17,nearest-p.eye.x);
 ivec2 last=imageSize(color)-1;
 vec3 bent=read_color(tap,last);
 if(dot(fringe,fringe)>.0144){
   bent.r=read_color(tap-fringe,last).r;
   bent.b=read_color(tap+fringe,last).b;
 }
 vec4 original=imageLoad(color,dest);
 vec3 base=original.rgb;
 float secondary=closure*.29*exp(-abs(r-rs)/max(rs*.39,.015))*cutoff;
 if(secondary>.002){
   vec2 twin=p.optics.xy+(-radial*.94+azimuth*.53)*(rs+.27*(r-rs))*ppm;
   vec2 guard=min(twin-p.control.yz,p.control.yz+vec2(textureSize(incident,0))-twin);
   float transmission=smoothstep(1.,4.,min(guard.x,guard.y))*smoothstep(.02,.15,dist(twin,size)-p.eye.x);
   bent=mix(bent,read_color(twin,last),secondary*transmission);
 }
 vec3 field=mix(base,bent,safe)+p.dye.rgb*dust;
 float tau=p.control.w*exp(-3.1*u*u)*cutoff;
 field*=exp(-vec3(1.08,1.24,.79)*tau);
 imageStore(color,dest,vec4(mix(base,field*(1.-swallow),visible),original.a));
}
"""
class Programs extends RefCounted:
	var rd: RenderingDevice
	var shader := RID()
	var copy_shader := RID()
	var copy_pipeline := RID()
	var pipeline := RID()
	var sampler := RID()
	var color_sampler := RID()

	func compile() -> void:
		if rd: return
		rd=RenderingServer.get_rendering_device()
		var source:=RDShaderSource.new()
		source.source_compute=TRANSPORT
		var code:=rd.shader_compile_spirv_from_source(source)
		if not code.compile_error_compute.is_empty():
			push_error(code.compile_error_compute)
			return
		shader=rd.shader_create_from_spirv(code)
		pipeline=rd.compute_pipeline_create(shader)
		source.source_compute=SNAPSHOT
		code=rd.shader_compile_spirv_from_source(source)
		if not code.compile_error_compute.is_empty():
			push_error(code.compile_error_compute)
			return
		copy_shader=rd.shader_create_from_spirv(code)
		copy_pipeline=rd.compute_pipeline_create(copy_shader)
		sampler=rd.sampler_create(RDSamplerState.new())
		var linear:=RDSamplerState.new()
		linear.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
		linear.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
		color_sampler=rd.sampler_create(linear)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and rd:
			for id in [sampler, color_sampler, shader, copy_shader]:
				if id.is_valid(): RenderingServer.call_on_render_thread(rd.free_rid.bind(id))

static var _program_lock := Mutex.new()
static var _program_cache: WeakRef

static func shared_programs() -> Programs:
	_program_lock.lock()
	var result: Programs = _program_cache.get_ref() if _program_cache else null
	if not result:
		result = Programs.new()
		_program_cache = weakref(result)
	_program_lock.unlock()
	return result

var programs: Programs
var rd: RenderingDevice
var scratch := RID()
var patch_size := Vector2i.ZERO
var mutex := Mutex.new()
var snapshot := PackedFloat32Array()
var fronts:Array=[]

func _init() -> void:
	enabled = false
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true

func submit(state: PackedFloat32Array) -> void:
	mutex.lock()
	snapshot = state
	mutex.unlock()
	enabled = not state.is_empty()

func submit_fronts(states:Array)->void:
	mutex.lock()
	fronts=states
	mutex.unlock()
	enabled=not states.is_empty()

func _binding(type: RenderingDevice.UniformType,index:int,ids:Array) -> RDUniform:
	var uniform:=RDUniform.new()
	uniform.binding=index
	uniform.uniform_type=type
	for id:RID in ids: uniform.add_id(id)
	return uniform

func _render_callback(_kind: int, render_data: RenderData) -> void:
	mutex.lock()
	var s:=snapshot
	var waves:=fronts
	mutex.unlock()
	var buffers:=render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers: return
	if not s.is_empty():_draw_field(buffers,s)
	var i:=0
	while i<waves.size():
		var first:PackedFloat32Array=waves[i]
		i+=1
		var other:=PackedFloat32Array()
		if i<waves.size():
			var next:PackedFloat32Array=waves[i]
			var px:=Vector2(buffers.get_internal_size())
			var separation:=(Vector2(first[0]-next[0],first[1]-next[1])*px).length()
			if separation<(first[2]*first[3]+next[2]*next[3])*px.y:
				other=next
				i+=1
		_draw_field(buffers,first,other)

func _draw_field(buffers:RenderSceneBuffersRD,s:PackedFloat32Array,other:=PackedFloat32Array())->void:
	var size:=buffers.get_internal_size()
	var center:=Vector2(s[0],s[1])*Vector2(size)
	var ppm:=s[2]*size.y
	var r:=ppm*s[3]
	var area:=Rect2i(Vector2i((center-Vector2.ONE*r).floor()),Vector2i.ONE*ceili(2.*r+2.)).intersection(Rect2i(Vector2i.ZERO,size))
	var second_center:=Vector2.ZERO
	var second_ppm:=0.
	var second_r:=0.
	if not other.is_empty():
		second_center=Vector2(other[0],other[1])*Vector2(size)
		second_ppm=other[2]*size.y
		second_r=second_ppm*other[3]
		var second_area:=Rect2i(Vector2i((second_center-Vector2.ONE*second_r).floor()),Vector2i.ONE*ceili(2.*second_r+2.)).intersection(Rect2i(Vector2i.ZERO,size))
		if second_area.has_area():area=area.merge(second_area) if area.has_area() else second_area
	if not area.has_area():return
	if not rd:
		programs = shared_programs()
		programs.compile()
		rd = programs.rd
	if not programs.pipeline.is_valid() or not programs.copy_pipeline.is_valid():return
	var overscan:=.11*r*absf(s[16]) if s[15]>=0. else maxf(0.,s[8]*1.6*ppm-r)
	if not other.is_empty():overscan+=.11*second_r*absf(other[16])
	var source:=area.grow(ceili(overscan)+3).intersection(Rect2i(Vector2i.ZERO,size))
	if source.size.x>patch_size.x or source.size.y>patch_size.y:
		if scratch.is_valid():rd.free_rid(scratch)
		patch_size=patch_size.max(Vector2i(ceili(source.size.x/64.)*64,ceili(source.size.y/64.)*64))
		var format:=RDTextureFormat.new()
		format.width=patch_size.x
		format.height=patch_size.y
		format.format=rd.texture_get_format(buffers.get_color_layer(0)).format
		format.usage_bits=RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		scratch=rd.texture_create(format,RDTextureView.new())
	var push:=PackedFloat32Array([area.position.x,area.position.y,area.size.x,area.size.y,center.x,center.y,ppm,s[3],
		s[4],s[5],s[6],s[7],s[8],s[9],s[10],s[11],s[12],s[13],s[14],s[15],s[16],source.position.x,source.position.y,s[17]])
	if other.is_empty():push.resize(32)
	else:push.append_array(PackedFloat32Array([second_center.x,second_center.y,second_ppm,other[3],other[4],other[15],other[16],other[17]]))
	for view in buffers.get_view_count():
		var layer:=buffers.get_color_layer(view)
		var copy_bindings:=UniformSetCacheRD.get_cache(programs.copy_shader,0,[
			_binding(RenderingDevice.UNIFORM_TYPE_IMAGE,0,[layer]),
			_binding(RenderingDevice.UNIFORM_TYPE_IMAGE,1,[scratch])])
		var uniforms:=[_binding(RenderingDevice.UNIFORM_TYPE_IMAGE,0,[buffers.get_color_layer(view)]),
			_binding(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,1,[programs.sampler,buffers.get_depth_layer(view)]),
			_binding(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,2,[programs.color_sampler,scratch])]
		var bindings:=UniformSetCacheRD.get_cache(programs.shader,0,uniforms)
		var list:=rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,programs.copy_pipeline)
		rd.compute_list_bind_uniform_set(list,copy_bindings,0)
		var rect:=PackedInt32Array([source.position.x,source.position.y,source.size.x,source.size.y])
		rd.compute_list_set_push_constant(list,rect.to_byte_array(),16)
		rd.compute_list_dispatch(list,ceili(source.size.x/8.),ceili(source.size.y/8.),1)
		rd.compute_list_add_barrier(list)
		rd.compute_list_bind_compute_pipeline(list,programs.pipeline)
		rd.compute_list_bind_uniform_set(list,bindings,0)
		rd.compute_list_set_push_constant(list,push.to_byte_array(),128)
		rd.compute_list_dispatch(list,ceili(area.size.x/8.),ceili(area.size.y/8.),1)
		rd.compute_list_end()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd and scratch.is_valid():
		RenderingServer.call_on_render_thread(rd.free_rid.bind(scratch))
