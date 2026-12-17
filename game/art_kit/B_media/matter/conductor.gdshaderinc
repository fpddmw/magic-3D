// Opaque conductor. The same broad studio windows and finite emitters
// govern both phases. No background transmission, foam or gas pockets.
uniform vec3 conductor = vec3(0.);
vec3 alloy(vec3 world,vec3 n,vec3 eye,float kelvin,float rough,float molten,float grain) {
	float facing=clamp(dot(n,eye),.0,1.);
	vec3 R=reflect(-eye,n);
	vec3 mirror=mix(conductor,vec3(1.),pow(1.-facing,4.));
	float gloss=clamp(1.-rough,.0,1.);
	float u=R.y+.016*grain*rough;
	float horizon=smoothstep(-.15,.024,u);
	float key=smoothstep(.38-.21*rough,.59+.21*rough,u);
	float strip=1.-smoothstep(.022,.05+.12*rough,abs(u-.69+.11*R.x));
	float arch=1.-smoothstep(.046,.13+.18*rough,abs(R.x+.27*R.y+.48));
	float rail=1.-smoothstep(.0,.009+.045*rough,abs(u-.08+.13*R.z));
	vec3 ambient=mix(vec3(.14,.075,.051),vec3(.029,.04,.071),horizon);
	vec3 light=ambient+vec3(.48,.63,.82)*key+vec3(1.36,1.22,1.0)*strip*(.36+.9*gloss);
	light+=vec3(1.1,.79,.39)*(arch*smoothstep(-.5,.4,u)+rail*gloss);
	vec3 lamp=reflected_light(world,R,rough);
	light+=lamp/(1.+lamp*.18);
	float spec=max(0.,dot(R,normalize(vec3(-.49,.72,.63))));
	light+=vec3(4.7,4.3,3.8)*pow(spec,mix(13.,248.,gloss))*(.22+gloss);
	float temp=smoothstep(920.,1500.,kelvin);
	float thin=.065+.935*molten;
	vec3 radiation=mix(vec3(.52,.026,.002),vec3(1.4,.255,.011),temp*temp);
	vec3 wave=mirror*light*(.87+.16*grain)+vec3(.084,.033,.016)*(.28+.72*max(.0,n.y));
	vec3 signal=wave/(vec3(1.)+wave*vec3(.57,.64,.93));
	return signal+radiation*temp*thin*(.33+.49*facing+.10*grain);
}
