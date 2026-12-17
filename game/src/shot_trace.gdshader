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
	float hot=1.-smoothstep(.052,.313,y/w);
	float rim=smoothstep(.0,.49,x)*head;
	if(cue.x>0.){
		vec3 flame=mix(vec3(1.,.18,.017),vec3(1.,.97,.74),.06+.94*hot*x*x);
		ALBEDO=mix(vec3(.63,.116,.032),flame,hot);
		EMISSION=vec3(.6,.19,.016)*x*hot;
		ALPHA=(vapor*.42+hot*.73)*sqrt(x)*rim*abs(cue.x);
	}else{
		// A cold, faint wake. Only the occasional tracer has a hot core.
		ALBEDO=mix(vec3(.195,.158,.126),vec3(.994,.948,.81),hot);
		ALPHA=(vapor*.49+hot*.43)*x*rim*abs(cue.x);
	}
}
