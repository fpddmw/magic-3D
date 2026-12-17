// The caller supplies occupancy.r, lower and extent in one coordinate frame.
// A visible mesh or an implicit surface can provide the same hit. The material
// chart (rest_m and its local derivative) is independent of the field bounds.
#include "ice_path.gdshaderinc"
#include "ice_optics.gdshaderinc"

uniform vec3 light_direction = vec3(0.,1.,0.);
uniform vec3 light_energy = vec3(1.);
uniform vec3 rim_direction = vec3(0.,1.,0.);
uniform vec3 source_origin;
uniform float source_flux;
uniform float source_radius;

IceSample ice_from_field(vec3 hit, mat4 field_to_world, vec3 normal_world, vec3 eye_world,
		vec3 bend, vec3 rest_m, mat3 rest_gradient, vec3 wet_air_strain, out vec3 travel_world) {
	mat3 world_to_field = inverse(mat3(field_to_world));
	// Keep directions in field units per world metre.
	vec3 ray = world_to_field*bend;
	vec2 span = ice_trace(hit,ray);
	vec3 cell = extent/vec3(textureSize(occupancy,0));
	vec3 back = ice_exit_normal(hit+span.y*ray,cell*1.2);
	vec3 core = hit+ray*min(.34,span.y*.45);
	vec3 lead = source_origin-(field_to_world*vec4(core,1.)).xyz;
	vec3 top_dir = lead/max(length(lead),.00001);
	travel_world = bend*min(span.y,span.x);
	IceSample s;
	s.rest = rest_m;
	s.local_bend = rest_gradient*ray;
	s.world_bend = bend;
	s.surface = normal_world;
	s.eye = eye_world;
	s.rear = normalize(transpose(world_to_field)*back);
	s.path_m = span.x;
	s.exit_m = span.y;
	s.sun_m = ice_path(hit,world_to_field*light_direction);
	s.sky_m = ice_path(core,world_to_field*top_dir);
	s.irradiance = source_flux/max(.0001,dot(lead,lead)+source_radius*source_radius);
	s.liquid = wet_air_strain.x;
	s.air = wet_air_strain.y;
	s.strain = wet_air_strain.z;
	return s;
}
