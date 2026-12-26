shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying vec4 cue;
void vertex(){
	// The two ends stay on the flight path as the camera orbits.
	vec3 span=MODEL_MATRIX[0].xyz;
	vec3 across=cross(span,INV_VIEW_MATRIX[2].xyz);
	across/=max(.00001,length(across));
	vec3 p=MODEL_MATRIX[3].xyz+span*VERTEX.x+across*VERTEX.y*INSTANCE_CUSTOM.y;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	cue=INSTANCE_CUSTOM;
}
void fragment(){
	float x=mix(cue.z,cue.w,UV.x);
	float y=abs(UV.y*2.-1.);
	float head=1.-smoothstep(.87,1.,x);
	float w=mix(.17,1.,sqrt(x));
	float vapor=1.-smoothstep(.04,.97,y/w);
	float hot=1.-smoothstep(.056,.29,y/w);
	float filament=(1.-smoothstep(.03,.102,y/w))*smoothstep(.08,.66,x);
	float rim=smoothstep(.0,.49,x)*head;
	if(cue.x>0.){
		vec3 flame=mix(vec3(1.,.35,.043),vec3(1.,.985,.85),max(filament,hot*x*x));
		ALBEDO=mix(vec3(.91,.208,.024),flame,hot);
		EMISSION=vec3(.8,.27,.037)*x*hot+vec3(.74,.54,.28)*filament;
		ALPHA=min(1.,(vapor*.33+hot*.92+filament*.34)*sqrt(x)*rim*abs(cue.x));
	}else{
		// A cold, faint wake. Only the occasional tracer has a hot core.
		ALBEDO=mix(vec3(.195,.158,.126),vec3(.994,.948,.81),hot);
		ALPHA=(vapor*.49+hot*.43)*x*rim*abs(cue.x);
	}
}
