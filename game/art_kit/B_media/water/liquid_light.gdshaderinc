// Shared response to the two large, broken bands of sky light.
// Normals and agitation are supplied by each carrier in world space.
vec3 liquid_light(vec3 normal, vec3 eye, float wave, float broad, float foam) {
	vec3 c=vec3(0.);
	float facing=clamp(dot(normal,eye),0.,1.);
	float rim=pow(1.-facing,3.8);
	vec3 reflected=reflect(-eye,normal);
	float sky=reflected.y+.056*broad*wave;
	float window=smoothstep(.48,.92,sky);
	float light=dot(reflected,normalize(vec3(-.51,.71,-.53)));
	float glint=.17*smoothstep(.87,.972,light)+1.87*smoothstep(.992,.999,light);
	glint+=1.52*smoothstep(.983,.995,dot(reflected,normalize(vec3(.92,.32,-.43))));
	float crest=smoothstep(.935,.999,sky)*(.18+.11*broad*wave);
	float crown=smoothstep(.61,.665,sky)*(1.-smoothstep(.67,.711,sky));
	float reflected_band=dot(reflected,normalize(vec3(.32,.9,.26)));
	float accent=smoothstep(.66,.70,reflected_band)*(1.-smoothstep(.73,.75,reflected_band));
	c+=vec3(.013,.084,.093)*accent*pow(1.-facing,1.25);
	c+=vec3(.021,.052,.09)*window;
	c+=vec3(.122,.22,.27)*crown*(.24+.76*wave);
	c+=vec3(.83,.94,1.)*(glint*1.65+crest+foam+rim*(.08+.23*window));
	return c;
}
