// Transform rows and the rim are receiver-local, so the cut follows the host.
uniform int socket_count=0;
uniform vec4 socket_rows[24];
uniform vec4 socket_bounds[8];
uniform vec2 cavity_points[256];
bool in_socket(vec4 local){
	for(int h=0;h<socket_count;h++){
		vec3 _cavity_local_pt=vec3(dot(socket_rows[h*3],local),dot(socket_rows[h*3+1],local),dot(socket_rows[h*3+2],local));
		vec4 limits=socket_bounds[h];
		if(max(abs(_cavity_local_pt.x),abs(_cavity_local_pt.z))>limits.z || abs(_cavity_local_pt.y)>limits.z)continue;
		float sector=mod(atan(_cavity_local_pt.z/limits.y,_cavity_local_pt.x/limits.x+.000001)+TAU,TAU)*32./TAU;
		int i=min(31,int(floor(sector)));
		vec2 a=cavity_points[32*h+i],b=cavity_points[32*h+(i+1)%32];
		vec2 ab=b-a,ap=_cavity_local_pt.xz-a;
		if(ab.x*ap.y-ab.y*ap.x>=0.)return true;
	}
	return false;
}
