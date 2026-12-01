@tool
extends CompositorEffect
## Reads the linear colour target before tonemapping, bloom and SDR encoding.

const COMPUTE := """
#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D scene_colour;
layout(set = 0, binding = 1) uniform sampler2D scene_depth;
layout(set = 0, binding = 2, std430) buffer Output { vec4 data[]; };
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = textureSize(scene_colour, 0);
	if (any(greaterThanEqual(p, size))) { return; }
	vec3 c = texelFetch(scene_colour, p, 0).rgb;
	data[p.y * size.x + p.x] = vec4(dot(c, vec3(0.2126,0.7152,0.0722)),
		max(c.r, max(c.g, c.b)), texelFetch(scene_depth, p, 0).r, 0.0);
}
"""
signal finished(values: PackedFloat32Array, resolution: Vector2i)
var waiting := true


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true


func _render_callback(_effect: int, render_data: RenderData) -> void:
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not waiting or not buffers:
		return
	var size := buffers.get_internal_size()
	if size != Vector2i(1920,1080):
		return
	waiting = false
	var rd := RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = COMPUTE
	var bytecode := rd.shader_compile_spirv_from_source(source)
	if not bytecode.compile_error_compute.is_empty():
		push_error(bytecode.compile_error_compute)
		return
	var shader := rd.shader_create_from_spirv(bytecode)
	var pipeline := rd.compute_pipeline_create(shader)
	var output := rd.storage_buffer_create(size.x*size.y*16)
	var sampler := rd.sampler_create(RDSamplerState.new())
	var input := RDUniform.new()
	input.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	input.binding = 0
	input.add_id(sampler)
	input.add_id(buffers.get_color_layer(0))
	var depth := RDUniform.new()
	depth.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	depth.binding = 1
	depth.add_id(sampler)
	depth.add_id(buffers.get_depth_layer(0))
	var result := RDUniform.new()
	result.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	result.binding = 2
	result.add_id(output)
	var uniforms := rd.uniform_set_create([input, depth, result], shader, 0)
	var run := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(run, pipeline)
	rd.compute_list_bind_uniform_set(run, uniforms, 0)
	rd.compute_list_dispatch(run, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
	rd.buffer_get_data_async(output, func(payload: PackedByteArray):
		rd.free_rid(uniforms)
		rd.free_rid(sampler)
		rd.free_rid(output)
		rd.free_rid(shader)
		finished.emit.call_deferred(payload.to_float32_array(), size))
